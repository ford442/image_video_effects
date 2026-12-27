// @vitest-environment node
/**
 * Every sound shader's WGSL, and the ones people start from (the template, the example in
 * docs/AUDIO_OUT.md): valid, within the @group(2) rules, and with unchanged copies of the _std
 * synth helpers. How they sound is `npm run verify:shader-audio`.
 */
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { validateGroup2Declarations } from '../renderer/webgpu/audioOut';
import { expandShaderSource } from '../test-utils/shaderSource';
import type { NagaValidator } from '../utils/nagaWasm';
import { STD_DIR, stdFileName } from './stdlib';

const read = (p: string) => fs.readFileSync(path.resolve(p), 'utf8');
const SHADERS = 'public/shaders';
const DOC = 'docs/AUDIO_OUT.md';

const sources = new Map<string, string>();
for (const name of fs.readdirSync(path.resolve(SHADERS))) {
  if (!name.endsWith('.wgsl') || name === '_audio_out.wgsl') continue;
  const wgsl = read(`${SHADERS}/${name}`);
  if (/^[ \t]*#include[ \t]+"_audio_out\.wgsl"/m.test(wgsl)) sources.set(name, wgsl);
}
sources.set(DOC, /```wgsl\n(#include "_prelude\.wgsl"[\s\S]*?)```/.exec(read(DOC))?.[1] ?? '');

/** Top-level functions, without comments and with single spaces. */
function functions(wgsl: string): Map<string, string> {
  const code = wgsl.replace(/\/\/[^\n]*/g, '').replace(/\s+/g, ' ');
  const out = new Map<string, string>();
  for (const m of code.matchAll(/\bfn (\w+) ?\(/g)) {
    let depth = 0;
    let end = code.indexOf('{', m.index);
    do {
      if (code[end] === '{') depth++;
      if (code[end] === '}') depth--;
      end++;
    } while (depth > 0 && end < code.length);
    out.set(m[1] ?? '', code.slice(m.index, end));
  }
  return out;
}
const synth = functions(read(`${STD_DIR}/${stdFileName('synth')}`));

let naga: NagaValidator;
beforeAll(async () => {
  const loader = (await import(pathToFileURL(path.resolve('public/wasm/naga_wasm.js')).href)) as {
    createNagaValidator(o: { bytes: BufferSource }): Promise<NagaValidator>;
  };
  naga = await loader.createNagaValidator({ bytes: fs.readFileSync(path.resolve('public/wasm/naga_wasm.wasm')) });
});

it('finds the template', () => {
  expect([...sources.keys()]).toContain('_template_sound.wgsl');
});

describe.each([...sources.keys()])('%s', (name) => {
  const raw = sources.get(name) ?? '';

  it('is valid WGSL and follows the audio-output rules', async () => {
    const wgsl = await expandShaderSource(raw, name);
    const result = naga.validate(wgsl);
    expect(result.ok, result.message).toBe(true);
    expect(validateGroup2Declarations(wgsl)).toEqual([]);
  });

  it('copies the _std synth helpers unchanged', () => {
    for (const [fn, body] of functions(raw)) {
      const original = synth.get(fn);
      if (original !== undefined) expect(body, fn).toBe(original);
      else expect(fn, `${fn} is not in _std_synth.wgsl; use another prefix`).not.toMatch(/^synth[A-Z]/);
    }
  });
});
