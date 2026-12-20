/**
 * Thumbnail GPU worklist: which shaders still need a (real-GPU) capture, and why.
 *
 * Pure: every input is passed in, nothing is read from disk here (scripts/thumbs-coverage-snapshot.js
 * loads the files). "Healthy" is the coverage gate's own definition (scripts/check-thumbnail-coverage.js
 * healthyIds: PNG + manifest entry + not integrity-flagged); the worklist additionally wants it *fresh*
 * (manifest source_hash == the shader's current hash).
 *
 * A shader that is not healthy-and-fresh is in exactly one state, first match wins:
 *
 *   deferred            no healthy PNG, and reports/thumbnail_deferrals.json has a row for it
 *                       (any reason; an expired row still names a known gap)
 *   swiftshader-failed  no healthy PNG, and a software capture was tried and rejected: the failure
 *                       report names it (a failure recorded by the GPU pass itself does not count), or
 *                       its PNG is integrity-flagged (black / magenta / flat committed as coverage)
 *   missing             no healthy PNG and nothing above
 *   stale               healthy PNG whose source_hash differs from the shader's current hash
 *                       (`source-changed`) or that predates source hashing (`unstamped`)
 *
 * `traits` (sim-ring, multipass, history-ring) say *why* software capture is likely to fail; they
 * never change the state, which only records what was observed.
 */
const STATES = ['deferred', 'swiftshader-failed', 'missing', 'stale'];

const traitsOf = entry => {
  const traits = [];
  if (entry.simRing) traits.push('sim-ring');
  if (entry.multipass) traits.push('multipass');
  if (entry.requiresHistoryRing) traits.push('history-ring');
  return traits;
};

const deferralExpires = d => d.expires || d.until || null;

function noteText(note) {
  if (typeof note === 'string') return note;
  return note && typeof note.message === 'string' ? note.message : '';
}

function deferralReason(d, now) {
  const expires = deferralExpires(d);
  const expired = expires && expires < now ? ' (expired)' : expires ? ` (until ${expires})` : '';
  const note = typeof d.failure_note === 'object' && d.failure_note
    ? `${d.failure_note.category}: ${noteText(d.failure_note)}`
    : noteText(d.failure_note);
  return `${d.reason}${expired}${note ? ` — ${note}` : ''}`;
}

/** A failure the GPU pass recorded (it carries the adapter it ran on); everything else is a software run. */
function isGpuPassFailure(failure) {
  return failure.capture_host === 'gpu';
}

function failureReason(failure) {
  const detail = failure.detail ? `: ${String(failure.detail).split('\n')[0].slice(0, 160)}` : '';
  return `${failure.reason}${detail}`;
}

/**
 * @param {object} input
 * @param {Array<{id: string, category?: string}>} input.catalog      catalog entries (list entries, unique ids)
 * @param {Set<string>} [input.skipIds]                               skip allowlist (not eligible)
 * @param {Set<string>} input.pngs                                    ids that have public/thumbnails/<id>.png
 * @param {Record<string, object>} input.manifest                     public/thumbnails/manifest.json
 * @param {(id: string) => (string|null)} input.hashFor               current source hash of a shader
 * @param {Map<string, string>|Record<string, string>} [input.flagged] id → integrity reason (a current audit only)
 * @param {Array<object>} [input.deferrals]                           deferral rows
 * @param {Array<object>} [input.failures]                            reports/thumbnail-failures.json `failures`
 * @param {string} input.now                                          YYYY-MM-DD
 */
function buildWorklist({ catalog, skipIds = new Set(), pngs, manifest, hashFor, flagged = new Map(), deferrals = [], failures = [], now }) {
  const flaggedMap = flagged instanceof Map ? flagged : new Map(Object.entries(flagged));
  const deferralById = new Map(deferrals.filter(d => d && d.id).map(d => [d.id, d]));
  const failureById = new Map();
  for (const f of failures) if (f && f.id && f.id !== '*') failureById.set(f.id, f);

  const entries = [];
  let eligible = 0;
  let healthyPng = 0;
  let fresh = 0;

  for (const shader of catalog) {
    const id = shader.id;
    if (!id || skipIds.has(id)) continue;
    eligible++;

    const flag = flaggedMap.get(id);
    const hasPng = pngs.has(id);
    const stamped = manifest[id];
    const isHealthy = hasPng && Boolean(stamped) && !flag;
    const traits = traitsOf(shader);
    const base = { id, category: shader.category || null, traits };

    if (isHealthy) {
      healthyPng++;
      const hash = hashFor(id);
      if (stamped.source_hash && stamped.source_hash === hash) {
        fresh++;
        continue;
      }
      entries.push({
        ...base,
        state: 'stale',
        reason: stamped.source_hash
          ? `source-changed (captured ${stamped.source_hash}, now ${hash ?? 'unhashable'})`
          : 'unstamped (no source_hash in the manifest)',
      });
      continue;
    }

    const deferral = deferralById.get(id);
    const failure = failureById.get(id);
    if (deferral) {
      entries.push({ ...base, state: 'deferred', reason: deferralReason(deferral, now) });
    } else if (flag || (failure && !isGpuPassFailure(failure))) {
      entries.push({
        ...base,
        state: 'swiftshader-failed',
        reason: flag ? `integrity: ${flag}` : failureReason(failure),
      });
    } else {
      const was = failure ? ` — last GPU pass: ${failureReason(failure)}` : '';
      const why = !hasPng ? 'no-png' : 'png-without-manifest-entry';
      entries.push({ ...base, state: 'missing', reason: `${why}${was}` });
    }
  }

  const rank = new Map(STATES.map((s, i) => [s, i]));
  entries.sort((a, b) => rank.get(a.state) - rank.get(b.state) || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));

  return { entries, ...summarizeWorklist(entries), eligible, healthy: healthyPng, fresh };
}

function summarizeWorklist(entries) {
  const counts = Object.fromEntries(STATES.map(s => [s, 0]));
  const byTrait = {};
  for (const e of entries) {
    counts[e.state]++;
    for (const t of e.traits || []) byTrait[t] = (byTrait[t] || 0) + 1;
  }
  return { counts, byTrait };
}

/** Entries in the given states, optionally narrowed by category and ids. Order is kept. */
function filterWorklist(entries, { states = STATES, categories = null, ids = null } = {}) {
  const unknown = states.filter(s => !STATES.includes(s));
  if (unknown.length) throw new Error(`unknown worklist state(s) ${unknown.join(', ')} (use ${STATES.join(', ')})`);
  const wantStates = new Set(states);
  const wantCategories = categories && categories.length ? new Set(categories) : null;
  const wantIds = ids && ids.length ? new Set(ids) : null;
  return entries.filter(e =>
    wantStates.has(e.state) && (!wantCategories || wantCategories.has(e.category)) && (!wantIds || wantIds.has(e.id)));
}

module.exports = { STATES, buildWorklist, summarizeWorklist, filterWorklist, traitsOf, deferralReason };
