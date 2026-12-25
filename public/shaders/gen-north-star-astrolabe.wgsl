// ═══════════════════════════════════════════════════════════════════
//  North Star Astrolabe
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): sapphire bearings (treble, held: a frost-rimmed jewel sits where
//         neighbouring rings cross and splits the star into diffraction halos, blue
//         innermost); solstice stardust (bass, held, flash: dust shed by the bearings,
//         the beam's tip and the flash drifts round the pole in A.b, as star trails do);
//         gimbal parallax glint (moving or held pointer: each ring returns one lamp from
//         the points where its rim lies square to the half vector, so the glints slide
//         at different rates); degree-tick harmonics (2, 5 and 12 crests, one per band,
//         run round the engraved scales and light the ticks).
//  Ideas: a real astrolabe (the frost-glass plate carries the altitude and azimuth
//         circles of a 47 degree north sky in stereographic projection, the brass
//         rete the matching ecliptic ring and star pointers, so Polaris is the
//         pivot); two solid gimbal rings that tumble around it; long starlight
//         shafts that the turning brass really blocks (marched through last
//         frame's coverage); the solstice alignment (a click pulls every ring
//         into one plane, and the flash fires as they meet); chromatic flare arcs
//         on the lens axis.
//  A packing: raw state, never tone-mapped. Rows 1 and up: r = shaft light 0..1,
//             g = beam afterglow 0..1, b = stardust 0..1, a = brass and glass coverage 0..1.
//             Row 0 holds state texels (all values survive rgba16float):
//             (0) = (time fraction, magic, tilt x, tilt y);
//             (1) = (tilt velocity x, y, held ease, treble envelope);
//             (2) = (ring A turn, coarse and fine, ring B turn, coarse and fine);
//             (3) = (dial turn, coarse and fine, sky turn, coarse and fine);
//             (4) = (bass, mids, treble envelopes, 0).
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Starlight    length and strength of the rays, the beam and the flare
//    p2 Cadence      how fast the rings and the dial turn
//    p3 Frost Glass  frosting of the plate and rime on the brass
//    p4 Gimbal Tilt  how far the pointer tips the instrument
//  Pointer: tips the gimbal and aims the beam and the rule; hold for a tighter,
//  brighter beam. Click: solstice alignment flash.
//  Audio: bass and mids drive the ring cadence (integrated in A, so it never
//  jumps), treble shimmers the rays and wakes the bearings; every band runs its own
//  harmonic round the degree scales, and bass sheds stardust.
//
//  Space: p = centred storage uv in frame heights. Storage row 0 is the bottom of
//  the screen, so p.y points up. Pointer and clicks come from _gen_pointer.wgsl.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const NS_TAU: f32 = 6.2831853;
const NS_PI: f32 = 3.14159265;
const NS_MAGIC: f32 = 11.25;
const NS_CAM: f32 = 2.4;
const NS_CLICKS: u32 = 4u;
const NS_SHAFT_STEPS: i32 = 14;
// Astrolabe plate: equator radius, and the two tropics that follow from it.
const NS_EQ: f32 = 0.172;
const NS_CAPRICORN: f32 = 0.262;
const NS_CANCER: f32 = 0.113;
// The rete's star pointers: (root on the nearest brass circle, star). Stars by golden angle.
const NS_POINTERS: array<vec4<f32>, 9> = array<vec4<f32>, 9>(
  vec4<f32>(0.1826, 0.0319, 0.0956, 0.0522),
  vec4<f32>(-0.1790, 0.0186, -0.1334, 0.0329),
  vec4<f32>(0.0732, -0.0981, 0.0870, -0.1306),
  vec4<f32>(0.0498, 0.2553, 0.0265, 0.1708),
  vec4<f32>(-0.1137, -0.0746, -0.1457, -0.1167),
  vec4<f32>(0.1715, -0.0013, 0.1985, -0.0132),
  vec4<f32>(-0.1654, 0.1628, -0.1452, 0.1520),
  vec4<f32>(0.0055, -0.2619, 0.0046, -0.2206),
  vec4<f32>(0.1573, 0.1765, 0.1520, 0.1731),
);
const NS_DRIFT: f32 = 0.09;   // stardust, radians per second about the pole
const NS_BRASS: vec3<f32> = vec3<f32>(0.86, 0.47, 0.13);
const NS_ICE: vec3<f32> = vec3<f32>(0.55, 0.78, 1.0);
const NS_STAR: vec3<f32> = vec3<f32>(0.86, 0.93, 1.0);

struct NsFrame {
  u: vec3<f32>,
  v: vec3<f32>,
  n: vec3<f32>,
};

struct NsHit {
  t: f32,
  nrm: vec3<f32>,
  loc: vec3<f32>,   // position in the ring's own frame
  flat: f32,        // 1 on the flat faces, 0 on the inner and outer walls
};

struct NsScene {
  col: vec3<f32>,
  cover: f32,
  depth: f32,
};

// Everything the two sub-samples share.
struct NsRig {
  disc: NsFrame,
  ringA: NsFrame,
  ringB: NsFrame,
  dial: f32,
  rule: vec2<f32>,
  star: f32,
  frost: f32,
  px: f32,
  pulse: vec3<f32>,   // bass, mids, treble envelopes
  time: f32,
};

fn nsAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn nsHash(p: vec2<f32>) -> f32 {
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

fn nsNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = nsHash(i);
  let b = nsHash(i + vec2<f32>(1.0, 0.0));
  let c = nsHash(i + vec2<f32>(0.0, 1.0));
  let d = nsHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn nsFbm(p: vec2<f32>) -> f32 {
  return 0.55 * nsNoise(p) + 0.3 * nsNoise(p * 2.03 + vec2<f32>(3.1, 1.7)) + 0.15 * nsNoise(p * 4.07 + vec2<f32>(7.3, 5.9));
}

fn nsRot(p: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(p.x * c - p.y * s, p.x * s + p.y * c);
}

// A turn in 0..1 as (coarse, fine), both exact enough in rgba16float.
fn nsPack(turn: f32) -> vec2<f32> {
  let x = fract(turn);
  let c = floor(x * 64.0) / 64.0;
  return vec2<f32>(c, (x - c) * 64.0);
}

fn nsUnpack(v: vec2<f32>) -> f32 {
  return v.x + v.y / 64.0;
}

fn nsState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

// Last frame's stardust at a point in texels, bilinear by hand. Row 0 is state.
fn nsDust(at: vec2<f32>, dims: vec2<i32>) -> f32 {
  let g = at - 0.5;
  let b = floor(g);
  let f = g - b;
  let i = vec2<i32>(b);
  let lo = vec2<i32>(0, 1);
  let hi = dims - 1;
  let d00 = textureLoad(dataTextureC, clamp(i, lo, hi), 0).b;
  let d10 = textureLoad(dataTextureC, clamp(i + vec2<i32>(1, 0), lo, hi), 0).b;
  let d01 = textureLoad(dataTextureC, clamp(i + vec2<i32>(0, 1), lo, hi), 0).b;
  let d11 = textureLoad(dataTextureC, clamp(i + vec2<i32>(1, 1), lo, hi), 0).b;
  return clamp(mix(mix(d00, d10, f.x), mix(d01, d11, f.x), f.y), 0.0, 1.0);
}

// Where a point of the instrument lands on the picture plane.
fn nsProject(q: vec3<f32>) -> vec2<f32> {
  return q.xy * NS_CAM / (NS_CAM - q.z);
}

// Degree-tick harmonics: whole crests per turn, so the wave closes on itself.
fn nsHarmonics(turn: f32, pulse: vec3<f32>, t: f32) -> f32 {
  let phase = turn * vec3<f32>(2.0, 5.0, 12.0) - t * vec3<f32>(0.6, -0.8, 1.1);
  let crest = 0.5 + 0.5 * cos(phase * NS_TAU);
  let c2 = crest * crest;
  return dot(c2 * c2 * c2, pulse * vec3<f32>(1.0, 0.8, 0.8));
}

fn nsSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return vec2<f32>(length(pa - ba * h), h);
}

// Anti-aliased line of half-width w around distance d.
fn nsLine(d: f32, w: f32, px: f32) -> f32 {
  return 1.0 - smoothstep(max(w - 0.6 * px, 0.0), w + 0.8 * px, abs(d));
}

// `count` radial ticks around the circle; they fade out before they get too fine to draw.
fn nsTicks(turn: f32, r: f32, count: f32, w: f32, px: f32) -> f32 {
  let cell = NS_TAU * r / count;
  let d = abs(fract(turn * count + 0.5) - 0.5) * cell;
  return nsLine(d, w, px) * smoothstep(2.0, 4.0, cell / px);
}

fn nsBand(r: f32, a: f32, b: f32, px: f32) -> f32 {
  return smoothstep(a - 0.5 * px, a + 0.5 * px, r) * (1.0 - smoothstep(b - 0.5 * px, b + 0.5 * px, r));
}

// One engraved sign in a unit cell: three hashed strokes and a small ring.
fn nsSign(c: vec2<f32>, id: f32, px: f32) -> f32 {
  var d = abs(length(c - vec2<f32>(0.0, 0.36 * (nsHash(vec2<f32>(id, 9.1)) - 0.5))) - 0.2 - 0.14 * nsHash(vec2<f32>(id, 4.7)));
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let a = floor(vec2<f32>(nsHash(vec2<f32>(id, fk)), nsHash(vec2<f32>(fk + 5.0, id))) * 3.0) - 1.0;
    let b = floor(vec2<f32>(nsHash(vec2<f32>(id + 0.5, fk)), nsHash(vec2<f32>(fk + 8.0, id + 0.5))) * 3.0) - 1.0;
    d = min(d, nsSeg(c, a * 0.62, b * 0.62).x);
  }
  return nsLine(d, 0.09, px);
}

