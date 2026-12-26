/**
 * Stage outputs B2 (#1676) on a software WebGPU device: warp goldens, output capture and
 * the stage as pacing master. docs/STAGE_OUTPUTS.md.
 *
 *  - Warp golden: a known corner pin + colour trim is applied to the output and the output's
 *    own pass is read back (captureOutputFrame: the same shader, uniform and pipeline the
 *    frame runs, drawn once off-screen, never a compositor screenshot, which is blank on
 *    SwiftShader). The pixels are compared with an independent model of the warp built from
 *    src/output/homography.ts and the 'bars' pattern definition. The same comparison against
 *    the *unwarped* model must fail, so the check can see a regression.
 *  - Pacing: opt in, the stage's rAF drives the renderer; stall the stage's rAF and the main
 *    loop takes over within the budget; close the stage and it does too. SwiftShader's own
 *    rAF is too irregular to hold the loop, see steadyStageFrames().
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 * Both render threads (worker, and `?renderer=main`).
 */
import { readFile } from 'node:fs/promises';
import { expect, test, type BrowserContext, type Page } from '@playwright/test';
import { packOutputUniform, defaultOutputConfig } from '../src/output/outputConfig';
import { applyMat3, cornerPinInverse, IDENTITY_QUAD, type Mat3, type Quad, type Vec2 } from '../src/output/homography';
import {
  installGpuUncapturedErrorHook,
  readGpuUncapturedErrors,
  startStaticServer,
  stopStaticServer,
  waitForBootDefaultShader,
} from './helpers/rendererHarness';

const PORT = 3472;

test.beforeAll(async () => {
  await startStaticServer(PORT, { isolated: process.env.PX_ISOLATED === '1' });
});

test.afterAll(async () => {
  await stopStaticServer();
});

type Mode = 'main' | 'worker';

async function boot(page: Page, mode: Mode): Promise<void> {
  await installGpuUncapturedErrorHook(page);
  await page.goto(`http://localhost:${PORT}/?renderer=${mode}&testMode=1`, { waitUntil: 'load' });
  await page.waitForFunction(
    () => (window as any).webgpuProbe != null && (window as any).__pixelocity__?.renderer != null,
    null,
    { timeout: 60_000 },
  );
  const probe = await page.evaluate(() => (window as any).webgpuProbe);
  expect(probe.ok, `boot probe failed: ${probe.failedStage} ${probe.lastError}`).toBe(true);
  await waitForBootDefaultShader(page);
}

const outputStatus = (page: Page) =>
  page.evaluate(() => (window as any).__pixelocity__.renderer.getOutputBackend()?.getOutputStatus() ?? []);
const frames = async (page: Page) => (await outputStatus(page))[0]?.framesPresented ?? 0;

async function openStage(page: Page, context: BrowserContext): Promise<Page> {
  await page.getByRole('button', { name: /Stage/ }).first().click();
  const popupPromise = context.waitForEvent('page');
  await page.getByRole('button', { name: 'Open stage window' }).click();
  const stage = await popupPromise;
  await stage.waitForLoadState('load');
  await expect.poll(() => frames(page), { timeout: 60_000 }).toBeGreaterThan(3);
  return stage;
}

const pacingStatus = (page: Page) =>
  page.evaluate(() => (window as any).__pixelocity__.renderer.getOutputBackend().getPacingStatus());

/**
 * Give the stage window a 12 Hz animation-frame clock that does not depend on the compositor.
 *
 * SwiftShader composites on the CPU, and the stage's real rAF stops for longer than the pacer
 * allows. Measured in this VM (4 cores), gaps between ticks reaching the control window: up to
 * 873 ms at the default size, p95 648 ms at render scale 0.25 with every slot off, so it is not
 * the app's own load. framePacer.ts hands the loop back after 500 ms without a tick (STALL_MS)
 * and wants 5 ticks under 100 ms apart to return it. So the worker switched to the stage, drew
 * 0-8 frames from it, fell back and correctly stayed on 'main'.
 * Everything after the rAF callback (tick message, relay, worker pacer) is the shipped path.
 *
 * 12 Hz (80 ms) on purpose. Slower than RESUME_GAP_MS (100 ms), the stage could never get the
 * loop back after one long frame trips the stall. Much faster, and SwiftShader falls behind: a
 * timer has no back-pressure, and at 60 Hz the queued GPU work took the main loop up to 30 s to
 * drain after the fallback.
 */
