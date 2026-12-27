// ═══════════════════════════════════════════════════════════════════
//  Scanline Sonata
//  Category: image
//  Features: audio-output, mouse-driven
//
//  Makes sound: plays the picture like a piano roll. A playhead sweeps across the input. The image
//  is cut into 32 rows, one note of a pentatonic scale each, high at the top; how bright a row is
//  under the playhead is how loud its note is. Hold the pointer down to play the spot under it.
//
//  Both entry points read the same picture through rowLevel() at the same playheadX().
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const PI: f32 = 3.14159265358979;
const TAU: f32 = 6.28318530717959;
const ROWS: u32 = 32u;
/// Loudest the whole chord gets before the soft clip.
const FULL_LEVEL: f32 = 0.6;
/// Seconds a note takes to cover 63 % of the way to a new level.
const ENVELOPE_SECONDS: f32 = 0.03;

// ── Shared by the sound and the picture ────────────────────────────

/// Where the playhead is, 0..1 across the image.
fn playheadX() -> f32 {
  // Sweeps of 16, 8, 4, 2 or 1 seconds: halving the time keeps the playhead near where it was.
  let sweeps = exp2(round(u.zoom_params.x * 4.0)) / 16.0;
  return select(fract(u.config.x * sweeps), clamp(u.zoom_config.y, 0.0, 1.0), u.zoom_config.w > 0.5);
}

/// 0..1, loudness of row k (0 = lowest, at the bottom) at image position x.
fn rowLevel(k: u32, x: f32) -> f32 {
  let top = 1.0 - (f32(k) + 1.0) / f32(ROWS);
  var light = 0.0;
  for (var i = 0; i < 3; i++) {
    let uv = vec2<f32>(x, top + (f32(i) + 0.5) / (3.0 * f32(ROWS)));
    light += dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
  }
  // The Contrast slider leaves only the brightest rows sounding.
  return pow(clamp(light / 3.0, 0.0, 1.0), mix(1.0, 6.0, u.zoom_params.y));
}

/// Pitch of row k: minor pentatonic, five notes to the octave, from 55..220 Hz up.
fn rowHz(k: u32) -> f32 {
  let scale = array<f32, 5>(0.0, 3.0, 5.0, 7.0, 10.0);
  let semitones = scale[k % 5u] + 12.0 * f32(k / 5u);
  return 55.0 * exp2(2.0 * u.zoom_params.z + semitones / 12.0);
}

// ── Copied verbatim from _std/_std_synth.wgsl ──────────────────────

fn synthGlidePhase(start: f32, step0: f32, step1: f32, n: f32, frames: f32) -> f32 {
  return fract(start + n * (step0 + 0.5 * (step1 - step0) * n / frames));
}

fn synthRamp(from_: f32, to: f32, n: f32, frames: f32) -> f32 {
  return mix(from_, to, saturate((n + 1.0) / frames));
}

fn synthSine(phase: f32) -> f32 {
  return sin(TAU * fract(phase));
}

fn synthPartialGain(step: f32) -> f32 {
  return 1.0 - smoothstep(0.4, 0.48, abs(step));
}

fn synthSoftClip(x: f32) -> f32 {
  let v = clamp(x, -3.0, 3.0);
  return v * (27.0 + v * v) / (27.0 + 9.0 * v * v);
}

fn synthPan(pan: f32) -> vec2<f32> {
  let a = (clamp(pan, -1.0, 1.0) + 1.0) * 0.25 * PI;
  return vec2<f32>(cos(a), sin(a));
}

