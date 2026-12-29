/**
 * node --test scripts/botOwnedFiles.test.mjs
 * Bot-owned path matching, README catalog-counts handling, and the PR guard + restore helper
 * end to end in a scratch repo.
 */
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync, spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import {
  isBotOwned,
  readmeCountsDiffer,
  stripReadmeCounts,
  withReadmeCountsFrom,
} from './lib/botOwnedFiles.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const readme = (n, prose = 'Hello.') =>
  `# App\n<!-- catalog-counts:intro:begin -->\nA catalog of **${n}** compute shaders.\n<!-- catalog-counts:intro:end -->\n${prose}\n`;

describe('botOwnedFiles', () => {
  it('matches bot-owned paths only', () => {
    assert.ok(isBotOwned('public/shader-lists/generative.json'));
    assert.ok(isBotOwned('public/shader-id-aliases.json'));
    assert.ok(isBotOwned('src/utils/shader-id-aliases.json'));
    assert.ok(isBotOwned('reports/thumbnail_coverage.md'));
    assert.ok(isBotOwned('public/shader-search-index.json'));
    assert.ok(!isBotOwned('shader_definitions/generative/gen-x.json'));
    assert.ok(!isBotOwned('reports/thumbnail_deferrals.json'));
    assert.ok(!isBotOwned('README.md'));
  });

  it('separates README count sections from prose', () => {
    assert.ok(readmeCountsDiffer(readme(1), readme(2)));
    assert.ok(!readmeCountsDiffer(readme(1, 'a'), readme(1, 'b')));
    assert.equal(stripReadmeCounts(readme(1, 'a')), stripReadmeCounts(readme(2, 'a')));
    assert.equal(withReadmeCountsFrom(readme(2, 'new prose'), readme(1, 'old')), readme(1, 'new prose'));
  });
});

describe('check-pr-generated-files + restore-generated', () => {
  const sh = (cwd, ...args) => execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
  const write = (root, f, text) => {
    fs.mkdirSync(path.dirname(path.join(root, f)), { recursive: true });
    fs.writeFileSync(path.join(root, f), text);
  };

  it('fails on committed generated files, and passes after restore', () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'botowned-'));
    try {
      sh(dir, 'init', '-q', '-b', 'main');
      sh(dir, 'config', 'user.name', 't');
      sh(dir, 'config', 'user.email', 't@example.com');
      write(dir, 'README.md', readme(1));
      write(dir, 'public/shader-lists/generative.json', '[1]\n');
      write(dir, 'public/shader-id-aliases.json', '{}\n');
      sh(dir, 'add', '.');
      sh(dir, 'commit', '-q', '-m', 'base');
      sh(dir, 'switch', '-q', '-c', 'pr');
      // A typical new-shader PR: its own definition plus regenerated catalog files.
      write(dir, 'shader_definitions/generative/gen-new.json', '{}\n');
      write(dir, 'public/shader-lists/generative.json', '[1, 2]\n');
      write(dir, 'public/shader-lists/brand-new-category.json', '[3]\n');
      write(dir, 'README.md', readme(2, 'Hello, edited.'));
      sh(dir, 'add', '.');
      sh(dir, 'commit', '-q', '-m', 'pr');

      const guard = () =>
        spawnSync('node', [path.join(HERE, 'check-pr-generated-files.mjs'), '--base', 'main'], { cwd: dir, encoding: 'utf8' });
      const bad = guard();
      assert.equal(bad.status, 1, bad.stdout + bad.stderr);
      assert.match(bad.stderr, /public\/shader-lists\/generative\.json/);
      assert.match(bad.stderr, /brand-new-category\.json/);
      assert.match(bad.stderr, /README\.md \(catalog-counts sections\)/);

      const r = spawnSync('node', [path.join(HERE, 'restore-generated.mjs'), '--base', 'main'], { cwd: dir, encoding: 'utf8' });
      assert.equal(r.status, 0, r.stdout + r.stderr);
      sh(dir, 'commit', '-q', '-am', 'drop generated');
      const good = guard();
      assert.equal(good.status, 0, good.stdout + good.stderr);

      // Hand-written changes survive: the definition and the README prose edit.
      assert.ok(fs.existsSync(path.join(dir, 'shader_definitions/generative/gen-new.json')));
      assert.equal(fs.readFileSync(path.join(dir, 'README.md'), 'utf8'), readme(1, 'Hello, edited.'));
      assert.ok(!fs.existsSync(path.join(dir, 'public/shader-lists/brand-new-category.json')));
      assert.equal(sh(dir, 'status', '--porcelain'), '');
    } finally {
      fs.rmSync(dir, { recursive: true, force: true });
    }
  });
});

it('a file that the base did not list yet may be committed by the PR that adds it', async () => {
  const { wasBotOwnedAt } = await import('./lib/botOwnedFiles.mjs');
  // No list at the ref: treated as already bot-owned.
  assert.equal(wasBotOwnedAt('no-such-ref', 'public/shader_coordinates.json'), true);
  // Directory entries are never exempt.
  assert.equal(wasBotOwnedAt('HEAD', 'public/shader-lists/image.json'), true);
});
