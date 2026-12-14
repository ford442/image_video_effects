// ═══════════════════════════════════════════════════════════════════
//  Von Kármán Vortex Street — pressure
//  Category: generative
//  Features: multi-pass, simulation, upgraded-rgba
//  Complexity: Low
//  Created: 2026-12-14
//  A packing: raw (vel.x, vel.y px/frame, pressure, inflow label)
// ═══════════════════════════════════════════════════════════════════
//  One Jacobi iteration of ∇²p = ∇·v. Top/bottom walls and the cylinder
//  are solid (no normal flow); the right edge is an open outflow (p = 0).

#include "_prelude.wgsl"

fn loadS(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<i32>(u.config.zw);
  let p = vec2<i32>(gid.xy);
  if (any(p >= dims)) { return; }
  let c = loadS(p, dims);
  let l = loadS(p - vec2<i32>(1, 0), dims);
  let r = loadS(p + vec2<i32>(1, 0), dims);
  let d = loadS(p - vec2<i32>(0, 1), dims);
  let n = loadS(p + vec2<i32>(0, 1), dims);
  let dy = select(d.y, 0.0, p.y == 0);
  let ny = select(n.y, 0.0, p.y == dims.y - 1);
  let div = 0.5 * (r.x - l.x + ny - dy);
  let pr = select((l.z + r.z + d.z + n.z - div) * 0.25, 0.0, p.x == dims.x - 1);
  textureStore(dataTextureA, p, vec4<f32>(c.xy, pr, c.w));
}