// ── Sound ──────────────────────────────────────────────────────────
// audioState[k]    = row k at the end of the block: (phase, step, level, brightness under the playhead)
// audioState[ROWS] = (left gain, right gain, 0, 0): the sound follows the playhead across the room.
//
// Invocation k reads the picture for row k only and leaves the brightness in state for the next
// block. The other way, every sample reading every row, costs 16 times the texture reads for 11 ms.

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);
  let rate = f32(audioParams.sampleRate);
  let chase = 1.0 - exp(-frames / (ENVELOPE_SECONDS * rate));

  // A bright picture opens every row. Loudness grows with the root of the summed power, so divide by
  // that once it passes one full note.
  var power = 0.0;
  for (var k = 0u; k < ROWS; k++) { power += audioStatePrev[k].w * audioStatePrev[k].w; }
  let scale = FULL_LEVEL * u.zoom_params.w / max(1.0, sqrt(power));

  var sum = 0.0;
  for (var k = 0u; k < ROWS; k++) {
    let was = audioStatePrev[k];
    let step1 = rowHz(k) / rate;
    let step0 = select(was.y, step1, audioParams.reset == 1u);
    // High notes sound louder than low ones at the same level.
    let tilt = exp2(-0.07 * f32(k)) * synthPartialGain(step1);
    let level = mix(was.z, was.w * scale * tilt, chase);
    // Rows start apart, or a bright column would hit all its peaks at once.
    let apart = fract(0.5 * f32(k * k) / f32(ROWS));
    sum += synthRamp(was.z, level, n, frames) * synthSine(synthGlidePhase(was.x, step0, step1, n, frames) + apart);
    if (gid.x == k) {
      audioState[k] = vec4<f32>(
        synthGlidePhase(was.x, step0, step1, frames, frames), step1, level, rowLevel(k, playheadX()));
    }
  }

  let room = audioStatePrev[ROWS].xy;
  let goal = mix(room, synthPan(1.2 * playheadX() - 0.6), chase);
  let gain = vec2<f32>(synthRamp(room.x, goal.x, n, frames), synthRamp(room.y, goal.y, n, frames));
  audioOut[gid.x] = synthSoftClip(sum) * gain;
  if (gid.x == ROWS) {
    audioState[ROWS] = vec4<f32>(goal, 0.0, 0.0);
  }
}

// ── Picture ────────────────────────────────────────────────────────

fn hue(h: f32) -> vec3<f32> {
  return 0.5 + 0.5 * cos(TAU * (vec3<f32>(h) + vec3<f32>(0.0, 0.33, 0.67)));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let coord = vec2<i32>(gid.xy);
  if (any(vec2<f32>(gid.xy) >= res)) { return; }
  let uv = (vec2<f32>(coord) + 0.5) / res;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  let row_y = (1.0 - uv.y) * f32(ROWS);
  let k = min(u32(row_y), ROWS - 1u);
  let from_middle = abs(fract(row_y) - 0.5) * 2.0;
  let head = playheadX();
  let held = u.zoom_config.w > 0.5;

  // What the playhead has just passed is still ringing: bars that thin out and fade behind it.
  let behind = select(fract(head - uv.x), abs(head - uv.x), held);
  let ring = exp(-behind * select(9.0, 26.0, held));
  let loud = rowLevel(k, uv.x);
  let bar = 1.0 - smoothstep(0.75, 1.0, from_middle / max(sqrt(loud) * mix(0.35, 1.0, ring), 0.02));
  let tint = hue(0.62 + 0.75 * f32(k) / f32(ROWS));
  let note = tint * bar * loud * ring * 2.0 * u.zoom_params.w;

  // The playhead itself, lit in each row by the note it is playing.
  let line = exp(-pow(abs(uv.x - head) * res.x / max(1.5, res.x / 700.0), 2.0));
  let now = rowLevel(k, head);
  let flare = exp(-abs(uv.x - head) * mix(260.0, 40.0, now)) * now * (1.0 - 0.7 * from_middle);
  let beam = vec3<f32>(1.0, 0.97, 0.9) * line * (0.25 + 0.75 * now) + tint * flare * 1.3 * u.zoom_params.w;

  let rule = smoothstep(0.90, 1.0, from_middle) * 0.12;
  let paper = src.rgb * mix(0.42, 0.85, ring) * (1.0 - rule);
  let color = paper + note + beam;
  let lum = dot(note + beam, vec3<f32>(0.299, 0.587, 0.114));
  textureStore(writeTexture, coord, vec4<f32>(color, clamp(max(src.a, lum), 0.0, 1.0)));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
