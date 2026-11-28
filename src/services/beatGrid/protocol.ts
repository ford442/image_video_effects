/** protocol.ts — messages between the page and the beat-analysis worker (#1513). Types only. */

import type { BeatGrid } from '../../modulation/beatGrid';
import type { BeatEstimateOptions } from './estimate';

export interface BeatAnalysisRequest {
  id: number;
  /** Mono, already decimated to ~11–12 kHz; transferred, not copied. */
  samples: Float32Array;
  sampleRate: number;
  options?: BeatEstimateOptions;
}

export type BeatAnalysisResponse =
  /** `backend`: the BeatGridBackend id that produced the grid. */
  | { id: number; ok: true; grid: BeatGrid; backend: string }
  | { id: number; ok: false; message: string };