// Engraving depth 0..1 on a flat ring face between r0 and r1, or on a wall (z across it).
fn nsEngrave(turn: f32, across: f32, r: f32, width: f32, px: f32) -> f32 {
  // across: 0 at the inner edge, 1 at the outer edge.
  var e = nsTicks(turn, r, 360.0, 0.0005, px) * step(0.82, across) * step(across, 0.95);
  e = max(e, nsTicks(turn, r, 72.0, 0.0008, px) * step(0.72, across) * step(across, 0.95));
  e = max(e, nsTicks(turn, r, 24.0, 0.0012, px) * step(0.62, across) * step(across, 0.95));
  let pa = px / width;
  e = max(e, nsLine(across - 0.95, 0.012, pa));
  e = max(e, nsLine(across - 0.62, 0.012, pa));
  e = max(e, nsLine(across - 0.08, 0.02, pa));
  // Twenty-four signs between the two scribed circles.
  let g = turn * 24.0;
  let cell = NS_TAU * r / 24.0;
  let c = vec2<f32>((fract(g) - 0.5) * cell, (across - 0.35) * width) / (0.2 * width);
  if (abs(c.x) < 1.1 && abs(c.y) < 1.1) {
    e = max(e, nsSign(c, floor(g), px / (0.2 * width)));
  }
  return e;
}

fn nsFrame(nIn: vec3<f32>) -> NsFrame {
  let n = normalize(nIn);
  let u3 = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), n));
  return NsFrame(u3, cross(n, u3), n);
}

fn nsLocal(f: NsFrame, q: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(dot(q, f.u), dot(q, f.v), dot(q, f.n));
}

// Nearest hit on a solid ring of rectangular section.
fn nsRing(ro: vec3<f32>, rd: vec3<f32>, f: NsFrame, r0: f32, r1: f32, h: f32) -> NsHit {
  let o = nsLocal(f, ro);
  let d = nsLocal(f, rd);
  var best = NsHit(1e6, vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(0.0), 1.0);
  let dz = select(d.z, 1e-5, abs(d.z) < 1e-5);
  // The flat face that looks at the camera.
  let s = -sign(dz);
  let tp = (s * h - o.z) / dz;
  let lp = o + d * tp;
  let rp = length(lp.xy);
  if (tp > 0.0 && rp > r0 && rp < r1) {
    best = NsHit(tp, f.n * s, lp, 1.0);
  }
  let a = max(dot(d.xy, d.xy), 1e-7);
  let b = dot(o.xy, d.xy);
  // Outer wall seen from outside (near root), inner wall seen from inside (far root).
  let co = dot(o.xy, o.xy) - r1 * r1;
  let ci = dot(o.xy, o.xy) - r0 * r0;
  let qo = b * b - a * co;
  if (qo > 0.0) {
    let t = (-b - sqrt(qo)) / a;
    let l = o + d * t;
    if (t > 0.0 && t < best.t && abs(l.z) < h) {
      best = NsHit(t, (f.u * l.x + f.v * l.y) / r1, l, 0.0);
    }
  }
  let qi = b * b - a * ci;
  if (qi > 0.0) {
    let t = (-b + sqrt(qi)) / a;
    let l = o + d * t;
    if (t > 0.0 && t < best.t && abs(l.z) < h) {
      best = NsHit(t, -(f.u * l.x + f.v * l.y) / r0, l, 0.0);
    }
  }
  return best;
}

