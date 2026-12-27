/**
 * Shader sound end to end (#1949): the shipped page, its "Shader sound" switch, the shipped
 * AudioWorklet and what arrives at the AudioContext's destination.
 *
 * The 440 Hz fixture (scripts/fixtures/audio_out/tone.wgsl) joins the catalog under a test id and
 * is opened from a share link. A recorder sits next to the destination, so pitch, level and steps
 * are measured on what would reach the speakers, at 44.1 and 48 kHz.
 *
 * SwiftShader generates blocks slower than real time, so the player keeps running dry here. That
 * exercises its ramps, but it says nothing about dropouts on a real GPU.
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 */
import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'fs';
import { resolve } from 'path';
import { startStaticServer, stopStaticServer } from './helpers/rendererHarness';

const TONE = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/tone.wgsl'), 'utf8');
const ID = 'sound-tone';
/** The fixture's 0.2 times the default volume (0.6) squared; the limiter must leave it alone. */
const LEVEL = 0.2 * 0.6 * 0.6;

/** Runs in the page before the app: fixes the sample rate and records what reaches the speakers. */
function instrument(rate: number): void {
  const w = window as any;
  w.__contexts = [];
  w.__recorded = [];
  const recorder = `registerProcessor('recorder', class extends AudioWorkletProcessor {
    constructor() { super(); this.pcm = new Float32Array(4096); this.at = 0; }
    process([input]) {
      if (input[0]) this.pcm.set(input[0], this.at); else this.pcm.fill(0, this.at, this.at + 128);
      this.at += 128;
      if (this.at === 4096) { this.port.postMessage(this.pcm.slice()); this.at = 0; }
      return true;
    }
  });`;
  const connect = AudioNode.prototype.connect as (...args: any[]) => any;
  const Real = window.AudioContext;
  w.AudioContext = class extends Real {
    __input: GainNode;
    constructor(options?: AudioContextOptions) {
      super({ ...options, sampleRate: rate });
      w.__contexts.push(this);
      this.__input = this.createGain();
      const url = URL.createObjectURL(new Blob([recorder], { type: 'text/javascript' }));
      void this.audioWorklet.addModule(url).then(() => {
        const node = new AudioWorkletNode(this, 'recorder');
        node.port.onmessage = ({ data }) => w.__recorded.push(data);
        connect.call(this.__input, node);
        connect.call(node, this.destination);
      });
    }
  };
  AudioNode.prototype.connect = function (this: AudioNode, ...args: any[]) {
    if (args[0] instanceof AudioDestinationNode) connect.call(this, (this.context as any).__input);
    return connect.apply(this, args);
  } as any;
}

async function open(page: Page, port: number, query: string): Promise<void> {
  // The storage API is tried first for the shader list; the built-in lists are the fallback.
  await page.route('**/api/shaders?*', (route) => route.abort());
  await page.route('**/shader-lists/generative.json', async (route) => {
    const list = await (await route.fetch()).json();
    list.push({
      id: ID, name: 'Sound Tone', url: `shaders/${ID}.wgsl`, category: 'generative', audioOutput: true,
      params: [{ id: 'param1', name: 'Level', default: 1, min: 0, max: 1 }],
    });
    await route.fulfill({ json: list });
  });
  await page.route(`**/shaders/${ID}.wgsl`, (route) => route.fulfill({ contentType: 'text/plain', body: TONE }));
  await page.goto(`http://localhost:${port}/?testMode=1${query}#shader=${ID}&slot=0&p1=1`, { waitUntil: 'load' });
}

const recorded = (page: Page) => page.evaluate(() => (window as any).__recorded.length as number);
const audioOut = (page: Page) =>
  page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().webgpu?.audioOut ?? null);
const transport = async (page: Page) => (await audioOut(page))?.transport ?? null;

/** Peak of the recording from chunk `from` on. */
const peak = (page: Page, from: number) =>
  page.evaluate((n) => {
    let max = 0;
    for (const chunk of (window as any).__recorded.slice(n)) for (const x of chunk) max = Math.max(max, Math.abs(x));
    return max;
  }, from);

/** From chunk `from` on: pitch over the longest steady stretch, largest step between neighbours. */
const analyse = (page: Page, level: number, rate: number, from = 0) =>
  page.evaluate(({ level, rate, from }) => {
    const chunks: Float32Array[] = (window as any).__recorded.slice(from);
    const pcm = new Float32Array(chunks.length * 4096);
    chunks.forEach((c, i) => pcm.set(c, i * 4096));
    let worstStep = 0;
    for (let i = 1; i < pcm.length; i++) worstStep = Math.max(worstStep, Math.abs(pcm[i]! - pcm[i - 1]!));
    // Steady: every 256-sample window (over two periods) peaks at the expected level.
    let best = { at: 0, length: 0 };
    let start = -1;
    for (let at = 0; at + 256 <= pcm.length; at += 256) {
      let max = 0;
      for (let i = at; i < at + 256; i++) max = Math.max(max, Math.abs(pcm[i]!));
      const steady = Math.abs(max - level) < level * 0.03;
      if (steady && start < 0) start = at;
      if (!steady) start = -1;
      if (start >= 0 && at + 256 - start > best.length) best = { at: start, length: at + 256 - start };
    }
    // Its first and last window may hold part of a ramp, whose return to zero is not a period.
    const rising: number[] = [];
    for (let i = best.at + 257; i < best.at + best.length - 256; i++) {
      const a = pcm[i - 1]!;
      const b = pcm[i]!;
      if (a < 0 && b >= 0) rising.push(i - 1 + a / (a - b));
    }
    const hz = rising.length > 1 ? ((rising.length - 1) * rate) / (rising.at(-1)! - rising[0]!) : 0;
    return { worstStep, steadyFrames: best.length, hz };
  }, { level, rate, from });

