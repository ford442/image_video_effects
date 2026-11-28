import { beforeEach, describe, expect, it } from 'vitest';
import {
  beatGridErrors,
  doubleGrid,
  getBeatPosition,
  halveGrid,
  mediaTimeAt,
  nudgeGrid,
  posMod,
  resolveBeatClock,
  sameFile,
  toBeatGrid,
  type BeatClockAnchor,
  type BeatGrid,
} from './beatGrid';
import { ModulationRuntime } from './runtime';
import { modulationStore } from './store';
import { mulberry32 } from '../services/beatGrid/synthFixtures';
import type { ModSource, ResolvedRoute } from './types';

const staticGrid = (over: Partial<BeatGrid> = {}): BeatGrid => ({
  version: 1, bpm: 120, firstBeatSec: 1, barStride: 4, phaseOffsetBeats: 0, confidence: 0.9, source: 'manual', ...over,
});
/** A tracked grid that speeds up slightly (so interpolation matters). */
const trackedGrid = (over: Partial<BeatGrid> = {}): BeatGrid => {
  const beatsSec: number[] = [];
  let t = 0.5;
  for (let i = 0; i < 200; i++) { beatsSec.push(Math.round(t * 1000) / 1000); t += 0.5 - i * 0.0005; }
  return staticGrid({ bpm: 125, firstBeatSec: 0.5, beatsSec, source: 'auto', ...over });
};

describe('getBeatPosition', () => {
  it('static grid: beats since firstBeatSec at bpm', () => {
    const g = staticGrid();
    expect(getBeatPosition(1, g).continuousBeat).toBe(0);
    expect(getBeatPosition(2.25, g).continuousBeat).toBeCloseTo(2.5, 12);
    expect(getBeatPosition(2.25, g).phase01).toBeCloseTo(0.5, 12);
    expect(getBeatPosition(2.25, g).instantBpm).toBe(120);
  });

  it('phase is in [0, 1) before firstBeatSec (positive modulo)', () => {
    for (const g of [staticGrid(), trackedGrid()]) {
      for (let t = -3; t < g.firstBeatSec; t += 0.0137) {
        const p = getBeatPosition(t, g);
        expect(p.continuousBeat).toBeLessThan(0.0000001);
        expect(p.phase01).toBeGreaterThanOrEqual(0);
        expect(p.phase01).toBeLessThan(1);
      }
    }
    expect(posMod(-1e-18, 1)).toBeLessThan(1);
  });

  it('tracked grid: integer on every beat, interpolated between, extrapolated past the ends', () => {
    const g = trackedGrid();
    const b = g.beatsSec as number[];
    b.forEach((t, i) => expect(getBeatPosition(t, g).continuousBeat).toBeCloseTo(i, 9));
    const mid = ((b[10] as number) + (b[11] as number)) / 2;
    expect(getBeatPosition(mid, g).continuousBeat).toBeCloseTo(10.5, 9);
    expect(getBeatPosition(mid, g).instantBpm).toBeCloseTo(60 / ((b[11] as number) - (b[10] as number)), 6);
    const last = b[b.length - 1] as number;
    expect(getBeatPosition(last + 60 / 125, g).continuousBeat).toBeCloseTo(b.length, 9);
    expect(getBeatPosition(0.5 - 60 / 125, g).continuousBeat).toBeCloseTo(-1, 9);
  });

  it('beat 0 is firstBeatSec even when tracked beats start earlier', () => {
    const g = trackedGrid();
    const b = g.beatsSec as number[];
    expect(getBeatPosition(b[4] as number, { ...g, firstBeatSec: b[4] as number }).continuousBeat).toBeCloseTo(0, 9);
  });

  it('never returns NaN', () => {
    for (const t of [NaN, Infinity, -Infinity]) {
      const p = getBeatPosition(t, staticGrid({ bpm: NaN }));
      expect(Number.isFinite(p.continuousBeat) && Number.isFinite(p.phase01) && Number.isFinite(p.instantBpm)).toBe(true);
    }
  });
});

