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
