#!/usr/bin/env node
/**
 * Tests for the GPU capture pass building blocks: adapter assertion, perceptual diff, pixel gate.
 * PNGs are synthesised with sharp; nothing touches public/thumbnails.
 */
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const sharp = require('sharp');

const {
  SoftwareAdapterError, describeAdapter, adapterLabel, classifyAdapter, isSoftwareAdapter, assertHardwareAdapter,
} = require('./lib/thumbnailAdapter');
const { DEFAULT_THRESHOLDS, deltaEStats, isWithinThresholds, comparePng } = require('./lib/thumbnailPerceptualDiff');
const { checkCapturedPng, classifyCapture, MIN_VISIBLE_RATIO } = require('./lib/thumbnailCaptureGate');

const SIZE = 64;

/** RGBA PNG from a per-pixel function (x, y) → [r, g, b, a?]. */
async function png(fn, size = SIZE) {
  const data = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const [r, g, b, a = 255] = fn(x, y);
      data.set([r, g, b, a], (y * size + x) * 4);
    }
  }
  return sharp(data, { raw: { width: size, height: size, channels: 4 } }).png().toBuffer();
}

/** A structured, colourful frame: diagonal gradient with rings. */
const scene = (shift = 0, gain = 1) => (x, y) => {
  const u = x / SIZE;
  const v = y / SIZE;
  const ring = 0.5 + 0.5 * Math.cos(Math.hypot(u - 0.5, v - 0.5) * 30);
  const clamp = n => Math.max(0, Math.min(255, Math.round(n)));
  return [clamp((255 * u + shift) * gain), clamp(255 * ring * gain), clamp((255 * v + shift) * gain)];
};

