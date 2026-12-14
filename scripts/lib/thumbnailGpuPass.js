/**
 * Pure helpers of the GPU capture pass (scripts/thumbs-gpu-pass.js drives them; the per-shader work
 * is in scripts/generate-shader-thumbnails.js --gpu-pass): batching, the resume checkpoint, the
 * per-shader timeout, Chromium flags for a real GPU, failure notes. No browser, no disk beyond the
 * checkpoint file.
 */
const fs = require('fs');
const path = require('path');
const { FAILURE_CATEGORIES, makeFailureNote } = require('./thumbnailDeferrals');

/** Exit codes shared by the generator (per batch) and the orchestrator. */
const EXIT = { OK: 0, FATAL: 1, FAILURES: 2, SOFTWARE_ADAPTER: 3 };

const DEFAULT_BATCH_SIZE = 50;
const DEFAULT_RECYCLE_EVERY = 50;
const DEFAULT_SHADER_TIMEOUT_SEC = 120;
const DEFAULT_SEED = 1337;
/** Fixed virtual clock: every rendered frame advances the simulation by exactly 1/60 s. */
const DETERMINISTIC_FPS = 60;
/** The deterministic render edge (px); the PNG is downsampled from it to --size. */
const DETERMINISTIC_RENDER_SIZE = 512;

// ── Batching ─────────────────────────────────────────────────────────────────

/**
 * Split `total` items into batches of at most `batchSize`.
 * @returns {Array<{ index: number, start: number, end: number, size: number }>} `end` is exclusive.
 */
function planBatches(total, batchSize = DEFAULT_BATCH_SIZE) {
  if (!Number.isInteger(total) || total < 0) throw new RangeError(`total must be a non-negative integer (got ${total})`);
  if (!Number.isInteger(batchSize) || batchSize < 1) throw new RangeError(`batch size must be a positive integer (got ${batchSize})`);
  const batches = [];
  for (let start = 0, index = 0; start < total; start += batchSize, index++) {
    const end = Math.min(start + batchSize, total);
    batches.push({ index, start, end, size: end - start });
  }
  return batches;
}

/** The items of each batch, in order. */
function chunkItems(items, batchSize = DEFAULT_BATCH_SIZE) {
  return planBatches(items.length, batchSize).map(b => items.slice(b.start, b.end));
}

/** One batch of a plan by 0-based index (the farm's matrix runs one index per job). */
function selectBatch(plan, index) {
  if (!Number.isInteger(index) || index < 0 || index >= plan.length) {
    throw new RangeError(`batch ${index} is outside 0..${plan.length - 1} (${plan.length} batch(es))`);
  }
  return plan[index];
}

// ── Checkpoint ───────────────────────────────────────────────────────────────

/** outcome: 'captured' (new PNG written), 'kept' (recapture matched the old PNG; only source_hash moved), 'failed'. */
const OUTCOMES = ['captured', 'kept', 'failed'];

function emptyCheckpoint({ startedAt = new Date().toISOString(), adapter = null } = {}) {
  return { version: 1, started_at: startedAt, adapter, done: {} };
}

function loadCheckpoint(file) {
  if (!fs.existsSync(file)) return null;
  const cp = JSON.parse(fs.readFileSync(file, 'utf8'));
  if (cp.version !== 1 || typeof cp.done !== 'object' || cp.done === null) throw new Error(`${file} is not a version-1 checkpoint`);
  return cp;
}

/** Atomic write: an interrupted run never leaves half a checkpoint. */
function saveCheckpoint(file, checkpoint) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.${process.pid}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(checkpoint, null, 2) + '\n');
  fs.renameSync(tmp, file);
}

/** Record one shader's outcome in the file (read-modify-write: batches run as separate processes). */
function recordOutcome(file, id, outcome, extra = {}, now = new Date().toISOString()) {
  if (!OUTCOMES.includes(outcome)) throw new Error(`unknown outcome "${outcome}" (use ${OUTCOMES.join(', ')})`);
  const checkpoint = loadCheckpoint(file) || emptyCheckpoint({ startedAt: now });
  checkpoint.done[id] = { outcome, at: now, ...extra };
  saveCheckpoint(file, checkpoint);
  return checkpoint;
}

