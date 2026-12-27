// A shader that makes sound and hears itself through the audio bus (#1950).
// A gate fixture, not a catalog effect: a sine whose pitch is a slider, a level that can follow
// its own bass input, and a picture that shows slider 4 as brightness.
//   p1 level   p2 pitch (0..1 → 0..20 kHz)   p3 how far the level follows the bass input   p4 brightness
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const TAU: f32 = 6.28318530718;

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let step = u.zoom_params.y * 20000.0 / f32(audioParams.sampleRate);
  // More bass in, more level out: the worst case for a loop. 0.02 starts it.
  let howl = clamp(0.02 + plasmaBuffer[0].x, 0.0, 1.0);
  let target_level = mix(0.2 * u.zoom_params.x, howl, u.zoom_params.z);
  let phase = audioStatePrev[0].x;
  let ramp = f32(gid.x + 1u) / f32(audioParams.blockFrames);
  let level = mix(audioStatePrev[0].y, target_level, ramp);
  audioOut[gid.x] = vec2<f32>(sin(TAU * fract(phase + step * f32(gid.x))) * level);
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(fract(phase + step * f32(audioParams.blockFrames)), target_level, 0.0, 0.0);
  }
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let uv = (vec2<f32>(gid.xy) + 0.5) / u.config.zw;
  let shade = u.zoom_params.w * (0.5 + 0.5 * uv.x);
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(vec3<f32>(shade), 1.0));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(0.0));
}