// The winter night the brass mirrors: blue zenith, snow light below, two warm windows.
fn nsEnv(r: vec3<f32>) -> vec3<f32> {
  var c = mix(vec3<f32>(0.05, 0.08, 0.17), vec3<f32>(0.10, 0.17, 0.36), smoothstep(-0.2, 0.9, r.y));
  c += vec3<f32>(0.16, 0.2, 0.3) * smoothstep(-0.1, -0.8, r.y);
  c += vec3<f32>(1.0, 0.55, 0.2) * 1.5 * smoothstep(0.86, 0.97, dot(r, normalize(vec3<f32>(-0.75, 0.25, 0.6))));
  c += vec3<f32>(0.75, 0.88, 1.0) * 1.7 * smoothstep(0.82, 0.98, dot(r, normalize(vec3<f32>(0.45, 0.8, 0.45))));
  c += vec3<f32>(1.0, 0.45, 0.16) * 0.6 * smoothstep(0.75, 0.98, dot(r, normalize(vec3<f32>(0.8, -0.45, 0.4))));
  return c;
}

// Brass at q: turned metal, lit by the night, by the star at the origin and by engraving relief.
fn nsBrass(q: vec3<f32>, nIn: vec3<f32>, rd: vec3<f32>, tangent: vec3<f32>, engr: f32, slope: f32, rime: f32, star: f32) -> vec3<f32> {
  let n = normalize(nIn + tangent * slope);
  let v = -rd;
  let ndv = max(dot(n, v), 0.0);
  let refl = reflect(rd, n);
  let fres = NS_BRASS + (vec3<f32>(1.0) - NS_BRASS) * pow(1.0 - ndv, 5.0);
  var c = nsEnv(refl) * fres * 0.62;
  // Lathe marks spread every highlight along the circle.
  let key = normalize(vec3<f32>(0.45, 0.8, 0.45));
  let warm = normalize(vec3<f32>(-0.75, 0.25, 0.6));
  let hk = normalize(key + v);
  let hw = normalize(warm + v);
  let tk = dot(tangent, hk);
  let tw = dot(tangent, hw);
  c += NS_BRASS * vec3<f32>(0.8, 0.9, 1.1) * pow(max(1.0 - tk * tk, 0.0), 90.0) * max(dot(n, key), 0.0) * 0.6;
  c += NS_BRASS * vec3<f32>(1.2, 0.75, 0.4) * pow(max(1.0 - tw * tw, 0.0), 70.0) * max(dot(n, warm), 0.0) * 0.5;
  // Starlight from the pivot.
  let toStar = -q;
  let d2 = dot(toStar, toStar);
  let ls = toStar / sqrt(max(d2, 1e-6));
  let wrap = clamp(dot(n, ls) * 0.8 + 0.2, 0.0, 1.0);
  c += NS_BRASS * NS_STAR * wrap * star * 0.06 / (0.03 + d2);
  // Patina in the cuts, rime on the high ground.
  c *= 1.0 - 0.82 * engr;
  let snow = vec3<f32>(0.42, 0.54, 0.72) * (0.35 + 0.65 * max(n.y, 0.0)) + NS_STAR * wrap * star * 0.03 / (0.05 + d2);
  return mix(c, snow, rime * (1.0 - 0.6 * engr));
}

fn nsRime(q: vec2<f32>, edge: f32, frost: f32) -> f32 {
  let n = 0.65 * nsNoise(q * 26.0) + 0.35 * nsNoise(q * 71.0);
  return clamp(smoothstep(0.95 - 0.5 * frost, 1.25 - 0.5 * frost, n + 0.55 * edge) * frost * 1.1, 0.0, 0.85);
}

// The engraved sky plate: stereographic altitude and azimuth circles for 47 degrees north.
fn nsPlate(l: vec2<f32>, px: f32) -> vec2<f32> {
  let sphi = 0.7314;
  let cphi = 0.682;
  let r = length(l);
  var line = max(nsLine(r - NS_EQ, 0.0007, px), nsLine(r - NS_CANCER, 0.0007, px));
  // Horizon first: inside it is the visible sky.
  let hc = vec2<f32>(0.0, NS_EQ * cphi / sphi);
  let hr = NS_EQ / sphi;
  let hd = length(l - hc) - hr;
  let above = 1.0 - smoothstep(-px, px, hd);
  line = max(line, nsLine(hd, 0.0011, px));
  if (above > 0.0) {
    for (var k = 1; k < 9; k++) {
      let a = f32(k) * 0.1745329;
      let q = NS_EQ / (sphi + sin(a));
      line = max(line, above * 0.75 * nsLine(length(l - vec2<f32>(0.0, q * cphi)) - q * cos(a), 0.0005, px));
    }
    // Azimuth arcs all pass through the zenith and the nadir.
    let half = NS_EQ / cphi;
    let yc = -NS_EQ * sphi / cphi;
    for (var k = 1; k < 6; k++) {
      let a = f32(k) * NS_PI / 6.0;
      let c = vec2<f32>(half * cos(a) / sin(a), yc);
      line = max(line, above * 0.55 * nsLine(length(l - c) - half / sin(a), 0.0005, px));
    }
    line = max(line, above * 0.55 * nsLine(l.x, 0.0005, px));
  }
  return vec2<f32>(line, above);
}

// The rete: signed distance to the pierced brass star map, and jewel glow in y.
fn nsRete(l: vec2<f32>, px: f32) -> vec2<f32> {
  let r = length(l);
  let ec = vec2<f32>(0.0, 0.0745);
  let er = 0.1875;
  let re = length(l - ec);
  var d = abs(re - er) - 0.0085;
  d = min(d, abs(r - NS_CAPRICORN) - 0.0035);
  d = min(d, abs(r - 0.026) - 0.006);
  // Cross bar with a counter-changed step, and the meridian strut.
  let bar = abs(l.y - 0.004 * sign(l.x)) - 0.0032;
  d = min(d, max(bar, max(0.024 - r, r - NS_CAPRICORN)));
  d = min(d, max(abs(l.x) - 0.0028, max(l.y + 0.024, -l.y - NS_CAPRICORN)));
  var jewel = 0.0;
  for (var k = 0; k < 9; k++) {
    let pt = NS_POINTERS[k];
    let root = pt.xy;
    let star = pt.zw;
    // A flame-shaped pointer: a tapering tongue with a sideways curl.
    let axis = star - root;
    let rel = l - root;
    let h = clamp(dot(rel, axis) / dot(axis, axis), 0.0, 1.0);
    let bow = vec2<f32>(-axis.y, axis.x) * h * (1.0 - h) * (f32(k & 1) * 1.2 - 0.6);
    d = min(d, length(rel - axis * h - bow) - mix(0.0055, 0.0008, h));
    let js = l - star;
    jewel += exp(-dot(js, js) / 0.000016);
  }
  return vec2<f32>(d, min(jewel, 1.0));
}

