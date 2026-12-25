// ═══════════════════════════════════════════════════════════════════
//  Frost Pinecone Bloom
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-25
//  Ideas (2026-12-25): resin beads (held heat bleeds amber drops out of the crevices;
//         each swells on its own, gathers the lamp into a crescent and stays until the
//         frost takes it); refreeze front (the held thaw stays open after release and
//         freezes from its rim inward as a growing front of clear glaze, leaving fresh
//         rime behind it); 22 degree ice halo (treble: the needle tips are hexagonal
//         prisms, and those at the minimum-deviation angle from the lamp flash in halo
//         order, sharp red inside to blue-white outside); spiral frost-snap (a click's
//         cold runs fast along one family of spirals and slowly across them, and each
//         scale it reaches snaps shut, flashes and eases open again).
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
//             length 0..1 + 2 x thaw level (0..7, 0 until the pointer is held).
//             Everything starts at 0, so the frost grows in on load.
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
//  0 at the bottom, so scr = genFlipY(storage uv). Pointer and clicks come from
//  _gen_pointer.wgsl in storage uv and go through the same flip.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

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

// The scale lattice as a continuous coordinate, and back. u1 and u2 change by 13 and 8
// when the angle wraps, so 8 u1 - 13 u2 is the same on either side of the cut.
fn pineLattice(p: vec2<f32>) -> vec2<f32> {
  let a = atan2(p.y, p.x) / PINE_TAU;
  let lr = log(max(length(p), 1e-4));
  return vec2<f32>(PINE_N1 * a + (PINE_N2 / PINE_TAU) * lr, PINE_N2 * a - (PINE_N1 / PINE_TAU) * lr);
}

fn pineFromLattice(l: vec2<f32>) -> vec2<f32> {
  let a = (PINE_N1 * l.x + PINE_N2 * l.y) / 233.0;
  let lr = PINE_TAU * (PINE_N2 * l.x - PINE_N1 * l.y) / 233.0;
  return exp(lr) * vec2<f32>(cos(a * PINE_TAU), sin(a * PINE_TAU));
}

// When the frost-snap from a click on scale `start` reaches scale `cell`, in seconds. It
// steps quickly along the 8-spirals and slowly from one to the next, so its front is a
// spiral. Of the two ways round the cone it takes the shorter.
fn pineSnapDelay(cell: vec2<f32>, start: vec2<f32>) -> f32 {
  let d = cell - start;
  let turn = vec2<f32>(PINE_N1, PINE_N2);
  let w = vec2<f32>(0.05, 0.17);
  let a = dot(abs(d), w);
  let b = dot(abs(d - turn), w);
  let c = dot(abs(d + turn), w);
  return min(a, min(b, c));
}

