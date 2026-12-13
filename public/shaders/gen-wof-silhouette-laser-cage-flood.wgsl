// ═══════════════════════════════════════════════════════════════════
//  WoF Silhouette Laser Cage — flood
//  Category: generative
//  Features: multi-pass, upgraded-rgba
//  Created: 2026-12-13
//  A packing: (nearest seed uv, inside flag, flood pass count)
// ═══════════════════════════════════════════════════════════════════
//  One jump-flood step. The pass count rides in .w of every texel, so each
//  repeat reads its own step size (256, 128 … 1) without a shared counter.

#include "_prelude.wgsl"

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let pixel = vec2<i32>(gid.xy);
  if (any(pixel >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let uv = (vec2<f32>(pixel) + 0.5) / res;

  let own = textureLoad(dataTextureC, pixel, 0);
  let pass_ = u32(clamp(own.w, 0.0, 8.0));
  let jump = max(256 >> pass_, 1);

  var best = own.xy;
  var bestD = select(dot((uv - own.xy) * res, (uv - own.xy) * res), 1e12, own.x < 0.0);
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      if (dx == 0 && dy == 0) { continue; }
      let q = pixel + vec2<i32>(dx, dy) * jump;
      if (any(q < vec2<i32>(0)) || any(q >= dimsI)) { continue; }
      let s = textureLoad(dataTextureC, q, 0).xy;
      if (s.x < 0.0) { continue; }
      let d = dot((uv - s) * res, (uv - s) * res);
      if (d < bestD) {
        bestD = d;
        best = s;
      }
    }
  }
  textureStore(dataTextureA, pixel, vec4<f32>(best, own.z, own.w + 1.0));
}