fn nsShadeRing(hit: NsHit, f: NsFrame, q: vec3<f32>, rd: vec3<f32>, dim: vec4<f32>, rig: NsRig) -> vec3<f32> {
  let r0 = dim.x;
  let r1 = dim.y;
  let h = dim.z;
  let r = length(hit.loc.xy);
  let radial = (f.u * hit.loc.x + f.v * hit.loc.y) / max(r, 1e-4);
  let tangent = cross(f.n, radial);
  let turn = atan2(hit.loc.y, hit.loc.x) / NS_TAU + dim.w;
  // The view foreshortens the scale: widen the pixel footprint to match.
  let foot = rig.px / max(abs(dot(hit.nrm, rd)), 0.15);
  var across = (r - r0) / (r1 - r0);
  var width = r1 - r0;
  if (hit.flat < 0.5) {
    across = hit.loc.z / (2.0 * h) + 0.5;
    width = 2.0 * h;
  }
  let e = nsEngrave(turn, across, r, width, foot);
  let e2 = nsEngrave(turn + 0.0009 / (NS_TAU * r), across, r, width, foot);
  let edge = smoothstep(0.12, 0.0, min(across, 1.0 - across));
  let lathe = (nsHash(vec2<f32>(floor(across * 60.0), hit.flat)) - 0.5) * 0.06;
  let rime = nsRime(hit.loc.xy * 1.7 + vec2<f32>(hit.loc.z * 3.0, 0.0), edge, rig.frost);
  var c = nsBrass(q, hit.nrm + radial * lathe, rd, tangent, e, (e2 - e) * 0.9, rime, rig.star);
  // ── Idea 4: the bands run round the scale as harmonics and light the ticks they pass.
  if (rig.pulse.x + rig.pulse.y + rig.pulse.z > 0.0) {
    let zone = step(0.62, across) * step(across, 0.95);
    let ticks = max(nsTicks(turn, r, 72.0, 0.0011, foot), nsTicks(turn, r, 24.0, 0.0017, foot)) * zone;
    let crest = min(nsHarmonics(turn, rig.pulse, rig.time), 2.0);
    c += crest * (vec3<f32>(1.0, 0.72, 0.32) * ticks * 1.5 + vec3<f32>(0.9, 0.42, 0.1) * zone * 0.16) * (1.0 - 0.5 * rime);
  }
  return c;
}

// The instrument along one ray.
fn nsInstrument(p: vec2<f32>, rig: NsRig) -> NsScene {
  let ro = vec3<f32>(0.0, 0.0, NS_CAM);
  let rd = normalize(vec3<f32>(p, -NS_CAM));
  var out = NsScene(vec3<f32>(0.0), 0.0, 0.0);
  if (dot(p, p) > 0.25) {
    return out;
  }
  // Solid brass: two tumbling gimbals and the limb of the astrolabe.
  let ha = nsRing(ro, rd, rig.ringA, 0.402, 0.44, 0.011);
  let hb = nsRing(ro, rd, rig.ringB, 0.348, 0.384, 0.01);
  let hl = nsRing(ro, rd, rig.disc, 0.27, 0.325, 0.013);
  let tSolid = min(ha.t, min(hb.t, hl.t));
  if (tSolid < 1e5) {
    // Pick the ring first and shade once: (inner radius, outer radius, half height, spin).
    var hit = ha;
    var frame = rig.ringA;
    var dim = vec4<f32>(0.402, 0.44, 0.011, rig.dial * 2.0);
    if (hl.t <= tSolid) {
      hit = hl;
      frame = rig.disc;
      dim = vec4<f32>(0.27, 0.325, 0.013, 0.0);
    } else if (hb.t <= tSolid) {
      hit = hb;
      frame = rig.ringB;
      dim = vec4<f32>(0.348, 0.384, 0.01, -rig.dial);
    }
    out = NsScene(nsShadeRing(hit, frame, ro + rd * tSolid, rd, dim, rig), 1.0, tSolid);
  }

  // The disc inside the limb: frost-glass plate, then rete, then rule.
  let dn = dot(rd, rig.disc.n);
  let tg = (-0.006 - dot(ro, rig.disc.n)) / dn;
  if (tg < tSolid) {
    let q = ro + rd * tg;
    let l = nsLocal(rig.disc, q).xy;
    if (dot(l, l) < 0.0745) {
      let pl = nsPlate(l, rig.px);
      let r2 = dot(l, l);
      let mist = nsFbm(l * 34.0) * 0.6 + 0.4 * nsFbm(l * 9.0 + vec2<f32>(4.0, 7.0));
      let body = (0.06 + 0.42 * rig.frost * mist) * (0.55 + 0.45 * pl.y);
      let lit = rig.star * 0.02 / (0.012 + r2);
      let sheen = pow(max(dot(reflect(rd, rig.disc.n), normalize(vec3<f32>(0.45, 0.8, 0.45))), 0.0), 24.0);
      var g = mix(vec3<f32>(0.05, 0.1, 0.22), vec3<f32>(0.16, 0.27, 0.46), pl.y) * (0.5 + lit) * (0.5 + 0.9 * mist * rig.frost + 0.3);
      g += NS_ICE * sheen * 0.35;
      g += NS_ICE * pl.x * (0.16 + 0.5 * lit);
      let a = clamp(body + 0.3 + pl.x * 0.6, 0.0, 0.95);
      // Whatever solid lies behind shows through the glass, blurred to a tint.
      out.col = mix(out.col, g, a);
      out.cover = max(out.cover * 0.55, a * 0.55);
      out.depth = tg;
    }
  }
  let tr = (0.004 - dot(ro, rig.disc.n)) / dn;
  if (tr < tSolid) {
    let q = ro + rd * tr;
    let l0 = nsLocal(rig.disc, q).xy;
    if (dot(l0, l0) < 0.0745) {
      let l = nsRot(l0, rig.dial * NS_TAU);
      let rt = nsRete(l, rig.px);
      let m = 1.0 - smoothstep(-0.6 * rig.px, 0.6 * rig.px, rt.x);
      // A soft contact shadow of the rete on the glass.
      out.col *= 1.0 - 0.45 * (1.0 - smoothstep(-0.002, 0.006, rt.x)) * (1.0 - m);
      if (m > 0.0) {
        let radial = normalize(rig.disc.u * l0.x + rig.disc.v * l0.y + vec3<f32>(1e-5, 0.0, 0.0));
        let tangent = cross(rig.disc.n, radial);
        let bevel = smoothstep(-0.0028, 0.0, rt.x);
        let c = nsBrass(q, rig.disc.n + radial * bevel * 0.45, rd, tangent, 0.0, 0.0, nsRime(l * 2.0, bevel, rig.frost * 0.8), rig.star);
        out.col = mix(out.col, c, m);
        out.cover = mix(out.cover, 1.0, m);
        out.depth = tr;
      }
      out.col += vec3<f32>(0.45, 0.75, 1.0) * rt.y * (0.5 + 1.1 * rig.star);
    }
  }
  let tu = (0.014 - dot(ro, rig.disc.n)) / dn;
  if (tu < tSolid) {
    let q = ro + rd * tu;
    let l0 = nsLocal(rig.disc, q).xy;
    let along = dot(l0, rig.rule);
    let side = l0.x * rig.rule.y - l0.y * rig.rule.x;
    // A rule with a fine arrow tip on the beam side and a short counterweight.
    let half = select(mix(0.007, 0.003, clamp(-along / 0.15, 0.0, 1.0)) + 0.008 * exp(-pow((along + 0.14) / 0.014, 2.0)),
                      mix(0.0075, 0.0004, smoothstep(0.02, 0.3, along)) + 0.007 * exp(-pow((along - 0.235) / 0.012, 2.0)), along > 0.0);
    let d = max(abs(side) - half, max(along - 0.3, -along - 0.17));
    let m = 1.0 - smoothstep(-0.6 * rig.px, 0.6 * rig.px, d);
    if (m > 0.0) {
      let across = rig.disc.u * rig.rule.y - rig.disc.v * rig.rule.x;
      let ax = rig.disc.u * rig.rule.x + rig.disc.v * rig.rule.y;
      let c = nsBrass(q, rig.disc.n + across * clamp(side / max(half, 1e-3), -1.0, 1.0) * 0.55, rd, ax,
                      nsLine(side, 0.0006, rig.px) * step(0.03, along), 0.0, 0.0, rig.star);
      out.col = mix(out.col, c, m);
      out.cover = mix(out.cover, 1.0, m);
      out.depth = tu;
    }
  }
  return out;
}

