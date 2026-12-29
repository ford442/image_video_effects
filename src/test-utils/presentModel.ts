/**
 * presentModel.ts
 *
 * The encode and dither of src/renderer/presentWgsl.ts in JS, for tests that check pixels
 * (unit tests and tests/present-quality.swiftshader.spec.ts). Written from the description in
 * docs/COLOR_PIPELINE.md; presentWgsl.test.ts pins the noise constants to the shader's.
 */

/** Working value → encoded 0..1. */
export const presentEncode = (v: number): number => Math.min(1, Math.max(0, v)) ** (1 / 2.2);

/** The noise of one pixel, 0..1: interleaved gradient noise in 0.32 fixed point. */
export function presentNoise(x: number, y: number): number {
  const inner = (Math.imul(x, 288237660) + Math.imul(y, 25070368)) >>> 0;
  return (Math.imul(inner >>> 16, 3472289) >>> 0) / 4294967296;
}

/** The 8-bit code presented for an exact (fractional) code at a pixel, dither on. */
export function ditherCode(code: number, x: number, y: number, channel = 0): number {
  const n = presentNoise(x + 47 * channel, y + 17 * channel) * 2 - 1;
  const tri = Math.sign(n) * (1 - Math.sqrt(Math.max(1 - Math.abs(n), 0)));
  return Math.round(code + tri * Math.min(Math.max(Math.min(code, 255 - code), 0), 1));
}

/** Length of the longest run of equal values: the widest flat band of a gradient row. */
export function longestRun(values: ArrayLike<number>): number {
  let longest = 0;
  let run = 0;
  for (let i = 0; i < values.length; i++) {
    run = i > 0 && values[i] === values[i - 1] ? run + 1 : 1;
    longest = Math.max(longest, run);
  }
  return longest;
}
