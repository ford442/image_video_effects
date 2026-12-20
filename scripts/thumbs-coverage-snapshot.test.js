#!/usr/bin/env node
/**
 * Tests for the GPU worklist (scripts/lib/thumbnailWorklist.js) and its CLI
 * (scripts/thumbs-coverage-snapshot.js). In-memory fixtures and temp dirs only.
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { describe, it, beforeEach, afterEach } = require('node:test');
const assert = require('node:assert/strict');

const { buildWorklist, filterWorklist, STATES, traitsOf } = require('./lib/thumbnailWorklist');
const { snapshot, toReport, formatSummary, parseArgs } = require('./thumbs-coverage-snapshot');

const NOW = '2026-12-14';
const hashFor = id => `hash-${id}`;
const stamped = (id, over = {}) => ({ thumbnail_url: `thumbnails/${id}.png`, source_hash: hashFor(id), capture_host: 'swiftshader', ...over });

/** One shader per situation; `healthy-*` must never reach the worklist. */
function fixture(over = {}) {
  const catalog = [
    { id: 'healthy-a', category: 'generative' },
    { id: 'healthy-b-with-stale-deferral', category: 'image' },
    { id: 'missing-a', category: 'generative' },
    { id: 'orphan-png', category: 'image' },
    { id: 'stale-changed', category: 'distortion' },
    { id: 'stale-unstamped', category: 'distortion' },
    { id: 'sw-failed-report', category: 'simulation', multipass: { nextShader: 'x' } },
    { id: 'sw-failed-flagged', category: 'generative' },
    { id: 'deferred-pending', category: 'generative', simRing: { stateCount: 4096 } },
    { id: 'deferred-expired', category: 'artistic', requiresHistoryRing: true },
    { id: 'gpu-failed-before', category: 'generative' },
    { id: 'skipped', category: 'generative' },
  ];
  const pngs = new Set([
    'healthy-a', 'healthy-b-with-stale-deferral', 'orphan-png', 'stale-changed', 'stale-unstamped', 'sw-failed-flagged',
  ]);
  const manifest = {
    'healthy-a': stamped('healthy-a'),
    'healthy-b-with-stale-deferral': stamped('healthy-b-with-stale-deferral'),
    'stale-changed': stamped('stale-changed', { source_hash: 'old-hash' }),
    'stale-unstamped': { thumbnail_url: 'x', capture_host: 'swiftshader' },
    'sw-failed-flagged': stamped('sw-failed-flagged'),
  };
  return {
    catalog, pngs, manifest, hashFor, now: NOW,
    skipIds: new Set(['skipped']),
    flagged: new Map([['sw-failed-flagged', 'black_frame']]),
    deferrals: [
      { id: 'healthy-b-with-stale-deferral', reason: 'gpu-capture-pending', expires: '2027-01-01' },
      { id: 'deferred-pending', reason: 'gpu-capture-pending', expires: '2027-01-01' },
      {
        id: 'deferred-expired', reason: 'other', expires: '2026-11-01',
        failure_note: { category: 'compile', message: 'binding 13 not declared', adapter: 'none', timestamp: '2026-10-02T00:00:00.000Z' },
      },
    ],
    failures: [
      { id: 'sw-failed-report', reason: 'black_frame', detail: 'meanLuminance=0.0000 activePixelRatio=0.0000' },
      { id: 'gpu-failed-before', reason: 'timeout', detail: 'Timeout 120000ms', capture_host: 'gpu' },
      { id: '*', reason: 'gpu_unavailable', detail: 'whole-run failure' },
    ],
    ...over,
  };
}

const stateOf = (list, id) => list.entries.find(e => e.id === id);

