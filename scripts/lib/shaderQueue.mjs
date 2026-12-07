/**
 * Pure helpers for shader_plans/queue.json (no git, no fs). CLI: scripts/queue.mjs.
 *
 * The file has two item shapes, both kept as-is:
 *   pending[]: { filename: "YYYY-MM-DD_slug.md", title, added, status? }
 *   queue[]:   { id: "slug", file: "YYYY-MM-DD_slug.md", title, status, created_at }
 * An item's key is its `id`, else the slug of its filename (date prefix and .md dropped).
 *
 * A claim marks an item `in_progress` with claimed_by / claimed_at / shader_id. Other agents
 * skip it until it is completed, released, or older than the stale window (a crashed agent
 * must not lock an item forever).
 */

export const QUEUE_PATH = 'shader_plans/queue.json';
export const SECTIONS = ['pending', 'queue'];
/** Statuses an agent may pick up. Missing status = newly added plan. */
export const AVAILABLE_STATUSES = new Set([undefined, 'pending', 'approved']);
export const KNOWN_STATUSES = new Set(['pending', 'pending_review', 'approved', 'in_progress', 'completed', 'rejected', 'hold']);
export const DEFAULT_STALE_HOURS = 72;
const CLAIM_FIELDS = ['claimed_by', 'claimed_at', 'claim_branch', 'shader_id', 'previous_status'];

export function slugOf(filename) {
  return String(filename ?? '')
    .replace(/\.md$/i, '')
    .replace(/^\d{4}-\d{2}-\d{2}_/, '');
}

export function keyOf(item) {
  return item.id || slugOf(item.filename || item.file);
}

export function defaultShaderId(key) {
  return key.startsWith('gen-') ? key : `gen-${key}`;
}

function addedAt(item) {
  return item.added || item.created_at || item.date || (item.filename || item.file || '').slice(0, 10) || '';
}

/** Every item, in file order, with its section. */
export function allItems(q) {
  const out = [];
  for (const section of SECTIONS) {
    for (const item of Array.isArray(q?.[section]) ? q[section] : []) out.push({ section, item, key: keyOf(item) });
  }
  return out;
}

export function findItem(q, want) {
  const hits = allItems(q).filter(
    ({ item, key }) => key === want || item.filename === want || item.file === want || slugOf(want) === key,
  );
  if (hits.length > 1) throw new Error(`"${want}" matches ${hits.length} queue items; use the dated filename`);
  return hits[0] ?? null;
}

export function claimAgeHours(item, now) {
  const t = Date.parse(item.claimed_at ?? '');
  return Number.isNaN(t) ? Infinity : (Date.parse(now) - t) / 3600000;
}

export function isStaleClaim(item, now, staleHours = DEFAULT_STALE_HOURS) {
  return item.status === 'in_progress' && claimAgeHours(item, now) >= staleHours;
}

export function isAvailable(item, now, staleHours = DEFAULT_STALE_HOURS) {
  return AVAILABLE_STATUSES.has(item.status) || isStaleClaim(item, now, staleHours);
}

/** Oldest available item (FIFO by added/created date), or null. */
export function nextAvailable(q, now, staleHours = DEFAULT_STALE_HOURS) {
  const open = allItems(q).filter(({ item }) => isAvailable(item, now, staleHours));
  open.sort((a, b) => (addedAt(a.item) < addedAt(b.item) ? -1 : addedAt(a.item) > addedAt(b.item) ? 1 : 0));
  return open[0] ?? null;
}

/**
 * Mark an item in_progress. Throws when it is not available (claimed, completed, ...).
 * Returns the claimed entry.
 */
export function claim(q, want, { agent, branch, shaderId, now, staleHours = DEFAULT_STALE_HOURS }) {
  if (!agent) throw new Error('claim: --agent is required (who is working on it)');
  const hit = want ? findItem(q, want) : nextAvailable(q, now, staleHours);
  if (!hit) throw new Error(want ? `claim: no queue item "${want}"` : 'claim: nothing available in the queue');
  const { item, key } = hit;
  if (!isAvailable(item, now, staleHours)) {
    const who = item.status === 'in_progress' ? ` by ${item.claimed_by ?? 'unknown'} at ${item.claimed_at ?? '?'}` : '';
    throw new Error(`claim: "${key}" is ${item.status}${who}; pick another item`);
  }
  const stolenFrom = item.status === 'in_progress' ? item.claimed_by : null;
  if (item.status !== 'in_progress') {
    if (item.status === undefined) delete item.previous_status;
    else item.previous_status = item.status;
  }
  item.status = 'in_progress';
  item.claimed_by = agent;
  item.claimed_at = now;
  item.shader_id = shaderId || item.shader_id || defaultShaderId(key);
  if (branch) item.claim_branch = branch;
  else delete item.claim_branch;
  return { ...hit, stolenFrom };
}

/** Undo a claim: back to the status it had before. */
export function release(q, want) {
  const hit = findItem(q, want);
  if (!hit) throw new Error(`release: no queue item "${want}"`);
  const { item, key } = hit;
  if (item.status !== 'in_progress') throw new Error(`release: "${key}" is ${item.status ?? 'unclaimed'}, not in_progress`);
  const prev = item.previous_status;
  for (const f of CLAIM_FIELDS) delete item[f];
  if (prev === undefined) delete item.status;
  else item.status = prev;
  return hit;
}

export function complete(q, want, { now }) {
  const hit = findItem(q, want);
  if (!hit) throw new Error(`complete: no queue item "${want}"`);
  const { item } = hit;
  item.status = 'completed';
  item.completed_at = now;
  delete item.previous_status;
  return hit;
}

/**
 * Complete every claimed item whose shader landed (hasShader(shader_id) true), and every
 * unclaimed open item whose default shader id (gen-<slug>) landed — someone built it without
 * claiming. Run on main after a merge; returns the keys it completed.
 */
export function completeLanded(q, hasShader, { now }) {
  const done = [];
  for (const { item, key } of allItems(q)) {
    const shaderId =
      item.status === 'in_progress' ? item.shader_id : AVAILABLE_STATUSES.has(item.status) ? defaultShaderId(key) : null;
    if (shaderId && hasShader(shaderId)) {
      item.status = 'completed';
      item.completed_at = now;
      delete item.previous_status;
      done.push(key);
    }
  }
  return done;
}

/** Problems that make the queue unusable for claiming. */
export function validate(q) {
  const errors = [];
  if (!q || typeof q !== 'object' || Array.isArray(q)) return ['queue.json must be a JSON object'];
  const seen = new Map();
  for (const { section, item, key } of allItems(q)) {
    if (!key) errors.push(`${section}: item without id/filename`);
    if (item.status !== undefined && !KNOWN_STATUSES.has(item.status)) {
      errors.push(`${key}: unknown status "${item.status}"`);
    }
    if (item.status === 'in_progress' && (!item.claimed_by || !item.claimed_at)) {
      errors.push(`${key}: in_progress without claimed_by/claimed_at`);
    }
    if (seen.has(key) && item.status !== 'completed' && seen.get(key) !== 'completed') {
      errors.push(`${key}: listed twice (${section}) and not completed in both`);
    }
    seen.set(key, item.status);
  }
  return errors;
}

export function serialize(q) {
  return `${JSON.stringify(q, null, 2)}\n`;
}