describe('adapter assertion', () => {
  // formatAdapterIdentity: vendor=… arch=… device=… desc=… fallback=yes|no
  const identityOf = (vendor, arch, desc, fallback = 'no') => `vendor=${vendor || '?'} arch=${arch || '?'} device=? desc=${desc || '?'} fallback=${fallback}`;
  const summary = (identity, type, attempt = 'HighPerformance') =>
    `Adapter attempt=${attempt} | adapter: ${identity} type=${type} | limits: maxTex2D=16384 storageTex=8 computeInvocations=1024 (sufficient)`
    + ' | device: maxTex2D=16384 | features: timestamp-query,subgroups,shader-f16 | surfaceFormat=rgba16float';
  const hardware = [
    'nvidia | ada | RTX 4090',
    'amd | rdna3 | Radeon RX 7900 XTX',
    'apple | metal-3 | Apple M3 Max',
    'intel | gen-12lp | Intel(R) Iris(R) Xe Graphics',
    { vendor: 'nvidia', architecture: 'ampere', device: '', description: 'NVIDIA GeForce RTX 3080' },
    // the renderer's own summary; the tail (limits, features) is never matched
    summary(identityOf('nvidia', 'ada', 'NVIDIA GeForce RTX 4090'), 'discrete'),
    summary(identityOf('intel', 'gen-12lp', 'Intel(R) Iris(R) Xe Graphics'), 'integrated', 'LowPower'),
    summary(identityOf('apple', 'metal-3', 'Apple M3 Max'), 'unknown'),
  ];
  const software = [
    ['google | swiftshader | SwiftShader driver', 'SwiftShader'],
    ['google | | SwiftShader Device (Subzero)', 'SwiftShader'],
    ['mesa | llvmpipe | llvmpipe (LLVM 17.0.6, 256 bits)', 'llvmpipe'],
    ['mesa | lavapipe | Lavapipe', 'Lavapipe'],
    ['mesa | softpipe | softpipe', 'softpipe'],
    ['microsoft | | Microsoft Basic Render Driver', 'Microsoft Basic Render Driver'],
    ['microsoft | warp | WARP', 'WARP'],
    [{ vendor: 'google', description: 'Vulkan CPU device' }, 'a CPU device'],
    [{ vendor: 'nvidia', description: 'RTX 4090', isFallbackAdapter: true }, 'a fallback adapter'],
    [summary(identityOf('google', 'swiftshader', 'SwiftShader driver', 'yes'), 'cpu', 'Undefined+forceFallback'), 'SwiftShader'],
    [summary(identityOf('mesa', '', 'some-driver'), 'unknown', 'Undefined+forceFallback'), 'a forced fallback adapter'],
    [summary(identityOf('mesa', '', 'Mesa Vulkan'), 'cpu'), 'a CPU device'],
    [summary(identityOf('mesa', '', 'some-driver', 'yes'), 'unknown'), 'a fallback adapter'],
    [summary(identityOf('', '', ''), 'unknown'), 'no adapter information reported'],
    ['', 'no adapter information reported'],
    [null, 'no adapter information reported'],
  ];

  it('accepts hardware adapters', () => {
    for (const info of hardware) {
      assert.equal(isSoftwareAdapter(info), false, describeAdapter(info));
      assert.equal(assertHardwareAdapter(info), describeAdapter(info));
    }
  });

  it('rejects SwiftShader, llvmpipe, Lavapipe, WARP, fallback adapters and an unreported adapter', () => {
    for (const [info] of software) assert.equal(isSoftwareAdapter(info), true, describeAdapter(info));
    for (const [info, name] of software) {
      const verdict = classifyAdapter(info);
      assert.ok(verdict.matched.includes(name) || verdict.matched === name, `${describeAdapter(info)} → ${verdict.matched}`);
    }
  });

  it('assertHardwareAdapter throws an error that names the adapter and the way out', () => {
    assert.throws(
      () => assertHardwareAdapter('google | swiftshader | SwiftShader driver'),
      err => err instanceof SoftwareAdapterError
        && err.code === 'software_adapter'
        && /SwiftShader driver/.test(err.message)
        && /--allow-software-adapter/.test(err.message)
        && /GPU capture pass/.test(err.message),
    );
    assert.throws(() => assertHardwareAdapter(''), /no adapter information reported/);
  });

  it('reads only the identity, type and attempt of a renderer summary', () => {
    const text = summary(identityOf('nvidia', 'ada', 'NVIDIA GeForce RTX 4090'), 'discrete');
    assert.equal(describeAdapter(text), 'vendor=nvidia arch=ada device=? desc=NVIDIA GeForce RTX 4090 fallback=no [type=discrete, attempt=HighPerformance]');
    assert.equal(isSoftwareAdapter(text.replace('features:', 'features: software cpu warp llvmpipe ')), false, 'the tail is ignored');
  });

  it('adapterLabel is a short name for manifests and failure notes', () => {
    assert.equal(adapterLabel(summary(identityOf('nvidia', 'ada', 'NVIDIA GeForce RTX 4090'), 'discrete')), 'NVIDIA GeForce RTX 4090 (nvidia ada)');
    assert.equal(adapterLabel(summary(identityOf('apple', 'metal-3', ''), 'unknown')), 'apple metal-3');
    assert.equal(adapterLabel({ vendor: 'a', description: 'd' }), 'a | d');
    assert.equal(adapterLabel(''), 'none');
    assert.equal(adapterLabel(null), 'none');
  });

  it('describeAdapter joins the fields of an info object and joined lists', () => {
    assert.equal(describeAdapter({ vendor: 'a', architecture: 'b', device: 'c', description: 'd' }), 'a | b | c | d');
    assert.equal(describeAdapter(['x', { vendor: 'y' }]), 'x | y');
  });
});

