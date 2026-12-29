#!/usr/bin/env node
/**
 * restore-generated.mjs — put bot-owned generated files back to what the branch started from,
 * so a PR carries only hand-written changes.
 *
 *   npm run generated:restore [-- --base origin/main]
 *
 * Restores every file in scripts/lib/botOwnedFiles.mjs (and the README catalog-counts sections,
 * leaving the rest of the README alone) to the merge-base of HEAD and --base, in both the
 * index and the working tree. Run it before committing; `npm start` / `npm run build`
 * regenerate the files again locally whenever you need them.
 */
import fs from 'node:fs';
import path from 'node:path';
import {
  BOT_OWNED_DIRS,
  BOT_OWNED_FILES,
  README_PATH,
  git,
  isBotOwned,
  showAt,
  wasBotOwnedAt,
  withReadmeCountsFrom,
} from './lib/botOwnedFiles.mjs';

const ROOT = git(['rev-parse', '--show-toplevel']).trim();
const opts = { cwd: ROOT };

function parseArgs(argv) {
  const i = argv.indexOf('--base');
  const inline = argv.find((a) => a.startsWith('--base='));
  return { base: inline ? inline.slice('--base='.length) : i >= 0 ? argv[i + 1] : 'origin/main' };
}

function listAt(ref, dir) {
  return git(['ls-tree', '-r', '--name-only', ref, '--', dir], opts).split('\n').filter(Boolean);
}

function listWorktree(dir) {
  const abs = path.join(ROOT, dir);
  if (!fs.existsSync(abs)) return [];
  return fs
    .readdirSync(abs, { recursive: true })
    .map((f) => path.posix.join(dir, String(f).split(path.sep).join('/')))
    .filter((f) => fs.statSync(path.join(ROOT, f)).isFile());
}

function main() {
  const { base } = parseArgs(process.argv.slice(2));
  const mergeBase = git(['merge-base', base, 'HEAD'], opts).trim();

  const candidates = new Set(BOT_OWNED_FILES);
  for (const d of BOT_OWNED_DIRS) {
    for (const f of [...listAt(mergeBase, d), ...listAt('HEAD', d), ...listWorktree(d)]) candidates.add(f);
  }

  const restored = [];
  for (const f of [...candidates].filter((f) => isBotOwned(f) && wasBotOwnedAt(mergeBase, f, opts)).sort()) {
    const want = showAt(mergeBase, f, opts);
    const abs = path.join(ROOT, f);
    const have = fs.existsSync(abs) ? fs.readFileSync(abs, 'utf8') : null;
    const inIndex = git(['ls-files', '--', f], opts).trim() !== '';
    if (want === null) {
      if (have !== null || inIndex) {
        git(['rm', '-q', '--cached', '--ignore-unmatch', '--', f], opts);
        fs.rmSync(abs, { force: true });
        restored.push(`${f} (removed; not on ${base})`);
      }
      continue;
    }
    const indexDiffers = git(['diff', '--cached', '--name-only', mergeBase, '--', f], opts).trim() !== '';
    if (have !== want || indexDiffers) {
      git(['checkout', mergeBase, '--', f], opts);
      restored.push(f);
    }
  }

  const readmeAbs = path.join(ROOT, README_PATH);
  const baseReadme = showAt(mergeBase, README_PATH, opts);
  if (fs.existsSync(readmeAbs) && baseReadme !== null) {
    const current = fs.readFileSync(readmeAbs, 'utf8');
    const fixed = withReadmeCountsFrom(current, baseReadme);
    if (fixed !== current) {
      fs.writeFileSync(readmeAbs, fixed);
      restored.push(`${README_PATH} (catalog-counts sections only)`);
    }
    // The staged copy too (`git show :README.md` is the index version), without staging
    // any other README edit that is still unstaged.
    const staged = showAt('', README_PATH, opts);
    const stagedFixed = staged === null ? null : withReadmeCountsFrom(staged, baseReadme);
    if (staged !== null && stagedFixed !== staged) {
      const blob = git(['hash-object', '-w', '--stdin'], { ...opts, input: stagedFixed, stdio: ['pipe', 'pipe', 'pipe'] }).trim();
      git(['update-index', '--cacheinfo', `100644,${blob},${README_PATH}`], opts);
    }
  }

  if (restored.length === 0) {
    console.log(`restore-generated: nothing to restore (bot-owned files already match ${base})`);
    return;
  }
  console.log(`restore-generated: restored ${restored.length} bot-owned file(s) to the merge-base with ${base}:`);
  for (const f of restored) console.log(`  ${f}`);
  console.log('These are rebuilt on main after your PR merges. Commit the result.');
}

main();
