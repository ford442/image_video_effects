#!/usr/bin/env node
/**
 * queue.mjs — claim shader_plans/queue.json items on main before writing any code.
 *
 *   node scripts/queue.mjs list
 *   node scripts/queue.mjs claim [<item>] --agent=<name> [--branch=<b>] [--shader-id=<id>]
 *   node scripts/queue.mjs release <item>
 *   node scripts/queue.mjs complete <item>
 *   node scripts/queue.mjs validate [--file=<path>]
 *   node scripts/queue.mjs complete-landed --local      (regenerate workflow, on main)
 *
 * <item> is a queue id, a plan slug, or the dated plan filename. Without <item>, claim takes
 * the oldest available plan. Common flags: --remote=origin, --stale-hours=72, --dry-run,
 * --local (edit the working-tree file instead of pushing to main).
 *
 * Claim, release and complete are a compare-and-swap on main: fetch main, edit queue.json
 * in a commit whose only parent is that tip, and push it without force. If anyone else pushed
 * to main first the push is rejected, so it refetches and tries again; a second agent asking
 * for the same item then sees `in_progress` and is refused. The commit is built with git
 * plumbing in a temporary index, so your current branch, index and working tree are untouched.
 *
 * Pull requests should not edit queue.json: the regenerate workflow marks an item completed
 * once a definition for its shader_id (default gen-<slug>) lands on main.
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import {
  DEFAULT_STALE_HOURS,
  QUEUE_PATH,
  allItems,
  claim,
  claimAgeHours,
  complete,
  completeLanded,
  isAvailable,
  nextAvailable,
  release,
  serialize,
  validate,
} from './lib/shaderQueue.mjs';

const COMMANDS = ['list', 'claim', 'release', 'complete', 'validate', 'complete-landed'];
const MAX_ATTEMPTS = 6;

function parseArgs(argv) {
  const [command, ...rest] = argv;
  if (!COMMANDS.includes(command)) {
    throw new Error(`usage: queue.mjs <${COMMANDS.join('|')}> [item] [--flags] (got "${command ?? ''}")`);
  }
  const args = { command, positional: [], flags: {} };
  for (const t of rest) {
    if (!t.startsWith('--')) args.positional.push(t);
    else {
      const [k, ...v] = t.slice(2).split('=');
      args.flags[k] = v.length ? v.join('=') : true;
    }
  }
  return args;
}

function makeGit(cwd) {
  return (gitArgs, { input, env } = {}) =>
    execFileSync('git', gitArgs, {
      cwd,
      encoding: 'utf8',
      input,
      env: env ? { ...process.env, ...env } : process.env,
      stdio: ['pipe', 'pipe', 'pipe'],
      maxBuffer: 64 * 1024 * 1024,
    });
}

const nowIso = () => process.env.QUEUE_NOW || new Date().toISOString();

function parseQueue(text, where) {
  try {
    return JSON.parse(text);
  } catch (err) {
    throw new Error(`${where} is not valid JSON (${err.message}). Fix it on main first.`);
  }
}

/** Apply `mutate(queue)` to main's queue.json and push, retrying on a moved main. */
function casOnMain({ git, remote, branch, mutate, message, dryRun, log }) {
  const remoteRef = `refs/remotes/${remote}/${branch}`;
  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt += 1) {
    git(['fetch', '--quiet', '--no-tags', remote, `+refs/heads/${branch}:${remoteRef}`]);
    const tip = git(['rev-parse', remoteRef]).trim();
    const q = parseQueue(git(['show', `${tip}:${QUEUE_PATH}`]), `${remote}/${branch}:${QUEUE_PATH}`);
    const before = JSON.stringify(q);
    const result = mutate(q); // throws when the item is not available
    if (JSON.stringify(q) === before) {
      log(`no change: ${message(result)}`);
      return result;
    }
    if (dryRun) {
      log(`[dry-run] would push to ${remote}/${branch}: ${message(result)}`);
      return result;
    }
    const blob = git(['hash-object', '-w', '--stdin'], { input: serialize(q) }).trim();
    const tmpIndex = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'queue-')), 'index');
    let commit;
    try {
      const env = { GIT_INDEX_FILE: tmpIndex };
      git(['read-tree', tip], { env });
      git(['update-index', '--cacheinfo', `100644,${blob},${QUEUE_PATH}`], { env });
      const tree = git(['write-tree'], { env }).trim();
      commit = git(['commit-tree', tree, '-p', tip, '-m', message(result)], {
        env: {
          GIT_AUTHOR_NAME: process.env.GIT_AUTHOR_NAME || gitConfig(git, 'user.name') || 'shader-queue',
          GIT_AUTHOR_EMAIL: process.env.GIT_AUTHOR_EMAIL || gitConfig(git, 'user.email') || 'shader-queue@users.noreply.github.com',
          GIT_COMMITTER_NAME: process.env.GIT_COMMITTER_NAME || gitConfig(git, 'user.name') || 'shader-queue',
          GIT_COMMITTER_EMAIL: process.env.GIT_COMMITTER_EMAIL || gitConfig(git, 'user.email') || 'shader-queue@users.noreply.github.com',
        },
      }).trim();
    } finally {
      fs.rmSync(path.dirname(tmpIndex), { recursive: true, force: true });
    }
    try {
      git(['push', '--quiet', remote, `${commit}:refs/heads/${branch}`]);
      git(['update-ref', remoteRef, commit]);
      log(`pushed ${commit.slice(0, 9)} to ${remote}/${branch}: ${message(result)}`);
      return result;
    } catch (err) {
      const why = String(err.stderr || err.message);
      if (!/rejected|non-fast-forward|fetch first|stale info|failed to push/i.test(why) || attempt === MAX_ATTEMPTS) {
        throw new Error(`push to ${remote}/${branch} failed:\n${why}`);
      }
      log(`${remote}/${branch} moved; retrying (${attempt}/${MAX_ATTEMPTS - 1})`);
    }
  }
  throw new Error('unreachable');
}

