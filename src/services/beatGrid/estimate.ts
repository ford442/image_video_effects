/**
 * estimate.ts — offline tempo + beat tracking for an audio file (#1513 Part A). Pure TS.
 *
 * Runs in the lazy beat-analysis worker (beatAnalysis.worker.ts) on mono samples already
 * decimated to ~11 kHz. Nothing here touches the DOM, so tests call it directly.
 *
 *   1. Onset strength: 3-band log spectral flux (sub-kick / body / hats), each band
 *      normalised by its own spread so hats cannot outvote the kick.
 *   2. Tempo: autocorrelation of the onset strength, weighted by a log-Gaussian prior around
 *      120 BPM (octave disambiguation), refined to a fractional lag.
 *   3. Beats: Ellis-2007 dynamic programming (onset score + log-period transition cost),
 *      then sub-frame peak refinement, so the grid is per-beat and does not drift.
 *   4. Downbeat (v1): leading/trailing beats with no onset under them are trimmed and beat 0
 *      goes on the strongest low-band onset among the first `barStride` beats.
 *
 * No AGPL code. BeatGridBackend lets an ML tracker (Beat This!, MIT) replace this later
 * without changing the BeatGrid contract.
 */

import type { BeatGrid } from '../../modulation/beatGrid';

export interface BeatEstimateOptions {
  /** Beats per bar for the downbeat choice (default 4). */
  barStride?: number;
  /** Centre of the tempo prior (default 120 BPM). */
  priorBpm?: number;
  /** Width of the tempo prior in octaves (default 1). */
  priorOctaves?: number;
  minBpm?: number;
  maxBpm?: number;
}

/** A tempo/beat estimator. The default is `estimateBeatGrid`; ML backends can implement it. */
export interface BeatGridBackend {
  readonly id: string;
  estimate(samples: Float32Array, sampleRate: number, options?: BeatEstimateOptions): BeatGrid | Promise<BeatGrid>;
}

/** Internal analysis frame layout (exported for tests). */
export const ANALYSIS_FFT = 512;
export const ANALYSIS_HOP = 64;
/** Flux compares against the frame this many hops back (~23 ms at 11 kHz). */
const FLUX_LAG = 4;
/** log(1 + γ|X|) compression. */
const LOG_GAMMA = 1000;
/** Ellis's transition tightness. */
const TIGHTNESS = 100;

/** Band edges in Hz: sub-kick, body, hats. */
const BANDS: ReadonlyArray<readonly [number, number, number]> = [
  [30, 150, 1.0],
  [150, 2000, 0.7],
  [2000, 5500, 0.4],
];

export interface OnsetStrength {
  /** Combined onset strength per frame (unit spread). */
  oss: Float32Array;
  /** Low (sub-kick) band flux per frame (unit spread). */
  low: Float32Array;
  /** Frames per second. */
  frameRate: number;
  /** Media time (s) of frame i is `i / frameRate + timeOffsetSec`. */
  timeOffsetSec: number;
}

function hann(n: number): Float32Array {
  const w = new Float32Array(n);
  for (let i = 0; i < n; i++) w[i] = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / n);
  return w;
}

/** In-place radix-2 FFT on (re, im). */
function fft(re: Float64Array, im: Float64Array): void {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) {
      const tr = re[i] as number; re[i] = re[j] as number; re[j] = tr;
      const ti = im[i] as number; im[i] = im[j] as number; im[j] = ti;
    }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = (-2 * Math.PI) / len;
    const wr = Math.cos(ang);
    const wi = Math.sin(ang);
    const half = len >> 1;
    for (let i = 0; i < n; i += len) {
      let cr = 1;
      let ci = 0;
      for (let k = 0; k < half; k++) {
        const a = i + k;
        const b = a + half;
        const br = re[b] as number;
        const bi = im[b] as number;
        const xr = br * cr - bi * ci;
        const xi = br * ci + bi * cr;
        re[b] = (re[a] as number) - xr; im[b] = (im[a] as number) - xi;
        re[a] = (re[a] as number) + xr; im[a] = (im[a] as number) + xi;
        const ncr = cr * wr - ci * wi;
        ci = cr * wi + ci * wr;
        cr = ncr;
      }
    }
  }
}

