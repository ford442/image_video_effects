/**
 * The first and the last step of a frame on a software WebGPU device (docs/COLOR_PIPELINE.md):
 * input downscale, encode, dither, upscale filter, and the colour contract of a still.
 *
 *  - Passes: the product's own pipelines, bundled into a blank page and run on a standalone device
 *    over textures whose content is known. Needs only the sources.
 *  - App: a still through a pass-through shader in the running app, read back from the working
 *    texture (captureThumbnailPng), from the presented canvas and from an offline render. Needs a
 *    production build: `npm run build && npm run test:engine2 -- present-quality`.
 *
 * SwiftShader is not a performance reference: pass cost is measured on a real GPU only.
 */
import { readFileSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { build } from 'esbuild';
import { expect, test, type Browser, type Page } from '@playwright/test';
import sharp from 'sharp';
import { ditherCode, longestRun, presentEncode } from '../src/test-utils/presentModel';
import { startStaticServer, stopStaticServer, waitForBootDefaultShader } from './helpers/rendererHarness';

const PORT = 3482;
const BLANK = 'http://localhost:3483';

// ── Passes ───────────────────────────────────────────────────────────────────

let bundle = '';

test.beforeAll(async () => {
  const result = await build({
    stdin: {
      contents: `
        export { createBlitBindGroup, createBlitPipeline } from './src/renderer/webgpu/pipeline';
        export { WebGPUPresenter } from './src/renderer/webgpu/present';
        export { createDisabledTimestampQueries } from './src/renderer/webgpu/WebGPUTiming';
        export { toDirectPresentVariant } from './src/renderer/webgpu/directPresent';
        export { OutputPresenter } from './src/renderer/webgpu/outputs';`,
      resolveDir: process.cwd(),
      loader: 'ts',
    },
    bundle: true,
    write: false,
    format: 'iife',
    globalName: 'px',
    define: { 'import.meta.env': '{}', 'process.env': '{}' },
    logLevel: 'error',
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

/** A float RGBA picture. */
interface Picture {
  width: number;
  height: number;
  data: Float32Array;
}

function picture(width: number, height: number, at: (x: number, y: number) => readonly [number, number, number]): Picture {
  const data = new Float32Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) data.set([...at(x, y), 1], (y * width + x) * 4);
  }
  return { width, height, data };
}

interface Job {
  /**
   * scale: the input pass, float result. blit / direct / output: 8-bit RGBA as presented on the
   * canvas, written by a direct-present variant (unscaled only), and on a stage output.
   */
  pass: 'scale' | 'blit' | 'direct' | 'output';
  src: Picture;
  width: number;
  height: number;
  dither?: boolean;
  sharp?: boolean;
}

/** A pass-through compute shader in the catalog's shape; the harness makes its direct variant. */
const COMPUTE = `
@group(0) @binding(1) var readTexture: texture_2d<f32>;
@group(0) @binding(2) var writeTexture: texture_storage_2d<rgba32float, write>;
@compute @workgroup_size(8, 8, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (any(gid.xy >= textureDimensions(readTexture))) { return; }
  textureStore(writeTexture, vec2<i32>(gid.xy), textureLoad(readTexture, gid.xy, 0));
}`;

/** Run every job on one device; fails on any GPU error. */
async function run(page: Page, jobs: Job[]): Promise<Array<Float32Array | Uint8Array>> {
  await page.route(`${BLANK}/**`, (route) => route.fulfill({ contentType: 'text/html', body: '<!doctype html><title>present passes</title>' }));
  await page.goto(`${BLANK}/`);
  await page.addScriptTag({ content: bundle });
  const wire = jobs.map(({ src, ...job }) => ({
    ...job, sw: src.width, sh: src.height, data: Buffer.from(src.data.buffer).toString('base64'),
  }));
  const result = await page.evaluate(async ({ jobs, COMPUTE }) => {
    const px = (window as any).px;
    const adapter = await navigator.gpu.requestAdapter();
    if (!adapter) throw new Error('Software WebGPU adapter required');
    const storage = adapter.features.has('bgra8unorm-storage');
    const device = await adapter.requestDevice({ requiredFeatures: storage ? ['bgra8unorm-storage'] : [] });
    // The canvas format; a device that cannot store to it checks the same code on rgba8unorm.
    const format: GPUTextureFormat = storage ? 'bgra8unorm' : 'rgba8unorm';
    const errors: string[] = [];
    device.addEventListener('uncapturederror', (e) => errors.push(e.error.message));
    device.pushErrorScope('validation');

    const fromBase64 = (text: string) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
    const toBase64 = (bytes: Uint8Array) => {
      let text = '';
      for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
      return btoa(text);
    };
    const texture = (w: number, h: number, fmt: GPUTextureFormat, usage: number) => device.createTexture({ size: [w, h], format: fmt, usage });
    /** Tightly packed rows of a texture, RGBA order. */
    const read = async (tex: GPUTexture, bytesPerPixel: number) => {
      const row = Math.ceil((tex.width * bytesPerPixel) / 256) * 256;
      const buffer = device.createBuffer({ size: row * tex.height, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
      const encoder = device.createCommandEncoder();
      encoder.copyTextureToBuffer({ texture: tex }, { buffer, bytesPerRow: row }, [tex.width, tex.height]);
      device.queue.submit([encoder.finish()]);
      await buffer.mapAsync(GPUMapMode.READ);
      const mapped = new Uint8Array(buffer.getMappedRange());
      const out = new Uint8Array(tex.width * tex.height * bytesPerPixel);
      for (let y = 0; y < tex.height; y++) out.set(mapped.subarray(y * row, y * row + tex.width * bytesPerPixel), y * tex.width * bytesPerPixel);
      buffer.unmap();
      if (tex.format === 'bgra8unorm') for (let i = 0; i < out.length; i += 4) [out[i], out[i + 2]] = [out[i + 2]!, out[i]!];
      return out;
    };

    const T = GPUTextureUsage;
    const probe = texture(1, 1, 'rgba32float', T.TEXTURE_BINDING);
    // The upscale filter is compiled into the present pipelines.
    const soft = px.createBlitPipeline(device, format, probe, 'rgba32float', null, 0);
    const crisp = px.createBlitPipeline(device, format, probe, 'rgba32float', null, 0.5);
    const compute = async (dither: boolean) => {
      const code = (px.toDirectPresentVariant(COMPUTE, dither) as string).replaceAll('<bgra8unorm,', `<${format},`);
      return device.createComputePipelineAsync({ layout: 'auto', compute: { module: device.createShaderModule({ code }), entryPoint: 'main' } });
    };

    const out: string[] = [];
    for (const job of jobs) {
      const src = texture(job.sw, job.sh, 'rgba32float', T.TEXTURE_BINDING | T.COPY_DST);
      device.queue.writeTexture({ texture: src }, fromBase64(job.data), { bytesPerRow: job.sw * 16 }, [job.sw, job.sh]);
      const encoder = device.createCommandEncoder();
      if (job.pass === 'scale') {
        const target = texture(job.width, job.height, 'rgba32float', T.RENDER_ATTACHMENT | T.COPY_SRC);
        new px.WebGPUPresenter().encodeInputCopy({
          device, sourceTex: src, readTex: target, resolutionScale: 1,
          canvasW: job.sw, canvasH: job.sh, scaledW: job.width, scaledH: job.height,
          scaleCopyPipeline: soft.scaleCopyPipeline, blitBindGroupLayout: soft.blitBindGroupLayout,
          timestampRuntime: px.createDisabledTimestampQueries(),
        }, encoder);
        device.queue.submit([encoder.finish()]);
        out.push(toBase64(await read(target, 16)));
      } else if (job.pass === 'output') {
        const presenter = new px.OutputPresenter();
        presenter.setPresentQuality?.({ dither: !!job.dither, upscale: job.sharp ? 'sharp' : 'bilinear' });
        const attached = presenter.attach(device, 'o', new OffscreenCanvas(8, 8), { width: job.width, height: job.height }, {}, 'rgba8unorm');
        if (!attached.ok) throw new Error(attached.error);
        const shot = await presenter.capture('o', src, false, { width: job.width, height: job.height });
        if (!shot.ok) throw new Error(shot.error);
        out.push(toBase64(new Uint8Array(shot.rgba)));
        presenter.detach('o');
      } else if (job.pass === 'direct') {
        const target = texture(job.width, job.height, format, T.STORAGE_BINDING | T.COPY_SRC);
        const pipeline = await compute(!!job.dither);
        const pass = encoder.beginComputePass();
        pass.setPipeline(pipeline);
        pass.setBindGroup(0, device.createBindGroup({
          layout: pipeline.getBindGroupLayout(0),
          entries: [{ binding: 1, resource: src.createView() }, { binding: 2, resource: target.createView() }],
        }));
        pass.dispatchWorkgroups(Math.ceil(job.width / 8), Math.ceil(job.height / 8));
        pass.end();
        device.queue.submit([encoder.finish()]);
        out.push(toBase64(await read(target, 4)));
      } else {
        const target = texture(job.width, job.height, format, T.RENDER_ATTACHMENT | T.COPY_SRC);
        const pipes = job.sharp ? crisp : soft;
        // presentParams: exposure, headroom (HDR only), dither.
        const params = device.createBuffer({ size: 16, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
        device.queue.writeBuffer(params, 0, new Float32Array([1, 1, job.dither ? 1 : 0, 0]));
        const pass = encoder.beginRenderPass({ colorAttachments: [{ view: target.createView(), loadOp: 'clear', storeOp: 'store' }] });
        pass.setPipeline(pipes.blitPipeline);
        pass.setBindGroup(0, px.createBlitBindGroup(device, pipes.blitBindGroupLayout, src, params));
        pass.draw(3);
        pass.end();
        device.queue.submit([encoder.finish()]);
        out.push(toBase64(await read(target, 4)));
      }
    }
    const scope = await device.popErrorScope();
    return { out, errors: scope ? [...errors, scope.message] : errors };
  }, { jobs: wire, COMPUTE });
  expect(result.errors).toEqual([]);
  return result.out.map((text, i) => {
    const bytes = Uint8Array.from(Buffer.from(text, 'base64'));
    return jobs[i]?.pass === 'scale' ? new Float32Array(bytes.buffer) : bytes;
  });
}

/** One channel of one row of an RGBA image. */
const rowOf = (image: ArrayLike<number>, width: number, y: number, channel = 0): number[] =>
  Array.from({ length: width }, (_, x) => image[(y * width + x) * 4 + channel] as number);

/** Largest per-channel difference of two images, and the share of values that differ at all. */
function difference(a: ArrayLike<number>, b: ArrayLike<number>): { max: number; share: number } {
  expect(a.length).toBe(b.length);
  let max = 0;
  let count = 0;
  for (let i = 0; i < a.length; i++) {
    const d = Math.abs((a[i] as number) - (b[i] as number));
    max = Math.max(max, d);
    if (d > 0) count++;
  }
  return { max, share: count / a.length };
}

/** Deterministic noise, 0..1. */
const random = (x: number, y: number, c: number) => {
  const v = Math.sin(x * 12.9898 + y * 78.233 + c * 37.719) * 43758.5453;
  return v - Math.floor(v);
};

/** The 0 → 0.1 gradient of the acceptance test: 2048 px wide, a few rows. */
const GRADIENT = picture(2048, 16, (x) => {
  const v = (x + 0.5) / 2048 / 10;
  return [v, v, v];
});

test.describe('present passes on a standalone device', () => {
  test('the input downscale averages every texel it covers', async ({ page }) => {
    const checker = picture(256, 256, (x, y) => ((x + y) % 2 ? [1, 1, 1] : [0, 0, 0]));
    const noise = picture(192, 128, (x, y) => [random(x, y, 0), random(x, y, 1), random(x, y, 2)]);
    const [half, quarter, exact4, exact3x2, fractional] = await run(page, [
      { pass: 'scale', src: checker, width: 128, height: 128 },
      { pass: 'scale', src: checker, width: 64, height: 64 },
      { pass: 'scale', src: noise, width: 48, height: 32 },
      { pass: 'scale', src: noise, width: 64, height: 64 },
      { pass: 'scale', src: noise, width: 144, height: 96 },
    ]) as Float32Array[];

    // A checkerboard at half size is mid-grey: one texel per pixel would give all black or all white.
    for (const image of [half, quarter]) {
      const grey = [...new Set(image!.filter((_, i) => i % 4 !== 3))];
      expect(Math.min(...grey)).toBeCloseTo(0.5, 5);
      expect(Math.max(...grey)).toBeCloseTo(0.5, 5);
    }

    /** Area average by brute force: the overlap of every source texel with the pixel's footprint. */
    const area = (src: Picture, width: number, height: number) => {
      const out = new Float32Array(width * height * 4);
      const rx = src.width / width;
      const ry = src.height / height;
      const overlap = (i: number, p: number, r: number) => Math.max(0, Math.min(i + 1, (p + 1) * r) - Math.max(i, p * r));
      for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
          for (let c = 0; c < 4; c++) {
            let sum = 0;
            for (let j = Math.floor(y * ry); j < Math.min(src.height, Math.ceil((y + 1) * ry)); j++) {
              for (let i = Math.floor(x * rx); i < Math.min(src.width, Math.ceil((x + 1) * rx)); i++) {
                sum += (src.data[(j * src.width + i) * 4 + c] as number) * overlap(i, x, rx) * overlap(j, y, ry);
              }
            }
            out[(y * width + x) * 4 + c] = sum / (rx * ry);
          }
        }
      }
      return out;
    };
    expect(difference(exact4!, area(noise, 48, 32)).max).toBeLessThan(1e-5);
    expect(difference(exact3x2!, area(noise, 64, 64)).max).toBeLessThan(1e-5);
    // 0.75 scale: footprints share texels, so their weights are fractions.
    expect(difference(fractional!, area(noise, 144, 96)).max).toBeLessThan(1e-5);
  });

  test('the blit and the direct-present variant write the same bytes, dither on and off', async ({ page }) => {
    // Out-of-range values too: both clamp before the encode.
    const colours = picture(256, 256, (x, y) => [random(x, y, 0) * 1.2 - 0.1, random(x, y, 1) * 0.1, random(x, y, 2)]);
    const at = { src: colours, width: 256, height: 256 };
    const wide = { src: GRADIENT, width: 2048, height: 16 };
    const [blitOn, directOn, blitOff, directOff, blitWide, directWide] = await run(page, [
      { pass: 'blit', ...at, dither: true },
      { pass: 'direct', ...at, dither: true },
      { pass: 'blit', ...at, dither: false },
      { pass: 'direct', ...at, dither: false },
      { pass: 'blit', ...wide, dither: true },
      { pass: 'direct', ...wide, dither: true },
    ]);
    expect(difference(blitOn!, directOn!)).toEqual({ max: 0, share: 0 });
    expect(difference(blitOff!, directOff!)).toEqual({ max: 0, share: 0 });
    expect(difference(blitWide!, directWide!)).toEqual({ max: 0, share: 0 });
    // The dither is there, and moves nothing by more than one code.
    const effect = difference(blitOn!, blitOff!);
    expect(effect.max).toBe(1);
    expect(effect.share).toBeGreaterThan(0.2);
  });

  test('a 0 → 0.1 gradient over 2048 px has no flat bands once dithered', async ({ page }) => {
    const [plain, dithered] = await run(page, [
      { pass: 'blit', src: GRADIENT, width: 2048, height: 16, dither: false },
      { pass: 'blit', src: GRADIENT, width: 2048, height: 16, dither: true },
    ]);
    const exact = rowOf(GRADIENT.data, 2048, 0).map((v) => presentEncode(v) * 255);
    expect(longestRun(rowOf(plain!, 2048, 0))).toBeGreaterThan(40);
    for (const channel of [0, 1, 2]) {
      const row = rowOf(dithered!, 2048, 0, channel);
      expect(new Set(row).size).toBeGreaterThan(26);
      expect(longestRun(row)).toBeLessThan(10);
      // It is the documented noise, not just any: at most a rounding tie differs.
      const model = exact.map((code, x) => ditherCode(code, x, 0, channel));
      expect(difference(row, model).max).toBeLessThanOrEqual(1);
      expect(difference(row, model).share).toBeLessThan(0.005);
    }
    // The three channels do not move together (that would be luminance noise at full strength).
    expect(rowOf(dithered!, 2048, 0, 0)).not.toEqual(rowOf(dithered!, 2048, 0, 1));
  });

  test('sharp upscale keeps more detail than bilinear, adds no halo and changes nothing unscaled', async ({ page }) => {
    const SW = 64;
    const OW = 135; // 1024 → 2160
    // A ripple with a period of 5 texels, near the finest a 1024 picture holds.
    const wave = (u: number) => 0.5 + 0.3 * Math.sin((2 * Math.PI * u * SW) / 5);
    const ripple = picture(SW, SW, (x) => [wave((x + 0.5) / SW), wave((x + 0.5) / SW), wave((x + 0.5) / SW)]);
    const step = picture(SW, SW, (x) => (x < SW / 2 ? [0.2, 0.2, 0.2] : [0.8, 0.8, 0.8]));
    const scaled = { width: OW, height: OW };
    const [soft, crisp, softStep, crispStep, same, sameSharp] = await run(page, [
      { pass: 'blit', src: ripple, ...scaled },
      { pass: 'blit', src: ripple, ...scaled, sharp: true },
      { pass: 'blit', src: step, ...scaled },
      { pass: 'blit', src: step, ...scaled, sharp: true },
      { pass: 'blit', src: ripple, width: SW, height: SW },
      { pass: 'blit', src: ripple, width: SW, height: SW, sharp: true },
    ]);
    const mid = Math.floor(OW / 2);
    const truth = Array.from({ length: OW }, (_, x) => presentEncode(wave((x + 0.5) / OW)) * 255);
    const rms = (image: ArrayLike<number>) => {
      // Not at the edges: the ripple goes on there, the texture does not.
      const row = rowOf(image, OW, mid).slice(8, -8);
      return Math.sqrt(row.reduce((sum, v, i) => sum + (v - (truth[i + 8] as number)) ** 2, 0) / row.length);
    };
    test.info().annotations.push({ type: 'rms', description: `bilinear ${rms(soft!).toFixed(2)}, sharp ${rms(crisp!).toFixed(2)} codes` });
    expect(rms(crisp!)).toBeLessThan(rms(soft!) * 0.6);

    const lo = Math.round(presentEncode(0.2) * 255);
    const hi = Math.round(presentEncode(0.8) * 255);
    const edge = rowOf(crispStep!, OW, mid);
    expect(Math.min(...edge)).toBe(lo);
    expect(Math.max(...edge)).toBe(hi);
    const width = (row: number[]) => row.filter((v) => v > lo + 0.1 * (hi - lo) && v < lo + 0.9 * (hi - lo)).length;
    expect(width(edge)).toBeLessThanOrEqual(width(rowOf(softStep!, OW, mid)));

    expect(difference(same!, sameSharp!)).toEqual({ max: 0, share: 0 });
  });

  test('a stage output shows what the canvas shows: same dither, same upscale filter', async ({ page }) => {
    const src = picture(96, 54, (x, y) => [random(x >> 1, y >> 1, 0), x / 960, 0.5 + 0.4 * Math.sin(x / 2 + y / 3)]);
    const at = { src, width: 200, height: 112 };
    const cases = [{ dither: false, sharp: false }, { dither: true, sharp: false }, { dither: false, sharp: true }, { dither: true, sharp: true }];
    const images = await run(page, cases.flatMap((c): Job[] => [{ pass: 'blit', ...at, ...c }, { pass: 'output', ...at, ...c }]));
    cases.forEach((c, i) => {
      // The output finds its texel through the corner-pin matrix, so a value on a rounding tie may land one code off.
      const d = difference(images[i * 2]!, images[i * 2 + 1]!);
      expect(d.max, JSON.stringify(c)).toBeLessThanOrEqual(1);
      expect(d.share, JSON.stringify(c)).toBeLessThan(0.005);
    });
    // Each switch does something here, or the comparison above proves little.
    expect(difference(images[1]!, images[3]!).share).toBeGreaterThan(0.2);
    expect(difference(images[1]!, images[5]!).max).toBeGreaterThan(5);
  });
});

// ── App ──────────────────────────────────────────────────────────────────────

const PRELUDE = readFileSync(resolve(__dirname, '../public/shaders/_prelude.wgsl'), 'utf8');
const shader = (value: string) => `${PRELUDE}
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let size = vec2<u32>(u.config.zw);
  if (any(gid.xy >= size)) { return; }
  textureStore(writeTexture, vec2<i32>(gid.xy), ${value});
}`;
const SHADERS: Record<string, string> = {
  'px-test-passthrough': shader('textureLoad(readTexture, vec2<i32>(gid.xy), 0)'),
  'px-test-gradient': shader('vec4<f32>(vec3<f32>((f32(gid.x) + 0.5) / f32(size.x) * 0.1), 1.0)'),
};

const STILL = 2048;
/** An opaque grey still, one byte per pixel from `at`. */
async function still(at: (x: number, y: number) => number): Promise<Buffer> {
  const data = Buffer.alloc(STILL * STILL * 3);
  for (let y = 0; y < STILL; y++) {
    for (let x = 0; x < STILL; x++) data.fill(at(x, y), (y * STILL + x) * 3, (y * STILL + x + 1) * 3);
  }
  return sharp(data, { raw: { width: STILL, height: STILL, channels: 3 } }).png({ compressionLevel: 1 }).toBuffer();
}

test.describe('present in the running app', () => {
  test.describe.configure({ mode: 'serial' });
  let browser: Browser;
  let page: Page;

  test.beforeAll(async ({ browser: b }) => {
    test.setTimeout(180_000);
    browser = b;
    await startStaticServer(PORT);
    const stills: Record<string, Buffer> = {
      // 256 bars, one per 8-bit code.
      ramp: await still((x) => x >> 3),
      checker: await still((x, y) => ((x + y) & 1) * 255),
    };
    page = await browser.newPage();
    await page.context().route(/\/px-test-[a-z]+\.(wgsl|png)$/, (route) => {
      const [, name = '', type] = /\/(px-test-[a-z]+)\.(wgsl|png)$/.exec(route.request().url()) ?? [];
      return type === 'wgsl'
        ? route.fulfill({ status: 200, contentType: 'text/plain', body: SHADERS[name] ?? '' })
        : route.fulfill({ status: 200, contentType: 'image/png', body: stills[name.replace('px-test-', '')] ?? Buffer.alloc(0) });
    });
    await page.goto(`http://localhost:${PORT}/?renderer=worker&testMode=1`, { waitUntil: 'load' });
    await page.waitForFunction(() => (window as any).webgpuProbe != null && (window as any).__pixelocity__?.renderer != null, null, { timeout: 60_000 });
    const probe = await page.evaluate(() => (window as any).webgpuProbe);
    expect(probe.ok, `boot probe failed: ${probe.failedStage} ${probe.lastError}`).toBe(true);
    await waitForBootDefaultShader(page);
    await page.evaluate(() => {
      const api = (window as any).__pixelocity__;
      api.overrideSlotCap(1);
      api.setRenderQuality('ultra'); // fixes the internal format: rgba32float
      api.setInputSource('image');
    });
  });

  test.afterAll(async () => {
    await page?.close();
    await stopStaticServer();
  });

  test.afterEach(async () => {
    const errors = await page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics()?.webgpu?.gpuErrors ?? []);
    expect(errors).toEqual([]);
  });

  const framesRendered = () =>
    page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics()?.webgpu?.frameStats?.framesRendered ?? 0);
  async function newFrames(n = 3): Promise<void> {
    const from = await framesRendered();
    await expect.poll(framesRendered, { timeout: 90_000 }).toBeGreaterThanOrEqual(from + n);
  }

  async function show(shaderId: string, image?: string): Promise<void> {
    const loaded = await page.evaluate(async ({ shaderId, image }) => {
      const api = (window as any).__pixelocity__;
      if (image) await api.loadImage(`./px-test-${image}.png`);
      const ok = await api.loadShader(shaderId, `./shaders/${shaderId}.wgsl`);
      api.setSlotShader(0, shaderId);
      return ok;
    }, { shaderId, image });
    expect(loaded).toBe(true);
    await newFrames();
  }

  const decode = async (png: string) => {
    const { data, info } = await sharp(Buffer.from(png.replace(/^data:image\/png;base64,/, ''), 'base64')).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
    return { data, width: info.width, height: info.height };
  };
  /** The working texture, encoded and downsampled by the thumbnail path (no present pass). */
  const thumbnail = async (size: number) =>
    decode(await page.evaluate((s) => (window as any).__pixelocity__.captureThumbnailPng(s), size));
  /** The canvas as presented. */
  const presented = async () => decode(await page.evaluate(() => (window as any).__pixelocity__.captureCanvasScreenshot()));
  const setQuality = (settings: { dither: boolean; upscale: string | null }) =>
    page.evaluate((s) => (window as any).__pixelocity__.renderer.setPresentQuality?.(s), settings);

  test('colour contract: a still keeps its bytes in readTexture and is encoded once more on the way out', async () => {
    await setQuality({ dither: false, upscale: 'bilinear' });
    await show('px-test-passthrough', 'ramp');
    // Measured, not wished for: nothing decodes the still, so code 128 is presented as 186 (a double
    // encode). docs/COLOR_PIPELINE.md, "Known deviation"; ?color=v2 will turn this into `code` itself.
    const contract = (code: number) => presentEncode(code / 255) * 255;

    const thumb = await thumbnail(256);
    const canvas = await presented();
    const bar = (image: { data: Buffer; width: number; height: number }, code: number) =>
      image.data[(Math.floor(image.height / 2) * image.width + Math.floor(((code + 0.5) / 256) * image.width)) * 4] as number;
    for (let code = 0; code < 256; code++) {
      expect(Math.abs(bar(thumb, code) - contract(code)), `thumbnail, code ${code}: ${bar(thumb, code)}`).toBeLessThanOrEqual(1);
      expect(Math.abs(bar(canvas, code) - contract(code)), `canvas, code ${code}: ${bar(canvas, code)}`).toBeLessThanOrEqual(1);
    }
    expect(bar(canvas, 128)).toBe(186);
  });

  test('a fine checkerboard still, shrunk 2:1 into the working texture, reads mid-grey', async () => {
    await show('px-test-passthrough', 'checker');
    const status = await page.evaluate(() => (window as any).__pixelocity__.getPerformanceStatus());
    expect(status.internalWidth, 'the working size should be half the still here').toBe(STILL / 2);
    const thumb = await thumbnail(256);
    const greys = [...new Set(thumb.data.filter((_, i) => i % 4 !== 3))];
    const grey = presentEncode(0.5) * 255;
    expect(Math.min(...greys)).toBeGreaterThanOrEqual(grey - 2);
    expect(Math.max(...greys)).toBeLessThanOrEqual(grey + 2);
  });

  test('a 0 → 0.1 gradient: the dither removes the bands on the canvas, and the switch works live', async () => {
    await show('px-test-gradient');
    const row = async () => {
      const image = await presented();
      expect(image.width).toBe(2048);
      return rowOf(image.data, image.width, 1024);
    };
    await setQuality({ dither: false, upscale: null });
    await newFrames();
    expect(longestRun(await row())).toBeGreaterThan(40);
    await setQuality({ dither: true, upscale: null });
    await newFrames();
    const dithered = await row();
    expect(new Set(dithered).size).toBeGreaterThan(26);
    expect(longestRun(dithered)).toBeLessThan(10);
  });

  test('an offline render uses the same encode and dither', async () => {
    const SIZE = 256;
    const offline = async () => {
      const shots = await page.evaluate((size) => (window as any).__pixelocity__.renderOfflineFrames({
        shaderId: 'px-test-gradient', url: './shaders/px-test-gradient.wgsl', size, fps: 30, frames: [0, 2], source: 'pattern',
      }), SIZE);
      return Promise.all((shots as Array<{ png: string }>).map((shot) => decode(shot.png)));
    };
    const expected = (dither: boolean) => {
      const out: number[] = [];
      for (let y = 0; y < SIZE; y++) {
        for (let x = 0; x < SIZE; x++) {
          const code = presentEncode(((x + 0.5) / SIZE) * 0.1) * 255;
          for (let c = 0; c < 3; c++) out.push(dither ? ditherCode(code, x, y, c) : Math.round(code));
          out.push(255);
        }
      }
      return out;
    };
    for (const dither of [true, false]) {
      await setQuality({ dither, upscale: null });
      const frames = await offline();
      for (const frame of frames) {
        const d = difference(frame.data, expected(dither));
        expect(d.max, `dither ${dither}`).toBeLessThanOrEqual(1);
        expect(d.share, `dither ${dither}`).toBeLessThan(0.005);
      }
      // Static noise: a still picture encodes without shimmer, and a re-render repeats exactly.
      expect(frames[0]!.data.equals(frames[1]!.data)).toBe(true);
    }
  });
});
