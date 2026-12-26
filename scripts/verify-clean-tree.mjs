#!/usr/bin/env node
/**
 * Fails when the working tree has changes after `npm ci && npm run build`.
 * prebuild regenerates committed files (`npm run gen`: multipass registry, ...); if a
 * build changes them, the committed copies are stale — regenerate and commit them.
 *
 * Ignored: the bot-owned files in scripts/lib/botOwnedFiles.mjs (shader lists, alias maps,
 * search index, thumbnail coverage report) and README catalog-counts sections. A PR that adds a shader
 * leaves those stale on purpose; regenerate-generated-files.yml rebuilds them on main.
 */
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import { README_PATH, isBotOwned, showAt, stripReadmeCounts } from './lib/botOwnedFiles.mjs';

const out = execFileSync('git', ['status', '--porcelain', '--untracked-files=all'], { encoding: 'utf8' });
const pathOf = (line) => {
  const p = line.slice(3);
  const arrow = p.indexOf(' -> ');
  return (arrow >= 0 ? p.slice(arrow + 4) : p).replace(/^"|"$/g, '');
};

const ignored = [];
const dirty = out.split('\n').filter(Boolean).filter((line) => {
  const p = pathOf(line);
  if (isBotOwned(p)) {
    ignored.push(p);
    return false;
  }
  if (p === README_PATH && fs.existsSync(README_PATH)) {
    const committed = showAt('HEAD', README_PATH);
    if (committed !== null && stripReadmeCounts(committed) === stripReadmeCounts(fs.readFileSync(README_PATH, 'utf8'))) {
      ignored.push(`${README_PATH} (catalog-counts sections)`);
      return false;
    }
  }
  return true;
});

if (ignored.length) {
  console.log(`verify:clean-tree: ignoring ${ignored.length} bot-owned generated file(s) (rebuilt on main after merge)`);
}
if (dirty.length > 0) {
  console.error('verify:clean-tree: the build left the working tree dirty:');
  for (const line of dirty) console.error(`  ${line}`);
  console.error(
    'These committed files are generated and out of date (or a build step writes files it should not).\n' +
      'Fix:  npm run gen && npm run generated:restore\n' +
      'then commit the files listed above. generated:restore drops the bot-owned ones, which main rebuilds itself.',
  );
  try {
    console.error(execFileSync('git', ['diff', '--stat'], { encoding: 'utf8' }));
  } catch {
    // diff is informational only
  }
  process.exit(1);
}
console.log('verify:clean-tree: working tree clean after build');
