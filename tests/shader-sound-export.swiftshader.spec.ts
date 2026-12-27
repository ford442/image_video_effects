/**
 * Shader sound in files (#1952): the picture flashes and the sound clicks once a second, and every
 * pair must lie within one video frame, in offline exports and in live recordings.
 *
 *   Offline: the real render job with scripts/fixtures/audio_out/flash_click.wgsl on SwiftShader.
 *   Live:    the app's two recorders on a canvas and a click one playback lead later
 *            (src/dev/liveSoundHarness.ts): SwiftShader is too slow to render a shader live.
 *            The app itself, sound switch to saved file, is checked for sound but not for sync.
 *
 * Short by default, as sync errors either are there from the start or grow with the length.
 * PX_SYNC_SECONDS=60 makes the files a minute long.
 *
 * Needs a production build, and ffmpeg / ffprobe to look into the files.
 */
import { execFileSync } from 'child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'fs';
import { join, resolve } from 'path';
import { expect, test, type Page } from '@playwright/test';
import { startStaticServer, stopStaticServer } from './helpers/rendererHarness';

const PORT = 3487;
const ORIGIN = `http://localhost:${PORT}`;
const ID = 'flash-click';
const SHADER = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/flash_click.wgsl'), 'utf8');
const SECONDS = Number(process.env.PX_SYNC_SECONDS ?? 4);
/** One Opus packet. */
const PACKET_SEC = 0.02;
/** Opus's pre-skip (312 samples). Neither muxer states it as a delay, so players start that late. */
const OPUS_SKIP_SEC = 0.0065;
const NTSC = 30_000 / 1001;

const hasFfmpeg = (() => {
  try {
    execFileSync('ffprobe', ['-version'], { stdio: 'ignore' });
    execFileSync('ffmpeg', ['-version'], { stdio: 'ignore' });
    return true;
  } catch {
    return false;
  }
})();

test.beforeAll(() => startStaticServer(PORT));
test.afterAll(() => stopStaticServer());
test.setTimeout(120_000 + SECONDS * 20_000);

async function open(page: Page, query = ''): Promise<void> {
  await page.route('**/api/shaders?*', (route) => route.abort());
  await page.route(`**/${ID}.wgsl`, (route) => route.fulfill({ contentType: 'text/plain', body: SHADER }));
  await page.goto(`${ORIGIN}/?testMode=1${query}`, { waitUntil: 'load' });
  await page.waitForFunction(() => !!(window as any).__pixelocity__?.exportOfflineClip, null, { timeout: 90_000 });
}

interface ExportRequest { container?: 'mp4' | 'webm'; fps?: number; sound?: boolean; output?: 'video' | 'wav'; seconds?: number }

async function exportClip(page: Page, req: ExportRequest): Promise<Buffer> {
  const fps = req.fps ?? 30;
  const clip = await page.evaluate((r) => (window as any).__pixelocity__.exportOfflineClip(r), {
    shaders: { [ID]: `${ORIGIN}/shaders/${ID}.wgsl` },
    timeline: {
      hz: 20,
      durationMs: (req.seconds ?? SECONDS) * 1000,
      events: [
        { t: 0, slot: 0, kind: 'shader', value: ID },
        { t: 0, slot: 0, kind: 'param', key: 'zoomParam1', value: fps / 100 },
      ],
    },
    width: 64, height: 64, container: 'webm', sound: true, ...req, fps,
  });
  return Buffer.from(clip.base64, 'base64');
}

function save(name: string, data: Buffer): string {
  mkdirSync('test-results', { recursive: true });
  const file = join('test-results', name);
  writeFileSync(file, data);
  return file;
}

const run = (cmd: string, args: string[]) => execFileSync(cmd, ['-v', 'error', ...args], { maxBuffer: 1 << 30 });

function packets(file: string, stream: 'v:0' | 'a:0'): Array<{ pts: number; duration: number }> {
  const { packets: list } = JSON.parse(run('ffprobe', [
    '-select_streams', stream, '-show_entries', 'packet=pts_time,duration_time', '-of', 'json', file,
  ]).toString()) as { packets?: Array<{ pts_time: string; duration_time?: string }> };
  return (list ?? []).map((p) => ({ pts: Number(p.pts_time), duration: Number(p.duration_time ?? 0) })).sort((a, b) => a.pts - b.pts);
}

