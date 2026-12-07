/**
 * node --test scripts/queue.test.mjs
 * Pure queue helpers + the compare-and-swap claim against a real bare repo with two clones.
 */
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import {
  claim,
  complete,
  completeLanded,
  findItem,
  keyOf,
  nextAvailable,
  release,
  validate,
} from './lib/shaderQueue.mjs';
import { run } from './queue.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const NOW = '2026-12-07T12:00:00.000Z';

function sample() {
  return {
    pending: [
      { filename: '2026-11-01_old-done.md', title: 'Old', added: '2026-11-01T10:00:00', status: 'completed' },
      { filename: '2026-11-05_second.md', title: 'Second', added: '2026-11-05T10:00:00' },
      { filename: '2026-11-03_first.md', title: 'First', added: '2026-11-03T10:00:00' },
    ],
    queue: [{ id: 'approved-one', file: '2026-11-09_approved-one.md', status: 'approved', created_at: '2026-11-09T00:00:00Z' }],
    metadata: {},
  };
}

describe('shaderQueue helpers', () => {
  it('keys items by id or filename slug', () => {
    assert.equal(keyOf({ filename: '2026-11-03_first.md' }), 'first');
    assert.equal(keyOf({ id: 'x', file: '2026-01-01_y.md' }), 'x');
    assert.equal(findItem(sample(), '2026-11-05_second.md').key, 'second');
  });

  it('claims the oldest available item and records the claim', () => {
    const q = sample();
    const r = claim(q, undefined, { agent: 'a1', branch: 'b1', now: NOW });
    assert.equal(r.key, 'first');
    assert.equal(r.item.status, 'in_progress');
    assert.equal(r.item.claimed_by, 'a1');
    assert.equal(r.item.shader_id, 'gen-first');
    assert.equal(nextAvailable(q, NOW).key, 'second');
  });

  it('refuses an item someone else holds, but takes over a stale claim', () => {
    const q = sample();
    claim(q, 'first', { agent: 'a1', now: NOW });
    assert.throws(() => claim(q, 'first', { agent: 'a2', now: NOW }), /in_progress by a1/);
    const later = '2026-12-11T12:00:00.000Z'; // 96h later > 72h stale window
    const r = claim(q, 'first', { agent: 'a2', now: later });
    assert.equal(r.stolenFrom, 'a1');
    assert.equal(r.item.claimed_by, 'a2');
  });

  it('refuses completed items and requires an agent', () => {
    assert.throws(() => claim(sample(), 'old-done', { agent: 'a', now: NOW }), /is completed/);
    assert.throws(() => claim(sample(), 'first', { now: NOW }), /--agent/);
  });

  it('release restores the previous status', () => {
    const q = sample();
    claim(q, 'approved-one', { agent: 'a', now: NOW });
    release(q, 'approved-one');
    assert.deepEqual(findItem(q, 'approved-one').item, sample().queue[0]);
    claim(q, 'first', { agent: 'a', now: NOW });
    release(q, 'first');
    assert.deepEqual(findItem(q, 'first').item, sample().pending[2]);
  });

  it('completeLanded completes claimed and unclaimed items whose shader exists', () => {
    const q = sample();
    claim(q, 'first', { agent: 'a', shaderId: 'gen-custom', now: NOW });
    const done = completeLanded(q, (id) => id === 'gen-custom' || id === 'gen-second', { now: NOW });
    assert.deepEqual(done.sort(), ['first', 'second']);
    assert.equal(findItem(q, 'approved-one').item.status, 'approved');
    complete(q, 'approved-one', { now: NOW });
    assert.equal(nextAvailable(q, NOW), null);
  });

  it('validate flags open duplicates and unknown statuses', () => {
    const q = sample();
    q.pending.push({ ...q.pending[1] });
    q.queue.push({ id: 'weird', status: 'started' });
    const errors = validate(q);
    assert.ok(errors.some((e) => /second: listed twice/.test(e)));
    assert.ok(errors.some((e) => /unknown status "started"/.test(e)));
    assert.deepEqual(validate(sample()), []);
  });
});

