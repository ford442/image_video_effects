/**
 * Perceptual diff of two thumbnails, for the "unchanged recapture keeps its PNG bytes" gate.
 *
 * Metric: CIE76 ΔE on the 8-bit sRGB pixels (the same measure as src/renderer/testing/goldenTolerance.ts,
 * where ΔE 1 is the just-noticeable difference). Two numbers per pair: the mean over all pixels
 * (a global drift: palette, brightness) and the 95th percentile (structure: a moved or added feature
 * shifts a tail of pixels by a lot while barely moving the mean). Pixel-exact equality is not asked
 * for: the same shader on another GPU, or re-encoded, differs by rounding.
 *
 * Defaults are a starting point (docs/THUMBNAIL_PIPELINE.md "GPU capture pass"): tune with
 * --diff-mean / --diff-p95 after looking at a first wave.
 */
const DEFAULT_THRESHOLDS = { meanDeltaE: 1.0, p95DeltaE: 4.0 };

const LINEAR = (() => {
  const lut = new Float64Array(256);
  for (let i = 0; i < 256; i++) {
    const c = i / 255;
    lut[i] = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  }
  return lut;
})();

const F = t => (t > 216 / 24389 ? Math.cbrt(t) : ((24389 / 27) * t + 16) / 116);

/** CIE L*a*b* (D65) of an 8-bit sRGB pixel, written into `out[0..2]`. */
function labOf(r, g, b, out) {
  const lr = LINEAR[r];
  const lg = LINEAR[g];
  const lb = LINEAR[b];
  const x = (0.4124564 * lr + 0.3575761 * lg + 0.1804375 * lb) / 0.95047;
  const y = 0.2126729 * lr + 0.7151522 * lg + 0.072175 * lb;
  const z = (0.0193339 * lr + 0.119192 * lg + 0.9503041 * lb) / 1.08883;
  const fx = F(x);
  const fy = F(y);
  const fz = F(z);
  out[0] = 116 * fy - 16;
  out[1] = 500 * (fx - fy);
  out[2] = 200 * (fy - fz);
}

/**
 * ΔE statistics of two same-sized RGBA byte buffers (alpha is ignored: thumbnails are opaque).
 * @returns {{ mean: number, p95: number, max: number, pixels: number }}
 */
function deltaEStats(a, b, pixels) {
  if (a.length < pixels * 4 || b.length < pixels * 4) throw new RangeError('buffers are smaller than width × height × 4');
  const values = new Float32Array(pixels);
  const la = [0, 0, 0];
  const lb = [0, 0, 0];
  let sum = 0;
  let max = 0;
  for (let i = 0; i < pixels; i++) {
    const o = i * 4;
    // Identical bytes are the common case in a recapture of an unchanged shader.
    if (a[o] === b[o] && a[o + 1] === b[o + 1] && a[o + 2] === b[o + 2]) continue;
    labOf(a[o], a[o + 1], a[o + 2], la);
    labOf(b[o], b[o + 1], b[o + 2], lb);
    const d = Math.hypot(la[0] - lb[0], la[1] - lb[1], la[2] - lb[2]);
    values[i] = d;
    sum += d;
    if (d > max) max = d;
  }
  values.sort();
  const p95 = pixels ? values[Math.min(pixels - 1, Math.ceil(pixels * 0.95) - 1)] : 0;
  return { mean: pixels ? sum / pixels : 0, p95, max, pixels };
}

/** True when both numbers are within the thresholds. */
function isWithinThresholds(stats, thresholds = DEFAULT_THRESHOLDS) {
  return stats.mean <= thresholds.meanDeltaE && stats.p95 <= thresholds.p95DeltaE;
}

async function decodeRgba(png) {
  const sharp = require('sharp');
  const { data, info } = await sharp(png).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  return { data, width: info.width, height: info.height };
}

/**
 * Compare two PNG buffers. A different size is resampled to the first image's size (Lanczos), so a
 * 512² software capture can still be compared with a 256² recapture; `resized` says it happened.
 * @returns {Promise<{ stats: object, within: boolean, resized: boolean }>}
 */
async function comparePng(existingPng, candidatePng, thresholds = DEFAULT_THRESHOLDS) {
  const sharp = require('sharp');
  const existing = await decodeRgba(existingPng);
  let candidate = await decodeRgba(candidatePng);
  let resized = false;
  if (candidate.width !== existing.width || candidate.height !== existing.height) {
    resized = true;
    const data = await sharp(candidatePng)
      .resize(existing.width, existing.height, { fit: 'fill', kernel: 'lanczos3' })
      .ensureAlpha()
      .raw()
      .toBuffer();
    candidate = { data, width: existing.width, height: existing.height };
  }
  const stats = deltaEStats(existing.data, candidate.data, existing.width * existing.height);
  return { stats, within: isWithinThresholds(stats, thresholds), resized };
}

module.exports = { DEFAULT_THRESHOLDS, labOf, deltaEStats, isWithinThresholds, decodeRgba, comparePng };