/** Spread used to normalise a band: mean + std (robust enough for flux, never 0). */
function spread(x: Float32Array): number {
  let s = 0;
  let s2 = 0;
  for (let i = 0; i < x.length; i++) { const v = x[i] as number; s += v; s2 += v * v; }
  const n = Math.max(1, x.length);
  const mean = s / n;
  const sd = Math.sqrt(Math.max(0, s2 / n - mean * mean));
  return mean + sd > 1e-9 ? mean + sd : 1;
}

/** 3-band log spectral flux. */
export function onsetStrength(samples: Float32Array, sampleRate: number): OnsetStrength {
  const N = ANALYSIS_FFT;
  const H = ANALYSIS_HOP;
  const frames = Math.max(0, Math.floor((samples.length - N) / H) + 1);
  const win = hann(N);
  const binsHz = sampleRate / N;
  const bandBins = BANDS.map(([lo, hi]) => [
    Math.max(1, Math.round(lo / binsHz)),
    Math.min(N / 2 - 1, Math.round(hi / binsHz)),
  ] as const);
  const kMax = Math.max(...bandBins.map(([, hi]) => hi)) + 1;
  // Ring of the last FLUX_LAG+1 log spectra.
  const ring: Float32Array[] = [];
  for (let i = 0; i <= FLUX_LAG; i++) ring.push(new Float32Array(kMax));
  const flux = BANDS.map(() => new Float32Array(frames));
  const re = new Float64Array(N);
  const im = new Float64Array(N);
  for (let f = 0; f < frames; f++) {
    const off = f * H;
    for (let i = 0; i < N; i++) { re[i] = (samples[off + i] ?? 0) * (win[i] as number); im[i] = 0; }
    fft(re, im);
    const cur = ring[f % (FLUX_LAG + 1)] as Float32Array;
    for (let k = 0; k < kMax; k++) {
      const r = re[k] as number;
      const m = im[k] as number;
      cur[k] = Math.log1p((LOG_GAMMA * Math.sqrt(r * r + m * m)) / N);
    }
    if (f < FLUX_LAG) continue;
    const prev = ring[(f - FLUX_LAG) % (FLUX_LAG + 1)] as Float32Array;
    bandBins.forEach(([lo, hi], b) => {
      let s = 0;
      for (let k = lo; k <= hi; k++) { const d = (cur[k] as number) - (prev[k] as number); if (d > 0) s += d; }
      (flux[b] as Float32Array)[f] = s / (hi - lo + 1);
    });
  }
  const oss = new Float32Array(frames);
  const norms = flux.map(spread);
  flux.forEach((band, b) => {
    const w = (BANDS[b] as readonly [number, number, number])[2] / (norms[b] as number);
    for (let i = 0; i < frames; i++) oss[i] = (oss[i] as number) + (band[i] as number) * w;
  });
  const low = flux[0] as Float32Array;
  const lowNorm = norms[0] as number;
  const lowN = new Float32Array(frames);
  for (let i = 0; i < frames; i++) lowN[i] = (low[i] as number) / lowNorm;
  // Calibrated so a sharp onset at t peaks at frame time t: the flux of frame f compares
  // window starts f·H and (f-LAG)·H, so it peaks once the attack is inside the newer window.
  const timeOffsetSec = (N * 0.5 - (FLUX_LAG * H) * 0.5) / sampleRate + ONSET_LATENCY_FRAMES * H / sampleRate;
  return { oss, low: lowN, frameRate: sampleRate / H, timeOffsetSec };
}

