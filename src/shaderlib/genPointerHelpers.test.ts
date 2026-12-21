// @vitest-environment node
/**
 * public/shaders/_gen_pointer.wgsl (generative pointer / ripple positions in storage uv).
 *
 * GPU-less: validated by the committed naga (public/wasm/naga_wasm.wasm), alone after the
 * prelude and inside a small generator that includes it through the bundled resolver the app
 * uses. The rule it implements: docs/BINDING_CONTRACT.md#pointer-and-ripple-orientation.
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
const LIB = read('public/shaders/_gen_pointer.wgsl');

let naga: NagaValidator;
beforeAll(async () => {
  const loader = (await import(pathToFileURL(path.join(ROOT, 'public/wasm/naga_wasm.js')).href)) as {
    createNagaValidator(o: { bytes: BufferSource }): Promise<NagaValidator>;
  };
  naga = await loader.createNagaValidator({ bytes: fs.readFileSync(path.join(ROOT, 'public/wasm/naga_wasm.wasm')) });
});

const stripComments = (s: string) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');

describe('_gen_pointer.wgsl', () => {
  it('validates under naga after the prelude', () => {
    const r = naga.validate(`${PRELUDE}\n${LIB}`);
    expect(r.ok, r.message).toBe(true);
  });

  it('declares no bindings and writes nothing', () => {
    const code = stripComments(LIB);
    expect(code).not.toMatch(/@group\s*\(/);
    expect(code).not.toMatch(/struct\s+Uniforms/);
    expect(code).not.toMatch(/extraBuffer|dataTexture[ABC]|textureStore/);
  });

  it('the header lists exactly the names the file declares', () => {
    const declared = [...stripComments(LIB).matchAll(/^(?:fn|const|struct)\s+([A-Za-z_][A-Za-z0-9_]*)/gm)]
      .map((m) => m[1]!)
      .sort();
    const listBlock = LIB.split('Names this file declares')[1]?.split('// ═')[0] ?? '';
    const listed = [...listBlock.matchAll(/\bgen[A-Za-z0-9_]*/g)].map((m) => m[0]).sort();
    expect(listed).toEqual(declared);
  });

  it('a generator that includes it compiles offline through the bundled libraries', async () => {
    const src = [
      '#include "_prelude.wgsl"',
      '#include "_gen_pointer.wgsl"',
      '@compute @workgroup_size(16, 16, 1)',
      'fn main(@builtin(global_invocation_id) id: vec3<u32>) {',
      '  let uv = (vec2<f32>(id.xy) + 0.5) / u.config.zw;',
      '  var c = 1.0 - smoothstep(0.0, 0.05, distance(uv, genPointerUv()));',
      '  let n = min(u32(u.config.y), 50u);',
      '  for (var i = 0u; i < n; i = i + 1u) { c += 1.0 - smoothstep(0.0, 0.05, distance(uv, genRippleUv(i))); }',
      '  textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(c, c, c, 1.0));',
      '}',
    ].join('\n');
    const resolve = withBundledLibraries(async () => null);
    const expanded = await expandWgslIncludes(src, resolve, 'gen-example.wgsl');
    const r = naga.validate(expanded);
    expect(r.ok, r.message).toBe(true);
  });
});