describe('media clock (mediaTimeAt)', () => {
  const a = (over: Partial<BeatClockAnchor> = {}): BeatClockAnchor => ({ mediaTimeSec: 10, wallMs: 1000, playbackRate: 1, playing: true, ...over });

  it('extrapolates while playing, at the playback rate', () => {
    expect(mediaTimeAt(a(), 1500)).toBeCloseTo(10.5, 12);
    expect(mediaTimeAt(a({ playbackRate: 2 }), 1500)).toBeCloseTo(11, 12);
  });

  it('is frozen while paused', () => {
    const g = trackedGrid();
    const paused = a({ playing: false });
    const first = getBeatPosition(mediaTimeAt(paused, 1000), g).phase01;
    for (let w = 1000; w < 60_000; w += 777) expect(Math.abs(getBeatPosition(mediaTimeAt(paused, w), g).phase01 - first)).toBeLessThan(1e-12);
  });

  it('is exact on the first tick after a seek', () => {
    const g = trackedGrid();
    const seekTo = 37.123;
    expect(getBeatPosition(mediaTimeAt(a({ mediaTimeSec: seekTo, wallMs: 5000 }), 5000), g).continuousBeat)
      .toBe(getBeatPosition(seekTo, g).continuousBeat);
  });

  it('wraps at the duration when looping, with no NaN or out-of-range phase', () => {
    const g = trackedGrid();
    const loop = a({ mediaTimeSec: 0, wallMs: 0, durationSec: 12.5, loop: true });
    for (let w = 0; w < 40_000; w += 3.7) {
      const t = mediaTimeAt(loop, w);
      expect(t).toBeGreaterThanOrEqual(0);
      expect(t).toBeLessThan(12.5);
      const p = getBeatPosition(t, g);
      expect(Number.isFinite(p.continuousBeat)).toBe(true);
      expect(p.phase01 >= 0 && p.phase01 < 1).toBe(true);
    }
    expect(mediaTimeAt(a({ durationSec: 10.2 }), 99_000)).toBe(10.2);
  });
});

describe('grid edits and validation', () => {
  it('×2 inserts midpoints, ÷2 keeps every other beat from the downbeat', () => {
    const g = trackedGrid();
    const d = doubleGrid(g);
    expect(d.bpm).toBe(250);
    expect(d.beatsSec?.length).toBe(2 * (g.beatsSec?.length ?? 0) - 1);
    const h = halveGrid(g);
    expect(h.bpm).toBe(62.5);
    expect(h.beatsSec?.[0]).toBe(g.firstBeatSec);
    expect(halveGrid(doubleGrid(g)).beatsSec).toEqual(g.beatsSec);
  });

  it('nudge clamps to ±0.5 and never touches the analysis data', () => {
    const g = trackedGrid();
    expect(nudgeGrid(g, 0.75).phaseOffsetBeats).toBe(0.5);
    expect(nudgeGrid(g, -2).phaseOffsetBeats).toBe(-0.5);
    expect(nudgeGrid(g, 0.05).beatsSec).toBe(g.beatsSec);
  });

  it('beatGridErrors / toBeatGrid', () => {
    expect(beatGridErrors(trackedGrid({ fileIdentity: { name: 'a.mp3', size: 1, durationSec: 2 } }))).toEqual([]);
    expect(beatGridErrors({ ...staticGrid(), beatsSec: [1, 0.5] })).toContain('beatGrid.beatsSec must be ascending');
    expect(beatGridErrors({ ...staticGrid(), phaseOffsetBeats: 0.7 }).length).toBe(1);
    expect(beatGridErrors({ ...staticGrid(), extra: 1 })).toContain('beatGrid.extra is not allowed');
    const g = trackedGrid();
    expect(toBeatGrid({ ...g, junk: 1 } as BeatGrid)).toEqual(g);
  });

  it('sameFile', () => {
    const f = { name: 'x.wav', size: 10, durationSec: 30 };
    expect(sameFile(f, { ...f, durationSec: 30.2 })).toBe(true);
    expect(sameFile(f, { ...f, size: 11 })).toBe(false);
    expect(sameFile(f, undefined)).toBe(false);
  });
});

describe('clock-source arbitration (deterministic, file playing > manual)', () => {
  const g = staticGrid();
  it.each([
    ['manual', g, true, null, false, 'manual'],
    ['auto', null, true, null, false, 'manual'],
    ['auto', g, false, g, false, 'manual'],
    ['auto', g, true, g, true, 'file'],
    ['file', g, false, g, true, 'file'],
    ['file', null, true, null, false, 'manual'],
  ] as const)('%s, grid=%o, fileIsSource=%s', (mode, fileGrid, fileIsSource, grid, live, active) => {
    expect(resolveBeatClock({ mode, fileGrid, fileIsSource })).toEqual({ grid, live, active });
  });
});

