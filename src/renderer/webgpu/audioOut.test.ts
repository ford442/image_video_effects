/**
 * Opt-in @group(2) audio output (src/contracts/bind_group2.json, #1946): the WGSL rules, the
 * device limits, the layouts, and the `audioOutput` definition flag gate.
 */
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { validateBindGroup } from '../bindGroupValidator';
import { expandShaderSource } from '../../test-utils/shaderSource';
import { audioOutWorkgroupSizeX, declaresAudioOut, validateGroup2Declarations } from './audioOut';
import { audioOutLimitFailures, createAudioOutBindGroupLayout, createAudioOutPipelineLayout } from './audioOutBuild';

const require = createRequire(import.meta.url);
const { audioFlagProblems, checkSoundShader } = require('../../../scripts/lib/audioOutGate.js') as {
  audioFlagProblems(): string[];
  checkSoundShader(name: string, wgsl: string, flagged: boolean): string[];
};

const RAW = fs.readFileSync(path.resolve('scripts/fixtures/audio_out/tone.wgsl'), 'utf8');
let TONE = '';
beforeAll(async () => {
  TONE = await expandShaderSource(RAW, 'tone.wgsl');
});

/** The fixture with one edit; fails if the edit did not apply. */
function edit(from: string, to: string): string {
  // Comments go first: _audio_out.wgsl's header repeats the example code.
  const code = TONE.replace(/\/\/[^\n]*/g, '');
  expect(code).toContain(from);
  return code.replace(from, to);
}

describe('audio-output WGSL contract', () => {
  it('accepts the tone fixture, here and in the shader validator', () => {
    expect(declaresAudioOut(TONE)).toBe(true);
    expect(validateGroup2Declarations(TONE)).toEqual([]);
    expect(validateBindGroup('tone', TONE).errors).toEqual([]);
  });

  it('is not opted into by a comment', () => {
    expect(declaresAudioOut('// @group(2)\n/* @group(2) */ fn main() {}')).toBe(false);
  });

  it('accepts a serial audio_main', () => {
    expect(validateGroup2Declarations(edit('@workgroup_size(64, 1, 1)', '@workgroup_size(1, 1, 1)'))).toEqual([]);
  });

  it.each([
    ['@compute @workgroup_size(64)', 64],
    ['@compute @workgroup_size(64u, 1)', 64],
    ['@compute @workgroup_size(1)', 1],
    ['@workgroup_size(1, 1, 1) @compute', 1],
  ])('accepts %s, and the renderer dispatches for it', (attributes, x) => {
    const wgsl = edit('@compute @workgroup_size(64, 1, 1)', attributes);
    expect(validateGroup2Declarations(wgsl)).toEqual([]);
    expect(audioOutWorkgroupSizeX(wgsl)).toBe(x);
  });

  it('reads comments as WGSL does: block comments nest, and // hides a /*', () => {
    expect(declaresAudioOut('/* a /* b */ @group(2) */ fn main() {}')).toBe(false);
    const hidden = edit('let level =', '// /*\n textureStore(writeTexture, vec2<i32>(0), vec4<f32>(0.0));\n// */\n let level =');
    expect(validateGroup2Declarations(hidden).join()).toMatch(/must not textureStore/);
  });

  it('allows reading extraBuffer, and members named like a binding', () => {
    const reads = edit('if (gid.x == 0u) {', 'if (gid.x == 0u && extraBuffer[0] >= 0.5 && arrayLength(&extraBuffer) > 9u) { let e = extraBuffer[1];');
    expect(validateGroup2Declarations(reads)).toEqual([]);
    expect(validateGroup2Declarations(edit('let wave = 0.5', 'let wave = voice.audioParams'))).toEqual([]);
  });

  it.each([
    ['a wrong type', 'audioOut: array<vec2<f32>>', 'audioOut: array<vec4<f32>>', /@binding\(0\) must be/],
    ['an unknown binding', '@group(2) @binding(3)', '@group(2) @binding(4)', /@binding\(4\) is outside/],
    ['reordered params', 'sampleRate: u32,', 'reset2: u32,', /struct AudioParams must be/],
    ['a missing entry point', 'fn audio_main', 'fn audio_mian', /no `fn audio_main`/],
    ['a 2D workgroup', '@workgroup_size(64, 1, 1)', '@workgroup_size(8, 8, 1)', /audio_main must be @compute/],
    ['silence', 'audioOut[gid.x] =', 'let unused =', /never writes audioOut/],
    ['main using the group', 'let wave = 0.5', 'let wave = audioStatePrev[0].x', /main must not use audioStatePrev/],
    ['a feedback write', 'if (gid.x == 0u) {', 'if (gid.x == 0u) { extraBuffer[200] = 1.0;', /must not write extraBuffer/],
    ['a write at a nested index', 'if (gid.x == 0u) {', 'if (gid.x == 0u) { extraBuffer[u32(audioStatePrev[0].x) + 200u] += 1.0;', /must not write extraBuffer/],
    ['a write through a pointer', 'if (gid.x == 0u) {', 'if (gid.x == 0u) { let p = &extraBuffer[200]; *p = 1.0;', /must not write extraBuffer/],
    ['reading its output only', 'audioOut[gid.x] =', 'let unused = audioOut[gid.x] +', /never writes audioOut/],
    ['no picture', 'fn main(', 'fn picture(', /needs a visual/],
  ])('rejects %s', (_what, from, to, message) => {
    expect(validateGroup2Declarations(edit(from, to)).join('\n')).toMatch(message);
  });

  it('follows helper calls', () => {
    const viaHelper = edit('let level =', 'paint(); let level =') +
      '\nfn paint() { textureStore(writeTexture, vec2<i32>(0), vec4<f32>(0.0)); }';
    expect(validateGroup2Declarations(viaHelper).join()).toMatch(/must not textureStore/);
  });
});