/** Times of the flashes and clicks in a file, and how long each track is. */
function inspect(file: string, fps: number) {
  const video = packets(file, 'v:0');
  const audio = packets(file, 'a:0');
  const gray = run('ffmpeg', ['-i', file, '-map', '0:v', '-fps_mode', 'passthrough', '-vf', 'scale=1:1:flags=area,format=gray', '-f', 'rawvideo', '-']);
  expect(gray.length, 'decoded pictures').toBe(video.length);
  const flashes: number[] = [];
  gray.forEach((y, i) => { if (y > 128 && (gray[i - 1] ?? 0) <= 128) flashes.push(video[i]!.pts); });
  // Silence stands in for missing sound, so that the sample index is the time in the file.
  const raw = run('ffmpeg', ['-i', file, '-map', '0:a', '-af', 'aresample=48000:async=1:first_pts=0', '-ac', '1', '-f', 'f32le', '-']);
  const pcm = new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
  const clicks: number[] = [];
  let quietFrom = -Infinity;
  pcm.forEach((x, i) => {
    if (Math.abs(x) < 0.25) return;
    if (i - quietFrom > 4800) clicks.push(i / 48_000);
    quietFrom = i;
  });
  const end = (list: typeof video, last: number) => (list.at(-1)?.pts ?? 0) + last;
  return { video, audio, flashes, clicks, videoSec: end(video, 1 / fps), audioSec: end(audio, PACKET_SEC) };
}

/** Sound minus picture, for each flash: how far apart the pairs are, in seconds. */
function offsets({ flashes, clicks }: { flashes: number[]; clicks: number[] }): number[] {
  // Not the one on the very first sample: Opus fades in.
  return flashes.filter((f) => f > 0.5).map((f) => clicks.map((c) => c - f).reduce((a, b) => (Math.abs(b) < Math.abs(a) ? b : a), Infinity));
}

for (const { container, fps, name } of [
  { container: 'webm', fps: 30, name: 'WebM, 30 fps' },
  { container: 'mp4', fps: NTSC, name: 'MP4, 29.97 fps' },
] as const) {
  test(`offline ${name}: flash and click share a frame from first to last`, async ({ page }) => {
    test.skip(!hasFfmpeg, 'needs ffmpeg');
    await open(page);
    const file = save(`sound-export-${Math.round(fps * 100)}.${container}`, await exportClip(page, { container, fps }));
    const got = inspect(file, fps);
    const off = offsets(got);
    test.info().annotations.push({ type: 'sync', description: JSON.stringify({ off, video: got.videoSec, audio: got.audioSec }) });
    expect(got.video).toHaveLength(Math.round(SECONDS * fps));
    expect(got.flashes.length).toBeGreaterThanOrEqual(SECONDS - 1);
    // The click is somewhere in the flash's frame, first to last; 1 ms for the containers' time scale.
    for (const d of off) {
      expect(d - OPUS_SKIP_SEC).toBeGreaterThan(-0.001);
      expect(d - OPUS_SKIP_SEC).toBeLessThan(1 / fps + 0.001);
    }
    expect(Math.abs(got.videoSec - got.audioSec)).toBeLessThanOrEqual(PACKET_SEC);
  });
}

test('offline: two renders give identical samples, and a file without sound has no audio track', async ({ page }) => {
  await open(page);
  const a = await exportClip(page, { output: 'wav', seconds: 2, fps: NTSC });
  const b = await exportClip(page, { output: 'wav', seconds: 2, fps: NTSC });
  expect(a.equals(b)).toBe(true);
  const frames = Math.round((Math.round(2 * NTSC) / NTSC) * 48_000);
  expect(a.length).toBe(56 + frames * 8);
  // Clicks on their exact samples, 48 long.
  const loud: number[] = [];
  for (let i = 0; i < frames; i++) if (a.readFloatLE(56 + i * 8) !== 0) loud.push(i);
  expect(loud).toEqual([0, 48_000, 96_000].flatMap((at) => Array.from({ length: 48 }, (_, i) => at + i)));

  if (!hasFfmpeg) return;
  expect(packets(save('silent-export.webm', await exportClip(page, { sound: false, seconds: 1 })), 'a:0')).toEqual([]);
});