function gitConfig(git, key) {
  try {
    return git(['config', '--get', key]).trim();
  } catch {
    return '';
  }
}

/** Apply `mutate` to a local file (no git). */
function editLocal({ file, mutate, message, dryRun, log }) {
  const q = parseQueue(fs.readFileSync(file, 'utf8'), file);
  const before = JSON.stringify(q);
  const result = mutate(q);
  if (JSON.stringify(q) === before) {
    log(`no change: ${message(result)}`);
    return result;
  }
  if (!dryRun) fs.writeFileSync(file, serialize(q));
  log(`${dryRun ? '[dry-run] would write' : 'wrote'} ${file}: ${message(result)}`);
  return result;
}

export function run(argv, { cwd = process.cwd(), log = console.log } = {}) {
  const args = parseArgs(argv);
  const git = makeGit(cwd);
  const remote = args.flags.remote || 'origin';
  const branch = args.flags.main || 'main';
  const staleHours = args.flags['stale-hours'] ? Number(args.flags['stale-hours']) : DEFAULT_STALE_HOURS;
  const dryRun = Boolean(args.flags['dry-run']);
  const local = Boolean(args.flags.local);
  const file = path.resolve(cwd, args.flags.file || QUEUE_PATH);
  const now = nowIso();
  const want = args.positional[0];
  const apply = (mutate, message) =>
    local
      ? editLocal({ file, mutate, message, dryRun, log })
      : casOnMain({ git, remote, branch, mutate, message, dryRun, log });

  switch (args.command) {
    case 'validate': {
      const errors = validate(parseQueue(fs.readFileSync(file, 'utf8'), file));
      if (errors.length) throw new Error(`queue.json has ${errors.length} problem(s):\n  ${errors.join('\n  ')}`);
      log(`queue.json OK (${allItems(JSON.parse(fs.readFileSync(file, 'utf8'))).length} items)`);
      return null;
    }
    case 'list': {
      let q;
      if (local) q = parseQueue(fs.readFileSync(file, 'utf8'), file);
      else {
        git(['fetch', '--quiet', '--no-tags', remote, `+refs/heads/${branch}:refs/remotes/${remote}/${branch}`]);
        q = parseQueue(git(['show', `${remote}/${branch}:${QUEUE_PATH}`]), QUEUE_PATH);
      }
      const rows = allItems(q).filter(({ item }) => item.status !== 'completed' && item.status !== 'rejected');
      if (!rows.length) log('queue: no open items');
      for (const { item, key } of rows) {
        const state = item.status === 'in_progress'
          ? `in_progress by ${item.claimed_by} (${Math.round(claimAgeHours(item, now))}h${isAvailable(item, now, staleHours) ? ', stale' : ''})`
          : item.status ?? 'available';
        log(`  ${key.padEnd(48)} ${state}`);
      }
      const next = nextAvailable(q, now, staleHours);
      log(next ? `next available: ${next.key}` : 'next available: none');
      return rows;
    }
    case 'claim':
      return apply(
        (q) => claim(q, want, {
          agent: args.flags.agent || process.env.QUEUE_AGENT,
          branch: args.flags.branch,
          shaderId: args.flags['shader-id'],
          now,
          staleHours,
        }),
        (r) => `queue: claim ${r.key} for ${r.item.claimed_by}${r.stolenFrom ? ` (stale claim by ${r.stolenFrom})` : ''}`,
      );
    case 'release':
      if (!want) throw new Error('release: name the item');
      return apply((q) => release(q, want), (r) => `queue: release ${r.key}`);
    case 'complete':
      if (!want) throw new Error('complete: name the item');
      return apply((q) => complete(q, want, { now }), (r) => `queue: complete ${r.key}`);
    case 'complete-landed': {
      const defsDir = path.resolve(cwd, 'shader_definitions');
      const ids = new Set();
      if (fs.existsSync(defsDir)) {
        for (const d of fs.readdirSync(defsDir)) {
          const dir = path.join(defsDir, d);
          if (fs.statSync(dir).isDirectory()) for (const f of fs.readdirSync(dir)) if (f.endsWith('.json')) ids.add(f.slice(0, -5));
        }
      }
      return apply(
        (q) => completeLanded(q, (id) => ids.has(id), { now }),
        (done) => (done.length ? `queue: complete ${done.join(', ')} (shader landed)` : 'queue: nothing landed'),
      );
    }
    default:
      throw new Error(`unknown command ${args.command}`);
  }
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname);
if (isMain) {
  try {
    const result = run(process.argv.slice(2));
    if (process.argv[2] === 'claim' && result && !process.argv.includes('--local')) {
      const b = result.item.claim_branch || `<your-branch>`;
      console.log(
        `\nClaimed "${result.key}" (shader id ${result.item.shader_id}). Branch from fresh main, one shader per PR:\n` +
          `  git fetch origin main && git switch -c ${b} origin/main\n` +
          'Do not edit queue.json in the PR; it is marked completed when the shader lands on main.',
      );
    }
  } catch (err) {
    console.error(err.message);
    process.exit(1);
  }
}
