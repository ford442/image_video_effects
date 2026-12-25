// ═══════════════════════════════════════════════════════════════════
//  Moravian Foil Star
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, raymarched, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Ideas: the true 26-point star (a pyramid on every face of a rhombicuboctahedron: 6
//         gold, 12 crimson, 8 emerald), folded down to four planes by symmetry; every
//         face has a pressed centre crease and is brushed along its point, so the
//         highlight is a thin line that slides across the foil; the foil mirrors its
//         neighbours once; a lantern inside shines through pierced stars and the open
//         seams at the foot of each point; the star is a rigid body: strokes push it,
//         beats nudge it, and it coasts back to a slow turn
//  A packing: raw (gilt haze r, g, b 0..4, star cover 0..1) from row 1 up. Row 0 = state:
//         0 = (fract time, magic, pointer x, pointer y), 1 = (eased bass, mids, treble,
//         slow bass), 2 = attitude quaternion, coarse, 3 = its remainder, 4 = (spin
//         x, y, z in rad / s, held), 5 = (light x, light y, orbit hi, orbit lo).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const MF_TAU: f32 = 6.28318530718;
const MF_MAGIC: f32 = 0.5390625;
const MF_CORE: f32 = 0.170;           // half edge of the inner solid
const MF_LGOLD: f32 = 1.46;           // tip distances
const MF_LRED: f32 = 1.27;
const MF_LGREEN: f32 = 1.12;
const MF_CAM: f32 = 5.2;
const MF_FOC: f32 = 1.52;             // screen heights at unit depth
const MF_CLICKS: u32 = 4u;

// v with the ten mantissa bits that rgba16float feedback keeps. The clock and the pointer are rounded before they are used as
// well as stored, so a repeated frame time is no time at all and a still pointer is still.
fn mfKept(v: vec2<f32>) -> vec2<f32> {
  let r = bitcast<vec2<f32>>((bitcast<vec2<u32>>(v) + vec2<u32>(0x1000u)) & vec2<u32>(0xffffe000u));
  return select(vec2<f32>(0.0), r, abs(v) >= vec2<f32>(6.2e-5));
}

fn mfAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mfHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn mfNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = mfHash(i);
  let b = mfHash(i + vec2<f32>(1.0, 0.0));
  let c = mfHash(i + vec2<f32>(0.0, 1.0));
  let d = mfHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn mfRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

fn mfQMul(a: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
  return vec4<f32>(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}

// Rotation matrix of a unit quaternion (star space to world).
fn mfQMat(q: vec4<f32>) -> mat3x3<f32> {
  let a = q.xyz * 2.0;
  let xx = q.x * a.x;
  let yy = q.y * a.y;
  let zz = q.z * a.z;
  let xy = q.x * a.y;
  let xz = q.x * a.z;
  let yz = q.y * a.z;
  let w = q.w * a;
  return mat3x3<f32>(vec3<f32>(1.0 - yy - zz, xy + w.z, xz - w.y),
                     vec3<f32>(xy - w.z, 1.0 - xx - zz, yz + w.x),
                     vec3<f32>(xz + w.y, yz - w.x, 1.0 - xx - yy));
}

// Slopes of the three kinds of point: rise of the side per unit along the axis.
const MF_S1: f32 = MF_CORE / (MF_LGOLD - 2.41421 * MF_CORE);
const MF_S2: f32 = MF_CORE / (MF_LRED - 2.41421 * MF_CORE);
const MF_S3: f32 = 0.57735 * MF_CORE / (MF_LGREEN - 2.54820 * MF_CORE);

// Mirror a point into the wedge x >= y >= z >= 0.
fn mfWedge(p: vec3<f32>) -> vec3<f32> {
  var a = abs(p);
  if (a.x < a.y) { a = a.yxz; }
  if (a.y < a.z) { a = a.xzy; }
  if (a.x < a.y) { a = a.yxz; }
  return a;
}

// Signed distances to the gold, crimson (two sides) and emerald planes.
fn mfPlanes(a: vec3<f32>) -> vec4<f32> {
  let h2 = (a.x + a.y) * 0.70710678;
  let h3 = (a.x + a.y + a.z) * 0.57735027;
  let k2 = 1.0 / sqrt(1.0 + MF_S2 * MF_S2);
  return vec4<f32>((a.y - MF_S1 * (MF_LGOLD - a.x)) / sqrt(1.0 + MF_S1 * MF_S1),
                   (a.z - MF_S2 * (MF_LRED - h2)) * k2,
                   ((a.x - a.y) * 0.70710678 - MF_S2 * (MF_LRED - h2)) * k2,
                   ((a.x + a.y - 2.0 * a.z) * 0.40824829 - MF_S3 * (MF_LGREEN - h3)) / sqrt(1.0 + MF_S3 * MF_S3));
}

fn mfMap(p: vec3<f32>) -> f32 {
  let d = mfPlanes(mfWedge(p));
  return min(d.x, min(max(d.y, d.z), d.w));
}

struct Foil {
  n: vec3<f32>,      // face normal, star space
  tang: vec3<f32>,   // brushing direction, along the point
  kind: f32,         // 0 gold, 1 crimson, 2 emerald
  k: f32,            // 0 at the foot of the point, 1 at the tip
  u: f32,            // across the face, 0 centre crease, 1 edge
  gap: f32,          // distance to the next face, for seams
}

// Undo mfWedge for a direction.
fn mfUnfold(v: vec3<f32>, p: vec3<f32>) -> vec3<f32> {
  let a0 = abs(p);
  let s1 = a0.x < a0.y;
  let a1 = select(a0, a0.yxz, s1);
  let s2 = a1.y < a1.z;
  let a2 = select(a1, a1.xzy, s2);
  let s3 = a2.x < a2.y;
  var r = select(v, v.yxz, s3);
  r = select(r, r.xzy, s2);
  r = select(r, r.yxz, s1);
  return r * select(vec3<f32>(-1.0), vec3<f32>(1.0), p >= vec3<f32>(0.0));
}

fn mfFoil(p: vec3<f32>, crease: f32) -> Foil {
  let a = mfWedge(p);
  let d = mfPlanes(a);
  let red = max(d.y, d.z);
  let inv2 = 0.70710678;
  var n = vec3<f32>(MF_S1, 1.0, 0.0);
  var tang = vec3<f32>(1.0, -MF_S1, 0.0);
  var side = vec3<f32>(0.0, 0.0, 1.0);
  var f = Foil(n, tang, 0.0, 0.0, 0.0, min(red, d.w) - d.x);
  var foot = 2.41421 * MF_CORE;
  if (red < d.x && red < d.w) {
    let h = (a.x + a.y) * inv2;
    let e = vec3<f32>(inv2, inv2, 0.0);
    let m = vec3<f32>(inv2, -inv2, 0.0);
    let z = vec3<f32>(0.0, 0.0, 1.0);
    let onZ = d.y > d.z;
    n = select(m, z, onZ) + e * MF_S2;
    side = select(z, m, onZ);
    tang = e - select(m, z, onZ) * MF_S2;
    f.kind = 1.0;
    f.k = (h - foot) / (MF_LRED - foot);
    f.u = abs(dot(a, side)) / max(MF_S2 * (MF_LRED - h), 1e-3);
    f.gap = min(d.x, d.w) - red;
  } else if (d.w < d.x) {
    foot = 2.54820 * MF_CORE;
    let h = (a.x + a.y + a.z) * 0.57735027;
    let e = vec3<f32>(0.57735027);
    let m = vec3<f32>(0.40824829, 0.40824829, -0.81649658);
    n = m + e * MF_S3;
    side = vec3<f32>(inv2, -inv2, 0.0);
    tang = e - m * MF_S3;
    f.kind = 2.0;
    f.k = (h - foot) / (MF_LGREEN - foot);
    f.u = abs(dot(a, side)) / max(1.7320508 * MF_S3 * (MF_LGREEN - h), 1e-3);
    f.gap = min(d.x, red) - d.w;
  } else {
    f.k = (a.x - foot) / (MF_LGOLD - foot);
    f.u = a.z / max(MF_S1 * (MF_LGOLD - a.x), 1e-3);
  }
  // The centre crease is pressed in: each half of the face leans toward the middle.
  f.n = mfUnfold(normalize(normalize(n) - side * crease), p);
  f.tang = mfUnfold(normalize(tang), p);
  return f;
}

// What the foil mirrors: a dark winter night, one warm softbox, a cold strip and low embers.
fn mfNight(r: vec3<f32>, key: vec3<f32>) -> vec3<f32> {
  var c = mix(vec3<f32>(0.010, 0.014, 0.030), vec3<f32>(0.030, 0.050, 0.120), smoothstep(-0.5, 0.9, r.y));
  let k = clamp(dot(r, key), 0.0, 1.0);
  c += vec3<f32>(1.0, 0.82, 0.58) * (2.6 * smoothstep(0.86, 0.97, k) + 0.55 * k * k * k);
  let strip = smoothstep(0.16, 0.05, abs(r.x + 0.62 * key.x + 0.35)) * smoothstep(-0.5, 0.3, r.y) * smoothstep(0.3, -0.3, r.z);
  c += vec3<f32>(0.35, 0.55, 1.0) * strip * 0.85;
  c += vec3<f32>(0.85, 0.30, 0.09) * exp(-abs(r.y + 0.35) * 6.0) * 0.28;
  return c;
}

fn mfMetal(kind: f32) -> vec3<f32> {
  if (kind < 0.5) { return vec3<f32>(1.00, 0.66, 0.20); }
  if (kind < 1.5) { return vec3<f32>(0.86, 0.045, 0.060); }
  return vec3<f32>(0.035, 0.58, 0.20);
}

// Four-pointed pierced star, 1 inside.
fn mfPierce(q: vec2<f32>, r: f32, aa: f32) -> f32 {
  let a = abs(q);
  let d = max(a.x + a.y * 0.38, a.y + a.x * 0.38) - r;
  let e = min(a.x + a.y * 2.4, a.y + a.x * 2.4) - r;
  return max(smoothstep(aa, -aa, e), smoothstep(aa, -aa, d + r * 0.45));
}

fn mfLoad(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(c, vec2<i32>(0, 1), dims - 1), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let px = 1.0 / max(dimsF.y, 1.0);
  let mid = vec2<f32>(0.5 * aspect, 0.5);
  let s = (vec2<f32>(coord) + 0.5) * px - mid;              // y up, screen heights, 0 at the middle
  let t = u.config.x;
  let fit = min(1.0, aspect * 1.02);                        // keep the points inside a tall frame

  let spinP = clamp(u.zoom_params.x, 0.0, 1.0);
  let shineP = clamp(u.zoom_params.y, 0.0, 1.0);
  let lampP = clamp(u.zoom_params.z, 0.0, 1.0);
  let dustP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - MF_MAGIC) < 0.01;
  let clock = mfKept(vec2<f32>(fract(t), 0.0)).x;
  let dt = select(0.0, min(fract(clock - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.5, 7.0), vec3<f32>(14.0, 12.0, 28.0), bands > s1.xyz)));
  let slow = s1.w + (bands.x - s1.w) * (1.0 - exp(-dt * 1.4));
  let beat = clamp(bands.x - s1.w * 1.10 - 0.06, 0.0, 1.0);
  let ptr = mfKept((clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0));
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0)), live);
  var ptrV = (ptr - ptrWas) / max(dt, 0.004);
  ptrV *= min(1.0, 3.0 / max(length(ptrV), 1e-4));
  let s4 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(4, 0), 0), vec4<f32>(-9.0), vec4<f32>(9.0)), live);
  let held = clamp(s4.w + (select(0.0, 1.0, down) - s4.w) * (1.0 - exp(-dt * 7.0)), 0.0, 1.0);
  let s5 = select(vec4<f32>(ptr, 0.0, 0.0), clamp(textureLoad(dataTextureC, vec2<i32>(5, 0), 0), vec4<f32>(-4.0), vec4<f32>(4.0)), live);
  let light = s5.xy + (ptr - s5.xy) * (1.0 - exp(-dt * 5.0));

  // The star is a rigid body. The near side follows the hand.
  let axis = normalize(vec3<f32>(0.16, -1.0, 0.10));
  let rest = axis * mix(0.04, 0.95, spinP);
  var spin = rest;
  var att = normalize(vec4<f32>(0.215, -0.14, 0.09, 0.96));
  if (live) {
    let pull = vec3<f32>(ptrV.y, -ptrV.x, 0.0) * mix(2.6, 9.0, held) + vec3<f32>(ptr.y, -ptr.x, 0.0) * 3.2 * held;
    spin = s4.xyz + (rest - s4.xyz) * (1.0 - exp(-dt * mix(0.75, 0.25, held))) + pull * dt;
    spin += normalize(s4.xyz + axis * 0.02) * beat * dt * 13.0 * mix(0.4, 1.0, spinP);
    spin *= min(1.0, 6.5 / max(length(spin), 1e-4));
    let q0 = textureLoad(dataTextureC, vec2<i32>(2, 0), 0) + textureLoad(dataTextureC, vec2<i32>(3, 0), 0);
    let q1 = clamp(q0, vec4<f32>(-1.1), vec4<f32>(1.1));
    att = q1 / max(length(q1), 1e-3);
    att += 0.5 * dt * mfQMul(vec4<f32>(spin, 0.0), att);
    att = att / max(length(att), 1e-3);
  }
  let turn = mfQMat(att);
  let orbit = fract(s5.z + s5.w - spin.y * dt / MF_TAU * 0.45 + 2.0);

  // ── Click flare: light runs out along the points and bursts at the tips, nearest first.
  var wave = 0.0;                      // brightness now, before the per-tip delay
  var clickAt = array<vec4<f32>, 4>(vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0), vec4<f32>(0.0));
  var ring = 0.0;
  let nClicks = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(nClicks, MF_CLICKS); i++) {
    let ri = nClicks - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.4) { continue; }
    let c = (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    clickAt[i] = vec4<f32>(c, age, 1.0);
    wave = max(wave, exp(-age * 1.2));
    let w = (length(s - c) - age * 0.62) / (0.012 + 0.05 * age);
    ring += exp(-w * w) * exp(-age * 1.9) * smoothstep(0.0, 0.05, age);
  }

  // ── Lights.
  let aim = light / max(0.5 * max(aspect, 1.0), 0.5);
  let key = normalize(vec3<f32>(aim.x * 1.35 - 0.25, aim.y * 1.25 + 0.50, -0.95));
  let fill = normalize(vec3<f32>(-key.x * 0.8 - 0.2, 0.35, -0.55));
  let lampLit = lampP * (1.0 + 0.55 * env.x + 0.06 * sin(t * 6.1) * sin(t * 3.7) + 0.7 * wave);

  // ── Air behind the star: cold gradient, soft far snow, the lantern's glow in the mist.
  let r0 = length(s) / fit;
  let mist = 0.6 * mfNoise(s * 2.4 + vec2<f32>(t * 0.030, -t * 0.045)) + 0.4 * mfNoise(s * 5.3 + vec2<f32>(-t * 0.050, t * 0.020) + 9.0);
  var air = mix(vec3<f32>(0.0045, 0.0075, 0.0210), vec3<f32>(0.0080, 0.0170, 0.0480), smoothstep(-0.55, 0.60, s.y + 0.25 * (mist - 0.5)));
  air += vec3<f32>(0.030, 0.048, 0.090) * mist * mist * 0.42;
  for (var l = 0; l < 3; l++) {
    let fl = f32(l);
    let sc = 5.0 + 4.0 * fl;
    let g = (s + vec2<f32>(0.03 * sin(t * 0.3 + fl * 2.0 + s.y * 3.0), t * (0.020 + 0.010 * fl))) * sc + fl * 13.7;
    let id = floor(g);
    let h = mfHash(id + fl * 7.0);
    let h2 = mfHash(id + vec2<f32>(31.0, fl));
    let r = 0.05 + 0.10 * h2;
    let d = length(fract(g) - 0.25 - 0.5 * vec2<f32>(h, h2));
    air += vec3<f32>(0.10, 0.15, 0.26) * smoothstep(r + 0.05, r - 0.05, d) * step(0.45, h) * (0.20 + 0.20 * h2);
  }

  // ── March. Four rays a pixel over the star; the planes are few and flat.
  let bound = MF_LGOLD + 0.02;
  let inv = transpose(turn);
  let roW = vec3<f32>(0.0, 0.0, -MF_CAM);
  let ro = inv * roW;
  var sumCol = vec3<f32>(0.0);
  var cover = 0.0;
  var depthSum = 0.0;
  var halo = 0.0;
  let touch = r0 < bound / sqrt(MF_CAM * MF_CAM - bound * bound) * MF_FOC + 0.01;
  if (touch) {
    for (var a = 0; a < 4; a++) {
      let j = vec2<f32>(f32(a & 1) - 0.5, f32(a >> 1u) - 0.5);
      let o = mfRot(j, 0.46) * 0.62 * px;
      let rdW = normalize(vec3<f32>((s + o) / fit / MF_FOC, 1.0));
      let rd = inv * rdW;
      let b = dot(ro, rd);
      let disc = b * b - (dot(ro, ro) - bound * bound);
      if (disc <= 0.0) { continue; }
      var tt = -b - sqrt(disc);
      let far = -b + sqrt(disc);
      var hit = false;
      var g = 0.0;
      for (var i = 0; i < 56; i++) {
        let q = ro + rd * tt;
        let d = mfMap(q);
        if (d < 0.0006) { hit = true; break; }
        let l2 = dot(q, q);
        g += min(d, 0.12) * exp(-l2 * 2.6);
        tt += max(d * 0.94, 0.0012);
        if (tt > far) { break; }
      }
      halo += g * 0.25;
      if (!hit) { continue; }
      let q = ro + rd * tt;
      let f0 = mfFoil(q, 0.115);
      // Crumpled foil: small shallow dents, fixed to the paper, plus pressed fold lines.
      let dent = vec3<f32>(sin(q.y * 41.0 + 3.0 * sin(q.z * 17.0)), sin(q.z * 37.0 + 3.0 * sin(q.x * 19.0)), sin(q.x * 43.0 + 3.0 * sin(q.y * 15.0)));
      let lines = f0.k * 15.0 + f0.u * 2.2;
      let fine = smoothstep(0.012, 0.004, px / fit);
      let emboss = cos(lines * MF_TAU) * smoothstep(0.02, 0.12, f0.k) * smoothstep(1.0, 0.75, f0.k) * fine;
      let n = turn * normalize(f0.n + dent * 0.028 + f0.tang * emboss * 0.085);
      let tang = turn * f0.tang;
      let v = -rdW;
      let nv = max(dot(n, v), 0.03);
      let metal = mfMetal(f0.kind);
      let fres = metal + (vec3<f32>(1.0) - metal) * pow(1.0 - nv, 5.0);
      // Brushed foil: the highlight lies across the brushing (Ward).
      var lit = vec3<f32>(0.0);
      let bit = normalize(cross(n, tang));
      let ax = mix(0.42, 0.24, shineP);
      let ay = mix(0.24, 0.055, shineP);
      for (var k = 0; k < 2; k++) {
        let L = select(fill, key, k == 0);
        let nl = max(dot(n, L), 0.0);
        let H = normalize(L + v);
        let nh = max(dot(n, H), 1e-3);
        let hx = dot(H, bit) / ax;
        let hy = dot(H, tang) / ay;
        let ward = exp(-(hx * hx + hy * hy) / (nh * nh)) / (ax * ay * 12.566 * sqrt(max(nl * nv, 0.01))) * nl;
        lit += select(vec3<f32>(0.20, 0.32, 0.62), vec3<f32>(1.0, 0.86, 0.66), k == 0) * (min(ward, 9.0) * mix(0.70, 1.45, shineP) + nl * 0.24);
      }
      // One mirror bounce, onto a neighbouring point or out into the night.
      let refW = reflect(rdW, n);
      let ref1 = inv * refW;
      var tr = 0.02;
      var other = false;
      for (var i = 0; i < 14; i++) {
        let d = mfMap(q + f0.n * 0.004 + ref1 * tr);
        if (d < 0.002) { other = true; break; }
        tr += max(d, 0.008);
        if (tr > 1.3) { break; }
      }
      var seen = mfNight(refW, key);
      if (other) {
        let f1 = mfFoil(q + ref1 * tr, 0.1);
        let n1 = turn * f1.n;
        let c1 = mfMetal(f1.kind);
        let foot1 = clamp(1.0 - f1.k, 0.0, 1.0);
        seen = c1 * (0.05 + 0.55 * max(dot(n1, key), 0.0) + 0.45 * mfNight(reflect(refW, n1), key)) + c1 * vec3<f32>(1.0, 0.5, 0.18) * foot1 * foot1 * 0.55 * lampLit;
      }
      let depthIn = clamp(length(q) / 0.9, 0.0, 1.0);
      var c = fres * (seen * mix(0.45, 1.0, shineP) + lit) * mix(0.42, 1.0, depthIn);
      // Shimmer: small patches of foil flash on the treble.
      let cell = floor(vec2<f32>(f0.k * 11.0, f0.u * 3.0)) + vec2<f32>(f0.kind * 13.0, floor(dot(sign(q), vec3<f32>(1.0, 3.0, 9.0))));
      let hs = mfHash(cell);
      let flash = pow(0.5 + 0.5 * cos(t * (1.5 + 3.0 * hs) + hs * 60.0 + dot(n, vec3<f32>(5.0, 7.0, 3.0))), 14.0);
      c += (metal * 0.7 + 0.3) * flash * (0.05 + 1.1 * env.z) * mix(0.5, 1.2, shineP) * step(0.35, hs);
      // Lantern: glow through thin foil at the foot, open seams, pierced stars up the crease.
      let foot = clamp(1.0 - f0.k, 0.0, 1.0);
      let fire = vec3<f32>(1.0, 0.46, 0.13);
      c += metal * fire * foot * foot * foot * 0.85 * lampLit;
      let seam = exp(-max(f0.gap, 0.0) * 70.0) * smoothstep(0.42, -0.10, f0.k);
      c += vec3<f32>(1.0, 0.56, 0.20) * seam * 1.35 * lampLit;
      let row = f0.k * 6.5;
      let ri = floor(row);
      let wide = (1.0 - f0.k) * MF_CORE;
      let hole = mfPierce(vec2<f32>((fract(row) - 0.5) * (1.09 / 6.5), f0.u * wide), 0.036 * (1.0 - 0.55 * f0.k), px * 1.6 / fit) * step(0.0, f0.k) * step(ri, 4.0);
      c = mix(c, vec3<f32>(1.0, 0.68, 0.30) * (0.18 + 1.75 * lampLit) * (1.0 - 0.42 * f0.k) * (0.55 + 0.45 * nv), hole);
      // The click's light running up the point.
      for (var i = 0; i < 4; i++) {
        if (clickAt[i].w < 0.5) { continue; }
        let x = (f0.k - (clickAt[i].z * 2.3 - 0.15)) / 0.16;
        c += (metal + 0.35) * exp(-x * x) * exp(-clickAt[i].z * 0.9) * 1.7;
      }
      // Folded edges are bright hairlines.
      c += fres * smoothstep(0.90, 1.0, f0.u) * 0.13 * (0.4 + max(dot(n, key), 0.0));
      c += fres * smoothstep(0.05, 0.0, f0.u) * 0.10 * smoothstep(1.0, 0.8, f0.k);
      sumCol += min(c, vec3<f32>(6.0)) * 0.25;
      cover += 0.25;
      depthSum += clamp((MF_CAM + bound - tt) / (2.0 * bound), 0.0, 1.0) * 0.25;
    }
  }

  // Lantern glow in the mist: gathered along the ray, so points cut shadows in it.
  let fireAir = vec3<f32>(1.0, 0.47, 0.15);
  air += fireAir * (halo * 2.1 * lampLit * (0.65 + 0.7 * mist) + 0.080 * lampLit / (0.35 + r0 * r0 * 9.0) * (0.6 + 0.8 * mist));
  var col = air * (1.0 - cover) + sumCol;

  // ── Tip starlight: 26 small stars that burst when a click's light reaches them.
  var flare = vec3<f32>(0.0);
  for (var i = 0; i < 27; i++) {
    if (i == 13) { continue; }
    let v = vec3<f32>(f32(i % 3) - 1.0, f32((i / 3) % 3) - 1.0, f32(i / 9) - 1.0);
    let kind = dot(v, v) - 1.0;
    let len = select(select(MF_LGREEN, MF_LRED, kind < 1.5), MF_LGOLD, kind < 0.5);
    let w = turn * (v / sqrt(kind + 1.0) * len);
    let at = w.xy * MF_FOC / (w.z + MF_CAM) * fit;
    let open1 = smoothstep(0.55, 0.05, w.z) + 0.35 * smoothstep(0.55, 0.75, length(w.xy));
    let fi = f32(i);
    let tw = pow(0.5 + 0.5 * sin(t * (0.9 + 0.13 * fi) + fi * 2.4), 10.0);
    var amp = 0.10 + 0.16 * tw + 0.95 * env.z * tw + 0.30 * env.x * tw;
    for (var k = 0; k < 4; k++) {
      if (clickAt[k].w < 0.5) { continue; }
      let e = clickAt[k].z - 0.42 - 0.55 * length(at - clickAt[k].xy);
      amp += 2.6 * smoothstep(0.0, 0.07, e) * exp(-max(e, 0.0) * 2.4) * (0.7 + 0.3 * sin(e * 26.0 + fi));
    }
    amp *= min(open1, 1.0);
    if (amp < 0.004) { continue; }
    let l = length(s - at);
    let size = (0.0085 + 0.0055 * min(amp, 3.0)) * fit;
    if (l > size * 14.0) { continue; }
    let d = mfRot(s - at, 0.12 * sin(t * 0.4 + fi));
    let a = abs(d);
    let core = exp(-l * l / (size * size * 0.10));
    let rays = exp(-a.x * 6.5 / size) * exp(-a.y * 0.62 / size) + exp(-a.y * 6.5 / size) * exp(-a.x * 0.62 / size);
    let dg = abs(mfRot(d, 0.785398));
    let rays2 = exp(-dg.x * 9.0 / size) * exp(-dg.y * 1.3 / size) + exp(-dg.y * 9.0 / size) * exp(-dg.x * 1.3 / size);
    let glow1 = exp(-l / (size * 2.6)) * 0.12;
    flare += mix(vec3<f32>(1.0, 0.92, 0.78), mfMetal(kind), 0.22) * (core * 1.5 + rays * 0.8 + rays2 * 0.3 + glow1) * amp;
  }
  let ringLit = vec3<f32>(1.0, 0.80, 0.50) * ring * 0.16;

  // ── Gilt dust: flecks that orbit with the star, turning in and out of the light.
  var dust = vec3<f32>(0.0);
  for (var l = 0; l < 4; l++) {
    let fl = f32(l);
    let sc = 7.0 + 4.6 * fl;
    let d0 = mfRot(s, 0.4 * fl);
    let drift = vec2<f32>(0.05 * sin(t * 0.17 + fl) + 0.025 * sin(t * 0.61 + s.y * 5.0 + fl), t * (0.012 + 0.006 * fl) + 0.018 * sin(t * 0.43 + s.x * 4.0 + fl * 1.7));
    let sweep = vec2<f32>(sin(orbit * MF_TAU + fl), 0.25 * cos(orbit * MF_TAU + fl)) * 0.10 * (1.0 + 0.5 * fl);
    let g = (d0 + drift + sweep) * sc + fl * 21.0;
    let id = floor(g);
    let h = mfHash(id + fl * 3.0);
    let h2 = mfHash(id + vec2<f32>(17.0, fl));
    let h3 = mfHash(id + vec2<f32>(fl, 43.0));
    if (h3 > mix(0.06, 0.92, dustP)) { continue; }
    let d = fract(g) - 0.25 - 0.5 * vec2<f32>(h, h2);
    let near1 = 0.022 + 0.034 * h2 * h2;
    let dd = mfRot(d, t * (0.4 + h) + h * 9.0) * vec2<f32>(1.0, 1.0 + 1.6 * h);
    let soft = max(near1, px * sc * 0.9);
    let fleck = exp(-dot(dd, dd) / (soft * soft)) * (near1 * near1) / (soft * soft);
    let face = pow(0.5 + 0.5 * sin(t * (0.8 + 2.4 * h2) + h * 50.0), 6.0);
    let lampOn = lampLit * 0.75 / (0.30 + r0 * r0 * 7.0) + 0.24 + 0.30 * max(dot(normalize(vec3<f32>(s * 2.0, -0.6)), key), 0.0);
    dust += mix(vec3<f32>(1.0, 0.58, 0.16), vec3<f32>(1.0, 0.85, 0.52), face) * fleck * (0.24 + 2.8 * face * (1.0 + 0.9 * env.z)) * lampOn;
  }
  dust *= mix(0.45, 1.35, dustP) * (1.0 - 0.75 * cover) * (1.0 + 3.0 * ring);

  // ── Gilt haze: dust and flares leave a trail that the turning star stirs.
  var haze = vec3<f32>(0.0);
  if (live) {
    let swirl = vec2<f32>(-s.y, s.x) * spin.z * 0.4 + vec2<f32>(-spin.y, spin.x) * 0.075 * exp(-r0 * r0 * 4.0) + vec2<f32>(0.0, 0.012);
    let at = vec2<f32>(coord) - clamp(swirl, vec2<f32>(-1.5), vec2<f32>(1.5)) * dt * dimsF.y;
    let ib = vec2<i32>(floor(at));
    let fb = fract(at);
    haze = mix(mix(mfLoad(ib, dimsI).rgb, mfLoad(ib + vec2<i32>(1, 0), dimsI).rgb, fb.x),
               mix(mfLoad(ib + vec2<i32>(0, 1), dimsI).rgb, mfLoad(ib + vec2<i32>(1, 1), dimsI).rgb, fb.x), fb.y);
    haze = clamp(haze, vec3<f32>(0.0), vec3<f32>(4.0));
  }
  haze = max(haze * exp(-dt * 2.1), min(dust * 0.42 + flare * 0.34, vec3<f32>(4.0)));

  col += dust + flare + ringLit + haze * 0.34 * (1.0 - 0.55 * cover);
  col *= 1.0 - 0.42 * smoothstep(0.35, 1.05, length(s / vec2<f32>(max(aspect, 0.5), 1.0)) * 1.5);

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = mfAces(hdr * 0.80);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Foil is solid, light and dust as strong as they are bright, winter air mostly clear.
  let alpha = clamp(max(cover, 0.42 + 1.1 * lum), 0.0, 1.0);
  let depth = clamp(select(0.06, depthSum / max(cover, 0.01), cover > 0.01) * mix(0.25, 1.0, cover), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(haze, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    let hiQ = floor(att * 64.0) / 64.0;
    if (coord.x == 0) {
      stored = vec4<f32>(clock, MF_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, slow);
    } else if (coord.x == 2) {
      stored = hiQ;
    } else if (coord.x == 3) {
      stored = att - hiQ;
    } else if (coord.x == 4) {
      stored = vec4<f32>(spin, held);
    } else if (coord.x == 5) {
      let hi = floor(orbit * 64.0) / 64.0;
      stored = vec4<f32>(light, hi, orbit - hi);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
