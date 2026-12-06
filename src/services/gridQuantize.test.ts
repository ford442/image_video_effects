import { doubleGrid, getBeatPosition, halveGrid, LOW_CONFIDENCE, type BeatGrid } from '../modulation/beatGrid';
import {
  barPositionAt,
  beatsToMs,
  boundaryInWindow,
  clampBars,
  clampGridSettings,
  DEFAULT_GRID_SETTINGS,
  describeGridState,
  gridAvailability,
  mediaSecAtBeat,
  nextQuantizedBoundary,
  nextQuantizedStart,
  QUANTIZE_BARS,
} from './gridQuantize';

const grid = (bpm: number, firstBeatSec = 0, extra: Partial<BeatGrid> = {}): BeatGrid => ({
  version: 1,
  bpm,
  firstBeatSec,
  barStride: 4,
  phaseOffsetBeats: 0,
  confidence: 0.9,
  source: 'auto',
  ...extra,
});

const barSec = (bpm: number) => (60 / bpm) * 4;

describe('beatsToMs', () => {
  test.each([
    [90, 4, 2666.6667],
    [128, 4, 1875],
    [174, 4, 1379.3103],
    [128, 1, 468.75],
  ])('%i BPM × %i beats', (bpm, beats, ms) => {
    expect(beatsToMs(beats, grid(bpm))).toBeCloseTo(ms, 3);
  });

  test('playback rate stretches the beat; bad input never yields NaN', () => {
    expect(beatsToMs(4, grid(120), 0.5)).toBeCloseTo(4000, 6);
    expect(beatsToMs(4, grid(120), 2)).toBeCloseTo(1000, 6);
    expect(beatsToMs(4, grid(120), 0)).toBeCloseTo(2000, 6);
    expect(beatsToMs(NaN, grid(120))).toBe(0);
    expect(beatsToMs(-3, grid(120))).toBe(0);
    expect(Number.isFinite(beatsToMs(4, grid(NaN)))).toBe(true);
  });
});

