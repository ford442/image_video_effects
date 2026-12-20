/**
 * Thumbnail deferral schema + gate. A deferral is a *temporary* skip; permanent
 * skips belong in reports/thumbnail_skip_allowlist.json.
 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT = path.join(__dirname, '..', '..');
const DEFERRALS_PATH = path.join(ROOT, 'reports', 'thumbnail_deferrals.json');
const RATCHET_PATH = path.join(ROOT, 'reports', 'thumbnail_deferral_ratchet.json');

const REASONS = ['gpu-capture-pending', 'audio-only', 'interactive-no-still', 'known-magenta', 'other'];

/**
 * `failure_note` is the captured failure behind a deferral: `{ category, message, adapter, timestamp }`.
 * `category` is the generator's failure reason (generate-shader-thumbnails.js classifyFailure and the
 * pixel gate) or one of the host-level ones: `no-gpu` (the capture host had no GPU, the usual reason
 * a PR defers) and `software-adapter` (SwiftShader / llvmpipe cannot render it).
 */
const FAILURE_CATEGORIES = [
  'no-gpu', 'software-adapter', 'gpu_unavailable', 'device_lost',
  'black_frame', 'magenta_frame', 'error_frame', 'flat_frame', 'transparent_frame',
  'compile', 'pipeline', 'load_failed', 'no_wgsl', 'capture_failed', 'timeout', 'nondeterministic',
  'other', 'unknown',
];
/**
 * Deferrals first added on or after this day (and every id that is new against the base ref) need a
 * structured failure_note. Older rows keep the free-text note they were written with.
 */
const FAILURE_NOTE_REQUIRED_FROM = '2026-12-14';
const PERMANENT_REASONS = new Set(['audio-only', 'interactive-no-still']);
const MAX_DEFERRAL_DAYS = 30;
const MAX_RENEWALS_WITHOUT_NOTE = 1;
const EXPIRY_WARNING_DAYS = 7;
const EXPIRY_MODES = ['push', 'enforce'];
const DAY_MS = 86400000;

const isoDate = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) && !Number.isNaN(Date.parse(value));
const daysBetween = (from, to) => Math.round((Date.parse(to) - Date.parse(from)) / DAY_MS);

/**
 * "Today" for the gate. THUMBS_DEFERRALS_NOW=YYYY-MM-DD overrides it for tests and
 * reproductions (e.g. previewing the expiry cliff); CI never sets it.
 */
function today(env = process.env) {
  const override = env.THUMBS_DEFERRALS_NOW;
  if (override === undefined || override === '') return new Date().toISOString().split('T')[0];
  if (!isoDate(override)) throw new Error(`THUMBS_DEFERRALS_NOW must be YYYY-MM-DD, got "${override}"`);
  return override;
}

const isoTimestamp = value => typeof value === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(value) && !Number.isNaN(Date.parse(value));

/** A well-formed failure_note, ready to write. Throws on an unknown category or an empty message. */
function makeFailureNote({ category, message, adapter = 'none', now = new Date().toISOString() }) {
  const note = { category, message: String(message ?? '').trim(), adapter: String(adapter ?? '').trim(), timestamp: now };
  const errors = validateFailureNote(note);
  if (errors.length) throw new Error(`invalid failure_note: ${errors.join('; ')}`);
  return note;
}

/** Problems with a structured failure_note; [] when it is well formed. */
function validateFailureNote(note) {
  if (!note || typeof note !== 'object' || Array.isArray(note)) {
    return ['failure_note must be { category, message, adapter, timestamp }'];
  }
  const errors = [];
  if (!FAILURE_CATEGORIES.includes(note.category)) {
    errors.push(`failure_note.category "${note.category}" not in [${FAILURE_CATEGORIES.join(', ')}]`);
  }
  if (typeof note.message !== 'string' || !note.message.trim()) errors.push('failure_note.message is empty');
  if (typeof note.adapter !== 'string' || !note.adapter.trim()) errors.push('failure_note.adapter is empty (use "none" when no adapter was available)');
  if (!isoTimestamp(note.timestamp)) errors.push('failure_note.timestamp must be an ISO-8601 date-time');
  return errors;
}

/** The note's text: the message of a structured note, the string of a legacy one, '' when absent. */
function failureNoteText(note) {
  if (typeof note === 'string') return note;
  return note && typeof note === 'object' && typeof note.message === 'string' ? note.message : '';
}

/**
 * True when the row must carry a structured failure_note: it is new against the base ref or, with no base
 * to compare with, it was first deferred on or after FAILURE_NOTE_REQUIRED_FROM. A renewal is not new.
 */
function requiresFailureNote(entry, baseIds = null) {
  if (baseIds) return !baseIds.has(entry.id);
  return !Number(entry.renewals || 0) && typeof entry.deferred_at === 'string' && entry.deferred_at >= FAILURE_NOTE_REQUIRED_FROM;
}

function loadDeferralFile(file = DEFERRALS_PATH) {
  return fs.existsSync(file) ? (JSON.parse(fs.readFileSync(file, 'utf8')).entries || []) : [];
}

function loadRatchet(file = RATCHET_PATH) {
  return fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : { maxGpuCapturePending: Infinity };
}

/** `git show <ref>:reports/thumbnail_deferrals.json` entries; [] when the ref has no file; throws on a bad ref. */
function loadBaseDeferrals(ref, cwd = ROOT) {
  const git = args => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 64 * 1024 * 1024 });
  try {
    git(['rev-parse', '--verify', '--quiet', `${ref}^{commit}`]);
  } catch {
    throw new Error(`base ref "${ref}" does not resolve to a commit`);
  }
  const file = path.relative(ROOT, DEFERRALS_PATH).split(path.sep).join('/');
  try {
    git(['cat-file', '-e', `${ref}:${file}`]);
  } catch {
    return [];
  }
  return JSON.parse(git(['show', `${ref}:${file}`])).entries || [];
}

