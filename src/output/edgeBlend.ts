/**
 * edgeBlend.ts — soft edges for overlapping projectors (docs/STAGE_OUTPUTS.md).
 *
 * Two projectors share a strip of the wall. Each ramps its light down across that
 * strip so the two add up to one projector's worth. The weight is a factor on
 * LINEAR light, and the ramp satisfies w(t) + w(1 − t) = 1 for every curve, so
 * matching ramps on the two sides of an overlap sum to exactly 1.
 *
 * Widths are fractions of the pinned surface (surface UV, before the crop):
 * an output showing 0.625 of the program with 0.25 of the program shared uses
 * width 0.25 / 0.625 = 0.4.
 *
 * Pure data and maths; `public/shaders/_output/corner_pin.wgsl` evaluates the
 * same functions per pixel.
 */

export interface OutputBlend {
  /** Ramp width from each surface edge, 0..1 of the surface (0 = a hard edge). */
  left: number;
  right: number;
  top: number;
  bottom: number;
  /** Ramp shape: 1 = linear, 2 = smooth at both ends. Complementary for every value. */
  curve: number;
  /**
   * The projector's display gamma. 2.2 (sRGB-like) leaves the ramp as it is; another value
   * re-shapes the signal so the light the projector emits still follows the ramp.
   */
  gamma: number;
  /**
   * Black-level compensation: the signal level (0..0.25) that matches one projector's black
   * floor. It lifts the picture where fewer projectors overlap than at this output's most
   * overlapped spot, so the black is even across the wall.
   */
  blackLift: number;
}

export const DEFAULT_BLEND: OutputBlend = { left: 0, right: 0, top: 0, bottom: 0, curve: 2, gamma: 2.2, blackLift: 0 };

export const BLEND_RANGES: Record<keyof OutputBlend, readonly [number, number]> = {
  left: [0, 1],
  right: [0, 1],
  top: [0, 1],
  bottom: [0, 1],
  curve: [1, 4],
  gamma: [1, 3.5],
  blackLift: [0, 0.25],
};

export function sanitizeBlend(raw: unknown): OutputBlend {
  const given = typeof raw === 'object' && raw !== null && !Array.isArray(raw) ? (raw as Record<string, unknown>) : {};
  const out = { ...DEFAULT_BLEND };
  for (const key of Object.keys(out) as (keyof OutputBlend)[]) {
    const v = given[key];
    const [lo, hi] = BLEND_RANGES[key];
    if (typeof v === 'number' && Number.isFinite(v)) out[key] = Math.min(hi, Math.max(lo, v));
  }
  return out;
}

export const hasRamps = (b: OutputBlend): boolean => b.left > 0 || b.right > 0 || b.top > 0 || b.bottom > 0;

/** Weight at `t` across a ramp: 0 at the edge, 1 at its inner end. w(t) + w(1 − t) = 1. */
export function rampWeight(t: number, curve: number): number {
  const c = Math.min(1, Math.max(0, t));
  return c < 0.5 ? 0.5 * (2 * c) ** curve : 1 - 0.5 * (2 - 2 * c) ** curve;
}

/** The linear-light factor at surface UV (sx, sy), before black-level compensation. */
export function blendWeight(b: OutputBlend, sx: number, sy: number): number {
  const edge = (distance: number, width: number) => (width > 0 ? rampWeight(distance / width, b.curve) : 1);
  const w = edge(sx, b.left) * edge(1 - sx, b.right) * edge(sy, b.top) * edge(1 - sy, b.bottom);
  return w ** (DEFAULT_BLEND.gamma / b.gamma);
}

/**
 * How many projectors' worth of black floor this spot is short of the output's most
 * overlapped spot: 0 in the deepest overlap, 1 outside a single overlap, 3 in the middle
 * of a 2 × 2 array.
 */
export function missingFloors(b: OutputBlend, sx: number, sy: number): number {
  const most = (b.left > 0 || b.right > 0 ? 2 : 1) * (b.top > 0 || b.bottom > 0 ? 2 : 1);
  const inX = (b.left > 0 && sx < b.left) || (b.right > 0 && sx > 1 - b.right);
  const inY = (b.top > 0 && sy < b.top) || (b.bottom > 0 && sy > 1 - b.bottom);
  return most - (inX ? 2 : 1) * (inY ? 2 : 1);
}

/** The black-level lift as linear light (one projector's floor). */
export const liftLinear = (b: OutputBlend): number => b.blackLift ** 2.2;
