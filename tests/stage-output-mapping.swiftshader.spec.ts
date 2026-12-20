/**
 * Stage output mapping (#1676): program crop, edge blending and mesh warp on a software WebGPU
 * device. docs/STAGE_OUTPUTS.md.
 *
 * The product's own OutputPresenter is bundled into a blank page and run on a standalone
 * device: same shader, pipeline, uniform packing and capture as a stage window, over a
 * program texture whose content is known. The expected pixels come from a model written here
 * (its own sampling and mapping), and every check has a counterpart that must not match.
 *
 * Those need only the sources. The last tests run the whole app (worker and `?renderer=main`)
 * from a production build: `npm run build && npm run test:engine2`.
 */
import { readFile } from 'node:fs/promises';
import { build } from 'esbuild';
import { expect, test, type Page } from '@playwright/test';
import {
  installGpuUncapturedErrorHook,
  readGpuUncapturedErrors,
  startStaticServer,
  stopStaticServer,
  waitForBootDefaultShader,
} from './helpers/rendererHarness';
import { defaultOutputConfig, type OutputConfig } from '../src/output/outputConfig';
import { applyMat3, cornerPinInverse, squareToQuad, type Mat3, type Quad, type Vec2 } from '../src/output/homography';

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

// ── Warp mesh ────────────────────────────────────────────────────────────────

/**
 * The warp written a second way: Hermite cubics with central-difference tangents (which is
 * what Catmull-Rom is), solved backwards per output pixel by Newton's method. Nothing here
 * comes from src/output/meshWarp.ts.
 */
function meshSurface(corners: Quad, mesh: { cols: number; rows: number; offsets: Vec2[] }): Surface {
  const forward = squareToQuad(corners) as Mat3;
  const start = pinSurface(corners);
  const inverse = cornerPinInverse(corners) as Mat3;

  const spline = (values: number[], x: number): number => {
    const n = values.length;
    // One phantom point each side, continuing the end segment in a straight line.
    const p = [2 * values[0]! - values[1]!, ...values, 2 * values[n - 1]! - values[n - 2]!];
    const k = Math.min(n - 2, Math.max(0, Math.floor(x)));
    const t = x - k;
    const [before, a, b, after] = [p[k]!, p[k + 1]!, p[k + 2]!, p[k + 3]!];
    const [ma, mb] = [(b - before) / 2, (after - a) / 2];
    const t2 = t * t;
    const t3 = t2 * t;
    return (2 * t3 - 3 * t2 + 1) * a + (t3 - 2 * t2 + t) * ma + (-2 * t3 + 3 * t2) * b + (t3 - t2) * mb;
  };
  const offset = (u: number, v: number, axis: 0 | 1): number => {
    const column = Array.from({ length: mesh.rows }, (_, j) =>
      spline(mesh.offsets.slice(j * mesh.cols, (j + 1) * mesh.cols).map((o) => o[axis]), u * (mesh.cols - 1)));
    return spline(column, v * (mesh.rows - 1));
  };
  const warp = (u: number, v: number): Vec2 => {
    const pinned = applyMat3(forward, [u, v]) as Vec2;
    return [pinned[0] + offset(u, v, 0), pinned[1] + offset(u, v, 1)];
  };

  return (ouv) => {
    let [u, v] = start(ouv) ?? (applyMat3(inverse, ouv) as Vec2);
    u = Math.min(1, Math.max(0, u));
    v = Math.min(1, Math.max(0, v));
    for (let i = 0; i < 20; i++) {
      const [x, y] = warp(u, v);
      const [ex, ey] = [x - ouv[0], y - ouv[1]];
      if (Math.abs(ex) < 1e-7 && Math.abs(ey) < 1e-7) {
        return u >= 0 && u <= 1 && v >= 0 && v <= 1 ? [u, v] : null;
      }
      const h = 1e-6;
      const [xu, yu] = warp(u + h, v);
      const [xv, yv] = warp(u, v + h);
      const [a, b, c, d] = [(xu - x) / h, (xv - x) / h, (yu - y) / h, (yv - y) / h];
      const det = a * d - b * c;
      if (Math.abs(det) < 1e-12) return null;
      // Stay near the surface: the spline is only defined on it.
      u = Math.min(1.2, Math.max(-0.2, u - (d * ex - b * ey) / det));
      v = Math.min(1.2, Math.max(-0.2, v - (a * ey - c * ex) / det));
    }
    return null;
  };
}

