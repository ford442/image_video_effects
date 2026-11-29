/**
 * synthFixtures.ts — seeded synthetic drum tracks for the beat estimator tests (no binaries).
 *
 * Every fixture: a 6.3 s beatless pink-noise intro, then a groove whose first beat (a kick)
 * is at exactly INTRO_SEC, hats on 16ths with 58% swing, and a 2-beat silent drop starting
 * on the first beat at or after 25 s.
 */

export const FIXTURE_SR = 11_025;
export const INTRO_SEC = 6.3;
export const DROP_AT_SEC = 25;
export const SWING = 0.58;

export type Groove = 'four' | 'hiphop' | 'halftime' | 'dnb';

export interface FixtureSpec {
  bpm: number;
  groove: Groove;
  durationSec?: number;
  seed?: number;
}

export interface Fixture {
  samples: Float32Array;
  sampleRate: number;
  bpm: number;
  firstBeatSec: number;
  /** True beat times (including through the drop). */
  beatAt(i: number): number;
  dropStartSec: number;
  dropEndSec: number;
}

export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function addKick(out: Float32Array, sr: number, at: number, gain = 0.9): void {
  const start = Math.round(at * sr);
  const len = Math.round(0.35 * sr);
  let phase = 0;
  for (let i = 0; i < len && start + i < out.length; i++) {
    const t = i / sr;
    const f = 48 + 110 * Math.exp(-t / 0.035);
    phase += (2 * Math.PI * f) / sr;
    const click = i < sr * 0.002 ? 0.4 * (1 - i / (sr * 0.002)) : 0;
    out[start + i] = (out[start + i] ?? 0) + gain * (Math.sin(phase) * Math.exp(-t / 0.22) + click);
  }
}

function addSnare(out: Float32Array, sr: number, at: number, rnd: () => number, gain = 0.5): void {
  const start = Math.round(at * sr);
  const len = Math.round(0.2 * sr);
  let phase = 0;
  for (let i = 0; i < len && start + i < out.length; i++) {
    const t = i / sr;
    phase += (2 * Math.PI * 185) / sr;
    const v = (rnd() * 2 - 1) * Math.exp(-t / 0.06) + 0.6 * Math.sin(phase) * Math.exp(-t / 0.04);
    out[start + i] = (out[start + i] ?? 0) + gain * v;
  }
}

function addHat(out: Float32Array, sr: number, at: number, rnd: () => number, gain = 0.12): void {
  const start = Math.round(at * sr);
  const len = Math.round(0.05 * sr);
  let prev = 0;
  for (let i = 0; i < len && start + i < out.length; i++) {
    const n = rnd() * 2 - 1;
    const hp = n - prev; // crude high-pass
    prev = n;
    out[start + i] = (out[start + i] ?? 0) + gain * hp * Math.exp(-(i / sr) / 0.015);
  }
}

/** Paul Kellet's pink-noise filter. */
function addPinkNoise(out: Float32Array, from: number, to: number, rnd: () => number, gain: number): void {
  let b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
  for (let i = from; i < to && i < out.length; i++) {
    const w = rnd() * 2 - 1;
    b0 = 0.99886 * b0 + w * 0.0555179;
    b1 = 0.99332 * b1 + w * 0.0750759;
    b2 = 0.969 * b2 + w * 0.153852;
    b3 = 0.8665 * b3 + w * 0.3104856;
    b4 = 0.55 * b4 + w * 0.5329522;
    b5 = -0.7616 * b5 - w * 0.016898;
    const pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362;
    b6 = w * 0.115926;
    out[i] = (out[i] ?? 0) + pink * gain * 0.11;
  }
}

/** Hits within one bar (in beats) per groove. */
const GROOVES: Record<Groove, { kick: number[]; snare: number[] }> = {
  four: { kick: [0, 1, 2, 3], snare: [1, 3] },
  hiphop: { kick: [0, 1.75, 2.5], snare: [1, 3] },
  halftime: { kick: [0, 2], snare: [1, 3] },
  dnb: { kick: [0, 2.5], snare: [1, 3] },
};

export function synthFixture({ bpm, groove, durationSec = 45, seed = 1 }: FixtureSpec): Fixture {
  const sr = FIXTURE_SR;
  const rnd = mulberry32(seed);
  const out = new Float32Array(Math.round(durationSec * sr));
  const spb = 60 / bpm;
  addPinkNoise(out, 0, Math.round(INTRO_SEC * sr), rnd, 0.6);
  const beatAt = (i: number) => INTRO_SEC + i * spb;
  let dropBeat = Math.ceil((DROP_AT_SEC - INTRO_SEC) / spb - 1e-9);
  if (dropBeat < 0) dropBeat = 0;
  const dropStartSec = beatAt(dropBeat);
  const dropEndSec = beatAt(dropBeat + 2);
  const inDrop = (t: number) => t >= dropStartSec - 1e-9 && t < dropEndSec - 1e-9;
  const { kick, snare } = GROOVES[groove];
  for (let bar = 0; INTRO_SEC + bar * 4 * spb < durationSec; bar++) {
    const barStart = INTRO_SEC + bar * 4 * spb;
    for (const k of kick) { const t = barStart + k * spb; if (!inDrop(t)) addKick(out, sr, t); }
    for (const s of snare) { const t = barStart + s * spb; if (!inDrop(t)) addSnare(out, sr, t, rnd); }
    for (let b = 0; b < 4; b++) {
      for (let s = 0; s < 4; s++) {
        // 58% swing: in each 8th-note pair of 16ths, the first takes 58% of the 8th.
        const pos = Math.floor(s / 2) * 0.5 + (s % 2 ? SWING * 0.5 : 0);
        const t = barStart + (b + pos) * spb;
        if (!inDrop(t)) addHat(out, sr, t, rnd, s === 0 ? 0.14 : 0.09);
      }
    }
  }
  return { samples: out, sampleRate: sr, bpm, firstBeatSec: INTRO_SEC, beatAt, dropStartSec, dropEndSec };
}
