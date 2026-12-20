/**
 * Stage output mapping (#1676): program crop and edge blending on a software WebGPU device.
 * docs/STAGE_OUTPUTS.md.
 *
 * The product's own OutputPresenter is bundled into a blank page and run on a standalone
 * device: same shader, pipeline, uniform packing and capture as a stage window, over a
 * program texture whose content is known. The expected pixels come from a model written here
 * (its own sampling and mapping), and every check has a counterpart that must not match.
 *
 * No server or build needed beyond the project's sources.
 */
import { readFile } from 'node:fs/promises';
import { build } from 'esbuild';
import { expect, test, type Page } from '@playwright/test';
import { defaultOutputConfig, type OutputConfig } from '../src/output/outputConfig';
import { applyMat3, cornerPinInverse, type Mat3, type Quad, type Vec2 } from '../src/output/homography';

const ORIGIN = 'http://localhost:3477';

// ── The program: smooth, asymmetric, linear light ────────────────────────────

const PW = 400;
const PH = 100;

/** RGBA float program texture: a flip, a shift or a swapped axis all change it visibly. */
function makeProgram(): number[] {
  const out: number[] = [];
  for (let y = 0; y < PH; y++) {
    for (let x = 0; x < PW; x++) {
      const u = (x + 0.5) / PW;
      const v = (y + 0.5) / PH;
      out.push(0.15 + 0.7 * u, 0.15 + 0.7 * v, 0.5 + 0.35 * Math.sin(2 * Math.PI * (3 * u + 2 * v)), 1);
    }
  }
  return out;
}

const PROGRAM = makeProgram();

/** Bilinear sample with clamped edges, as the output shader does with textureLoad. */
function sample(u: number, v: number, channel: number): number {
  const px = u * PW - 0.5;
  const py = v * PH - 0.5;
  const x0 = Math.floor(px);
  const y0 = Math.floor(py);
  const fx = px - x0;
  const fy = py - y0;
  const at = (x: number, y: number) =>
    PROGRAM[(Math.min(PH - 1, Math.max(0, y)) * PW + Math.min(PW - 1, Math.max(0, x))) * 4 + channel] as number;
  return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) + (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy;
}

const encode = (linear: number) => Math.round(Math.min(1, Math.max(0, linear)) ** (1 / 2.2) * 255);

// ── The model ────────────────────────────────────────────────────────────────

/** Output UV → surface UV, or null outside the surface. */
type Surface = (ouv: Vec2) => Vec2 | null;

function pinSurface(corners: Quad): Surface {
  const inv = cornerPinInverse(corners) as Mat3;
  return (ouv) => {
    const s = applyMat3(inv, ouv);
    return s && s[0] >= 0 && s[0] <= 1 && s[1] >= 0 && s[1] <= 1 ? s : null;
  };
}

interface Model {
  config: OutputConfig;
  generative: boolean;
  surface?: Surface;
}

/** The linear-light edge weight and black lift, written from the description, not from edgeBlend.ts. */
function blendAt({ blend }: OutputConfig, sx: number, sy: number): { weight: number; lift: number } {
  const half = (t: number) => 0.5 * (2 * t) ** blend.curve;
  const ramp = (distance: number, width: number) => {
    if (width <= 0 || distance >= width) return 1;
    const t = distance / width;
    return t < 0.5 ? half(t) : 1 - half(1 - t);
  };
  const w = ramp(sx, blend.left) * ramp(1 - sx, blend.right) * ramp(sy, blend.top) * ramp(1 - sy, blend.bottom);
  const layers = (lo: number, hi: number, s: number) => ({
    here: s < lo || s > 1 - hi ? 2 : 1,
    most: lo + hi > 0 ? 2 : 1,
  });
  const x = layers(blend.left, blend.right, sx);
  const y = layers(blend.top, blend.bottom, sy);
  return { weight: w ** (2.2 / blend.gamma), lift: (x.most * y.most - x.here * y.here) * blend.blackLift ** 2.2 };
}