/** A new steady stretch at the expected level and pitch, recorded after chunk `from`. */
async function expectTone(page: Page, rate: number, from: number): Promise<number> {
  await expect.poll(async () => (await analyse(page, LEVEL, rate, from)).steadyFrames, { timeout: 60_000 }).toBeGreaterThan(2000);
  const { hz } = await analyse(page, LEVEL, rate, from);
  expect(hz).toBeCloseTo(440, 0);
  return hz;
}

const CASES = [
  { name: 'shared memory, 48 kHz', isolated: true, port: 3484, rate: 48_000, query: '' },
  { name: 'message port, 44.1 kHz', isolated: false, port: 3485, rate: 44_100, query: '' },
  { name: 'renderer on the page, 44.1 kHz', isolated: true, port: 3486, rate: 44_100, query: '&renderer=main' },
  { name: 'renderer on the page, message port, 48 kHz', isolated: false, port: 3488, rate: 48_000, query: '&renderer=main' },
];

for (const { name, isolated, port, rate, query } of CASES) {
  test.describe(name, () => {
    test.beforeAll(() => startStaticServer(port, { isolated }));
    test.afterAll(() => stopStaticServer());

    test('silent until switched on, then 440 Hz without a click', async ({ page }) => {
      const errors: string[] = [];
      page.on('pageerror', (e) => errors.push(e.message));
      await page.addInitScript(instrument, rate);
      await open(page, port, query);

      // The share link loads the sound shader and shows the switch. No AudioContext exists yet.
      const toggle = page.getByTestId('shader-sound-toggle');
      await expect(toggle).toBeVisible({ timeout: 60_000 });
      await page.waitForFunction((id) => (window as any).__pixelocity__?.getSlotState?.(0)?.shaderId === id, ID, { timeout: 60_000 });
      await expect(toggle).not.toBeChecked();
      expect(await page.evaluate(() => (window as any).__contexts.length)).toBe(0);
      expect(await transport(page)).toBeNull();

      await toggle.click();
      await expect(toggle).toBeChecked();
      const hz = await expectTone(page, rate, 0);
      console.log(`${name}: ${hz.toFixed(3)} Hz`, JSON.stringify(await transport(page)));
      expect(await page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().renderThread))
        .toBe(query ? 'main' : 'worker');
      expect(await transport(page)).toMatchObject({ channel: isolated ? 'sab' : 'port', sampleRate: rate });
      expect(await page.evaluate(() => (window as any).__contexts.length)).toBe(1);

      // A suspended context comes back by itself, with the stream it had.
      let from = await recorded(page);
      await page.evaluate(() => (window as any).__contexts[0].suspend());
      await expect.poll(() => page.evaluate(() => (window as any).__contexts[0].state), { timeout: 10_000 }).toBe('running');
      await expectTone(page, rate, from + 1);

      // Swap to a silent shader and back: the control stays while the sound is on.
      await page.evaluate(() => (window as any).__pixelocity__.setSlotShader(0, 'liquid'));
      await expect.poll(() => audioOut(page), { timeout: 30_000 }).toMatchObject({ voices: 0, transport: { bufferedMs: 0 } });
      // Its last blocks may still be on the (slow) GPU: wait for 1.5 s of silence after that.
      const gone = await recorded(page);
      await expect.poll(async () => (await recorded(page)) >= gone + 16 && (await peak(page, -16)), { timeout: 30_000 }).toBe(0);
      from = await recorded(page);
      await page.evaluate((id) => (window as any).__pixelocity__.setSlotShader(0, id), ID);
      await expectTone(page, rate, from);

      await toggle.click();
      await expect(toggle).not.toBeChecked();
      await expect.poll(() => transport(page), { timeout: 20_000 }).toBeNull();
      // Nothing uses the audio device any more, so it is let go (#1950). Running again, it is silent.
      await expect.poll(() => page.evaluate(() => (window as any).__contexts[0].state), { timeout: 10_000 }).toBe('suspended');
      await page.evaluate(() => (window as any).__contexts[0].resume());
      from = (await recorded(page)) + 1;
      await expect.poll(() => recorded(page)).toBeGreaterThan(from + 4);
      expect(await peak(page, from)).toBe(0);

      // All of it, starts, stops, swaps and underruns: never a larger step than the tone's own.
      const { worstStep } = await analyse(page, LEVEL, rate);
      expect(worstStep).toBeGreaterThan(0);
      expect(worstStep).toBeLessThan(((2 * Math.PI * 440) / rate) * LEVEL * 1.1);
      expect(errors).toEqual([]);

      // Volume is remembered, "on" is not.
      await page.reload();
      await expect(toggle).toBeVisible({ timeout: 60_000 });
      await expect(toggle).not.toBeChecked();
      expect(await page.evaluate(() => (window as any).__contexts.length)).toBe(0);
    });
  });
}
