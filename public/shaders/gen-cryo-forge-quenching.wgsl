// ═══════════════════════════════════════════════════════════════════
//  Cryo-Forge Quenching
//  Category: generative
//  Features: procedural, temporal, audio-reactive, mouse-driven, click-reactive, generated-depth
//  Complexity: High
//  Created: 2026-12-20
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day, Dec 12 plan)
//  Ideas: a persistent heat field (A → C) that rides the ornament as it
//         moves and quenches from the waterline inward, so a visible
//         quench front sweeps through the molten amber-gold metal;
//         temper-colour bands (straw, bronze, purple, blue) left behind
//         that front; frost cracks that seed where the metal was shocked
//         and grow along a Voronoi network, kept in A and melted when the
//         forge reheats it; steam advected up out of the bath from wherever
//         hot metal meets the cryo liquid; click thermal shocks
//  A packing: r = temperature 0..1.3 (metal, liquid and air share it),
//             g = frost-crack strength 0..1 (metal only),
//             b = steam density 0..2, a = 1;
//             texel (0,0) = (last time, 0, 0, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  A Christmas ornament is forged in the glow of a furnace, then
//  plunged on its chain into a glass bath of glacial cyan cryo-liquid.
//  The metal's temperature is a field kept from frame to frame, and it
//  travels with the ornament, so the heat goes where the metal goes.
//  Under the waterline the boundary cools fast and the heat inside
//  diffuses out to it: a quench front sweeps inward from the waterline,
//  blackbody amber-gold giving way to temper colours and then to cold,
//  frosted steel-blue. Where the shock was hardest, frost cracks seed
//  and spread along a crack network. Steam boils off the surface where
//  the hot metal meets the bath and curls up past the chain. When the
//  ornament is lifted back into the furnace light it reheats, the cracks
//  melt shut, and the cycle starts again.
//
//  Click: a thermal shock. A cyan shock ring runs out from the click,
//  chills the metal it crosses, and cracks it along the network; on the
//  bath it raises a ring wave. Hold the pointer: a cryo jet chills the
//  metal under it, frosts it and blows off steam.
//  Audio: bass boils the bath (bubbles and steam), mids breathe the
//  furnace, treble glitters the frost. All audio terms are bounded.
//
//  Sliders:
//    p1 Heat   forge temperature the ornament is reheated to
//    p2 Frost  how readily cracks seed and how far they spread
//    p3 Steam  steam yield and how long it hangs
//    p4 Cycle  dip cycle speed (16 s slow … 7 s fast)
//
//  Orientation: generator stage, storage row 0 at the screen bottom, so
//  screen uv is (x, 1 - y) and the pointer acts at its own (x, y).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const CRY_CYAN = vec3<f32>(0.25, 0.85, 1.0);
const CRY_ICE = vec3<f32>(0.78, 0.95, 1.0);
const CRY_FURNACE = vec3<f32>(1.0, 0.45, 0.1);
const CRY_GOLD = vec3<f32>(0.85, 0.62, 0.22);
const CRY_STEEL = vec3<f32>(0.36, 0.44, 0.54);
const CRY_R = 0.1;
const CRY_SURF = 0.58;
const CRY_TANK_BOTTOM = 0.95;

struct CryCtx {
  dims: vec2<f32>,
  asp: vec2<f32>,
};