function expected({ config, generative, surface = pinSurface(config.corners) }: Model, width: number, height: number): Uint8Array {
  const out = new Uint8Array(width * height * 4);
  const { crop } = config;
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      out[i + 3] = 255;
      const s = surface([(x + 0.5) / width, (y + 0.5) / height]);
      if (!s) continue;
      const u = crop.x + s[0] * crop.width;
      const v = crop.y + s[1] * crop.height;
      const { weight, lift } = blendAt(config, s[0], s[1]);
      for (let c = 0; c < 3; c++) out[i + c] = encode(lift + sample(u, generative ? 1 - v : v, c) * weight * (1 - lift));
    }
  }
  return out;
}

/** Fraction of pixels whose RGB differs by more than `tol` bytes (or are not opaque). */
function mismatch(got: ArrayLike<number>, want: ArrayLike<number>, tol: number): number {
  let bad = 0;
  const n = want.length / 4;
  for (let p = 0; p < n; p++) {
    const i = p * 4;
    let d = 0;
    for (let c = 0; c < 3; c++) d = Math.max(d, Math.abs((got[i + c] ?? 0) - (want[i + c] ?? 0)));
    if (d > tol || got[i + 3] !== 255) bad++;
  }
  return bad / n;
}

// ── The harness: the real presenter in a blank page ──────────────────────────

let bundle = '';

test.beforeAll(async () => {
  const result = await build({
    stdin: {
      contents: "export { OutputPresenter } from './src/renderer/webgpu/outputs';",
      resolveDir: process.cwd(),
      loader: 'ts',
    },
    bundle: true,
    write: false,
    format: 'iife',
    globalName: 'pxOutputs',
    plugins: [{
      name: 'raw',
      setup(b) {
        b.onResolve({ filter: /\?raw$/ }, (a) => ({ path: new URL(a.path.slice(0, -4), `file://${a.resolveDir}/`).pathname, namespace: 'raw' }));
        b.onLoad({ filter: /.*/, namespace: 'raw' }, async (a) => ({ contents: await readFile(a.path, 'utf8'), loader: 'text' }));
      },
    }],
  });
  bundle = result.outputFiles[0]?.text ?? '';
});

interface Shot {
  config: unknown;
  generative: boolean;
  width: number;
  height: number;
}

/** Capture each shot through one presenter on one device; fails on any GPU error. */
async function render(page: Page, shots: Shot[]): Promise<number[][]> {
  await page.route(`${ORIGIN}/**`, (route) => route.fulfill({ contentType: 'text/html', body: '<!doctype html><title>stage mapping</title>' }));
  await page.goto(`${ORIGIN}/`);
  await page.addScriptTag({ content: bundle });
  const result = await page.evaluate(async ({ shots, program, PW, PH }) => {
    const adapter = await navigator.gpu.requestAdapter();
    if (!adapter) throw new Error('Software WebGPU adapter required');
    const device = await adapter.requestDevice();
    const errors: string[] = [];
    device.addEventListener('uncapturederror', (e) => errors.push(e.error.message));
    device.pushErrorScope('validation');
    const texture = device.createTexture({
      size: [PW, PH], format: 'rgba32float', usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST,
    });
    device.queue.writeTexture({ texture }, new Float32Array(program), { bytesPerRow: PW * 16 }, [PW, PH]);
    const presenter = new (window as any).pxOutputs.OutputPresenter();
    const images: number[][] = [];
    for (const [i, shot] of shots.entries()) {
      const id = `o${i}`;
      const canvas = new OffscreenCanvas(shot.width, shot.height);
      const attached = presenter.attach(device, id, canvas, { width: shot.width, height: shot.height }, shot.config, 'rgba8unorm');
      if (!attached.ok) throw new Error(attached.error);
      // The frame path (swapchain pass), then the read-back of the same pass.
      const encoder = device.createCommandEncoder();
      presenter.encode(encoder, texture, shot.generative);
      device.queue.submit([encoder.finish()]);
      const r = await presenter.capture(id, texture, shot.generative, { width: shot.width, height: shot.height });
      if (!r.ok) throw new Error(r.error);
      images.push(Array.from(r.rgba as Uint8Array));
      presenter.detach(id);
    }
    const scope = await device.popErrorScope();
    return { images, errors, scope: scope?.message ?? null };
  }, { shots, program: PROGRAM, PW, PH });
  expect(result.scope).toBeNull();
  expect(result.errors).toEqual([]);
  return result.images;
}