/**
 * Checks the deferral file. `errors` fail the gate; `warnings` never do. An entry is valid
 * through its `expires` day inclusive.
 *
 * expiryMode 'push' (default, every push/PR): no calendar error. Rows that merely aged past
 * `expires` produce one warning — the scheduled job (`--expiry`) owns them. With `baseEntries`,
 * a past-dated row that is new or whose date changed vs the base is an error, so nobody can
 * commit a pre-expired entry.
 * expiryMode 'enforce' (`--expiry`, scheduled): past `expires` is an error, rows expiring
 * within EXPIRY_WARNING_DAYS warn, and `nextExpiry` names the earliest still-valid date.
 */
function checkDeferrals(entries, { now = today(), ratchet = loadRatchet(), expiryMode = 'push', baseEntries } = {}) {
  if (!EXPIRY_MODES.includes(expiryMode)) throw new Error(`expiryMode must be one of [${EXPIRY_MODES.join(', ')}], got "${expiryMode}"`);
  const enforce = expiryMode === 'enforce';
  const baseExpiry = baseEntries ? new Map(baseEntries.map(e => [e.id, e.expires || e.until])) : null;
  const baseIds = baseEntries ? new Set(baseEntries.map(e => e.id)) : null;
  const errors = [];
  const warnings = [];
  const expiringSoon = [];
  const stillValid = [];
  let expiredCount = 0;
  const seen = new Set();
  let pending = 0;

  for (const e of entries) {
    const id = e.id || '<missing id>';
    const expires = e.expires || e.until;
    if (!e.id) errors.push('entry without id');
    else if (seen.has(e.id)) errors.push(`${id}: duplicate deferral`);
    seen.add(e.id);

    if (!REASONS.includes(e.reason)) {
      errors.push(`${id}: reason "${e.reason}" not in [${REASONS.join(', ')}]`);
    } else if (PERMANENT_REASONS.has(e.reason)) {
      errors.push(`${id}: "${e.reason}" is permanent — move it to thumbnail_skip_allowlist.json`);
    }
    if (e.reason === 'gpu-capture-pending') pending++;

    if (e.failure_note !== undefined && typeof e.failure_note !== 'string') {
      for (const problem of validateFailureNote(e.failure_note)) errors.push(`${id}: ${problem}`);
    } else if (requiresFailureNote(e, baseIds) && typeof e.failure_note !== 'object') {
      errors.push(`${id}: a new deferral needs a failure_note { category, message, adapter, timestamp } (defer-thumbnail.js add --note=… )`);
    }

    if (!isoDate(e.deferred_at) || !isoDate(expires)) {
      errors.push(`${id}: deferred_at and expires must be YYYY-MM-DD`);
      continue;
    }
    if (expires < now) {
      expiredCount++;
      if (enforce) {
        errors.push(`${id}: expired ${expires} (today ${now}) — capture it or renew with a note`);
      } else if (baseExpiry && baseExpiry.get(e.id) !== expires) {
        const was = baseExpiry.has(e.id) ? `changed from ${baseExpiry.get(e.id)}` : 'new';
        errors.push(`${id}: expires ${expires} is already past (today ${now}) and is ${was} vs the base — do not commit a pre-expired deferral`);
      }
    } else {
      stillValid.push(expires);
      if (enforce && daysBetween(now, expires) <= EXPIRY_WARNING_DAYS) expiringSoon.push(expires);
    }
    if (daysBetween(e.deferred_at, expires) > MAX_DEFERRAL_DAYS) {
      errors.push(`${id}: expires ${expires} is more than ${MAX_DEFERRAL_DAYS} days after deferred_at ${e.deferred_at}`);
    }
    const renewals = Number(e.renewals || 0);
    if (renewals > MAX_RENEWALS_WITHOUT_NOTE && !failureNoteText(e.failure_note).trim()) {
      errors.push(`${id}: renewed ${renewals}x without a failure_note describing the captured failure`);
    }
  }

  if (pending > ratchet.maxGpuCapturePending) {
    errors.push(`gpu-capture-pending count ${pending} exceeds ratchet ${ratchet.maxGpuCapturePending}`);
  }
  const earliest = dates => dates.reduce((a, b) => (a < b ? a : b));
  if (expiringSoon.length) {
    warnings.push(`${expiringSoon.length} deferral(s) expire within ${EXPIRY_WARNING_DAYS} days (earliest ${earliest(expiringSoon)}, today ${now})`);
  }
  if (!enforce && expiredCount) {
    warnings.push(`${expiredCount} deferral(s) expired — the scheduled expiry job owns this; run verify:thumbs-deferrals --expiry`);
  }
  return { errors, warnings, nextExpiry: enforce && stillValid.length ? earliest(stillValid) : null };
}

/** Errors only; empty array means the deferral file is honest. */
function validateDeferrals(entries, opts) {
  return checkDeferrals(entries, opts).errors;
}

module.exports = {
  REASONS, FAILURE_CATEGORIES, FAILURE_NOTE_REQUIRED_FROM, PERMANENT_REASONS, MAX_DEFERRAL_DAYS, MAX_RENEWALS_WITHOUT_NOTE, EXPIRY_WARNING_DAYS, EXPIRY_MODES,
  DEFERRALS_PATH, RATCHET_PATH,
  today, isoDate, isoTimestamp, daysBetween, makeFailureNote, validateFailureNote, failureNoteText, requiresFailureNote, loadDeferralFile, loadRatchet, loadBaseDeferrals, checkDeferrals, validateDeferrals,
};
