#!/usr/bin/env node
/**
 * thumbs-gpu-pass.js — capture the GPU worklist on a real GPU, in batches, with resume.
 *
 *   npm run build                       # once; or pass --build
 *   npm run thumbs:gpu-pass             # every worklist state, 50 shaders per Chromium process
 *   npm run thumbs:gpu-pass -- --only=missing --batch-size=25
 *   npm run thumbs:gpu-pass -- --dry-run
 *
 * What it does (docs/THUMBNAIL_PIPELINE.md, "GPU capture pass"):
 *   1. builds the worklist (scripts/thumbs-coverage-snapshot.js) and narrows it with --only / --category /
 *      --ids / --limit;
 *   2. splits it into batches; each batch is one `generate-shader-thumbnails.js --gpu-pass` process, so a
 *      crashed or wedged browser costs at most one batch, and every shader is checkpointed;
 *   3. each process refuses a software adapter (SwiftShader, llvmpipe, Lavapipe, WARP): exit 3 stops the
 *      whole pass at once, nothing is captured;
 *   4. merges the batches' failure reports (each failure carries a failure_note) into
 *      reports/thumbnail-failures.json, prunes the deferrals of shaders that now have a healthy PNG and
 *      lowers the gpu-capture-pending ratchet, optionally defers the failures (--defer-failures).
 *
 * Interrupted? Run it again with --resume: finished shaders are skipped (--retry-failed tries the failed
 * ones again). Exit: 0 all captured, 2 some shaders failed (see the failure report), 3 software adapter,
 * 1 anything else (the checkpoint is kept).
 *
 * It writes PNGs, public/thumbnails/manifest.json, reports/thumbnail_deferrals.json and the ratchet. Before
 * committing run `npm run generated:restore` (the build rewrites bot-owned files).
 */
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');
const { snapshot, toReport, formatSummary } = require('./thumbs-coverage-snapshot');
const { filterWorklist, STATES } = require('./lib/thumbnailWorklist');
const gpuPass = require('./lib/thumbnailGpuPass');
const { loadDeferralFile, today } = require('./lib/thumbnailDeferrals');
const defer = require('./defer-thumbnail');

const ROOT = path.join(__dirname, '..');
const REPORTS = path.join(ROOT, 'reports');
const PATHS = {
  worklist: path.join(REPORTS, 'thumbnail-gpu-worklist.json'),
  checkpoint: path.join(REPORTS, 'thumbnail-gpu-checkpoint.json'),
  summary: path.join(REPORTS, 'thumbnail-gpu-summary.json'),
  failures: path.join(REPORTS, 'thumbnail-failures.json'),
  batches: path.join(REPORTS, 'thumbnail-gpu-batches'),
  build: path.join(ROOT, 'build', 'index.html'),
  generator: path.join(__dirname, 'generate-shader-thumbnails.js'),
};

const BOOLEAN_FLAGS = new Set(['resume', 'retry-failed', 'dry-run', 'build', 'defer-failures', 'no-finalize', 'allow-software-adapter']);
/** Forwarded to every generator process as given. */
const PASSTHROUGH = new Set([
  'quality', 'size', 'frames', 'timeout', 'recycle-every', 'headless', 'seed', 'diff-gate', 'diff-mean', 'diff-p95',
  'history-frames', 'sim-frames', 'determinism-check', 'allow-software-adapter', 'adapter', 'viewport', 'render-scale', 'deterministic', 'chromium-path',
]);
const VALUE_FLAGS = new Set(['only', 'category', 'ids', 'limit', 'batch-size', 'batch', 'worklist', 'port', 'report', ...PASSTHROUGH]);