/** A curved screen: the middle bows down and right, the top edge sags, one side point pulls in. */
const bowed = (cols: number, rows: number) => ({
  cols,
  rows,
  offsets: Array.from({ length: cols * rows }, (_, k): Vec2 => {
    const u = (k % cols) / (cols - 1);
    const v = Math.floor(k / cols) / (rows - 1);
    const bow = Math.sin(Math.PI * u) * Math.sin(Math.PI * v);
    return [
      0.05 * bow - (u === 1 && v > 0 && v < 1 ? 0.03 : 0),
      0.09 * bow + (v === 0 ? 0.06 * Math.sin(Math.PI * u) : 0),
    ];
  }),
});

const MW = 320;
const MH = 180;

for (const [cols, rows] of [[3, 3], [6, 4], [9, 9]] as const) {
  for (const generative of [false, true]) {
    const input = generative ? 'generative input' : 'image input';
    test(`a ${cols}×${rows} mesh warps the surface like the model, and not like the bare pin (${input})`, async ({ page }) => {
      test.setTimeout(180_000);
      const config: OutputConfig = {
        ...defaultOutputConfig(),
        corners: PIN,
        crop: { x: 0.1, y: 0.2, width: 0.8, height: 0.7 },
        blend: blendOf({ right: 0.3, top: 0.2 }),
        mesh: bowed(cols, rows),
      };
      const [got] = await render(page, [{ config, generative, width: MW, height: MH }]) as [number[]];
      const warped = expected({ config, generative, surface: meshSurface(PIN, config.mesh!) }, MW, MH);
      const ratio = mismatch(got, warped, 3);
      expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the warp model`).toBeLessThan(0.01);
      const unwarped = mismatch(got, expected({ config, generative }, MW, MH), 3);
      expect(unwarped, 'the bare corner pin must not match a warped render').toBeGreaterThan(0.2);
    });
  }
}

test('a flat mesh is byte-for-byte the corner pin, and the triangle path keeps perspective', async ({ page }) => {
  // A strong keystone: interpolating the triangles without perspective would be visibly wrong.
  const keystone: Quad = [[0.3, 0.05], [0.7, 0.05], [0.98, 0.95], [0.02, 0.95]];
  const config: OutputConfig = { ...defaultOutputConfig(), corners: keystone };
  const flat = { ...config, mesh: { cols: 4, rows: 4, offsets: Array.from({ length: 16 }, (): Vec2 => [0, 0]) } };
  // A millionth of the output is no visible warp, but it takes the triangle path.
  const hair = { ...flat, mesh: { ...flat.mesh, offsets: flat.mesh.offsets.map((o, i): Vec2 => (i === 5 ? [1e-6, 0] : o)) } };
  const images = await render(page, [config, flat, hair].map((c) => ({ config: c, generative: false, width: MW, height: MH })));
  const [pin, flatMesh, triangles] = images as [number[], number[], number[]];
  expect(flatMesh).toEqual(pin);
  const ratio = mismatch(triangles, expected({ config, generative: false }, MW, MH), 3);
  expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the pin model`).toBeLessThan(0.01);
});

test('the marker dot sits on the warped mesh point', async ({ page }) => {
  const mesh = bowed(3, 3);
  const config: OutputConfig = { ...defaultOutputConfig(), corners: PIN, mesh, marker: [0.5, 0.5] };
  const [got] = await render(page, [{ config, generative: false, width: MW, height: MH }]) as [number[]];
  const forward = squareToQuad(PIN) as Mat3;
  const [px, py] = applyMat3(forward, [0.5, 0.5]) as Vec2;
  const [ox, oy] = mesh.offsets[4]!;
  const at = (x: number, y: number) => got.slice((y * MW + x) * 4, (y * MW + x) * 4 + 3);
  expect(at(Math.round((px + ox) * MW), Math.round((py + oy) * MH))).toEqual([255, expect.any(Number), expect.any(Number)]);
  expect((at(Math.round((px + ox) * MW), Math.round((py + oy) * MH))[1] as number)).toBeLessThan(120);
  // Not where the flat pin would have put it.
  expect((at(Math.round(px * MW), Math.round(py * MH))[0] as number)).toBeLessThan(250);
});

// ── Through the app: the config crosses to the renderer and the stage drives it ──

const APP_PORT = 3478;

test.describe('mapping in the running app', () => {
  test.beforeAll(async () => {
    await startStaticServer(APP_PORT, { isolated: process.env.PX_ISOLATED === '1' });
  });
  test.afterAll(async () => {
    await stopStaticServer();
  });

  /** The 'bars' pattern is drawn in program UV (encoded values), so it shows the whole mapping. */
  function expectedBars(config: OutputConfig, surface: Surface, width: number, height: number): Uint8Array {
    const bars = [[1, 1, 1], [1, 1, 0], [0, 1, 1], [0, 1, 0], [1, 0, 1], [1, 0, 0], [0, 0, 1]];
    const out = new Uint8Array(width * height * 4);
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const i = (y * width + x) * 4;
        out[i + 3] = 255;
        const s = surface([(x + 0.5) / width, (y + 0.5) / height]);
        if (!s) continue;
        const u = config.crop.x + s[0] * config.crop.width;
        const v = config.crop.y + s[1] * config.crop.height;
        const bar = bars[Math.min(6, Math.floor(u * 7))]!;
        const { weight } = blendAt(config, s[0], s[1]);
        for (let c = 0; c < 3; c++) out[i + c] = encode((v > 0.7 ? u : 0.75 * bar[c]!) ** 2.2 * weight);
      }
    }
    return out;
  }

  for (const mode of ['worker', 'main'] as const) {
    test(`crop, blend and mesh reach the renderer, and the stage keys move mesh points (${mode})`, async ({ page, context }) => {
      test.setTimeout(180_000);
      await installGpuUncapturedErrorHook(page);
      await page.goto(`http://localhost:${APP_PORT}/?renderer=${mode}&testMode=1`, { waitUntil: 'load' });
      await page.waitForFunction(() => (window as any).__pixelocity__?.renderer != null, null, { timeout: 60_000 });
      await waitForBootDefaultShader(page);
      const frames = () => page.evaluate(() => (window as any).__pixelocity__.renderer.getOutputBackend()?.getOutputStatus()[0]?.framesPresented ?? 0);
      const moreFrames = async () => {
        const before = await frames();
        await expect.poll(frames, { timeout: 30_000 }).toBeGreaterThan(before + 2);
      };

      await page.getByRole('button', { name: /Stage/ }).first().click();
      const popup = context.waitForEvent('page');
      await page.getByRole('button', { name: 'Open stage window' }).click();
      const stage = await popup;
      await stage.waitForLoadState('load');
      await expect.poll(frames, { timeout: 60_000 }).toBeGreaterThan(3);

      // Operator: type the crop and blend in the panel, then bend the middle point from the stage.
      const type = async (label: string, value: string) => {
        await page.getByLabel(label, { exact: true }).fill(value);
        await page.getByLabel(label, { exact: true }).press('Enter');
      };
      await type('Crop W', '0.625');
      await type('Right', '0.4');
      await stage.keyboard.press('m');
      for (let i = 0; i < 5; i++) await stage.keyboard.press('Shift+ArrowDown');
      await expect(page.getByLabel('Edit mesh points')).toBeChecked();
      await stage.keyboard.press('m');
      await expect(page.getByLabel('Edit mesh points')).not.toBeChecked();
      await stage.keyboard.press('t'); // grid
      await stage.keyboard.press('t'); // crosshatch
      await stage.keyboard.press('t'); // bars
      await moreFrames();

      const saved = await page.evaluate(() => JSON.parse(localStorage.getItem('pixelocity.stageOutputs.v1') ?? '{}')['stage-1']);
      expect(saved.crop).toMatchObject({ width: 0.625 });
      expect(saved.blend).toMatchObject({ right: 0.4 });
      expect(saved.mesh.offsets[4][1]).toBeGreaterThan(0.05);
      expect(saved).not.toHaveProperty('marker');

      const shot = await page.evaluate(async ([w, h]) => {
        const backend = (window as any).__pixelocity__.renderer.getOutputBackend();
        const r = await backend.captureOutputFrame('stage-1', { width: w, height: h });
        return r.ok ? { rgba: Array.from(r.rgba as Uint8Array), error: null } : { rgba: [], error: r.error as string };
      }, [MW, MH]);
      expect(await readGpuUncapturedErrors(page)).toEqual([]);
      expect((await page.evaluate(() => (window as any).__pixelocity__.renderer.getOutputBackend().getOutputStatus()))[0]?.lastError).toBeUndefined();
      // As in stage-output-b2: some software WebGPU builds cannot map a buffer on the renderer's device.
      test.skip(/external Instance/i.test(shot.error ?? ''), `renderer device cannot map buffers here: ${shot.error}`);
      expect(shot.error).toBeNull();
      const config: OutputConfig = { ...defaultOutputConfig(), crop: saved.crop, blend: saved.blend, mesh: saved.mesh };
      const ratio = mismatch(shot.rgba, expectedBars(config, meshSurface(config.corners, config.mesh!), MW, MH), 6);
      expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the model`).toBeLessThan(0.02);
      const { mesh: _flat, ...bare } = config;
      expect(mismatch(shot.rgba, expectedBars(bare as OutputConfig, pinSurface(config.corners), MW, MH), 6)).toBeGreaterThan(0.02);
      await stage.close();
    });
  }
});
