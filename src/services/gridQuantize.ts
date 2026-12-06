/**
 * gridQuantize.ts — musical quantisation of AutoDJ transitions onto the beat grid.
 *
 * Pure functions, no DOM, no clock of their own. Everything is derived from MEDIA time (the
 * same clock `modulationStore` anchors for the modulation bus: `mediaTimeAt(anchor, wallMs)`),
 * so there is no wall-clock drift: a boundary is a media timestamp, and the caller converts
 * "media seconds until the boundary" to its own timebase with the playback rate.
 *
 * Vocabulary
 *   bar      = `beatsPerBar` beats; bar index 0 starts at the grid's first downbeat.
 *   boundary = the media time of a downbeat (a whole bar index).
 *   every-N  = after a start at bar k the next start is bar k+N or later ("relative" mode).
 *   phrase   = starts only on bars whose index % N == 0 ("absolute" alignment).
 *
 * The bar/beat position uses the same beat the bus uses: `continuousBeat + phaseOffsetBeats`.
 */

import { getBeatPosition, LOW_CONFIDENCE, type BeatGrid } from '../modulation/beatGrid';

/** Selectable bar counts (the UI offers exactly these). */
export const QUANTIZE_BARS = [1, 2, 4, 8, 16] as const;
export type QuantizeBars = (typeof QUANTIZE_BARS)[number];

/** Beat tolerance when deciding "is this already on the boundary" (~0.5 ms at 120 BPM). */
const BEAT_EPS = 1e-6;
const DEFAULT_BEATS_PER_BAR = 4;
const MAX_BARS = 64;

export interface QuantizeOptions {
  /** Bars between starts (relative) or the phrase length (phrase). Clamped to 1..64. */
  everyBars: number;
  /** Beats per bar; defaults to the grid's `barStride`, else 4. */
  beatsPerBar?: number;
  /** Align to `bar % everyBars === 0` instead of counting from the last start. */
  phrase?: boolean;
  /**
   * Bar index of the start that was last fired. The next boundary is then at least
   * `afterBar + everyBars` (relative) or strictly after it (phrase): the same boundary can
   * never be returned twice. Clear it on seek / loop wrap.
   */
  afterBar?: number | null;
}

export interface QuantizedBoundary {
  /** Whole bar index of the downbeat. */
  bar: number;
  /** Its media time (s). */
  mediaSec: number;
}

const finite = (n: number, fallback: number) => (Number.isFinite(n) ? n : fallback);
const validBpm = (bpm: number) => (Number.isFinite(bpm) && bpm > 0 ? bpm : 120);

export function resolveBeatsPerBar(grid: BeatGrid, beatsPerBar?: number): number {
  const v = beatsPerBar ?? grid.barStride;
  return Number.isFinite(v) && (v as number) >= 1 ? Math.floor(v as number) : DEFAULT_BEATS_PER_BAR;
}

/** Normalise a requested bar count to an integer in 1..64. */
export function clampBars(everyBars: number): number {
  return Math.max(1, Math.min(MAX_BARS, Math.floor(finite(everyBars, 1))));
}

/** Bar position (fractional, bar 0 = first downbeat) of `mediaSec`, with the user phase offset. */
export function barPositionAt(mediaSec: number, grid: BeatGrid, beatsPerBar?: number): number {
  const stride = resolveBeatsPerBar(grid, beatsPerBar);
  const beat = getBeatPosition(mediaSec, grid).continuousBeat + finite(grid.phaseOffsetBeats, 0);
  return beat / stride;
}

/**
 * Media time of a grid beat: the inverse of `getBeatPosition(t).continuousBeat`
 * (`phaseOffsetBeats` NOT applied). Exact on tracked beats, linear between them, and at the
 * nominal tempo outside them.
 */
export function mediaSecAtBeat(continuousBeat: number, grid: BeatGrid): number {
  const spb = 60 / validBpm(grid.bpm);
  const first = finite(grid.firstBeatSec, 0);
  const beats = grid.beatsSec;
  if (!beats || beats.length < 2) return first + continuousBeat * spb;
  // continuousBeat(t) = index(t) − index(firstBeatSec), and index(beats[0]) = 0.
  const idx = continuousBeat - getBeatPosition(beats[0] as number, grid).continuousBeat;
  const last = beats.length - 1;
  if (idx <= 0) return (beats[0] as number) + idx * spb;
  if (idx >= last) return (beats[last] as number) + (idx - last) * spb;
  const lo = Math.floor(idx);
  const a = beats[lo] as number;
  return a + (idx - lo) * ((beats[lo + 1] as number) - a);
}

/** Bar index of the first boundary at or after `fromBar` that satisfies `opts`. */
function boundaryBar(fromBar: number, opts: QuantizeOptions): number {
  const n = clampBars(opts.everyBars);
  let bar = Math.max(0, Math.ceil(fromBar - BEAT_EPS));
  const after = opts.afterBar;
  if (after !== undefined && after !== null && Number.isFinite(after)) {
    bar = Math.max(bar, opts.phrase ? after + 1 : after + n);
  }
  if (opts.phrase) bar = Math.ceil(bar / n) * n;
  return bar + 0; // never -0
}

/**
 * The first downbeat at or after `fromMediaSec` that satisfies `opts` (an exact hit counts).
 * Seeking back simply yields an earlier boundary: nothing is remembered here.
 */
export function nextQuantizedBoundary(fromMediaSec: number, grid: BeatGrid, opts: QuantizeOptions): QuantizedBoundary {
  const stride = resolveBeatsPerBar(grid, opts.beatsPerBar);
  const bar = boundaryBar(barPositionAt(finite(fromMediaSec, 0), grid, stride), opts);
  const continuousBeat = bar * stride - finite(grid.phaseOffsetBeats, 0);
  return { bar, mediaSec: mediaSecAtBeat(continuousBeat, grid) };
}

