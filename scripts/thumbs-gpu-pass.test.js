#!/usr/bin/env node
/**
 * Tests for the GPU capture pass: batching arithmetic, checkpoint/resume, timeouts, recycling,
 * Chromium flags, failure notes (scripts/lib/thumbnailGpuPass.js) and the orchestrator's planning
 * (scripts/thumbs-gpu-pass.js). No browser, no GPU.
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { describe, it, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');

const lib = require('./lib/thumbnailGpuPass');
const { validateFailureNote } = require('./lib/thumbnailDeferrals');

describe('batching arithmetic', () => {
  const shape = plan => plan.map(b => [b.index, b.start, b.end, b.size]);

  it('splits into full batches plus a remainder', () => {
    assert.deepEqual(shape(lib.planBatches(120, 50)), [[0, 0, 50, 50], [1, 50, 100, 50], [2, 100, 120, 20]]);
    assert.deepEqual(shape(lib.planBatches(101, 50)), [[0, 0, 50, 50], [1, 50, 100, 50], [2, 100, 101, 1]]);
  });

  it('an exact multiple has no empty trailing batch', () => {
    assert.deepEqual(shape(lib.planBatches(100, 50)), [[0, 0, 50, 50], [1, 50, 100, 50]]);
    assert.equal(lib.planBatches(100, 100).length, 1);
  });

  it('fewer items than a batch is one batch; nothing is no batch', () => {
    assert.deepEqual(shape(lib.planBatches(7, 50)), [[0, 0, 7, 7]]);
    assert.deepEqual(lib.planBatches(0, 50), []);
    assert.deepEqual(shape(lib.planBatches(1, 1)), [[0, 0, 1, 1]]);
  });

  it('batches tile the range exactly, whatever the size', () => {
    for (const total of [0, 1, 49, 50, 51, 99, 100, 1374]) {
      for (const size of [1, 7, 50, 80, 5000]) {
        const plan = lib.planBatches(total, size);
        assert.equal(plan.reduce((n, b) => n + b.size, 0), total, `${total}/${size}`);
        assert.equal(plan.length, Math.ceil(total / size), `${total}/${size}`);
        plan.forEach((b, i) => {
          assert.equal(b.index, i);
          assert.equal(b.start, i === 0 ? 0 : plan[i - 1].end);
          assert.ok(b.size >= 1 && b.size <= size);
        });
      }
    }
  });

  it('the default batch size is 50', () => {
    assert.equal(lib.DEFAULT_BATCH_SIZE, 50);
    assert.equal(lib.planBatches(120).length, 3);
  });

  it('rejects a bad total or batch size', () => {
    for (const bad of [0, -1, 2.5, NaN, '5']) assert.throws(() => lib.planBatches(10, bad), /batch size must be a positive integer/, String(bad));
    for (const bad of [-1, 1.5, NaN]) assert.throws(() => lib.planBatches(bad, 5), /total must be a non-negative integer/, String(bad));
  });

  it('chunkItems returns the items of each batch in order; selectBatch picks one by index', () => {
    const items = Array.from({ length: 7 }, (_, i) => `s${i}`);
    assert.deepEqual(lib.chunkItems(items, 3), [['s0', 's1', 's2'], ['s3', 's4', 's5'], ['s6']]);
    const plan = lib.planBatches(7, 3);
    assert.deepEqual(lib.selectBatch(plan, 2), { index: 2, start: 6, end: 7, size: 1 });
    assert.throws(() => lib.selectBatch(plan, 3), /batch 3 is outside 0\.\.2 \(3 batch\(es\)\)/);
    assert.throws(() => lib.selectBatch(plan, -1), RangeError);
    assert.throws(() => lib.selectBatch([], 0), /outside 0\.\.-1 \(0 batch\(es\)\)/);
  });
});

describe('checkpoint and resume', () => {
  let dir;
  let file;
  beforeEach(() => {
    dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gpu-pass-'));
    file = path.join(dir, 'sub', 'checkpoint.json');
  });
  afterEach(() => fs.rmSync(dir, { recursive: true, force: true }));

  it('records outcomes one by one and survives a reload', () => {
    assert.equal(lib.loadCheckpoint(file), null);
    lib.recordOutcome(file, 'a', 'captured', { adapter: 'nvidia | ada | RTX 4090' }, '2026-12-14T10:00:00.000Z');
    lib.recordOutcome(file, 'b', 'kept', {}, '2026-12-14T10:00:05.000Z');
    lib.recordOutcome(file, 'c', 'failed', { reason: 'black_frame' }, '2026-12-14T10:00:09.000Z');
    const cp = lib.loadCheckpoint(file);
    assert.equal(cp.version, 1);
    assert.deepEqual(Object.keys(cp.done), ['a', 'b', 'c']);
    assert.deepEqual(cp.done.a, { outcome: 'captured', at: '2026-12-14T10:00:00.000Z', adapter: 'nvidia | ada | RTX 4090' });
    assert.deepEqual(lib.summarizeCheckpoint(cp), { captured: 1, kept: 1, failed: 1 });
    assert.deepEqual(fs.readdirSync(path.dirname(file)), ['checkpoint.json'], 'no temp file left behind');
  });

  it('a later outcome for the same id replaces the earlier one', () => {
    lib.recordOutcome(file, 'a', 'failed', { reason: 'timeout' });
    lib.recordOutcome(file, 'a', 'captured');
    assert.deepEqual(lib.summarizeCheckpoint(lib.loadCheckpoint(file)), { captured: 1, kept: 0, failed: 0 });
  });

  it('resume skips finished shaders and recorded failures; --retry-failed brings failures back', () => {
    lib.recordOutcome(file, 'a', 'captured');
    lib.recordOutcome(file, 'b', 'kept');
    lib.recordOutcome(file, 'c', 'failed');
    const cp = lib.loadCheckpoint(file);
    const ids = ['a', 'b', 'c', 'd', 'e'];
    assert.deepEqual(lib.remainingAfter(ids, cp), ['d', 'e']);
    assert.deepEqual(lib.remainingAfter(ids, cp, { retryFailed: true }), ['c', 'd', 'e']);
    assert.deepEqual(lib.remainingAfter(ids, null), ids);
  });

  it('rejects unknown outcomes and files that are not checkpoints', () => {
    assert.throws(() => lib.recordOutcome(file, 'a', 'maybe'), /unknown outcome "maybe"/);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, JSON.stringify({ version: 2, done: {} }));
    assert.throws(() => lib.loadCheckpoint(file), /not a version-1 checkpoint/);
  });
});

describe('per-shader guard rails', () => {
  it('withTimeout passes a result through and rejects a hung promise with a "Timeout" message', async () => {
    assert.equal(await lib.withTimeout(Promise.resolve(42), 1000, 'fast'), 42);
    await assert.rejects(lib.withTimeout(new Promise(() => {}), 20, 'gen-slow'), /^Error: Timeout 20ms: gen-slow$/);
    await assert.rejects(lib.withTimeout(Promise.reject(new Error('boom')), 1000), /boom/);
  });

  it('a Timeout failure classifies as "timeout"', () => {
    const { classifyFailure } = require('./generate-shader-thumbnails');
    assert.equal(classifyFailure('Timeout 120000ms: gen-slow'), 'timeout');
  });

  it('shouldRecycle fires every N shaders and never when N is 0', () => {
    assert.equal(lib.shouldRecycle(49, 50), false);
    assert.equal(lib.shouldRecycle(50, 50), true);
    assert.equal(lib.shouldRecycle(51, 50), true);
    assert.equal(lib.shouldRecycle(10_000, 0), false);
    assert.equal(lib.shouldRecycle(50), true, 'default every = 50');
  });

  it('isDeviceLost recognises the device-lost messages the app logs', () => {
    assert.equal(lib.isDeviceLost(['[WebGPU] device-lost: destroyed']), true);
    assert.equal(lib.isDeviceLost(['GPU process crashed']), true);
    assert.equal(lib.isDeviceLost(['Uncaptured error: validation']), false);
    assert.equal(lib.isDeviceLost([]), false);
  });
});

describe('Chromium on a real GPU', () => {
  it('is the repo\'s own real-GPU flag set (src/utils/gpuLaunchArgs.ts) plus the sandbox switches', () => {
    const { buildGpuLaunchArgs } = require('../src/utils/gpuLaunchArgs.ts');
    for (const platform of ['linux', 'win32', 'darwin']) {
      assert.deepEqual(lib.gpuChromiumArgs(platform), [...buildGpuLaunchArgs(platform, true), '--no-sandbox', '--disable-gpu-sandbox'], platform);
    }
  });

  it('Linux gets Vulkan via ANGLE and the blocklist override; Windows and macOS keep their native backend', () => {
    const linux = lib.gpuChromiumArgs('linux');
    for (const flag of ['--enable-unsafe-webgpu', '--ignore-gpu-blocklist', '--use-angle=vulkan']) assert.ok(linux.includes(flag), flag);
    assert.ok(linux.some(f => /^--enable-features=.*Vulkan/.test(f)));
    for (const platform of ['win32', 'darwin']) {
      const args = lib.gpuChromiumArgs(platform);
      assert.ok(args.includes('--enable-unsafe-webgpu') && args.includes('--ignore-gpu-blocklist'));
      assert.ok(!args.some(a => /angle|Vulkan/.test(a)), platform);
    }
  });

  it('never selects a software adapter', () => {
    const { SWIFTSHADER_WEBGPU_ARGS } = require('./lib/swiftshaderArgs');
    const args = lib.gpuChromiumArgs('linux');
    for (const flag of SWIFTSHADER_WEBGPU_ARGS.filter(f => /swiftshader/i.test(f))) assert.ok(!args.includes(flag), flag);
  });

  it('a headed run on a Linux box with no desktop goes through xvfb-run', () => {
    const job = { command: 'node', args: ['scripts/generate-shader-thumbnails.js'] };
    const wrapped = lib.withDisplay(job, { platform: 'linux', env: {}, hasXvfb: true });
    assert.equal(wrapped.command, 'xvfb-run');
    assert.deepEqual(wrapped.args.slice(0, 1), ['-a']);
    assert.deepEqual(wrapped.args.slice(-2), ['node', 'scripts/generate-shader-thumbnails.js']);
    assert.equal(wrapped.virtualDisplay, true);
  });

  it('uses the real display when there is one, headless, or another OS; flags a missing xvfb', () => {
    const job = { command: 'node', args: ['x.js'] };
    for (const opts of [
      { platform: 'linux', env: { DISPLAY: ':0' }, hasXvfb: true },
      { platform: 'linux', env: { WAYLAND_DISPLAY: 'wayland-0' }, hasXvfb: true },
      { platform: 'linux', env: {}, hasXvfb: true, headless: true },
      { platform: 'win32', env: {}, hasXvfb: false },
      { platform: 'darwin', env: {}, hasXvfb: false },
    ]) {
      const wrapped = lib.withDisplay(job, opts);
      assert.equal(wrapped.command, 'node');
      assert.deepEqual(wrapped.args, ['x.js']);
      assert.equal(wrapped.virtualDisplay, false);
      assert.equal(wrapped.missingDisplay, false);
    }
    assert.equal(lib.withDisplay(job, { platform: 'linux', env: {}, hasXvfb: false }).missingDisplay, true);
  });
});

describe('failure notes', () => {
  const now = '2026-12-14T10:00:00.000Z';

  it('builds a valid { category, message, adapter, timestamp } from a generator failure', () => {
    const note = lib.failureNoteFor({ reason: 'black_frame', detail: 'meanLuminance=0.0000 activePixelRatio=0.0000' }, 'nvidia | ada | RTX 4090', now);
    assert.deepEqual(note, { category: 'black_frame', message: 'meanLuminance=0.0000 activePixelRatio=0.0000', adapter: 'nvidia | ada | RTX 4090', timestamp: now });
    assert.deepEqual(validateFailureNote(note), []);
  });

  it('maps reasons outside the category list to "unknown", keeps the first line only, and defaults the adapter to none', () => {
    const note = lib.failureNoteFor({ reason: 'cosmic_rays', detail: 'first line\nsecond line' }, '', now);
    assert.equal(note.category, 'unknown');
    assert.equal(note.message, 'first line');
    assert.equal(note.adapter, 'none');
    assert.equal(lib.categoryForReason('timeout'), 'timeout');
    assert.equal(lib.categoryForReason('transparent_frame'), 'transparent_frame');
  });

  it('falls back to the reason when there is no detail', () => {
    assert.equal(lib.failureNoteFor({ reason: 'capture_failed' }, 'x', now).message, 'capture_failed');
  });
});

// ── Orchestrator (scripts/thumbs-gpu-pass.js) ────────────────────────────────

const orchestrator = require('./thumbs-gpu-pass');

describe('orchestrator: arguments', () => {
  it('defaults to every state, 50 per batch, no cap', () => {
    const a = orchestrator.parseArgs([]);
    assert.deepEqual(a.only, ['deferred', 'swiftshader-failed', 'missing', 'stale']);
    assert.equal(a.batchSize, 50);
    assert.equal(a.limit, null);
    assert.equal(a.finalize, true);
    assert.equal(a.resume, false);
  });

  it('parses selection, batching and resume flags', () => {
    const a = orchestrator.parseArgs(['--only=missing,stale', '--category=glitch,liquid', '--batch-size=25', '--batch=3', '--limit=10', '--resume', '--retry-failed', '--dry-run', '--defer-failures', '--no-finalize']);
    assert.deepEqual(a.only, ['missing', 'stale']);
    assert.deepEqual(a.categories, ['glitch', 'liquid']);
    assert.equal(a.batchSize, 25);
    assert.equal(a.batch, 3);
    assert.equal(a.limit, 10);
    assert.ok(a.resume && a.retryFailed && a.dryRun && a.deferFailures);
    assert.equal(a.finalize, false);
  });

  it('forwards generator flags untouched', () => {
    const a = orchestrator.parseArgs(['--timeout=90', '--quality=high', '--determinism-check=3', '--allow-software-adapter', '--adapter=swiftshader']);
    assert.deepEqual(a.passthrough, ['--timeout=90', '--quality=high', '--determinism-check=3', '--allow-software-adapter', '--adapter=swiftshader']);
  });

  it('rejects unknown flags, states and bad numbers', () => {
    assert.throws(() => orchestrator.parseArgs(['--nope=1']), /unknown flag --nope/);
    assert.throws(() => orchestrator.parseArgs(['--only=missing,bogus']), /--only takes/);
    assert.throws(() => orchestrator.parseArgs(['--batch-size=0']), /--batch-size/);
    assert.throws(() => orchestrator.parseArgs(['--limit=0']), /--limit/);
    assert.throws(() => orchestrator.parseArgs(['--batch=-1']), /--batch/);
    assert.throws(() => orchestrator.parseArgs(['missing']), /unexpected argument/);
    assert.throws(() => orchestrator.parseArgs(['--only']), /needs a value/);
  });
});

describe('orchestrator: planning', () => {
  const entry = (id, state, category = 'glitch') => ({ id, state, category, reason: 'x' });
  const entries = [
    entry('d1', 'deferred'), entry('f1', 'swiftshader-failed'),
    entry('m1', 'missing'), entry('m2', 'missing', 'liquid'), entry('m3', 'missing'),
    entry('s1', 'stale'), entry('s2', 'stale', 'liquid'), entry('s3', 'stale'),
  ];
  const args = over => ({ ...orchestrator.parseArgs([]), ...over });

  it('covers the whole worklist in batches, in worklist order', () => {
    const p = orchestrator.planPass({ entries, args: args({ batchSize: 3 }) });
    assert.equal(p.selected.length, 8);
    assert.deepEqual(p.batches.map(b => b.ids), [['d1', 'f1', 'm1'], ['m2', 'm3', 's1'], ['s2', 's3']]);
    assert.deepEqual(p.batches.map(b => b.size), [3, 3, 2]);
  });

  it('narrows by state, category, ids and limit', () => {
    assert.deepEqual(orchestrator.planPass({ entries, args: args({ only: ['missing'] }) }).selected, ['m1', 'm2', 'm3']);
    assert.deepEqual(orchestrator.planPass({ entries, args: args({ only: ['missing', 'stale'], categories: ['liquid'] }) }).selected, ['m2', 's2']);
    assert.deepEqual(orchestrator.planPass({ entries, args: args({ ids: ['s3', 'd1'] }) }).selected, ['d1', 's3']);
    assert.deepEqual(orchestrator.planPass({ entries, args: args({ limit: 2 }) }).selected, ['d1', 'f1']);
  });

  it('--batch=I runs one batch of the full plan, numbered as in the plan', () => {
    const p = orchestrator.planPass({ entries, args: args({ batchSize: 3, batch: 1 }) });
    assert.equal(p.plan.length, 3);
    assert.equal(p.batches.length, 1);
    assert.equal(p.batches[0].index, 1);
    assert.deepEqual(p.batches[0].ids, ['m2', 'm3', 's1']);
    assert.throws(() => orchestrator.planPass({ entries, args: args({ batchSize: 3, batch: 3 }) }), /outside 0\.\.2/);
  });

  it('--resume skips finished shaders and failed ones unless --retry-failed', () => {
    const cp = { version: 1, started_at: 'x', adapter: null, done: { d1: { outcome: 'captured' }, f1: { outcome: 'failed' }, m1: { outcome: 'kept' } } };
    const resumed = orchestrator.planPass({ entries, args: args({ resume: true }), checkpoint: cp });
    assert.deepEqual(resumed.remaining, ['m2', 'm3', 's1', 's2', 's3']);
    assert.equal(resumed.skipped, 3);
    const retried = orchestrator.planPass({ entries, args: args({ resume: true, retryFailed: true }), checkpoint: cp });
    assert.deepEqual(retried.remaining, ['f1', 'm2', 'm3', 's1', 's2', 's3']);
    // Without --resume the checkpoint is ignored.
    assert.equal(orchestrator.planPass({ entries, args: args({}), checkpoint: cp }).skipped, 0);
  });

  it('plans nothing for an empty selection', () => {
    const p = orchestrator.planPass({ entries, args: args({ ids: ['nope'] }) });
    assert.deepEqual(p.batches, []);
  });

  it('builds one generator process per batch with the checkpoint and its own report', () => {
    const p = orchestrator.planPass({ entries, args: args({ batchSize: 3 }) });
    const argv = orchestrator.generatorArgs(args({ batchSize: 3, passthrough: ['--timeout=90'], port: 4100 }), p.batches[1]);
    assert.ok(argv[0].endsWith('generate-shader-thumbnails.js'));
    for (const flag of ['--gpu-pass', '--engine=app', '--category=all-catalog', '--ids=m2,m3,s1', '--timeout=90', '--port=4100']) assert.ok(argv.includes(flag), flag);
    assert.ok(argv.some(a => a.startsWith('--checkpoint=') && a.endsWith('thumbnail-gpu-checkpoint.json')));
    assert.ok(argv.some(a => a.startsWith('--report=') && a.endsWith('failures-001.json')));
  });
});

describe('orchestrator: failure reports and deferrals', () => {
  let dir;
  const note = (category, message) => ({ category, message, adapter: 'nvidia ada', timestamp: '2026-12-14T10:00:00.000Z' });
  beforeEach(() => { dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gpu-pass-orch-')); });
  afterEach(() => { fs.rmSync(dir, { recursive: true, force: true }); });

  it('merges per-batch reports: counters summed, failures concatenated', () => {
    fs.writeFileSync(path.join(dir, 'failures-000.json'), JSON.stringify({ summary: { black_frame: 1, kept: 2 }, failures: [{ id: 'a' }] }));
    fs.writeFileSync(path.join(dir, 'failures-001.json'), JSON.stringify({ summary: { black_frame: 2 }, failures: [{ id: 'b' }, { id: 'c' }] }));
    const merged = orchestrator.mergeBatchReports(dir);
    assert.deepEqual(merged.summary, { black_frame: 3, kept: 2 });
    assert.deepEqual(merged.failures.map(f => f.id), ['a', 'b', 'c']);
    assert.deepEqual(orchestrator.mergeBatchReports(path.join(dir, 'missing')), { summary: {}, failures: [] });
  });

  function fixture() {
    const listsDir = path.join(dir, 'lists');
    fs.mkdirSync(listsDir);
    fs.writeFileSync(path.join(listsDir, 'all.json'), JSON.stringify([{ id: 'a' }, { id: 'b' }, { id: 'c' }]));
    const paths = { deferrals: path.join(dir, 'deferrals.json'), ratchet: path.join(dir, 'ratchet.json'), allowlist: path.join(dir, 'allow.json'), listsDir };
    const row = (id, reason) => ({ id, added_by: 'defer-thumbnail', deferred_at: '2026-12-01', expires: '2026-12-31', reason, failure_note: note('no-gpu', 'needs a GPU') });
    fs.writeFileSync(paths.deferrals, JSON.stringify({ entries: [row('a', 'gpu-capture-pending'), row('b', 'gpu-capture-pending')] }));
    fs.writeFileSync(paths.ratchet, JSON.stringify({ maxGpuCapturePending: 2 }));
    return paths;
  }

  it('removes the deferrals of captured shaders and lowers the ratchet', () => {
    const paths = fixture();
    const out = orchestrator.pruneDeferrals(['a', 'zzz'], { paths, log: () => {} });
    assert.deepEqual(out.removed, ['a']);
    assert.deepEqual(JSON.parse(fs.readFileSync(paths.deferrals, 'utf8')).entries.map(e => e.id), ['b']);
    assert.equal(JSON.parse(fs.readFileSync(paths.ratchet, 'utf8')).maxGpuCapturePending, 1);
  });

  it('prunes nothing when no captured shader was deferred', () => {
    const paths = fixture();
    assert.deepEqual(orchestrator.pruneDeferrals(['c'], { paths, log: () => {} }).removed, []);
    assert.equal(JSON.parse(fs.readFileSync(paths.deferrals, 'utf8')).entries.length, 2);
  });

  it('defers a failure only with its failure_note, and only once', () => {
    const paths = fixture();
    const failures = [
      { id: 'c', reason: 'black_frame', failure_note: note('black_frame', 'meanLuminance=0') },
      { id: 'a', reason: 'black_frame', failure_note: note('black_frame', 'already deferred') },
      { id: 'b', reason: 'black_frame' },
      { id: '*', reason: 'gpu_unavailable', failure_note: note('gpu_unavailable', 'no adapter') },
    ];
    const out = orchestrator.deferFailures(failures, { paths, log: () => {}, nowIso: '2026-12-14T10:00:00.000Z' });
    assert.deepEqual(out.added, ['c']);
    const written = JSON.parse(fs.readFileSync(paths.deferrals, 'utf8')).entries.find(e => e.id === 'c');
    assert.equal(written.reason, 'other');
    assert.deepEqual(validateFailureNote(written.failure_note), []);
    assert.equal(written.failure_note.category, 'black_frame');
    assert.equal(written.failure_note.adapter, 'nvidia ada');
  });
});
