#!/usr/bin/env node
/**
 * thumbs-coverage-snapshot.js — which shaders still need a real-GPU thumbnail capture, and why.
 *
 *   npm run thumbs:coverage-snapshot [-- --out=<file>] [--audit] [--json] [--list=<n>]
 *
 * Writes reports/thumbnail-gpu-worklist.json: `{ id, state, reason, category, traits }` for every
 * eligible shader that is not healthy-and-fresh. States (scripts/lib/thumbnailWorklist.js):
 * deferred, swiftshader-failed, missing, stale. Reads the shader lists, public/thumbnails (PNGs +
 * manifest), the shaders' current source hashes, reports/thumbnail_deferrals.json,
 * reports/thumbnail-failures.json and the integrity audit. Nothing is rendered and nothing but the
 * worklist is written (`--audit` first re-runs scripts/audit_thumbnail_integrity.py, which rewrites
 * reports/thumbnail_integrity_audit.json and public/thumbnails/unhealthy.json). No GPU, no browser.
 *
 * The worklist is a per-run file (gitignored); `npm run thumbs:gpu-pass` builds it itself.
 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { loadAllCatalogShaders } = require('./lib/thumbnailCatalog');
const { loadThumbnailSkipIds } = require('./lib/thumbnailSkipAllowlist');
const { loadDeferralFile, today } = require('./lib/thumbnailDeferrals');
const { createHashContext, computeSourceHash } = require('./lib/shaderSourceHash');
const { buildWorklist, STATES } = require('./lib/thumbnailWorklist');
const { isIntegrityCurrent } = require('./check-thumbnail-coverage');

const ROOT = path.join(__dirname, '..');
const DEFAULT_PATHS = {
  lists: path.join(ROOT, 'public', 'shader-lists'),
  thumbs: path.join(ROOT, 'public', 'thumbnails'),
  integrity: path.join(ROOT, 'reports', 'thumbnail_integrity_audit.json'),
  failures: path.join(ROOT, 'reports', 'thumbnail-failures.json'),
  out: path.join(ROOT, 'reports', 'thumbnail-gpu-worklist.json'),
};

const readJson = (file, fallback) => (fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : fallback);

/** id → reason for every flagged PNG, or `stale: true` when the audit does not match the PNGs on disk. */
function loadIntegrityFlags(paths) {
  const integrity = readJson(paths.integrity, null);
  if (!integrity) return { flagged: new Map(), stale: true, missing: true };
  const pngFiles = fs.readdirSync(paths.thumbs).filter(f => f.endsWith('.png')).sort();
  // The fingerprint reads public/thumbnails: a fixture directory has no audit worth trusting.
  const current = paths.thumbs === DEFAULT_PATHS.thumbs && isIntegrityCurrent(integrity, pngFiles);
  if (!current) return { flagged: new Map(), stale: true, missing: false };
  return { flagged: new Map((integrity.entries || []).map(e => [e.id, e.reason])), stale: false, missing: false };
}

/** Build the worklist from files. `hashFor` and `now` are injectable for tests. */
function snapshot({ paths = {}, hashFor, now = today(), flagged } = {}) {
  const p = { ...DEFAULT_PATHS, ...paths };
  const catalog = loadAllCatalogShaders(p.lists);
  const pngs = new Set(fs.readdirSync(p.thumbs).filter(f => f.endsWith('.png')).map(f => path.basename(f, '.png')));
  const manifest = readJson(path.join(p.thumbs, 'manifest.json'), {});
  const integrity = flagged ? { flagged, stale: false, missing: false } : loadIntegrityFlags(p);
  let hash = hashFor;
  if (!hash) {
    const ctx = createHashContext();
    hash = id => computeSourceHash(id, ctx);
  }
  const worklist = buildWorklist({
    catalog,
    skipIds: p.skipIds || loadThumbnailSkipIds(),
    pngs,
    manifest,
    hashFor: hash,
    flagged: integrity.flagged,
    deferrals: p.deferrals || loadDeferralFile(),
    failures: readJson(p.failures, { failures: [] }).failures || [],
    now,
  });
  return { ...worklist, integrity: { stale: integrity.stale, missing: integrity.missing }, catalog: catalog.length };
}