/** Empirical latency correction (frames): the flux peak trails a sharp attack by ~2 hops. */
const ONSET_LATENCY_FRAMES = 2.1;
/** An edge beat is kept while its onset is this many times the beats before it. */
const EDGE_CONTRAST = 1.6;

export interface TempoEstimate {
  bpm: number;
  /** Beat period in frames (fractional). */
  periodFrames: number;
  /** Normalised autocorrelation peak, 0..1. */
  strength: number;
}

const HARMONICS = [1, 2, 4] as const;

/** Largest autocorrelation value within ±radius of `lag`. */
function peakNear(ac: Float64Array, lag: number, radius: number): number {
  let m = 0;
  for (let l = Math.max(0, lag - radius); l <= Math.min(ac.length - 1, lag + radius); l++) m = Math.max(m, ac[l] as number);
  return m;
}

/** Tempo by autocorrelation with a log-Gaussian prior around `priorBpm`. */
export function estimateTempo(
  oss: Float32Array,
  frameRate: number,
  { priorBpm = 120, priorOctaves = 1, minBpm = 50, maxBpm = 240 }: BeatEstimateOptions = {},
): TempoEstimate {
  const n = oss.length;
  // Remove a ~1 s moving average so the autocorrelation sees periodicity, not loudness.
  const hp = new Float32Array(n);
  const half = Math.round(frameRate * 0.5);
  let acc = 0;
  let count = 0;
  let lo = 0;
  let hi = -1;
  for (let i = 0; i < n; i++) {
    while (hi < Math.min(n - 1, i + half)) { hi++; acc += oss[hi] as number; count++; }
    while (lo < i - half) { acc -= oss[lo] as number; lo++; count--; }
    hp[i] = Math.max(0, (oss[i] as number) - acc / Math.max(1, count));
  }
  const minLag = Math.max(2, Math.floor((60 * frameRate) / maxBpm));
  const maxLag = Math.min(n - 1, Math.ceil((60 * frameRate) / minBpm));
  // Metrical harmonics: a beat period P should also repeat at 2P and 4P (half bar / bar),
  // which rejects 2/3 and 3/2 tempos that a single autocorrelation peak cannot.
  const acMax = Math.min(n - 1, HARMONICS[HARMONICS.length - 1] as number * (maxLag + 1));
  let e0 = 0;
  for (let i = 0; i < n; i++) e0 += (hp[i] as number) ** 2;
  const ac = new Float64Array(acMax + 2);
  for (let lag = minLag - 1; lag <= acMax + 1 && lag < n; lag++) {
    let s = 0;
    for (let i = lag; i < n; i++) s += (hp[i] as number) * (hp[i - lag] as number);
    ac[lag] = s / Math.max(1, n - lag);
  }
  const norm = e0 / Math.max(1, n) || 1;
  let best = -Infinity;
  let bestLag = Math.round((60 * frameRate) / priorBpm);
  for (let lag = minLag; lag <= maxLag; lag++) {
    const a = ac[lag] as number;
    // Only local maxima are tempo candidates.
    if (!(a >= (ac[lag - 1] as number) && a >= (ac[lag + 1] as number))) continue;
    const bpm = (60 * frameRate) / lag;
    const z = Math.log2(bpm / priorBpm) / priorOctaves;
    let harm = 0;
    for (const h of HARMONICS) harm += peakNear(ac, lag * h, h);
    const score = harm * Math.exp(-0.5 * z * z);
    if (score > best) { best = score; bestLag = lag; }
  }
  const y0 = ac[bestLag - 1] ?? 0;
  const y1 = ac[bestLag] ?? 0;
  const y2 = ac[bestLag + 1] ?? 0;
  const den = y0 - 2 * y1 + y2;
  const frac = den < 0 ? Math.max(-0.5, Math.min(0.5, (0.5 * (y0 - y2)) / den)) : 0;
  const periodFrames = bestLag + frac;
  return { bpm: (60 * frameRate) / periodFrames, periodFrames, strength: Math.max(0, Math.min(1, y1 / norm)) };
}

