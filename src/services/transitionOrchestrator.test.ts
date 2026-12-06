import { easeInOutSine } from '../utils/transitionMath';
import { LOW_CONFIDENCE, type BeatGrid } from '../modulation/beatGrid';
import { gridAvailability, type GridClockSample, type GridQuantizeSettings } from './gridQuantize';
import { TransitionOrchestrator, TransitionSchemaSlot, type TransitionTickResult } from './transitionOrchestrator';

const schemaA: TransitionSchemaSlot[] = [{ params: { a: { min: 0, max: 1, step: 0.1 } } }];
const schemaB: TransitionSchemaSlot[] = [{ params: { b: { min: 0, max: 1, step: 0.1 } } }];

describe('TransitionOrchestrator', () => {
  test('tab-throttle jump advances by elapsed dt without overshoot', async () => {
    const orchestrator = new TransitionOrchestrator({ source: 'timer', intervalMs: 5000, durationMs: 5000 });
    orchestrator.start({
      params: [{ a: 0 }],
      schema: schemaA,
      shaderSignature: 'a',
      now: 0,
    });

    await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'a' });
    const result = await orchestrator.update(3000);

    expect(result).not.toBeNull();
    expect(result!.progress).toBeCloseTo(0.6, 5);
    expect(result!.params[0]!.a).toBeLessThanOrEqual(1);
  });

  test('schema change mid-transition rebases safely with no NaN', async () => {
    const orchestrator = new TransitionOrchestrator({ source: 'timer', intervalMs: 1000, durationMs: 1000 });
    orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'stack-a', now: 0 });

    await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'stack-a' });
    const at40 = await orchestrator.update(400);
    expect(at40).not.toBeNull();

    const rebasedStart = at40!.params[0]!.a;
    expect(rebasedStart).toBeDefined();
    orchestrator.setBaseline({
      params: [{ b: rebasedStart! }],
      schema: schemaB,
      shaderSignature: 'stack-b',
    });

    await orchestrator.trigger({ params: [{ b: 0.9 }], schema: schemaB, shaderSignature: 'stack-b' });
    const rebased = await orchestrator.update(800);

    expect(rebased).not.toBeNull();
    expect(Number.isNaN(rebased!.params[0]!.b)).toBe(false);
    expect(rebased!.params[0]!.a).toBeUndefined();
  });

  test('rapid toggle on/off/on keeps exactly one active orchestrator lifecycle', async () => {
    const orchestrator = new TransitionOrchestrator({ source: 'timer', intervalMs: 1, durationMs: 1000 });
    orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'a', now: 0 });
    orchestrator.stop();
    orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'a', now: 0 });

    await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'a' });

    let previous = 0;
    for (let i = 1; i <= 100; i++) {
      const tick = await orchestrator.update(i * 10);
      if (!tick) continue;
      const a = tick.params[0]!.a;
      expect(a).toBeGreaterThanOrEqual(previous);
      previous = a!;
    }
    expect(orchestrator.getState()).not.toBe('IDLE');
  });

  test('fp range and step boundary stay in range and settle on grid', async () => {
    const orchestrator = new TransitionOrchestrator({ source: 'timer', intervalMs: 1, durationMs: 1000 });
    orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'a', now: 0 });
    await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'a' });

    let final = 0;
    for (let i = 1; i <= 1000; i++) {
      const tick = await orchestrator.update(i);
      if (!tick) continue;
      const value = tick.params[0]!.a;
      expect(value).toBeGreaterThanOrEqual(0);
      expect(value).toBeLessThanOrEqual(1);
      final = value!;
    }
    expect(final).toBe(1);
  });

  describe('picture hold', () => {
    const start = (durationMs: number) => {
      const orchestrator = new TransitionOrchestrator({ source: 'timer', intervalMs: 1_000_000, durationMs });
      orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'stack-a', now: 0 });
      return orchestrator;
    };
    const runTicks = async (orchestrator: TransitionOrchestrator, untilMs: number, stepMs = 100) => {
      const ticks = [];
      for (let t = stepMs; t <= untilMs; t += stepMs) {
        const tick = await orchestrator.update(t);
        if (tick) ticks.push(tick);
      }
      return ticks;
    };

    test('param-only ticks never request a hold and never mix', async () => {
      const orchestrator = start(1000);
      expect(orchestrator.requestHold('stack-a')).toBeNull();
      await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'stack-a' });

      const ticks = await runTicks(orchestrator, 1200);
      expect(ticks.length).toBeGreaterThan(5);
      expect(ticks.every((t) => t.hold === null)).toBe(true);
      expect(ticks.every((t) => t.mix === 0)).toBe(true);
      // The sliders still ease in between.
      const middle = ticks.find((t) => t.progress > 0.4 && t.progress < 0.6)!;
      expect(middle.params[0]!.a).toBeGreaterThan(0);
      expect(middle.params[0]!.a).toBeLessThan(1);
    });

    test('a transition without a signature is param-only too', async () => {
      const orchestrator = start(1000);
      await orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA });
      const ticks = await runTicks(orchestrator, 1200);
      expect(ticks.every((t) => t.hold === null && t.mix === 0)).toBe(true);
    });

    test('a shader-signature change requests exactly one hold, on its first tick', async () => {
      const orchestrator = start(1000);
      expect(orchestrator.requestHold('stack-b')).toEqual({ durationMs: 1000 });
      await orchestrator.trigger({ params: [{ b: 0.8 }], schema: schemaB, shaderSignature: 'stack-b' });

      const ticks = await runTicks(orchestrator, 1200);
      const holds = ticks.filter((t) => t.hold !== null);
      expect(holds).toHaveLength(1);
      expect(holds[0]).toBe(ticks[0]);
      expect(holds[0]!.hold).toEqual({ durationMs: 1000 });
    });

    test('the dissolve carries the cue: mix follows the eased progress, params jump to the target', async () => {
      const orchestrator = start(1000);
      await orchestrator.trigger({ params: [{ b: 0.8 }], schema: schemaB, shaderSignature: 'stack-b' });

      const ticks = await runTicks(orchestrator, 1200);
      const live = ticks.filter((t) => !t.settled);
      for (const tick of live) {
        expect(tick.mix).toBeCloseTo(1 - easeInOutSine(tick.progress), 12);
        // Param maps of two stacks are never lerped.
        expect(tick.params[0]!.b).toBeCloseTo(0.8, 12);
        expect(tick.params[0]!.a).toBeUndefined();
      }
      const mixes = live.map((t) => t.mix);
      expect([...mixes].sort((x, y) => y - x)).toEqual(mixes);
      expect(mixes[0]).toBeGreaterThan(0.9);
      const last = ticks[ticks.length - 1]!;
      expect(last.settled).toBe(true);
      expect(last.mix).toBe(0);
    });

    test('a hard cut (duration 0) and a signature-less target never hold', async () => {
      const orchestrator = start(0);
      expect(orchestrator.requestHold('stack-b')).toBeNull();
      await orchestrator.trigger({ params: [{ b: 0.8 }], schema: schemaB, shaderSignature: 'stack-b' });
      const ticks = await runTicks(orchestrator, 50, 10);
      expect(ticks.every((t) => t.hold === null && t.mix === 0)).toBe(true);
    });

    test('the next transition after a dissolve is param-only again', async () => {
      const orchestrator = start(500);
      await orchestrator.trigger({ params: [{ b: 0.8 }], schema: schemaB, shaderSignature: 'stack-b' });
      const first = await runTicks(orchestrator, 700);
      expect(first.some((t) => t.hold !== null)).toBe(true);

      await orchestrator.trigger({ params: [{ b: 0.2 }], schema: schemaB, shaderSignature: 'stack-b' });
      const second = await runTicks(orchestrator, 1500);
      expect(second.length).toBeGreaterThan(0);
      expect(second.every((t) => t.hold === null && t.mix === 0)).toBe(true);
    });

    test('a baseline reset drops a hold that was not delivered yet', async () => {
      const orchestrator = start(1000);
      await orchestrator.trigger({ params: [{ b: 0.8 }], schema: schemaB, shaderSignature: 'stack-b' });
      orchestrator.setBaseline({ params: [{ b: 0.5 }], schema: schemaB, shaderSignature: 'stack-b' });
      const ticks = await runTicks(orchestrator, 200);
      expect(ticks.every((t) => t.hold === null)).toBe(true);
    });
  });
});