describe('nextQuantizedStart: fixed grids', () => {
  test.each([90, 128, 174])('%i BPM: next downbeat after a mid-bar time', (bpm) => {
    const g = grid(bpm);
    const bar = barSec(bpm);
    const t = bar * 2.3;
    expect(nextQuantizedStart(t, g, { everyBars: 1 })).toBeCloseTo(bar * 3, 9);
  });

  test.each([90, 128, 174])('%i BPM: an exact hit is returned, not skipped', (bpm) => {
    const g = grid(bpm);
    const bar = barSec(bpm);
    expect(nextQuantizedStart(bar * 5, g, { everyBars: 1 })).toBeCloseTo(bar * 5, 9);
    const b = nextQuantizedBoundary(bar * 5, g, { everyBars: 1 });
    expect(b.bar).toBe(5);
  });

  test('non-zero firstBeatSec shifts every boundary', () => {
    const g = grid(128, 0.37);
    const bar = barSec(128);
    expect(nextQuantizedStart(0, g, { everyBars: 1 })).toBeCloseTo(0.37, 9);
    expect(nextQuantizedStart(0.38, g, { everyBars: 1 })).toBeCloseTo(0.37 + bar, 9);
    // Before the first downbeat the grid has no bars: never a negative bar.
    expect(nextQuantizedBoundary(-5, g, { everyBars: 4, phrase: true }).bar).toBe(0);
  });

  test('phrase: only bars with index % N === 0', () => {
    const g = grid(128, 1);
    const bar = barSec(128);
    for (const n of [2, 4, 8, 16]) {
      let t = 0;
      const bars: number[] = [];
      for (let i = 0; i < 6; i++) {
        const b = nextQuantizedBoundary(t, g, { everyBars: n, phrase: true });
        bars.push(b.bar);
        expect(b.bar % n).toBe(0);
        expect(b.mediaSec).toBeCloseTo(1 + b.bar * bar, 9);
        t = b.mediaSec + 1e-3; // just past it
      }
      expect(bars).toEqual([0, 1, 2, 3, 4, 5].map((i) => i * n));
    }
  });

  test('relative every-N: first downbeat, then N bars after the last start', () => {
    const g = grid(128);
    const first = nextQuantizedBoundary(barSec(128) * 0.2, g, { everyBars: 4 });
    expect(first.bar).toBe(1);
    // Fired at bar 1: the next is bar 5 even though bar 2, 3, 4 are downbeats.
    const next = nextQuantizedBoundary(first.mediaSec + 0.01, g, { everyBars: 4, afterBar: first.bar });
    expect(next.bar).toBe(5);
    // Time already past bar 5: the first eligible downbeat after it.
    expect(nextQuantizedBoundary(barSec(128) * 6.1, g, { everyBars: 4, afterBar: 1 }).bar).toBe(7);
  });

  test('afterBar makes a fired boundary unreachable again (never twice)', () => {
    const g = grid(120);
    for (const phrase of [false, true]) {
      const b0 = nextQuantizedBoundary(0, g, { everyBars: 2, phrase });
      expect(b0.bar).toBe(0);
      // Asking from exactly the boundary again, with it recorded, must move on.
      const b1 = nextQuantizedBoundary(b0.mediaSec, g, { everyBars: 2, phrase, afterBar: b0.bar });
      expect(b1.bar).toBeGreaterThan(b0.bar);
      expect(b1.bar).toBe(2);
    }
  });

  test('seeking back yields the earlier boundary (nothing remembered)', () => {
    const g = grid(128);
    const late = nextQuantizedStart(60, g, { everyBars: 4, phrase: true });
    const early = nextQuantizedStart(3, g, { everyBars: 4, phrase: true });
    expect(early).toBeLessThan(late);
    expect(early).toBeCloseTo(barSec(128) * 4, 9);
  });

  test('loop: boundaries of the wrapped time repeat each pass', () => {
    const g = grid(120); // 2 s bars
    const duration = 16; // 8 bars, loops cleanly
    const wrap = (t: number) => ((t % duration) + duration) % duration;
    const pass1 = nextQuantizedStart(wrap(17.1), g, { everyBars: 4, phrase: true });
    const pass2 = nextQuantizedStart(wrap(1.1), g, { everyBars: 4, phrase: true });
    expect(pass1).toBeCloseTo(pass2, 9);
    expect(pass1).toBeCloseTo(8, 9);
  });

  test('half / double tempo: bars halve and double, boundaries follow the edited grid', () => {
    const g = grid(128, 0.25);
    const dbl = doubleGrid(g);
    const half = halveGrid(g);
    expect(dbl.bpm).toBe(256);
    expect(half.bpm).toBe(64);
    const t = 10;
    const a = nextQuantizedBoundary(t, g, { everyBars: 1 });
    const d = nextQuantizedBoundary(t, dbl, { everyBars: 1 });
    const h = nextQuantizedBoundary(t, half, { everyBars: 1 });
    expect(d.mediaSec - t).toBeLessThanOrEqual(barSec(256) + 1e-9);
    expect(h.mediaSec - t).toBeLessThanOrEqual(barSec(64) + 1e-9);
    // On the grid it was computed on: bar index * bar length.
    expect(a.mediaSec).toBeCloseTo(0.25 + a.bar * barSec(128), 9);
    expect(d.mediaSec).toBeCloseTo(0.25 + d.bar * barSec(256), 9);
    expect(h.mediaSec).toBeCloseTo(0.25 + h.bar * barSec(64), 9);
  });

  test('beatsPerBar: grid barStride by default, option overrides (3/4)', () => {
    const g = grid(120, 0, { barStride: 3 });
    expect(nextQuantizedStart(0.1, g, { everyBars: 1 })).toBeCloseTo(1.5, 9);
    expect(nextQuantizedStart(0.1, g, { everyBars: 1, beatsPerBar: 4 })).toBeCloseTo(2, 9);
  });

  test('phaseOffsetBeats moves boundaries with the beat the bus uses', () => {
    const g = grid(120, 0, { phaseOffsetBeats: 0.25 });
    // bus beat = t*2 + 0.25; bar 1 at beat 4 → t = 1.875
    expect(nextQuantizedStart(0.5, g, { everyBars: 1 })).toBeCloseTo(1.875, 9);
  });
});

describe('tracked grids (beatsSec)', () => {
  // A slowing track: 0.5 s beats for 8 beats, then 0.6 s beats.
  const beatsSec = [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.6, 5.2, 5.8, 6.4, 7, 7.6, 8.2, 8.8];
  const g = grid(120, 0, { beatsSec });

  test('mediaSecAtBeat inverts getBeatPosition (round trip)', () => {
    for (const t of [0, 0.3, 1.7, 3.99, 4.0, 4.31, 6.9, 8.8, 9.5, 12, -1]) {
      const cb = getBeatPosition(t, g).continuousBeat;
      expect(mediaSecAtBeat(cb, g)).toBeCloseTo(t, 9);
    }
  });

  test('boundaries land exactly on tracked beats (not on a drifting static grid)', () => {
    // bar 1 = beat index 4 = 2.0 s, bar 2 = beat index 8 = 4.0 s, bar 3 = beat 12 = 6.4 s
    expect(nextQuantizedBoundary(0.1, g, { everyBars: 1 })).toEqual({ bar: 1, mediaSec: 2 });
    expect(nextQuantizedBoundary(2.1, g, { everyBars: 1 })).toEqual({ bar: 2, mediaSec: 4 });
    const b3 = nextQuantizedBoundary(4.1, g, { everyBars: 1 });
    expect(b3.bar).toBe(3);
    expect(b3.mediaSec).toBeCloseTo(6.4, 9);
  });

  test('a grid whose firstBeatSec is a later tracked beat keeps bar 0 there', () => {
    const g2 = grid(120, 1, { beatsSec });
    expect(nextQuantizedBoundary(0, g2, { everyBars: 1 })).toEqual({ bar: 0, mediaSec: 1 });
    expect(nextQuantizedBoundary(1.1, g2, { everyBars: 1 })).toEqual({ bar: 1, mediaSec: 3 });
  });

  test('past the tracked beats it extrapolates at the nominal tempo', () => {
    const t = nextQuantizedStart(9, g, { everyBars: 1 });
    expect(t).toBeGreaterThan(9);
    expect(barPositionAt(t, g)).toBeCloseTo(Math.round(barPositionAt(t, g)), 9);
  });
});

