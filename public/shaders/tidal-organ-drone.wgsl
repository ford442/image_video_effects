// ═══════════════════════════════════════════════════════════════════
//  Tidal Organ Drone
//  Category: visual-effects
//  Features: audio-output, audio-reactive
//
//  Makes sound: eight sine partials of one chord, each swelling on its own slow tide. Every partial
//  is also a glowing source on a dark pool over the input: higher partials sit higher and make
//  finer ripples, and a source shines, moves and ripples exactly as its partial swells and pans.
//
//  It can hear itself. With Undertow up, the bass of its own sound (through the audio bus, about
//  0.1 s late) pulls the tide back, so the drone settles into a slow breath. Any other source on the
//  bus does the same. With no sound on the bus the tide is untouched.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const PI: f32 = 3.14159265358979;
const TAU: f32 = 6.28318530717959;
const PARTIALS: u32 = 8u;
/// Peak of all partials together, if every one of them were fully open.
const FULL_LEVEL: f32 = 0.6;
/// Seconds an envelope takes to cover 63 % of the way to its target.
const ENVELOPE_SECONDS: f32 = 0.15;
/// Pitch of each partial over the root: a just major chord with its octaves.
const RATIO: array<f32, 8> = array<f32, 8>(1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0);

// ── Shared by the sound and the picture ────────────────────────────

/// 55 Hz .. 220 Hz.
fn rootHz() -> f32 {
  return 55.0 * exp2(2.0 * u.zoom_params.x);
}

/// Position 0..1 on a slow cycle of partial k; no two partials share a period.
fn tide(k: u32, rate: f32) -> f32 {
  return fract(u.config.x * rate * (1.0 + 0.173 * f32(k)) + 0.618034 * f32(k));
}

/// How strong partial k is by nature: the Brightness slider tilts the spectrum.
fn tilt(k: u32) -> f32 {
  let ratios = RATIO;
  return pow(ratios[k], -mix(2.4, 0.3, u.zoom_params.y));
}

/// How far the drone's own bass holds it back: 1 = not at all.
fn undertow() -> f32 {
  return 1.0 - 0.8 * u.zoom_params.w * smoothstep(0.05, 0.4, plasmaBuffer[0].x);
}

/// 0..1, how open partial k is right now.
fn swell(k: u32) -> f32 {
  let wave = 0.5 - 0.5 * cos(TAU * tide(k, 0.07));
  return mix(1.0, wave * wave, u.zoom_params.z) * undertow();
}

/// -1..1, where partial k is between left and right right now.
fn place(k: u32) -> f32 {
  return 0.75 * sin(TAU * tide(k, 0.023));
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

fn synthPan(pan: f32) -> vec2<f32> {
  let a = (clamp(pan, -1.0, 1.0) + 1.0) * 0.25 * PI;
  return vec2<f32>(cos(a), sin(a));
}

// ── Sound ──────────────────────────────────────────────────────────
// audioState[k] = partial k at the end of the block: (phase in turns, step in turns per sample,
// left level, right level). The levels are the envelopes: they chase swell() and place(), which
// only change once per frame.

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);
  let rate = f32(audioParams.sampleRate);
  let chase = 1.0 - exp(-frames / (ENVELOPE_SECONDS * rate));
  let ratios = RATIO;

  var weight = 0.0;
  for (var k = 0u; k < PARTIALS; k++) { weight += tilt(k); }

  var out = vec2<f32>(0.0);
  for (var k = 0u; k < PARTIALS; k++) {
    let was = audioStatePrev[k];
    let step1 = rootHz() * ratios[k] / rate;
    let step0 = select(was.y, step1, audioParams.reset == 1u);
    let goal = synthPan(place(k)) * (FULL_LEVEL * tilt(k) * swell(k) / weight);
    let levels = mix(was.zw, goal, chase);
    let wave = synthSine(synthGlidePhase(was.x, step0, step1, n, frames));
    out += wave * vec2<f32>(synthRamp(was.z, levels.x, n, frames), synthRamp(was.w, levels.y, n, frames));
    if (gid.x == k) {
      audioState[k] = vec4<f32>(synthGlidePhase(was.x, step0, step1, frames, frames), step1, levels);
    }
  }
  audioOut[gid.x] = out;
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
  let aspect = res.x / res.y;
  let p = (uv - 0.5) * vec2<f32>(aspect, 1.0);

  // Ripples travel outward; their spacing follows the pitch, the root's included.
  let waves_across = 7.0 * exp2(u.zoom_params.x);
  var light = vec3<f32>(0.0);
  var tilt_xy = vec2<f32>(0.0);
  var height = 0.0;
  let ratios = RATIO;
  for (var k = 0u; k < PARTIALS; k++) {
    let open = swell(k) * tilt(k) / tilt(0u);
    let seen = sqrt(open);
    // Storage row 0 is the top of the screen: high partials go up.
    let source = vec2<f32>(place(k) * 0.45 * aspect, 0.36 - 0.72 * f32(k) / f32(PARTIALS - 1u));
    let to = p - source;
    let d = length(to) + 1e-4;
    let turns = d * waves_across * ratios[k] - fract(u.config.x * 0.4) * 1.0;
    let falloff = seen * exp(-d * 2.6);
    let tint = hue(0.55 + 0.42 * f32(k) / f32(PARTIALS));
    height += falloff * cos(TAU * fract(turns));
    tilt_xy -= to / d * falloff * sin(TAU * fract(turns));
    let core = 0.010 + 0.022 * seen;
    light += tint * seen * (0.9 * exp(-d * d / (core * core)) + 0.0045 / (d + 0.012));
  }

  // The pool: the input seen through the moving surface, darker where the tide is out.
  let bent = clamp(uv + tilt_xy * 0.012 / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));
  let src = textureSampleLevel(readTexture, u_sampler, bent, 0.0);
  let crest = smoothstep(0.15, 0.9, height);
  let water = src.rgb * (0.30 + 0.35 * height) + vec3<f32>(0.01, 0.03, 0.05);
  let glint = vec3<f32>(0.35, 0.6, 0.75) * crest * (0.35 + 0.65 * length(tilt_xy));
  let color = max(water, vec3<f32>(0.0)) + glint * 0.5 + light;

  let lum = dot(light + glint, vec3<f32>(0.299, 0.587, 0.114));
  textureStore(writeTexture, coord, vec4<f32>(color, clamp(max(src.a, lum), 0.0, 1.0)));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + 0.15 * height, 0.0, 1.0), 0.0, 0.0, 0.0));
}