describe('perceptual diff', () => {
  it('identical images: ΔE 0, within the thresholds', async () => {
    const a = await png(scene());
    const { stats, within, resized } = await comparePng(a, a);
    assert.deepEqual({ mean: stats.mean, p95: stats.p95, max: stats.max }, { mean: 0, p95: 0, max: 0 });
    assert.equal(within, true);
    assert.equal(resized, false);
  });

  it('rounding-level differences stay within the defaults', async () => {
    const a = await png(scene());
    const b = await png((x, y) => scene()(x, y).map(c => Math.min(255, c + 1)));
    const { stats, within } = await comparePng(a, b);
    assert.ok(stats.mean > 0 && stats.mean < 1, `mean ${stats.mean}`);
    assert.equal(within, true);
  });

  it('a global drift (brightness) or a moved feature is outside the defaults', async () => {
    const a = await png(scene());
    const brighter = await png(scene(0, 0.6));
    const shifted = await png(scene(90));
    for (const other of [brighter, shifted]) {
      const { stats, within } = await comparePng(a, other);
      assert.equal(within, false, `mean ${stats.mean} p95 ${stats.p95}`);
    }
  });

  it('p95 catches a local change the mean misses', async () => {
    const a = await png(scene());
    // A 20×20 block (≈10% of the pixels, more than the 5% the percentile ignores) turns red: small mean, large tail.
    const b = await png((x, y) => (x < 20 && y < 20 ? [255, 0, 0] : scene()(x, y)));
    const { stats, within } = await comparePng(a, b);
    assert.ok(stats.mean < DEFAULT_THRESHOLDS.meanDeltaE * 20);
    assert.ok(stats.p95 > DEFAULT_THRESHOLDS.p95DeltaE, `p95 ${stats.p95}`);
    assert.equal(within, false);
  });

  it('resamples a different-sized candidate to the first image and says so', async () => {
    const a = await png(scene(), 64);
    const big = await png((x, y) => scene()(Math.floor(x / 2), Math.floor(y / 2)), 128);
    const { within, resized, stats } = await comparePng(a, big);
    assert.equal(resized, true);
    assert.equal(stats.pixels, 64 * 64);
    assert.equal(within, true);
  });

  it('thresholds are inclusive and configurable', () => {
    const stats = { mean: 1, p95: 4 };
    assert.equal(isWithinThresholds(stats), true);
    assert.equal(isWithinThresholds({ mean: 1.01, p95: 4 }), false);
    assert.equal(isWithinThresholds(stats, { meanDeltaE: 0.5, p95DeltaE: 4 }), false);
  });

  it('deltaEStats rejects short buffers', () => {
    assert.throws(() => deltaEStats(Buffer.alloc(4), Buffer.alloc(4), 2), RangeError);
  });
});

describe('pixel gate', () => {
  const verdict = async fn => checkCapturedPng(await png(fn));

  it('passes a structured frame', async () => {
    const v = await verdict(scene());
    assert.equal(v.ok, true);
    assert.equal(v.reason, null);
  });

  it('rejects an all-black frame', async () => {
    const v = await verdict(() => [0, 0, 0]);
    assert.deepEqual([v.ok, v.reason], [false, 'black_frame']);
  });

  it('rejects an all-transparent frame (which also reads black) as transparent_frame', async () => {
    const v = await verdict(() => [0, 0, 0, 0]);
    assert.deepEqual([v.ok, v.reason], [false, 'transparent_frame']);
    assert.match(v.detail, /visiblePixelRatio=0\.0000/);
    const coloured = await verdict(() => [200, 120, 40, 0]);
    assert.equal(coloured.reason, 'transparent_frame');
  });

  it('rejects a single flat colour', async () => {
    const v = await verdict(() => [90, 140, 200]);
    assert.deepEqual([v.ok, v.reason], [false, 'flat_frame']);
  });

  it('rejects a NaN-magenta frame', async () => {
    const v = await verdict(() => [255, 0, 255]);
    assert.deepEqual([v.ok, v.reason], [false, 'magenta_frame']);
  });

  it('a mostly-visible frame with a few transparent pixels is not transparent', async () => {
    const v = await verdict((x, y) => (x < 4 ? [0, 0, 0, 0] : scene()(x, y)));
    assert.equal(v.ok, true);
  });

  it('classifyCapture: transparent wins over black; the visible-pixel floor is 2%', () => {
    assert.equal(MIN_VISIBLE_RATIO, 0.02);
    assert.equal(classifyCapture({ visiblePixelRatio: 0.01, meanLuminance: 0, activePixelRatio: 0, maxChannelStd: 0 }), 'transparent_frame');
    assert.equal(classifyCapture({ visiblePixelRatio: 1, meanLuminance: 0, activePixelRatio: 0, maxChannelStd: 0 }), 'black_frame');
    assert.equal(classifyCapture({ visiblePixelRatio: 1, meanLuminance: 0.4, activePixelRatio: 0.9, maxChannelStd: 0.2, magentaPixelRatio: 0 }), null);
  });
});
