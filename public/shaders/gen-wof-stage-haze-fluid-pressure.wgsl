// ═══════════════════════════════════════════════════════════════════
//  WoF Stage Haze Fluid — pressure
//  Category: generative
//  Features: multi-pass, simulation, upgraded-rgba
//  Created: 2026-12-13
//  A packing: raw (velocity xy, haze density, pressure)
// ═══════════════════════════════════════════════════════════════════
//  One Jacobi iteration of the pressure Poisson equation. Velocity is not
//  touched here, so each repeat recomputes the same divergence; pressure is
//  warm-started from the last frame. Walls are Neumann (clamped reads).

#include "_prelude.wgsl"

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let pixel = vec2<i32>(gid.xy);
  if (any(pixel >= dimsI)) { return; }
  let maxC = dimsI - vec2<i32>(1);

  let c = loadS(pixel, maxC);
  let l = loadS(pixel - vec2<i32>(1, 0), maxC);
  let r = loadS(pixel + vec2<i32>(1, 0), maxC);
  let d = loadS(pixel - vec2<i32>(0, 1), maxC);
  let u_ = loadS(pixel + vec2<i32>(0, 1), maxC);
  let div = 0.5 * (r.x - l.x + u_.y - d.y);
  let p = (l.w + r.w + d.w + u_.w - div) * 0.25;
  textureStore(dataTextureA, pixel, vec4<f32>(c.xyz, p));
}
