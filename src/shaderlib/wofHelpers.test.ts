// @vitest-environment node
/**
 * public/shaders/_wof.wgsl (Weeks on Fire face guard + drop envelope).
 *
 * GPU-less: the library and the worked example in docs/WOF_HELPERS.md are
 * validated by the real committed naga (public/wasm/naga_wasm.wasm), the
 * example through the same bundled include resolver the app uses.
 */
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import type { NagaValidator } from '../utils/nagaWasm';
import { expandWgslIncludes } from '../wasm/bridge/wgslInclude';
import { withBundledLibraries } from '../wasm/bridge/wgslLibraries';

const ROOT = path.resolve(__dirname, '../..');
const read = (p: string) => fs.readFileSync(path.join(ROOT, p), 'utf8');
const PRELUDE = read('public/shaders/_prelude.wgsl');
const WOF = read('public/shaders/_wof.wgsl');
const DOC = read('docs/WOF_HELPERS.md');

let naga: NagaValidator;
beforeAll(async () => {
  const loader = (await import(pathToFileURL(path.join(ROOT, 'public/wasm/naga_wasm.js')).href)) as {
    createNagaValidator(o: { bytes: BufferSource }): Promise<NagaValidator>;
  };
  naga = await loader.createNagaValidator({ bytes: fs.readFileSync(path.join(ROOT, 'public/wasm/naga_wasm.wasm')) });
});

const stripComments = (s: string) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');

describe('_wof.wgsl', () => {
  it('validates under naga after the prelude', () => {
    const r = naga.validate(`${PRELUDE}\n${WOF}`);
    expect(r.ok, r.message).toBe(true);
  });

  it('declares no bindings and keeps no state in the buffers the engine rewrites', () => {
    const code = stripComments(WOF);
    expect(code).not.toMatch(/@group\s*\(/);
    expect(code).not.toMatch(/struct\s+Uniforms/);
    expect(code).not.toMatch(/extraBuffer|dataTexture[ABC]|textureStore/);
  });

  it('the header lists exactly the names the file declares', () => {
    const declared = [...stripComments(WOF).matchAll(/^(?:fn|const|struct)\s+([A-Za-z_][A-Za-z0-9_]*)/gm)]
      .map((m) => m[1]!)
      .sort();
    const listBlock = WOF.split('Names this file declares')[1]?.split('// ═')[0] ?? '';
    const listed = [...listBlock.matchAll(/[A-Za-z_][A-Za-z0-9_]*/g)]
      .map((m) => m[0])
      .filter((n) => !['a', 'shader', 'that', 'includes', 'it', 'must', 'not', 'reuse', 'them'].includes(n))
      .sort();
    expect(listed).toEqual(declared);
  });

  it('the worked example in docs/WOF_HELPERS.md compiles offline through the bundled libraries', async () => {
    const blocks = [...DOC.matchAll(/```wgsl\n([\s\S]*?)```/g)].map((m) => m[1]!);
    const example = blocks.find((b) => b.includes('@compute'));
    expect(example).toBeDefined();
    const offline = vi.fn(async () => null);
    const expanded = await expandWgslIncludes(example!, withBundledLibraries(offline), 'wof-example.wgsl');
    expect(offline).not.toHaveBeenCalled();
    const r = naga.validate(expanded);
    expect(r.ok, r.message).toBe(true);
  });
});