/** Ellis-2007 dynamic-programming beat tracker. Returns beat frame indices (ascending). */
export function trackBeats(oss: Float32Array, periodFrames: number, tightness = TIGHTNESS): number[] {
  const n = oss.length;
  if (n === 0 || !(periodFrames > 1)) return [];
  // Local score: onset strength smoothed by a Gaussian of width period/32.
  const sigma = Math.max(1, periodFrames / 32);
  const r = Math.ceil(sigma * 3);
  const kern = new Float32Array(2 * r + 1);
  for (let i = -r; i <= r; i++) kern[i + r] = Math.exp(-0.5 * (i / sigma) ** 2);
  const local = new Float64Array(n);
  for (let i = 0; i < n; i++) {
    let s = 0;
    for (let k = -r; k <= r; k++) s += (oss[i + k] ?? 0) * (kern[k + r] as number);
    local[i] = s;
  }
  let mean = 0;
  for (let i = 0; i < n; i++) mean += local[i] as number;
  mean /= n;
  let sd = 0;
  for (let i = 0; i < n; i++) sd += ((local[i] as number) - mean) ** 2;
  sd = Math.sqrt(sd / n) || 1;
  for (let i = 0; i < n; i++) local[i] = (local[i] as number) / sd;

  const cum = new Float64Array(n);
  const back = new Int32Array(n).fill(-1);
  const lo = Math.round(2 * periodFrames);
  const hi = Math.max(1, Math.round(periodFrames / 2));
  // Precompute the transition cost per distance.
  const cost = new Float64Array(lo + 1);
  for (let d = hi; d <= lo; d++) cost[d] = -tightness * Math.log(d / periodFrames) ** 2;
  for (let i = 0; i < n; i++) {
    let best = -Infinity;
    let arg = -1;
    for (let d = hi; d <= lo && i - d >= 0; d++) {
      const s = (cum[i - d] as number) + (cost[d] as number);
      if (s > best) { best = s; arg = i - d; }
    }
    cum[i] = (local[i] as number) + (arg >= 0 && best > 0 ? best : 0);
    back[i] = arg >= 0 && best > 0 ? arg : -1;
  }
  // The last beat: the last local maximum of cum within one period of the strongest tail.
  const maxima: number[] = [];
  for (let i = 1; i < n - 1; i++) if ((cum[i] as number) >= (cum[i - 1] as number) && (cum[i] as number) > (cum[i + 1] as number)) maxima.push(i);
  if (maxima.length === 0) return [];
  const vals = maxima.map((i) => cum[i] as number).sort((a, b) => a - b);
  const median = vals[Math.floor(vals.length / 2)] as number;
  let end = maxima[maxima.length - 1] as number;
  for (let j = maxima.length - 1; j >= 0; j--) {
    const m = maxima[j] as number;
    if ((cum[m] as number) > 0.5 * median) { end = m; break; }
  }
  // Pick the best-scoring frame in the final period (the tracker's natural endpoint).
  let bestEnd = end;
  for (let i = Math.max(0, end - Math.round(periodFrames)); i <= end; i++) if ((cum[i] as number) > (cum[bestEnd] as number)) bestEnd = i;
  const beats: number[] = [];
  for (let i = bestEnd; i >= 0; i = back[i] as number) {
    beats.push(i);
    if ((back[i] as number) < 0) break;
  }
  beats.reverse();
  return beats;
}

/** Fractional frame of the onset peak near `frame` (parabolic interpolation). */
function refinePeak(oss: Float32Array, frame: number, radius: number): { at: number; value: number } {
  let arg = frame;
  for (let i = Math.max(1, frame - radius); i <= Math.min(oss.length - 2, frame + radius); i++) {
    if ((oss[i] as number) > (oss[arg] as number)) arg = i;
  }
  const y0 = oss[arg - 1] ?? 0;
  const y1 = oss[arg] ?? 0;
  const y2 = oss[arg + 1] ?? 0;
  const den = y0 - 2 * y1 + y2;
  const frac = den < 0 ? Math.max(-0.5, Math.min(0.5, (0.5 * (y0 - y2)) / den)) : 0;
  return { at: arg + frac, value: y1 };
}