describe('buildWorklist states', () => {
  const list = buildWorklist(fixture());

  it('covers all four states', () => {
    assert.deepEqual(STATES, ['deferred', 'swiftshader-failed', 'missing', 'stale']);
    for (const state of STATES) assert.ok(list.entries.some(e => e.state === state), `no ${state} entry`);
    assert.deepEqual(list.counts, { deferred: 2, 'swiftshader-failed': 2, missing: 3, stale: 2 });
  });

  it('missing: no PNG, or a PNG with no manifest entry; names the reason', () => {
    assert.equal(stateOf(list, 'missing-a').state, 'missing');
    assert.equal(stateOf(list, 'missing-a').reason, 'no-png');
    assert.equal(stateOf(list, 'orphan-png').state, 'missing');
    assert.equal(stateOf(list, 'orphan-png').reason, 'png-without-manifest-entry');
  });

  it('stale: source hash changed, or never stamped', () => {
    assert.equal(stateOf(list, 'stale-changed').state, 'stale');
    assert.match(stateOf(list, 'stale-changed').reason, /^source-changed \(captured old-hash, now hash-stale-changed\)$/);
    assert.equal(stateOf(list, 'stale-unstamped').state, 'stale');
    assert.match(stateOf(list, 'stale-unstamped').reason, /^unstamped/);
  });

  it('swiftshader-failed: a failure-report row, or an integrity-flagged PNG', () => {
    assert.equal(stateOf(list, 'sw-failed-report').state, 'swiftshader-failed');
    assert.match(stateOf(list, 'sw-failed-report').reason, /^black_frame: meanLuminance=0\.0000/);
    assert.equal(stateOf(list, 'sw-failed-flagged').state, 'swiftshader-failed');
    assert.equal(stateOf(list, 'sw-failed-flagged').reason, 'integrity: black_frame');
  });

  it('deferred: any deferral row on a shader without a healthy PNG, with its reason and note', () => {
    assert.equal(stateOf(list, 'deferred-pending').state, 'deferred');
    assert.equal(stateOf(list, 'deferred-pending').reason, 'gpu-capture-pending (until 2027-01-01)');
    assert.equal(stateOf(list, 'deferred-expired').state, 'deferred');
    assert.equal(stateOf(list, 'deferred-expired').reason, 'other (expired) — compile: binding 13 not declared');
  });

  it('deferred outranks swiftshader-failed and missing', () => {
    const f = fixture();
    f.failures.push({ id: 'deferred-pending', reason: 'black_frame' });
    assert.equal(stateOf(buildWorklist(f), 'deferred-pending').state, 'deferred');
  });

  it('a failure recorded by the GPU pass is not a software failure: the shader is missing, with that history', () => {
    assert.equal(stateOf(list, 'gpu-failed-before').state, 'missing');
    assert.equal(stateOf(list, 'gpu-failed-before').reason, 'no-png — last GPU pass: timeout: Timeout 120000ms');
  });

  it('leaves out healthy-and-fresh shaders (even with a leftover deferral), skipped shaders and whole-run failure rows', () => {
    const ids = list.entries.map(e => e.id);
    for (const id of ['healthy-a', 'healthy-b-with-stale-deferral', 'skipped', '*']) assert.ok(!ids.includes(id), id);
  });

  it('orders by state (deferred, swiftshader-failed, missing, stale), then id', () => {
    assert.deepEqual(list.entries.map(e => e.state), [
      'deferred', 'deferred', 'swiftshader-failed', 'swiftshader-failed', 'missing', 'missing', 'missing', 'stale', 'stale',
    ]);
    assert.deepEqual(list.entries.slice(0, 2).map(e => e.id), ['deferred-expired', 'deferred-pending']);
  });

  it('counts eligible / healthy / fresh like the coverage gate', () => {
    // 12 catalog ids − 1 skipped = 11 eligible. Healthy (PNG + manifest, not flagged): healthy-a, healthy-b, stale-changed, stale-unstamped.
    assert.equal(list.eligible, 11);
    assert.equal(list.healthy, 4);
    assert.equal(list.fresh, 2);
  });

  it('traits: sim-ring, multipass and history-ring are reported, never used as a state', () => {
    assert.deepEqual(stateOf(list, 'deferred-pending').traits, ['sim-ring']);
    assert.deepEqual(stateOf(list, 'deferred-expired').traits, ['history-ring']);
    assert.deepEqual(stateOf(list, 'sw-failed-report').traits, ['multipass']);
    assert.deepEqual(list.byTrait, { 'sim-ring': 1, 'history-ring': 1, multipass: 1 });
    assert.deepEqual(traitsOf({ simRing: {}, multipass: {}, requiresHistoryRing: true }), ['sim-ring', 'multipass', 'history-ring']);
  });

  it('a flagged PNG is never healthy, even when it is stamped and fresh', () => {
    const f = fixture({ flagged: new Map([['healthy-a', 'flat_frame']]) });
    assert.equal(stateOf(buildWorklist(f), 'healthy-a').state, 'swiftshader-failed');
  });
});