for (const gpuEncode of [true, false]) {
  test(`live ${gpuEncode ? 'GPU encode' : 'MediaRecorder'}: flash and click within a frame from first to last`, async ({ page }) => {
    test.skip(!hasFfmpeg, 'needs ffmpeg');
    await open(page, '&renderer=js'); // SwiftShader would take the time the recorder needs
    const base64 = await page.evaluate((r) => (window as any).__pixelocity__.recordLiveSync(r), { gpuEncode, seconds: SECONDS });
    const file = save(`sound-live-${gpuEncode ? 'webcodecs' : 'mediarecorder'}.webm`, Buffer.from(base64, 'base64'));
    const got = inspect(file, 60);
    const off = offsets(got);
    test.info().annotations.push({ type: 'sync', description: JSON.stringify({ off, video: got.videoSec, audio: got.audioSec, frames: got.video.length }) });
    expect(got.flashes.length).toBeGreaterThanOrEqual(SECONDS - 1);
    // One frame: of 30 fps, or of what this host recorded if that is slower.
    const frame = Math.max(1 / 30, got.videoSec / got.video.length);
    for (const d of off) expect(Math.abs(d)).toBeLessThan(frame);
    // Clocks that drift apart would show here, however slow the host.
    const mean = (list: number[]) => list.reduce((a, b) => a + b, 0) / list.length;
    const half = Math.floor(off.length / 2);
    expect(Math.abs(mean(off.slice(0, half)) - mean(off.slice(half)))).toBeLessThan(1 / 60);
    // A recorded picture stays until the next. At the end that one is missing, and MediaRecorder may
    // not have encoded the one before: on a slow host this is a while.
    const slowest = Math.max(1 / 60, ...got.video.slice(1).map((p, i) => p.pts - got.video[i]!.pts));
    expect(Math.abs(got.videoSec - got.audioSec)).toBeLessThanOrEqual(PACKET_SEC + 2 * slowest);
  });
}

for (const gpuEncode of [true, false]) {
  test(`the Record button with ${gpuEncode ? 'GPU encode' : 'MediaRecorder'} saves a clip with the shader sound`, async ({ page }) => {
    test.skip(!hasFfmpeg, 'needs ffmpeg');
    const tone = readFileSync(resolve(__dirname, '../scripts/fixtures/audio_out/tone.wgsl'), 'utf8');
    await page.addInitScript((on) => localStorage.setItem('pixelocity.recording.gpuEncode', on), gpuEncode ? '1' : '0');
    await page.route('**/api/shaders?*', (route) => route.abort());
    await page.route('**/shader-lists/generative.json', async (route) => {
      const list = await (await route.fetch()).json();
      list.push({ id: 'sound-tone', name: 'Sound Tone', url: 'shaders/sound-tone.wgsl', category: 'generative', audioOutput: true, params: [{ id: 'param1', name: 'Level', default: 1, min: 0, max: 1 }] });
      await route.fulfill({ json: list });
    });
    await page.route('**/shaders/sound-tone.wgsl', (route) => route.fulfill({ contentType: 'text/plain', body: tone }));
    await page.goto(`${ORIGIN}/?testMode=1#shader=sound-tone&slot=0&p1=1`, { waitUntil: 'load' });

    const include = page.getByLabel('Include shader sound');
    const toggle = page.getByTestId('shader-sound-toggle');
    await expect(toggle).toBeVisible({ timeout: 60_000 });
    await page.waitForFunction(() => (window as any).__pixelocity__?.getSlotState?.(0)?.shaderId === 'sound-tone', null, { timeout: 60_000 });
    await expect(include).toHaveCount(0);
    await toggle.click();
    await expect.poll(() => page.evaluate(() => (window as any).__pixelocity__.renderer.getDiagnostics().webgpu?.audioOut?.voices ?? 0), { timeout: 60_000 }).toBe(1);
    await expect(include).toBeChecked();

    const record = async (name: string) => {
      const download = page.waitForEvent('download', { timeout: 60_000 });
      await page.getByText('Record 8s Clip').click();
      const file = join('test-results', name);
      await (await download).saveAs(file);
      return file;
    };
    const kind = gpuEncode ? 'webcodecs' : 'mediarecorder';
    const file = await record(`app-sound-${kind}.webm`);
    expect(packets(file, 'v:0').length).toBeGreaterThan(0);
    expect(packets(file, 'a:0').length).toBeGreaterThan(0);
    const raw = run('ffmpeg', ['-i', file, '-map', '0:a', '-ac', '1', '-f', 'f32le', '-']);
    let peak = 0;
    for (let i = 0; i + 4 <= raw.length; i += 4) peak = Math.max(peak, Math.abs(raw.readFloatLE(i)));
    // The fixture's own level: the volume (0.36 by default) is not part of the file.
    expect(peak).toBeGreaterThan(0.17);
    expect(peak).toBeLessThan(0.3);
  });
}
