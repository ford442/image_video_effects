/**
 * audioChecks.mjs: what is wrong with a stretch of shader sound (docs/AUDIO_OUT.md, "The audio
 * test"). Pure functions over samples, no GPU; scripts/verify-shader-audio.mjs renders the samples.
 */

export const AUDIO_LIMITS = {
  /** RMS below this (-60 dB) counts as silence. */
  silenceRms: 0.001,
  /** Mean of a channel, as an absolute value. */
  dcOffset: 0.01,
  /** Peak above this clips: the player clamps it. */
  peak: 1,
  /**
   * A block boundary is a click when the waveform bends there `jumpRatio` times harder than
   * anywhere in the samples around it, and by at least `jumpFloor` (-48 dB).
   */
  jumpRatio: 2.5,
  jumpFloor: 0.004,
};

/** Samples on each side of a boundary that show how sharply the sound itself bends. */
const JUMP_CONTEXT = 256;

/** Peak, RMS, mean and the count of samples that are not finite, for one channel. */
export function measure(channel) {
  let peak = 0;
  let sum = 0;
  let squares = 0;
  let bad = 0;
  for (const x of channel) {
    if (!Number.isFinite(x)) { bad++; continue; }
    peak = Math.max(peak, Math.abs(x));
    sum += x;
    squares += x * x;
  }
  const n = Math.max(1, channel.length - bad);
  return { peak, rms: Math.sqrt(squares / n), mean: sum / n, bad };
}

/** How far sample i is from the straight line through its neighbours. */
const bend = (x, i) => Math.abs(x[i + 1] - 2 * x[i] + x[i - 1]);

/** Block boundaries where the sound jumps or kinks: [{ frame, size }], largest first. */
export function boundaryJumps(channel, blockFrames, limits = AUDIO_LIMITS) {
  const jumps = [];
  for (let b = blockFrames; b + 1 < channel.length; b += blockFrames) {
    // A step between b-1 and b bends the curve at both.
    const size = Math.max(bend(channel, b - 1), bend(channel, b));
    if (!(size > limits.jumpFloor)) continue;
    let around = 0;
    const to = Math.min(channel.length - 2, b + JUMP_CONTEXT);
    for (let i = Math.max(1, b - JUMP_CONTEXT); i <= to; i++) {
      if (i < b - 1 || i > b) around = Math.max(around, bend(channel, i));
    }
    if (size > limits.jumpRatio * around) jumps.push({ frame: b, size });
  }
  return jumps.sort((a, b) => b.size - a.size);
}

/**
 * Everything wrong with a rendered stretch, as readable lines; empty when it is fine.
 * `mustSound: false` accepts silence, for slider positions that turn the sound off.
 */
export function audioProblems({ left, right, blockFrames, mustSound = true }, limits = AUDIO_LIMITS) {
  const problems = [];
  const channels = [['left', left, measure(left)], ['right', right, measure(right)]];
  for (const [name, samples, m] of channels) {
    if (m.bad > 0) {
      problems.push(`${name}: ${m.bad} samples are NaN or infinite, the first at frame ${samples.findIndex((x) => !Number.isFinite(x))}`);
      continue;
    }
    if (m.peak > limits.peak) problems.push(`${name}: clips, peak ${m.peak.toFixed(3)}`);
    if (Math.abs(m.mean) > limits.dcOffset) problems.push(`${name}: DC offset ${m.mean.toFixed(4)}`);
    const jumps = boundaryJumps(samples, blockFrames, limits);
    if (jumps.length > 0) {
      const worst = jumps[0];
      problems.push(`${name}: ${jumps.length} jumps at block boundaries, the worst ${worst.size.toFixed(4)} at frame ${worst.frame} (block ${worst.frame / blockFrames})`);
    }
  }
  if (mustSound && channels.every(([, , m]) => m.bad === 0 && m.rms < limits.silenceRms)) {
    problems.push(`silent: RMS ${Math.max(...channels.map(([, , m]) => m.rms)).toExponential(1)}`);
  }
  return problems;
}

/** 16-bit stereo WAV file, to listen to a render. */
export function wavFile(left, right, sampleRate) {
  const frames = left.length;
  const out = Buffer.alloc(44 + frames * 4);
  out.write('RIFF', 0);
  out.writeUInt32LE(36 + frames * 4, 4);
  out.write('WAVEfmt ', 8);
  out.writeUInt32LE(16, 16);
  out.writeUInt16LE(1, 20); // PCM
  out.writeUInt16LE(2, 22);
  out.writeUInt32LE(sampleRate, 24);
  out.writeUInt32LE(sampleRate * 4, 28);
  out.writeUInt16LE(4, 32);
  out.writeUInt16LE(16, 34);
  out.write('data', 36);
  out.writeUInt32LE(frames * 4, 40);
  const pcm = (x) => Math.round(Math.max(-1, Math.min(1, Number.isFinite(x) ? x : 0)) * 32767);
  for (let i = 0; i < frames; i++) {
    out.writeInt16LE(pcm(left[i]), 44 + i * 4);
    out.writeInt16LE(pcm(right[i]), 46 + i * 4);
  }
  return out;
}