const median = (xs: readonly number[]): number => {
  if (xs.length === 0) return 0;
  const s = [...xs].sort((a, b) => a - b);
  const m = s.length >> 1;
  return s.length % 2 ? (s[m] as number) : ((s[m - 1] as number) + (s[m] as number)) / 2;
};

/** A grid that says "no tempo found": callers show the manual / tap fallback. */
export function emptyBeatGrid(bpm = 120): BeatGrid {
  return { version: 1, bpm, firstBeatSec: 0, barStride: 4, phaseOffsetBeats: 0, confidence: 0, source: 'auto' };
}

/** Full analysis: mono samples → BeatGrid. */
export function estimateBeatGrid(
  samples: Float32Array,
  sampleRate: number,
  options: BeatEstimateOptions = {},
): BeatGrid {
  const barStride = Math.max(1, Math.round(options.barStride ?? 4));
  if (!(sampleRate > 0) || samples.length < ANALYSIS_FFT * 8) return { ...emptyBeatGrid(), barStride };
  const { oss, low, frameRate, timeOffsetSec } = onsetStrength(samples, sampleRate);
  const tempo = estimateTempo(oss, frameRate, options);
  const frames = trackBeats(oss, tempo.periodFrames);
  if (frames.length < 4) return { ...emptyBeatGrid(tempo.bpm), barStride };

  // Refine each beat onto its onset peak; beats with no onset under them (silence,
  // a beatless intro) keep the tracker's position.
  const radius = Math.max(2, Math.round(tempo.periodFrames / 16));
  const peaks = frames.map((f) => refinePeak(oss, f, radius));
  const strong = median(peaks.map((p) => p.value));
  const onBeat = peaks.map((p) => p.value > 0.35 * strong);
  let first = onBeat.indexOf(true);
  let last = onBeat.lastIndexOf(true);
  if (first < 0) return { ...emptyBeatGrid(tempo.bpm), barStride };
  // A first hit right after a loud intro is masked (its flux is measured against the
  // intro): take one more beat at each edge if it still stands out from the beats beyond it.
  const floor = (from: number, to: number) => median(peaks.slice(Math.max(0, from), Math.max(0, to)).map((p) => p.value));
  const standsOut = (j: number, f: number) => {
    const v = (peaks[j] as { value: number }).value;
    return v > 0.15 * strong && f > 0 && v > EDGE_CONTRAST * f;
  };
  if (first > 1 && standsOut(first - 1, floor(first - 9, first - 1))) first--;
  if (last < peaks.length - 2 && standsOut(last + 1, floor(last + 2, last + 10))) last++;
  // Downbeat: the bar phase with the strongest low-band onsets across the whole track
  // (ties go to the earliest phase), then the first beat on that phase.
  // Mean, not sum: a phase is not penalised for the masked edge beats it lacks.
  const phaseSum = new Array<number>(barStride).fill(0);
  const phaseN = new Array<number>(barStride).fill(0);
  for (let j = first; j <= last; j++) {
    if (!onBeat[j]) continue;
    const p = (j - first) % barStride;
    phaseSum[p] = (phaseSum[p] as number) + refinePeak(low, frames[j] as number, radius).value;
    phaseN[p] = (phaseN[p] as number) + 1;
  }
  const phaseScore = phaseSum.map((v, p) => v / Math.max(1, phaseN[p] as number));
  const bestPhase = Math.max(...phaseScore);
  const phase = Math.max(0, phaseScore.findIndex((v) => v >= bestPhase * 0.9));
  if (last - (first + phase) >= 3) first += phase;
  const times: number[] = [];
  for (let j = first; j <= last; j++) {
    const refine = onBeat[j] || j === first || j === last;
    const at = refine ? (peaks[j] as { at: number }).at : (frames[j] as number);
    times.push(at / frameRate + timeOffsetSec);
  }
  // Monotonic + ms-rounded.
  const beatsSec: number[] = [];
  for (const t of times) {
    const r = Math.round(t * 1000) / 1000;
    if (beatsSec.length === 0 || r > (beatsSec[beatsSec.length - 1] as number)) beatsSec.push(r);
  }
  const ibis: number[] = [];
  for (let i = 1; i < beatsSec.length; i++) ibis.push((beatsSec[i] as number) - (beatsSec[i - 1] as number));
  const bpm = fitBpm(beatsSec) || tempo.bpm;

  // Confidence: how much stronger the onsets are on the beats than overall, times how
  // regular the beat spacing is.
  let ossMean = 0;
  for (let i = 0; i < oss.length; i++) ossMean += oss[i] as number;
  ossMean /= Math.max(1, oss.length);
  const beatMean = peaks.slice(first, last + 1).reduce((s, p) => s + p.value, 0) / Math.max(1, last - first + 1);
  const ratio = ossMean > 0 ? beatMean / ossMean : 0;
  const med = median(ibis);
  const mad = median(ibis.map((x) => Math.abs(x - med)));
  const regularity = med > 0 ? Math.max(0, Math.min(1, 1 - (6 * mad) / med)) : 0;
  const confidence = Math.max(0, Math.min(1, ((ratio - 1.5) / 3) * regularity));

  return {
    version: 1,
    bpm: Math.round(bpm * 1000) / 1000,
    firstBeatSec: beatsSec[0] as number,
    beatsSec,
    barStride,
    phaseOffsetBeats: 0,
    confidence: Math.round(confidence * 1000) / 1000,
    source: 'auto',
  };
}

