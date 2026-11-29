/**
 * beatGrid.ts — the tempo/beat grid of an audio file (#1513 Part A). Pure data, no DOM.
 *
 * A grid is produced offline by the beat-analysis worker (services/beatGrid) or typed in by
 * hand. Beat time 0 is `firstBeatSec`, the bar phase the user sees ("downbeat" in v1 means
 * first-beat phase plus `barStride`, not detected bars).
 *
 * `beatsSec` (when present) holds one timestamp per tracked beat. A static {bpm, firstBeat}
 * grid drifts: at 120 BPM a 0.15 BPM error is >200 ms after three minutes, so tracked
 * grids keep every beat and interpolate between them.
 */

export interface BeatGrid {
  version: 1;
  /** Nominal (median) tempo, for the UI and for extrapolation past the tracked beats. */
  bpm: number;
  /** Media time of beat 0 (the first downbeat). */
  firstBeatSec: number;
  /** Per-beat media timestamps from tracking (ascending, ms-rounded). */
  beatsSec?: number[];
  /** Beats per bar. Meter detection is out of scope for v1: default 4. */
  barStride: number;
  /** User nudge in beats, [-0.5, 0.5]. Never mutates the analysis data. */
  phaseOffsetBeats: number;
  /** 0..1. Below LOW_CONFIDENCE the UI offers tap-tempo / ×2 / ÷2 / nudge. */
  confidence: number;
  source: 'auto' | 'manual';
  /** Which file the grid belongs to (project files hold no audio bytes). */
  fileIdentity?: BeatGridFileIdentity;
}

export interface BeatGridFileIdentity {
  name: string;
  size: number;
  durationSec: number;
}

export const LOW_CONFIDENCE = 0.35;
export const MAX_GRID_BEATS = 20_000;

export interface BeatPosition {
  /** Beats since `firstBeatSec` (negative before it). */
  continuousBeat: number;
  /** Fractional part of continuousBeat, always in [0, 1). */
  phase01: number;
  /** Tempo of the beat interval `t` falls in. */
  instantBpm: number;
}

/** Positive modulo: ((x % n) + n) % n, never returning n itself. */
export function posMod(x: number, n: number): number {
  const r = ((x % n) + n) % n;
  return r >= n ? 0 : r;
}

const validBpm = (bpm: number) => (Number.isFinite(bpm) && bpm > 0 ? bpm : 120);

/** Fractional beat index of `t` over `beats` (linear extrapolation at the nominal tempo outside them). */
function beatIndexAt(t: number, beats: readonly number[], spb: number): { index: number; ibi: number } {
  const n = beats.length;
  const b0 = beats[0] as number;
  const bl = beats[n - 1] as number;
  if (t < b0) return { index: (t - b0) / spb, ibi: spb };
  if (t >= bl) return { index: n - 1 + (t - bl) / spb, ibi: spb };
  let lo = 0;
  let hi = n - 1;
  while (hi - lo > 1) {
    const mid = (lo + hi) >> 1;
    if ((beats[mid] as number) <= t) lo = mid;
    else hi = mid;
  }
  const a = beats[lo] as number;
  const ibi = (beats[hi] as number) - a;
  return ibi > 0 ? { index: lo + (t - a) / ibi, ibi } : { index: lo, ibi: spb };
}

/**
 * Where `mediaTimeSec` falls on the grid. One pure function for the live bus and for
 * offline renders (#1401), so both give the same beat for the same media time.
 * `phaseOffsetBeats` is NOT applied here (the bus adds it).
 */
export function getBeatPosition(mediaTimeSec: number, grid: BeatGrid): BeatPosition {
  const bpm = validBpm(grid.bpm);
  const spb = 60 / bpm;
  const t = Number.isFinite(mediaTimeSec) ? mediaTimeSec : 0;
  const first = Number.isFinite(grid.firstBeatSec) ? grid.firstBeatSec : 0;
  const beats = grid.beatsSec;
  let continuousBeat: number;
  let instantBpm = bpm;
  if (beats && beats.length >= 2) {
    const at = beatIndexAt(t, beats, spb);
    continuousBeat = at.index - beatIndexAt(first, beats, spb).index;
    instantBpm = 60 / at.ibi;
  } else {
    continuousBeat = (t - first) / spb;
  }
  if (!Number.isFinite(continuousBeat)) continuousBeat = 0;
  return { continuousBeat, phase01: posMod(continuousBeat, 1), instantBpm };
}

