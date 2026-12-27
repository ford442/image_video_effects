// ═══════════════════════════════════════════════════════════════════
//  Oscilloscope Tone
//  Category: visual-effects
//  Features: audio-output, temporal
//
//  Makes sound: a sine whose pitch and level are sliders, and the scope trace of that sine on a
//  phosphor screen over the input. The smallest complete sound shader; docs/AUDIO_OUT.md walks
//  through it.
//
//  dataTextureA: rgb = phosphor light left on the screen (fed back through dataTextureC).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const TAU: f32 = 6.28318530717959;
/// Peak of the sine with the Level slider at 1.
const FULL_LEVEL: f32 = 0.5;

// ── Shared by the sound and the picture ────────────────────────────

/// 55 Hz .. 1760 Hz, one octave per 0.2 of the slider; 0.6 is A4 = 440 Hz.
fn toneHz() -> f32 {
  return 55.0 * exp2(5.0 * u.zoom_params.x);
}

fn toneLevel() -> f32 {
  return FULL_LEVEL * u.zoom_params.y;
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

// ── Sound ──────────────────────────────────────────────────────────
// audioState[0] = (phase in turns, step in turns per sample, level, 0) at the end of the block.

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);
  let was = audioStatePrev[0];
  let step1 = toneHz() / f32(audioParams.sampleRate);
  let step0 = select(was.y, step1, audioParams.reset == 1u);
  let level = synthRamp(was.z, toneLevel(), n, frames);
  audioOut[gid.x] = vec2<f32>(level * synthSine(synthGlidePhase(was.x, step0, step1, n, frames)));
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(synthGlidePhase(was.x, step0, step1, frames, frames), step1, toneLevel(), 0.0);
  }
}

// ── Picture ────────────────────────────────────────────────────────

/// Brightness of a graticule line at distance d (in divisions), about a pixel wide.
fn gridLine(d: f32, pixel: f32) -> f32 {
  return 1.0 - smoothstep(0.0, 1.5 * pixel, abs(d));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let coord = vec2<i32>(gid.xy);
  if (any(vec2<f32>(gid.xy) >= res)) { return; }
  let uv = (vec2<f32>(coord) + 0.5) / res;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  // Ten divisions across; the time base slider sets how many milliseconds that is.
  let div = (uv - 0.5) * 10.0 * vec2<f32>(1.0, res.y / res.x);
  let pixel = 10.0 / res.x;
  let window = 0.002 * exp2(mix(0.0, 4.0, u.zoom_params.z));

  // The trace: the same pitch and level as the sound. A scope that triggers just off the signal's
  // own rate lets the wave crawl, which keeps the phosphor alive.
  let half_height = 5.0 * res.y / res.x;
  let turns = toneHz() * window * uv.x + fract(u.config.x * 0.25);
  let height = 0.8 * half_height * toneLevel() / FULL_LEVEL;
  // Storage row 0 is the top of the screen, so up is negative.
  let trace = -height * synthSine(turns);
  let slope = -height * TAU * toneHz() * window / 10.0 * cos(TAU * fract(turns));
  // Distance to the curve, and a beam that is dimmer where it moves faster.
  let steep = sqrt(1.0 + slope * slope);
  let dist = abs(div.y - trace) / steep;
  let beam = 1.0 / sqrt(steep);
  let width = max(0.035, 1.2 * pixel);
  let core = beam * exp(-dist * dist / (width * width));
  let halo = 0.22 * beam * exp(-dist * 4.0);

  // P31 phosphor: the core burns to white-green, the tail decays green.
  let fresh = vec3<f32>(0.35, 1.0, 0.55) * (core + halo) + vec3<f32>(0.5, 0.35, 0.45) * core * core;
  let left_over = textureLoad(dataTextureC, coord, 0).rgb;
  let keep = mix(0.0, 0.94, u.zoom_params.w) * vec3<f32>(0.93, 1.0, 0.95);
  let light = clamp(max(fresh, left_over * keep), vec3<f32>(0.0), vec3<f32>(4.0));
  textureStore(dataTextureA, coord, vec4<f32>(light, 1.0));

  let cell = div - round(div);
  let grid = max(gridLine(cell.x, pixel), gridLine(cell.y, pixel)) * 0.10
    + max(gridLine(div.x, pixel), gridLine(div.y, pixel)) * 0.14;
  let edge = 1.0 - smoothstep(0.55, 0.95, length(uv - 0.5) * 1.3);
  let glass = src.rgb * vec3<f32>(0.16, 0.24, 0.19) * (0.4 + 0.6 * edge);
  let color = glass + vec3<f32>(0.25, 0.6, 0.4) * grid * edge + light;

  let shine = max(light.g, grid * edge);
  textureStore(writeTexture, coord, vec4<f32>(color, clamp(max(src.a, shine), 0.0, 1.0)));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(max(depth, clamp(core, 0.0, 1.0)), 0.0, 0.0, 0.0));
}
