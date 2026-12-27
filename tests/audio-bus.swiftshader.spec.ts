/**
 * The audio bus end to end (#1950): the shipped page, its panels, a real AudioContext and the
 * values the render thread uses.
 *
 * The sound shader is scripts/fixtures/audio_out/self_driven.wgsl, opened from a share link. What
 * the shaders read is taken from the renderer (`getDiagnostics().webgpu.input.audio`) and from the
 * spectrum handed to it, which goes to extraBuffer[5..132] unchanged.
 *
 * Chromium's fake microphone beeps, so any test that expects no microphone also counts requests.
 *
 * Needs a production build: `npm run build && npm run test:engine2`.
 */
import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'fs';
import { resolve } from 'path';
import { startStaticServer, stopStaticServer } from './helpers/rendererHarness';

test.use({
  launchOptions: [
    async ({ launchOptions }, use) => {
      const fakeMic = ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'];
      await use({ ...launchOptions, args: [...(launchOptions.args ?? []), ...fakeMic] });
    },
    { scope: 'worker' },
  ],
});

const PORT = 3487;
const RATE = 48_000;
const SOUND = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/self_driven.wgsl'), 'utf8');
const ID = 'self-driven';
/** The same shader with every harmonic, so that bass, mid and treble all move. */
const SAW = SOUND.replace(/sin\(TAU \* (fract\(.*\))\) \* level/, '(2.0 * $1 - 1.0) * level');
const NAMES = ['Level', 'Pitch', 'Self', 'Bright'];

test.beforeAll(() => startStaticServer(PORT, { isolated: true }));
test.afterAll(() => stopStaticServer());

/** Runs before the app: counts contexts and microphones, and measures what reaches the speakers. */
function instrument(rate: number): void {
  const w = window as any;
  w.__contexts = [];
  w.__mics = [];
  w.__speakers = [];
  const connect = AudioNode.prototype.connect as (...args: any[]) => any;
  const Real = window.AudioContext;
  w.AudioContext = class extends Real {
    constructor(options?: AudioContextOptions) {
      super({ ...options, sampleRate: rate });
      w.__contexts.push(this);
    }
  };
  AudioNode.prototype.connect = function (this: AudioNode, ...args: any[]) {
    if (args[0] instanceof AudioDestinationNode) {
      const meter = this.context.createAnalyser();
      connect.call(this, meter);
      w.__speakers.push(meter);
    }
    // The shader-sound worklet's first connection is the pre-volume tap for the bus.
    if (this instanceof AudioWorkletNode) w.__shaderTap ??= args[0];
    return connect.apply(this, args);
  } as any;
  const getUserMedia = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
  navigator.mediaDevices.getUserMedia = async (c) => {
    const stream = await getUserMedia(c);
    w.__mics.push(stream);
    return stream;
  };
}

async function open(
  page: Page,
  params: [number, number, number, number],
  { source = SOUND, query = '' }: { source?: string; query?: string } = {},
): Promise<string[]> {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.addInitScript(instrument, RATE);
  await page.route('**/api/shaders?*', (route) => route.abort());
  await page.route('**/shader-lists/generative.json', async (route) => {
    const list = await (await route.fetch()).json();
    list.push({
      id: ID, name: 'Self Driven', url: `shaders/${ID}.wgsl`, category: 'generative', audioOutput: true,
      params: NAMES.map((name, i) => ({ id: `param${i + 1}`, name, default: params[i], min: 0, max: 1 })),
    });
    await route.fulfill({ json: list });
  });
  await page.route(`**/shaders/${ID}.wgsl`, (route) => route.fulfill({ contentType: 'text/plain', body: source }));
  const sliders = params.map((v, i) => `&p${i + 1}=${v}`).join('');
  await page.goto(`http://localhost:${PORT}/?testMode=1${query}#shader=${ID}&slot=0${sliders}`, { waitUntil: 'load' });
  await expect(page.getByTestId('shader-sound-toggle')).toBeVisible({ timeout: 60_000 });
  if (query) return errors;
  await page.waitForFunction((id) => (window as any).__pixelocity__?.getSlotState?.(0)?.shaderId === id, ID, { timeout: 60_000 });
  await page.evaluate(() => {
    const w = window as any;
    w.__pixelocity__.overrideSlotCap(3);
    w.__pixelocity__.setRenderScale(0.25); // or the software GPU is too slow to keep sound going
    const { renderer } = w.__pixelocity__;
    const bins = renderer.updateAudioFrequencyBins.bind(renderer);
    renderer.updateAudioFrequencyBins = (b: Float32Array) => { w.__bins = Array.from(b); bins(b); };
  });
  return errors;
}

