// ═══════════════════════════════════════════════════════════════════════════════
//  gen-frost-fern-dla
//
//  Category: generative
//  Features: generative, hybrid, persistent-state, mouse-driven, click-seeded,
//            audio-reactive, temporal
//  Created: 2026-12-13
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//
//  Fern frost creeps across a window pane and stays.
//    - Diffusion-limited growth on the grid: a vapour field diffuses toward
//      the ice, which is its sink, so exposed tips win and fronts screen
//      each other. A pixel freezes with probability ∝ vapour^1.5.
//    - Hexagonal habit: every ice pixel carries the crystal axis it inherited
//      from the neighbour it froze from. Growth that lines up with that axis
//      (±60°, ±120°) is favoured (cos 6Δ over a 5×5 stencil), and crowded
//      sites are penalised. The result is straight stems with 60° side fronds.
//    - Rendering: frosted refraction of what's behind the glass, ice relief
//      lit from the ice gradient, a cyan glow on freshly frozen fronts, and
//      sparkle.
//    - Interaction: click seeds a new crystal. Holding the mouse down is warm
//      breath: it melts a hole that refreezes from its rim. Bass speeds growth.
//  Upgraded: 2026-12-21
//  Ideas: birefringent facet colour on mature ice (thickness × 2θ interference
//         tint); warm breath-melt halo and a meltwater glaze that the rim
//         refreezes into; click-seeded six-armed nucleation stars with a
//         birth flash; treble shimmer travelling along fresh frond tips
//  Hybrid: with an image or video bound you look at it through the frosting
//  pane; with no source (Generative input mode) you look out at a night street.
//
//  State (dataTextureA, read back as dataTextureC next frame):
//    A = (ice 0|1, vapour + 1, crystal axis θ (rad), freeze time (s))
//    On clear (non-ice) pixels A.a holds the breath-melt time instead (0 = never
//    melted); it drives the meltwater glaze and is overwritten when they refreeze.
//    vapour is stored +1, so all-zero C reads as "uninitialised" per pixel,
//    which also re-seeds after a resize.
//
//  Orientation: no source ⇒ generator stage (storage row 0 at the screen
//  bottom); a source ⇒ effect slot (row 0 at the top). Pointer and ripple uvs
//  are mapped to storage rows accordingly.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI = 3.14159265;

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash32(p: vec2<f32>) -> vec3<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yxz + 33.33);
  return fract((p3.xxy + p3.yzz) * p3.zyx);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn loadC(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

// Night street seen through the pane when no source is bound. q: y = 1 at top.
fn nightStreet(q: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.05, 0.06, 0.12), vec3<f32>(0.01, 0.015, 0.05), smoothstep(0.2, 1.0, q.y));
  col = mix(col, vec3<f32>(0.12, 0.13, 0.18), smoothstep(0.32, 0.2, q.y));      // snowy ground
  let p = vec2<f32>(q.x * aspect, q.y) * 6.0;
  let id = floor(p);
  let h = hash32(id + 5.0);
  let d = length(fract(p) - 0.25 - 0.5 * h.xy);
  var bc = vec3<f32>(1.0, 0.6, 0.25);
  if (h.z > 0.8) { bc = vec3<f32>(1.0, 0.25, 0.2); } else if (h.z < 0.15) { bc = vec3<f32>(0.3, 1.0, 0.4); }
  col += bc * 0.5 * step(0.5, h.x) * smoothstep(0.42, 0.3, d) * (0.8 + 0.2 * sin(t * 1.1 + h.y * 9.0));
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / dimsF.y;
  let t = u.config.x;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;

  let pSpeed = u.zoom_params.x;
  let pFern = u.zoom_params.y;
  let pBreath = u.zoom_params.z;
  let pOpacity = u.zoom_params.w;

  // ── Source present? (black in Generative input mode) ──
  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // Pointer-space uv (y = 0 at the screen top) → storage uv.
  let mouseS = vec2<f32>(u.zoom_config.y, select(1.0 - u.zoom_config.z, u.zoom_config.z, hasSource));
  let down = u.zoom_config.w > 0.5;

  // ── Read state ──
  let c0 = loadC(coord, dimsI);
  let fresh = c0.g < 0.5;                 // vapour is stored +1: zero C = new pixel
  var ice = select(c0.r, 0.0, fresh);
  var vap = select(c0.g - 1.0, 1.0, fresh);
  var theta = c0.b;
  var tFreeze = c0.a;

  // Neighbourhood: 5×5 ice with axes for the growth score, 3×3 crowding, 4-vapour.
  var crowd = 0.0;
  var bestScore = 0.0;
  var bestTheta = 0.0;
  var iceSum = 0.0;
  var gradX = 0.0;
  var gradY = 0.0;
  let sharp = mix(2.0, 14.0, pFern);
  for (var dy = -2; dy <= 2; dy++) {
    for (var dx = -2; dx <= 2; dx++) {
      if (dx == 0 && dy == 0) { continue; }
      let n = loadC(coord + vec2<i32>(dx, dy), dimsI);
      let nIce = select(n.r, 0.0, n.g < 0.5);
      if (nIce < 0.5) { continue; }
      let off = vec2<f32>(f32(dx), f32(dy));
      let r = length(off);
      iceSum += 1.0 / r;
      gradX += off.x / (r * r);
      gradY += off.y / (r * r);
      if (r < 1.5) { crowd += 1.0; }
      // Direction from that crystal to here, against its six growth axes.
      let ang = atan2(-off.y, -off.x);
      let align = pow(0.5 + 0.5 * cos(6.0 * (ang - n.b)), sharp);
      let score = align / r;
      if (score > bestScore) { bestScore = score; bestTheta = n.b; }
    }
  }

  // ── Vapour: diffuse toward the ice sink, slowly replenished ──
  let vN = loadC(coord + vec2<i32>(0, -1), dimsI);
  let vS = loadC(coord + vec2<i32>(0, 1), dimsI);
  let vW = loadC(coord + vec2<i32>(-1, 0), dimsI);
  let vE = loadC(coord + vec2<i32>(1, 0), dimsI);
  let v4 = vec4<f32>(vN.g, vS.g, vW.g, vE.g);
  let vAvg = dot(max(v4 - 1.0, vec4<f32>(0.0)) + select(vec4<f32>(0.0), vec4<f32>(1.0), v4 < vec4<f32>(0.5)), vec4<f32>(0.25));
  vap = vap + 0.22 * (vAvg - vap) + 0.0012 * (1.0 - vap);
  // Screening: nearby ice mass drinks the vapour, so concave pockets starve
  // and exposed tips win (the DLA instability at a scale one diffusion step can't reach).
  vap *= 1.0 - clamp(0.03 * iceSum, 0.0, 0.5);

  // ── Seeding ──
  let rnd = hash32(vec2<f32>(coord) + fract(t * 7.31) * 913.0);
  if (fresh) {
    let edge = min(min(coord.x, coord.y), min(dimsI.x - 1 - coord.x, dimsI.y - 1 - coord.y));
    let seedEdge = edge < 2 && hash12(vec2<f32>(coord) * 1.7) < 0.05;
    let seedIn = hash12(vec2<f32>(coord) * 0.37 + 11.0) < 0.00001;
    if (seedEdge || seedIn) {
      ice = 1.0;
      theta = hash12(vec2<f32>(coord) + 3.0) * PI / 3.0;
      tFreeze = t;
    }
  }
  // Idea 3: a click nucleates a six-armed star (arms along the seed axis'
  // 0/60/120° directions, all carrying that axis) with a brief birth flash.
  let nRip = min(u32(u.config.y), 50u);
  var nucFlash = 0.0;
  for (var i = 0u; i < nRip; i++) {
    let rp = u.ripples[i];
    let age = t - rp.z;
    let rS = vec2<f32>(rp.x, select(1.0 - rp.y, rp.y, hasSource));
    let offPx = (suv - rS) * dimsF;
    let dpx = length(offPx);
    let seedTh = fract(rp.z * 0.618) * PI / 3.0;
    if (rp.z > 0.0 && age >= 0.0 && age < 0.6) {
      nucFlash = max(nucFlash, exp(-age * 7.0) * exp(-dpx * dpx / 70.0));
    }
    if (age >= 0.0 && age < 0.25 && ice < 0.5) {
      let a = atan2(offPx.y, offPx.x) - seedTh;
      let dA = abs(fract(a / (PI / 3.0) + 0.5) - 0.5) * (PI / 3.0);
      let onArm = dpx < 7.5 && dpx * sin(dA) < 0.85;
      if (dpx < 2.5 || onArm) {
        ice = 1.0;
        theta = seedTh;
        tFreeze = t;
      }
    }
  }

  // ── Growth ──
  if (ice < 0.5 && crowd > 0.5 && crowd < 2.5) {
    let speed = (0.1 + 0.8 * pSpeed) * (1.0 + 0.6 * bass);
    let tip = select(mix(0.8, 0.25, pFern), 1.0, crowd < 1.5);   // two touching ice = side growth
    let p = speed * pow(clamp(vap, 0.0, 1.0), 2.0) * (0.03 + 0.97 * min(bestScore, 1.0)) * tip;
    if (rnd.x < p) {
      ice = 1.0;
      theta = bestTheta + (rnd.y - 0.5) * 0.06;
      tFreeze = t;
    }
  }
  if (ice > 0.5) { vap = 0.0; }

  // ── Warm breath melts a hole ──
  let breathR = mix(0.02, 0.14, pBreath);
  let md = length((suv - mouseS) * vec2<f32>(aspect, 1.0));
  let breath = select(0.0, smoothstep(breathR, breathR * 0.5, md), down);
  if (breath > 0.5) { ice = 0.0; vap = 1.0; tFreeze = t; }   // A.a = melt time on clear glass

  // ── Render ──
  let q = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));   // y = 1 at screen top
  let cover = clamp(iceSum / 6.0 + ice * 0.35, 0.0, 1.0);
  let grad = vec2<f32>(gradX, gradY);
  let refr = -grad * 0.0025 * cover;
  var bg: vec3<f32>;
  var bgBlur: vec3<f32>;
  if (hasSource) {
    bg = textureSampleLevel(readTexture, u_sampler, suv + refr, 0.0).rgb;
    var b = vec3<f32>(0.0);
    for (var i = 0; i < 6; i++) {
      let a = f32(i) * 1.0472 + 0.3;
      b += textureSampleLevel(readTexture, u_sampler, suv + refr + vec2<f32>(cos(a), sin(a)) * 0.008, 0.0).rgb;
    }
    bgBlur = b / 6.0;
  } else {
    let qq = q + vec2<f32>(refr.x, select(refr.y, -refr.y, hasSource));
    bg = nightStreet(qq, aspect, t);
    bgBlur = mix(bg, nightStreet(qq + vec2<f32>(0.01, 0.0), aspect, t), 0.5);
  }
  var col = mix(bg, bgBlur * 0.85 + 0.05, smoothstep(0.0, 0.6, cover));

  // Ice relief: normal from the ice-mass gradient, light from the upper left.
  let nrm = normalize(vec3<f32>(-grad * 0.35, 1.0));
  let lightDir = normalize(vec3<f32>(-0.5, select(-0.5, 0.5, hasSource), 0.7));
  let lit = 0.55 + 0.45 * max(dot(nrm, lightDir), 0.0);
  var iceCol = vec3<f32>(0.78, 0.88, 1.0) * lit;
  let rim = clamp(length(grad) * 0.12, 0.0, 1.0) * ice;
  iceCol += vec3<f32>(0.25, 0.35, 0.45) * rim;
  // Fronds draw from the smoothed ice mass (feathered, a few px wide); the
  // vapour the ice has drunk shows as a faint frost haze around them.
  let haze = (1.0 - clamp(vap, 0.0, 1.0)) * (1.0 - ice) * 0.3;
  let iceA = clamp(smoothstep(0.0, 0.9, cover) * 0.8 + ice * 0.2 + haze, 0.0, 1.0) * (0.3 + 0.7 * pOpacity);
  col = mix(col, iceCol, iceA);

  let age = max(t - tFreeze, 0.0);
  // Idea 1: birefringent facet colour. Mature ice between the pane's two
  // polarising layers: interference order from the local thickness `cover`,
  // extinction from the inherited axis (sin² 2(θ − polariser)), so each
  // crystal domain keeps its own pale tint. Fresh fronts stay cyan.
  let mature = ice * smoothstep(1.0, 3.0, age);
  // Retardation also grows with how far the c-axis tilts off the view, which
  // the inherited axis stands in for, so neighbouring domains differ in hue.
  let sx = sin(2.0 * (theta - 0.35));
  let ext = sx * sx;
  let retard = (0.45 + 1.1 * cover) * (0.55 + 0.9 * ext);
  let lambdaInv = vec3<f32>(1.0 / 0.65, 1.0 / 0.53, 1.0 / 0.46);
  let interf = 0.5 - 0.5 * cos(2.0 * PI * retard * lambdaInv);
  col = mix(col, col * (0.3 + 1.5 * interf), mature * (0.35 + 0.65 * ext) * 0.65 * (0.3 + 0.7 * pOpacity));

  // Idea 2: warm breath-melt halo while held, and a meltwater glaze after.
  // The amber rim sits on the ice just outside the breath; cleared glass keeps
  // its melt time in A.a and stays wet (dark, clear, glassy) for a few
  // seconds, with a bright bead line where the regrowing rim meets the water.
  let haloRing = smoothstep(breathR * 0.8, breathR * 1.05, md) * smoothstep(breathR * 2.2, breathR * 1.15, md);
  col += vec3<f32>(1.2, 0.55, 0.15) * select(0.0, haloRing * (0.12 + cover) * 0.9, down);
  let wet = (1.0 - ice) * step(0.001, tFreeze) * exp(-age / 2.5) * (1.0 - breath);
  let bead = wet * clamp(iceSum / 3.0, 0.0, 1.0);
  col = mix(col, bg * 0.78 + vec3<f32>(0.01, 0.015, 0.025), wet * 0.55);
  // Bead line on the refreezing rim, and a cool room-light sheen on the water
  // film that brightens toward the top of the pane.
  col += vec3<f32>(0.9, 0.95, 1.0) * bead * 1.1;
  col += vec3<f32>(0.3, 0.36, 0.45) * wet * (0.25 + 0.75 * smoothstep(0.2, 0.9, q.y)) * 0.45;

  // Freshly frozen fronts glow cyan, then cool.
  col += vec3<f32>(0.35, 0.85, 1.2) * ice * exp(-age * 1.8) * 0.9;
  // Idea 4: treble shimmer travelling along fresh frond tips, in the tip's
  // own axis direction (a tip has at most two touching ice neighbours).
  let axisDir = vec2<f32>(cos(theta), sin(theta));
  let tipW = ice * step(crowd, 2.5) * exp(-age / 1.5);
  let shimmer = pow(0.5 + 0.5 * sin(dot(vec2<f32>(coord), axisDir) * 0.45 - t * 9.0), 4.0);
  col += vec3<f32>(0.8, 1.0, 1.35) * shimmer * tipW * smoothstep(0.05, 0.6, treble) * 2.4;
  // Idea 3: the nucleation star's birth flash.
  col += vec3<f32>(1.2, 1.3, 1.5) * nucFlash * 1.2;
  // Sparkle
  let sp = hash32(vec2<f32>(coord) * 0.913);
  col += vec3<f32>(1.4, 1.5, 1.6) * ice * step(0.992, sp.x) * pow(0.5 + 0.5 * sin(t * 3.0 + sp.y * 40.0), 6.0);
  // Breath fog
  col = mix(col, vec3<f32>(0.75, 0.78, 0.82), select(0.0, smoothstep(breathR * 1.6, breathR * 0.6, md) * 0.25, down));

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(16.0));
  let alpha = clamp(0.55 + 0.45 * iceA, 0.0, 1.0);          // pane coverage
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(select(0.9, 0.2, ice > 0.5), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(ice, vap + 1.0, theta, tFreeze));
}
