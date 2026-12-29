import { readFileSync } from 'fs';
import { resolve } from 'path';
import { PRESENT_ENCODE_WGSL, PRESENT_SAMPLE_WGSL } from './presentWgsl';
import { loadRealNaga } from '../test-utils/nagaWasmNode';
import { ditherCode, longestRun, presentEncode, presentNoise } from '../test-utils/presentModel';

const CORNER_PIN = readFileSync(resolve(__dirname, '../../public/shaders/_output/corner_pin.wgsl'), 'utf8');

describe('shared present WGSL', () => {
  it('corner_pin.wgsl carries both blocks verbatim: stage outputs match the main present', () => {
    // It is a stand-alone module (tests compile it as is), so it cannot include them. After an
    // edit to presentWgsl.ts, paste the block over its copy.
    expect(CORNER_PIN).toContain(PRESENT_ENCODE_WGSL);
    expect(CORNER_PIN).toContain(PRESENT_SAMPLE_WGSL);
  });

  it('the blocks are complete modules on their own (the sample block needs only `src`)', async () => {
    const naga = await loadRealNaga();
    expect(naga.validate(PRESENT_ENCODE_WGSL)).toMatchObject({ ok: true });
    expect(naga.validate(`@group(0) @binding(0) var src: texture_2d<f32>;\n${PRESENT_SAMPLE_WGSL}`)).toMatchObject({ ok: true });
  });
});

const SIZE = 256;
const field = (code: number) => {
  let sum = 0;
  let min = 255;
  let max = 0;
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      const v = ditherCode(code, x, y);
      sum += v;
      min = Math.min(min, v);
      max = Math.max(max, v);
    }
  }
  return { mean: sum / (SIZE * SIZE), min, max };
};

describe('dither statistics (JS model of the WGSL)', () => {
  it('the constants in the model are the ones in the shader', () => {
    expect(PRESENT_ENCODE_WGSL).toContain('p.x * 288237660u + p.y * 25070368u');
    expect(PRESENT_ENCODE_WGSL).toContain('(inner >> 16u) * 3472289u');
  });

  it('the noise is interleaved gradient noise', () => {
    const fract = (v: number) => v - Math.floor(v);
    for (const [x, y] of [[0, 0], [1, 0], [0, 1], [17, 93], [640, 359], [1023, 767]] as const) {
      const reference = fract(52.9829189 * fract(0.06711056 * x + 0.00583715 * y));
      const gap = Math.abs(presentNoise(x, y) - reference);
      expect(Math.min(gap, 1 - gap), `${x},${y}`).toBeLessThan(0.002);
    }
  });

  it('keeps the mean of a colour between two codes, which is what hides a band', () => {
    for (const code of [40.25, 100.5, 186.9]) expect(Math.abs(field(code).mean - code)).toBeLessThan(0.02);
  });

  it('never moves a pixel by more than one code, and leaves black and white alone', () => {
    expect(field(128)).toMatchObject({ min: 127, max: 129 });
    expect(field(0)).toEqual({ mean: 0, min: 0, max: 0 });
    expect(field(255)).toEqual({ mean: 255, min: 255, max: 255 });
  });

  it('breaks up the bands of a slow gradient (0 to 0.1 over 2048 px)', () => {
    const exact = Array.from({ length: 2048 }, (_, x) => presentEncode((x + 0.5) / 2048 / 10) * 255);
    expect(longestRun(exact.map(Math.round))).toBeGreaterThan(40);
    for (const y of [0, 1, 500]) expect(longestRun(exact.map((code, x) => ditherCode(code, x, y)))).toBeLessThan(10);
  });
});
