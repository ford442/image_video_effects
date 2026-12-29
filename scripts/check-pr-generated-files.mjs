#!/usr/bin/env node
/**
 * check-pr-generated-files.mjs — a pull request must not commit bot-owned generated files.
 *
 *   node scripts/check-pr-generated-files.mjs [--base origin/main]
 *
 * Compares HEAD with its merge-base against --base (default origin/main) and fails when the
 * diff touches a file in scripts/lib/botOwnedFiles.mjs, or changes a README catalog-counts
 * section. Those are maintained on main (rebuilt after each merge by regenerate-generated-files.yml); CI
 * regenerates them in its own checkout, so a PR never needs to carry them.
 *
 * shader_plans/queue.json in a PR is only a warning: claims and completions go straight to
 * main through scripts/queue.mjs, so a PR copy is usually stale and conflicts.
 *
 * Fix: `npm run generated:restore`, then commit.
 */
import {
  MAIN_ONLY_FILES,
  README_PATH,
  git,
  isBotOwned,
  readmeCountsDiffer,
  showAt,
  wasBotOwnedAt,
} from './lib/botOwnedFiles.mjs';

function parseArgs(argv) {
  const i = argv.indexOf('--base');
  const inline = argv.find((a) => a.startsWith('--base='));
  return { base: inline ? inline.slice('--base='.length) : i >= 0 ? argv[i + 1] : 'origin/main' };
}

function main() {
  const { base } = parseArgs(process.argv.slice(2));
  let mergeBase;
  try {
    mergeBase = git(['merge-base', base, 'HEAD']).trim();
  } catch (err) {
    console.error(`check-pr-generated-files: no merge-base between ${base} and HEAD (fetch ${base} with full history)`);
    console.error(String(err.stderr || err.message));
    process.exit(2);
  }

  const changed = git(['diff', '--name-only', `${mergeBase}`, 'HEAD']).split('\n').filter(Boolean);
  const offending = changed.filter((f) => isBotOwned(f) && wasBotOwnedAt(mergeBase, f));

  if (changed.includes(README_PATH)) {
    if (readmeCountsDiffer(showAt(mergeBase, README_PATH), showAt('HEAD', README_PATH))) {
      offending.push(`${README_PATH} (catalog-counts sections)`);
    }
  }

  for (const f of MAIN_ONLY_FILES.filter((m) => changed.includes(m))) {
    console.log(
      `::warning file=${f}::${f} is changed in this PR. Claims and completions go to main via ` +
        '`node scripts/queue.mjs` (claim/complete); a PR copy of the queue usually conflicts.',
    );
  }

  if (offending.length) {
    console.error(`check-pr-generated-files: this PR commits ${offending.length} bot-owned generated file(s):\n`);
    for (const f of offending) console.error(`  ${f}`);
    console.error(
      '\nThese are maintained on main: rebuilt after each merge by\n' +
        '.github/workflows/regenerate-generated-files.yml (.shader_sync_manifest.json: by the storage\n' +
        'sync), and CI regenerates the catalog files for this PR. Drop them from the branch:\n\n' +
        `  npm run generated:restore -- --base ${base}\n  git commit -am "Drop generated files"\n`,
    );
    process.exit(1);
  }
  console.log(`check-pr-generated-files: no bot-owned generated files changed vs ${base} (${changed.length} files in diff)`);
}

main();
