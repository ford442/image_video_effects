// ═══════════════════════════════════════════════════════════════════
//  Frost Pinecone Bloom
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: golden-angle cone (seen from above, the scales sit on the 8 / 13 parastichy
//         lattice that golden-angle packing produces, built in log-polar space so the
//         spirals meet without a seam); the bloom (scales open in a slow wave from the
//         rim inward, gaps widening into resin-dark shadow, bass pushes them wider);
//         rime frost (white crust and feathery needles that grow out from every scale
//         edge, kept in A and growing back after a melt); pearlescent ice sheen
//         (thin-film colour on the frosted plates, treble sparkle on the crystals);
//         the warm halo (the pointer melts the frost to wet, glossy cedar, and the
//         thaw lingers); the crystallization wave (a click sends a ring of fresh
//         frost across the spiral).
//  A packing: raw state, never tone-mapped. r = frost cover 0..1, g = warmth 0..1
//             (pointer heat with a slow fade), b = meltwater sheen 0..1, a = needle
//             length 0..1. Everything starts at 0, so the frost grows in on load.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Bloom   how far the scales open
//    p2 Frost   how fast and how far the rime grows back
//    p3 Sheen   pearlescent ice colour and sparkle
//    p4 Warmth  size and heat of the pointer's halo
//  Pointer: hover warms a halo that melts the frost; hold for more heat; click sends
//  a crystallization wave out across the spiral.
//  Audio: bass opens the scales (a bounded offset, never a clock speed), mids lift
//  the sheen, treble sparkles the ice.
//
//  Screen space is `scr` (y = 0 at the top). The generator stage shows storage row
//  0 at the bottom, so scr flips storage y; pointer and click uv are already in scr.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PINE_TAU: f32 = 6.2831853;
// Parastichy counts: neighbours on the golden-angle spiral are 8 and 13 apart.
const PINE_N1: f32 = 13.0;
const PINE_N2: f32 = 8.0;
const PINE_RADIUS: f32 = 0.44;
const PINE_CLICKS: u32 = 6u;

fn pineAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn pineLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn pineHash1(n: f32) -> f32 {
  return fract(sin(n * 12.9898 + 4.1414) * 43758.5453);
}

fn pineHash2(p: vec2<f32>) -> f32 {
  // Integer avalanche hash on the float bits: no lattice period, same on every GPU.
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn pineNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = pineHash2(i);
  let b = pineHash2(i + vec2<f32>(1.0, 0.0));
  let c = pineHash2(i + vec2<f32>(0.0, 1.0));
  let d = pineHash2(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn pineIridescence(x: f32) -> vec3<f32> {
  // Thin-film pastel: blue → rose → mint → gold, soft and never saturated.
  return 0.62 + 0.38 * cos(PINE_TAU * (vec3<f32>(x) + vec3<f32>(0.0, 0.33, 0.67)));
}

// One scale at cone-space point p (cone rim at |p| = 1). Returns
// (height 0..1, cell hash, distance to the plate edge, radial coordinate in the cell).
// `openAmt` shrinks every plate toward its base so the gaps between them widen.
fn pineScale(p: vec2<f32>, openAmt: f32) -> vec4<f32> {
  let r = max(length(p), 1e-4);
  let a = atan2(p.y, p.x) / PINE_TAU;
  let lr = log(r);
  // Log-polar lattice: u1 and u2 change by 13 and 8 (integers) when a wraps, so
  // the cells line up across the atan2 cut. The log-r weights make the cells square.
  let u1 = PINE_N1 * a + (PINE_N2 / PINE_TAU) * lr;
  let u2 = PINE_N2 * a - (PINE_N1 / PINE_TAU) * lr;
  let cell = floor(vec2<f32>(u1, u2));
  // 8·k1 − 13·k2 is the same for a cell on either side of the seam: a seam-free id.
  let id = PINE_N2 * cell.x - PINE_N1 * cell.y;
  let h = pineHash1(id);
  let f = vec2<f32>(u1, u2) - cell - 0.5;
  // Outward (growing r) in cell coordinates.
  let outward = normalize(vec2<f32>(PINE_N2, -PINE_N1));
  let across = vec2<f32>(-outward.y, outward.x);
  let al = dot(f, outward);
  let ac = dot(f, across);
  // Rhombic plate whose tip points outward; opening pulls it in toward its base.
  let shrink = 1.0 - 0.42 * openAmt;
  let alS = (al + 0.5) / shrink - 0.5;
  // Shield shape: half rounded, half rhombic, widest a little below the tip.
  let v = vec2<f32>(ac * 1.7, (alS + 0.04) * 1.3);
  let plate = 1.0 - mix(length(v) * 1.15, abs(v.x) + abs(v.y), 0.55) / max(shrink, 0.2);
  let edgeDist = plate;
  // Dome with a raised umbo near the outer tip.
  let dome = clamp(plate, 0.0, 1.0);
  let umbo = exp(-dot(vec2<f32>(ac * 1.3, alS - 0.2), vec2<f32>(ac * 1.3, alS - 0.2)) * 55.0) * 0.5;
  let height = clamp(sqrt(dome) * (0.75 + 0.25 * openAmt) + umbo * step(0.0, plate), 0.0, 1.2);
  return vec4<f32>(height, h, edgeDist, al);
}

fn pineBackground(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  let q = (scr - vec2<f32>(0.5, 0.5)) * vec2<f32>(aspect, 1.0);
  var col = mix(vec3<f32>(0.03, 0.05, 0.1), vec3<f32>(0.005, 0.01, 0.025), clamp(length(q) * 1.3, 0.0, 1.0));
  // Soft out-of-focus snow behind the cone, drifting down slowly.
  for (var layer = 0; layer < 2; layer++) {
    let lf = f32(layer);
    let g = (scr * vec2<f32>(aspect, 1.0) + vec2<f32>(0.03 * sin(t * 0.2 + lf), -t * (0.02 + 0.015 * lf))) * (6.0 + 5.0 * lf);
    let id = floor(g);
    let f = fract(g) - 0.5;
    let rnd = pineHash2(id + vec2<f32>(lf * 17.0, 3.0));
    let off = vec2<f32>(pineHash2(id + vec2<f32>(5.1, lf)), pineHash2(id + vec2<f32>(lf, 9.7))) - 0.5;
    let disc = 1.0 - smoothstep(0.08, 0.14, length(f - off * 0.6));
    col += vec3<f32>(0.5, 0.6, 0.8) * disc * step(0.72, rnd) * (0.05 + 0.04 * lf);
  }
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let t = u.config.x;

  let bloomAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let frostAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let sheenAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let warmAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // Cone space: rim at |p| = 1, centred, a slow tilt so the cone breathes.
  let p = (scr - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0) / PINE_RADIUS;
  let r = length(p);
  let lr = log(max(r, 1e-4));

  // The bloom: a slow opening wave from the rim inward; bass widens it.
  let wave = 0.5 + 0.5 * sin(lr * 2.6 + t * 0.45);
  let openAmt = clamp(bloomAmt * (0.55 + 0.45 * wave) + 0.18 * min(bass, 1.5), 0.0, 1.0);

  let sc = pineScale(p, openAmt);
  // Normal from the height field (two more lattice taps, one pixel apart).
  let pxc = vec2<f32>(aspect, 1.0) / (dimsF.y * PINE_RADIUS);
  let hx = pineScale(p + vec2<f32>(pxc.x, 0.0), openAmt).x;
  let hy = pineScale(p + vec2<f32>(0.0, pxc.y), openAmt).x;
  let relief = 0.035 * max(r, 0.15);
  let nrm = normalize(vec3<f32>(-(hx - sc.x) / pxc.x * relief, -(hy - sc.x) / pxc.y * relief, 1.0));
  let height = sc.x;
  let cellH = sc.y;
  let onPlate = smoothstep(0.0, 0.04, sc.z);
  // The rim is the outer scales themselves, so the silhouette is scalloped.
  let disc = 1.0 - smoothstep(0.9, 0.96, r);
  let coneMask = max(disc, onPlate * (1.0 - smoothstep(1.02, 1.1, r)));
  let ao = mix(0.35, 1.0, smoothstep(0.08, 0.7, r));
  let core = 1.0 - smoothstep(0.05, 0.12, r);

  // ── Frost state from last frame (exact load), then this frame's growth and melt.
  let prev = textureLoad(dataTextureC, coord, 0);
  var frost = prev.r;
  var warmth = prev.g;
  var wet = prev.b;
  var needle = prev.a;

  let toMouse = (scr - mouse) * vec2<f32>(aspect, 1.0);
  let haloR = mix(0.05, 0.2, warmAmt) * select(1.0, 1.35, down);
  let heat = exp(-dot(toMouse, toMouse) / (haloR * haloR)) * mix(0.25, 1.0, warmAmt) * select(0.7, 1.0, down);
  warmth = clamp(max(warmth * 0.975, heat), 0.0, 1.0);

  let growth = mix(0.0015, 0.012, frostAmt) * (0.6 + 0.4 * onPlate);
  let ceiling = mix(0.35, 1.0, frostAmt);
  let before = frost;
  frost = frost + growth * max(ceiling - frost, 0.0) * (1.0 - warmth);
  frost = frost - 0.09 * warmth * frost;

  // Crystallization waves from recent clicks: a ring that runs out along the spiral.
  var crystal = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, PINE_CLICKS); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 6.0) {
      continue;
    }
    let cp = (rip.xy - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0) / PINE_RADIUS;
    // Distance measured partly along the spiral arms so the ring swirls with them.
    let dc = length(p - cp) + 0.08 * sin((atan2(p.y, p.x) * PINE_N2 / PINE_TAU - lr * 1.4) * PINE_TAU);
    let front = age * 0.65;
    let x = (dc - front) / 0.07;
    crystal = max(crystal, exp(-x * x) * exp(-age * 0.35));
  }
  frost = clamp(max(frost, crystal * 0.95 * (1.0 - warmth * 0.7)), 0.0, 1.0);
  needle = clamp(needle + 0.006 * frost * (1.0 - needle) + 0.25 * crystal * (1.0 - needle), 0.0, 1.0);
  needle = needle * (1.0 - 0.08 * warmth);
  wet = clamp(max(wet * 0.985, (before - frost) * 30.0), 0.0, 1.0);
  wet = max(wet, warmth * 0.6);

  // ── Cedar wood: dark resinous plates, amber resin in the gaps when wet.
  let lightDir = normalize(vec3<f32>(-0.45, -0.55, 0.7));
  let diff = max(dot(nrm, lightDir), 0.0);
  let grain = pineNoise(vec2<f32>(sc.w * 30.0, cellH * 50.0 + sc.z * 6.0));
  var wood = mix(vec3<f32>(0.1, 0.035, 0.015), vec3<f32>(0.24, 0.1, 0.04), cellH * 0.5 + grain * 0.5);
  // Lip shadow just inside the plate edge makes each scale read as a raised shield.
  let lip = smoothstep(0.0, 0.12, sc.z);
  wood = wood * (0.15 + 1.0 * diff) * (0.45 + 0.55 * lip) * onPlate * ao;
  // Gaps between opened scales: deep resin shadow with a faint amber glow.
  let gap = (1.0 - onPlate) * coneMask;
  wood += vec3<f32>(0.035, 0.012, 0.003) * gap * (0.3 + openAmt) * (0.4 + 0.6 * wet);
  // Wet resin gloss where the frost melted.
  let viewH = normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0));
  let spec = pow(max(dot(nrm, viewH), 0.0), 60.0);
  wood += vec3<f32>(1.0, 0.62, 0.28) * spec * wet * onPlate * 0.9;

  // ── Rime frost: crust on the plate tops, needles feathering out from the edges.
  let crustN = pineNoise(p * 38.0 + vec2<f32>(cellH * 7.0)) * 0.6 + pineNoise(p * 90.0) * 0.4;
  let crust = smoothstep(1.0 - frost, 1.0 - frost + 0.25, crustN * 0.7 + height * 0.5) * frost;
  // Needles: thin streaks running out along the radius, rooted at the plate edge.
  let rdir = p / max(r, 1e-4);
  let tang = vec2<f32>(-rdir.y, rdir.x);
  let streak = fract(dot(p, tang) * 140.0 / max(r, 0.2) + cellH * 9.0);
  let needleLine = 1.0 - smoothstep(0.06, 0.2, abs(streak - 0.5));
  let edgeBand = 1.0 - smoothstep(0.0, 0.05 + 0.25 * needle, abs(sc.z));
  let needles = needleLine * edgeBand * needle * frost * (0.5 + 0.5 * pineNoise(p * 60.0 + vec2<f32>(cellH * 3.0)));
  let rime = clamp(crust * 0.85 + needles, 0.0, 1.0) * coneMask * (1.0 - core * 0.5);

  // Pearlescent sheen on the ice: thin-film hue from the plate tilt.
  let film = pineIridescence(nrm.x * 0.9 + nrm.y * 0.6 + height * 0.5 + 0.08 * mids);
  let iceBase = mix(vec3<f32>(0.78, 0.86, 0.95), film, sheenAmt * 0.6);
  let iceLit = iceBase * (0.45 + 0.75 * diff) + vec3<f32>(0.9, 0.95, 1.0) * spec * 0.6;

  // Sparkle: crystals catch the light on a slow per-crystal clock; treble wakes more.
  let sparkCell = floor(scr * dimsF / 3.0);
  let sh = pineHash2(sparkCell);
  let twinkle = pow(max(sin(t * 2.4 + sh * PINE_TAU), 0.0), 30.0);
  let sparkle = twinkle * step(1.0 - (0.04 + 0.08 * min(treble, 1.5)) * (0.4 + sheenAmt), pineHash2(sparkCell + vec2<f32>(3.3, 7.7))) * rime;

  // ── Compose.
  let bg = pineBackground(scr, aspect, t);
  var col = mix(bg, wood, coneMask);
  col = mix(col, iceLit, rime);
  col = mix(col, vec3<f32>(0.06, 0.03, 0.02), core * coneMask);
  // Emissive: sparkle, the warm halo's glow, the crystallization front.
  var emissive = vec3<f32>(0.85, 0.92, 1.0) * sparkle * (1.6 + 2.0 * sheenAmt)
               + vec3<f32>(1.0, 0.45, 0.12) * warmth * warmth * 0.35 * coneMask
               + vec3<f32>(0.55, 0.85, 1.0) * crystal * 0.6 * coneMask;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = pineAces(emissive);
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = base + light * (vec3<f32>(1.0) - base);

  let alpha = clamp(max(coneMask, pineLuma(light) + pineLuma(bg) * 2.0), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let depth = clamp(0.25 + coneMask * (0.35 + 0.35 * height + 0.1 * rime), 0.0, 1.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(frost, warmth, wet, needle));
}