/**
 * The media clock as the page last reported it (play / pause / seek / rate change / loop
 * wrap, plus a 1–2 Hz heartbeat). `wallMs` is `performance.timeOrigin + performance.now()`
 * when `mediaTimeSec` was sampled: comparable across the page and the render worker,
 * whose own `performance.now()` origins differ.
 */
export interface BeatClockAnchor {
  mediaTimeSec: number;
  wallMs: number;
  playbackRate: number;
  playing: boolean;
  /** With `loop`, extrapolation wraps at the media duration. */
  durationSec?: number;
  loop?: boolean;
}

/** Wall time comparable across realms (ms). */
export function crossRealmNowMs(): number {
  if (typeof performance !== 'undefined' && typeof performance.now === 'function') {
    return (performance.timeOrigin || 0) + performance.now();
  }
  return Date.now();
}

/** Extrapolate the media time at `wallMs` from an anchor (frozen while paused). */
export function mediaTimeAt(anchor: BeatClockAnchor, wallMs: number): number {
  const base = Number.isFinite(anchor.mediaTimeSec) ? anchor.mediaTimeSec : 0;
  const rate = Number.isFinite(anchor.playbackRate) ? anchor.playbackRate : 1;
  let t = anchor.playing ? base + ((wallMs - anchor.wallMs) / 1000) * rate : base;
  if (!Number.isFinite(t)) t = base;
  const d = anchor.durationSec;
  if (d !== undefined && Number.isFinite(d) && d > 0) {
    if (anchor.loop) t = posMod(t, d);
    else if (t > d) t = d;
  }
  return t;
}

/** Double the tempo: a beat between every tracked pair. */
export function doubleGrid(grid: BeatGrid): BeatGrid {
  const beats = grid.beatsSec;
  const next: BeatGrid = { ...grid, bpm: grid.bpm * 2, source: grid.source };
  if (beats && beats.length >= 2) {
    const out: number[] = [];
    for (let i = 0; i < beats.length; i++) {
      out.push(beats[i] as number);
      const b = beats[i + 1];
      if (b !== undefined) out.push(Math.round((((beats[i] as number) + b) / 2) * 1000) / 1000);
    }
    next.beatsSec = out.slice(0, MAX_GRID_BEATS);
  }
  return next;
}

/** Halve the tempo: keep every other beat, starting on the first downbeat. */
export function halveGrid(grid: BeatGrid): BeatGrid {
  const beats = grid.beatsSec;
  const next: BeatGrid = { ...grid, bpm: grid.bpm / 2 };
  if (beats && beats.length >= 4) {
    const start = beats.findIndex((b) => b >= grid.firstBeatSec - 1e-6);
    const s = start < 0 ? 0 : start % 2;
    next.beatsSec = beats.filter((_, i) => i % 2 === s);
  }
  return next;
}

/** Nudge the user phase offset, clamped to [-0.5, 0.5] beats. */
export function nudgeGrid(grid: BeatGrid, deltaBeats: number): BeatGrid {
  const v = (grid.phaseOffsetBeats || 0) + (Number.isFinite(deltaBeats) ? deltaBeats : 0);
  return { ...grid, phaseOffsetBeats: Math.round(Math.max(-0.5, Math.min(0.5, v)) * 1000) / 1000 };
}

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);
const isNum = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

