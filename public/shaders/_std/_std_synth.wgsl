// ═══════════════════════════════════════════════════════════════════
//  _std/_std_synth.wgsl — sound synthesis for audio_main
//  @std-module synth
//  @std-version 1
//  @requires math, hash
//
//  Building blocks for shaders that MAKE sound (docs/AUDIO_OUT.md).
//  Reading sound is _std_audio.wgsl; the two share nothing.
//
//  Pure functions, no bindings. Phases are turns (0..1), not radians.
//  `step` is turns per sample: hz / f32(audioParams.sampleRate).
//  `n` is the sample index within the block: f32(gid.x).
// ═══════════════════════════════════════════════════════════════════

/// Pitch of a MIDI note number in Hz; 69 is A4 = 440, 12 per octave, fractions allowed.
/// @range > 0
/// @cost 1 exp2
fn synthNoteHz(note: f32) -> f32 {
  return 440.0 * exp2((note - 69.0) / 12.0);
}

/// Wrapped phase n samples after `start`, at constant pitch. Pass n = blockFrames for the phase to
/// store for the next block.
/// @range [0, 1)
/// @cost 1 fract
fn synthPhase(start: f32, step: f32, n: f32) -> f32 {
  return fract(start + step * n);
}

/// Wrapped phase n samples after `start` while the pitch glides linearly from step0 to step1 over
/// `frames` samples. Use it whenever pitch follows a slider: a pitch that jumps is audible.
/// @range [0, 1)
/// @cost 1 div
fn synthGlidePhase(start: f32, step0: f32, step1: f32, n: f32, frames: f32) -> f32 {
  return fract(start + n * (step0 + 0.5 * (step1 - step0) * n / frames));
}

/// Linear ramp across a block that arrives at `to` on its last sample, so the next block can start
/// from `to`. Use it for every level that changes between blocks.
/// @range [min(from, to), max(from, to)]
/// @cost 1 div
fn synthRamp(from_: f32, to: f32, n: f32, frames: f32) -> f32 {
  return mix(from_, to, saturate((n + 1.0) / frames));
}

/// Sine of a phase in turns.
/// @range [-1, 1]
/// @cost 1 sin
fn synthSine(phase: f32) -> f32 {
  return sin(TAU * fract(phase));
}

/// PolyBLEP: the correction that rounds off a unit step at phase 0 and removes most of its aliasing.
/// @range [-1, 1]
/// @cost 1 div
fn synthPolyBlep(phase: f32, step: f32) -> f32 {
  let d = clamp(step, 1e-7, 0.5);
  if (phase < d) {
    let t = phase / d;
    return t + t - t * t - 1.0;
  }
  if (phase > 1.0 - d) {
    let t = (phase - 1.0) / d;
    return t * t + t + t + 1.0;
  }
  return 0.0;
}

/// Band-limited rising saw. Phase must already be wrapped to 0..1.
/// @range about [-1, 1]
/// @cost 1 synthPolyBlep
fn synthSaw(phase: f32, step: f32) -> f32 {
  return 2.0 * phase - 1.0 - synthPolyBlep(phase, step);
}

/// Band-limited square, zero mean at every width. `width` is the high part of the period
/// (0.5 = square). Phase must already be wrapped to 0..1.
/// @range about [-2, 2]; [-1, 1] at width 0.5
/// @cost 2 synthPolyBlep
fn synthSquare(phase: f32, step: f32, width: f32) -> f32 {
  let w = clamp(width, 0.02, 0.98);
  let naive = select(-1.0, 1.0, phase < w) - (2.0 * w - 1.0);
  return naive + synthPolyBlep(phase, step) - synthPolyBlep(fract(phase + 1.0 - w), step);
}

/// Gain of one partial of an additive sound: 1 below 0.4 of the sample rate, 0 from 0.48 on, so
/// nothing folds back at 44.1 kHz. `step` is the partial's own step.
/// @range [0, 1]
/// @cost 1 smoothstep
fn synthPartialGain(step: f32) -> f32 {
  return 1.0 - smoothstep(0.4, 0.48, abs(step));
}

/// White noise for stream sample `frame` (audioParams.startFrame + gid.x). The same pair always
/// gives the same value; use one seed per voice or channel.
/// @range [-1, 1)
/// @cost 1 pcg2d
fn synthNoise(frame: u32, seed: u32) -> f32 {
  return f32(pcg2d(vec2<u32>(frame, seed)).x >> 8u) / 8388608.0 - 1.0;
}

/// Factor by which a free decay shrinks over n samples; it falls 60 dB in `t60` seconds. Multiply
/// the level from the previous block by it.
/// @range (0, 1]
/// @cost 1 exp, 1 div
fn synthDecay(n: f32, t60: f32, sampleRate: f32) -> f32 {
  return exp(-6.90775528 * n / (max(t60, 1e-4) * sampleRate));
}

/// Attack-decay envelope of a note `t` seconds old: a raised-cosine attack, then a 60 dB fall in
/// `t60` seconds. Zero before the note.
/// @range [0, 1]
/// @cost 1 cos, 1 exp
fn synthEnvelope(t: f32, attack: f32, t60: f32) -> f32 {
  if (t <= 0.0) {
    return 0.0;
  }
  let a = max(attack, 1e-4);
  let rise = 0.5 - 0.5 * cos(PI * saturate(t / a));
  return rise * exp(-6.90775528 * max(t - a, 0.0) / max(t60, 1e-4));
}

/// Soft clip: slope 1 at 0, smooth, exactly ±1 from ±3 on. The last thing before audioOut when
/// voices add up.
/// @range [-1, 1]
/// @cost 1 div
fn synthSoftClip(x: f32) -> f32 {
  let v = clamp(x, -3.0, 3.0);
  return v * (27.0 + v * v) / (27.0 + 9.0 * v * v);
}

/// Equal-power pan gains (x = left, y = right); pan is -1 (left) .. 1 (right). The centre is 0.707
/// on both sides, so a sound keeps its loudness as it moves.
/// @range [0, 1]
/// @cost 1 sin, 1 cos
fn synthPan(pan: f32) -> vec2<f32> {
  let a = (clamp(pan, -1.0, 1.0) + 1.0) * 0.25 * PI;
  return vec2<f32>(cos(a), sin(a));
}
