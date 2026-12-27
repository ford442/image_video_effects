// A/V sync probe (#1952), a gate fixture and not a catalog effect: every full second the picture
// is white for the one frame that holds that second, and the sound clicks on its exact sample.
// zoom_params.x = frame rate / 100.
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const CLICK_SAMPLES: u32 = 48u;
// Of the frame time, which is rounded to f32.
const ROUNDING: f32 = 0.0005;

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let since = (audioParams.startFrame + gid.x) % audioParams.sampleRate;
  audioOut[gid.x] = vec2<f32>(select(0.0, 0.8, since < CLICK_SAMPLES));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let start = u.config.x - ROUNDING;
  let end = start + 0.01 / u.zoom_params.x;
  let flash = select(0.0, 1.0, floor(end) > floor(start));
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(vec3<f32>(flash), 1.0));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(0.0));
}