async function steadyStageFrames(stage: Page): Promise<void> {
  await stage.evaluate(() => {
    window.requestAnimationFrame = (cb) => window.setTimeout(() => cb(performance.now()), 80);
    window.cancelAnimationFrame = (handle) => window.clearTimeout(handle);
  });
}

// ── The model: what the output pass should draw ──────────────────────────────

type Rgb = readonly [number, number, number];
const BARS: Rgb[] = [
  [0.75, 0.75, 0.75], [0.75, 0.75, 0], [0, 0.75, 0.75], [0, 0.75, 0], [0.75, 0, 0.75], [0.75, 0, 0], [0, 0, 0.75],
];

/** `bars()` of corner_pin.wgsl in program UV (encoded values; the shader's pow(2.2) / pow(1/2.2) round trip cancels). */
function barsAt(uv: Vec2): Rgb {
  if (uv[1] > 0.7) return [uv[0], uv[0], uv[0]];
  const i = Math.min(6, Math.max(0, Math.floor(uv[0] * 7)));
  return BARS[i] as Rgb;
}

interface Pin {
  corners: Quad;
  gain?: number;
}

/** Expected RGBA bytes of the 'bars' test pattern through a corner pin, at pixel centres. */
function expectedBars(pin: Pin, width: number, height: number): Uint8Array {
  const inv = cornerPinInverse(pin.corners) as Mat3;
  const gain = pin.gain ?? 1;
  const out = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const ouv: Vec2 = [(x + 0.5) / width, (y + 0.5) / height];
      const w = inv[6] * ouv[0] + inv[7] * ouv[1] + inv[8];
      const uv = applyMat3(inv, ouv);
      const inside = w > 1e-6 && uv !== null && uv[0] >= 0 && uv[0] <= 1 && uv[1] >= 0 && uv[1] <= 1;
      const rgb: Rgb = inside ? barsAt(uv as Vec2) : [0, 0, 0];
      // gain acts on linear light: encode(clamp(decode(c) * gain)) = c * gain^(1/2.2)
      const k = inside ? gain ** (1 / 2.2) : 1;
      const i = (y * width + x) * 4;
      out[i] = Math.round(Math.min(1, rgb[0] * k) * 255);
      out[i + 1] = Math.round(Math.min(1, rgb[1] * k) * 255);
      out[i + 2] = Math.round(Math.min(1, rgb[2] * k) * 255);
      out[i + 3] = 255;
    }
  }
  return out;
}

/** Fraction of pixels whose RGB differs from the model by more than `tol` bytes (alpha must be opaque). */
function mismatchRatio(got: ArrayLike<number>, want: Uint8Array, tol: number): number {
  let bad = 0;
  const n = want.length / 4;
  for (let p = 0; p < n; p++) {
    const i = p * 4;
    const d = Math.max(
      Math.abs((got[i] ?? 0) - (want[i] ?? 0)),
      Math.abs((got[i + 1] ?? 0) - (want[i + 1] ?? 0)),
      Math.abs((got[i + 2] ?? 0) - (want[i + 2] ?? 0)),
    );
    if (d > tol || got[i + 3] !== 255) bad++;
  }
  return bad / n;
}

const PIN: Quad = [[0.12, 0.08], [0.93, 0.02], [0.88, 0.95], [0.06, 0.85]];
const W = 160;
const H = 90;

