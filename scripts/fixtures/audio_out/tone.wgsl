// Smallest shader that follows the audio-output contract (src/contracts/bind_group2.json).
// A gate fixture, not a catalog effect: a 440 Hz sine and a scope of the same phase.
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const TAU: f32 = 6.28318530718;
const PITCH_HZ: f32 = 440.0;

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  // The phase at the start of the block is carried in state, wrapped to 0..1.
  let step = PITCH_HZ / f32(audioParams.sampleRate);
  let phase = audioStatePrev[0].x;
  let level = 0.2 * u.zoom_params.x;
  audioOut[gid.x] = vec2<f32>(sin(TAU * fract(phase + step * f32(gid.x))) * level);
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(fract(phase + step * f32(audioParams.blockFrames)), 0.0, 0.0, 0.0);
  }
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let uv = (vec2<f32>(gid.xy) + 0.5) / u.config.zw;
  let wave = 0.5 + 0.2 * sin(TAU * uv.x * 4.0);
  let line = smoothstep(0.02, 0.0, abs(uv.y - wave));
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(vec3<f32>(line), 1.0));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(0.0));
}
