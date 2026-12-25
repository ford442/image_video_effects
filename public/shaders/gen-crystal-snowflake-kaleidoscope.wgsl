// ═══════════════════════════════════════════════════════════════════
//  Crystal Snowflake Kaleidoscope
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): etched bevels (mids: a ground edge along each mirror shows the view
//         again, shifted, under a frosted tooth, and splits a glint that runs along the
//         seam); chamber depth (drag, held: flakes, facets and lights lie at their own
//         depths and slide over one another while the tube is tipped); fold-order
//         shimmer (click: the front folds the hexagon again to twelve, then eighteen);
//         sparkle sweep (treble: a line of light turns round the tube and fine crystal
//         faces fire along it in spectral order)
//  Ideas: three real mirrors (a 30-60-90 chamber), so the view tiles the plane and each
//         further reflection is dimmer and bluer; two dendritic snowflakes that keep
//         recrystallising, used as a height field that bends the picture; a lattice of
//         flat prism facets below them, whose edges split white light; rime that grows
//         out of the outer mirror seams; bass, mids and treble run up the crystal arms
//         as the first, second and third harmonic of one pulse; a click is folded by
//         the mirrors too, so its bloom opens in every cell at once
//  A packing: raw (afterglow r, g, b 0..4, ice cover 0..1) from row 1 up. Row 0 = state:
//         0 = (fract time, magic, pointer x, pointer y in screen heights, y up),
//         1 = (eased bass, mids, treble, picture seen 0..1), 2 = (chamber turn hi,
//         turn lo, spin in turns / s, held), 3 = (focus x, focus y, a picture was ever
//         seen, 0), 4 = (whole seconds mod 1024, search step 0..63, 0, 0), 5 = (tip of
//         the tube x, y, 0, 0).
// ═══════════════════════════════════════════════════════════════════
//  With a picture bound, the chamber looks at that picture. With none (or a black
//  one) it looks at the lights of a tree, out of focus, over midnight blue.
//  All drawing is done in screen space, y up, x in screen heights. Storage row 0 is
//  the screen bottom in Generative input and the top with a picture. The uniforms do
//  not say which it is, but only a picture is ever bright: once one has been seen the
//  view stays that way up, also while the picture is black. A picture that has been
//  black from the start cannot be told from Generative input.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const CK_TAU: f32 = 6.28318530718;
const CK_MAGIC: f32 = 0.4453125;
const CK_N30: vec2<f32> = vec2<f32>(-0.5, 0.86602540378);   // normal of the mirror at 30 degrees
const CK_CLICKS: u32 = 4u;

// v with the ten mantissa bits that rgba16float feedback keeps. The clock and the pointer are rounded before they are used as
// well as stored, so a repeated frame time is no time at all and a still pointer is still.
fn ckKept(v: vec2<f32>) -> vec2<f32> {
  let r = bitcast<vec2<f32>>((bitcast<vec2<u32>>(v) + vec2<u32>(0x1000u)) & vec2<u32>(0xffffe000u));
  return select(vec2<f32>(0.0), r, abs(v) >= vec2<f32>(6.2e-5));
}

fn ckAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The scene value that the tone curve maps back to y, so clear ice shows the picture as it is.
fn ckUnAces(y: vec3<f32>) -> vec3<f32> {
  let c = clamp(y, vec3<f32>(0.0), vec3<f32>(0.97));
  let a = 2.51 - 2.43 * c;
  let b = 0.03 - 0.59 * c;
  return (sqrt(b * b + 0.56 * a * c) - b) / (2.0 * a);
}

fn ckHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn ckNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = ckHash(i);
  let b = ckHash(i + vec2<f32>(1.0, 0.0));
  let c = ckHash(i + vec2<f32>(0.0, 1.0));
  let d = ckHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn ckRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

struct Fold {
  q: vec2<f32>,     // the point inside the chamber
  bounces: f32,     // reflections off the outer mirror
}

// Three mirrors: y = 0, the line at 30 degrees and x = apothem.
fn ckFold(p: vec2<f32>, apothem: f32) -> Fold {
  var q = p;
  var n = 0.0;
  for (var i = 0; i < 9; i++) {
    q = abs(q);
    q -= 2.0 * max(dot(q, CK_N30), 0.0) * CK_N30;
    q.y = abs(q.y);
    if (q.x <= apothem) { break; }
    q.x = 2.0 * apothem - q.x;
    n += 1.0;
  }
  return Fold(q, n);
}

fn ckHex(d: vec2<f32>) -> f32 {
  let a = abs(d);
  return max(a.x, a.x * 0.5 + a.y * 0.8660254);
}

// One arm of a stellar dendrite as a roofed ridge, height 0..1. u runs along the arm, v away
// from it, both in chamber apothems. grow picks between two crystal habits.
fn ckArm(u1: f32, v1: f32, seed: f32, grow: f32, reach: f32) -> f32 {
  let v = abs(v1);
  // Stacked hexagonal plates at the heart.
  let hd = u1 * 0.8660254 + v * 0.5;
  let step1 = fract(hd / 0.058);
  var h = smoothstep(0.232, 0.222, hd) * (0.30 + 0.45 * abs(step1 * 2.0 - 1.0) + 0.6 * max(0.06 - hd, 0.0) * 10.0);
  // The arm.
  let k0 = clamp(u1 / reach, 0.0, 1.0);
  h = max(h, (1.0 - v / (0.030 * (1.0 - k0) + 0.007)) * smoothstep(reach, reach - 0.03, u1));
  // Side branches at sixty degrees, each with its own barbs and an end plate.
  for (var i = 0; i < 6; i++) {
    let fi = f32(i);
    let at = 0.235 + fi * 0.122;
    if (at > reach - 0.03) { break; }
    let ha = ckHash(vec2<f32>(fi, seed));
    let hb = ckHash(vec2<f32>(fi, seed + 1.0));
    let hc = mix(ha, hb, grow);
    let len = (0.10 + 0.34 * hc) * (1.08 - 0.62 * k0) * smoothstep(0.0, 0.25, reach - at);
    let a = vec2<f32>(u1 - at, v);
    let along = dot(a, vec2<f32>(0.5, 0.8660254));
    let across = abs(dot(a, vec2<f32>(0.8660254, -0.5)));
    if (along < -0.02 || along > len + 0.05) { continue; }
    let k = clamp(along / max(len, 1e-3), 0.0, 1.0);
    let ridge = (1.0 - across / (0.019 * (1.0 - k) + 0.006)) * step(along, len);
    let gap = 0.047;
    let b = abs(fract((along - across * 0.577) / gap) - 0.5) * 2.0;
    let barb = (1.0 - b * 2.0) * smoothstep(0.085 * (1.0 - 0.75 * k), 0.055 * (1.0 - 0.75 * k), across) * step(along, len) * step(0.02, along);
    let tip = ckHex(vec2<f32>(along - len, across).yx);
    let plate = smoothstep(0.034, 0.030, tip) * (0.45 + 0.4 * tip / 0.034);
    h = max(h, max(max(ridge * 0.9, barb * 0.62), plate * step(0.42, hc)));
  }
  return clamp(h, 0.0, 1.0);
}

struct Ice {
  a: f32,           // front flake height
  b: f32,           // back flake height
}

// Both flakes, each at its own chamber point (in apothems). One grows along each of the two inner mirrors.
fn ckIce(q: vec2<f32>, qBack: vec2<f32>, t: f32, swell: f32) -> Ice {
  let ca = t / 19.0;
  let cb = t / 23.0 + 0.5;
  let ga = smoothstep(0.55, 1.0, fract(ca));
  let gb = smoothstep(0.55, 1.0, fract(cb));
  let ia = floor(ca) - 512.0 * floor(ca / 512.0);
  let ib = floor(cb) - 512.0 * floor(cb / 512.0);
  let front = ckArm(q.x, q.y, 3.0 + ia, ga, 0.90 + 0.08 * swell);
  let r = vec2<f32>(dot(qBack, vec2<f32>(0.8660254, 0.5)), dot(qBack, CK_N30));
  let back = ckArm(r.x * 0.86, r.y * 0.86, 900.0 + ib, gb, 0.84 + 0.10 * swell);
  return Ice(front, back);
}

struct Facet {
  tilt: vec2<f32>,
  edge: f32,        // distance to the nearest facet edge, in cells
  id: f32,
}

// Flat triangular prisms, each tilted its own way.
fn ckFacet(q: vec2<f32>, cells: f32, turn: f32) -> Facet {
  let s = vec2<f32>(q.x - q.y * 0.57735, q.y * 1.1547) * cells;
  let i = floor(s);
  let f = fract(s);
  let upper = f.x + f.y > 1.0;
  let id = ckHash(i + vec2<f32>(select(0.0, 0.5, upper), cells));
  let a = (id + turn) * CK_TAU;
  return Facet(vec2<f32>(cos(a), sin(a)) * (0.35 + 0.65 * fract(id * 7.31)), min(min(f.x, f.y), min(min(1.0 - f.x, 1.0 - f.y), abs(1.0 - f.x - f.y))), id);
}

// Tree lights out of focus over midnight blue. c in screen heights.
fn ckTree(c: vec2<f32>, t: f32, flick: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.0015, 0.0045, 0.022), vec3<f32>(0.004, 0.015, 0.064), 0.5 + 0.5 * sin(c.y * 2.2 + 0.7 * sin(c.x * 1.7)));
  col += vec3<f32>(0.060, 0.018, 0.002) * pow(ckNoise(c * 2.3 + vec2<f32>(t * 0.02, 4.0)), 3.0);
  col += vec3<f32>(0.001, 0.012, 0.007) * ckNoise(c * 5.0 + 17.0);
  for (var l = 0; l < 4; l++) {
    let fl = f32(l);
    let sc = 4.2 + 3.1 * fl;
    let g = ckRot(c, 0.5 + 1.1 * fl) * sc + vec2<f32>(t * 0.018 * (1.0 + fl), fl * 5.7);
    let id = floor(g);
    let h1 = ckHash(id + vec2<f32>(fl * 31.0, 2.0));
    let h2 = ckHash(id + vec2<f32>(7.0, fl * 17.0));
    let h3 = ckHash(id + vec2<f32>(fl * 11.0, 53.0));
    if (h3 < 0.30) { continue; }
    let r = 0.13 + 0.17 * h2;
    let d = length(fract(g) - 0.5 - (0.5 - r - 0.03) * (vec2<f32>(h1, fract(h2 * 13.7)) * 2.0 - 1.0));
    let soft = mix(0.030, 0.055, fl / 3.0);
    let disc = smoothstep(r + soft * 0.5, r - soft, d) * (0.55 + 0.75 * smoothstep(r * 0.35, r, d));
    var hue = vec3<f32>(1.0, 0.44, 0.09);
    if (h1 > 0.86) { hue = vec3<f32>(0.18, 0.75, 0.32); } else if (h1 > 0.70) { hue = vec3<f32>(1.0, 0.13, 0.07); } else if (h1 > 0.62) { hue = vec3<f32>(0.25, 0.45, 1.0); } else if (h1 < 0.25) { hue = vec3<f32>(1.0, 0.63, 0.24); }
    let tw = 0.62 + 0.38 * sin(t * (0.6 + 1.3 * h2) + h1 * 40.0);
    col += hue * disc * tw * (1.15 - 0.13 * fl) * (1.0 + 0.45 * flick);
    // A few bulbs are nearly in focus.
    col += mix(hue, vec3<f32>(1.0, 0.9, 0.7), 0.5) * exp(-d * d * 420.0) * step(0.80, h3) * tw * 1.5;
  }
  return col;
}

