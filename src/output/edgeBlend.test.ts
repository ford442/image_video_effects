import { blendWeight, DEFAULT_BLEND, hasRamps, liftLinear, missingFloors, rampWeight, sanitizeBlend } from './edgeBlend';

describe('rampWeight', () => {
  it.each([1, 1.5, 2, 3, 4])('sums with its mirror to 1 (curve %s)', (curve) => {
    for (let i = 0; i <= 100; i++) {
      expect(rampWeight(i / 100, curve) + rampWeight(1 - i / 100, curve)).toBeCloseTo(1, 12);
    }
  });

  it('runs from 0 to 1, never backwards, and clamps outside the ramp', () => {
    for (const curve of [1, 2, 4]) {
      expect(rampWeight(-1, curve)).toBe(0);
      expect(rampWeight(0.5, curve)).toBeCloseTo(0.5);
      expect(rampWeight(2, curve)).toBe(1);
      for (let i = 1; i <= 100; i++) expect(rampWeight(i / 100, curve)).toBeGreaterThanOrEqual(rampWeight((i - 1) / 100, curve));
    }
  });
});

describe('blendWeight', () => {
  // Two projectors over one picture: A shows program 0..0.625, B shows 0.375..1.
  const width = 0.25 / 0.625;
  const a = { ...DEFAULT_BLEND, right: width };
  const b = { ...DEFAULT_BLEND, left: width };

  it('the two sides of an overlap add up to one projector', () => {
    for (let i = 0; i <= 50; i++) {
      const u = 0.375 + (0.25 * i) / 50;
      expect(blendWeight(a, u / 0.625, 0.5) + blendWeight(b, (u - 0.375) / 0.625, 0.5)).toBeCloseTo(1, 12);
    }
    expect(blendWeight(a, 0.3, 0.5)).toBe(1);
    expect(blendWeight(b, 0.7, 0.5)).toBe(1);
  });

  it('a 2 × 2 array also adds up in the corner all four share', () => {
    const w = 0.25;
    const corner = (dx: number, dy: number) =>
      blendWeight({ ...DEFAULT_BLEND, right: w, bottom: w }, 1 - w + dx * w, 1 - w + dy * w)
      + blendWeight({ ...DEFAULT_BLEND, left: w, bottom: w }, dx * w, 1 - w + dy * w)
      + blendWeight({ ...DEFAULT_BLEND, right: w, top: w }, 1 - w + dx * w, dy * w)
      + blendWeight({ ...DEFAULT_BLEND, left: w, top: w }, dx * w, dy * w);
    for (const [dx, dy] of [[0.1, 0.2], [0.5, 0.5], [0.9, 0.3]] as const) expect(corner(dx, dy)).toBeCloseTo(1, 12);
  });

  it('a blend gamma away from 2.2 re-shapes the ramp (and no longer sums digitally)', () => {
    const half = blendWeight({ ...DEFAULT_BLEND, left: 0.5, gamma: 1.8 }, 0.25, 0.5);
    expect(half).toBeCloseTo(0.5 ** (2.2 / 1.8));
  });

  it('is 1 everywhere with no ramps', () => {
    expect(hasRamps(DEFAULT_BLEND)).toBe(false);
    expect(blendWeight(DEFAULT_BLEND, 0, 0)).toBe(1);
  });
});

describe('black-level compensation', () => {
  it('counts the projector floors a spot is missing', () => {
    const pair = { ...DEFAULT_BLEND, right: 0.4 };
    expect([missingFloors(pair, 0.2, 0.5), missingFloors(pair, 0.8, 0.5)]).toEqual([1, 0]);
    const quad = { ...DEFAULT_BLEND, right: 0.25, bottom: 0.25 };
    expect([missingFloors(quad, 0.2, 0.2), missingFloors(quad, 0.9, 0.2), missingFloors(quad, 0.9, 0.9)]).toEqual([3, 2, 0]);
    // A middle projector has two ramps on one axis but never three layers.
    expect(missingFloors({ ...DEFAULT_BLEND, left: 0.2, right: 0.2 }, 0.5, 0.5)).toBe(1);
    expect(missingFloors(DEFAULT_BLEND, 0.5, 0.5)).toBe(0);
  });

  it('converts the matched signal level to linear light', () => {
    expect(liftLinear(DEFAULT_BLEND)).toBe(0);
    expect(liftLinear({ ...DEFAULT_BLEND, blackLift: 0.1 })).toBeCloseTo(0.1 ** 2.2);
  });
});

describe('sanitizeBlend', () => {
  it('defaults what is unusable and clamps the rest', () => {
    expect(sanitizeBlend(undefined)).toEqual(DEFAULT_BLEND);
    expect(sanitizeBlend({ left: '0.2', right: 7, curve: 0, gamma: 99, blackLift: -1, extra: 1 }))
      .toEqual({ ...DEFAULT_BLEND, right: 1, curve: 1, gamma: 3.5 });
  });
});