/** Least-squares tempo through the beat timestamps (robust to the frame quantisation of any one beat). */
export function fitBpm(beatsSec: readonly number[]): number {
  const n = beatsSec.length;
  if (n < 2) return 0;
  let sx = 0; let sy = 0; let sxx = 0; let sxy = 0;
  for (let i = 0; i < n; i++) {
    const y = beatsSec[i] as number;
    sx += i; sy += y; sxx += i * i; sxy += i * y;
  }
  const slope = (n * sxy - sx * sy) / (n * sxx - sx * sx);
  return slope > 0 ? 60 / slope : 0;
}

/** Windowed-sinc decimation by an integer factor (anti-aliased). */
export function decimate(samples: Float32Array, factor: number): Float32Array {
  const q = Math.max(1, Math.floor(factor));
  if (q === 1) return samples;
  const taps = 8 * q + 1;
  const mid = (taps - 1) / 2;
  const h = new Float32Array(taps);
  let sum = 0;
  for (let i = 0; i < taps; i++) {
    const x = i - mid;
    const sinc = x === 0 ? 1 : Math.sin((Math.PI * x) / q) / ((Math.PI * x) / q);
    const w = 0.42 - 0.5 * Math.cos((2 * Math.PI * i) / (taps - 1)) + 0.08 * Math.cos((4 * Math.PI * i) / (taps - 1));
    h[i] = sinc * w;
    sum += h[i] as number;
  }
  for (let i = 0; i < taps; i++) h[i] = (h[i] as number) / sum;
  const out = new Float32Array(Math.floor(samples.length / q));
  for (let o = 0; o < out.length; o++) {
    const c = o * q;
    let s = 0;
    for (let i = 0; i < taps; i++) s += (samples[c + i - mid] ?? 0) * (h[i] as number);
    out[o] = s;
  }
  return out;
}

/** The built-in backend: spectral flux + autocorrelation tempo + Ellis DP tracking. */
export const fluxDpBackend: BeatGridBackend = { id: 'flux-dp', estimate: estimateBeatGrid };
