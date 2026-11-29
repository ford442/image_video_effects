import { describe, expect, it } from 'vitest';
import { decimate, estimateBeatGrid, fitBpm } from './estimate';
import { FIXTURE_SR, mulberry32, synthFixture, type Groove } from './synthFixtures';

const CASES: Array<{ bpm: number; groove: Groove; octaveOk: boolean }> = [
  { bpm: 68, groove: 'halftime', octaveOk: true },
  { bpm: 95, groove: 'hiphop', octaveOk: false },
  { bpm: 120, groove: 'four', octaveOk: false },
  { bpm: 128, groove: 'four', octaveOk: false },
  { bpm: 174, groove: 'dnb', octaveOk: true },
];

/** Beat position at `t` by linear interpolation over the tracked beats (what the bus does). */
function beatTimeNear(beats: readonly number[], t: number): number {
  let best = beats[0] ?? 0;
  for (const b of beats) if (Math.abs(b - t) < Math.abs(best - t)) best = b;
  return best;
}

describe('estimateBeatGrid (synthetic fixtures: 6.3 s pink-noise intro, 58% swing, 2-beat drop at 25 s)', () => {
  for (const { bpm, groove, octaveOk } of CASES) {
    describe(`${bpm} BPM ${groove}`, () => {
      const fx = synthFixture({ bpm, groove, seed: bpm });
      const grid = estimateBeatGrid(fx.samples, fx.sampleRate);
      const beats = grid.beatsSec ?? [];
      // The detected grid may be ×2 / ÷2 of the truth where allowed; compare on its own grid.
      const ratio = grid.bpm / bpm;
      const factor = Math.abs(ratio - 2) < 0.02 ? 2 : Math.abs(ratio - 0.5) < 0.01 ? 0.5 : 1;
      const spb = 60 / bpm;
      const truthStep = factor === 2 ? spb / 2 : spb;
      const nearestTruthErrMs = (t: number) => {
        const k = Math.round((t - fx.firstBeatSec) / truthStep);
        return Math.abs(t - (fx.firstBeatSec + k * truthStep)) * 1000;
      };

      it('BPM within ±0.5 (×2 / ÷2 only where the fixture allows it)', () => {
        if (!octaveOk) expect(factor).toBe(1);
        expect(Math.abs(grid.bpm - bpm * factor)).toBeLessThan(0.5);
      });

      it('first beat within 15 ms', () => {
        // Exact truth for 1× grids. A ÷2 grid may sit on either phase of the true beats (the
        // tracker picks the stronger), so there it must be one of the first two true beats.
        if (factor === 0.5) {
          expect(grid.firstBeatSec).toBeLessThan(fx.firstBeatSec + spb + 0.015);
          expect(nearestTruthErrMs(grid.firstBeatSec)).toBeLessThan(15);
        } else {
          expect(Math.abs(grid.firstBeatSec - fx.firstBeatSec) * 1000).toBeLessThan(15);
        }
        expect(beats[0]).toBe(grid.firstBeatSec);
      });

      it('phase error at 40 s (after the drop) under 15 ms: no cumulative drift', () => {
        expect(beats[beats.length - 1]).toBeGreaterThan(40);
        expect(nearestTruthErrMs(beatTimeNear(beats, 40))).toBeLessThan(15);
      });

      it('every tracked beat is on a true beat, through the drop', () => {
        for (const b of beats) expect(nearestTruthErrMs(b)).toBeLessThan(15);
        expect(beats.some((b) => b >= fx.dropStartSec - 0.015 && b < fx.dropEndSec + 0.015)).toBe(true);
      });

      it('is confident, ascending and ms-rounded', () => {
        expect(grid.confidence).toBeGreaterThan(0.35);
        for (let i = 1; i < beats.length; i++) expect(beats[i]).toBeGreaterThan(beats[i - 1] as number);
        for (const b of beats) expect(Math.round(b * 1000) / 1000).toBe(b);
        expect(grid).toMatchObject({ version: 1, barStride: 4, phaseOffsetBeats: 0, source: 'auto' });
      });
    });
  }

  it('is deterministic', () => {
    const fx = synthFixture({ bpm: 120, groove: 'four', durationSec: 20 });
    expect(estimateBeatGrid(fx.samples, fx.sampleRate)).toEqual(estimateBeatGrid(fx.samples, fx.sampleRate));
  });

  it('beatless pink noise is low-confidence', () => {
    const rnd = mulberry32(7);
    const samples = new Float32Array(FIXTURE_SR * 20);
    let b = 0;
    for (let i = 0; i < samples.length; i++) { b = 0.97 * b + (rnd() * 2 - 1) * 0.1; samples[i] = b; }
    expect(estimateBeatGrid(samples, FIXTURE_SR).confidence).toBeLessThan(0.35);
  });

  it('silence and too-short input give an empty, zero-confidence grid', () => {
    expect(estimateBeatGrid(new Float32Array(FIXTURE_SR * 10), FIXTURE_SR).confidence).toBe(0);
    const g = estimateBeatGrid(new Float32Array(100), FIXTURE_SR);
    expect(g.confidence).toBe(0);
    expect(g.beatsSec).toBeUndefined();
  });

  it('44.1 kHz input decimated ×4 gives the same tempo', () => {
    const fx = synthFixture({ bpm: 128, groove: 'four', durationSec: 20 });
    // Upsample 4× by sample-and-hold, then decimate back (the client's path).
    const up = new Float32Array(fx.samples.length * 4);
    for (let i = 0; i < up.length; i++) up[i] = fx.samples[i >> 2] as number;
    const down = decimate(up, 4);
    expect(down.length).toBe(fx.samples.length);
    const g = estimateBeatGrid(down, FIXTURE_SR);
    expect(Math.abs(g.bpm - 128)).toBeLessThan(0.5);
    expect(Math.abs(g.firstBeatSec - 6.3) * 1000).toBeLessThan(15);
  });

  it('fitBpm is the least-squares tempo', () => {
    expect(fitBpm([0, 0.5, 1, 1.5])).toBeCloseTo(120, 6);
    expect(fitBpm([1])).toBe(0);
  });
});