/** Media time (s) at which the next quantised transition should start. */
export function nextQuantizedStart(nowMediaSec: number, grid: BeatGrid, opts: QuantizeOptions): number {
  return nextQuantizedBoundary(nowMediaSec, grid, opts).mediaSec;
}

/**
 * Wall-clock length of `beats` at the grid tempo. `playbackRate` stretches it (a 0.5× file
 * has twice as long a beat). Callers that run on the render clock use this for durations.
 */
export function beatsToMs(beats: number, grid: BeatGrid, playbackRate = 1): number {
  return beatsAtBpmToMs(beats, grid.bpm, playbackRate);
}

/** `beatsToMs` for a bare tempo (the hand-set BPM when no grid drives). */
export function beatsAtBpmToMs(beats: number, bpm: number, playbackRate = 1): number {
  const rate = Number.isFinite(playbackRate) && playbackRate > 0 ? playbackRate : 1;
  const b = Math.max(0, finite(beats, 0));
  return (b * 60_000) / (validBpm(bpm) * rate);
}

/**
 * Every boundary in the media-time window `[fromMediaSec, toMediaSec]` is fired at most once:
 * pass the bar of the last start as `afterBar`. Returns the first eligible boundary inside the
 * window (inclusive at both ends), or null.
 */
export function boundaryInWindow(
  fromMediaSec: number,
  toMediaSec: number,
  grid: BeatGrid,
  opts: QuantizeOptions,
): QuantizedBoundary | null {
  const b = nextQuantizedBoundary(fromMediaSec, grid, opts);
  return b.mediaSec <= toMediaSec + 1e-9 ? b : null;
}

// ── Grid availability (shared by the orchestrator, AutoDJ and the UI badge) ────────────────

export type GridFallbackReason = 'no-grid' | 'low-confidence' | 'no-clock';

export interface GridAvailability {
  usable: boolean;
  reason: GridFallbackReason | null;
}

/**
 * Can a grid drive quantisation right now? `grid`/`live` are the bus's resolved beat clock
 * (`modulationStore.getBeatSnapshot()`); `hasAnchor` says a media-clock anchor was synced.
 */
export function gridAvailability(state: { grid: BeatGrid | null; live: boolean; hasAnchor: boolean }): GridAvailability {
  if (!state.grid) return { usable: false, reason: 'no-grid' };
  if (!(state.grid.confidence >= LOW_CONFIDENCE)) return { usable: false, reason: 'low-confidence' };
  if (!state.live || !state.hasAnchor) return { usable: false, reason: 'no-clock' };
  return { usable: true, reason: null };
}

/** One reading of the beat clock, in the caller's timebase. */
export interface GridClockSample {
  /** The grid (null: none). */
  grid: BeatGrid | null;
  /** Media time (s) at the sampled instant. */
  mediaSec: number;
  playbackRate: number;
  playing: boolean;
  availability: GridAvailability;
}

/** Quantised-transition settings (the `grid` source). */
export interface GridQuantizeSettings {
  everyBars: QuantizeBars;
  /** Align to `bar % everyBars === 0` instead of counting from the last start. */
  phrase: boolean;
  /** Transition length in beats (converted with the grid BPM). */
  durationBeats: number;
}

export const DEFAULT_GRID_SETTINGS: GridQuantizeSettings = { everyBars: 4, phrase: false, durationBeats: 4 };
export const MAX_DURATION_BEATS = 64;

/** Snap loose input (UI state, an API caller) to a valid setting: bars to the offered set, beats to 0..64. */
export function clampGridSettings(input?: Partial<GridQuantizeSettings> | null): GridQuantizeSettings {
  const d = DEFAULT_GRID_SETTINGS;
  const bars = finite(input?.everyBars ?? NaN, d.everyBars);
  const everyBars = QUANTIZE_BARS.reduce((best, n) => (Math.abs(n - bars) < Math.abs(best - bars) ? n : best), QUANTIZE_BARS[0]);
  const beats = finite(input?.durationBeats ?? NaN, d.durationBeats);
  return { everyBars, phrase: input?.phrase ?? d.phrase, durationBeats: Math.max(0, Math.min(MAX_DURATION_BEATS, beats)) };
}

/** What `source: 'grid'` degrades to without a usable grid. */
export type GridFallback = 'beat' | 'timer';


export interface GridBadge {
  /** 'ok': quantising. 'warn': degraded to the fallback. */
  level: 'ok' | 'warn';
  text: string;
}

/**
 * The status line of the Grid source: locked on the grid, or why it is falling back and to
 * what. Pure so the rule is the same wherever it is shown.
 */
export function describeGridState(input: {
  availability: GridAvailability;
  fallback: GridFallback;
  grid: BeatGrid | null;
  /** The store's clock source ('manual' never exposes a grid). */
  clockMode?: 'auto' | 'file' | 'manual';
  paused?: boolean;
}): GridBadge {
  const { availability, grid } = input;
  const pct = grid && Number.isFinite(grid.confidence) ? Math.round(grid.confidence * 100) : 0;
  if (availability.usable && grid) {
    return { level: 'ok', text: `Grid locked · ${grid.bpm.toFixed(1)} BPM · ${pct}%${input.paused ? ' · paused' : ''}` };
  }
  const why =
    availability.reason === 'low-confidence'
      ? `Low grid confidence (${pct}%)`
      : availability.reason === 'no-clock'
        ? 'Grid file is not the playing media'
        : input.clockMode === 'manual'
          ? 'Clock source is Manual'
          : 'No beat grid';
  return { level: 'warn', text: `${why} → falling back to ${input.fallback === 'beat' ? 'audio beats' : 'timer'}` };
}