// ── Crop ─────────────────────────────────────────────────────────────────────

const PIN: Quad = [[0.1, 0.06], [0.95, 0.02], [0.9, 0.96], [0.05, 0.88]];
const W = 240;
const H = 100;

for (const generative of [false, true]) {
  const input = generative ? 'generative (Y-flipped) input' : 'image input';

  test(`an output shows its crop of the program, through the corner pin (${input})`, async ({ page }) => {
    const config: OutputConfig = { ...defaultOutputConfig(), corners: PIN, crop: { x: 0.3, y: 0.1, width: 0.5, height: 0.6 } };
    const [got] = await render(page, [{ config, generative, width: W, height: H }]) as [number[]];
    const ratio = mismatch(got, expected({ config, generative }, W, H), 3);
    expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the crop model`).toBeLessThan(0.01);
    // Sensitive to what it claims to check: the whole program, and the other Y orientation, do not match.
    const uncropped = { ...config, crop: defaultOutputConfig().crop };
    expect(mismatch(got, expected({ config: uncropped, generative }, W, H), 3)).toBeGreaterThan(0.3);
    expect(mismatch(got, expected({ config, generative: !generative }, W, H), 3)).toBeGreaterThan(0.3);
  });
}

// ── Edge blend ───────────────────────────────────────────────────────────────

const blendOf = (patch: Partial<OutputConfig['blend']>): OutputConfig['blend'] => ({ ...defaultOutputConfig().blend, ...patch });

for (const generative of [false, true]) {
  const input = generative ? 'generative (Y-flipped) input' : 'image input';

  test(`ramps, blend gamma and black lift match the model, with a crop and a pin (${input})`, async ({ page }) => {
    const config: OutputConfig = {
      ...defaultOutputConfig(),
      corners: PIN,
      crop: { x: 0.2, y: 0.15, width: 0.6, height: 0.7 },
      // Deliberately lopsided, so a swapped or flipped edge is visible.
      blend: blendOf({ left: 0.35, top: 0.25, right: 0.15, curve: 3, gamma: 1.8, blackLift: 0.12 }),
    };
    const [got] = await render(page, [{ config, generative, width: W, height: H }]) as [number[]];
    const ratio = mismatch(got, expected({ config, generative }, W, H), 3);
    expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the blend model`).toBeLessThan(0.01);
    const hard = { ...config, blend: blendOf({}) };
    expect(mismatch(got, expected({ config: hard, generative }, W, H), 3)).toBeGreaterThan(0.25);
  });
}

/**
 * Two outputs with complementary crops and a shared strip, each as a real projector would draw
 * it, decoded to linear light and added: the strip must equal the uncropped program.
 */
const TOLERANCE = 2; // 8-bit levels after re-encoding the sum (two roundings of ±0.5 each)

interface Pair {
  name: string;
  axis: 'x' | 'y';
  /** Each output's crop length and the shared length, in program pixels along the axis. */
  length: number;
  overlap: number;
}

const PAIRS: Pair[] = [
  { name: 'side by side', axis: 'x', length: 250, overlap: 100 },
  { name: 'stacked', axis: 'y', length: 60, overlap: 20 },
];