function parseArgs(argv) {
  const out = {
    only: [...STATES], categories: null, ids: null, limit: null, batchSize: gpuPass.DEFAULT_BATCH_SIZE, batch: null,
    resume: false, retryFailed: false, dryRun: false, build: false, deferFailures: false, finalize: true,
    port: null, report: PATHS.failures, passthrough: [],
  };
  for (const arg of argv) {
    if (!arg.startsWith('--')) throw new Error(`unexpected argument "${arg}"`);
    const eq = arg.indexOf('=');
    const key = eq >= 0 ? arg.slice(2, eq) : arg.slice(2);
    const val = eq >= 0 ? arg.slice(eq + 1) : null;
    if (BOOLEAN_FLAGS.has(key) && val === null) {
      if (key === 'resume') out.resume = true;
      else if (key === 'retry-failed') out.retryFailed = true;
      else if (key === 'dry-run') out.dryRun = true;
      else if (key === 'build') out.build = true;
      else if (key === 'defer-failures') out.deferFailures = true;
      else if (key === 'no-finalize') out.finalize = false;
      if (PASSTHROUGH.has(key)) out.passthrough.push(`--${key}`);
      continue;
    }
    if (!VALUE_FLAGS.has(key) && !PASSTHROUGH.has(key)) throw new Error(`unknown flag --${key}`);
    if (val === null && !PASSTHROUGH.has(key)) throw new Error(`--${key} needs a value (--${key}=…)`);
    if (key === 'only') {
      out.only = val.split(',').map(s => s.trim()).filter(Boolean);
      const bad = out.only.filter(s => !STATES.includes(s));
      if (bad.length || !out.only.length) throw new Error(`--only takes ${STATES.join(', ')} (got "${val}")`);
    } else if (key === 'category') out.categories = val.split(',').map(s => s.trim()).filter(Boolean);
    else if (key === 'ids') out.ids = val.split(',').map(s => s.trim()).filter(Boolean);
    else if (key === 'limit') out.limit = parseInt(val, 10);
    else if (key === 'batch-size') out.batchSize = parseInt(val, 10);
    else if (key === 'batch') out.batch = parseInt(val, 10);
    else if (key === 'port') out.port = parseInt(val, 10);
    else if (key === 'report') out.report = path.resolve(val);
    else if (key === 'worklist') out.worklist = path.resolve(val);
    else out.passthrough.push(val === null ? `--${key}` : `--${key}=${val}`);
  }
  if (!Number.isInteger(out.batchSize) || out.batchSize < 1) throw new Error('--batch-size must be a positive integer');
  if (out.limit !== null && !(Number.isInteger(out.limit) && out.limit >= 1)) throw new Error('--limit must be a positive integer');
  if (out.batch !== null && !(Number.isInteger(out.batch) && out.batch >= 0)) throw new Error('--batch must be a 0-based batch index');
  return out;
}

/**
 * The shader ids to capture and how they split into batches. Pure: the worklist and checkpoint are inputs.
 * With --batch=I the plan still covers the whole selection (so the numbering matches every other job)
 * and only batch I is returned in `run`.
 */
function planPass({ entries, args, checkpoint = null }) {
  const filtered = filterWorklist(entries, { states: args.only, categories: args.categories, ids: args.ids });
  const limited = args.limit ? filtered.slice(0, args.limit) : filtered;
  const ids = limited.map(e => e.id);
  const remaining = args.resume ? gpuPass.remainingAfter(ids, checkpoint, { retryFailed: args.retryFailed }) : ids;
  const plan = gpuPass.planBatches(remaining.length, args.batchSize);
  const run = args.batch === null ? plan : [gpuPass.selectBatch(plan, args.batch)];
  return {
    selected: ids,
    remaining,
    plan,
    batches: run.map(b => ({ ...b, ids: remaining.slice(b.start, b.end) })),
    skipped: ids.length - remaining.length,
  };
}

function generatorArgs(args, batch) {
  return [
    PATHS.generator,
    '--engine=app', '--category=all-catalog', '--gpu-pass',
    `--ids=${batch.ids.join(',')}`,
    `--checkpoint=${PATHS.checkpoint}`,
    `--report=${path.join(PATHS.batches, `failures-${String(batch.index).padStart(3, '0')}.json`)}`,
    ...(args.port ? [`--port=${args.port}`] : []),
    ...args.passthrough,
  ];
}

const hasCommand = name => spawnSync(process.platform === 'win32' ? 'where' : 'which', [name], { stdio: 'ignore' }).status === 0;

function runBatch(args, batch, { headless }) {
  const job = gpuPass.withDisplay(
    { command: process.execPath, args: generatorArgs(args, batch) },
    { hasXvfb: process.platform === 'linux' && hasCommand('xvfb-run'), headless },
  );
  if (job.missingDisplay) {
    // Never silently: say what changed. Headless can hand a GPU box black frames; the pixel gate rejects those.
    console.warn('[gpu-pass] no display and no xvfb-run: Chromium runs headless (install xvfb, or run on a desktop session)');
    job.args.push('--headless');
  }
  return spawnSync(job.command, job.args, { cwd: ROOT, stdio: 'inherit', env: process.env });
}

function readJson(file, fallback) {
  return fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : fallback;
}