describe('grid source (quantised starts)', () => {
  const FRAME = 1000 / 60;
  const makeGrid = (bpm: number, firstBeatSec = 0, extra: Partial<BeatGrid> = {}): BeatGrid => ({
    version: 1, bpm, firstBeatSec, barStride: 4, phaseOffsetBeats: 0, confidence: 0.9, source: 'auto', ...extra,
  });

  /** A media clock as the page keeps it: an anchor plus rate, driven by the test's wall `now`. */
  class FakeMedia {
    grid: BeatGrid | null;
    playing = true;
    rate = 1;
    live = true;
    durationSec: number | undefined;
    private anchorWall = 0;
    private anchorMedia: number;
    constructor(grid: BeatGrid | null, startMedia = 0) {
      this.grid = grid;
      this.anchorMedia = startMedia;
    }
    mediaAt(now: number): number {
      const t = this.anchorMedia + (this.playing ? ((now - this.anchorWall) / 1000) * this.rate : 0);
      return this.durationSec ? ((t % this.durationSec) + this.durationSec) % this.durationSec : t;
    }
    reanchor(now: number, patch: () => void, mediaSec?: number) {
      this.anchorMedia = mediaSec ?? this.mediaAt(now);
      this.anchorWall = now;
      patch();
    }
    seek(now: number, mediaSec: number) { this.reanchor(now, () => undefined, mediaSec); }
    pause(now: number) { this.reanchor(now, () => { this.playing = false; }); }
    play(now: number) { this.reanchor(now, () => { this.playing = true; }); }
    sample = (now: number): GridClockSample => ({
      grid: this.grid,
      mediaSec: this.mediaAt(now),
      playbackRate: this.rate,
      playing: this.playing,
      availability: gridAvailability({ grid: this.grid, live: this.live, hasAnchor: true }),
    });
  }

  interface Fire { now: number; media: number }
  const setup = (
    media: FakeMedia,
    settings: Partial<GridQuantizeSettings> = {},
    extra: Partial<ConstructorParameters<typeof TransitionOrchestrator>[0]> = {},
  ) => {
    const orchestrator = new TransitionOrchestrator({
      source: 'grid',
      durationMs: 1000,
      intervalMs: 5000,
      grid: { everyBars: 1, phrase: false, durationBeats: 4, ...settings },
      ...extra,
    });
    let now = 0;
    const fires: Fire[] = [];
    orchestrator.setGridClock(media.sample);
    orchestrator.setTargetFactory(async () => {
      fires.push({ now, media: media.mediaAt(now) });
      return { params: [{ a: fires.length % 2 }], schema: schemaA, shaderSignature: 'a' };
    });
    orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'a', now: 0 });
    const ticks: Array<{ now: number; tick: TransitionTickResult | null }> = [];
    const run = async (untilMs: number, step = FRAME) => {
      while (now + step <= untilMs + 1e-9) {
        now += step;
        ticks.push({ now, tick: await orchestrator.update(now) });
      }
    };
    return { orchestrator, fires, ticks, run, at: () => now, jump: (to: number) => { now = to; } };
  };

  /** Wall time of the downbeat that media time `mediaSec` is, on a media clock without seeks. */
  const wallOf = (mediaSec: number, startMedia = 0, rate = 1) => ((mediaSec - startMedia) * 1000) / rate;

  test('starts only on downbeats, within one frame of the boundary, at 90 / 128 / 174 BPM', async () => {
    for (const bpm of [90, 128, 174]) {
      const bar = (60 / bpm) * 4;
      const media = new FakeMedia(makeGrid(bpm, 0.31), 0.9);
      const { fires, run } = setup(media, { everyBars: 1, durationBeats: 1 });
      await run(bar * 1000 * 6);
      expect(fires.length).toBeGreaterThanOrEqual(4);
      for (const f of fires) {
        const barsSinceFirst = (f.media - 0.31) / bar;
        const nearest = Math.round(barsSinceFirst);
        const boundaryWall = wallOf(0.31 + nearest * bar, 0.9);
        expect(Math.abs(f.now - boundaryWall)).toBeLessThanOrEqual(FRAME + 1e-6);
      }
    }
  });

  test('the fade is timed from the downbeat, not from the frame that noticed it', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5); // downbeats every 2 s of media = wall 1500, 3500…
    const { fires, ticks, run } = setup(media, { everyBars: 1, durationBeats: 4 }); // 2000 ms fade
    await run(1800);
    expect(fires).toHaveLength(1);
    const boundaryWall = 1500;
    for (const { now, tick } of ticks) {
      if (!tick || now < boundaryWall + 30) continue;
      // progress counts from the boundary exactly (frames are not aligned to it).
      expect(tick.progress).toBeCloseTo((now - boundaryWall) / 2000, 9);
    }
    // The first tick of the fade carries the hold-less params and is at most a frame from it.
    const first = ticks.find(({ tick }) => tick !== null)!;
    expect(Math.abs(first.now - boundaryWall)).toBeLessThanOrEqual(FRAME + 1e-6);
  });

  test('a hold request starts on the boundary tick and lasts the beat duration', async () => {
    const media = new FakeMedia(makeGrid(128), 0);
    const { orchestrator, run, ticks } = setup(media, { everyBars: 1, durationBeats: 8 });
    orchestrator.setTargetFactory(async () => ({ params: [{ b: 0.4 }], schema: schemaB, shaderSignature: 'stack-b' }));
    await run(2500);
    const holds = ticks.filter(({ tick }) => tick?.hold);
    expect(holds).toHaveLength(1);
    expect(holds[0]!.tick!.hold!.durationMs).toBeCloseTo(3750, 6); // 8 beats @128 BPM
    expect(Math.abs(holds[0]!.now - 1875)).toBeLessThanOrEqual(FRAME + 1e-6); // bar 1 = 1.875 s
    expect(holds[0]!.tick!.mix).toBeGreaterThan(0.95);
  });

  test('duration is in beats: tempo and playback rate set the milliseconds', async () => {
    const run1 = async (rate: number) => {
      const media = new FakeMedia(makeGrid(120), 1.9);
      media.rate = rate;
      const s = setup(media, { everyBars: 1, durationBeats: 4 });
      await s.run(7000);
      const settled = s.ticks.find(({ tick }) => tick?.settled)!;
      const startWall = wallOf(2, 1.9, rate);
      return settled.now - startWall;
    };
    expect(await run1(1)).toBeGreaterThanOrEqual(2000);
    expect(await run1(1)).toBeLessThan(2000 + FRAME + 1);
    expect(await run1(0.5)).toBeGreaterThanOrEqual(4000);
    expect(await run1(0.5)).toBeLessThan(4000 + FRAME + 1);
  });

  test('every N bars counts from the last start (relative)', async () => {
    const media = new FakeMedia(makeGrid(120), 0.2); // 2 s bars
    const { fires, run } = setup(media, { everyBars: 4, durationBeats: 4 });
    await run(40_000);
    const bars = fires.map((f) => Math.round(f.media / 2));
    // First downbeat after start, then every 4 bars.
    expect(bars.slice(0, 4)).toEqual([1, 5, 9, 13]);
  });

  test('phrase: only bars whose index % N == 0', async () => {
    const media = new FakeMedia(makeGrid(120), 0.2);
    const { fires, run } = setup(media, { everyBars: 4, phrase: true, durationBeats: 4 });
    await run(40_000);
    const bars = fires.map((f) => Math.round(f.media / 2));
    expect(bars.slice(0, 4)).toEqual([4, 8, 12, 16]);
    expect(bars.every((b) => b % 4 === 0)).toBe(true);
  });

  test('a fade as long as the interval chains: the next downbeat at the fade end still fires', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5);
    const { fires, run } = setup(media, { everyBars: 1, durationBeats: 4 });
    await run(12_000);
    const bars = fires.map((f) => Math.round(f.media / 2));
    expect(bars).toEqual([1, 2, 3, 4, 5, 6]); // media 0.5 → 12.5 s: downbeats at 2, 4 … 12 s
  });

  test('never fires twice for one boundary, even with zero-length fades and repeated ticks', async () => {
    const media = new FakeMedia(makeGrid(120), 0);
    const s = setup(media, { everyBars: 1, durationBeats: 0 }, { durationMs: 0 });
    for (let i = 0; i < 400; i++) {
      s.jump(s.at() + FRAME);
      await s.orchestrator.update(s.at());
      await s.orchestrator.update(s.at()); // same timestamp again
    }
    const bars = s.fires.map((f) => Math.round(f.media / 2));
    expect(new Set(bars).size).toBe(bars.length);
    expect(bars).toEqual([...bars].sort((a, b) => a - b));
    expect(bars.length).toBeGreaterThanOrEqual(3);
  });

  test('pause: nothing fires while paused; resuming picks the next downbeat, not a missed one', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5);
    const s = setup(media, { everyBars: 1, durationBeats: 1 });
    await s.run(1000);
    media.pause(s.at());
    expect(media.mediaAt(s.at())).toBeCloseTo(1.5, 6);
    await s.run(20_000);
    expect(s.fires).toHaveLength(0);
    expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'grid', paused: true });
    media.play(s.at()); // resumes at media 1.5, next downbeat at 2.0 → 500 ms
    await s.run(s.at() + 800);
    expect(s.fires).toHaveLength(1);
    expect(Math.abs(s.fires[0]!.media - 2)).toBeLessThanOrEqual(0.02);
    expect(s.orchestrator.getGridStatus().paused).toBe(false);
  });

  test('seek back re-arms the boundary: it fires again, once per pass', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5);
    const s = setup(media, { everyBars: 1, durationBeats: 1 }); // 500 ms fades
    await s.run(1800); // fires at media 2 (wall 1500)
    expect(s.fires).toHaveLength(1);
    media.seek(s.at(), 0.5); // back to before bar 1
    await s.run(s.at() + 1800);
    expect(s.fires).toHaveLength(2);
    expect(Math.abs(s.fires[1]!.media - 2)).toBeLessThanOrEqual(0.02);
  });

  test('seek forward never fires for the boundaries jumped over', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5);
    const s = setup(media, { everyBars: 1, durationBeats: 1 });
    await s.run(1000);
    media.seek(s.at(), 41.3); // 20 downbeats later, mid-bar
    await s.run(s.at() + 500);
    expect(s.fires).toHaveLength(0);
    await s.run(s.at() + 1300); // the next downbeat is at media 42
    expect(s.fires).toHaveLength(1);
    expect(Math.abs(s.fires[0]!.media - 42)).toBeLessThanOrEqual(0.02);
  });

  test('a loop wrap re-arms every pass (8-bar loop, phrase of 4)', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5); // 16 s loop = 8 bars
    media.durationSec = 16;
    const s = setup(media, { everyBars: 4, phrase: true, durationBeats: 1 });
    await s.run(40_000);
    // Media wraps every 16 s. Per pass: bar 4, then the loop-end downbeat (bar 8, fired a frame
    // early by the lookahead). The wrap is a jump: it is never fired for, so bar 0 of the next
    // pass is not a second start, and the next pass fires bar 4 again.
    expect(s.fires.map((f) => Math.round(f.media / 2))).toEqual([4, 8, 4, 8, 4]);
    const passes = s.fires.map((f) => Math.floor((0.5 + f.now / 1000) / 16));
    expect(passes).toEqual([0, 0, 1, 1, 2]);
  });

  test('a loop wrap that lands on a boundary does not double fire it', async () => {
    const media = new FakeMedia(makeGrid(120, 0), 15.5); // wraps to exactly bar 0 at wall 500
    media.durationSec = 16;
    const s = setup(media, { everyBars: 1, durationBeats: 1 });
    await s.run(4500);
    const absBars = s.fires.map((f) => Math.round((15.5 + f.now / 1000) / 2));
    expect(new Set(absBars).size).toBe(absBars.length);
  });

  test('half / double tempo (grid edited live) moves the very next boundary', async () => {
    const media = new FakeMedia(makeGrid(120), 0.1);
    const s = setup(media, { everyBars: 1, durationBeats: 1 });
    await s.run(100);
    media.grid = makeGrid(240, 0); // ×2: bars are 1 s
    await s.run(1200);
    expect(s.fires).toHaveLength(1);
    expect(Math.abs(s.fires[0]!.media - 1)).toBeLessThanOrEqual(0.02);
  });

  test('a throttled tab (one tick across a boundary) fires once, with the fade already under way', async () => {
    const media = new FakeMedia(makeGrid(120), 0);
    const s = setup(media, { everyBars: 1, durationBeats: 4 });
    await s.run(1000);
    s.jump(3000); // boundary at wall 2000 fell inside the gap
    const tick = await s.orchestrator.update(3000);
    expect(s.fires).toHaveLength(1);
    expect(tick!.progress).toBeCloseTo((3000 - 2000) / 2000, 9);
  });

  test('a manual trigger is immediate and does not quantise', async () => {
    const media = new FakeMedia(makeGrid(120), 0.5);
    const s = setup(media, { everyBars: 4, durationBeats: 1 });
    await s.run(300);
    await s.orchestrator.trigger({ params: [{ a: 1 }], schema: schemaA, shaderSignature: 'a' });
    const tick = await s.orchestrator.update(s.at() + FRAME);
    expect(tick).not.toBeNull();
    expect(s.orchestrator.getState()).toBe('TRANSITIONING');
  });

  describe('fallback', () => {
    test('no grid → timer behaviour, status says why', async () => {
      const media = new FakeMedia(null);
      const s = setup(media, {}, { intervalMs: 1000, gridFallback: 'timer' });
      await s.run(3500);
      expect(s.fires.length).toBeGreaterThanOrEqual(2);
      expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'fallback-timer', reason: 'no-grid' });
    });

    test('low confidence → falls back and says so; recovering switches back to quantised starts', async () => {
      const media = new FakeMedia(makeGrid(120, 0, { confidence: LOW_CONFIDENCE - 0.1 }), 0);
      const s = setup(media, { everyBars: 1, durationBeats: 1 }, { intervalMs: 100_000, gridFallback: 'timer' });
      await s.run(5000);
      expect(s.fires).toHaveLength(0); // the timer is far off; the grid is ignored
      expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'fallback-timer', reason: 'low-confidence' });
      media.grid = makeGrid(120, 0, { confidence: 0.8 });
      await s.run(s.at() + 3000);
      expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'grid', reason: null });
      expect(s.fires.length).toBeGreaterThanOrEqual(1);
      for (const f of s.fires) expect(Math.abs(f.media / 2 - Math.round(f.media / 2))).toBeLessThan(0.02);
    });

    test('grid not on the playing media (no live clock) falls back too', async () => {
      const media = new FakeMedia(makeGrid(120));
      media.live = false;
      const s = setup(media, {}, { intervalMs: 100_000 });
      await s.run(500);
      expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'fallback-timer', reason: 'no-clock' });
    });

    test('fallback to beat fires on onsets and ignores them while the grid drives', async () => {
      const media = new FakeMedia(null);
      const s = setup(media, {}, { gridFallback: 'beat' });
      await s.run(200);
      s.orchestrator.enqueueBeat(s.at() + 1);
      await s.run(s.at() + 100);
      expect(s.fires).toHaveLength(1);
      expect(s.orchestrator.getGridStatus()).toMatchObject({ mode: 'fallback-beat', reason: 'no-grid' });

      const media2 = new FakeMedia(makeGrid(120), 0.2);
      const s2 = setup(media2, { everyBars: 8, durationBeats: 1 }, { gridFallback: 'beat' });
      for (let t = FRAME; t < 1500; t += FRAME) { s2.orchestrator.enqueueBeat(t); }
      await s2.run(1500); // an onset every frame, but the next bar-8 start is far away
      expect(s2.fires.length).toBeLessThanOrEqual(1);
    });

    test('a missing clock function behaves like no grid', async () => {
      const orchestrator = new TransitionOrchestrator({ source: 'grid', durationMs: 100, intervalMs: 50, gridFallback: 'timer' });
      let made = 0;
      orchestrator.setTargetFactory(async () => { made++; return { params: [{ a: 1 }], schema: schemaA, shaderSignature: 'a' }; });
      orchestrator.start({ params: [{ a: 0 }], schema: schemaA, shaderSignature: 'a', now: 0 });
      for (let t = 10; t <= 400; t += 10) await orchestrator.update(t);
      expect(made).toBeGreaterThan(0);
      expect(orchestrator.getGridStatus().reason).toBe('no-grid');
    });

    test('non-grid sources report mode off and are unchanged', async () => {
      const o = new TransitionOrchestrator({ source: 'timer', intervalMs: 100, durationMs: 50 });
      expect(o.getGridStatus()).toEqual({ mode: 'off', reason: null, paused: false, lastBar: null });
    });
  });
});
