/**
 * analyzeAudio.ts — page side of the beat analysis (#1513). Loaded with `import()` only
 * (beatGridLoader.ts), so none of it (decimation included) is in the main chunk.
 *
 * Decoded mono samples are decimated to ~11–12 kHz here, and the small copy is
 * transferred to a lazily created worker; the full-rate samples stay with their owner.
 */

import type { BeatGrid } from '../../modulation/beatGrid';
import { decimate, type BeatEstimateOptions } from './estimate';
import type { BeatAnalysisRequest, BeatAnalysisResponse } from './protocol';

/** Target analysis rate: 44.1 kHz → 11 025 Hz, 48 kHz → 12 kHz. */
export const ANALYSIS_TARGET_RATE = 11_025;

export interface WorkerLike {
  postMessage(message: BeatAnalysisRequest, transfer: Transferable[]): void;
  addEventListener(type: 'message', listener: (event: MessageEvent<BeatAnalysisResponse>) => void): void;
  addEventListener(type: 'error', listener: (event: ErrorEvent) => void): void;
  terminate(): void;
}

export function prepareAnalysisSamples(samples: Float32Array, sampleRate: number): { samples: Float32Array; sampleRate: number } {
  const factor = Math.max(1, Math.floor(sampleRate / ANALYSIS_TARGET_RATE));
  const out = decimate(samples, factor);
  // decimate() returns its input for factor 1: copy so the transfer never detaches the caller's buffer.
  return { samples: out === samples ? samples.slice() : out, sampleRate: sampleRate / factor };
}

const defaultWorker = (): WorkerLike =>
  new Worker(new URL('./beatAnalysis.worker.ts', import.meta.url), { type: 'module' }) as unknown as WorkerLike;

/** Analyse decoded mono audio in a one-shot worker. */
export function analyzeDecodedAudio(
  decoded: { samples: Float32Array; sampleRate: number },
  options: BeatEstimateOptions = {},
  createWorker: () => WorkerLike = defaultWorker,
): Promise<BeatGrid> {
  const { samples, sampleRate } = prepareAnalysisSamples(decoded.samples, decoded.sampleRate);
  return new Promise<BeatGrid>((resolve, reject) => {
    const worker = createWorker();
    const done = () => worker.terminate();
    worker.addEventListener('message', (event: MessageEvent<BeatAnalysisResponse>) => {
      done();
      if (event.data.ok) resolve(event.data.grid);
      else reject(new Error(event.data.message));
    });
    worker.addEventListener('error', (event: ErrorEvent) => {
      done();
      reject(new Error(event.message || 'beat analysis worker failed'));
    });
    worker.postMessage({ id: 1, samples, sampleRate, options }, [samples.buffer]);
  });
}