// Is anything in the source bright? n x n samples, moved by shift (0..1 of a step).
fn ckLit(n: i32, shift: vec2<f32>) -> bool {
  for (var i = 0; i < n * n; i++) {
    let uv = (vec2<f32>(f32(i % n), f32(i / n)) + shift) / f32(n);
    if (dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(1.0)) > 0.02) { return true; }
  }
  return false;
}

struct Eye {
  aspect: f32,
  t: f32,
  source: bool,
  flick: f32,
}

// What the chamber looks at. a = source alpha.
fn ckLook(c: vec2<f32>, e: Eye) -> vec4<f32> {
  if (!e.source) { return vec4<f32>(ckTree(c, e.t, e.flick), 1.0); }
  // Mirror-repeat, so a strong bend never drags out an edge.
  let raw = vec2<f32>(0.5 + c.x / e.aspect, 0.5 - c.y);
  let uv = 1.0 - abs(fract(raw * 0.5) * 2.0 - 1.0);
  let s = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  return vec4<f32>(ckUnAces(s.rgb), s.a);
}

// Violet (0) to red (1).
fn ckSpectral(x: f32) -> vec3<f32> {
  let a = (vec3<f32>(x) - vec3<f32>(0.82, 0.50, 0.18)) / vec3<f32>(0.24, 0.23, 0.22);
  return exp(-a * a);
}