// ---- the bus --------------------------------------------------------------------------

const route = (source: ModSource, i: number): ResolvedRoute => ({
  id: `r${i}`, source, target: { slot: i, param: 'p1' }, depth: 1, offset: 0, curve: 'linear', min: 0, max: 1,
});
const SOURCES: ModSource[] = [
  { kind: 'lfo', shape: 'sine', unit: 'beats', rate: 1 },
  { kind: 'lfo', shape: 'saw', unit: 'beats', rate: 4, phase: 0.1 },
  { kind: 'lfo', shape: 'sine', unit: 'hz', rate: 0.7 },
  { kind: 'sequencer', steps: Array.from({ length: 16 }, (_, i) => i / 15), stepBeats: 0.25 },
  { kind: 'adsr', attack: 0.05, decay: 0.1, sustain: 0.6, release: 0.3, gate: { from: 'beat', every: 1, length: 0.5 } },
  { kind: 'random', seed: 3, rate: 8, step: 0.2 },
];
const ROUTES = SOURCES.map(route);

function sample(rt: ModulationRuntime, t: number): number[] {
  const slots = SOURCES.map(() => ({ params: [0.5, 0.5, 0.5, 0.5] }));
  const restore = rt.applyOverlay(slots, t, { bass: 0.2, mid: 0.1, treble: 0 });
  const out = slots.map((s) => s.params[0] as number);
  restore();
  return out;
}

