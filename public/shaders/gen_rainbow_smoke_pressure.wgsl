// ═══════════════════════════════════════════════════════════════════
//  Rainbow Smoke — pressure
//  Category: generative
//  Features: multi-pass, simulation, upgraded-rgba
//  Complexity: Low
//  Created: 2026-12-14
//  A packing: raw (velocity.xy uv/frame, pressure px², packed density+temp)
// ═══════════════════════════════════════════════════════════════════
//  One Jacobi iteration of ∇²p = ∇·v with v in pixels/frame. Velocity is
//  untouched, so every repeat sees the same divergence; pressure is
//  warm-started from last frame. Pressure is Neumann at the walls (clamped reads); velocity is solid.

#include "_prelude.wgsl"

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let dims = vec2<i32>(res);
  let p = vec2<i32>(gid.xy);
  if (any(p >= dims)) { return; }
  let maxC = dims - vec2<i32>(1);
  let c = loadS(p, maxC);
  let l = loadS(p - vec2<i32>(1, 0), maxC);
  let r = loadS(p + vec2<i32>(1, 0), maxC);
  let d = loadS(p - vec2<i32>(0, 1), maxC);
  let n = loadS(p + vec2<i32>(0, 1), maxC);
  // Solid walls: the velocity just outside the box has no normal component,
  // so flow into a wall builds pressure and turns instead of piling up.
  let lx = select(l.x, 0.0, p.x == 0);
  let rx = select(r.x, 0.0, p.x == maxC.x);
  let dy = select(d.y, 0.0, p.y == 0);
  let ny = select(n.y, 0.0, p.y == maxC.y);
  let div = 0.5 * ((rx - lx) * res.x + (ny - dy) * res.y);
  let pr = (l.z + r.z + d.z + n.z - div) * 0.25;
  textureStore(dataTextureA, p, vec4<f32>(c.xy, pr, c.w));
}
