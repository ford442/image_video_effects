// Transport fixture (#1948): the sample's own stream position, so a consumer can tell a missing,
// repeated or reordered sample from the values alone. Not for listening. Left counts up in steps
// of 2^-16, exact in f32; right is its negative.
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let ramp = f32((audioParams.startFrame + gid.x) & 0xffffu) / 65536.0;
  audioOut[gid.x] = vec2<f32>(ramp, -ramp);
  if (gid.x == 0u) { audioState[0] = audioStatePrev[0]; }
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let uv = (vec2<f32>(gid.xy) + 0.5) / u.config.zw;
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(uv.x, uv.x, uv.x, 1.0));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(0.0));
}