describe('ModulationRuntime beat grid', () => {
  const frames = Array.from({ length: 600 }, (_, i) => i / 60);

  it('no grid (or a grid with no live clock) is bit-identical to the bus without beat grids', () => {
    const base = new ModulationRuntime(() => 0);
    base.setRoutes(ROUTES);
    const cleared = new ModulationRuntime(() => 0);
    cleared.setRoutes(ROUTES);
    cleared.setBeatGrid(trackedGrid(), true);
    cleared.setBeatGrid(null, false);
    const notLive = new ModulationRuntime(() => 0);
    notLive.setRoutes(ROUTES);
    notLive.setBeatGrid(trackedGrid(), false);
    notLive.syncBeatClock({ mediaTimeSec: 3, wallMs: 0, playbackRate: 1, playing: true });
    const noAnchor = new ModulationRuntime(() => 0);
    noAnchor.setRoutes(ROUTES);
    noAnchor.setBeatGrid(trackedGrid(), true);
    const a = frames.flatMap((t) => sample(base, t));
    expect(frames.flatMap((t) => sample(cleared, t))).toEqual(a);
    expect(frames.flatMap((t) => sample(notLive, t))).toEqual(a);
    expect(frames.flatMap((t) => sample(noAnchor, t))).toEqual(a);
  });

  it('a live grid drives beat sources from media time; hz and random sources are unchanged', () => {
    let wall = 0;
    const rt = new ModulationRuntime(() => wall);
    rt.setRoutes(ROUTES);
    const plain = new ModulationRuntime(() => wall);
    plain.setRoutes(ROUTES);
    const g = staticGrid({ bpm: 90, firstBeatSec: 0.25 });
    rt.setBeatGrid(g, true);
    rt.syncBeatClock({ mediaTimeSec: 0, wallMs: 0, playbackRate: 1, playing: true });
    for (const t of frames) {
      wall = t * 1000;
      const v = sample(rt, t + 100); // frame (shader) time is far from media time
      const p = sample(plain, t + 100);
      expect(rt.beatAt(t + 100)).toBeCloseTo((t - 0.25) * 1.5, 9);
      expect(v[2]).toBe(p[2]); // hz LFO
      expect(v[5]).toBe(p[5]); // random walk
    }
  });

  it('phaseOffsetBeats shifts the bus beat', () => {
    const rt = new ModulationRuntime(() => 0);
    rt.setBeatGrid(staticGrid({ phaseOffsetBeats: 0.25 }), true);
    rt.syncBeatClock({ mediaTimeSec: 3, wallMs: 0, playbackRate: 1, playing: false });
    expect(rt.beatAt(0)).toBeCloseTo(4.25, 12);
  });

  it('offline: beats follow frame time, whatever the live clock does', () => {
    const rt = new ModulationRuntime(() => 123_456);
    rt.setBeatGrid(trackedGrid(), false);
    rt.syncBeatClock({ mediaTimeSec: 99, wallMs: 0, playbackRate: 1, playing: true });
    rt.setOfflineBeatClock(true);
    expect(rt.beatAt(12.3)).toBe(getBeatPosition(12.3, trackedGrid()).continuousBeat);
    rt.setOfflineBeatClock(false);
    expect(rt.beatAt(12.3)).toBeNull();
  });

  it('parity: live extrapolation from 1 Hz anchors with ±8 ms delivery jitter matches renderFrameAt(frame/60)', () => {
    const grid = trackedGrid();
    const rnd = mulberry32(99);
    const W0 = 1_700_000_000_000; // epoch-like wall origin
    let wall = W0;
    const live = new ModulationRuntime(() => wall);
    live.setRoutes(ROUTES);
    live.setBeatGrid(grid, true);
    const offline = new ModulationRuntime(() => 0);
    offline.setRoutes(ROUTES);
    offline.setBeatGrid(grid, false);
    offline.setOfflineBeatClock(true);
    // Media plays from 0 at W0. Each anchor is sampled on the page at 1 Hz and arrives
    // 8 ± 8 ms later; until it arrives the worker extrapolates from the previous one.
    const anchors = Array.from({ length: 12 }, (_, k) => {
      const sampledAt = W0 + k * 1000;
      return { at: sampledAt + 8 + (rnd() * 2 - 1) * 8, anchor: { mediaTimeSec: k, wallMs: sampledAt, playbackRate: 1, playing: true } };
    });
    live.syncBeatClock(anchors[0]?.anchor ?? null);
    let next = 1;
    let maxErr = 0;
    for (let f = 0; f < 600; f++) {
      wall = W0 + (f * 1000) / 60;
      while (next < anchors.length && (anchors[next] as { at: number }).at <= wall) live.syncBeatClock((anchors[next++] as { anchor: BeatClockAnchor }).anchor);
      const a = live.beatAt(f / 60 + 1000) as number; // live frame time is unrelated wall time
      const b = offline.beatAt(f / 60) as number;
      maxErr = Math.max(maxErr, Math.abs(a - b));
      const va = sample(live, f / 60);
      const vb = sample(offline, f / 60);
      for (const i of [0, 1, 3, 4]) maxErr = Math.max(maxErr, Math.abs((va[i] as number) - (vb[i] as number)));
    }
    expect(maxErr).toBeLessThan(1e-5);
  });
});

describe('modulationStore beat clock', () => {
  beforeEach(() => modulationStore.reset());

  it('resolves and announces the grid; unloading the file falls back to manual', () => {
    const seen: string[] = [];
    modulationStore.subscribeBeat((s) => seen.push(`${s.active}:${s.grid ? 'grid' : 'none'}:${s.live}`));
    modulationStore.setFileGrid(staticGrid());
    modulationStore.setFileIsSource(true);
    modulationStore.setClockSource('manual');
    modulationStore.setClockSource('auto');
    modulationStore.updateFileGrid((g) => nudgeGrid(g, 0.1));
    expect(modulationStore.getBeatSnapshot().fileGrid?.phaseOffsetBeats).toBe(0.1);
    modulationStore.setFileGrid(null);
    expect(seen).toEqual([
      'manual:grid:false', 'file:grid:true', 'manual:none:false', 'file:grid:true', 'file:grid:true', 'manual:none:false',
    ]);
    expect(modulationStore.getBeatSnapshot().fileIsSource).toBe(false);
  });

  it('forwards anchors', () => {
    const got: Array<BeatClockAnchor | null> = [];
    modulationStore.subscribeBeatClock((a) => got.push(a));
    const a: BeatClockAnchor = { mediaTimeSec: 1, wallMs: 2, playbackRate: 1, playing: true };
    modulationStore.syncBeatClock(a);
    expect(got).toEqual([a]);
    expect(modulationStore.getBeatAnchor()).toBe(a);
  });
});