describe('boundaryInWindow', () => {
  test('finds a boundary crossed inside the window, inclusive at both ends', () => {
    const g = grid(120); // 2 s bars
    expect(boundaryInWindow(1.9, 2.1, g, { everyBars: 1 })?.mediaSec).toBeCloseTo(2, 9);
    expect(boundaryInWindow(2, 2.1, g, { everyBars: 1 })?.mediaSec).toBeCloseTo(2, 9);
    expect(boundaryInWindow(1.9, 2, g, { everyBars: 1 })?.mediaSec).toBeCloseTo(2, 9);
    expect(boundaryInWindow(2.001, 3.9, g, { everyBars: 1 })).toBeNull();
  });
});

describe('misc', () => {
  test('clampBars and the selectable set', () => {
    expect(QUANTIZE_BARS).toEqual([1, 2, 4, 8, 16]);
    expect(clampBars(0)).toBe(1);
    expect(clampBars(3.7)).toBe(3);
    expect(clampBars(1e9)).toBe(64);
    expect(clampBars(NaN)).toBe(1);
  });

  test('gridAvailability: no grid / low confidence / no clock / usable', () => {
    const g = grid(120);
    expect(gridAvailability({ grid: null, live: true, hasAnchor: true })).toEqual({ usable: false, reason: 'no-grid' });
    expect(gridAvailability({ grid: grid(120, 0, { confidence: LOW_CONFIDENCE - 0.01 }), live: true, hasAnchor: true }))
      .toEqual({ usable: false, reason: 'low-confidence' });
    expect(gridAvailability({ grid: grid(120, 0, { confidence: LOW_CONFIDENCE }), live: true, hasAnchor: true }).usable).toBe(true);
    expect(gridAvailability({ grid: g, live: false, hasAnchor: true })).toEqual({ usable: false, reason: 'no-clock' });
    expect(gridAvailability({ grid: g, live: true, hasAnchor: false })).toEqual({ usable: false, reason: 'no-clock' });
    expect(gridAvailability({ grid: g, live: true, hasAnchor: true })).toEqual({ usable: true, reason: null });
    expect(gridAvailability({ grid: grid(120, 0, { confidence: NaN }), live: true, hasAnchor: true }).reason).toBe('low-confidence');
  });
});

describe('clampGridSettings', () => {
  test('defaults, snapping to the offered bars and a 0..64 beat range', () => {
    expect(clampGridSettings()).toEqual(DEFAULT_GRID_SETTINGS);
    expect(clampGridSettings({ everyBars: 3 as never }).everyBars).toBe(2);
    expect(clampGridSettings({ everyBars: 100 as never }).everyBars).toBe(16);
    expect(clampGridSettings({ everyBars: 0 as never }).everyBars).toBe(1);
    expect(clampGridSettings({ durationBeats: -4 }).durationBeats).toBe(0);
    expect(clampGridSettings({ durationBeats: 1e6 }).durationBeats).toBe(64);
    expect(clampGridSettings({ durationBeats: NaN }).durationBeats).toBe(DEFAULT_GRID_SETTINGS.durationBeats);
    expect(clampGridSettings({ phrase: true }).phrase).toBe(true);
  });
});

describe('describeGridState', () => {
  const ok = { usable: true, reason: null } as const;
  test('locked', () => {
    const b = describeGridState({ availability: ok, fallback: 'timer', grid: grid(128.04, 0, { confidence: 0.874 }) });
    expect(b).toEqual({ level: 'ok', text: 'Grid locked · 128.0 BPM · 87%' });
    expect(describeGridState({ availability: ok, fallback: 'timer', grid: grid(120), paused: true }).text).toContain('paused');
  });
  test('each fallback reason names itself and the fallback', () => {
    const w = (reason: 'no-grid' | 'low-confidence' | 'no-clock', fallback: 'beat' | 'timer', extra = {}) =>
      describeGridState({ availability: { usable: false, reason }, fallback, grid: grid(120, 0, { confidence: 0.2 }), ...extra });
    expect(w('no-grid', 'timer')).toEqual({ level: 'warn', text: 'No beat grid → falling back to timer' });
    expect(w('no-grid', 'beat', { clockMode: 'manual' }).text).toBe('Clock source is Manual → falling back to audio beats');
    expect(w('low-confidence', 'timer').text).toBe('Low grid confidence (20%) → falling back to timer');
    expect(w('no-clock', 'beat').text).toBe('Grid file is not the playing media → falling back to audio beats');
  });
});