// Midnight sky, turning about the pole like the real one.
fn nsSky(p: vec2<f32>, skyTurn: f32, t: f32, px: f32) -> vec3<f32> {
  let r = length(p);
  var c = mix(vec3<f32>(0.005, 0.013, 0.045), vec3<f32>(0.0012, 0.003, 0.014), smoothstep(-0.55, 0.6, p.y));
  let q = nsRot(p, skyTurn * NS_TAU);
  let along = dot(q, vec2<f32>(0.5, 0.866));
  let across = dot(q, vec2<f32>(0.866, -0.5)) + 0.32;
  let dust = nsFbm(q * 5.0 + vec2<f32>(2.0, 9.0));
  c += vec3<f32>(0.016, 0.022, 0.05) * exp(-across * across * 14.0) * (0.25 + 1.6 * dust * dust) * (1.0 + 0.3 * along);
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let scale = 13.0 + 15.0 * fk;
    let g = q * scale + vec2<f32>(fk * 7.3, fk * 3.1);
    let id = floor(g);
    let h = nsHash(id + vec2<f32>(fk * 31.0, 0.0));
    if (h > 0.78) {
      let o = 0.25 + 0.5 * vec2<f32>(nsHash(id + vec2<f32>(0.5, 3.0)), nsHash(id + vec2<f32>(7.0, 0.5)));
      let d = length(fract(g) - o) / scale;
      let mag = pow((h - 0.78) / 0.22, 5.0);
      let tw = 0.78 + 0.22 * sin(t * (0.7 + 1.7 * h) + h * 90.0);
      let s = max(px * 0.75, 0.0009);
      let tint = mix(vec3<f32>(0.65, 0.8, 1.0), vec3<f32>(1.0, 0.86, 0.66), nsHash(id + vec2<f32>(2.0, 2.0)));
      c += tint * exp(-d * d / (s * s)) * (0.05 + 1.6 * mag) * tw;
      c += tint * exp(-d / (s * 3.0)) * mag * 0.12 * tw;
    }
  }
  return c * smoothstep(0.02, 0.3, r + 0.15);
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
  let px = 1.0 / dimsF.y;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);
  let t = u.config.x;

  let lightAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let cadence = clamp(u.zoom_params.y, 0.0, 1.0);
  let frost = clamp(u.zoom_params.z, 0.0, 1.0);
  let tiltAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let pointer = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let down = u.zoom_config.w > 0.5;

  // ── Clicks: the pull into one plane, then the flash as the rings meet.
  var align = 0.0;
  var flash = 0.0;
  var wave = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, NS_CLICKS); k++) {
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 4.0) {
      continue;
    }
    align = max(align, smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(1.5, 2.8, age)));
    flash = max(flash, 0.35 * exp(-age * 7.0) + smoothstep(0.42, 0.56, age) * exp(-max(age - 0.56, 0.0) * 2.4));
    // Light runs out from the pivot, and a small ring opens where the click landed.
    let front = (age - 0.5) * 0.75;
    let d = length(p) - front;
    wave += step(0.0, front) * exp(-d * d / 0.0011) * exp(-age * 1.1);
    let cp = (genRippleUv(n - 1u - k) - 0.5) * vec2<f32>(aspect, 1.0);
    let dc = length(p - cp) - 0.02 - 0.12 * age;
    wave += 0.7 * exp(-dc * dc / 0.00006) * exp(-age * 3.0);
  }

  // ── State from last frame.
  let s0 = nsState(0);
  let s1 = nsState(1);
  let s2 = nsState(2);
  let s3 = nsState(3);
  let live = abs(s0.y - NS_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  var tilt = select(vec2<f32>(0.0), clamp(s0.zw, vec2<f32>(-2.0), vec2<f32>(2.0)), live);
  var tiltVel = select(vec2<f32>(0.0), clamp(s1.xy, vec2<f32>(-9.0), vec2<f32>(9.0)), live);
  var held = select(0.0, clamp(s1.z, 0.0, 1.0), live);
  var shimmer = select(0.0, clamp(s1.w, 0.0, 2.0), live);
  var turnA = select(0.09, nsUnpack(s2.xy), live);
  var turnB = select(0.36, nsUnpack(s2.zw), live);
  var dial = select(0.05, nsUnpack(s3.xy), live);
  var skyTurn = select(0.0, nsUnpack(s3.zw), live);

  // Gimbal spring, slightly underdamped so a flick overshoots.
  let steps = 2;
  for (var k = 0; k < steps; k++) {
    let h = dt / f32(steps);
    tiltVel += ((pointer - tilt) * 42.0 - tiltVel * 7.5) * h;
    tilt += tiltVel * h;
  }
  // Smoothed bands for the ticks and the stardust; exactly 0 again after silence.
  let bands = vec3<f32>(bass, mids, treble);
  let s4 = select(vec3<f32>(0.0), clamp(nsState(4).xyz, vec3<f32>(0.0), vec3<f32>(2.0)), live);
  let pulse = max(s4 + (bands - s4) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(4.0), vec3<f32>(18.0), bands > s4))) - 0.01 * dt, vec3<f32>(0.0));
  held += (select(0.0, 1.0, down) - held) * (1.0 - exp(-dt * 7.0));
  shimmer += (treble - shimmer) * (1.0 - exp(-dt * select(4.0, 18.0, treble > shimmer)));

  // Cadence: a rate that audio may push, integrated here so the phase never jumps.
  let rate = mix(0.012, 0.11, cadence) * (1.0 + 1.3 * bass + 0.5 * mids);
  let free = 1.0 - align;
  let pullA = -sin(turnA * NS_TAU * 2.0) * align * 1.1;
  let pullB = -sin(turnB * NS_TAU * 2.0) * align * 1.1;
  turnA += (rate * free + pullA) * dt;
  turnB += (-rate * 0.73 * free + pullB) * dt;
  dial += rate * 0.32 * (1.0 + 5.0 * flash) * dt;
  skyTurn += 0.0011 * dt;

  // ── The rig: the disc leans toward the pointer, ring B hangs in ring A.
  let lean = tilt * mix(0.25, 1.5, tiltAmt) + 0.1 * free * vec2<f32>(sin(t * 0.31), sin(t * 0.23 + 1.3));
  let disc = nsFrame(vec3<f32>(lean.x, lean.y, 1.0));
  let aA = turnA * NS_TAU;
  let aB = turnB * NS_TAU;
  let nA = disc.n * cos(aA) + disc.u * sin(aA);
  let nB = disc.n * cos(aB) + normalize(disc.v * 0.8 + disc.u * 0.6) * sin(aB);
  // An axis that leans off vertical keeps the ring frames clear of the pole.
  let fA = NsFrame(normalize(cross(disc.v, nA)), disc.v, nA);
  let axB = normalize(disc.v * 0.6 - disc.u * 0.8);
  let fB = NsFrame(normalize(cross(axB, nB)), axB, nB);
  let aimLen = length(tilt);
  let aim = smoothstep(0.03, 0.2, aimLen);
  let aimDir = tilt / max(aimLen, 1e-4);
  let dialDir = vec2<f32>(cos(dial * NS_TAU + 0.9), sin(dial * NS_TAU + 0.9));
  var rule = mix(dialDir, aimDir, aim);
  rule = select(dialDir, normalize(rule), length(rule) > 1e-3);
  // Capped, so loud music and quick clicks brighten the star without whiting out the sky.
  let gleam = min(1.0 + 0.2 * shimmer + 0.12 * bass + 1.7 * flash, 2.7);
  let starPow = mix(0.45, 1.35, lightAmt) * gleam;
  let rig = NsRig(disc, fA, fB, dial, rule, starPow, frost, px, pulse, t);

  // ── Picture: sky, then the instrument with two sub-samples.
  let sky = nsSky(p, skyTurn, t, px);
  let sa = nsInstrument(p + vec2<f32>(0.25, 0.12) * px, rig);
  let sb = nsInstrument(p - vec2<f32>(0.25, 0.12) * px, rig);
  let cover = 0.5 * (sa.cover + sb.cover);
  let refr = nsFbm(p * 30.0) * frost;
  var col = sky * (1.0 - cover) * (1.0 - 0.3 * refr * step(0.01, cover)) + 0.5 * (sa.col + sb.col);

  // ── Shafts: march to the pivot through last frame's coverage.
  let jitter = fract(52.9829189 * fract(dot(vec2<f32>(coord), vec2<f32>(0.06711056, 0.00583715))) + t * 7.13);
  var open = 0.0;
  var wsum = 0.0;
  for (var k = 0; k < NS_SHAFT_STEPS; k++) {
    let f = (f32(k) + jitter) / f32(NS_SHAFT_STEPS);
    let sp = p * f;
    let sc = vec2<i32>((sp / vec2<f32>(aspect, 1.0) + 0.5) * dimsF);
    let c = textureLoad(dataTextureC, clamp(sc, vec2<i32>(0, 1), dimsI - 1), 0).a;
    let w = 0.35 + f;
    open += (1.0 - clamp(c, 0.0, 1.0)) * w;
    wsum += w;
  }
  let prev = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0, 1), dimsI - 1), 0);
  let clear = open / wsum;
  let shaft = select(clear, mix(clamp(prev.r, 0.0, 1.0), clear, 0.22), live);

  let r = length(p);
  let dir = p / max(r, 1e-4);
  // Rays by direction, so they meet without a seam. Treble roughens them.
  let slow = nsRot(dir, t * 0.03);
  let quick = nsRot(dir, -t * 0.11);
  var ray = pow(nsNoise(slow * 7.0 + vec2<f32>(20.0, 11.0)), 2.2) * 0.9 + pow(nsNoise(quick * 17.0 + vec2<f32>(40.0, 5.0)), 3.0) * 0.6;
  let shimN = nsNoise(quick * 46.0 + vec2<f32>(t * 1.7, 60.0 - r * 3.0));
  ray *= 1.0 + min(shimmer, 1.6) * 1.1 * (shimN - 0.35);
  let reach = mix(0.14, 0.42, lightAmt) * (1.0 + 0.8 * flash);
  let falloff = exp(-r / reach) * smoothstep(0.0, 0.05, r);
  let shaftGate = smoothstep(0.12, 0.95, shaft);
  var light = NS_STAR * vec3<f32>(0.72, 0.86, 1.0) * ray * falloff * shaftGate * min(starPow, 2.2) * 0.85;

  // Aimed beam: a cone from the pivot toward the pointer.
  let ahead = dot(dir, rule);
  let width = mix(0.012, 0.0035, held);
  let cone = exp(-(1.0 - ahead) / width) * smoothstep(0.0, 0.04, r);
  let beamNow = clamp(cone * (0.35 + 0.65 * aim) * exp(-r / mix(0.45, 1.3, lightAmt)) * (0.75 + 0.6 * held), 0.0, 1.0);
  let after = select(0.0, clamp(prev.g, 0.0, 1.0), live);
  let beamGlow = max(beamNow, after * exp(-dt * 2.6));
  let beamLight = beamNow * 0.75 + max(beamGlow - beamNow, 0.0) * 0.22;
  let grain = 0.72 + 0.56 * nsFbm(p * 9.0 - rule * t * 0.12);
  light += mix(vec3<f32>(0.75, 0.88, 1.0), vec3<f32>(1.0, 0.82, 0.5), 0.7) * beamLight * grain * mix(0.35, 1.0, shaftGate) * mix(0.35, 1.1, lightAmt) * (1.0 + 0.3 * shimmer);
  light /= 1.0 + 0.55 * dot(light, vec3<f32>(0.2126, 0.7152, 0.0722));
  col += light;

  // Frost motes adrift, visible only where the light catches them.
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let sc = 22.0 + 17.0 * fk;
    let g = p * sc + vec2<f32>(sin(t * 0.13 + fk) * 0.6, t * (0.22 + 0.1 * fk));
    let id = floor(g);
    let h = nsHash(id + vec2<f32>(fk * 13.0, 5.0));
    let o = 0.3 + 0.4 * vec2<f32>(h, nsHash(id + vec2<f32>(1.0, 77.0)));
    let d = length(fract(g) - o) / sc;
    let s = max(px * 0.8, 0.0011);
    let tw = pow(0.5 + 0.5 * sin(t * 2.1 + h * 60.0), 4.0);
    col += NS_STAR * exp(-d * d / (s * s)) * step(0.55, h) * tw * (0.05 + 3.0 * dot(light, vec3<f32>(0.33)) + 0.5 * flash);
  }

  // What stands in front here, as a distance along the ray (far when nothing does).
  let wall = select(1e3, max(sa.depth, sb.depth), cover > 0.4);

  // ── Idea 1: sapphire bearings where neighbouring rings cross. The seat lies on the line
  // shared by the two ring planes, between the rims; it fades as the planes close up.
  let hingeA = cross(fA.n, fB.n);
  let hingeB = cross(fB.n, disc.n);
  let hinge = vec2<f32>(length(hingeA), length(hingeB));
  let seatA = hingeA / max(hinge.x, 1e-3) * 0.393;
  let seatB = hingeB / max(hinge.y, 1e-3) * 0.3365;
  let seated = smoothstep(vec2<f32>(0.1), vec2<f32>(0.35), hinge);
  let lens = clamp(shimmer * 1.1 + 0.75 * held, 0.0, 1.5);
  if (lens > 0.0) {
    for (var k = 0; k < 4; k++) {
      let seat = select(seatB, seatA, k < 2) * select(-1.0, 1.0, (k & 1) == 0);
      let on = select(seated.y, seated.x, k < 2) * lens;
      let c = nsProject(seat);
      let q = p - c;
      let d = length(q);
      if (d > 0.12 || on <= 0.0) {
        continue;
      }
      let rad = 0.0125 * NS_CAM / (NS_CAM - seat.z);
      let seen = select(1.0, 0.22, wall < distance(seat, vec3<f32>(0.0, 0.0, NS_CAM)) - 0.02);
      let m = (1.0 - smoothstep(rad - 0.7 * px, rad + 0.7 * px, d)) * min(on * 1.6, 1.0) * seen;
      let q1 = q / rad;
      // The lens gathers the star into a spot on its far side.
      let spot = q1 - c / max(length(c), 1e-4) * 0.42;
      var gem = vec3<f32>(0.012, 0.05, 0.3) + vec3<f32>(0.05, 0.2, 0.75) * dot(q1, q1) * 0.6;
      gem += vec3<f32>(0.55, 0.78, 1.0) * exp(-dot(spot, spot) / 0.07) * starPow * 1.8;
      col = mix(col, gem, m);
      // Rime on the setting.
      let rim = (d / rad - 1.02) / 0.2;
      col += vec3<f32>(0.6, 0.76, 1.0) * exp(-rim * rim) * (0.25 + 0.75 * nsNoise(q * 900.0 + f32(k) * 7.0)) * mix(0.3, 1.0, frost) * min(on, 1.0) * seen * 0.7;
      // Halos: ring spacing goes with wavelength, so red falls outside blue.
      let x = vec3<f32>(max(d - rad, 0.0)) / (0.0135 * vec3<f32>(1.22, 1.0, 0.8));
      let bright = (0.5 - 0.5 * cos(x * NS_TAU)) / (1.0 + 0.55 * x * x) * smoothstep(0.12, 0.05, d);
      col += bright * on * mix(0.4, 1.0, lightAmt) * mix(0.35, 1.0, seen) * 0.62;
    }
  }

  // ── Idea 2: solstice stardust. Shed by the bearings (bass), the held beam's tip and the
  // flash, carried round the pole with the sky, and gone within a few seconds.
  let source = nsRot(p, NS_DRIFT * dt);
  var dust = select(0.0, nsDust((source / vec2<f32>(aspect, 1.0) + 0.5) * dimsF, dimsI), live);
  dust = max(dust * exp(-dt * 0.42) - 0.03 * dt, 0.0);
  if (live && (held > 0.0 || pulse.x > 0.0 || wave > 0.0)) {
    let tip = nsSeg(p, clamp(s0.zw, vec2<f32>(-2.0), vec2<f32>(2.0)), tilt).x;
    var shed = held * exp(-tip * tip / 0.00016) * 9.0;
    for (var k = 0; k < 4; k++) {
      let q = p - nsProject(select(seatB, seatA, k < 2) * select(-1.0, 1.0, (k & 1) == 0));
      shed += pulse.x * select(seated.y, seated.x, k < 2) * exp(-dot(q, q) / 0.0001) * 9.0;
    }
    shed += min(wave, 1.0) * flash * smoothstep(0.45, 0.8, nsNoise(p * 38.0)) * 5.0;
    dust = min(dust + shed * dt, 1.0);
  }
  if (dust > 0.0) {
    // Grains ride in the frame that turns with the drift, so they travel with the cloud.
    let ride = nsRot(p, NS_DRIFT * t);
    var grains = 0.0;
    for (var k = 0; k < 2; k++) {
      let fk = f32(k);
      let sc = 120.0 + 75.0 * fk;
      let g = ride * sc + fk * 17.0;
      let id = floor(g);
      let h = nsHash(id + vec2<f32>(fk * 5.0, 41.0));
      let o = 0.3 + 0.4 * vec2<f32>(nsHash(id + vec2<f32>(9.0, 0.5)), h);
      let d = length(fract(g) - o) / sc;
      let size = max(0.0011, 0.8 * px);
      let tw = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(t * (2.0 + 3.0 * h) + h * 70.0), 2.0);
      grains += exp(-d * d / (size * size)) * smoothstep(1.0 - 0.8 * dust, 1.05 - 0.8 * dust, h + 0.05) * tw;
    }
    let tone = mix(vec3<f32>(1.0, 0.78, 0.42), vec3<f32>(0.6, 0.8, 1.0), smoothstep(0.5, 0.05, dust));
    col += tone * (grains * 1.7 + dust * dust * 0.16 + dust * 0.05) * (1.0 - 0.45 * cover) * mix(0.6, 1.1, lightAmt);
  }

  // ── Idea 3: gimbal parallax glint. One lamp, steered by the pointer; a turned rim returns
  // it from the two points where its tangent is square to the half vector.
  let glint = clamp(held * 0.8 + 0.7 * length(tiltVel), 0.0, 1.0);
  if (glint > 0.0) {
    let hv = normalize(normalize(vec3<f32>(tilt * 1.7, 0.7)) + vec3<f32>(0.0, 0.0, 1.0));
    for (var k = 0; k < 6; k++) {
      var f = disc;
      var rr = 0.2975;
      if (k < 2) {
        f = fA;
        rr = 0.421;
      } else if (k < 4) {
        f = fB;
        rr = 0.366;
      }
      let e = vec2<f32>(dot(f.u, hv), dot(f.v, hv));
      let le = length(e);
      let c = e / max(le, 1e-4) * select(-1.0, 1.0, (k & 1) == 0);
      let at = (f.u * c.x + f.v * c.y) * rr;
      let q = p - nsProject(at);
      if (dot(q, q) > 0.012 || le < 0.02) {
        continue;
      }
      let seen = select(1.0, 0.1, wall < distance(at, vec3<f32>(0.0, 0.0, NS_CAM)) - 0.02);
      let tn = f.v * c.x - f.u * c.y;
      let ax = tn.xy / max(length(tn.xy), 1e-3);
      let along = abs(dot(q, ax));
      let side = abs(q.x * ax.y - q.y * ax.x);
      let w = 0.0009 + 0.6 * px;
      let ray = exp(-side / w) * exp(-along / 0.024) + 0.6 * exp(-along / w) * exp(-side / 0.011) + 0.8 * exp(-dot(q, q) / 0.000022);
      col += mix(vec3<f32>(1.0, 0.8, 0.46), NS_STAR, 0.35) * ray * smoothstep(0.02, 0.15, le) * glint * seen * 1.9;
    }
  }

  // ── The star at the pivot: core, long cross, short diagonal cross.
  let glowR = r / (0.8 + 0.2 * gleam);
  var starC = NS_STAR * exp(-glowR * glowR / 0.00016) * 5.0;
  starC += NS_STAR * 0.0016 / (0.0009 + r * r) * exp(-r * 6.0) * 0.55;
  let sw = 0.0011 + 0.6 * px;
  let e4 = exp(-abs(p.x) / sw) * exp(-abs(p.y) / (0.1 * gleam)) + exp(-abs(p.y) / sw) * exp(-abs(p.x) / (0.075 * gleam));
  let dg = vec2<f32>(p.x + p.y, p.x - p.y) * 0.70711;
  let e8 = exp(-abs(dg.x) / sw) * exp(-abs(dg.y) / (0.034 * gleam)) + exp(-abs(dg.y) / sw) * exp(-abs(dg.x) / (0.034 * gleam));
  starC += vec3<f32>(0.8, 0.9, 1.0) * (e4 * 1.5 + e8 * 0.8);
  col += starC * starPow * 0.8;

  // ── Flare arcs on the lens axis (through the pivot and the pointer), split by wavelength.
  let axis = tilt * 1.15;
  var flare = vec3<f32>(0.0);
  for (var k = 0; k < 4; k++) {
    let fk = f32(k);
    let c = axis * (vec4<f32>(-0.95, -0.45, 0.62, 1.25)[k]);
    let rad = vec4<f32>(0.21, 0.075, 0.05, 0.3)[k];
    let q = p - c;
    let lq = length(q);
    let w = 0.0035 + 0.012 * rad;
    let rgb = exp(-pow((vec3<f32>(lq) - rad * vec3<f32>(1.045, 1.0, 0.955)) / w, vec3<f32>(2.0)));
    // Only the side that faces away from the pivot shows, so each ghost is an arc.
    let face = smoothstep(-0.2, 0.9, dot(q / max(lq, 1e-4), select(-aimDir, aimDir, k >= 2)));
    flare += rgb * face * (0.5 - 0.08 * fk);
    flare += vec3<f32>(0.3, 0.5, 0.9) * (1.0 - smoothstep(rad * 0.7, rad, lq)) * 0.04 * face;
  }
  col += flare * aim * mix(0.05, 0.3, lightAmt) * (1.0 + 0.6 * held + 1.6 * flash);

  // ── Solstice flash: the wave front, and a brief warm lift of the air.
  col += mix(vec3<f32>(0.6, 0.8, 1.0), vec3<f32>(1.0, 0.82, 0.5), 0.5) * min(wave, 1.5) * 0.45;
  col += vec3<f32>(1.0, 0.86, 0.6) * flash * exp(-r * 5.5) * 0.35;

  // ── Display.
  let hdr = min(col, vec3<f32>(6.0));
  let rgb = nsAces(hdr * 0.95);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover, 0.35 + 1.3 * lum), 0.0, 1.0);
  // Near is bright: the instrument sits in front of a far sky.
  let zNear = max(sa.depth * step(0.01, sa.cover), sb.depth * step(0.01, sb.cover));
  let depth = select(0.03, clamp(0.55 + (NS_CAM - zNear) * 0.85, 0.12, 1.0), cover > 0.05);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(shaft, beamGlow, dust, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), NS_MAGIC, tilt);
    } else if (coord.x == 1) {
      stored = vec4<f32>(tiltVel, held, shimmer);
    } else if (coord.x == 2) {
      stored = vec4<f32>(nsPack(turnA), nsPack(turnB));
    } else if (coord.x == 3) {
      stored = vec4<f32>(nsPack(dial), nsPack(skyTurn));
    } else if (coord.x == 4) {
      stored = vec4<f32>(pulse, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