/** Merge the per-batch failure reports (summary counters summed, failures concatenated). */
function mergeBatchReports(dir) {
  const merged = { summary: {}, failures: [] };
  if (!fs.existsSync(dir)) return merged;
  for (const file of fs.readdirSync(dir).filter(f => f.endsWith('.json')).sort()) {
    const report = readJson(path.join(dir, file), null);
    if (!report) continue;
    for (const [k, v] of Object.entries(report.summary || {})) merged.summary[k] = (merged.summary[k] || 0) + v;
    merged.failures.push(...(report.failures || []));
  }
  return merged;
}

/** Drop deferrals of shaders that now have a healthy PNG; lower the ratchet to the new pending count. */
function pruneDeferrals(capturedIds, { dryRun = false, log = console.log, paths } = {}) {
  const deferred = new Set(loadDeferralFile(paths && paths.deferrals).map(e => e.id));
  const ids = capturedIds.filter(id => deferred.has(id));
  if (!ids.length) return { removed: [] };
  const flags = dryRun ? ['--dry-run'] : [];
  defer.run(['remove', ...ids, ...flags], { log, paths });
  defer.run(['ratchet', ...flags], { log, paths });
  return { removed: ids };
}

/** Defer failed shaders that have no deferral, each with its failure_note. Never throws for one id. */
function deferFailures(failures, { dryRun = false, log = console.log, paths, nowIso } = {}) {
  const deferred = new Set(loadDeferralFile(paths && paths.deferrals).map(e => e.id));
  const added = [];
  const refused = [];
  for (const f of failures) {
    if (!f.id || f.id === '*' || deferred.has(f.id) || !f.failure_note) continue;
    const note = f.failure_note;
    try {
      defer.run([
        'add', f.id, '--reason=other', `--note=${note.message}`,
        `--failure-category=${note.category}`, `--adapter=${note.adapter}`, ...(dryRun ? ['--dry-run'] : []),
      ], { log, paths, nowIso });
      added.push(f.id);
      deferred.add(f.id);
    } catch (err) {
      refused.push(`${f.id}: ${err.message}`);
    }
  }
  return { added, refused };
}