function toReport(result, now = new Date().toISOString()) {
  const healthyPct = result.eligible ? ((result.healthy / result.eligible) * 100).toFixed(1) : '0.0';
  return {
    generated_at: now,
    catalog: result.catalog,
    eligible: result.eligible,
    healthy: result.healthy,
    healthy_pct: healthyPct,
    fresh: result.fresh,
    integrity_audit: result.integrity.missing ? 'missing' : result.integrity.stale ? 'stale' : 'current',
    counts: result.counts,
    by_trait: result.byTrait,
    entries: result.entries,
  };
}

function formatSummary(report) {
  const lines = [
    `Thumbnail GPU worklist: ${report.entries.length} of ${report.eligible} eligible shaders need a capture`,
    `  healthy ${report.healthy} (${report.healthy_pct}%), healthy and fresh ${report.fresh}; integrity audit ${report.integrity_audit}`,
    ...STATES.map(s => `  ${s.padEnd(18)} ${String(report.counts[s]).padStart(5)}`),
  ];
  const traits = Object.entries(report.by_trait);
  if (traits.length) lines.push(`  traits: ${traits.map(([t, n]) => `${t} ${n}`).join(', ')}`);
  if (report.integrity_audit !== 'current') {
    lines.push('  note: the integrity audit does not match the PNGs on disk, so flagged PNGs were not counted;');
    lines.push('        run `python3 scripts/audit_thumbnail_integrity.py` (or pass --audit) for the swiftshader-failed count.');
  }
  return lines.join('\n');
}

function parseArgs(argv) {
  const out = { out: DEFAULT_PATHS.out, audit: false, json: false, list: 0 };
  for (const arg of argv) {
    const [key, ...rest] = arg.replace(/^--/, '').split('=');
    const val = rest.join('=');
    if (key === 'out' && val) out.out = path.resolve(val);
    else if (key === 'audit') out.audit = true;
    else if (key === 'json') out.json = true;
    else if (key === 'list') out.list = parseInt(val || '20', 10);
    else throw new Error(`unknown argument "${arg}" (usage: thumbs-coverage-snapshot.js [--out=<file>] [--audit] [--json] [--list=<n>])`);
  }
  return out;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.audit) {
    // Exits non-zero while any PNG is flagged: the audit's report is what we want, not its exit status.
    try {
      execFileSync('python3', [path.join(__dirname, 'audit_thumbnail_integrity.py')], { cwd: ROOT, stdio: 'ignore' });
    } catch (err) {
      if (!fs.existsSync(DEFAULT_PATHS.integrity)) throw err;
    }
  }
  const report = toReport(snapshot());
  fs.mkdirSync(path.dirname(args.out), { recursive: true });
  fs.writeFileSync(args.out, JSON.stringify(report, null, 2) + '\n');
  if (args.json) {
    console.log(JSON.stringify(report, null, 2));
    return;
  }
  console.log(formatSummary(report));
  if (args.list > 0) {
    for (const e of report.entries.slice(0, args.list)) console.log(`  ${e.state.padEnd(18)} ${e.id}  ${e.reason}`);
    if (report.entries.length > args.list) console.log(`  … +${report.entries.length - args.list} more`);
  }
  console.log(`Wrote ${path.relative(ROOT, args.out)}`);
}

if (require.main === module) {
  try {
    main();
  } catch (err) {
    console.error(`thumbs-coverage-snapshot: ${err.message}`);
    process.exit(1);
  }
}

module.exports = { snapshot, toReport, formatSummary, parseArgs, loadIntegrityFlags, DEFAULT_PATHS };