/** Ids still to do. A recorded failure is skipped unless `retryFailed` (it would only fail the same way). */
function remainingAfter(ids, checkpoint, { retryFailed = false } = {}) {
  if (!checkpoint) return [...ids];
  return ids.filter(id => {
    const done = checkpoint.done[id];
    if (!done) return true;
    return retryFailed && done.outcome === 'failed';
  });
}

function summarizeCheckpoint(checkpoint) {
  const counts = { captured: 0, kept: 0, failed: 0 };
  for (const rec of Object.values((checkpoint && checkpoint.done) || {})) counts[rec.outcome]++;
  return counts;
}

// ── Per-shader guard rails ───────────────────────────────────────────────────

/** Reject after `ms` so one wedged shader cannot hold the pass; the message names "Timeout" (classifyFailure → timeout). */
function withTimeout(promise, ms, label = 'operation') {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error(`Timeout ${ms}ms: ${label}`)), ms);
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
}

/** True once `shadersSinceOpen` shaders ran on the current page: time for a fresh page / context. */
const shouldRecycle = (shadersSinceOpen, every = DEFAULT_RECYCLE_EVERY) => every > 0 && shadersSinceOpen >= every;

/** The device was lost (driver reset, TDR, GPU process crash). */
const isDeviceLost = messages => messages.some(m => /device[-_ ]?lost|GPU process (crashed|exited)|context lost/i.test(m));

// ── Chromium on a real GPU ───────────────────────────────────────────────────

/**
 * Flags for a hardware WebGPU adapter: the repo's own real-GPU set (src/utils/gpuLaunchArgs.ts, the one
 * the `gpu-golden` Playwright project and gpu-required.yml run with: unsafe-webgpu, blocklist override,
 * ANGLE-on-Vulkan on Linux), plus the sandbox switches a CI/VM user needs. None of it selects a
 * software adapter: the pass asserts the adapter instead of trusting the flags.
 */
function gpuChromiumArgs(platform = process.platform) {
  // Node >= 24 (package.json "engines") loads the .ts file directly: one source of truth for the flags.
  const { buildGpuLaunchArgs } = require('../../src/utils/gpuLaunchArgs.ts');
  return [...buildGpuLaunchArgs(platform, true), '--no-sandbox', '--disable-gpu-sandbox'];
}

/**
 * Headless Chromium can hand a GPU box black frames; headed under a virtual display is the safe path
 * on a Linux machine with no desktop session. Returns the command + args to spawn.
 */
function withDisplay({ command, args }, { platform = process.platform, env = process.env, hasXvfb = false, headless = false } = {}) {
  const needsDisplay = platform === 'linux' && !headless && !env.DISPLAY && !env.WAYLAND_DISPLAY;
  if (needsDisplay && hasXvfb) return { command: 'xvfb-run', args: ['-a', '--server-args=-screen 0 1280x1024x24', command, ...args], virtualDisplay: true };
  return { command, args, virtualDisplay: false, missingDisplay: needsDisplay && !hasXvfb };
}

// ── Failure notes ────────────────────────────────────────────────────────────

const categoryForReason = reason => (FAILURE_CATEGORIES.includes(reason) ? reason : 'unknown');

/** `{ category, message, adapter, timestamp }` for a generator failure `{ reason, detail }`. */
function failureNoteFor({ reason, detail }, adapter, now = new Date().toISOString()) {
  const message = String(detail || reason || 'capture failed').split('\n')[0].slice(0, 300);
  return makeFailureNote({ category: categoryForReason(reason), message, adapter: adapter || 'none', now });
}

module.exports = {
  EXIT, DEFAULT_BATCH_SIZE, DEFAULT_RECYCLE_EVERY, DEFAULT_SHADER_TIMEOUT_SEC, DEFAULT_SEED, DETERMINISTIC_FPS, DETERMINISTIC_RENDER_SIZE,
  OUTCOMES, planBatches, chunkItems, selectBatch,
  emptyCheckpoint, loadCheckpoint, saveCheckpoint, recordOutcome, remainingAfter, summarizeCheckpoint,
  withTimeout, shouldRecycle, isDeviceLost, gpuChromiumArgs, withDisplay, categoryForReason, failureNoteFor,
};