function main(argv = process.argv.slice(2)) {
  const args = parseArgs(argv);
  const now = today();

  const listed = args.worklist ? readJson(args.worklist, null) : null;
  if (args.worklist && !listed) throw new Error(`no worklist at ${args.worklist}`);
  const report = listed || toReport(snapshot({ now }));
  if (!listed) {
    fs.mkdirSync(REPORTS, { recursive: true });
    fs.writeFileSync(PATHS.worklist, JSON.stringify(report, null, 2) + '\n');
  }
  console.log(formatSummary(report));

  let checkpoint = null;
  if (args.resume) {
    checkpoint = gpuPass.loadCheckpoint(PATHS.checkpoint);
    if (!checkpoint) console.log('[gpu-pass] --resume: no checkpoint, starting from the top of the worklist');
  } else if (!args.dryRun && fs.existsSync(PATHS.checkpoint)) {
    fs.rmSync(PATHS.checkpoint);
  }
  const { selected, remaining, plan, batches, skipped } = planPass({ entries: report.entries, args, checkpoint });

  const byState = {};
  for (const e of report.entries) if (remaining.includes(e.id)) byState[e.state] = (byState[e.state] || 0) + 1;
  console.log(
    `[gpu-pass] ${selected.length} selected (${args.only.join(', ')}), ${skipped} already done, ${remaining.length} to capture ` +
    `in ${plan.length} batch(es) of up to ${args.batchSize}` +
    (args.batch !== null ? `; running batch ${args.batch} only` : '') +
    (Object.keys(byState).length ? `; ${Object.entries(byState).map(([s, n]) => `${s} ${n}`).join(', ')}` : ''),
  );
  if (args.dryRun) {
    for (const b of plan) console.log(`  batch ${b.index}: shaders ${b.start}..${b.end - 1} (${b.size})`);
    return gpuPass.EXIT.OK;
  }
  if (!batches.length) {
    console.log('[gpu-pass] nothing to capture.');
    return gpuPass.EXIT.OK;
  }

  if (!fs.existsSync(PATHS.build)) {
    if (!args.build) throw new Error(`missing ${PATHS.build}: run "npm run build" first (or pass --build)`);
  }
  if (args.build) {
    const built = spawnSync('npm', ['run', 'build'], { cwd: ROOT, stdio: 'inherit', shell: process.platform === 'win32' });
    if (built.status !== 0) throw new Error('npm run build failed');
  }

  fs.rmSync(PATHS.batches, { recursive: true, force: true });
  fs.mkdirSync(PATHS.batches, { recursive: true });
  const startedAt = new Date().toISOString();
  const headless = args.passthrough.includes('--headless') || args.passthrough.includes('--headless=true');

  let aborted = null;
  for (const batch of batches) {
    console.log(`\n[gpu-pass] batch ${batch.index + 1}/${plan.length}: ${batch.size} shader(s)`);
    const result = runBatch(args, batch, { headless });
    if (result.status === gpuPass.EXIT.OK || result.status === gpuPass.EXIT.FAILURES) continue;
    aborted = result.status === gpuPass.EXIT.SOFTWARE_ADAPTER
      ? { code: gpuPass.EXIT.SOFTWARE_ADAPTER, why: 'the adapter is software: this is not a GPU pass' }
      : { code: gpuPass.EXIT.FATAL, why: `batch ${batch.index} exited ${result.status ?? result.signal}` };
    break;
  }

  const done = gpuPass.loadCheckpoint(PATHS.checkpoint);
  const ranIds = new Set(batches.flatMap(b => b.ids));
  const outcomes = { captured: [], kept: [], failed: [] };
  for (const [id, rec] of Object.entries((done && done.done) || {})) if (ranIds.has(id)) outcomes[rec.outcome].push(id);

  const merged = mergeBatchReports(PATHS.batches);
  const ranFailures = merged.failures.filter(f => ranIds.has(f.id) || f.id === '*');
  if (ranFailures.length) {
    fs.writeFileSync(args.report, JSON.stringify({
      generated_at: new Date().toISOString(), engine: 'app', mode: 'gpu-pass', summary: merged.summary, failures: ranFailures,
    }, null, 2) + '\n');
  }

  let pruned = { removed: [] };
  let deferred = { added: [], refused: [] };
  if (args.finalize) {
    // Shaders that captured before an abort still have a healthy PNG: their deferrals go either way.
    pruned = pruneDeferrals([...outcomes.captured, ...outcomes.kept]);
    // Deferring a failure is a judgement about a finished pass; never after an abort.
    if (args.deferFailures && !aborted) deferred = deferFailures(ranFailures);
  }

  const summary = {
    started_at: startedAt,
    finished_at: new Date().toISOString(),
    aborted,
    selected: selected.length,
    ran: ranIds.size,
    captured: outcomes.captured.length,
    kept: outcomes.kept.length,
    failed: outcomes.failed.length,
    deferrals_removed: pruned.removed.length,
    deferrals_added: deferred.added.length,
    failures: ranFailures.filter(f => f.id !== '*').map(f => ({ id: f.id, reason: f.reason, failure_note: f.failure_note })),
  };
  fs.writeFileSync(PATHS.summary, JSON.stringify(summary, null, 2) + '\n');

  console.log('\n[gpu-pass] ' + (aborted ? `ABORTED: ${aborted.why}` : 'finished'));
  console.log(`[gpu-pass] captured ${summary.captured}, kept ${summary.kept} (unchanged), failed ${summary.failed} of ${ranIds.size}`);
  if (pruned.removed.length) console.log(`[gpu-pass] ${pruned.removed.length} deferral(s) removed, ratchet lowered`);
  if (deferred.added.length) console.log(`[gpu-pass] ${deferred.added.length} failure(s) deferred with a failure_note`);
  for (const r of deferred.refused) console.log(`[gpu-pass] not deferred: ${r}`);
  if (summary.failed) {
    console.log(`[gpu-pass] failures: ${path.relative(ROOT, args.report)}`);
    for (const f of summary.failures.slice(0, 20)) console.log(`  ${f.id}  ${f.failure_note.category}: ${f.failure_note.message}`);
    if (!args.deferFailures) console.log('[gpu-pass] triage each failure, then defer it (node scripts/defer-thumbnail.js add …) or rerun with --defer-failures');
  }
  if (aborted) console.log('[gpu-pass] progress is checkpointed: fix the cause and run again with --resume');
  else console.log('[gpu-pass] next: review the PNGs, `npm run generated:restore`, commit PNGs + public/thumbnails/manifest.json + the deferral files');

  if (aborted) return aborted.code;
  return summary.failed ? gpuPass.EXIT.FAILURES : gpuPass.EXIT.OK;
}

if (require.main === module) {
  try {
    process.exitCode = main();
  } catch (err) {
    console.error(`[gpu-pass] ${err.message}`);
    process.exitCode = gpuPass.EXIT.FATAL;
  }
}

module.exports = { parseArgs, planPass, generatorArgs, mergeBatchReports, pruneDeferrals, deferFailures, PATHS };
