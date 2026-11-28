/* eslint-disable no-restricted-globals */
/**
 * Beat-analysis worker (#1513): runs the estimator off the main thread. It holds no state
 * between jobs; the page discards results it no longer wants (stale-job cancellation).
 */

import { estimateBeatGrid } from './estimate';
import type { BeatAnalysisRequest, BeatAnalysisResponse } from './protocol';

self.addEventListener('message', (event: MessageEvent<BeatAnalysisRequest>) => {
  const { id, samples, sampleRate, options } = event.data;
  let response: BeatAnalysisResponse;
  try {
    response = { id, ok: true, grid: estimateBeatGrid(samples, sampleRate, options) };
  } catch (e) {
    response = { id, ok: false, message: e instanceof Error ? e.message : String(e) };
  }
  (self as unknown as Worker).postMessage(response);
});