async function capture(page: Page, width: number, height: number): Promise<{ width: number; height: number; rgba: number[] }> {
  const result = await page.evaluate(async ([w, h]) => {
    const backend = (window as any).__pixelocity__.renderer.getOutputBackend();
    const r = await backend.captureOutputFrame('stage-1', { width: w, height: h });
    return r.ok ? { ok: true, width: r.width, height: r.height, rgba: Array.from(r.rgba as Uint8Array) } : { ok: false, error: r.error };
  }, [width, height]);
  const error = (result as { error?: string }).error;
  // Some software-WebGPU builds cannot mapAsync on the renderer's presenting device at all
  // (plain mapAsync on that device fails the same way on a tree without this change). The
  // standalone-device golden below still checks the shader and the model there.
  test.skip(/external Instance/i.test(error ?? ''), `renderer device cannot map buffers in this Chromium build: ${error}`);
  expect(error).toBeUndefined();
  return result as { width: number; height: number; rgba: number[] };
}

async function configure(page: Page, config: Record<string, unknown>): Promise<void> {
  await page.evaluate((c) => (window as any).__pixelocity__.renderer.getOutputBackend().setOutputConfig('stage-1', c), config);
  // The worker applies it on the next frame; wait for a few to be sure the uniform was written.
  const before = await frames(page);
  await expect.poll(() => frames(page), { timeout: 30_000 }).toBeGreaterThan(before + 2);
}


