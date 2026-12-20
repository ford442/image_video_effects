// Synthetic calibration case for scripts/pointer-orientation-probe.mjs: a generative shader
// that takes the pointer and ripples from _gen_pointer.wgsl, so it reacts under the cursor in
// Generative input mode. Not a catalog shader.
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let res = u.config.zw;
  if (f32(id.x) >= res.x || f32(id.y) >= res.y) { return; }
  let uv = (vec2<f32>(id.xy) + 0.5) / res;
  var c = 0.0;
  if (u.zoom_config.w > 0.5) {
    c += 1.0 - smoothstep(0.03, 0.08, distance(uv, genPointerUv()));
  }
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < n; i = i + 1u) {
    let age = u.config.x - u.ripples[i].z;
    let ring = abs(distance(uv, genRippleUv(i)) - age * 0.1);
    c += 1.0 - smoothstep(0.005, 0.02, ring);
  }
  textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(c, c, c, 1.0));
}