fn pineThaw(q: vec2<i32>, dims: vec2<i32>) -> f32 {
  return floor(textureLoad(dataTextureC, clamp(q, vec2<i32>(0), dims - 1), 0).a * 0.5);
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
  let scr = genFlipY(suv);
  let t = u.config.x;

  let bloomAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let frostAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let sheenAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let warmAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // Cone space: rim at |p| = 1, centred, a slow tilt so the cone breathes.
  let p = (scr - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0) / PINE_RADIUS;
  let r = length(p);
  let lr = log(max(r, 1e-4));

  // The bloom: a slow opening wave from the rim inward; bass widens it.
  let wave = 0.5 + 0.5 * sin(lr * 2.6 + t * 0.45);
  var openAmt = clamp(bloomAmt * (0.55 + 0.45 * wave) + 0.18 * min(bass, 1.5), 0.0, 1.0);

  // ── Idea 4: the spiral frost-snap. Cones shut when they are chilled and wet: the cold steps
  // from scale to scale over the lattice, and each one snaps shut and eases open again.
  var snapFlash = 0.0;
  let n = min(u32(u.config.y), 50u);
  var scaleCell = vec2<f32>(0.0);
  if (n > 0u) {
    scaleCell = floor(pineLattice(p));
  }
  for (var k = 0u; k < min(n, PINE_CLICKS); k++) {
    let ri = n - 1u - k;
    let age = t - u.ripples[ri].z;
    if (u.ripples[ri].z <= 0.0 || age < 0.0 || age > 5.0) {
      continue;
    }
    let cp = (genFlipY(genRippleUv(ri)) - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0) / PINE_RADIUS;
    // A click off the cone starts at the nearest rim scale.
    let start = floor(pineLattice(cp * min(1.0, 0.98 / max(length(cp), 1e-3))));
    let since = age - 0.12 - pineSnapDelay(scaleCell, start);
    if (since > 0.0) {
      openAmt *= 1.0 - smoothstep(0.0, 0.07, since) * exp(-since * 1.5);
      snapFlash = max(snapFlash, smoothstep(0.0, 0.04, since) * exp(-since * 5.0));
    }
  }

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
  // The thaw level rides above the needle length; both are plain numbers below 16.
  let dimsI = vec2<i32>(dims);
  var thaw = floor(prev.a * 0.5);
  var needle = prev.a - 2.0 * thaw;

  let toMouse = (scr - mouse) * vec2<f32>(aspect, 1.0);
  let haloR = mix(0.05, 0.2, warmAmt) * select(1.0, 1.35, down);
  let heat = exp(-dot(toMouse, toMouse) / (haloR * haloR)) * mix(0.25, 1.0, warmAmt) * select(0.7, 1.0, down);
  warmth = clamp(max(warmth * 0.975, heat), 0.0, 1.0);

  // ── Idea 2: the refreeze front. Texels the held pointer has thawed stay open until the ice
  // next to them reaches them, so the thaw closes from its rim inward. `hereThaw` is the thawed
  // share of the neighbourhood, which places the front and smooths it.
  let reach = max(i32(round(dimsF.y / 420.0)), 1);
  var openShare = 0.0;
  var closing = false;
  var beadId = 0.0;
  var beadCell = vec2<f32>(0.0);
  if (coneMask > 0.0) {
    var ring = vec4<f32>(pineThaw(coord + vec2<i32>(reach, 0), dimsI), pineThaw(coord - vec2<i32>(reach, 0), dimsI),
                         pineThaw(coord + vec2<i32>(0, reach), dimsI), pineThaw(coord - vec2<i32>(0, reach), dimsI));
    ring = min(ring, vec4<f32>(1.0));
    openShare = dot(ring, vec4<f32>(0.125));
    // One wider set of taps, only where the first four found a thaw.
    if (openShare > 0.0 || thaw > 0.5) {
      for (var k = 0; k < 4; k++) {
        let ko = (vec2<i32>(k & 1, k >> 1u) * 2 - 1) * reach * 2;
        openShare += 0.125 * min(pineThaw(coord + ko, dimsI), 1.0);
      }
    }
    // ── Idea 1: beads swell one level at a time while the heat is held, each on its own clock.
    if (down || thaw > 0.5) {
      beadCell = floor(pineLattice(p) * 2.0);
      beadId = PINE_N2 * beadCell.x - PINE_N1 * beadCell.y;
    }
    if (down && heat > 0.3 * mix(0.25, 1.0, warmAmt)) {
      let swell = pineHash2(vec2<f32>(beadId, fract(t * 5.37) * 811.0)) < 0.16;
      thaw = select(max(thaw, 1.0), min(thaw + 1.0, 7.0), swell);
    } else if (thaw > 0.5 && warmth < 0.2 && min(min(ring.x, ring.y), min(ring.z, ring.w)) < 0.5) {
      let roll = pineHash2(vec2<f32>(coord) + vec2<f32>(fract(t * 7.13) * 911.0, fract(t * 3.71) * 577.0));
      // Ice runs quickly over a scale, at a pace of its own, and slowly across the wet crevices,
      // so the front is as ragged as the cone.
      let feather = smoothstep(0.25, 0.75, pineNoise(vec2<f32>(atan2(p.y, p.x) * 22.0, r * 5.0)));
      let pace = mix(0.16, 0.25 + 0.6 * fract(cellH * 5.7), onPlate) * (0.35 + 0.65 * feather);
      closing = roll < pace;
      thaw = select(thaw, 0.0, closing);
    }
  }
  let thawed = min(thaw, 1.0);

  let growth = mix(0.0015, 0.012, frostAmt) * (0.6 + 0.4 * onPlate) * (1.0 - 0.96 * thawed);
  let ceiling = mix(0.35, 1.0, frostAmt);
  let before = frost;
  frost = frost + growth * max(ceiling - frost, 0.0) * (1.0 - warmth);
  frost = frost - 0.09 * warmth * frost;

  // Crystallization waves from recent clicks: a ring that runs out along the spiral.
  var crystal = 0.0;
  for (var k = 0u; k < min(n, PINE_CLICKS); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 6.0) {
      continue;
    }
    let cp = (genFlipY(genRippleUv(n - 1u - k)) - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0) / PINE_RADIUS;
    // Distance measured partly along the spiral arms so the ring swirls with them.
    let dc = length(p - cp) + 0.08 * sin((atan2(p.y, p.x) * PINE_N2 / PINE_TAU - lr * 1.4) * PINE_TAU);
    let front = age * 0.65;
    let x = (dc - front) / 0.07;
    crystal = max(crystal, exp(-x * x) * exp(-age * 0.35));
  }
  frost = clamp(max(frost, crystal * 0.95 * (1.0 - warmth * 0.7)), 0.0, 1.0);
  if (closing || (thaw > 0.5 && crystal > 0.5 && !down)) {
    // The front leaves fresh rime where it has passed.
    thaw = 0.0;
    frost = max(frost, 0.55 * ceiling);
    needle = max(needle, 0.5);
  }
  needle = clamp(needle + 0.006 * frost * (1.0 - needle) + 0.25 * crystal * (1.0 - needle), 0.0, 1.0);
  needle = needle * (1.0 - 0.08 * warmth);
  wet = clamp(max(wet * 0.985, (before - frost) * 30.0), 0.0, 1.0);
  wet = max(wet, warmth * 0.6);
  wet = max(wet, 0.8 * thawed);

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
  // Needles: thin streaks running out along the radius (constant angle), rooted at
  // the plate edge.
  let ang = atan2(p.y, p.x) / PINE_TAU;
  let streak = fract(ang * 420.0 + cellH * 9.0);
  let needleLine = 1.0 - smoothstep(0.06, 0.2, abs(streak - 0.5));
  let edgeBand = 1.0 - smoothstep(0.0, 0.05 + 0.25 * needle, abs(sc.z));
  let needles = needleLine * edgeBand * needle * frost * (0.5 + 0.5 * pineNoise(p * 60.0 + vec2<f32>(cellH * 3.0)));
  let rime = clamp(crust * 0.85 + needles, 0.0, 1.0) * coneMask * (1.0 - core * 0.5);

  // ── Idea 1: the resin beads. Drops sit where a crevice meets the edge of a scale, a flattened
  // dome each: dark amber where the lamp enters, bright where the drop gathers it on the far side.
  var beadCover = 0.0;
  var beadCol = vec3<f32>(0.0);
  var beadGlint = 0.0;
  if (thaw > 0.5) {
    let bh1 = pineHash1(beadId * 1.7 + 3.0);
    let bh2 = pineHash1(beadId * 2.3 + 11.0);
    let centre = pineFromLattice((beadCell + vec2<f32>(0.3 + 0.4 * fract(bh1 * 9.0), 0.3 + 0.4 * fract(bh2 * 9.0))) / 2.0);
    let seat = pineScale(centre, openAmt).z;
    // Radius in cone units: the cell is about 0.2 r wide.
    let br = 0.206 * max(length(centre), 0.08) * (0.14 + 0.13 * bh2) * sqrt(thaw / 7.0);
    let bd = (p - centre) / max(br, 1e-4);
    let bl = length(bd);
    if (seat > -0.32 && seat < 0.14 && bh1 > 0.3 && bl < 1.0 && r > 0.1) {
      let bz = sqrt(1.0 - bl * bl);
      let bn = normalize(vec3<f32>(bd, bz + 0.25));
      // The lamp is up and to the left, so the light gathers low and to the right.
      let gather = smoothstep(0.1, 0.95, dot(bd, -normalize(lightDir.xy))) * (1.0 - 0.6 * bz);
      beadCover = smoothstep(1.0, 0.78, bl);
      beadCol = mix(vec3<f32>(0.2, 0.05, 0.005), vec3<f32>(0.95, 0.42, 0.06), 0.25 + 0.75 * gather) * (0.55 + 0.45 * bz);
      beadGlint = pow(max(dot(bn, viewH), 0.0), 90.0) * beadCover;
    }
  }
  // Idea 2: a rim of clear glaze stands where the front is, over the wet cedar.
  // It only shows where the cone is cold enough for it to move.
  let combs = 1.0 - smoothstep(0.1, 0.4, abs(fract(ang * 210.0 + cellH * 9.0) - 0.5));
  let front = 4.0 * openShare * (1.0 - openShare) * coneMask * smoothstep(0.19, 0.05, warmth)
            * (0.5 + 0.5 * combs) * mix(0.35, 1.0, onPlate);
  let glazeSpec = pow(max(dot(nrm, viewH), 0.0), 14.0);

  // ── Idea 3: the 22 degree halo, drawn only in the rime. Every colour starts at its own minimum
  // deviation, red first, and fades outward, so the inner edge is a clean red.
  let haloAmt = smoothstep(0.05, 0.9, treble) * coneMask;
  var haloLight = vec3<f32>(0.0);
  var haloTint = vec3<f32>(1.0);
  if (haloAmt > 0.0 && frost > 0.02) {
    let rho = length(p - vec2<f32>(-0.2, -0.25) - 0.05 * vec2<f32>(sin(t * 0.21), cos(t * 0.17)));
    let e = vec3<f32>(rho) - vec3<f32>(0.56, 0.615, 0.68);
    let ring = smoothstep(vec3<f32>(-0.015), vec3<f32>(0.02), e) * exp(-max(e, vec3<f32>(0.0)) / 0.075);
    // One prism per needle tip; it flashes as it turns through the right angle.
    let tipGrid = vec2<f32>(ang * 156.0 + cellH * 9.0, lr * 25.0);
    let tipId = floor(tipGrid);
    let th = pineHash2(tipId);
    let tf = fract(tipGrid) - 0.5 - 0.4 * (vec2<f32>(fract(th * 13.0), fract(th * 29.0)) - 0.5);
    // A tip is a short spike pointing out along the radius.
    let spike = exp(-pow(tf.x / 0.1, 2.0) - pow(tf.y / 0.28, 2.0));
    let turn = pow(max(sin(t * (0.9 + 0.8 * th) + th * 40.0), 0.0), 5.0);
    let edge = 1.0 - smoothstep(0.03, 0.3, abs(sc.z - 0.03));
    // A few prisms elsewhere pass one pure colour each.
    let stray = clamp(1.0 - abs(vec3<f32>(fract(th * 7.0) * 1.6 - 0.3) - vec3<f32>(0.0, 0.5, 1.0)) * 2.2, vec3<f32>(0.0), vec3<f32>(1.0));
    // The rime around it goes a little dark, as the sky does inside a real halo.
    haloTint = mix(vec3<f32>(1.0), vec3<f32>(0.62) + ring * vec3<f32>(0.75, 0.6, 0.62), 0.85 * haloAmt);
    haloLight = (ring * rime * 0.22
              + (ring * 3.4 * (0.25 + 0.75 * turn) + stray * step(0.8, th) * turn * 2.2) * spike * (0.25 + 0.75 * edge))
              * haloAmt * smoothstep(0.02, 0.4, frost);
  }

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
  col = mix(col, vec3<f32>(0.42, 0.52, 0.6) * (0.4 + 0.7 * diff), front * 0.6);
  col = mix(col, iceLit * haloTint, rime);
  col = mix(col, beadCol, beadCover * (1.0 - 0.7 * rime));
  col = mix(col, vec3<f32>(0.06, 0.03, 0.02), core * coneMask);
  // Emissive: sparkle, the warm halo's glow, the crystallization front.
  var emissive = vec3<f32>(0.85, 0.92, 1.0) * sparkle * (1.6 + 2.0 * sheenAmt)
               + vec3<f32>(1.0, 0.45, 0.12) * warmth * warmth * 0.35 * coneMask
               + vec3<f32>(0.55, 0.85, 1.0) * crystal * 0.6 * coneMask;
  emissive += haloLight;
  emissive += vec3<f32>(1.0, 0.86, 0.6) * beadGlint * 2.4 + beadCol * beadCover * 0.25;
  emissive += vec3<f32>(0.7, 0.9, 1.0) * front * (0.05 + 0.8 * glazeSpec);
  // The snapping scale throws the light off its rim.
  emissive += vec3<f32>(0.8, 0.93, 1.0) * snapFlash * onPlate * coneMask * (0.12 + 1.5 * (1.0 - smoothstep(0.0, 0.16, abs(sc.z - 0.05))) + 0.5 * spec);
  emissive = min(emissive, vec3<f32>(8.0));
  let light = pineAces(emissive);
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = base + light * (vec3<f32>(1.0) - base);

  let alpha = clamp(max(coneMask, pineLuma(light) + pineLuma(bg) * 2.0), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let depth = clamp(0.25 + coneMask * (0.35 + 0.35 * height + 0.1 * rime), 0.0, 1.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(frost, warmth, wet, needle + 2.0 * thaw));
}