/** Problems with `v` as a BeatGrid (empty when valid). */
export function beatGridErrors(v: unknown, path = 'beatGrid'): string[] {
  if (!isObj(v)) return [`${path} must be an object`];
  const e: string[] = [];
  const allowed = ['version', 'bpm', 'firstBeatSec', 'beatsSec', 'barStride', 'phaseOffsetBeats', 'confidence', 'source', 'fileIdentity'];
  for (const k of Object.keys(v)) if (!allowed.includes(k)) e.push(`${path}.${k} is not allowed`);
  if (v.version !== 1) e.push(`${path}.version must be 1`);
  if (!isNum(v.bpm) || v.bpm < 20 || v.bpm > 400) e.push(`${path}.bpm must be 20–400`);
  if (!isNum(v.firstBeatSec) || v.firstBeatSec < 0) e.push(`${path}.firstBeatSec must be a number >= 0`);
  if (!Number.isInteger(v.barStride) || (v.barStride as number) < 1 || (v.barStride as number) > 16) e.push(`${path}.barStride must be an integer 1–16`);
  if (!isNum(v.phaseOffsetBeats) || Math.abs(v.phaseOffsetBeats) > 0.5) e.push(`${path}.phaseOffsetBeats must be within [-0.5, 0.5]`);
  if (!isNum(v.confidence) || v.confidence < 0 || v.confidence > 1) e.push(`${path}.confidence must be 0–1`);
  if (v.source !== 'auto' && v.source !== 'manual') e.push(`${path}.source must be 'auto' or 'manual'`);
  if (v.beatsSec !== undefined) {
    const b = v.beatsSec;
    if (!Array.isArray(b) || b.length > MAX_GRID_BEATS || !b.every(isNum)) e.push(`${path}.beatsSec must be at most ${MAX_GRID_BEATS} numbers`);
    else for (let i = 1; i < b.length; i++) if ((b[i] as number) <= (b[i - 1] as number)) { e.push(`${path}.beatsSec must be ascending`); break; }
  }
  if (v.fileIdentity !== undefined) {
    const f = v.fileIdentity;
    if (!isObj(f) || typeof f.name !== 'string' || f.name.length > 512 || !isNum(f.size) || !isNum(f.durationSec)) {
      e.push(`${path}.fileIdentity must be { name, size, durationSec }`);
    } else {
      for (const k of Object.keys(f)) if (!['name', 'size', 'durationSec'].includes(k)) e.push(`${path}.fileIdentity.${k} is not allowed`);
    }
  }
  return e;
}

/** A normalised copy (drops unknown fields). Call after beatGridErrors() is empty. */
export function toBeatGrid(v: BeatGrid): BeatGrid {
  const g: BeatGrid = {
    version: 1,
    bpm: v.bpm,
    firstBeatSec: v.firstBeatSec,
    barStride: v.barStride,
    phaseOffsetBeats: v.phaseOffsetBeats,
    confidence: v.confidence,
    source: v.source,
  };
  if (v.beatsSec) g.beatsSec = [...v.beatsSec];
  if (v.fileIdentity) g.fileIdentity = { name: v.fileIdentity.name, size: v.fileIdentity.size, durationSec: v.fileIdentity.durationSec };
  return g;
}

/** Does `identity` describe the same file as the grid (name + size, duration within 0.5 s)? */
export function sameFile(a: BeatGridFileIdentity | undefined, b: BeatGridFileIdentity | undefined): boolean {
  if (!a || !b) return false;
  return a.name === b.name && a.size === b.size && Math.abs(a.durationSec - b.durationSec) < 0.5;
}

export type BeatClockSource = 'auto' | 'file' | 'manual';
export const BEAT_CLOCK_SOURCES: readonly BeatClockSource[] = ['auto', 'file', 'manual'];

/**
 * Clock-source arbitration (deterministic, never blends sources):
 *   manual → the hand-set BPM on the wall clock (today's behaviour);
 *   file   → the file grid on whatever media element is synced;
 *   auto   → the file grid only while the loaded file is the playing source, else manual.
 * `grid` goes to the bus (offline renders use it whenever set); `live` says whether the live
 * media clock may drive it.
 */
export function resolveBeatClock(state: {
  mode: BeatClockSource;
  fileGrid: BeatGrid | null;
  fileIsSource: boolean;
}): { grid: BeatGrid | null; live: boolean; active: 'file' | 'manual' } {
  if (state.mode === 'manual' || !state.fileGrid) return { grid: null, live: false, active: 'manual' };
  const live = state.mode === 'file' || state.fileIsSource;
  return { grid: state.fileGrid, live, active: live ? 'file' : 'manual' };
}
