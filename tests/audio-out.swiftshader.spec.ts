/**
 * Shader audio blocks on a real — software — WebGPU device (#1947).
 *
 * The 440 Hz fixture (scripts/fixtures/audio_out/tone.wgsl) runs in the shipped renderer with a
 * test consumer that reads every block back and calls it played once it arrived. Asserted: block
 * positions are contiguous, the samples are one unbroken sine across block boundaries, the frame
 * loop still submits once per frame, and nothing is left once the slot is cleared.
 *
 * On the page only (?renderer=main), where a test can hand in its own consumer; the app's channel
 * to the audio thread, in both render threads, is tests/audio-channel.swiftshader.spec.ts.
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 */
import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  installGpuUncapturedErrorHook,
  readGpuUncapturedErrors,
  startStaticServer,
  stopStaticServer,
  waitForBootDefaultShader,
} from './helpers/rendererHarness';

const PORT = 3481;
const TONE = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/tone.wgsl'), 'utf8');
const RATE = 48_000;
const BLOCKS = 40;

test.beforeAll(async () => {
  await startStaticServer(PORT);
});
test.afterAll(async () => {
  await stopStaticServer();
});

async function boot(page: Page): Promise<void> {
  await installGpuUncapturedErrorHook(page);
  await page.route('**/shaders/test-tone.wgsl', (route) => route.fulfill({ contentType: 'text/plain', body: TONE }));
  await page.goto(`http://localhost:${PORT}/?renderer=main&testMode=1`, { waitUntil: 'load' });
  await page.waitForFunction(
    () => (window as any).webgpuProbe != null && (window as any).__pixelocity__?.renderer != null,
    null,
    { timeout: 60_000 },
  );
  const probe = await page.evaluate(() => (window as any).webgpuProbe);
  expect(probe.ok, `boot probe failed: ${probe.failedStage} ${probe.lastError}`).toBe(true);
  await waitForBootDefaultShader(page);
}

/** Attach a consumer that collects blocks in `window.__audio`; resolves once `n` arrived. */
async function collect(page: Page, n: number): Promise<{ starts: number[]; samples: number[]; status: any }> {
  return page.evaluate(async ({ n, rate }) => {
    const backend = (window as any).__pixelocity__.renderer.currentRenderer;
    const device: GPUDevice = backend.getGpuDevice();
    const got: Array<{ start: number; left: number[] }> = [];
    let pending = 0;
    let played = 0;
    await backend.setAudioOutConsumer({
      sampleRate: rate,
      playedFrames: () => played,
      ready: () => pending < 16,
      encodeBlock(encoder: GPUCommandEncoder, mix: GPUBuffer, block: { startFrame: number; frames: number }) {
        const size = block.frames * 8;
        const staging = device.createBuffer({ size, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
        encoder.copyBufferToBuffer(mix, 0, staging, 0, size);
        pending++;
        return () => {
          void staging.mapAsync(GPUMapMode.READ).then(() => {
            const pcm = new Float32Array(staging.getMappedRange());
            got.push({ start: block.startFrame, left: Array.from({ length: block.frames }, (_, i) => pcm[i * 2] ?? NaN) });
            staging.destroy();
            pending--;
            played = block.startFrame + block.frames;
          });
        };
      },
    });
    const deadline = performance.now() + 80_000;
    while (got.length < n && performance.now() < deadline) await new Promise((r) => setTimeout(r, 50));
    return { starts: got.map((b) => b.start), samples: got.flatMap((b) => b.left), status: backend.getAudioOutStatus() };
  }, { n, rate: RATE });
}

test('consecutive blocks are one unbroken sine, on top of one submit per frame', async ({ page }) => {
  await boot(page);
  const loaded = await page.evaluate(async () => {
    const api = (window as any).__pixelocity__;
    api.overrideSlotCap(6);
    const ok = await api.loadShader('test-tone', './shaders/test-tone.wgsl');
    api.setSlotShader(0, 'test-tone');
    api.currentRenderer = api.renderer.currentRenderer;
    api.currentRenderer.setSlotParams(0, 1, 0.5, 0.5, 0.5);
    return { ok, status: api.currentRenderer.getAudioOutStatus() };
  });
  // Loading a sound shader makes no sound by itself.
  expect(loaded).toEqual({ ok: true, status: null });

  const { starts, samples, status } = await collect(page, BLOCKS);
  console.log('audio status:', JSON.stringify(status));
  expect(starts.length).toBeGreaterThanOrEqual(BLOCKS);
  expect(starts).toEqual(starts.map((_, i) => (starts[0] ?? 0) + i * 512));

  // Past the fade-in: the largest step of a 0.2 sine at 440 Hz, and the exact sine itself.
  const settled = 4 * 512;
  const step = 0.2 * 2 * Math.PI * (440 / RATE);
  let worstStep = 0;
  let worstError = 0;
  for (let i = settled; i < samples.length; i++) {
    worstStep = Math.max(worstStep, Math.abs(samples[i]! - samples[i - 1]!));
    worstError = Math.max(worstError, Math.abs(samples[i]! - 0.2 * Math.sin((2 * Math.PI * 440 * i) / RATE)));
  }
  expect(worstStep).toBeLessThan(step * 1.02);
  expect(worstStep).toBeGreaterThan(step * 0.9);
  expect(worstError).toBeLessThan(1e-3);

  // Clearing the slot fades out and frees everything; frames are then back to one submit.
  await page.evaluate(() => (window as any).__pixelocity__.currentRenderer.setSlotEnabled(0, false));
  await page.waitForFunction(
    () => (window as any).__pixelocity__.currentRenderer.getAudioOutStatus().voices === 0,
    null,
    { timeout: 30_000 },
  );
  const frames = await page.evaluate(() => (window as any).__pixelocity__.currentRenderer.getFrameStats().framesRendered);
  await page.waitForFunction(
    (n) => (window as any).__pixelocity__.currentRenderer.getFrameStats().framesRendered >= n,
    frames + 3,
    { timeout: 60_000 },
  );
  const stats = await page.evaluate(() => (window as any).__pixelocity__.currentRenderer.getFrameStats());
  expect(stats).toMatchObject({ submitsLastFrame: 1, bindGroupsLastFrame: 0 });
  expect(await readGpuUncapturedErrors(page)).toEqual([]);
});
