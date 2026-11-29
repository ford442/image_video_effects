import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { analyzeSoundtrack, getBeatAnalysisStatus, MAX_ANALYSIS_BYTES, resetBeatGridLoader, unloadSoundtrackGrid } from './beatGridLoader';
import { analyzeDecodedAudio, prepareAnalysisSamples, type WorkerLike } from './analyzeAudio';
import { estimateBeatGrid } from './estimate';
import type { BeatAnalysisRequest, BeatAnalysisResponse } from './protocol';
import { synthFixture } from './synthFixtures';
import { modulationStore } from '../../modulation/store';
import type { BeatGrid } from '../../modulation/beatGrid';

const grid = (bpm: number): BeatGrid => ({ version: 1, bpm, firstBeatSec: 0, barStride: 4, phaseOffsetBeats: 0, confidence: 0.8, source: 'auto' });
const decoded = { samples: new Float32Array(8), sampleRate: 44_100, durationSec: 30 };

function deferred<T>() {
  let resolve!: (v: T) => void;
  let reject!: (e: unknown) => void;
  const promise = new Promise<T>((res, rej) => { resolve = res; reject = rej; });
  return { promise, resolve, reject };
}

beforeEach(() => { modulationStore.reset(); resetBeatGridLoader(); });
afterEach(() => { modulationStore.reset(); resetBeatGridLoader(); });

describe('analyzeSoundtrack', () => {
  it('puts the grid (with the file identity) on the bus', async () => {
    await expect(analyzeSoundtrack({ name: 'a.mp3', size: 1234 }, decoded, async () => grid(128))).resolves.toBe('ready');
    expect(modulationStore.getBeatSnapshot().fileGrid).toEqual({ ...grid(128), fileIdentity: { name: 'a.mp3', size: 1234, durationSec: 30 } });
    expect(getBeatAnalysisStatus()).toEqual({ state: 'ready', name: 'a.mp3', bpm: 128, confidence: 0.8 });
  });

  it('a result that arrives after the file was unloaded is discarded', async () => {
    const d = deferred<BeatGrid>();
    const run = analyzeSoundtrack({ name: 'a.mp3', size: 1 }, decoded, () => d.promise);
    expect(getBeatAnalysisStatus().state).toBe('analyzing');
    unloadSoundtrackGrid();
    d.resolve(grid(90));
    await expect(run).resolves.toBe('stale');
    expect(modulationStore.getBeatSnapshot().fileGrid).toBeNull();
    expect(getBeatAnalysisStatus().state).toBe('idle');
  });

  it('a replaced file wins even when the old analysis finishes last', async () => {
    const first = deferred<BeatGrid>();
    const a = analyzeSoundtrack({ name: 'old.wav', size: 1 }, decoded, () => first.promise);
    const b = analyzeSoundtrack({ name: 'new.wav', size: 2 }, decoded, async () => grid(140));
    await expect(b).resolves.toBe('ready');
    first.resolve(grid(70));
    await expect(a).resolves.toBe('stale');
    expect(modulationStore.getBeatSnapshot().fileGrid?.bpm).toBe(140);
  });

  it('reuses a project grid (with its nudge) for the same file instead of re-analysing', async () => {
    const saved = { ...grid(100), phaseOffsetBeats: 0.2, fileIdentity: { name: 'a.mp3', size: 9, durationSec: 30 } };
    modulationStore.setRememberedGrid(saved);
    let called = 0;
    const analyze = async () => { called++; return grid(64); };
    await expect(analyzeSoundtrack({ name: 'a.mp3', size: 9 }, decoded, analyze)).resolves.toBe('ready');
    expect(modulationStore.getBeatSnapshot().fileGrid).toEqual(saved);
    await analyzeSoundtrack({ name: 'b.mp3', size: 9 }, decoded, analyze);
    expect(called).toBe(1);
    expect(modulationStore.getBeatSnapshot().fileGrid?.bpm).toBe(64);
  });

  it('too large / too long files get the manual fallback without analysis', async () => {
    let called = false;
    const analyze = async () => { called = true; return grid(1); };
    await expect(analyzeSoundtrack({ name: 'big.wav', size: MAX_ANALYSIS_BYTES + 1 }, decoded, analyze)).resolves.toBe('too-large');
    await expect(analyzeSoundtrack({ name: 'long.wav', size: 1 }, { ...decoded, durationSec: 21 * 60 }, analyze)).resolves.toBe('too-large');
    expect(called).toBe(false);
    expect(getBeatAnalysisStatus()).toMatchObject({ state: 'too-large', reason: 'over 20 minutes' });
  });

  it('a failed analysis reports the error and leaves no grid', async () => {
    await expect(analyzeSoundtrack({ name: 'x', size: 1 }, decoded, async () => { throw new Error('boom'); })).resolves.toBe('error');
    expect(getBeatAnalysisStatus()).toMatchObject({ state: 'error', message: 'boom' });
    expect(modulationStore.getBeatSnapshot().fileGrid).toBeNull();
  });
});

describe('analyzeDecodedAudio (worker transport)', () => {
  it('decimates to ~11–12 kHz', () => {
    expect(prepareAnalysisSamples(new Float32Array(4410), 44_100)).toMatchObject({ sampleRate: 11_025 });
    expect(prepareAnalysisSamples(new Float32Array(4800), 48_000).sampleRate).toBe(12_000);
    const same = new Float32Array(10);
    expect(prepareAnalysisSamples(same, 11_025).samples).not.toBe(same);
  });

  it('transfers the decimated samples, returns the worker grid and terminates the worker', async () => {
    const fx = synthFixture({ bpm: 120, groove: 'four', durationSec: 16 });
    const up = new Float32Array(fx.samples.length * 4);
    for (let i = 0; i < up.length; i++) up[i] = fx.samples[i >> 2] as number;
    let terminated = false;
    let transferred: Transferable[] = [];
    const fake = (): WorkerLike => {
      let onMessage: ((e: MessageEvent<BeatAnalysisResponse>) => void) | null = null;
      return {
        postMessage(m: BeatAnalysisRequest, transfer: Transferable[]) {
          transferred = transfer;
          const g = estimateBeatGrid(m.samples, m.sampleRate, m.options);
          queueMicrotask(() => onMessage?.({ data: { id: m.id, ok: true, grid: g, backend: 'flux-dp' } } as MessageEvent<BeatAnalysisResponse>));
        },
        addEventListener(type: string, l: unknown) { if (type === 'message') onMessage = l as typeof onMessage; },
        terminate() { terminated = true; },
      } as WorkerLike;
    };
    const g = await analyzeDecodedAudio({ samples: up, sampleRate: 44_100 }, {}, fake);
    expect(Math.abs(g.bpm - 120)).toBeLessThan(0.5);
    expect(terminated).toBe(true);
    expect(transferred).toHaveLength(1);
    expect(up.length).toBe(fx.samples.length * 4); // the caller's samples are not detached
  });
});