describe('filterWorklist', () => {
  const { entries } = buildWorklist(fixture());

  it('keeps order and narrows by state, category and id', () => {
    assert.deepEqual(filterWorklist(entries, { states: ['missing'] }).map(e => e.id), ['gpu-failed-before', 'missing-a', 'orphan-png']);
    assert.deepEqual(filterWorklist(entries, { states: ['missing', 'stale'], categories: ['distortion'] }).map(e => e.id), ['stale-changed', 'stale-unstamped']);
    assert.deepEqual(filterWorklist(entries, { ids: ['missing-a', 'nope'] }).map(e => e.id), ['missing-a']);
    assert.equal(filterWorklist(entries).length, entries.length);
  });

  it('rejects an unknown state', () => {
    assert.throws(() => filterWorklist(entries, { states: ['missing', 'broken'] }), /unknown worklist state\(s\) broken/);
  });
});

describe('snapshot CLI (temp dirs)', () => {
  let dir;
  let paths;
  const write = (file, data) => fs.writeFileSync(file, typeof data === 'string' ? data : JSON.stringify(data));

  beforeEach(() => {
    dir = fs.mkdtempSync(path.join(os.tmpdir(), 'thumbs-snapshot-'));
    paths = { lists: path.join(dir, 'lists'), thumbs: path.join(dir, 'thumbs'), failures: path.join(dir, 'failures.json'), integrity: path.join(dir, 'integrity.json') };
    fs.mkdirSync(paths.lists);
    fs.mkdirSync(paths.thumbs);
    write(path.join(paths.lists, 'generative.json'), [{ id: 'g-ok' }, { id: 'g-new' }, { id: 'g-black' }]);
    write(path.join(paths.lists, 'image.json'), [{ id: 'i-old', category: 'image' }, { id: 'g-ok' }]);
    for (const id of ['g-ok', 'g-black', 'i-old']) write(path.join(paths.thumbs, `${id}.png`), 'png');
    write(path.join(paths.thumbs, 'manifest.json'), {
      'g-ok': stamped('g-ok'), 'g-black': stamped('g-black'), 'i-old': stamped('i-old', { source_hash: 'older' }),
    });
    write(paths.failures, { failures: [{ id: 'g-new', reason: 'compile', detail: 'compile: 3:4 unknown identifier' }] });
  });
  afterEach(() => fs.rmSync(dir, { recursive: true, force: true }));

  const run = over => snapshot({
    paths: { ...paths, skipIds: new Set(), deferrals: [] }, hashFor, now: NOW, flagged: new Map([['g-black', 'black_frame']]), ...over,
  });

  it('builds the worklist from lists, PNGs, manifest, failures and the integrity flags', () => {
    const result = run();
    assert.equal(result.catalog, 4);
    assert.deepEqual(result.entries.map(e => `${e.state}:${e.id}`), ['swiftshader-failed:g-black', 'swiftshader-failed:g-new', 'stale:i-old']);
    assert.equal(stateOf(result, 'i-old').category, 'image');
    assert.equal(stateOf(result, 'g-black').category, 'generative', 'an entry without a category takes its list name');
  });

  it('reports, summarises and writes the report shape', () => {
    const report = toReport(run(), '2026-12-14T00:00:00.000Z');
    assert.deepEqual(Object.keys(report), [
      'generated_at', 'catalog', 'eligible', 'healthy', 'healthy_pct', 'fresh', 'integrity_audit', 'counts', 'by_trait', 'entries',
    ]);
    assert.equal(report.healthy_pct, '50.0', 'g-ok and i-old are healthy; g-black is flagged');
    assert.equal(report.integrity_audit, 'current');
    assert.ok(report.entries.every(e => e.id && STATES.includes(e.state) && typeof e.reason === 'string' && e.reason.length > 0));
    const text = formatSummary(report);
    assert.match(text, /^Thumbnail GPU worklist: 3 of 4 eligible shaders need a capture/);
    for (const state of STATES) assert.ok(text.includes(state));
  });

  it('says so when the integrity audit does not match the PNGs', () => {
    const report = toReport(run({ flagged: undefined }));
    assert.equal(report.integrity_audit, 'missing');
    assert.match(formatSummary(report), /integrity audit does not match the PNGs/);
  });

  it('parseArgs', () => {
    assert.equal(parseArgs(['--list=5']).list, 5);
    assert.equal(parseArgs(['--audit', '--json']).audit, true);
    assert.equal(path.basename(parseArgs(['--out=/tmp/w.json']).out), 'w.json');
    assert.throws(() => parseArgs(['--bogus']), /unknown argument/);
  });
});
