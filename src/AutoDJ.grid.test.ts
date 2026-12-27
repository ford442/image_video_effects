/**
 * AutoDJ 'grid' source: the beat clock is the modulation store's (grid + media-clock anchor),
 * transitions start on downbeats, and a missing / low-confidence grid degrades visibly.
 */
import { Alucinate } from './AutoDJ';
import type { BeatClockAnchor, BeatGrid } from './modulation/beatGrid';
import { LOW_CONFIDENCE } from './modulation/beatGrid';
import { modulationStore } from './modulation/store';

const audio = vi.hoisted(() => ({
  connect: vi.fn(async (_sources: string[]) => {}),
  close: vi.fn(),
}));
vi.mock('./services/audioGraph', () => ({
  openAudioTap: () => ({ setSources: audio.connect, close: audio.close }),
  getRoutedMediaElement: () => null,
}));

const beats = vi.hoisted(() => ({ started: 0 }));
vi.mock('./services/beatDetector', () => ({
  BeatDetector: class {
    start() { beats.started++; }
    stop() {}
  },
}));

const FRAME = 1000 / 60;
const origin = () => (typeof performance !== 'undefined' ? performance.timeOrigin || 0 : 0);

const makeGrid = (bpm: number, extra: Partial<BeatGrid> = {}): BeatGrid => ({
  version: 1, bpm, firstBeatSec: 0, barStride: 4, phaseOffsetBeats: 0, confidence: 0.9, source: 'manual', ...extra,
});
/** Media is at `mediaSec` when the rAF clock reads 0. */
const anchorAt = (mediaSec: number, extra: Partial<BeatClockAnchor> = {}): BeatClockAnchor => ({
  mediaTimeSec: mediaSec, wallMs: origin(), playbackRate: 1, playing: true, ...extra,
});

function build() {
  const dj = new Alucinate(vi.fn(), vi.fn(), () => ({ currentImage: null, currentShader: null }));
  const internals = dj as unknown as { activeShaderIds: string[]; catalogCache: unknown[] };
  internals.activeShaderIds = ['liquid'];
  internals.catalogCache = [{ id: 'liquid', params: [{ id: 'p1', min: 0, max: 1, step: 0.01, default: 0.5 }] }];
  const applied: number[] = [];
  let now = 0;
  dj.onApplyParamsDirect = () => { applied.push(now); };
  dj.onUpdateParams = vi.fn();
  return { dj, applied, setNow: (t: number) => { now = t; } };
}