fn cryLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn cryAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn cryHash(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn cryHash2(p: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(cryHash(p), cryHash(p + vec2<f32>(19.31, 7.17)));
}

fn cryNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(cryHash(i), cryHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(cryHash(i + vec2<f32>(0.0, 1.0)), cryHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

// Distance to the nearest Voronoi edge: the crack network.
fn cryVoronoiEdge(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  var best = 8.0;
  var second = 8.0;
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
      let g = vec2<f32>(f32(x), f32(y));
      let o = cryHash2(i + g);
      let d = length(g + o - f);
      if (d < best) {
        second = best;
        best = d;
      } else if (d < second) {
        second = d;
      }
    }
  }
  return second - best;
}

// Dip profile over one cycle: up in the furnace, plunge, held under, lift.
fn cryDip(phase: f32) -> f32 {
  let plunge = smoothstep(0.3, 0.4, phase);
  let lift = smoothstep(0.8, 0.92, phase);
  return plunge * (1.0 - lift);
}

fn cryCycleLen(cyc: f32) -> f32 {
  return mix(16.0, 7.0, cyc);
}

// Ornament centre in aspect space (y down) at time t.
fn cryOrn(t: f32, aspect: f32, cyc: f32) -> vec2<f32> {
  let ph = fract(t / cryCycleLen(cyc));
  let d = cryDip(ph);
  let bob = 0.006 * sin(t * 2.3) * d;
  return vec2<f32>(0.5 * aspect + 0.012 * sin(t * 0.9) * (1.0 - d), mix(0.3, 0.77, d) + bob);
}

// Ornament (sphere plus cap) signed distance; q relative to the centre.
fn cryOrnSdf(q: vec2<f32>) -> f32 {
  let sphere = length(q) - CRY_R;
  let cq = abs(q - vec2<f32>(0.0, -CRY_R - 0.008)) - vec2<f32>(0.022, 0.013);
  let cap = length(max(cq, vec2<f32>(0.0))) + min(max(cq.x, cq.y), 0.0) - 0.003;
  return min(sphere, cap);
}

// Bath surface (screen y) at aspect-space x: ring waves from clicks.
fn crySurface(x: f32, t: f32, asp: vec2<f32>) -> f32 {
  var y = CRY_SURF + 0.0025 * sin(x * 30.0 + t * 2.0);
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < 6u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 3.0) {
      continue;
    }
    let dx = abs(x - rp.x * asp.x);
    let front = dx - age * 0.35;
    y += 0.012 * exp(-age * 1.4) * sin(front * 60.0) * exp(-front * front * 120.0);
  }
  return y;
}

fn cryInTank(a: vec2<f32>, aspect: f32) -> f32 {
  let half = min(0.3 * aspect, 0.42);
  let dx = abs(a.x - 0.5 * aspect) - half;
  return step(dx, 0.0) * step(a.y, CRY_TANK_BOTTOM);
}

// Last frame's field at an aspect-space point, bilinear over exact loads.
fn cryPrev(a: vec2<f32>, c: CryCtx) -> vec4<f32> {
  let scr = a / c.asp;
  let px = vec2<f32>(scr.x, 1.0 - scr.y) * c.dims - 0.5;
  let i = floor(px);
  let f = px - i;
  let hi = vec2<i32>(c.dims) - vec2<i32>(1);
  var q00 = clamp(vec2<i32>(i), vec2<i32>(0), hi);
  let q11 = clamp(vec2<i32>(i) + vec2<i32>(1, 1), vec2<i32>(0), hi);
  var q10 = vec2<i32>(q11.x, q00.y);
  let q01 = vec2<i32>(q00.x, q11.y);
  // Texel (0,0) is the global state; stand its neighbour in for it.
  if (q00.x == 0 && q00.y == 0) {
    q00 = vec2<i32>(1, 0);
  }
  if (q10.x == 0 && q10.y == 0) {
    q10 = vec2<i32>(1, 0);
  }
  let v00 = textureLoad(dataTextureC, q00, 0);
  let v10 = textureLoad(dataTextureC, q10, 0);
  let v01 = textureLoad(dataTextureC, q01, 0);
  let v11 = textureLoad(dataTextureC, q11, 0);
  let v = mix(mix(v00, v10, f.x), mix(v01, v11, f.x), f.y);
  return clamp(v, vec4<f32>(0.0), vec4<f32>(1.3, 1.0, 2.0, 1.0));
}