/** Bass, mid and treble as the render thread has them. */
const input = (page: Page) =>
  page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().webgpu.input.audio as [number, number, number]);
const bass = async (page: Page) => (await input(page))[0];
const contexts = (page: Page) => page.evaluate(() => (window as any).__contexts.length as number);
const microphones = (page: Page) =>
  page.evaluate(() => (window as any).__mics.map((s: MediaStream) => s.getTracks()[0]!.readyState as string));
const speakerPeak = (page: Page) =>
  page.evaluate(() => {
    const data = new Float32Array(2048);
    let peak = 0;
    for (const meter of (window as any).__speakers) {
      meter.getFloatTimeDomainData(data);
      for (const x of data) peak = Math.max(peak, Math.abs(x));
    }
    return peak;
  });
const setParams = (page: Page, p: [number, number, number, number]) =>
  page.evaluate((v) => (window as any).__pixelocity__.renderer.setSlotParams(0, ...v), p);

test('a sound shader drives an unmodified audio-reactive shader, without a microphone', async ({ page }) => {
  expect(SAW).not.toBe(SOUND);
  const errors = await open(page, [1, 0.01, 0, 0.8], { source: SAW });
  await page.evaluate(async () => {
    const api = (window as any).__pixelocity__;
    if (!(await api.loadShader('phantom-lag', './shaders/phantom-lag.wgsl'))) throw new Error('phantom-lag did not load');
    api.setSlotShader(1, 'phantom-lag');
  });
  const picture = () => page.evaluate(async () => {
    const png = await (window as any).__pixelocity__.captureThumbnailPng(128);
    const bitmap = await createImageBitmap(await (await fetch(`data:image/png;base64,${png}`)).blob());
    const ctx = new OffscreenCanvas(128, 128).getContext('2d')!;
    ctx.drawImage(bitmap, 0, 0, 128, 128);
    return Array.from(ctx.getImageData(0, 0, 128, 128).data);
  });
  const difference = (a: number[], b: number[]) => a.reduce((sum, v, i) => sum + Math.abs(v - b[i]!), 0) / a.length;
  // Its feedback needs a while to settle on the still picture of slot 1.
  let quiet = await picture();
  let drift = 1;
  await expect.poll(async () => {
    const next = await picture();
    drift = difference(quiet, next);
    quiet = next;
    return drift;
  }, { timeout: 60_000, intervals: [1000] }).toBeLessThan(0.05);
  expect(await input(page)).toEqual([0, 0, 0]);

  // Volume 0: the bus listens before it.
  await page.getByLabel('Shader sound volume').fill('0');
  await page.getByTestId('shader-sound-toggle').click();
  let moved = 0;
  await expect.poll(async () => { moved = difference(quiet, await picture()); return moved; }, { timeout: 40_000 }).toBeGreaterThan(1);
  console.log(`phantom-lag: mean pixel change ${moved.toFixed(2)} with sound, ${drift.toFixed(3)} without`);
  expect(await speakerPeak(page)).toBeLessThan(1e-3);
  expect(await microphones(page)).toEqual([]);
  expect(await contexts(page)).toBe(1);
  // Nothing moved the sliders.
  await expect(page.locator('#param-param1')).toHaveValue('1');

  // Off: the buffers go back to silence.
  await page.getByTestId('shader-sound-toggle').click();
  await expect.poll(() => input(page), { timeout: 20_000 }).toEqual([0, 0, 0]);
  expect(errors).toEqual([]);
});

test('a tone moves from bass to mid to treble, at the expected bins', async ({ page }) => {
  await open(page, [1, 0.0375, 0, 0.5]);
  await page.getByTestId('shader-sound-toggle').click();
  const width = RATE / 256;
  for (const [hz, band] of [[750, 0], [6000, 1], [15_000, 2]] as const) {
    await setParams(page, [1, hz / 20_000, 0, 0.5]);
    await expect.poll(() => page.evaluate(() => {
      const bins: number[] = (window as any).__bins ?? [0];
      const max = Math.max(...bins);
      // The tone saturates its own bin and its neighbours: take the middle of the plateau.
      const top = bins.flatMap((v, i) => (max > 0.5 && v === max ? [i] : []));
      return top.length ? (top[0]! + top.at(-1)!) / 2 : -1;
    }), { timeout: 30_000, message: `${hz} Hz` }).toBeCloseTo(hz / width, 0);
    await expect.poll(async () => {
      const bands = await input(page);
      return Math.max(...bands) > 0.05 ? bands.indexOf(Math.max(...bands)) : -1;
    }, { timeout: 30_000, message: `${hz} Hz` }).toBe(band);
    console.log(`${hz} Hz: bass, mid, treble = ${(await input(page)).map((v) => v.toFixed(2)).join(', ')}`);
  }
});

