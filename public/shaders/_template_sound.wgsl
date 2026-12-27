// ═══════════════════════════════════════════════════════════════════
//  Sound Shader Template (scripts/new_shader.py --sound)
//  Category: template
//  Features: audio-output, canonical-bindings
//
//  A soft two-partial tone and a ring that breathes with it.
//  Read docs/AUDIO_OUT.md before changing audio_main.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const TAU: f32 = 6.28318530717959;

// ── Shared by the sound and the picture ────────────────────────────
// audio_main and main cannot see each other's buffers. They stay together because both call these
// functions of the same sliders and the same clock.

fn pitchHz() -> f32 {
  return 110.0 * exp2(u.zoom_params.x * 3.0);
}

/// 0..1, a slow breath.
fn breath() -> f32 {
  let turns = fract(u.config.x * mix(0.1, 0.8, u.zoom_params.z));
  return 0.6 + 0.4 * cos(TAU * turns);
}

fn loudness() -> f32 {
  return 0.35 * u.zoom_params.y * breath();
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
// audioState[0] = (phase in turns, step in turns per sample, level, brightness), all as of the end
// of the last block.

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);

  // Where this block starts, and where it has to arrive.
  let was = audioStatePrev[0];
  let step1 = pitchHz() / f32(audioParams.sampleRate);
  let step0 = select(was.y, step1, audioParams.reset == 1u);
  let level1 = loudness();
  let bright1 = u.zoom_params.w;

  let phase = synthGlidePhase(was.x, step0, step1, n, frames);
  let level = synthRamp(was.z, level1, n, frames);
  let bright = synthRamp(was.w, bright1, n, frames);
  let wave = synthSine(phase) + 0.5 * bright * synthSine(2.0 * phase);
  audioOut[gid.x] = vec2<f32>(wave * level);

  // One invocation writes the state for the next block.
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(synthGlidePhase(was.x, step0, step1, frames, frames), step1, level1, bright1);
  }
}

// ── Picture ────────────────────────────────────────────────────────

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let coord = vec2<i32>(gid.xy);
  if (any(vec2<f32>(gid.xy) >= res)) { return; }
  let uv = (vec2<f32>(coord) + 0.5) / res;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  let p = (uv - 0.5) * vec2<f32>(res.x / res.y, 1.0);
  let lobes = round(mix(3.0, 12.0, u.zoom_params.x));
  let radius = 0.25 + 0.02 * u.zoom_params.w * sin(lobes * atan2(p.y, p.x) + u.config.x);
  let glow = loudness() / 0.35 * exp(-abs(length(p) - radius) * 40.0);
  let color = src.rgb * 0.6 + vec3<f32>(0.3, 0.8, 1.0) * glow;

  textureStore(writeTexture, coord, vec4<f32>(color, max(src.a, glow)));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