// Fold-order shimmer: the mirror at 30 degrees swings in to part (radians) and folds the chamber again.
fn ckRefold(q: vec2<f32>, part: f32) -> vec2<f32> {
  let k = atan2(q.y, max(q.x, 1e-5)) / part;
  let b = abs(k - 2.0 * round(k * 0.5)) * part;
  return length(q) * vec2<f32>(cos(b), sin(b));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let px = 1.0 / max(dimsF.y, 1.0);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;

  let scaleP = clamp(u.zoom_params.x, 0.0, 1.0);
  let bendP = clamp(u.zoom_params.y, 0.0, 1.0);
  let dispP = clamp(u.zoom_params.z, 0.0, 1.0);
  let frostP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - CK_MAGIC) < 0.01;
  let s4 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(4, 0), 0), vec4<f32>(0.0), vec4<f32>(1024.0)), live);
  // Time since the last frame, right for long frames too; motion takes at most 0.1 s of it.
  let clock = ckKept(vec2<f32>(fract(t), 0.0)).x;
  let secs = floor(t) - 1024.0 * floor(t / 1024.0);
  let since = clock - s0.x + secs - s4.x;
  let gap = select(0.0, select(since, since + 1024.0, since < 0.0), live);
  let dt = min(gap, 0.1);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(-2.0), vec4<f32>(2.0)), live);
  let s3 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3, 0), 0), vec4<f32>(-8.0), vec4<f32>(8.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.5, 6.0), vec3<f32>(12.0, 12.0, 26.0), bands > s1.xyz)));
  let held = clamp(s2.w + (select(0.0, 1.0, down) - s2.w) * (1.0 - exp(-dt * 7.0)), 0.0, 1.0);

  // Is a picture bound? The generator stage clears the source to black, so look for light.
  // The first frame has a coarse look at every pixel. After that one state texel searches for
  // all of them, on a grid that takes 64 different places in turn, so that a small mark on
  // black is found as well. A dark moment in a video must not drop to the tree lights, so
  // the answer lingers for 2.5 s.
  var seen = min(s1.w, 1.0);
  if (!live) {
    seen = select(0.0, 1.0, ckLit(9, vec2<f32>(0.5)));
  } else if (coord.x == 1 && coord.y == 0) {
    let place = (i32(s4.y) * 37) % 64;
    let lit = ckLit(32, (vec2<f32>(f32(place % 8), f32(place / 8)) + 0.5) / 8.0);
    seen = select(max(seen - gap * 0.4, 0.0), 1.0, lit);
  }
  let hasSource = seen > 0.0;
  let upright = hasSource || s3.z > 0.5;
  let p = vec2<f32>(suv.x * aspect, select(suv.y, 1.0 - suv.y, upright));

  // genPointerUv() is the pointer with y up, which is this shader's drawing space in both modes.
  let mid = vec2<f32>(0.5 * aspect, 0.5);
  let ptr = ckKept(clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(aspect, 1.0));
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(-1.0), vec2<f32>(8.0)), live);
  var ptrV = (ptr - ptrWas) / max(dt, 0.004);
  ptrV *= min(1.0, 3.0 / max(length(ptrV), 1e-4));
  let arm = ptr - mid;
  // Moving the pointer round the middle turns the chamber like a hand on the tube.
  let torque = (arm.x * ptrV.y - arm.y * ptrV.x) / (dot(arm, arm) + 0.05) * mix(0.35, 1.0, held);
  var spin = clamp(s2.z + (0.012 + 0.014 * env.x + 0.045 * arm.x / max(aspect, 0.2) - s2.z) * (1.0 - exp(-dt * 1.3)) + torque * dt * 0.42, -0.6, 0.6);
  let turn = fract(s2.x + s2.y + spin * dt + 2.0);
  // The point of symmetry leans toward the pointer.
  let wantFocus = arm * mix(0.24, 0.62, held);
  let focus = s3.xy + (wantFocus - s3.xy) * (1.0 - exp(-dt * 2.6));

  // Chamber depth: a drag tips the tube, a held pointer keeps it tipped, and then it settles level.
  let s5 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(5, 0), 0), vec4<f32>(-1.0), vec4<f32>(1.0)), live);
  let wantTip = clamp(ptrV * mix(0.10, 0.22, held) + arm * 1.1 * held, vec2<f32>(-0.6), vec2<f32>(0.6));
  var tip = s5.xy + (wantTip - s5.xy) * (1.0 - exp(-dt * 3.5));
  tip -= sign(tip) * min(abs(tip), vec2<f32>(dt * 0.014));

  // ── The chamber.
  let harmonic = env.x * sin(t * 2.4) + 0.5 * env.y * sin(t * 4.8) + 0.33 * env.z * sin(t * 7.2);
  let apothem = mix(0.17, 0.50, scaleP) * (1.0 + 0.035 * sin(t * 0.23) + 0.030 * harmonic);
  let tube = ckRot(p - mid - focus, -turn * CK_TAU * 0.5);
  let fold = ckFold(tube, apothem);
  let q = fold.q / apothem;                                   // 0..1 along the arm
  let pxq = px / apothem;
  let dSeam = min(q.y, -dot(q, CK_N30));                       // the two inner mirrors
  let dRim = 1.0 - q.x;                                        // the outer mirror
  let swell = clamp(harmonic, -1.0, 1.0);

  // Fold-order shimmer: a click rings the mirrors, and behind its front the chamber folds again,
  // to twelve on the first beat, to eighteen on the next, fainter each time.
  var part = CK_TAU / 12.0;
  for (var i = 0u; i < min(min(u32(u.config.y), 50u), CK_CLICKS); i++) {
    let start = u.ripples[min(u32(u.config.y), 50u) - 1u - i].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.2) { continue; }
    let beat = sin(age * 4.2);
    let m = beat * beat * exp(-age * 0.62) * smoothstep(3.2, 2.4, age) * smoothstep(0.0, -0.30, length(q) - age * 1.5);
    let order = select(2.0, 3.0, i32(floor(age * 4.2 / 3.14159265)) % 2 == 1);
    part = min(part, CK_TAU / 12.0 * mix(1.0, 1.0 / order, m));
  }
  let chord = 1.0 - part / (CK_TAU / 12.0);                   // 0 at rest, 1/2 at twelve, 2/3 at eighteen
  var qf = q;
  if (chord > 0.0) { qf = ckRefold(q, part); }

  // Where each layer of the chamber is seen when the tube is tipped.
  let slide = ckRot(tip, -turn * CK_TAU * 0.5);
  let qA = qf + slide * 0.30;
  let qB = qf + slide * 0.08;
  let qC = qf - slide * 0.10;

  // ── Ice height and slope.
  let e1 = max(pxq * 1.6, 0.0050);
  let ice0 = ckIce(qA, qB, t, swell);
  let iceX = ckIce(qA + vec2<f32>(e1, 0.0), qB + vec2<f32>(e1, 0.0), t, swell);
  let iceY = ckIce(qA + vec2<f32>(0.0, e1), qB + vec2<f32>(0.0, e1), t, swell);
  let gradA = clamp(vec2<f32>(iceX.a - ice0.a, iceY.a - ice0.a) / e1 * 0.030, vec2<f32>(-1.0), vec2<f32>(1.0));
  let gradB = clamp(vec2<f32>(iceX.b - ice0.b, iceY.b - ice0.b) / e1 * 0.030, vec2<f32>(-1.0), vec2<f32>(1.0));
  let lean = turn + 0.05 * sin(t * 0.31);
  let big = ckFacet(qC, 3.0, lean);
  let small = ckFacet(qC + vec2<f32>(0.11, 0.0), 7.0, -lean * 2.0);
  let edgeBig = smoothstep(0.045, 0.012, big.edge);
  let edgeSmall = smoothstep(0.075, 0.020, small.edge);

  // ── Clicks: the click is folded with everything else, so the bloom opens in every cell.
  var bloom = 0.0;
  var bloomPush = vec2<f32>(0.0);
  var bloomLight = vec3<f32>(0.0);
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, CK_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.8) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let at = ckFold(ckRot(c - mid - focus, -turn * CK_TAU * 0.5), apothem).q / apothem;
    let d = q - at;
    let r = ckHex(d) + 0.05 * (big.id - 0.5);
    let rad = 1.15 * (1.0 - exp(-age * 1.5));
    let near = p - c;
    let w = (0.45 + 0.75 * exp(-dot(near, near) * 9.0)) * smoothstep(0.0, 0.06, age) * exp(-age * 1.35);
    let inside = smoothstep(rad + 0.02, rad - 0.05, r) * w;
    bloom += inside;
    bloomPush += (big.tilt * 0.65 + small.tilt * 0.5 + d / max(length(d), 0.05) * 0.4) * inside;
    // The front: a hexagon of split light, facet by facet.
    let x = (r - rad) / 0.17;
    let band = exp(-x * x * 5.0) * w;
    bloomLight += ckSpectral(clamp(0.5 - x * 0.75, 0.0, 1.0)) * band * (0.35 + 0.9 * small.id + 0.8 * edgeSmall);
  }

  // ── Refraction: five wavelengths, each bent by its own amount.
  let bend = big.tilt * 0.075 + small.tilt * 0.020 + gradA * 0.070 + gradB * 0.034;
  let push = (bend * mix(0.10, 1.9, bendP) + bloomPush * (0.05 + 0.13 * bendP)) * 0.62;
  let rimSplit = edgeBig * 0.55 + edgeSmall * 0.25 + smoothstep(0.05, 0.6, length(gradA)) * 0.7 + smoothstep(0.10, 0.0, dRim) * 0.5;
  let spread = dispP * (0.16 + 0.55 * rimSplit + 0.5 * min(bloom, 1.0));
  let along = push + normalize(bend + vec2<f32>(1e-4, 0.0)) * 0.010 * rimSplit;
  let eye = Eye(aspect, t, hasSource, env.x);
  let base = (qf - slide * 0.34) * apothem * mix(1.9, 1.35, scaleP);
  let view = turn * CK_TAU;
  var sum = vec3<f32>(0.0);
  var wsum = vec3<f32>(0.0);
  var srcA = 0.0;
  for (var i = 0; i < 5; i++) {
    let x = f32(i) * 0.25;
    let w = ckSpectral(x) + 0.02;
    let s = ckLook(ckRot(base + along * (1.0 + spread * (0.5 - x) * 2.0) + (0.5 - x) * spread * 0.012, view) + focus * 0.6, eye);
    sum += s.rgb * w;
    srcA += s.a * 0.2;
    wsum += w;
  }
  var col = sum / wsum;

  // Etched bevels: the ground edge of each mirror is a thin prism, so the view is seen there a
  // second time, moved toward the mirror, through a fine frosted tooth.
  var bevelGlint = vec3<f32>(0.0);
  if (env.y > 0.002) {
    let bevel = min(env.y * 1.5, 1.0);
    let inward = min(0.062, 0.16 * q.x);
    let rimW = 0.125;
    let onRim = dRim / rimW < dSeam / max(inward, 1e-4);
    let k = select(dSeam / max(inward, 1e-4), dRim / rimW, onRim);
    if (k < 1.25) {
      let run = select(q.x, q.y * 1.7, onRim);
      let toMirror = select(select(vec2<f32>(0.0, -1.0), CK_N30, -dot(q, CK_N30) < q.y), vec2<f32>(1.0, 0.0), onRim);
      let tooth = ckNoise(q * vec2<f32>(150.0, 210.0)) - 0.5;
      let ghost = ckLook(ckRot(base + toMirror * (0.075 + 0.030 * tooth) + along, view) + focus * 0.6, eye).rgb;
      let strip = smoothstep(1.0 + pxq * 14.0, 1.0 - pxq * 14.0, k) * bevel;
      col = mix(col, ghost * (0.92 + 0.35 * tooth) + vec3<f32>(0.020, 0.032, 0.052) * (0.6 + tooth), strip * 0.66);
      // The arris, where bevel meets mirror: a glint that runs along it, each colour a little behind the last.
      let arris = exp(-pow((k - 1.0) / 0.10, 2.0)) * bevel;
      let at = vec3<f32>(run) + vec3<f32>(0.00, 0.045, 0.090) - t * 0.16;
      bevelGlint = (0.07 + 1.35 * pow(0.5 + 0.5 * cos(CK_TAU * at * 1.6), vec3<f32>(14.0))) * vec3<f32>(1.0, 0.86, 1.05) * arris * (0.45 + 0.9 * dispP);
    }
  }

  // ── Light on the ice. The lamp hangs at the pointer and is seen in every mirror.
  let lamp = ckFold(ckRot(ptr - mid - focus, -turn * CK_TAU * 0.5), apothem).q / apothem;
  let toLamp = lamp - q;
  let lampNear = 0.16 / (0.16 + dot(toLamp, toLamp));
  let key = normalize(vec3<f32>(toLamp * 1.1 + vec2<f32>(0.25, 0.30), 0.62));
  let nA = normalize(vec3<f32>(-(gradA * 1.5 + big.tilt * 0.16), 1.0));
  let nB = normalize(vec3<f32>(-(gradB * 1.4 + small.tilt * 0.12), 1.0));
  let around = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let bodyA = smoothstep(0.02, 0.35, ice0.a);
  let bodyB = smoothstep(0.02, 0.40, ice0.b) * (1.0 - 0.7 * bodyA);
  let halfV = normalize(key + vec3<f32>(0.0, 0.0, 1.0));
  let specA = pow(clamp(dot(nA, halfV), 0.0, 1.0), 46.0);
  let specB = pow(clamp(dot(nB, halfV), 0.0, 1.0), 30.0);
  // The front flake stands clear of the rest, so a tipped tube shows its shadow beside it.
  let tipped = min(length(slide) * 4.0, 1.0);
  if (tipped > 0.0) {
    let above = ckIce(qA - slide * 0.16 - vec2<f32>(0.010, 0.006) * tipped, qB, t, swell).a;
    col *= 1.0 - 0.52 * tipped * smoothstep(0.03, 0.35, above) * (1.0 - bodyA);
  }
  // Ice is mostly clear: it lifts and cools what is behind it, and its slopes catch the lamp.
  let cold = vec3<f32>(0.46, 0.68, 1.0);
  let warm = vec3<f32>(1.0, 0.76, 0.46);
  let lit = mix(cold, warm, 0.55 * lampNear);
  col = mix(col, col * vec3<f32>(0.72, 0.88, 1.08) + cold * 0.036, 0.75 * bodyB);
  col = mix(col, col * vec3<f32>(0.80, 0.94, 1.10) + cold * (0.045 + 0.05 * ice0.a), 0.85 * bodyA);
  let slopeA = smoothstep(0.08, 0.7, length(gradA));
  col += lit * (specA * bodyA * 0.62 + specB * bodyB * 0.26) * (0.45 + 0.75 * lampNear);
  col += cold * slopeA * bodyA * (0.05 + 0.28 * around);
  // A flat facet flashes as a whole when it turns through the light.
  let flash = pow(clamp(dot(normalize(vec3<f32>(big.tilt * 0.55, 1.0)), halfV), 0.0, 1.0), 26.0);
  col += lit * flash * (0.012 + 0.16 * around) * (0.5 + lampNear);
  // Facet edges split white light.
  let hueAt = fract(big.id * 3.0 + q.x * 1.3 + q.y * 2.0 + lean * 4.0);
  col += ckSpectral(hueAt) * (edgeBig * 0.105 + edgeSmall * 0.026) * (0.25 + 1.3 * dispP) * (0.5 + 1.1 * around + 0.5 * lampNear);
  col += bloomLight * (0.22 + 0.60 * bendP);
  col += bevelGlint;
  // The new fold lines of a struck chamber are bright for as long as they stand.
  if (chord > 0.0) {
    let kf = atan2(q.y, max(q.x, 1e-5)) / part;
    let fromLine = abs(kf - round(kf)) * part * length(q);
    col += mix(cold, warm, smoothstep(0.50, 0.66, chord)) * min(chord * 1.7, 1.0) * exp(-fromLine * fromLine * 9000.0) * (0.10 + 0.5 * around) * smoothstep(0.05, 0.30, length(q));
  }

  // ── Harmonics running up the arms: bass once, mids twice, treble three times per arm.
  let run1 = 0.5 + 0.5 * cos(CK_TAU * (q.x * 1.0 - t * 0.55));
  let run2 = 0.5 + 0.5 * cos(CK_TAU * (q.x * 2.0 - t * 0.80));
  let run3 = 0.5 + 0.5 * cos(CK_TAU * (q.x * 3.0 - t * 1.10));
  let onArm = max(bodyA, 0.45 * bodyB);
  let pulse = env.x * pow(run1, 5.0) * vec3<f32>(1.0, 0.55, 0.22) + env.y * pow(run2, 6.0) * vec3<f32>(0.40, 0.85, 0.75) + env.z * pow(run3, 7.0) * vec3<f32>(0.55, 0.66, 1.0);
  col += pulse * onArm * 0.34;

  // ── Rime on the mirror seams: needles of frost standing on the outer mirror.
  let wob = ckNoise(vec2<f32>(q.y * 46.0, 3.0 + fold.bounces));
  let needle = pow(1.0 - abs(fract(q.y * 27.0 + dRim * 7.0) - 0.5) * 2.0, 1.4);
  let depthR = mix(0.012, 0.145, frostP) * (0.35 + 0.45 * wob + 0.55 * needle) * (1.0 + 0.10 * swell);
  let crust = smoothstep(depthR, depthR * 0.35, dRim);
  let grainy = 0.55 + 0.45 * ckNoise(q * vec2<f32>(90.0, 130.0));
  let rimeLit = cold * (0.10 + 0.34 * grainy) * (0.55 + 0.9 * around) + warm * lampNear * lampNear * 0.13 * grainy;
  col = mix(col, rimeLit + col * 0.35, crust * mix(0.55, 0.92, frostP));
  let hair = smoothstep(pxq * 1.6, 0.0, dRim) * 0.9 + smoothstep(pxq * 1.3, 0.0, dSeam) * 0.10;
  col += mix(cold, vec3<f32>(1.0), 0.4) * hair * (0.16 + 0.5 * around);

  // ── Ice glints: single crystal faces that pass through the light.
  let gg = q * 34.0;
  let gi = floor(gg);
  let gh = ckHash(gi + 5.0);
  let go = fract(gg) - 0.32 - 0.36 * vec2<f32>(ckHash(gi + 11.0), ckHash(gi + 23.0));
  let face = pow(0.5 + 0.5 * cos(t * (0.6 + 1.4 * gh) + gh * 80.0 + turn * 30.0), 20.0);
  let sh = max(1.0, pxq * 34.0 * 6.0);
  let star = exp(-dot(go, go) * 130.0 / (sh * sh)) + 0.5 * (exp(-abs(go.x) * 60.0 / sh - abs(go.y) * 9.0) + exp(-abs(go.y) * 60.0 / sh - abs(go.x) * 9.0));
  let glint = star * face * step(0.48, gh) * (0.25 + 0.75 * max(max(bodyA, crust), 0.6 * bodyB)) * (0.35 + 0.35 * env.x + 2.4 * env.z) * mix(0.6, 1.2, frostP);
  let glintCol = mix(mix(cold, vec3<f32>(1.0), 0.6), warm, step(0.86, gh)) * min(glint * 1.3, 3.0);

  // Sparkle sweep: a line of light turns round the tube. Fine crystal faces fire as it reaches
  // them, violet first and red last, and are dark again until it comes back.
  var swept = vec3<f32>(0.0);
  if (env.z > 0.002) {
    let around2 = atan2(p.y - mid.y - focus.y, p.x - mid.x - focus.x) / CK_TAU;
    let behind = fract(t * 0.21 - around2 * 2.0 + 0.16 * length(p - mid - focus));
    let lead = smoothstep(0.0, 0.015, behind) * exp(-behind * 7.5);
    let sg = q * 40.0;
    let si = floor(sg);
    let h1 = ckHash(si + 71.0);
    let so = fract(sg) - 0.5 - 0.5 * (vec2<f32>(ckHash(si + 83.0), ckHash(si + 97.0)) - 0.5);
    let sw = max(1.0, pxq * 40.0 * 5.0);
    let pin = exp(-dot(so, so) * 90.0 / (sw * sw)) + 0.45 * (exp(-abs(so.x) * 44.0 / sw - abs(so.y) * 8.0) + exp(-abs(so.y) * 44.0 / sw - abs(so.x) * 8.0));
    let fire = pow(0.5 + 0.5 * cos((behind * 9.0 - h1 * 3.0) * CK_TAU * 0.5), 6.0);
    swept = mix(ckSpectral(clamp(behind * 3.2, 0.0, 1.0)), vec3<f32>(1.0), 0.35) * pin * fire * lead * step(0.42, h1) * min(env.z * 1.4, 1.6) * 6.5;
    // The lamp itself is a soft bar of light on the ice it crosses.
    swept += cold * exp(-behind * 26.0) * smoothstep(0.0, 0.015, behind) * min(env.z, 1.0) * (0.09 + 0.55 * max(bodyA, bodyB));
  }

  // Each trip to the outer mirror loses light, red first.
  let loss = pow(vec3<f32>(0.74, 0.80, 0.88), vec3<f32>(min(fold.bounces, 6.0)));
  col *= loss;
  let spark = (glintCol + swept) * loss;

  // ── Afterglow: glints and blooms linger and are carried off by the turning tube.
  var glow = vec3<f32>(0.0);
  if (live) {
    glow = clamp(textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1)), 0).rgb, vec3<f32>(0.0), vec3<f32>(4.0));
  }
  let feedGlow = min(spark * 0.55 + (bloomLight * 0.30 + pulse * onArm * 0.12) * loss, vec3<f32>(3.0));
  glow = max(glow * exp(-dt * 3.2), feedGlow);
  col += spark + glow * 0.45;

  // ── Display.
  let away = (p - mid) / vec2<f32>(aspect, 1.0);
  col *= 1.0 - 0.55 * smoothstep(0.30, 0.95, length(away) * 1.35);
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = ckAces(hdr);
  // Ice, rime and light are solid; clear chamber glass passes the source's own alpha, thinned a little.
  let cover = clamp(max(max(crust * 0.95, bodyA * 0.75), 0.4 * bodyB) + 0.5 * min(bloom, 1.0) + min(glint, 1.0) * 0.5, 0.0, 1.0);
  let alpha = clamp(mix(srcA * 0.88, 1.0, cover), 0.0, 1.0);
  let far = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let depth = clamp(mix(select(0.15, clamp(far, 0.0, 1.0) * 0.6, hasSource), 0.62 + 0.28 * ice0.a, cover) * (1.0 - 0.06 * min(fold.bounces, 6.0)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(glow, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(clock, CK_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, seen);
    } else if (coord.x == 2) {
      let hi = floor(turn * 64.0) / 64.0;
      stored = vec4<f32>(hi, turn - hi, spin, held);
    } else if (coord.x == 3) {
      stored = vec4<f32>(focus, select(0.0, 1.0, upright), 0.0);
    } else if (coord.x == 4) {
      stored = vec4<f32>(secs, (s4.y + 1.0) % 64.0, 0.0, 0.0);
    } else if (coord.x == 5) {
      stored = vec4<f32>(tip, 0.0, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