test('a shader whose level follows its own bass stays bounded, and stops when told to', async ({ page }) => {
  await open(page, [1, 0.0375, 1, 0.5]);
  await page.getByTestId('shader-sound-toggle').click();
  // Without the loop the level is 0.02; the default volume makes that 0.007 at the speakers.
  await expect.poll(() => speakerPeak(page), { timeout: 40_000 }).toBeGreaterThan(0.05);
  const heard = await page.evaluate(async () => {
    const all: number[] = [];
    const end = performance.now() + 8000;
    while (performance.now() < end) {
      all.push(...(window as any).__bins);
      await new Promise((r) => setTimeout(r, 50));
    }
    return { min: Math.min(...all), max: Math.max(...all), finite: all.every(Number.isFinite) };
  });
  console.log('self-driven input:', JSON.stringify(heard));
  expect(heard.finite).toBe(true);
  expect(heard.min).toBeGreaterThanOrEqual(0);
  expect(heard.max).toBeLessThanOrEqual(1);
  expect(await speakerPeak(page)).toBeLessThanOrEqual(1);
  const { transport } = await page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().webgpu.audioOut);
  expect(transport.replacedSamples).toBe(0);
  // Taken off the bus, it no longer hears itself.
  await page.getByTestId('audio-source-shader').uncheck();
  await expect.poll(() => input(page), { timeout: 20_000 }).toEqual([0, 0, 0]);
});

test('the modulation matrix follows shader sound', async ({ page }) => {
  await open(page, [1, 0.0375, 0, 0]);
  const brightness = () => page.evaluate(async () => (await (window as any).__pixelocity__.captureCanvasStats()).meanLuminance as number);
  await expect.poll(brightness, { timeout: 30_000 }).toBeLessThan(0.02);
  await page.getByRole('button', { name: 'Modulate Bright' }).click();
  const matrix = page.getByRole('dialog', { name: 'Modulation matrix' });
  await matrix.getByLabel('Source preset').selectOption({ label: 'Audio bass' });
  await matrix.getByRole('button', { name: '+ Source' }).click();
  await matrix.getByRole('checkbox', { name: /Audio bass → S1 .*Bright/ }).check();
  await matrix.getByRole('button', { name: 'Close modulation matrix' }).click();
  expect(await brightness()).toBeLessThan(0.02);
  await page.getByTestId('shader-sound-toggle').click();
  await expect.poll(brightness, { timeout: 40_000 }).toBeGreaterThan(0.05);
  expect(await microphones(page)).toEqual([]);
});

test('microphone and video: opened when chosen, one context, muting is for the speakers only', async ({ page }) => {
  const errors = await open(page, [1, 0.02, 0, 0.5]);
  // "Audio-reactive" without shader sound: the microphone, as ever.
  const reactive = page.locator('.audio-reactive-toggle input[type=checkbox]');
  await reactive.check();
  await expect.poll(() => bass(page), { timeout: 20_000 }).toBeGreaterThan(0.05);
  expect(await microphones(page)).toEqual(['live']);
  await expect(page.getByTestId('audio-source-mic')).toBeChecked();
  // Shader sound takes over, so that the microphone does not hear it.
  await page.getByTestId('shader-sound-toggle').click();
  await expect.poll(() => microphones(page)).toEqual(['ended']);
  await page.getByTestId('shader-sound-toggle').click();
  await expect.poll(() => microphones(page)).toEqual(['ended', 'live']);
  await reactive.uncheck();
  await expect.poll(() => microphones(page)).toEqual(['ended', 'ended']);
  await expect.poll(() => input(page), { timeout: 20_000 }).toEqual([0, 0, 0]);

  // A muted video (the default) with a 440 Hz sound track.
  await page.getByTestId('upload-video-input').setInputFiles({ name: 'tone.wav', mimeType: 'video/mp4', buffer: wav(440, 10) });
  await page.waitForFunction(() => {
    const el = document.querySelector<HTMLVideoElement>('video');
    return !!el && !el.paused && el.currentTime > 0.2;
  }, null, { timeout: 20_000 });
  await page.getByTestId('audio-source-media').check();
  await expect.poll(() => bass(page), { timeout: 20_000 }).toBeGreaterThan(0.1);
  expect(await speakerPeak(page)).toBeLessThan(1e-3);
  await page.getByLabel('Mute Audio').uncheck();
  await expect.poll(() => speakerPeak(page)).toBeGreaterThan(0.1);
  await page.getByLabel('Mute Audio').check();
  await expect.poll(() => speakerPeak(page)).toBeLessThan(1e-3);
  // No longer a source, it still plays, and can be chosen again.
  await page.getByTestId('audio-source-media').uncheck();
  await expect.poll(() => input(page), { timeout: 20_000 }).toEqual([0, 0, 0]);
  await page.getByLabel('Mute Audio').uncheck();
  await expect.poll(() => speakerPeak(page)).toBeGreaterThan(0.1);
  await page.getByTestId('audio-source-media').check();
  await expect.poll(() => bass(page), { timeout: 20_000 }).toBeGreaterThan(0.1);
  expect(await contexts(page)).toBe(1);
  expect(errors).toEqual([]);
});

