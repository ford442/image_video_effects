// ═══════════════════════════════════════════════════════════════════
//  Stable Fluids (Jos Stam) — pressure
//  Category: generative
//  Features: simulation, multi-pass, upgraded-rgba
//  Complexity: Low
//  Created: 2026-12-14
//  A packing: raw (vel.x, vel.y, pressure, dye)
// ═══════════════════════════════════════════════════════════════════
//  One Jacobi iteration of ∇²p = ∇·v. Velocity is untouched here, so every
//  repeat sees the same divergence; pressure is warm-started from last
//  frame. Walls are Neumann (clamped reads).

#include "_prelude.wgsl"

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<i32>(u.config.zw);
  let p = vec2<i32>(gid.xy);
  if (any(p >= dims)) { return; }
  let maxC = dims - vec2<i32>(1);
  let c = loadS(p, maxC);
  let l = loadS(p - vec2<i32>(1, 0), maxC);
  let r = loadS(p + vec2<i32>(1, 0), maxC);
  let d = loadS(p - vec2<i32>(0, 1), maxC);
  let n = loadS(p + vec2<i32>(0, 1), maxC);
  let div = 0.5 * (r.x - l.x + n.y - d.y);
  let pr = (l.z + r.z + d.z + n.z - div) * 0.25;
  textureStore(dataTextureA, p, vec4<f32>(c.xy, pr, c.w));
}
