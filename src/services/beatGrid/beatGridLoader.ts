/**
 * beatGridLoader.ts — loaded audio file → beat grid on the modulation bus (#1513).
 *
 * Main-chunk code is only this job bookkeeping: the DSP (decimation + estimator) comes in
 * through `import()` and a worker. A newer load or an unload bumps the job counter, so a
 * result that arrives for a file that is gone is discarded, never applied.
 */

import { modulationStore } from '../../modulation/store';
import { sameFile, type BeatGrid, type BeatGridFileIdentity } from '../../modulation/beatGrid';

/** Files above these get the manual / tap-tempo fallback instead of analysis. */
export const MAX_ANALYSIS_BYTES = 150 * 1024 * 1024;
export const MAX_ANALYSIS_SEC = 20 * 60;

export type BeatAnalysisStatus =
  | { state: 'idle' }
  | { state: 'analyzing'; name: string }
  | { state: 'ready'; name: string; bpm: number; confidence: number }
  | { state: 'too-large'; name: string; reason: string }
  | { state: 'error'; name: string; message: string };

export interface DecodedForAnalysis {
  samples: Float32Array;
  sampleRate: number;
  durationSec: number;
}

type Analyze = (decoded: DecodedForAnalysis) => Promise<BeatGrid>;

const defaultAnalyze: Analyze = async (decoded) => (await import('./analyzeAudio')).analyzeDecodedAudio(decoded);

let job = 0;
let status: BeatAnalysisStatus = { state: 'idle' };
const listeners = new Set<(s: BeatAnalysisStatus) => void>();

function setStatus(next: BeatAnalysisStatus): void {
  status = next;
  for (const l of listeners) l(status);
}

export const getBeatAnalysisStatus = (): BeatAnalysisStatus => status;

export function subscribeBeatAnalysis(listener: (s: BeatAnalysisStatus) => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/**
 * Analyse a loaded soundtrack and put its grid on the bus. Resolves to what happened:
 * 'ready', 'stale' (replaced / unloaded meanwhile: the result was dropped), 'too-large'
 * or 'error'.
 */
export async function analyzeSoundtrack(
  file: { name: string; size: number },
  decoded: DecodedForAnalysis,
  analyze: Analyze = defaultAnalyze,
): Promise<'ready' | 'stale' | 'too-large' | 'error'> {
  const mine = ++job;
  modulationStore.setFileGrid(null);
  const identity: BeatGridFileIdentity = {
    name: file.name.slice(0, 512),
    size: file.size,
    durationSec: Math.round(decoded.durationSec * 1000) / 1000,
  };
  if (file.size > MAX_ANALYSIS_BYTES || decoded.durationSec > MAX_ANALYSIS_SEC) {
    const reason = file.size > MAX_ANALYSIS_BYTES ? 'over 150 MB' : 'over 20 minutes';
    setStatus({ state: 'too-large', name: file.name, reason });
    return 'too-large';
  }
  // The project this session came from already analysed (and maybe nudged) this file.
  const remembered = modulationStore.getRememberedGrid();
  if (remembered && sameFile(remembered.fileIdentity, identity)) {
    modulationStore.setFileGrid(remembered);
    setStatus({ state: 'ready', name: file.name, bpm: remembered.bpm, confidence: remembered.confidence });
    return 'ready';
  }
  setStatus({ state: 'analyzing', name: file.name });
  try {
    const grid = await analyze(decoded);
    if (mine !== job) return 'stale';
    modulationStore.setFileGrid({ ...grid, fileIdentity: identity });
    setStatus({ state: 'ready', name: file.name, bpm: grid.bpm, confidence: grid.confidence });
    return 'ready';
  } catch (e) {
    if (mine !== job) return 'stale';
    setStatus({ state: 'error', name: file.name, message: e instanceof Error ? e.message : String(e) });
    return 'error';
  }
}

/** The soundtrack was removed: forget its grid and drop any analysis still running. */
export function unloadSoundtrackGrid(): void {
  job++;
  modulationStore.setFileGrid(null);
  setStatus({ state: 'idle' });
}

/** Test hook. */
export function resetBeatGridLoader(): void {
  job = 0;
  status = { state: 'idle' };
  listeners.clear();
}