// Blackbody-ish ramp for glowing metal, T 0.35 (dull red) .. 1.3 (white).
fn cryBlackbody(T: f32) -> vec3<f32> {
  let x = clamp((T - 0.35) / 0.95, 0.0, 1.0);
  let c = vec3<f32>(smoothstep(0.0, 0.35, x), smoothstep(0.2, 0.8, x) * 0.85, smoothstep(0.6, 1.0, x) * 0.7);
  return c * (x * x * 1.8 + x * 0.35);
}

// Temper colours left as the metal passes 0.45 → 0.15 on its way down.
fn cryTemper(T: f32) -> vec3<f32> {
  let x = clamp((T - 0.12) / 0.33, 0.0, 1.0);
  let straw = vec3<f32>(0.85, 0.7, 0.35);
  let bronze = vec3<f32>(0.6, 0.38, 0.18);
  let purple = vec3<f32>(0.42, 0.2, 0.45);
  let blue = vec3<f32>(0.18, 0.3, 0.62);
  if (x > 0.66) {
    return mix(bronze, straw, (x - 0.66) / 0.34);
  }
  if (x > 0.33) {
    return mix(purple, bronze, (x - 0.33) / 0.33);
  }
  return mix(blue, purple, x / 0.33);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let a = scr * asp;
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;
  var ctx: CryCtx;
  ctx.dims = dimsF;
  ctx.asp = asp;

  let heatAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let frostAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let steamAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let cycAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);
  let mouseA = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0)) * asp;
  let down = u.zoom_config.w > 0.5;

  // ── Global state and the frame's time step.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.5 && st.w < 1.5 && st.x <= t && st.x > t - 5.0;
  let lastT = select(t - 1.0 / 60.0, st.x, inited);
  let dt = clamp(t - lastT, 0.0, 0.1);

  let orn1 = cryOrn(t, aspect, cycAmt);
  let orn0 = cryOrn(lastT, aspect, cycAmt);
  let phase = fract(t / cryCycleLen(cycAmt));
  let dip = cryDip(phase);
  let surfY = crySurface(a.x, t, asp);
  let inTank = cryInTank(a, aspect);
  let inLiquid = inTank * step(surfY, a.y);
  let sd = cryOrnSdf(a - orn1);
  let isMetal = sd < 0.0;

  // ── Where this bit of material was a frame ago.
  let curl = vec2<f32>(cryNoise(a * 6.0 + vec2<f32>(0.0, t * 0.5)) - 0.5, cryNoise(a * 6.0 + vec2<f32>(t * 0.4, 3.1)) - 0.5);
  var vel = vec2<f32>(0.0);
  if (isMetal) {
    vel = (orn1 - orn0) / max(dt, 1e-4);
  } else if (inLiquid > 0.5) {
    vel = vec2<f32>(curl.x * 0.06, -0.035 - 0.04 * bass);
  } else {
    vel = vec2<f32>(curl.x * 0.18 + 0.02 * sin(t * 0.3), -0.1 - 0.1 * steamAmt + curl.y * 0.05);
  }
  let Q = a - vel * dt;
  let prev = cryPrev(Q, ctx);

  // ── Temperature. Wide-stencil diffusion so the front crosses the
  // ornament in seconds; inside the metal only metal neighbours count
  // (the air and the bath do not conduct into it this way).
  let k = 0.009;
  let offs = array<vec2<f32>, 4>(vec2<f32>(k, 0.0), vec2<f32>(-k, 0.0), vec2<f32>(0.0, k), vec2<f32>(0.0, -k));
  var nb = 0.0;
  var nbSteam = 0.0;
  for (var j = 0; j < 4; j++) {
    let s = cryPrev(Q + offs[j], ctx);
    var tn = s.r;
    if (isMetal && cryOrnSdf(Q + offs[j] - orn0) >= 0.0) {
      tn = prev.r;
    }
    nb += tn;
    nbSteam += s.b;
  }
  nb *= 0.25;
  nbSteam *= 0.25;
  let heatTarget = mix(0.8, 1.25, heatAmt);
  var T = mix(prev.r, nb, 0.6);
  var crack = 0.0;
  var steam = mix(prev.b, nbSteam, 0.35);

  if (isMetal) {
    if (!inited) {
      T = heatTarget;
    }
    // Furnace reheat while the ornament hangs up out of the bath.
    let exposure = (1.0 - dip) * smoothstep(0.0, 0.05, surfY - a.y);
    T += (heatTarget - T) * (1.0 - exp(-dt * 0.9 * exposure * (0.85 + 0.15 * mids)));
    // Contact quench at the boundary below the waterline: the front.
    let contact = exp(sd / 0.012) * inLiquid;
    T *= exp(-dt * (3.2 * contact + 0.04));
  } else if (inLiquid > 0.5) {
    T *= exp(-dt * 0.7);
  } else {
    T *= exp(-dt * 1.6);
  }

  // ── Pointer cryo jet.
  let mD = length(a - mouseA);
  let jet = select(0.0, exp(-mD * mD / 0.0025), down);
  T *= exp(-dt * 5.0 * jet);

  // ── Click thermal shocks: an expanding cold ring.
  let n = min(u32(u.config.y), 50u);
  var shockRing = 0.0;
  for (var kk = 0u; kk < 6u; kk++) {
    if (kk >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - kk];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 1.5) {
      continue;
    }
    let r = length(a - rp.xy * asp) - age * 0.45;
    shockRing += exp(-r * r / 0.00025) * exp(-age * 1.8);
  }
  T *= exp(-dt * 8.0 * shockRing);
  T = clamp(T, 0.0, 1.3);

  // ── Frost cracks (metal only), riding with the metal like the heat.
  let local = (a - orn1) / CRY_R;
  let edgeD = min(cryVoronoiEdge(local * 3.2 + vec2<f32>(7.0, 1.0)), cryVoronoiEdge(local * 7.0 + vec2<f32>(2.0, 5.0)) + 0.04);
  let guide = 1.0 - smoothstep(0.015, 0.07, edgeD);
  if (isMetal && inited) {
    crack = prev.g;
    // Spread from cracked neighbours along the network while cold.
    let e = 1.6 * pxH;
    var nbc = 0.0;
    nbc = max(nbc, cryPrev(Q + vec2<f32>(e, 0.0), ctx).g);
    nbc = max(nbc, cryPrev(Q - vec2<f32>(e, 0.0), ctx).g);
    nbc = max(nbc, cryPrev(Q + vec2<f32>(0.0, e), ctx).g);
    nbc = max(nbc, cryPrev(Q - vec2<f32>(0.0, e), ctx).g);
    let cold = 1.0 - smoothstep(0.4, 0.62, T);
    crack = max(crack, nbc * mix(0.97, 0.998, frostAmt) * step(0.5, guide) * cold);
    // Seed where the metal was shocked hardest.
    let shock = max(prev.r - T, 0.0) / max(dt, 1e-3);
    let seed = clamp(shock * mix(0.15, 0.4, frostAmt) - 0.2, 0.0, 1.0) + shockRing * 0.9 + jet * 0.5 * frostAmt;
    // Seeds land even while the metal is still hot: the shock is what
    // cracks it, and the cold that follows lets the crack run.
    crack = max(crack, clamp(seed, 0.0, 1.0) * guide);
    // Melt shut in the furnace (out of the bath only).
    crack *= exp(-dt * 6.0 * max(T - 0.5, 0.0) * (1.0 - inLiquid));
  }
  crack = clamp(crack, 0.0, 1.0);

  // ── Steam: born where hot meets the bath surface, rising, fading.
  let nearSurf = exp(-pow((a.y - surfY) / 0.02, 2.0)) * inTank;
  let boil = nearSurf * max(T - 0.12, 0.0) * mix(5.0, 16.0, steamAmt) * (1.0 + 0.6 * bass);
  let jetSteam = jet * max(T - 0.2, 0.0) * 6.0;
  let bubbleSteam = nearSurf * 0.3 * bass * steamAmt;
  steam = steam * exp(-dt * mix(0.9, 0.3, steamAmt)) + dt * (boil + jetSteam + bubbleSteam);
  if (inLiquid > 0.5 && a.y > surfY + 0.02) {
    steam = 0.0;
  }
  if (!inited) {
    steam = 0.0;
  }
  steam = clamp(steam, 0.0, 2.0);

  // ═════════════ Display ═════════════
  // Forge wall and furnace glow.
  let br = vec2<f32>(a.x * 9.0 + 0.5 * floor(a.y * 18.0), a.y * 18.0);
  let mortar = min(abs(fract(br.x) - 0.5), abs(fract(br.y) - 0.5));
  let brick = vec3<f32>(0.06, 0.03, 0.025) * (0.6 + 0.6 * cryHash(floor(br))) * smoothstep(0.03, 0.08, 0.5 - mortar);
  let furnaceP = vec2<f32>(0.08 * aspect, 0.22);
  let fd = length(a - furnaceP);
  let flick = 0.85 + 0.15 * cryNoise(vec2<f32>(t * 3.0, 0.0)) + 0.15 * mids;
  let furnaceGlow = CRY_FURNACE * exp(-fd * 3.2) * flick * (0.6 + 0.5 * heatAmt);
  var col = brick * (0.35 + 2.2 * exp(-fd * 2.5) * flick) + vec3<f32>(0.004, 0.006, 0.012);
  var emissive = furnaceGlow * 0.5;
  var cov = 0.7;
  var depth = 0.15;

  // The bath.
  if (inTank > 0.5) {
    let halfW = min(0.3 * aspect, 0.42);
    let wall = abs(abs(a.x - 0.5 * aspect) - halfW);
    let glassEdge = exp(-wall / (1.5 * pxH)) + exp(-abs(a.y - CRY_TANK_BOTTOM) / (1.5 * pxH));
    if (inLiquid > 0.5) {
      let depthIn = clamp((a.y - surfY) / (CRY_TANK_BOTTOM - CRY_SURF), 0.0, 1.0);
      let caus = pow(1.0 - abs(cryNoise(a * 18.0 + vec2<f32>(t * 0.6, -t * 0.4)) * 2.0 - 1.0), 6.0);
      col = mix(vec3<f32>(0.03, 0.2, 0.26), vec3<f32>(0.005, 0.05, 0.09), depthIn);
      emissive += CRY_CYAN * (0.12 + 0.35 * caus * (1.0 - depthIn)) + CRY_FURNACE * T * 0.6;
      // Bass boils bubbles up through the bath.
      let bq = vec2<f32>(a.x * 40.0, a.y * 40.0 + t * (3.0 + 4.0 * bass));
      let bc = floor(bq);
      let bf = fract(bq) - 0.5 - (cryHash2(bc) - 0.5) * 0.5;
      let bubble = step(0.86 - 0.25 * bass * steamAmt, cryHash(bc + 3.7)) * exp(-dot(bf, bf) / 0.02);
      emissive += CRY_ICE * bubble * 0.5;
      cov = 1.0;
      depth = 0.45;
    }
    emissive += CRY_ICE * glassEdge * 0.35;
    let surfLine = exp(-abs(a.y - surfY) / (1.5 * pxH));
    emissive += CRY_ICE * surfLine * (0.8 + 0.5 * treble);
  }

  // Chain from the top to the cap.
  let chainX = orn1.x;
  let chainD = abs(a.x - chainX + 0.002 * sin(a.y * 600.0));
  let chain = (1.0 - smoothstep(0.0015, 0.0015 + pxH, chainD)) * step(a.y, orn1.y - CRY_R);
  col = mix(col, vec3<f32>(0.12, 0.1, 0.09), chain);

  // The ornament.
  if (sd < pxH * 1.5) {
    let m = 1.0 - smoothstep(-pxH, pxH, sd);
    let q = (a - orn1) / CRY_R;
    let z = sqrt(max(1.0 - dot(q, q), 0.0));
    let nrm = normalize(vec3<f32>(q, max(z, 0.05)));
    let toF = normalize(vec3<f32>(furnaceP - a, 0.4));
    let diff = max(dot(nrm, toF), 0.0);
    let hv = normalize(toF + vec3<f32>(0.0, 0.0, 1.0));
    let spec = pow(max(dot(nrm, hv), 0.0), 40.0);
    let rim = pow(1.0 - z, 3.0);
    // Cold metal: steel-blue, frost-dusted; warm metal: temper colours.
    let temper = cryTemper(T);
    let coldMix = smoothstep(0.12, 0.45, T);
    var metal = mix(CRY_STEEL, temper, coldMix);
    metal = mix(metal, CRY_GOLD, smoothstep(0.4, 0.7, T));
    let underwater = inLiquid;
    let fur = (1.0 - smoothstep(0.03, 0.12, T)) * cryNoise(q * 40.0) * (0.6 + 0.4 * frostAmt);
    metal = mix(metal, CRY_ICE * 0.8, fur * 0.7);
    let exposure = (1.0 - dip) * 0.8 + 0.2;
    var mcol = metal * (0.12 + 0.9 * diff * exposure * flick) + metal * spec * 1.2 * exposure
             + CRY_CYAN * rim * (0.25 + 0.5 * underwater)
             + mix(vec3<f32>(0.05, 0.04, 0.05), CRY_CYAN * 0.35, underwater) * (0.4 + 0.6 * nrm.y * 0.5 + 0.3) * (1.0 - coldMix * 0.5);
    mcol = mix(mcol, mcol * vec3<f32>(0.45, 0.85, 1.0), underwater * 0.6);
    // Glow: blackbody, the hot core shows through the quench front.
    // Molten skin: the hot surface churns slowly.
    let churn = 0.75 + 0.5 * cryNoise(q * 5.0 + vec2<f32>(t * 0.7, -t * 0.4));
    var glow = cryBlackbody(T) * 0.5 * churn * (1.0 - underwater * 0.35);
    // Frost cracks: fine bright ice lines.
    let crackLine = crack * (1.0 - smoothstep(0.0, 0.03, edgeD));
    let glit = step(0.93, cryHash(floor(q * 60.0) + floor(t * 6.0))) * fur * treble;
    let crackHalo = crack * (1.0 - smoothstep(0.0, 0.09, edgeD));
    glow += CRY_ICE * (crackLine * 2.6 + glit * 1.5) + CRY_CYAN * crackHalo * 0.7;
    col = mix(col, mcol, m);
    emissive = mix(emissive, glow, m);
    cov = max(cov, m);
    depth = mix(depth, 0.6 + 0.3 * z, m);
  }

  // Steam over everything above the bath, lit by the metal and the furnace.
  let wisp = 0.45 + 0.9 * cryNoise(a * vec2<f32>(16.0, 9.0) + vec2<f32>(0.0, t * 0.9) + curl * 2.0);
  let sDen = clamp(steam * 1.3 * wisp, 0.0, 0.85);
  let hotLight = cryBlackbody(cryPrev(orn1, ctx).r) * 0.2;
  let steamCol = vec3<f32>(0.55, 0.6, 0.66) * (0.3 + 0.7 * flick * exp(-fd * 1.5)) + hotLight;
  col = mix(col, steamCol, sDen);
  emissive += hotLight * sDen;
  cov = max(cov, sDen);

  // Shock ring and jet mist.
  emissive += CRY_CYAN * shockRing * 1.2;
  emissive += CRY_ICE * jet * 0.25;

  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(10.0));
  let light = cryAces(emissive);
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = base + light * (vec3<f32>(1.0) - base);
  let alpha = clamp(max(cov, cryLuma(light)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(T, crack, steam, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(t, 0.0, 0.0, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