test('delay from sound to the values the renderer gets', async ({ page }) => {
  // Canvas2D: it is the page that is timed, and a software GPU would make each of its frames take 0.3 s.
  await open(page, [0, 0.02, 0, 0.5], { query: '&renderer=js' });
  await page.getByTestId('shader-sound-toggle').click();
  await page.waitForFunction(() => !!(window as any).__shaderTap && !!(window as any).__pixelocity__?.renderer, null, { timeout: 20_000 });
  // Drawing the panels in software takes 50 ms a frame; without them the page runs at 60 fps.
  await page.addStyleTag({ content: 'body * { visibility: hidden !important; animation: none !important; }' });
  // Pulses at known times, where the (silent) shader's sound enters the bus.
  const delays = await page.evaluate(async () => {
    const w = window as any;
    const context: AudioContext = w.__contexts[0];
    const { renderer } = w.__pixelocity__;
    const tone = context.createOscillator();
    tone.frequency.value = 750;
    const gate = context.createGain();
    gate.gain.value = 0;
    tone.connect(gate);
    gate.connect(w.__shaderTap);
    tone.start();
    const send = renderer.updateAudioData.bind(renderer);
    let onset = Infinity;
    let done: (ms: number) => void = () => undefined;
    renderer.updateAudioData = (b: number, m: number, t: number) => {
      if (b > 0.1 && context.currentTime >= onset) done((context.currentTime - onset) * 1000);
      send(b, m, t);
    };
    const out: number[] = [];
    for (let i = 0; i < 25; i++) {
      onset = context.currentTime + 0.05 + Math.random() * 0.02;
      const seen = new Promise<number>((resolve) => { done = resolve; });
      gate.gain.setValueAtTime(0.3, onset);
      out.push(await seen);
      onset = Infinity;
      gate.gain.setValueAtTime(0, context.currentTime);
      await new Promise((r) => setTimeout(r, 900)); // the analyser's smoothing has to run out
    }
    const from = performance.now();
    for (let i = 0; i < 60; i++) await new Promise((r) => requestAnimationFrame(r));
    const frame = (performance.now() - from) / 60;
    return { ms: out.sort((a, b) => a - b), frame, output: (context.outputLatency + context.baseLatency) * 1000 };
  });
  const median = delays.ms[12]!;
  console.log(`sound → renderer: median ${median.toFixed(1)} ms, max ${delays.ms.at(-1)!.toFixed(1)} ms, with ${delays.frame.toFixed(1)} ms per page frame; this machine's output latency ${delays.output.toFixed(1)} ms`);
  // One page frame at most, plus the audio device's buffer. Generous for a busy CI machine.
  expect(median).toBeLessThan(60);
});

/** 16-bit mono PCM. */
function wav(hz: number, seconds: number): Buffer {
  const frames = RATE * seconds;
  const b = Buffer.alloc(44 + frames * 2);
  b.write('RIFF', 0);
  b.writeUInt32LE(36 + frames * 2, 4);
  b.write('WAVEfmt ', 8);
  b.writeUInt32LE(16, 16);
  b.writeUInt16LE(1, 20);
  b.writeUInt16LE(1, 22);
  b.writeUInt32LE(RATE, 24);
  b.writeUInt32LE(RATE * 2, 28);
  b.writeUInt16LE(2, 32);
  b.writeUInt16LE(16, 34);
  b.write('data', 36);
  b.writeUInt32LE(frames * 2, 40);
  for (let i = 0; i < frames; i++) b.writeInt16LE(Math.round(Math.sin((2 * Math.PI * hz * i) / RATE) * 12_000), 44 + i * 2);
  return b;
}