for (const pair of PAIRS) {
  for (const generative of [false, true]) {
    for (const curve of [2, 1]) {
      const input = generative ? 'generative input' : 'image input';
      test(`two ${pair.name} outputs add up to the program in the overlap (${input}, curve ${curve})`, async ({ page }) => {
        const total = pair.axis === 'x' ? PW : PH;
        const second = total - pair.length; // where the second crop starts
        const fraction = pair.overlap / pair.length;
        const outW = pair.axis === 'x' ? pair.length : PW;
        const outH = pair.axis === 'y' ? pair.length : PH;
        const crop = (start: number) => (pair.axis === 'x'
          ? { x: start / total, y: 0, width: pair.length / total, height: 1 }
          : { x: 0, y: start / total, width: 1, height: pair.length / total });
        const config = (start: number, edge: 'left' | 'right' | 'top' | 'bottom', blended: boolean): OutputConfig => ({
          ...defaultOutputConfig(),
          crop: crop(start),
          blend: blendOf(blended ? { [edge]: fraction, curve } : {}),
        });
        const [firstEdge, secondEdge] = pair.axis === 'x' ? ['right', 'left'] as const : ['bottom', 'top'] as const;
        const shot = (c: OutputConfig, width: number, height: number): Shot => ({ config: c, generative, width, height });
        const images = await render(page, [
          shot(defaultOutputConfig(), PW, PH),
          shot(config(0, firstEdge, true), outW, outH),
          shot(config(second, secondEdge, true), outW, outH),
          shot(config(0, firstEdge, false), outW, outH),
          shot(config(second, secondEdge, false), outW, outH),
        ]);
        const [whole, a, b, hardA, hardB] = images as [number[], number[], number[], number[], number[]];

        /** The summed light of two outputs over the shared strip, against the whole program. */
        const compare = (first: number[], other: number[]) => {
          let worst = 0;
          let bad = 0;
          let n = 0;
          const linear = (v: number) => (v / 255) ** 2.2;
          for (let along = second; along < pair.length; along++) {
            for (let across = 0; across < (pair.axis === 'x' ? PH : PW); across++) {
              const [px, py] = pair.axis === 'x' ? [along, across] : [across, along];
              const wholeAt = (py * PW + px) * 4;
              const firstAt = (py * outW + px) * 4;
              const otherAt = pair.axis === 'x' ? (py * outW + (px - second)) * 4 : ((py - second) * outW + px) * 4;
              let d = 0;
              for (let c = 0; c < 3; c++) {
                const sum = linear(first[firstAt + c] as number) + linear(other[otherAt + c] as number);
                d = Math.max(d, Math.abs(Math.round(sum ** (1 / 2.2) * 255) - (whole[wholeAt + c] as number)));
              }
              worst = Math.max(worst, d);
              if (d > TOLERANCE) bad++;
              n++;
            }
          }
          return { worst, ratio: bad / n, n };
        };

        const blended = compare(a, b);
        expect(blended.n).toBe(pair.overlap * (pair.axis === 'x' ? PH : PW));
        expect(blended.worst, `worst difference ${blended.worst} levels`).toBeLessThanOrEqual(TOLERANCE);
        // With blending off the strip gets two projectors' light: the same check fails.
        const hard = compare(hardA, hardB);
        expect(hard.ratio).toBeGreaterThan(0.95);
        expect(hard.worst).toBeGreaterThan(30);
      });
    }
  }
}

test('the align pattern marks the crop edge of one output where the other ends its ramp', async ({ page }) => {
  const base = { ...defaultOutputConfig(), testPattern: 'align' as const };
  // A shows 0..250 of the program and ramps over its last 100; B shows 150..400.
  const a: OutputConfig = { ...base, crop: { x: 0, y: 0, width: 0.625, height: 1 }, blend: blendOf({ right: 0.4 }) };
  const b: OutputConfig = { ...base, crop: { x: 0.375, y: 0, width: 0.625, height: 1 }, blend: blendOf({ left: 0.4 }) };
  const images = await render(page, [a, b].map((config) => ({ config, generative: false, width: 250, height: PH })));
  const [gotA, gotB] = images as [number[], number[]];
  const rgb = (image: number[], x: number) => image.slice((37 * 250 + x) * 4, (37 * 250 + x) * 4 + 3) as [number, number, number];
  const isOrange = ([r, g, blue]: [number, number, number]) => r > 230 && g > 80 && g < 190 && blue < 60;
  const isCyan = ([r, g, blue]: [number, number, number]) => r < 90 && g > 180 && blue > 230;
  // Program column 150: A's ramp starts (cyan), B's picture starts (orange).
  expect(isCyan(rgb(gotA, 150))).toBe(true);
  expect(isOrange(rgb(gotB, 0))).toBe(true);
  // Program column 249: A's picture ends (orange), B's ramp ends (cyan).
  expect(isOrange(rgb(gotA, 249))).toBe(true);
  expect(isCyan(rgb(gotB, 99))).toBe(true);
});