describe('audio-output device side', () => {
  const base = { maxStorageBuffersPerShaderStage: 8, maxUniformBuffersPerShaderStage: 12, maxBindGroups: 4 };

  it('fits the WebGPU base limits, with and without the sim ring', () => {
    expect(audioOutLimitFailures(base)).toEqual([]);
    expect(audioOutLimitFailures(base, true)).toEqual([]);
    const six = { ...base, maxStorageBuffersPerShaderStage: 6 };
    expect(audioOutLimitFailures(six)).toEqual([]);
    expect(audioOutLimitFailures(six, true)).toEqual(['maxStorageBuffersPerShaderStage: need >= 7, device has 6']);
    expect(audioOutLimitFailures(undefined)).toHaveLength(3);
  });

  it('builds the layouts from the contract, with an empty group 1 unless a sim ring is given', () => {
    vi.stubGlobal('GPUShaderStage', { COMPUTE: 4 });
    const device = {
      createBindGroupLayout: vi.fn((d: GPUBindGroupLayoutDescriptor) => d),
      createPipelineLayout: vi.fn((d: GPUPipelineLayoutDescriptor) => d),
    };
    const gpu = device as unknown as GPUDevice;
    const group0 = { label: 'g0' } as GPUBindGroupLayout;
    const ring = { label: 'ring' } as GPUBindGroupLayout;
    const audio = createAudioOutBindGroupLayout(gpu);
    const { entries } = device.createBindGroupLayout.mock.calls[0]![0];
    expect([...entries].map((e) => e.buffer?.type)).toEqual(['storage', 'storage', 'read-only-storage', 'uniform']);

    createAudioOutPipelineLayout(gpu, group0, audio);
    createAudioOutPipelineLayout(gpu, group0, audio, ring);
    const [plain, withRing] = device.createPipelineLayout.mock.calls.map(([d]) => [...d.bindGroupLayouts]);
    expect(plain).toEqual([group0, expect.objectContaining({ entries: [] }), audio]);
    expect(withRing).toEqual([group0, ring, audio]);
    vi.unstubAllGlobals();
  });
});

describe('audioOutput definition flag', () => {
  it('must match the WGSL in both directions', () => {
    expect(checkSoundShader('tone.wgsl', RAW, true)).toEqual([]);
    expect(checkSoundShader('tone.wgsl', RAW, false).join()).toMatch(/must set "audioOutput": true/);
    expect(checkSoundShader('quiet.wgsl', 'fn main() {}', true).join()).toMatch(/declares no @group\(2\)/);
    expect(checkSoundShader('quiet.wgsl', 'fn main() {}', false)).toEqual([]);
  });

  it('reads #include as the renderer does', () => {
    const commented = RAW.replace('#include "_audio_out.wgsl"', '#include "_audio_out.wgsl" // audio bindings');
    expect(checkSoundShader('tone.wgsl', commented, true)).toEqual([]);
    expect(checkSoundShader('quiet.wgsl', '/*\n#include "_audio_out.wgsl"\n*/\nfn main() {}', false)).toEqual([]);
  });

  it('holds for the catalog', () => {
    expect(audioFlagProblems()).toEqual([]);
  });
});
