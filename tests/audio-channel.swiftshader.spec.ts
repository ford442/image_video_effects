/**
 * Shader audio from the GPU to a real audio thread (#1948), on the software WebGPU device.
 *
 * The ramp fixture (scripts/fixtures/audio_out/ramp.wgsl) puts each sample's own stream position
 * in its value. An AudioWorklet reads it through the shipped channel readers, so a missing,
 * repeated or reordered sample shows up as a wrong value. Both transports (shared memory when
 * isolated, MessagePort otherwise) run with the renderer in the worker and on the page; then the
 * device is lost or the worker crashes, and the same player gets the next renderer's stream.
 *
 * SwiftShader is far slower than real time: underruns are expected here and prove nothing.
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 */
import { expect, test, type Page } from '@playwright/test';
import { build } from 'esbuild';
import { readFileSync } from 'fs';
import { resolve } from 'path';
import { startStaticServer, stopStaticServer, waitForBootDefaultShader } from './helpers/rendererHarness';

const RAMP = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/ramp.wgsl'), 'utf8');
const FRAMES = 40 * 512;
/** The voice's fade-in is over by then. */
const SETTLED = 4 * 512;

/** Collects the first FRAMES of each stream; a new end is used once the old one is drained. */
const CONSUMER = /* ts */ `
import { createAudioChannelReader } from './src/renderer/audioChannel/transports';
registerProcessor('test-consumer', class extends AudioWorkletProcessor {
  constructor() {
    super();
    this.left = new Float32Array(${FRAMES});
    this.right = new Float32Array(${FRAMES});
    this.at = 0;
    this.port.onmessage = ({ data }) => { this.next = createAudioChannelReader(data); };
  }
  process() {
    if (this.next && !(this.reader?.available() > 0)) {
      this.reader?.close();
      this.reader = this.next;
      this.next = null;
      this.at = 0;
    }
    if (!this.reader) return true;
    const l = new Float32Array(128);
    const r = new Float32Array(128);
    const n = this.reader.read(l, r);
    if (this.at < ${FRAMES}) {
      this.left.set(l.subarray(0, Math.min(n, ${FRAMES} - this.at)), this.at);
      this.right.set(r.subarray(0, Math.min(n, ${FRAMES} - this.at)), this.at);
      this.at += n;
      if (this.at >= ${FRAMES}) this.port.postMessage({ kind: this.reader.kind, left: this.left, right: this.right });
    }
    return true;
  }
});
`;

let consumerJs = '';
test.beforeAll(async () => {
  const out = await build({
    stdin: { contents: CONSUMER, resolveDir: resolve(__dirname, '..'), loader: 'js' },
    bundle: true, write: false, format: 'esm', target: 'es2022',
  });
  consumerJs = out.outputFiles[0]!.text;
});

/** Uncaught errors and unhandled rejections, on the page and in the worker. */
function watchErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => {
    if (m.type() === 'error' && /Uncaught/.test(m.text())) errors.push(m.text());
  });
  return errors;
}

/** Wait for stream `index` and describe its samples against the ideal ramp. */
async function stream(page: Page, index: number) {
  await page.waitForFunction((n) => (window as any).__streams.length > n, index, { timeout: 100_000, polling: 250 });
  return page.evaluate(({ index, settled }) => {
    const { kind, left, right } = (window as any).__streams[index];
    let firstBad = -1;
    for (let i = settled; i < left.length && firstBad < 0; i++) {
      const want = (i & 0xffff) / 65536;
      if (Math.abs(left[i] - want) > 1e-6 || Math.abs(right[i] + want) > 1e-6) firstBad = i;
    }
    return { kind, frames: left.length, firstBad, near: Array.from(left.slice(Math.max(0, firstBad - 2), firstBad + 3)) };
  }, { index, settled: SETTLED });
}

const audioOut = (page: Page) =>
  page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().webgpu?.audioOut ?? null);

for (const isolated of [true, false]) {
  const kind = isolated ? 'sab' : 'port';
  test.describe(`over ${kind}`, () => {
    const port = isolated ? 3482 : 3483;
    test.beforeAll(() => startStaticServer(port, { isolated }));
    test.afterAll(() => stopStaticServer());

    for (const thread of ['worker', 'main'] as const) {
      const failure = thread === 'worker' && !isolated ? 'simulateWorkerCrash' : 'simulateDeviceLoss';
      test(`renderer on the ${thread}: the ramp arrives whole, again after ${failure}`, async ({ page }) => {
        const errors = watchErrors(page);
        await page.route('**/shaders/test-ramp.wgsl', (route) => route.fulfill({ contentType: 'text/plain', body: RAMP }));
        await page.goto(`http://localhost:${port}/?renderer=${thread}&testMode=1`, { waitUntil: 'load' });
        await page.waitForFunction(() => (window as any).webgpuProbe?.ok && (window as any).__pixelocity__?.renderer, null, { timeout: 60_000 });
        await waitForBootDefaultShader(page);

        await page.evaluate(async (js) => {
          const w = window as any;
          const context = new AudioContext();
          await context.resume();
          // A blob: Playwright does not intercept worklet module requests.
          await context.audioWorklet.addModule(URL.createObjectURL(new Blob([js], { type: 'text/javascript' })));
          const node = new AudioWorkletNode(context, 'test-consumer');
          node.connect(context.destination);
          w.__streams = [];
          node.port.onmessage = ({ data }) => w.__streams.push(data);
          w.__pixelocity__.renderer.setAudioOutSink({
            sampleRate: context.sampleRate,
            connect: (end: any) => node.port.postMessage(end, end.kind === 'port' ? [end.port] : []),
          });
          await w.__pixelocity__.loadShader('test-ramp', './shaders/test-ramp.wgsl');
          w.__pixelocity__.setSlotShader(0, 'test-ramp');
        }, consumerJs);

        expect(await stream(page, 0)).toEqual({ kind, frames: FRAMES, firstBad: -1, near: expect.anything() });
        await expect.poll(() => audioOut(page), { timeout: 20_000 }).toMatchObject({
          leadMs: expect.any(Number),
          transport: { channel: kind, underruns: expect.any(Number), droppedBlocks: 0, replacedSamples: 0 },
        });
        console.log(`${kind}/${thread}:`, JSON.stringify(await audioOut(page)));

        // Lose the renderer while blocks are in flight; the sink is connected to its successor.
        expect(await page.evaluate((f) => (window as any).__pixelocity__[f](), failure)).toBe(true);
        expect(await stream(page, 1)).toMatchObject({ kind, frames: FRAMES, firstBad: -1 });

        await page.evaluate(() => (window as any).__pixelocity__.renderer.setAudioOutSink(null));
        await expect.poll(async () => (await audioOut(page))?.transport, { timeout: 20_000 }).toBeNull();
        expect(errors.filter((e) => !/simulated render worker crash/.test(e))).toEqual([]);
      });
    }
  });
}
