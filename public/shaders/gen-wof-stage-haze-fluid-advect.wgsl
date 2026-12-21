// ═══════════════════════════════════════════════════════════════════
//  WoF Stage Haze Fluid — advect
//  Category: generative
//  Features: audio-reactive, multi-pass, simulation, upgraded-rgba
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  Ideas (2nd pass): vorticity confinement (curling wisps); click vortex-ring
//         jet; free-slip deflection around the cast (source bound); drop
//         haze-machine surge
//  A packing: raw (velocity px/frame xy, haze density, pressure)
// ═══════════════════════════════════════════════════════════════════
//  Stable-fluids step 1: semi-Lagrangian advection of velocity and haze,
//  then forces: two floor hazers, buoyancy, and the drop blast that throws
//  the haze outward on the drop envelope from _wof.wgsl.
//  2nd pass adds vorticity confinement (Fedkiw, Stam & Jensen 2001), a click
//  jet that rolls up into a vortex pair, free-slip walls around near / dark
//  shapes in the cast footage, and a hazer surge on the drop.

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

// Curl of the stored (last projected) velocity at p, in px/frame per px.
fn curlAt(p: vec2<i32>, maxC: vec2<i32>) -> f32 {
  let r = loadS(p + vec2<i32>(1, 0), maxC).y;
  let l = loadS(p - vec2<i32>(1, 0), maxC).y;
  let up = loadS(p + vec2<i32>(0, 1), maxC).x;
  let dn = loadS(p - vec2<i32>(0, 1), maxC).x;
  return 0.5 * ((r - l) - (up - dn));
}

// Cast obstacle at a storage uv (source bound): near depth (depth → 1 is
// near) when the depth map has range, else very dark shapes.
// 0 = open air, 1 = solid.
fn castSolid(uv: vec2<f32>, useDepth: bool) -> f32 {
  // Source bound means image rows (y down); the floor band, where the
  // hazers sit, is never a wall.
  let aboveFloor = smoothstep(0.1, 0.22, 1.0 - uv.y);
  if (useDepth) {
    return smoothstep(0.74, 0.84, textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r) * aboveFloor;
  }
  let l = dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  return smoothstep(0.1, 0.05, l) * aboveFloor;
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

  // The drop envelope (also drives the surge below, so computed first).
  let decayT = mix(0.2, 1.8, decay);
  let env = dropAmount(t, 0.03, decayT, smoothstep(0.5, 0.9, bass));
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let fire = segmentDrop(seg, 0.72, SEGMENT_10S, 0.04, decayT);
  let blast = max(env, fire);

  // ── Idea 5: vorticity confinement. Semi-Lagrangian advection smears the
  // small eddies away; ε (N × ω) with N = ∇|ω| / |∇|ω|| puts them back, so
  // the haze curls into wisps. ε is small at rest, larger with mids and on
  // the drop.
  let mids = plasmaBuffer[0].y;
  let w0 = curlAt(pixel, maxC);
  // ∇|ω| over a ±2 stencil, so the force follows eddies, not grid noise.
  let gW = vec2<f32>(abs(curlAt(pixel + vec2<i32>(2, 0), maxC)) - abs(curlAt(pixel - vec2<i32>(2, 0), maxC)),
                     abs(curlAt(pixel + vec2<i32>(0, 2), maxC)) - abs(curlAt(pixel - vec2<i32>(0, 2), maxC))) * 0.25;
  let nW = gW / (length(gW) + 1e-4);
  let eps = 0.05 + 0.15 * smoothstep(0.1, 0.8, mids) + 0.2 * blast;
  vel += eps * vec2<f32>(nW.y * w0, -nW.x * w0);

  // Two hazers on the stage floor, puffing in slow bursts toward centre.
  // Idea 8: on the drop they surge — more haze, faster jets.
  let surge = 1.0 + 2.5 * blast;
  for (var h = 0; h < 2; h++) {
    let side = select(-1.0, 1.0, h == 1);
    let src = vec2<f32>(res.x * (0.5 + side * 0.38), floorY);
    let d = length((pix - src) / k);
    let puff = 0.55 + 0.45 * sin(t * 0.9 + f32(h) * 2.3);
    let m = exp(-d * d / 400.0) * puff;
    dens += m * 0.12 * (0.3 + hazeAmt) * surge;
    vel += vec2<f32>(-side * 1.6, 1.4 * upY) * m * 0.35 * k * mix(1.0, surge, 0.6);
  }
  // Warm haze rises a little.
  vel.y += upY * 0.01 * k * clamp(dens, 0.0, 2.0);

  // ── Idea 6: click vortex-ring jet. For 0.35 s after a click a narrow
  // upward jet with a haze puff fires from the click point; in 2-D the jet
  // rolls up into a counter-rotating pair (a smoke ring's cross-section).
  let nClicks = min(u32(u.config.y), 50u);
  for (var c = 0u; c < min(nClicks, 4u); c++) {
    let rp = u.ripples[nClicks - 1u - c];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 0.35) { continue; }
    let cS = vec2<f32>(rp.x, select(1.0 - rp.y, rp.y, hasSource)) * res;
    let rr = (pix - cS) / (0.022 * res.y);
    let m = exp(-dot(rr, rr)) * (1.0 - age / 0.35);
    vel += vec2<f32>(0.0, upY) * m * 2.4 * k;
    dens += m * 0.3;
  }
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

  // ── Idea 7: the cast deflects the haze (source bound only). Near / very
  // dark shapes are free-slip walls: the velocity component into the wall is
  // removed, haze inside thins out, tangential flow slides on round them.
  if (hasSource) {
    var dMin = 1.0;
    var dMax = 0.0;
    for (var i = 0; i < 5; i++) {
      let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
      let dz = textureSampleLevel(readDepthTexture, non_filtering_sampler, o, 0.0).r;
      dMin = min(dMin, dz);
      dMax = max(dMax, dz);
    }
    let useDepth = dMax - dMin > 0.08;
    let suv = pix / res;
    let e = 2.0 / res;
    let solid = castSolid(suv, useDepth);
    let gS = vec2<f32>(castSolid(suv + vec2<f32>(e.x, 0.0), useDepth) - castSolid(suv - vec2<f32>(e.x, 0.0), useDepth),
                       castSolid(suv + vec2<f32>(0.0, e.y), useDepth) - castSolid(suv - vec2<f32>(0.0, e.y), useDepth));
    let nOut = -gS / max(length(gS), 1e-4);
    let wall = clamp(max(solid, length(gS) * 2.0), 0.0, 1.0) * step(1e-3, length(gS) + solid);
    let vn = dot(vel, nOut);
    vel -= nOut * min(vn, 0.0) * wall;
    vel *= 1.0 - 0.6 * solid;
    dens *= 1.0 - 0.06 * solid;
  }

  let sp = length(vel);
  vel *= min(1.0, 6.0 * k / max(sp, 1e-4));
  textureStore(dataTextureA, pixel, vec4<f32>(vel, clamp(dens, 0.0, 3.0), own.w));
}