test('corner_pin.wgsl warps the bars pattern like the model (standalone device)', async ({ page }) => {
  test.setTimeout(120_000);
  const code = await readFile('public/shaders/_output/corner_pin.wgsl', 'utf8');
  const config = { ...defaultOutputConfig(), corners: PIN, testPattern: 'bars' as const, outline: false };
  const uniform = Array.from(packOutputUniform(config, { generative: false, width: W, height: H }));
  await page.route('http://localhost:3476/**', (route) => route.fulfill({
    contentType: 'text/html',
    body: '<!doctype html><title>corner pin golden</title>',
  }));
  await page.goto('http://localhost:3476/');
  const result = await page.evaluate(async ({ code, uniform, W, H }) => {
    const adapter = await navigator.gpu.requestAdapter();
    if (!adapter) throw new Error('Software WebGPU adapter required');
    const device = await adapter.requestDevice();
    const errors: string[] = [];
    device.addEventListener('uncapturederror', (e) => errors.push(e.error.message));
    device.pushErrorScope('validation');
    const module = device.createShaderModule({ code });
    const bgl = device.createBindGroupLayout({
      entries: [
        { binding: 0, visibility: GPUShaderStage.FRAGMENT, texture: { sampleType: 'unfilterable-float' } },
        { binding: 1, visibility: GPUShaderStage.FRAGMENT, buffer: { type: 'uniform' } },
      ],
    });
    const pipeline = device.createRenderPipeline({
      layout: device.createPipelineLayout({ bindGroupLayouts: [bgl] }),
      vertex: { module, entryPoint: 'vs' },
      fragment: { module, entryPoint: 'fs', targets: [{ format: 'rgba8unorm' }] },
    });
    const src = device.createTexture({ size: [1, 1], format: 'rgba8unorm', usage: GPUTextureUsage.TEXTURE_BINDING });
    const ubuf = device.createBuffer({ size: uniform.length * 4, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    device.queue.writeBuffer(ubuf, 0, new Float32Array(uniform));
    const bg = device.createBindGroup({ layout: bgl, entries: [{ binding: 0, resource: src.createView() }, { binding: 1, resource: { buffer: ubuf } }] });
    const target = device.createTexture({ size: [W, H], format: 'rgba8unorm', usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC });
    const row = Math.ceil((W * 4) / 256) * 256;
    const read = device.createBuffer({ size: row * H, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
    const enc = device.createCommandEncoder();
    const pass = enc.beginRenderPass({ colorAttachments: [{ view: target.createView(), loadOp: 'clear', storeOp: 'store', clearValue: { r: 0, g: 0, b: 0, a: 1 } }] });
    pass.setPipeline(pipeline);
    pass.setBindGroup(0, bg);
    pass.draw(3);
    pass.end();
    enc.copyTextureToBuffer({ texture: target }, { buffer: read, bytesPerRow: row }, [W, H]);
    device.queue.submit([enc.finish()]);
    await read.mapAsync(GPUMapMode.READ);
    const mapped = new Uint8Array(read.getMappedRange());
    const rgba: number[] = [];
    for (let y = 0; y < H; y++) for (let i = 0; i < W * 4; i++) rgba.push(mapped[y * row + i] as number);
    read.unmap();
    const scope = await device.popErrorScope();
    return { rgba, errors, scope: scope?.message ?? null };
  }, { code, uniform, W, H });
  expect(result.scope).toBeNull();
  expect(result.errors).toEqual([]);
  const ratio = mismatchRatio(result.rgba, expectedBars({ corners: PIN }, W, H), 6);
  expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the corner-pin model`).toBeLessThan(0.02);
  const unwarped = mismatchRatio(result.rgba, expectedBars({ corners: IDENTITY_QUAD }, W, H), 6);
  expect(unwarped, 'the identity model must not match a pinned render').toBeGreaterThan(0.2);
});

for (const mode of ['worker', 'main'] as Mode[]) {
  test(`a known corner pin warps the bars pattern within tolerance, and the check can fail (${mode})`, async ({ page, context }) => {
    test.setTimeout(180_000);
    await boot(page, mode);
    const stage = await openStage(page, context);

    await configure(page, {
      corners: PIN,
      testPattern: 'bars',
      outline: false,
      colour: { gain: 1, gamma: 1, blackLevel: 0 },
    });
    const warped = await capture(page, W, H);
    expect([warped.width, warped.height]).toEqual([W, H]);
    expect(warped.rgba).toHaveLength(W * H * 4);

    // Golden: the pass draws the pinned bars. A few boundary pixels may differ (f32 vs f64 at an
    // edge); anything systematic (a wrong corner order, a flipped axis, a sign) moves thousands.
    const ratio = mismatchRatio(warped.rgba, expectedBars({ corners: PIN }, W, H), 6);
    expect(ratio, `${(ratio * 100).toFixed(2)}% of pixels differ from the corner-pin model`).toBeLessThan(0.02);

    // The comparison is sensitive: the unwarped model is nowhere near.
    const unwarped = mismatchRatio(warped.rgba, expectedBars({ corners: IDENTITY_QUAD }, W, H), 6);
    expect(unwarped, 'the identity model must not match a pinned capture').toBeGreaterThan(0.2);

    // Landmarks, independent of the model code: outside the quad it is black, and the quad's
    // top-left bar (grey 75 %, byte 191) sits just inside the TL corner.
    const px = (x: number, y: number) => warped.rgba.slice((y * W + x) * 4, (y * W + x) * 4 + 3);
    expect(px(0, 0)).toEqual([0, 0, 0]);
    expect(px(W - 1, H - 1)).toEqual([0, 0, 0]);
    const tl = px(Math.round(PIN[0][0] * W) + 4, Math.round(PIN[0][1] * H) + 4);
    expect(tl.every((v) => Math.abs(v - 191) <= 6)).toBe(true);

    // Colour trim goes through the same pass: gain 0.5 darkens by 0.5^(1/2.2) in encoded terms.
    await configure(page, { corners: PIN, testPattern: 'bars', outline: false, colour: { gain: 0.5, gamma: 1, blackLevel: 0 } });
    const dim = await capture(page, W, H);
    const dimRatio = mismatchRatio(dim.rgba, expectedBars({ corners: PIN, gain: 0.5 }, W, H), 6);
    expect(dimRatio, `${(dimRatio * 100).toFixed(2)}% of pixels differ from the gain model`).toBeLessThan(0.02);

    // Capture is on demand only: the stage kept presenting, nothing errored, still one device.
    const before = await frames(page);
    await expect.poll(() => frames(page), { timeout: 30_000 }).toBeGreaterThan(before + 2);
    expect((await outputStatus(page))[0]?.lastError).toBeUndefined();
    expect(await readGpuUncapturedErrors(page)).toEqual([]);
    const diag = await page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics());
    expect(diag.liveGpuDevices ?? 1).toBe(1);

    // An output that is not attached answers with an error instead of throwing.
    const missing = await page.evaluate(() => (window as any).__pixelocity__.renderer.getOutputBackend().captureOutputFrame('nope'));
    expect(missing).toMatchObject({ ok: false });
    await stage.close();
  });

  test(`the stage paces the renderer when opted in, and the main loop takes over when it stalls or closes (${mode})`, async ({ page, context }) => {
    test.setTimeout(180_000);
    await boot(page, mode);
    const stage = await openStage(page, context);
    const pacingText = () => page.getByRole('status', { name: 'Pacing status' }).textContent();

    // Off by default: nothing is paced from the stage until it is asked.
    await expect(page.getByLabel('Pace the renderer from this output')).not.toBeChecked();

    const pace = page.getByLabel('Pace the renderer from this output');
    // Opting in makes the stage post its real rAF ticks to this window; opting out hands the loop back.
    await page.evaluate(() => {
      const w = window as any;
      w.__stageTicks = 0;
      window.addEventListener('message', (e) => { if (e.data?.type === 'tick') w.__stageTicks++; });
    });
    await pace.check();
    await expect.poll(() => page.evaluate(() => (window as any).__stageTicks), { timeout: 30_000 }).toBeGreaterThan(2);
    await pace.uncheck();
    if (mode === 'worker') {
      await expect.poll(() => pacingStatus(page), { timeout: 15_000 }).toMatchObject({ mode: 'main', master: null });
    }

    // From here on the stage ticks steadily, so who owns the loop is decidable.
    await steadyStageFrames(stage);
    await pace.check();
    await expect.poll(async () => (await pacingText()) ?? '', { timeout: 30_000 }).toMatch(/paces the renderer/);
    // The stage's frames drive the output: it keeps presenting, and the worker reports the stage as master.
    const f0 = await frames(page);
    await expect.poll(() => frames(page), { timeout: 30_000 }).toBeGreaterThan(f0 + 5);
    if (mode === 'worker') {
      await expect.poll(() => pacingStatus(page), { timeout: 15_000 }).toMatchObject({ mode: 'stage', master: 'stage-1' });
    }

    // The stage window stops getting animation frames (hidden / hung): after 500 ms the main
    // loop takes over and the output keeps presenting.
    await stage.evaluate(() => { window.requestAnimationFrame = () => 0; });
    await expect.poll(async () => (await pacingText()) ?? '', { timeout: 30_000 }).toMatch(/stopped ticking/);
    const f1 = await frames(page);
    await expect.poll(() => frames(page), { timeout: 30_000 }).toBeGreaterThan(f1 + 5);
    if (mode === 'worker') {
      expect(await pacingStatus(page)).toMatchObject({ mode: 'main', fallback: 'stalled' });
    }

    // Closing the (stalled) stage detaches it; the app keeps rendering on the main loop.
    await stage.close();
    await expect.poll(async () => (await outputStatus(page)).length, { timeout: 15_000 }).toBe(0);
    expect(await readGpuUncapturedErrors(page)).toEqual([]);
  });
}

test('closing the master stage hands the loop straight back (worker)', async ({ page, context }) => {
  test.setTimeout(180_000);
  await boot(page, 'worker');
  const stage = await openStage(page, context);
  await steadyStageFrames(stage);
  await page.getByLabel('Pace the renderer from this output').check();
  await expect.poll(() => pacingStatus(page), { timeout: 30_000 }).toMatchObject({ mode: 'stage', master: 'stage-1' });
  await stage.close();
  await expect.poll(() => pacingStatus(page), { timeout: 30_000 }).toMatchObject({ mode: 'main', master: null, fallback: 'stage-closed' });
});
