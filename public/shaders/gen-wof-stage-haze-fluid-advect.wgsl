// ═══════════════════════════════════════════════════════════════════
//  WoF Stage Haze Fluid — advect
//  Category: generative
//  Features: audio-reactive, multi-pass, simulation, upgraded-rgba
//  Created: 2026-12-13
//  A packing: raw (velocity px/frame xy, haze density, pressure)
// ═══════════════════════════════════════════════════════════════════
//  Stable-fluids step 1: semi-Lagrangian advection of velocity and haze,
//  then forces: two floor hazers, buoyancy, and the drop blast that throws
//  the haze outward on the drop envelope from _wof.wgsl.

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

fn loadBilinear(p: vec2<f32>, maxC: vec2<i32>) -> vec4<f32> {
  let q = p - 0.5;
  let i = vec2<i32>(floor(q));
  let f = fract(q);
  return mix(mix(loadS(i, maxC), loadS(i + vec2<i32>(1, 0), maxC), f.x),
             mix(loadS(i + vec2<i32>(0, 1), maxC), loadS(i + vec2<i32>(1, 1), maxC), f.x), f.y);
}

fn hasSourceProbe() -> bool {
  var s = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    s += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  return s > 0.02;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let pixel = vec2<i32>(gid.xy);
  if (any(pixel >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let maxC = dimsI - vec2<i32>(1);
  let pix = vec2<f32>(pixel) + 0.5;
  let t = u.config.x;
  let k = res.y / 360.0;               // forces scale with the working size

  let hazeAmt = u.zoom_params.x;
  let decay = u.zoom_params.z;
  let bass = plasmaBuffer[0].x;
  let hasSource = hasSourceProbe();
  // Storage-space "up": generative rows are y-up, image rows are y-down.
  let upY = select(1.0, -1.0, hasSource);
  let floorY = select(0.06, 0.94, hasSource) * res.y;

  let own = loadS(pixel, maxC);
  let back = loadBilinear(pix - own.xy, maxC);
  var vel = back.xy * 0.995;
  var dens = back.z * 0.9985;

  // Two hazers on the stage floor, puffing in slow bursts toward centre.
  for (var h = 0; h < 2; h++) {
    let side = select(-1.0, 1.0, h == 1);
    let src = vec2<f32>(res.x * (0.5 + side * 0.38), floorY);
    let d = length((pix - src) / k);
    let puff = 0.55 + 0.45 * sin(t * 0.9 + f32(h) * 2.3);
    let m = exp(-d * d / 400.0) * puff;
    dens += m * 0.12 * (0.3 + hazeAmt);
    vel += vec2<f32>(-side * 1.6, 1.4 * upY) * m * 0.35 * k;
  }
  // Warm haze rises a little.
  vel.y += upY * 0.01 * k * clamp(dens, 0.0, 2.0);

  // ── The drop blast: push the haze outward on the drop envelope ──────
  let decayT = mix(0.2, 1.8, decay);
  let env = dropAmount(t, 0.03, decayT, smoothstep(0.5, 0.9, bass));
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let fire = segmentDrop(seg, 0.72, SEGMENT_10S, 0.04, decayT);
  let blast = max(env, fire);
  var centre = vec2<f32>(0.5, 0.45);
  let hit = dropLastHit();
  if (hit.z > 0.0 && t - hit.z < decayT * 3.0) {
    centre = vec2<f32>(hit.x, select(1.0 - hit.y, hit.y, hasSource));
  } else {
    centre.y = select(centre.y, 1.0 - centre.y, hasSource);
  }
  let rel = (pix - centre * res) / res.y;
  let r = length(rel);
  vel += rel / max(r, 1e-3) * blast * 1.6 * k * exp(-r * 1.8) * smoothstep(0.0, 0.05, r);

  let sp = length(vel);
  vel *= min(1.0, 6.0 * k / max(sp, 1e-4));
  textureStore(dataTextureA, pixel, vec4<f32>(vel, clamp(dens, 0.0, 3.0), own.w));
}