describe('queue.mjs claim on main (compare-and-swap)', () => {
  const sh = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });

  function setup() {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'queue-cas-'));
    const bare = path.join(dir, 'origin.git');
    sh(dir, 'init', '-q', '--bare', '-b', 'main', bare);
    const seed = path.join(dir, 'seed');
    sh(dir, 'clone', '-q', bare, seed);
    fs.mkdirSync(path.join(seed, 'shader_plans'));
    fs.writeFileSync(path.join(seed, 'shader_plans', 'queue.json'), JSON.stringify(sample(), null, 2));
    for (const [k, v] of [['user.name', 't'], ['user.email', 't@example.com']]) sh(seed, 'config', k, v);
    sh(seed, 'add', '.');
    sh(seed, 'commit', '-q', '-m', 'seed');
    sh(seed, 'push', '-q', 'origin', 'HEAD:main');
    const clone = (name) => {
      const c = path.join(dir, name);
      sh(dir, 'clone', '-q', bare, c);
      for (const [k, v] of [['user.name', name], ['user.email', `${name}@example.com`]]) sh(c, 'config', k, v);
      sh(c, 'switch', '-q', '-c', `work-${name}`);
      return c;
    };
    return { dir, bare, a: clone('a'), b: clone('b') };
  }

  const quiet = () => {};

  it('the second agent to claim the same item is refused; the working tree is untouched', () => {
    const { dir, bare, a, b } = setup();
    try {
      const before = fs.readFileSync(path.join(a, 'shader_plans', 'queue.json'), 'utf8');
      run(['claim', 'first', '--agent=a'], { cwd: a, log: quiet });
      assert.throws(() => run(['claim', 'first', '--agent=b'], { cwd: b, log: quiet }), /in_progress by a/);
      // b takes the next one instead, on top of a's claim (b's clone was behind: rebased by refetch).
      const r = run(['claim', '--agent=b'], { cwd: b, log: quiet });
      assert.equal(r.key, 'second');

      const onMain = JSON.parse(sh(dir, '--git-dir', bare, 'show', 'main:shader_plans/queue.json'));
      assert.equal(findItem(onMain, 'first').item.claimed_by, 'a');
      assert.equal(findItem(onMain, 'second').item.claimed_by, 'b');
      assert.equal(fs.readFileSync(path.join(a, 'shader_plans', 'queue.json'), 'utf8'), before);
      assert.equal(sh(a, 'rev-parse', '--abbrev-ref', 'HEAD').trim(), 'work-a');
      assert.equal(sh(a, 'status', '--porcelain'), '');

      run(['release', 'first'], { cwd: b, log: quiet });
      const released = JSON.parse(sh(dir, '--git-dir', bare, 'show', 'main:shader_plans/queue.json'));
      assert.equal(findItem(released, 'first').item.status, undefined);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });

  it('retries when main moved between fetch and push', () => {
    const { dir, bare, a, b } = setup();
    try {
      // b's claim of "second" lands on main after a fetched but before a pushes: a pre-push
      // hook in a runs it once, so a's first push is rejected and it must refetch and retry.
      const marker = path.join(dir, 'raced');
      const hook = path.join(a, '.git', 'hooks', 'pre-push');
      fs.writeFileSync(
        hook,
        `#!/bin/sh\n[ -e "${marker}" ] && exit 0\ntouch "${marker}"\n` +
          `cd "${b}" && node "${path.join(HERE, 'queue.mjs')}" claim second --agent=b >/dev/null\n`,
      );
      fs.chmodSync(hook, 0o755);
      const logs = [];
      run(['claim', 'first', '--agent=a'], { cwd: a, log: (m) => logs.push(m) });
      assert.ok(logs.some((m) => /moved; retrying/.test(m)), logs.join('\n'));
      const onMain = JSON.parse(sh(dir, '--git-dir', bare, 'show', 'main:shader_plans/queue.json'));
      assert.equal(findItem(onMain, 'first').item.claimed_by, 'a');
      assert.equal(findItem(onMain, 'second').item.claimed_by, 'b');
      const log = sh(dir, '--git-dir', bare, 'log', '--format=%s', 'main');
      assert.match(log, /^queue: claim first for a\nqueue: claim second for b\nseed/);
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });
});