describe('Alucinate grid-quantised auto-transition', () => {
  let cb: ((ts: number) => void) | null;
  beforeEach(() => {
    cb = null;
    audio.connect.mockClear();
    audio.close.mockClear();
    beats.started = 0;
    modulationStore.reset();
    vi.stubGlobal('requestAnimationFrame', vi.fn((fn: (ts: number) => void) => { cb = fn; return 1; }));
    vi.stubGlobal('cancelAnimationFrame', vi.fn());
  });
  afterEach(() => {
    modulationStore.reset();
    vi.unstubAllGlobals();
  });

  /** Drive the rAF loop to `untilMs`, one frame at a time. */
  async function frames(setNow: (t: number) => void, from: number, untilMs: number) {
    for (let t = from; t <= untilMs + 1e-9; t += FRAME) {
      setNow(t);
      const run = cb;
      cb = null;
      run?.(t);
      for (let i = 0; i < 30; i++) await Promise.resolve();
    }
  }

  function seedGrid(grid: BeatGrid | null, anchor: BeatClockAnchor | null) {
    modulationStore.setFileGrid(grid);
    modulationStore.setClockSource('file');
    modulationStore.syncBeatClock(anchor);
  }

  it('starts on the downbeat of the modulation store clock (within a frame), not on the first frame', async () => {
    const { dj, applied, setNow } = build();
    seedGrid(makeGrid(120), anchorAt(0.5)); // 2 s bars → downbeat at media 2 = rAF 1500
    expect(await dj.startAutoTransition({
      source: 'grid', durationMs: 999, grid: { everyBars: 1, phrase: false, durationBeats: 4 },
    })).toBe(true);
    await frames(setNow, 0, 2200);
    expect(applied.length).toBeGreaterThan(5);
    expect(Math.abs(applied[0]! - 1500)).toBeLessThanOrEqual(FRAME + 1e-6);
    expect(dj.getGridStatus()).toMatchObject({ mode: 'grid', reason: null, paused: false });
    expect(audio.connect).not.toHaveBeenCalled();
    dj.stopAutoTransition();
    expect(dj.getGridStatus()).toBeNull();
  });

  it('phrase mode waits for bar % N == 0', async () => {
    const { dj, applied, setNow } = build();
    seedGrid(makeGrid(120), anchorAt(0.5));
    await dj.startAutoTransition({ source: 'grid', durationMs: 1, grid: { everyBars: 4, phrase: true, durationBeats: 1 } });
    await frames(setNow, 0, 7000);
    expect(applied.length).toBe(0); // bar 4 = media 8 = rAF 7500
    await frames(setNow, 7010, 7700);
    expect(applied.length).toBeGreaterThan(0);
    expect(Math.abs(applied[0]! - 7500)).toBeLessThanOrEqual(FRAME + 1e-6);
    dj.stopAutoTransition();
  });

  it('follows the store live: a pause freezes it, a new grid (×2) moves the next boundary', async () => {
    const { dj, applied, setNow } = build();
    seedGrid(makeGrid(120), anchorAt(0.5, { playing: false })); // paused at 0.5
    await dj.startAutoTransition({ source: 'grid', durationMs: 1, grid: { everyBars: 1, phrase: false, durationBeats: 1 } });
    await frames(setNow, 0, 5000);
    expect(applied).toHaveLength(0);
    expect(dj.getGridStatus()?.paused).toBe(true);
    modulationStore.syncBeatClock(anchorAt(0.5, { wallMs: origin() + 5000 })); // plays from rAF 5000
    await frames(setNow, 5000 + FRAME, 6700);
    expect(applied.length).toBeGreaterThan(0);
    expect(Math.abs(applied[0]! - 6500)).toBeLessThanOrEqual(FRAME + 1e-6);
    dj.stopAutoTransition();
  });

  it('no grid → timer fallback, no audio connection, and the status says so', async () => {
    const { dj, applied, setNow } = build();
    seedGrid(null, null);
    await dj.startAutoTransition({ source: 'grid', durationMs: 500, intervalMs: 500, grid: { everyBars: 4, phrase: false, durationBeats: 2 } });
    await frames(setNow, 0, 1200);
    expect(applied.length).toBeGreaterThan(0);
    expect(dj.getGridStatus()).toMatchObject({ mode: 'fallback-timer', reason: 'no-grid' });
    expect(audio.connect).not.toHaveBeenCalled();
    dj.stopAutoTransition();
  });

  it('low confidence → fallback with its reason', async () => {
    const { dj, setNow } = build();
    seedGrid(makeGrid(120, { confidence: LOW_CONFIDENCE - 0.05 }), anchorAt(0));
    await dj.startAutoTransition({ source: 'grid', durationMs: 500, intervalMs: 100_000 });
    await frames(setNow, 0, 100);
    expect(dj.getGridStatus()).toMatchObject({ mode: 'fallback-timer', reason: 'low-confidence' });
    dj.stopAutoTransition();
  });

  it("gridFallback 'beat' connects the onset detector; the default does not", async () => {
    const { dj, setNow } = build();
    seedGrid(null, null);
    await dj.startAutoTransition({ source: 'grid', durationMs: 500, gridFallback: 'beat', beatInput: 'mic' });
    expect(audio.connect).toHaveBeenCalledTimes(1);
    expect(audio.connect).toHaveBeenCalledWith(['mic']);
    expect(beats.started).toBe(1);
    await frames(setNow, 0, 50);
    expect(dj.getGridStatus()).toMatchObject({ mode: 'fallback-beat', reason: 'no-grid' });
    dj.stopAutoTransition();
    expect(audio.close).toHaveBeenCalled();
  });

  it('onsets can come from shader sound instead of the microphone', async () => {
    const { dj } = build();
    await dj.startAutoTransition({ source: 'beat', durationMs: 500, beatInput: 'shader' });
    expect(audio.connect.mock.calls).toEqual([[['shader']]]);
    expect(beats.started).toBe(1);
    dj.stopAutoTransition();
    expect(audio.close).toHaveBeenCalled();
  });

  it('timer and beat runs still report no grid status', async () => {
    const { dj } = build();
    await dj.startAutoTransition({ source: 'timer', intervalMs: 5000, durationMs: 500 });
    expect(dj.getGridStatus()).toBeNull();
    dj.stopAutoTransition();
  });
});
