// ═══════════════════════════════════════════════════════════════════════════════
//  gen-jfa-burn-front — flood
//
//  One jump-flood step. The graph runs this eight times. Each pass halves
//  the jump, starting from Jump's first step, the same schedule as
//  jfa-aurora-flood. extraBuffer[133] is the step, written only at (0,0).
//
//  A packing: nearest seed uv, dist², seed id. Not display colour.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn load(p: vec2<i32>, resI: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), resI - vec2<i32>(1)), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = vec2<f32>(u.config.zw);
  let resI = vec2<i32>(res);
  if (pixel.x >= resI.x || pixel.y >= resI.y) { return; }

  let uv = (vec2<f32>(pixel) + 0.5) / res;
  let floodPass = u32(clamp(extraBuffer[133], 0.0, 7.0));
  let base = u32(max(1.0, mix(1.0, 256.0, u.zoom_params.x)));
  let jump = i32(max(base >> floodPass, 1u));

  var best = load(pixel, resI);
  var bestD2 = best.z;
  if (best.x < 0.0) { bestD2 = 1e6; }

  for (var dy = -1; dy <= 1; dy = dy + 1) {
    for (var dx = -1; dx <= 1; dx = dx + 1) {
      let np = pixel + vec2<i32>(dx, dy) * jump;
      let n = load(np, resI);
      if (n.x >= 0.0) {
        let d2 = dot(uv - n.xy, uv - n.xy);
        if (d2 < bestD2) {
          bestD2 = d2;
          best = vec4<f32>(n.xy, d2, n.w);
        }
      }
    }
  }

  textureStore(dataTextureA, pixel, vec4<f32>(best.xy, bestD2, best.w));

  if (gid.x == 0u && gid.y == 0u) {
    extraBuffer[133] = f32(floodPass + 1u);
  }
}
