// ═══════════════════════════════════════════════════════════════════
//  Advent Calendar Doors
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Ideas: one winter village painted across a whole card, die-cut into numbered doors that
//         carry their piece of the painting with them as they swing; every door is a
//         real hinged flap on a spring, solved in perspective, with a front, a printed
//         back, a shadow and a small bounce when it shuts; behind each one a lamp-lit box
//         with a miniature in it (fir, candle, cottage, snowman, gift, hanging star);
//         the lamp comes on with the door and warms the card round the opening; the
//         beat steps a light from number to number behind the doors that are shut.
//         Second pass, all of it at rest in silence: mids turn the numbers to stamped gold
//         leaf, bright on the side that faces the nearest open door; the bass pushes shut
//         doors from behind, so their free edges cast a thin shadow and lamplight pricks
//         through the perforations; treble settles powder snow on door ledges and the
//         foot of the frame, and a door that opens tips its ledge off; the pointer warms
//         the nearest shut door until its miniature shows through the card as a shadow
//  A packing: state only, raw. Row 0: 0 = (fract time, magic, eased pointer x, y), 1 = (eased
//         bass, mids, treble, pointer activity 0..1), 2 = (calendar phase hi, lo, light
//         step 0..209, seconds since the step 0..8), 3 = (slow bass, eased hold, snow on
//         the frame 0..1, 0). Row r + 1, column c = door (c, r): (angle in radians, its
//         speed, seconds it is still held open, snow on its ledge 0..1). All other texels
//         are 0.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const AC_TAU: f32 = 6.28318530718;
const AC_MAGIC: f32 = 6.4375;
const AC_WIDE: f32 = 1.92;             // how far a door swings, radians
const AC_CAM: f32 = 4.2;               // viewer's distance, in door widths
const AC_LAMP: vec3<f32> = vec3<f32>(1.0, 0.56, 0.20);
const AC_MAXR: i32 = 8;
const AC_MAXC: i32 = 40;

fn acAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn acHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn acNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = acHash(i);
  let b = acHash(i + vec2<f32>(1.0, 0.0));
  let c = acHash(i + vec2<f32>(0.0, 1.0));
  let d = acHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn acSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0));
}

fn acBox(p: vec2<f32>, b: vec2<f32>) -> f32 {
  let d = abs(p) - b;
  return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

// Cover of a shape at signed distance d, with an edge e wide.
fn acIn(d: f32, e: f32) -> f32 {
  return smoothstep(e, -e, d);
}

fn acStar(q: vec2<f32>, r: f32, rin: f32) -> f32 {
  let s = AC_TAU / 5.0;
  var a = atan2(q.x, q.y);
  a = abs(a - s * floor(a / s + 0.5));
  let l = length(q);
  let f = vec2<f32>(l * cos(a), l * sin(a));
  let tip = vec2<f32>(r, 0.0);
  let e = rin * vec2<f32>(cos(s * 0.5), sin(s * 0.5)) - tip;
  return dot(f - tip, normalize(vec2<f32>(e.y, -e.x)));
}

// Stroke along a circle about c, from the middle angle mid out to half each way.
fn acArc(p: vec2<f32>, c: vec2<f32>, r: f32, mid: f32, half1: f32) -> f32 {
  let q = p - c;
  var a = atan2(q.y, q.x) - mid;
  a = a - AC_TAU * floor(a / AC_TAU + 0.5);
  if (abs(a) <= half1) { return abs(length(q) - r); }
  let e = mid + half1 * sign(a);
  return length(q - r * vec2<f32>(cos(e), sin(e)));
}

// Distance to the pen stroke of a digit in a box 1 wide and 2 high.
fn acDigit(p0: vec2<f32>, n: i32) -> f32 {
  let p = select(p0, -p0, n == 9);
  if (n == 0) { return abs(acSeg(p, vec2<f32>(0.0, -0.5), vec2<f32>(0.0, 0.5)) - 0.5); }
  if (n == 1) { return min(acSeg(p, vec2<f32>(0.08, -1.0), vec2<f32>(0.08, 1.0)), acSeg(p, vec2<f32>(0.08, 1.0), vec2<f32>(-0.28, 0.66))); }
  if (n == 2) {
    let d = min(acArc(p, vec2<f32>(0.0, 0.5), 0.5, 1.19, 1.79), acSeg(p, vec2<f32>(0.41, 0.21), vec2<f32>(-0.5, -1.0)));
    return min(d, acSeg(p, vec2<f32>(-0.5, -1.0), vec2<f32>(0.5, -1.0)));
  }
  if (n == 3) { return min(acArc(p, vec2<f32>(0.0, 0.52), 0.47, 0.55, 2.12), acArc(p, vec2<f32>(0.0, -0.48), 0.52, -0.60, 2.17)); }
  if (n == 4) {
    let d = min(acSeg(p, vec2<f32>(0.22, -1.0), vec2<f32>(0.22, 1.0)), acSeg(p, vec2<f32>(0.22, 1.0), vec2<f32>(-0.5, -0.36)));
    return min(d, acSeg(p, vec2<f32>(-0.5, -0.36), vec2<f32>(0.5, -0.36)));
  }
  if (n == 5) {
    let d = min(acSeg(p, vec2<f32>(0.42, 1.0), vec2<f32>(-0.36, 1.0)), acSeg(p, vec2<f32>(-0.36, 1.0), vec2<f32>(-0.42, 0.02)));
    return min(d, acArc(p, vec2<f32>(-0.04, -0.42), 0.57, -0.15, 2.45));
  }
  if (n == 7) { return min(acSeg(p, vec2<f32>(-0.5, 1.0), vec2<f32>(0.5, 1.0)), acSeg(p, vec2<f32>(0.5, 1.0), vec2<f32>(-0.15, -1.0))); }
  if (n == 8) { return min(abs(length(p - vec2<f32>(0.0, 0.53)) - 0.45), abs(length(p - vec2<f32>(0.0, -0.47)) - 0.53)); }
  // 6, and 9 turned over.
  return min(abs(length(p - vec2<f32>(0.0, -0.48)) - 0.52), acArc(p, vec2<f32>(0.95, -0.40), 1.47, 2.62, 0.49));
}

// Pen distance of a number of one or two digits, two high.
fn acNumber(p: vec2<f32>, n: i32) -> f32 {
  if (n < 10) { return acDigit(p, n); }
  return min(acDigit(p + vec2<f32>(0.72, 0.0), n / 10), acDigit(p - vec2<f32>(0.72, 0.0), n % 10));
}

// ── The painting across the card ────────────────────────────────────
fn acFirPaint(q: vec2<f32>, e: f32) -> vec2<f32> {
  // q: foot at 0, tip at 1. x = cover, y = snow on the boughs.
  if (abs(q.x) > 0.42 || q.y < -0.06 || q.y > 1.05) { return vec2<f32>(0.0); }
  let k = clamp(1.0 - q.y, 0.0, 1.0);
  let tier = fract(k * 4.0);
  let w = 0.36 * k * (0.62 + 0.38 * tier) + 0.008;
  let cover = acIn(abs(q.x) - w, e) * step(0.06, q.y);
  let trunk = acIn(abs(q.x) - 0.035, e) * step(q.y, 0.07) * step(-0.05, q.y);
  let snow = cover * smoothstep(0.42, 0.10, tier) * smoothstep(0.25, 0.9, abs(q.x) / w + 0.35);
  return vec2<f32>(max(cover, trunk), snow);
}

fn acPaint(p: vec2<f32>, halfW: f32, px: f32) -> vec3<f32> {
  // The brush never runs quite straight.
  let wob = vec2<f32>(acNoise(p * 23.0) - 0.5, acNoise(p * 23.0 + 40.0) - 0.5);
  let b = p + wob * 0.007;
  let e = px + 0.0014;
  var c = mix(vec3<f32>(0.20, 0.145, 0.20), vec3<f32>(0.012, 0.028, 0.098), smoothstep(-0.16, 0.44, b.y));
  c = mix(c, vec3<f32>(0.036, 0.105, 0.185), smoothstep(-0.10, 0.16, b.y) * smoothstep(0.46, 0.12, b.y) * 0.75);
  // Moon, with two brushed haloes.
  let moon = vec2<f32>(0.56 * halfW, 0.29);
  let md = length(b - moon);
  c += vec3<f32>(0.24, 0.22, 0.15) * (0.55 * acIn(md - 0.125, 0.010) + 0.30 * acIn(md - 0.180, 0.012) + 0.25 * exp(-md * 5.0));
  c = mix(c, vec3<f32>(0.90, 0.82, 0.58) * (0.86 + 0.25 * acNoise(b * 22.0)), acIn(md - 0.078, e));
  // Painted stars.
  let sg = b * 10.5;
  let si = floor(sg);
  let sh = acHash(si + 5.0);
  if (sh > 0.55 && b.y > -0.02) {
    let q = (fract(sg) - 0.25 - 0.5 * vec2<f32>(acHash(si + 9.0), acHash(si + 14.0))) / 10.5;
    let r = 0.0035 + 0.0085 * fract(sh * 31.0);
    let four = abs(q.x) + abs(q.y) + 5.0 * min(abs(q.x), abs(q.y)) - r;
    c = mix(c, vec3<f32>(0.93, 0.80, 0.46), acIn(four, e) * smoothstep(-0.02, 0.06, b.y));
  }
  // Far hills.
  let h1 = -0.040 + 0.050 * sin(b.x * 2.7 + 1.2) + 0.022 * sin(b.x * 6.1);
  c = mix(c, mix(vec3<f32>(0.10, 0.155, 0.27), vec3<f32>(0.20, 0.27, 0.40), smoothstep(h1 - 0.12, h1, b.y)), acIn(b.y - h1, e));
  // A wood of small firs on the ridge.
  let wg = b.x * 17.0;
  let wi = floor(wg);
  let wh = 0.045 + 0.035 * acHash(vec2<f32>(wi, 3.0));
  let wy = -0.090 + 0.045 * sin((wi + 0.5) / 17.0 * 2.7 + 1.0);
  let wood = acFirPaint(vec2<f32>((fract(wg) - 0.5) / 17.0 / wh * 0.75, (b.y - wy) / wh), e / wh);
  c = mix(c, mix(vec3<f32>(0.020, 0.075, 0.085), vec3<f32>(0.30, 0.40, 0.52), wood.y * 0.7), wood.x);
  // The village street.
  let h2 = -0.165 + 0.022 * sin(b.x * 3.6 + 0.5) + 0.010 * sin(b.x * 9.0);
  let vg = b.x * 5.4;
  let vi = floor(vg);
  let vh = acHash(vec2<f32>(vi, 8.0));
  if (vh > 0.16) {
    let q = vec2<f32>((fract(vg) - 0.5) / 5.4, b.y - (h2 - 0.02));
    let w = 0.052 + 0.018 * fract(vh * 17.0);
    let tall = 0.075 + 0.055 * fract(vh * 7.0);
    let ri = 0.055 + 0.030 * fract(vh * 41.0);
    var wall = vec3<f32>(0.42, 0.085, 0.055);
    if (vh > 0.42) { wall = vec3<f32>(0.52, 0.34, 0.13); }
    if (vh > 0.66) { wall = vec3<f32>(0.10, 0.22, 0.24); }
    if (vh > 0.86) { wall = vec3<f32>(0.46, 0.38, 0.30); }
    let body = max(abs(q.x) - w, max(q.y - tall, -q.y));
    let slope = (w + 0.012 - abs(q.x)) * ri / (w + 0.012);
    let roof = max(tall - q.y, q.y - tall - slope);
    let chim = acBox(q - vec2<f32>(w * 0.5, tall + ri * 0.72), vec2<f32>(0.008, 0.026));
    c = mix(c, vec3<f32>(0.22, 0.070, 0.055), acIn(chim, e));
    c = mix(c, wall * (0.75 + 0.5 * acNoise(b * vec2<f32>(60.0, 25.0))), acIn(body, e));
    c = mix(c, vec3<f32>(0.62, 0.70, 0.84) * (0.75 + 0.3 * acNoise(b * 40.0)), acIn(roof, e));
    let wq = vec2<f32>(abs(q.x) - w * 0.50, q.y - tall * 0.58);
    let pane = acBox(wq, vec2<f32>(w * 0.22, tall * 0.19));
    c = mix(c, vec3<f32>(1.0, 0.66, 0.20) * 1.1, acIn(pane, e) * smoothstep(0.0006, 0.0006 + e, min(abs(wq.x), abs(wq.y))));
    let door1 = acBox(q - vec2<f32>(0.0, tall * 0.18), vec2<f32>(w * 0.15, tall * 0.20));
    c = mix(c, vec3<f32>(0.10, 0.035, 0.025), acIn(door1, e));
  }
  c = mix(c, mix(vec3<f32>(0.27, 0.36, 0.54), vec3<f32>(0.56, 0.62, 0.76), smoothstep(h2 - 0.10, h2, b.y)), acIn(b.y - h2, e));
  // Big firs in front, and the near bank they stand in.
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let g = b.x * (2.9 - 0.7 * fk) + 0.37 * fk;
    let i = floor(g);
    let h = acHash(vec2<f32>(i, 20.0 + fk));
    if (h < 0.30) { continue; }
    let s = 0.21 + 0.13 * fract(h * 9.0) + 0.05 * fk;
    let at = vec2<f32>((i + 0.5 + 0.5 * (fract(h * 23.0) - 0.5) - 0.37 * fk) / (2.9 - 0.7 * fk), -0.37 - 0.055 * fk);
    let f = acFirPaint((b - at) / s, e / s);
    let green = mix(vec3<f32>(0.020, 0.095, 0.070), vec3<f32>(0.040, 0.165, 0.105), acNoise(b * vec2<f32>(50.0, 90.0)));
    c = mix(c, mix(green, vec3<f32>(0.60, 0.70, 0.84), f.y), f.x);
  }
  let h3 = -0.355 + 0.030 * sin(b.x * 2.1 + 2.0) + 0.012 * sin(b.x * 7.0);
  c = mix(c, mix(vec3<f32>(0.40, 0.48, 0.64), vec3<f32>(0.80, 0.83, 0.90), smoothstep(h3 - 0.10, h3, b.y)), acIn(b.y - h3, e));
  // Gouache: streaks of thicker and thinner paint, and the tooth of the card.
  let streak = acNoise(vec2<f32>(p.x * 9.0 + 2.0 * acNoise(p * 4.0), p.y * 70.0));
  let tooth = acNoise(p * 260.0);
  return c * (0.80 + 0.26 * streak + 0.14 * tooth);
}

// ── The miniatures ──────────────────────────────────────────────────
// q in door half-heights, y up; glow = how bright the lamp in the box burns.
fn acScene(q: vec2<f32>, wide: f32, kind: i32, h: f32, glow: f32, t: f32, e: f32) -> vec3<f32> {
  let lampAt = vec2<f32>(0.0, select(0.30, 0.05, kind == 1));
  let r = length((q - lampAt) * vec2<f32>(1.0, 0.85));
  // Back wall with a papered star pattern, and a snowy floor.
  var wall = mix(vec3<f32>(0.42, 0.040, 0.030), vec3<f32>(0.055, 0.115, 0.055), step(0.5, h));
  wall = select(wall, vec3<f32>(0.060, 0.085, 0.21), h > 0.80);
  let wg = q * 3.2 + vec2<f32>(0.0, 0.5 * floor(q.x * 3.2));
  wall += vec3<f32>(0.30, 0.18, 0.05) * acIn(acStar(fract(wg) - 0.5, 0.17, 0.07), e * 3.2);
  var c = wall * (0.22 + 1.9 * exp(-r * r * 1.5));
  let floorY = -0.60 + 0.035 * sin(q.x * 5.0 + h * 9.0);
  let snow = vec3<f32>(0.85, 0.80, 0.78) * (0.30 + 1.0 * exp(-r * 1.15));
  c = mix(c, snow, acIn(q.y - floorY, e));
  let under = q - vec2<f32>(0.0, -0.64);
  c *= 1.0 - 0.55 * exp(-dot(under * vec2<f32>(1.6, 8.0), under * vec2<f32>(1.6, 8.0)));

  if (kind == 0) {
    // A fir with its lights on.
    let f = acFirPaint(vec2<f32>(q.x * 0.72, (q.y + 0.66) / 1.28), e);
    c = mix(c, mix(vec3<f32>(0.030, 0.17, 0.070), vec3<f32>(0.55, 0.62, 0.60), f.y * 0.5) * (0.6 + 0.7 * exp(-r)), f.x);
    for (var i = 0; i < 9; i++) {
      let fi = f32(i);
      let y = -0.46 + fi * 0.115;
      let x = sin(fi * 2.4 + 0.6) * 0.33 * (0.72 - y) * 0.95;
      let d = length(q - vec2<f32>(x, y));
      let on = 0.65 + 0.35 * sin(t * (1.1 + 0.23 * fi) + fi * 2.0);
      let hue = select(vec3<f32>(1.0, 0.62, 0.18), select(vec3<f32>(1.0, 0.12, 0.08), vec3<f32>(0.20, 0.55, 1.0), i % 3 == 1), i % 3 != 0);
      c += hue * (acIn(d - 0.034, e) * 1.6 + 0.018 / (0.018 + d * d * 7.0) * 0.45) * on;
    }
    let sd = acStar(q - vec2<f32>(0.0, 0.68), 0.15, 0.062);
    c = mix(c, vec3<f32>(1.6, 1.05, 0.34), acIn(sd, e));
    c += AC_LAMP * 0.35 * exp(-length(q - vec2<f32>(0.0, 0.68)) * 5.0);
  } else if (kind == 1) {
    // A candle in a saucer with holly.
    let body = acBox(q - vec2<f32>(0.0, -0.32), vec2<f32>(0.115, 0.30));
    let drip = length((q - vec2<f32>(0.085, -0.13)) * vec2<f32>(1.0, 0.45)) - 0.050;
    let ivory = vec3<f32>(1.0, 0.82, 0.58) * (0.40 + 0.80 * smoothstep(-0.62, 0.0, q.y)) * (1.0 - 0.35 * abs(q.x) / 0.115 * step(0.0, q.x));
    c = mix(c, vec3<f32>(0.62, 0.34, 0.08), acIn(length((q - vec2<f32>(0.0, -0.64)) * vec2<f32>(1.0, 4.0)) - 0.34, e));
    c = mix(c, ivory, acIn(min(body, drip), e));
    c = mix(c, vec3<f32>(0.03), acIn(acSeg(q, vec2<f32>(0.0, -0.03), vec2<f32>(0.0, 0.045)) - 0.012, e));
    let lean = 0.05 * sin(t * 2.7 + h * 8.0) + 0.03 * sin(t * 6.1 + h * 3.0);
    let fy = (q.y - 0.17) / 0.20;
    let fx = (q.x - lean * max(fy + 0.6, 0.0)) / 0.075;
    let fl = length(vec2<f32>(fx * (1.0 + 0.75 * max(fy, 0.0)), fy));
    c += mix(vec3<f32>(1.0, 0.40, 0.08), vec3<f32>(1.0, 0.86, 0.50), smoothstep(1.0, 0.2, fl)) * smoothstep(1.05, 0.7, fl) * 2.1;
    c += AC_LAMP * 0.10 / (0.07 + dot(q - vec2<f32>(0.0, 0.17), q - vec2<f32>(0.0, 0.17)) * 1.7);
    for (var i = 0; i < 2; i++) {
      let s = 1.0 - 2.0 * f32(i);
      let l = (q - vec2<f32>(0.23 * s, -0.58)) * vec2<f32>(s, 1.0);
      let k = vec2<f32>(l.x * 0.95 + l.y * 0.30, l.y * 0.95 - l.x * 0.30);
      let spine = 0.085 * sqrt(max(1.0 - k.x * k.x / 0.040, 0.0)) * (0.70 + 0.30 * abs(cos(k.x * 26.0)));
      c = mix(c, vec3<f32>(0.035, 0.24, 0.065) * (0.8 + 0.9 * smoothstep(0.012, 0.0, abs(k.y))), acIn(max(abs(k.y) - spine, abs(k.x) - 0.2), e));
      c = mix(c, vec3<f32>(0.85, 0.045, 0.030), acIn(length(q - vec2<f32>(0.055 * s, -0.585)) - 0.045, e));
    }
  } else if (kind == 2) {
    // A gingerbread cottage, someone home.
    let w = 0.40;
    let body = acBox(q - vec2<f32>(0.0, -0.36), vec2<f32>(w, 0.28));
    let ry = 0.42 - abs(q.x) * 0.98;
    let roof = max((q.y - ry) * 0.70, -0.10 - q.y);
    c = mix(c, vec3<f32>(0.40, 0.165, 0.050) * (0.8 + 0.4 * acNoise(q * 30.0)), acIn(min(body, roof + 0.05), e));
    let ice = abs(roof + 0.028) - 0.034 + 0.012 * sin(q.x * 34.0);
    c = mix(c, vec3<f32>(0.95, 0.90, 0.86), acIn(max(ice, -0.12 - q.y), e));
    let wq = vec2<f32>(abs(q.x) - 0.225, q.y + 0.31);
    let pane = acBox(wq, vec2<f32>(0.085, 0.095));
    c = mix(c, vec3<f32>(0.95, 0.90, 0.86), acIn(pane - 0.024, e));
    c = mix(c, vec3<f32>(1.7, 0.98, 0.30), acIn(pane, e) * smoothstep(0.008, 0.008 + e, min(abs(wq.x), abs(wq.y))));
    let dq = q - vec2<f32>(0.0, -0.49);
    let dr = min(acBox(dq, vec2<f32>(0.075, 0.13)), length(dq - vec2<f32>(0.0, 0.13)) - 0.075);
    c = mix(c, vec3<f32>(0.95, 0.90, 0.86), acIn(dr - 0.022, e));
    c = mix(c, vec3<f32>(0.55, 0.030, 0.035), acIn(dr, e));
    c = mix(c, vec3<f32>(1.6, 0.90, 0.25), acIn(length(q - vec2<f32>(0.0, 0.10)) - 0.060, e));
    c += AC_LAMP * 0.28 * exp(-abs(pane) * 6.0);
  } else if (kind == 3) {
    // A snowman by lantern light.
    let shade = 0.55 + 0.55 * smoothstep(-0.35, 0.35, q.x);
    let white = vec3<f32>(1.0, 0.90, 0.80) * shade;
    c = mix(c, white * 0.90, acIn(length(q - vec2<f32>(-0.10, -0.42)) - 0.26, e));
    c = mix(c, white, acIn(length(q - vec2<f32>(-0.10, -0.07)) - 0.195, e));
    c = mix(c, white * 1.05, acIn(length(q - vec2<f32>(-0.10, 0.22)) - 0.145, e));
    let f = q - vec2<f32>(-0.10, 0.22);
    c = mix(c, vec3<f32>(0.02), acIn(length(vec2<f32>(abs(f.x) - 0.05, f.y - 0.035)) - 0.018, e));
    c = mix(c, vec3<f32>(1.0, 0.36, 0.05), acIn(max(abs(f.y + 0.012) - 0.026 * (1.0 - f.x / 0.13), -f.x), e) * step(f.x, 0.13));
    c = mix(c, vec3<f32>(0.62, 0.030, 0.035), acIn(acBox(f + vec2<f32>(0.0, 0.135), vec2<f32>(0.140, 0.030)), e));
    c = mix(c, vec3<f32>(0.62, 0.030, 0.035), acIn(acBox(f + vec2<f32>(0.075, 0.22), vec2<f32>(0.032, 0.090)), e));
    c = mix(c, vec3<f32>(0.03, 0.028, 0.034), acIn(min(acBox(f - vec2<f32>(0.0, 0.125), vec2<f32>(0.17, 0.018)), acBox(f - vec2<f32>(0.0, 0.215), vec2<f32>(0.105, 0.09))), e));
    let lq = q - vec2<f32>(0.33, -0.36);
    c = mix(c, vec3<f32>(0.06, 0.045, 0.03), acIn(min(acBox(lq, vec2<f32>(0.10, 0.17)), acBox(lq - vec2<f32>(0.0, 0.20), vec2<f32>(0.06, 0.035))), e));
    let burn = 1.0 + 0.10 * sin(t * 7.0 + h * 9.0) + 0.07 * sin(t * 11.3);
    c = mix(c, vec3<f32>(1.8, 1.05, 0.34) * burn, acIn(acBox(lq, vec2<f32>(0.068, 0.13)), e) * smoothstep(0.006, 0.006 + e, abs(lq.x)));
    c += AC_LAMP * 0.075 * burn / (0.06 + dot(lq, lq) * 1.9);
  } else if (kind == 4) {
    // A present with a satin bow.
    let bq = q - vec2<f32>(0.0, -0.32);
    let box1 = acBox(bq, vec2<f32>(0.37, 0.30));
    let lid = acBox(bq - vec2<f32>(0.0, 0.25), vec2<f32>(0.41, 0.085));
    let paper = mix(vec3<f32>(0.045, 0.26, 0.22), vec3<f32>(0.40, 0.030, 0.11), step(0.42, fract(h * 7.0)));
    let light1 = 0.55 + 0.75 * smoothstep(-0.45, 0.55, q.y - q.x * 0.5);
    let dots = acIn(length(fract(bq * 6.0 + vec2<f32>(0.5 * floor(bq.y * 6.0), 0.0)) - 0.5) - 0.13, e * 6.0);
    c = mix(c, mix(paper, vec3<f32>(0.85, 0.66, 0.32), dots * 0.6) * light1, acIn(box1, e));
    c = mix(c, paper * 1.35 * light1, acIn(lid, e));
    c = mix(c, vec3<f32>(0.02), acIn(abs(bq.y - 0.160) - 0.010, e) * acIn(abs(bq.x) - 0.37, e) * 0.6);
    let gold = vec3<f32>(1.15, 0.70, 0.19) * (0.65 + 0.5 * light1);
    c = mix(c, gold * (0.8 + 0.35 * cos(bq.x * 42.0)), acIn(abs(bq.x) - 0.062, e) * acIn(min(box1, lid), e));
    let kq = vec2<f32>(abs(q.x), q.y - 0.05);
    let lp = kq - vec2<f32>(0.19, 0.13);
    let loop1 = length(vec2<f32>(lp.x * 0.80 + lp.y * 0.55, (lp.y * 0.80 - lp.x * 0.55) * 1.9)) - 0.19;
    c = mix(c, gold * (0.55 + 0.9 * smoothstep(-0.16, 0.0, loop1)), acIn(loop1, e));
    c = mix(c, gold * 1.15, acIn(length(kq - vec2<f32>(0.0, 0.055)) - 0.070, e));
  } else {
    // A gilded star turning on its thread.
    let turn = cos(t * 0.8 + h * 20.0);
    let at = vec2<f32>(0.035 * sin(t * 1.1 + h * 5.0), 0.02);
    c = mix(c, vec3<f32>(0.70, 0.48, 0.20), acIn(acSeg(q, vec2<f32>(0.0, 1.1), at + vec2<f32>(0.0, 0.42)) - 0.006, e));
    let sq = (q - at) / vec2<f32>(max(abs(turn), 0.10), 1.0);
    let sd = acStar(sq, 0.46, 0.19) * max(abs(turn), 0.10);
    var a = atan2(sq.x, sq.y) / (AC_TAU / 10.0);
    let half1 = select(0.55, 1.25, (i32(floor(a + 20.0)) % 2 == 0) == (turn > 0.0));
    c += AC_LAMP * 0.16 / (0.10 + dot(q - at, q - at) * 1.4);
    c = mix(c, vec3<f32>(1.35, 0.80, 0.22) * half1, acIn(sd, e));
    c = mix(c, vec3<f32>(1.9, 1.4, 0.7), acIn(abs(sd) - 0.008, e) * 0.7);
  }
  // Snow drifting down inside the box.
  let fall = vec2<f32>(q.x + 0.06 * sin(t * 0.7 + q.y * 3.0), q.y + fract(t * 0.021) * 10.0) * 5.0;
  let fi = vec2<f32>(floor(fall.x), floor(fall.y) - 50.0 * floor(floor(fall.y) / 50.0));
  let fh = acHash(fi + h * 64.0);
  if (fh > 0.72) {
    let fd = length(fract(fall) - 0.25 - 0.5 * vec2<f32>(fract(fh * 91.0), fract(fh * 37.0))) / 5.0;
    c += vec3<f32>(1.0, 0.82, 0.60) * acIn(fd - 0.014 - 0.012 * fract(fh * 13.0), e + 0.008) * 0.55;
  }
  // The box: its walls close in on the scene, darker the deeper they go.
  let ex = wide - abs(q.x);
  let ey = 1.0 - abs(q.y);
  let side = min(ex, ey);
  let jamb = smoothstep(0.075, 0.060, side);
  let lit = 0.35 + 0.65 * smoothstep(0.0, 0.075, side);
  c = mix(c, vec3<f32>(0.62, 0.36, 0.17) * lit * (0.40 + 0.35 * step(ey, ex) * step(q.y, 0.0)), jamb);
  c *= 0.55 + 0.45 * smoothstep(0.0, 0.42, side + 0.10);
  return c * glow;
}

// ── The calendar's layout ───────────────────────────────────────────
struct AcGrid {
  rows: i32,
  cols: i32,
  pitch: vec2<f32>,   // from door to door
  half1: vec2<f32>,   // half a door
  low: vec2<f32>,     // lower left corner of the grid
};

fn acLayout(aspect: f32, many: f32) -> AcGrid {
  var g: AcGrid;
  let room = vec2<f32>(max(aspect - 0.13, 0.30), 0.87);
  g.rows = clamp(i32(floor(mix(2.0, 6.0, many) + 0.5)), 1, AC_MAXR);
  g.cols = clamp(i32(floor(f32(g.rows) * room.x / room.y * 0.80 + 0.5)), 1, AC_MAXC);
  // A tall, narrow screen gets more rows, so doors stay door-shaped.
  if (room.x < room.y * 0.8) {
    g.cols = clamp(i32(floor(mix(2.0, 5.0, many) + 0.5)), 1, AC_MAXC);
    g.rows = clamp(i32(floor(f32(g.cols) * room.y / room.x * 0.95 + 0.5)), 1, AC_MAXR);
  }
  g.pitch = room / vec2<f32>(f32(g.cols), f32(g.rows));
  g.half1 = g.pitch * vec2<f32>(0.365, 0.385);
  g.low = -0.5 * room;
  return g;
}

fn acMid(id: vec2<i32>, g: AcGrid) -> vec2<f32> {
  return g.low + (vec2<f32>(id) + 0.5) * g.pitch;
}

fn acInside(id: vec2<i32>, g: AcGrid) -> bool {
  return id.x >= 0 && id.y >= 0 && id.x < g.cols && id.y < g.rows;
}

// Every number from 1 to cols x rows once, well mixed.
fn acNum(id: vec2<i32>, g: AcGrid) -> i32 {
  let n = g.cols * g.rows;
  var k = 7;
  if (n % 7 == 0) { k = 11; }
  if (n % 7 == 0 && n % 11 == 0) { k = 13; }
  return ((id.y * g.cols + id.x) * k + 3) % n + 1;
}

fn acDoor(id: vec2<i32>, g: AcGrid, live: bool) -> f32 {
  if (!live || !acInside(id, g)) { return 0.0; }
  return clamp(textureLoad(dataTextureC, vec2<i32>(id.x, id.y + 1), 0).x, 0.0, AC_WIDE + 0.3);
}

// Powder that lies on the top edge of a door.
fn acLedge(id: vec2<i32>, g: AcGrid, live: bool) -> f32 {
  if (!live || !acInside(id, g)) { return 0.0; }
  return clamp(textureLoad(dataTextureC, vec2<i32>(id.x, id.y + 1), 0).w, 0.0, 1.0);
}

// The shadow a miniature throws on the inside of its door, 0..1. q as in acScene, e = how soft.
fn acShade(q: vec2<f32>, kind: i32, h: f32, t: f32, e: f32) -> f32 {
  var d = q.y + 0.60;
  if (kind == 0) {
    let k = clamp((0.62 - q.y) / 1.28, 0.0, 1.0);
    let fir = max(abs(q.x) - 0.50 * k * (0.62 + 0.38 * fract(k * 4.0)) - 0.01, q.y - 0.62);
    d = min(d, min(fir, acStar(q - vec2<f32>(0.0, 0.68), 0.15, 0.062)));
  } else if (kind == 1) {
    d = min(d, acBox(q - vec2<f32>(0.0, -0.32), vec2<f32>(0.115, 0.30)));
    d = min(d, length((q - vec2<f32>(0.0, -0.60)) * vec2<f32>(1.0, 3.0)) - 0.33);
  } else if (kind == 2) {
    d = min(d, acBox(q - vec2<f32>(0.0, -0.36), vec2<f32>(0.40, 0.28)));
    d = min(d, max((q.y - 0.42 + abs(q.x) * 0.98) * 0.70, -0.14 - q.y));
    d = max(d, -acBox(vec2<f32>(abs(q.x) - 0.225, q.y + 0.31), vec2<f32>(0.085, 0.095)));
  } else if (kind == 3) {
    let f = q + vec2<f32>(0.10, 0.0);
    d = min(d, min(length(f + vec2<f32>(0.0, 0.42)) - 0.26, min(length(f + vec2<f32>(0.0, 0.07)) - 0.195, length(f - vec2<f32>(0.0, 0.22)) - 0.145)));
    d = min(d, min(acBox(f - vec2<f32>(0.0, 0.345), vec2<f32>(0.17, 0.018)), acBox(f - vec2<f32>(0.0, 0.435), vec2<f32>(0.105, 0.09))));
    d = min(d, acBox(q - vec2<f32>(0.33, -0.33), vec2<f32>(0.10, 0.20)));
  } else if (kind == 4) {
    d = min(d, min(acBox(q - vec2<f32>(0.0, -0.32), vec2<f32>(0.37, 0.30)), acBox(q - vec2<f32>(0.0, -0.07), vec2<f32>(0.41, 0.085))));
    let lp = vec2<f32>(abs(q.x) - 0.19, q.y - 0.18);
    d = min(d, abs(length(vec2<f32>(lp.x * 0.80 + lp.y * 0.55, (lp.y * 0.80 - lp.x * 0.55) * 1.9)) - 0.15) - 0.04);
  } else {
    let turn = max(abs(cos(t * 0.8 + h * 20.0)), 0.10);
    let to = q - vec2<f32>(0.035 * sin(t * 1.1 + h * 5.0), 0.02);
    d = min(d, min(acStar(to / vec2<f32>(turn, 1.0), 0.46, 0.19) * turn, acSeg(to, vec2<f32>(0.0, 0.42), vec2<f32>(0.0, 1.1)) - 0.010));
  }
  return acIn(d, e);
}

// Light that comes through the card of a door which is being warmed from behind.
// r = place on the door in half-heights, touch = the pointer in the same units.
fn acThrough(r: vec2<f32>, touch: vec2<f32>, kind: i32, h: f32, t: f32) -> vec3<f32> {
  // The flame behind is never still, so the shadow sways and swells a little.
  let sway = vec2<f32>(0.022 * sin(t * 2.3 + h * 9.0) + 0.012 * sin(t * 5.1), 0.010 * sin(t * 3.7 + h * 5.0));
  let q = (r + sway) * (0.97 + 0.015 * sin(t * 4.3 + h * 3.0));
  let shade = acShade(q, kind, h, t, 0.045);
  let to = r - touch;
  let near = exp(-dot(to, to) * 0.55);
  let core = exp(-dot(r - vec2<f32>(0.0, 0.05), r - vec2<f32>(0.0, 0.05)) * 0.9);
  // Card is pulp: it lets light through unevenly.
  let pulp = 0.78 + 0.34 * acNoise(r * 26.0) + 0.12 * acNoise(r * 90.0);
  return mix(vec3<f32>(1.0, 0.36, 0.080), vec3<f32>(1.0, 0.66, 0.27), core) * (0.20 + 0.95 * core) * (1.0 - 0.92 * shade) * pulp * (0.45 + 0.75 * near);
}

struct AcFlap {
  cover: f32,
  s: f32,        // 0 at the hinge, 1 at the free edge
  v: f32,        // -1 .. 1 up the door
  front: bool,
  high: f32,     // height above the card, in door widths
};

// Where the sight line through p meets a door that has swung by a. e = half a pixel.
fn acFlapAt(p: vec2<f32>, id: vec2<i32>, a: f32, g: AcGrid, e: f32) -> AcFlap {
  var f: AcFlap;
  f.cover = 0.0;
  let mid = acMid(id, g);
  let w = 2.0 * g.half1.x;
  let far = AC_CAM * w;
  // The viewer stands in front of each door, and a little toward the middle of the card.
  let eye = mid * 0.86;
  let x = p.x - eye.x;
  let hx = mid.x - g.half1.x - eye.x;
  let c = cos(a);
  let s1 = sin(a);
  let den = far * c + x * s1;
  if (abs(den) < 1e-4 * far) { return f; }
  let s = far * (x - hx) / den;
  let z = s * s1;
  if (z > far * 0.8) { return f; }
  let k = far / (far - z);
  let y = eye.y + (p.y - eye.y) / k - mid.y;
  // Screen distance to the nearest edge.
  let dsdx = abs(far * (far * c + hx * s1)) / (den * den);
  let ds = min(s, w - s) / max(dsdx, 1e-4);
  let dy = (g.half1.y - abs(y)) * k;
  f.cover = smoothstep(-e, e, min(ds, dy));
  f.s = clamp(s / w, 0.0, 1.0);
  f.v = clamp(y / g.half1.y, -1.0, 1.0);
  // The front looks along (-sin a, cos a); the viewer is at (0, far).
  f.front = -s1 * (0.0 - (hx + s * c)) + c * (far - z) > 0.0;
  f.high = max(z / w, 0.0);
  return f;
}

// A door's front: the painting under a wash of colour, a printed frame, and the number.
// r = place on the door in half-heights, at = the same place on the card.
// leaf: xy = toward the light, as long as it is strong, z = how far the number has turned to gold.
fn acFront(under: vec3<f32>, r: vec2<f32>, at: vec2<f32>, g: AcGrid, n: i32, h: f32, ew: f32, leaf: vec3<f32>) -> vec3<f32> {
  var washes = array<vec3<f32>, 5>(vec3<f32>(0.36, 0.022, 0.030), vec3<f32>(0.024, 0.135, 0.075), vec3<f32>(0.47, 0.270, 0.055), vec3<f32>(0.045, 0.110, 0.235), vec3<f32>(0.56, 0.430, 0.250));
  let wash = washes[i32(floor(h * 4.999))];
  let grain = 0.80 + 0.35 * acNoise(at * vec2<f32>(20.0, 95.0));
  let size = vec2<f32>(g.half1.x / g.half1.y, 1.0) - 0.13;
  let gold = vec3<f32>(0.72, 0.52, 0.21) * grain;
  var c = mix(under * (0.35 + 1.1 * wash), wash * grain, 0.76);
  c = mix(c, gold, acIn(abs(acBox(r, size)) - 0.016, ew) * 0.85);
  c = mix(c, gold, acIn(length(abs(r) - size) - 0.050, ew));
  let pen = acNumber((r - vec2<f32>(0.0, 0.02)) / 0.33, n) * 0.33;
  c = mix(c, wash * 0.16, acIn(pen - 0.108, ew + 0.012) * 0.80);
  var ink = vec3<f32>(0.90, 0.79, 0.57);
  if (leaf.z > 0.0 && pen < 0.12) {
    // Stamped foil: the stroke is a low ridge, so one flank faces the lamp and the other does not.
    let power = length(leaf.xy);
    let toLamp = leaf.xy / max(power, 1e-4);
    let step1 = acNumber((r + toLamp * 0.012 - vec2<f32>(0.0, 0.02)) / 0.33, n) * 0.33;
    let faces = clamp((step1 - pen) / 0.012, -1.0, 1.0) * smoothstep(0.004, 0.034, pen);
    let crinkle = acNoise(at * 330.0) - 0.5;
    let shine = clamp(0.42 + 0.58 * faces + 0.30 * crinkle, 0.0, 1.4);
    let gilt = vec3<f32>(0.98, 0.60, 0.150) * (0.34 + (0.26 + 2.1 * shine * shine) * power) + vec3<f32>(1.0, 0.86, 0.55) * pow(shine, 7.0) * power * 1.1;
    ink = mix(ink, gilt, leaf.z);
  }
  return mix(c, ink, acIn(pen - 0.060, ew));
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
  let halfW = 0.5 * aspect;
  let px = 1.0 / max(dimsF.y, 1.0);
  let e = px * 0.75;
  let t = u.config.x;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);

  let g = acLayout(aspect, clamp(u.zoom_params.x, 0.0, 1.0));
  let paceP = clamp(u.zoom_params.y, 0.0, 1.0);
  let lampP = clamp(u.zoom_params.z, 0.0, 1.0);
  let glitterP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.5));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - AC_MAGIC) < 0.01;
  // Under half-float storage a repeated time can read back a hair late: that is no time at all.
  let step1 = fract(fract(t) - s0.x + 1.0);
  let dt = select(0.0, min(step1, 0.1), live && step1 < 0.9);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(1.5)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.4, 2.5, 5.0), vec3<f32>(18.0, 9.0, 22.0), bands > s1.xyz)));
  let s2 = select(vec4<f32>(0.13, 0.0, 0.0, 0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0, 1.0, 209.0, 8.0)), live);
  let s3 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3, 0), 0), vec4<f32>(0.0), vec4<f32>(1.5)), live);
  let ptrNow = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let was = clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0));
  let ptr = select(ptrNow, mix(was, ptrNow, 1.0 - exp(-dt * 14.0)), live);
  let moving = select(0.0, smoothstep(0.003, 0.02, length(ptrNow - was)), live);
  let held = s3.y + (select(0.0, 1.0, down) - s3.y) * (1.0 - exp(-dt * 8.0));
  // Doors lose interest in a pointer that has not moved for a while.
  let active1 = clamp(max(s1.w * exp(-dt * 0.35), max(moving, held)), 0.0, 1.0);
  let hoverId = clamp(vec2<i32>(floor((ptr - g.low) / g.pitch)), vec2<i32>(0), vec2<i32>(g.cols - 1, g.rows - 1));

  // One slow phase runs the calendar; doors open on whole multiples of it, so it wraps unseen.
  let phase = fract(s2.x + s2.y + dt * mix(0.004, 0.034, paceP));
  // A beat, or a long quiet, moves the light on to the next numbers.
  let slow = s3.x + (bands.x - s3.x) * (1.0 - exp(-dt * 1.4));
  let beat = (bands.x > slow + 0.10 && s2.w > 0.24) || s2.w > 3.2;
  let stepNow = select(s2.z, (s2.z + 1.0) % 210.0, beat);
  let since = select(min(s2.w + dt, 8.0), 0.0, beat);

  // ── Which door is this pixel at, and which doors swing over it?
  let id = vec2<i32>(floor((p - g.low) / g.pitch));
  let mid = acMid(id, g);
  let a0 = acDoor(id, g, live);
  let q = p - mid;
  let hole = acBox(q, g.half1);
  let inHole = acInside(id, g);
  let lampK = mix(0.35, 1.85, lampP) * (1.0 + 0.45 * env.y);

  // The numbers turn to gold as the mids rise.
  let gild = smoothstep(0.03, 0.35, env.y);
  var lampDir = vec2<f32>(-0.22, 0.28);

  // Warm light that falls out of open boxes on to the card, and out of the seams of glowing doors.
  var spill = 0.0;
  var seam = 0.0;
  for (var j = -1; j <= 1; j++) {
    for (var i = -1; i <= 1; i++) {
      let k = id + vec2<i32>(i, j);
      if (!acInside(k, g)) { continue; }
      let a = acDoor(k, g, live);
      let d = max(acBox(p - acMid(k, g), g.half1), 0.0) / g.pitch.y;
      spill += smoothstep(0.05, 1.1, a) * exp(-d * 6.5);
      if (gild > 0.0 && (i != 0 || j != 0)) {
        let way = (acMid(k, g) - mid) / g.pitch.y;
        lampDir += way / max(dot(way, way), 0.2) * smoothstep(0.05, 1.1, a) * 0.85;
      }
      let n = acNum(k, g);
      let turnNow = select(0.0, 1.0, (n + i32(stepNow)) % 5 == 0);
      let turnWas = select(0.0, 1.0, (n + i32(stepNow) + 4) % 5 == 0);
      let on = mix(turnWas * exp(-since * 3.2), 1.0, turnNow * smoothstep(0.0, 0.10, since));
      let edge = abs(acBox(p - acMid(k, g), g.half1)) / g.pitch.y;
      seam += on * (exp(-edge * edge * 5200.0) * 1.3 + 0.42 * exp(-edge * 13.0)) * (1.0 - smoothstep(0.05, 0.6, a));
    }
  }
  let seamLit = seam * (0.16 + 1.25 * env.x) * lampK;

  // ── The card, with this door's front if it is shut. Fronts and card share the painting.
  let open1 = smoothstep(0.012, 0.030, a0);
  var col = vec3<f32>(0.0);
  let key = 0.62 + 0.16 * smoothstep(-0.6, 0.6, p.y - p.x * 0.5);
  let num = acNum(id, g);
  let h = acHash(vec2<f32>(id) + 77.0);
  let boxed = inHole && hole < e;
  let boxCover = select(0.0, smoothstep(e, -e, hole) * open1, boxed);
  if (boxCover < 0.999) {
    var c = acPaint(p, halfW, px);
    // The printed border.
    let rim = min(halfW - abs(p.x), 0.5 - abs(p.y));
    let band = smoothstep(0.036 + e, 0.036 - e, rim);
    let along = select(p.x, p.y, halfW - abs(p.x) < 0.5 - abs(p.y));
    let bead = length(vec2<f32>((fract(along / 0.030) - 0.5) * 0.030, rim - 0.018));
    var trim = vec3<f32>(0.36, 0.022, 0.030) * (0.85 + 0.3 * acNoise(p * 60.0));
    trim = mix(trim, vec3<f32>(0.86, 0.78, 0.62), acIn(bead - 0.0062, e));
    trim = mix(trim, vec3<f32>(0.74, 0.46, 0.13), smoothstep(0.0034 + e, 0.0034, abs(rim - 0.034)));
    c = mix(c, trim, band);
    col = c * key;
  }

  // Flaps: own door, the one to the right swinging over, and their upper and lower neighbours.
  var shadow = 0.0;
  var flap: AcFlap;
  flap.cover = 0.0;
  var flapId = id;
  var flapA = 0.0;
  for (var j = -1; j <= 1; j++) {
    for (var i = 0; i <= 1; i++) {
      let k = id + vec2<i32>(i, j);
      let a = acDoor(k, g, live);
      if (a < 0.012) { continue; }
      let f = acFlapAt(p, k, a, g, e);
      if (f.cover > 0.0 && (f.cover > flap.cover || f.high > flap.high)) {
        flap = f;
        flapId = k;
        flapA = a;
      }
      // Its shadow falls down and to the right, wider the higher the door stands.
      let lift = sin(a) * g.half1.x;
      let sh = acFlapAt(p + vec2<f32>(-0.30, 0.42) * lift, k, min(a, 1.45 + 0.25 * a), g, e + lift * 0.16);
      shadow = max(shadow, sh.cover * smoothstep(0.0, 0.35, a));
    }
  }

  // A shut door wears its front on the card.
  if (boxed && open1 < 0.5) {
    let r = q / g.half1.y;
    col = mix(col, acFront(col / key, r, q + mid, g, num, h, e / g.half1.y, vec3<f32>(lampDir, gild)) * key, smoothstep(e, -e, hole));
  }
  // The die-cut, with small bridges of card left at intervals and a crease for the hinge.
  if (inHole) {
    let cut = smoothstep(px * 1.1 + 0.0010, 0.0004, abs(hole));
    let upright = abs(q.x) / g.half1.x > abs(q.y) / g.half1.y;
    let run = select(p.x, p.y, upright);
    let hinge = select(0.0, 1.0, upright && q.x < 0.0);
    let bridge = mix(smoothstep(0.10, 0.20, abs(fract(run / 0.028) - 0.5)), 0.35, hinge);
    col *= 1.0 - 0.72 * cut * bridge;
    // The beat pushes from behind. The free edges lift by a hair, and light finds the holes.
    if (env.x > 0.0 && open1 < 0.5) {
      let push1 = env.x * (0.45 + 0.75 * acHash(vec2<f32>(id) + 91.0));
      let under = acBox(q - vec2<f32>(0.011, -0.013) * push1, g.half1);
      let past = smoothstep(-px, px + 0.0006, hole);
      col *= 1.0 - 0.66 * min(push1, 1.0) * past * smoothstep(0.0075, -0.0015, under);
      let hot = smoothstep(px * 1.2 + 0.0016, 0.0, abs(hole - 0.0004)) * smoothstep(0.17, 0.30, abs(fract(run / 0.028) - 0.5)) * (1.0 - hinge);
      col += AC_LAMP * (hot * 1.10 + 0.10 * exp(-abs(hole) / 0.0065) * (1.0 - hinge)) * min(push1, 1.2) * lampK;
    }
  }
  col *= 1.0 - 0.60 * shadow;
  col += (col + 0.010) * AC_LAMP * spill * lampK * 0.95;
  // The lamp-lit box.
  if (boxCover > 0.001) {
    let burn = smoothstep(0.05, 1.1, a0) * lampK * 0.62 + 0.05;
    let boxCol = acScene(q / g.half1.y, g.half1.x / g.half1.y, (num * 5 + 1) % 6, h, burn, t, e / g.half1.y);
    col = mix(col, boxCol * (1.0 - 0.30 * shadow), boxCover);
  }
  col += AC_LAMP * seamLit * (1.0 - boxCover);
  // The pointer warms the shut door that it is nearest to, from behind.
  let warm = smoothstep(0.03, 0.30, active1) * lampK;
  let touch = (ptr - acMid(hoverId, g)) / g.half1.y;
  let onFlap = flap.cover > 0.0 && flap.front && all(flapId == hoverId);
  let onCard = boxed && open1 < 0.5 && all(id == hoverId);
  var through = vec3<f32>(0.0);
  if (warm > 0.0 && (onFlap || onCard)) {
    let at = select(q, vec2<f32>(flap.s * 2.0 - 1.0, flap.v) * g.half1, onFlap) / g.half1.y;
    through = acThrough(at, touch, (acNum(hoverId, g) * 5 + 1) % 6, acHash(vec2<f32>(hoverId) + 77.0), t) * warm * 2.3;
    // Pale ink and pale card let no more through than the darker washes do.
    if (onCard) { col += through * (0.10 + min(col, vec3<f32>(0.28))); }
  }
  var depth = mix(0.42, 0.18, boxCover);

  // The flap on top.
  if (flap.cover > 0.0) {
    let r = vec2<f32>(flap.s * 2.0 - 1.0, flap.v) * g.half1 / g.half1.y;
    let at = acMid(flapId, g) + r * g.half1.y;
    let ew = e / g.half1.y;
    let wideK = g.half1.x / g.half1.y;
    var face: vec3<f32>;
    if (flap.front) {
      face = acFront(acPaint(at, halfW, px), r, at, g, acNum(flapId, g), acHash(vec2<f32>(flapId) + 77.0), ew, vec3<f32>(-0.26, 0.33, gild));
    } else {
      // The back: cream board with a printed star, lit by the lamp it was hiding.
      let grain = 0.90 + 0.14 * acNoise(at * 180.0);
      face = vec3<f32>(0.50, 0.41, 0.29) * grain;
      let sd = acStar(vec2<f32>(-r.x, r.y), 0.44, 0.18);
      face = mix(face, vec3<f32>(0.46, 0.075, 0.050) * grain, max(acIn(abs(sd) - 0.022, ew), 0.45 * acIn(sd, ew)));
      face = mix(face, vec3<f32>(0.46, 0.075, 0.050) * grain, acIn(abs(acBox(r, vec2<f32>(wideK, 1.0) - 0.12)) - 0.012, ew));
    }
    // Turned to the key light when shut, away from it as it opens; the lamp takes over.
    let toKey = clamp(0.88 * cos(flapA) + 0.42 * sin(flapA), 0.0, 1.2);
    let bounce = smoothstep(0.05, 1.1, flapA) * lampK * select(1.05 * (1.15 - 0.70 * flap.s), 0.12, flap.front);
    var lit = face * (0.30 + 0.72 * toKey) * key + face * AC_LAMP * bounce;
    if (warm > 0.0 && onFlap) { lit += through * (0.10 + min(face, vec3<f32>(0.28))) * (1.0 - smoothstep(0.55, 1.2, flapA)); }
    lit = mix(lit, vec3<f32>(0.62, 0.53, 0.38), smoothstep(0.985, 1.0, flap.s) * 0.5);
    col = mix(col, lit, flap.cover);
    depth = mix(depth, 0.45 + 0.42 * clamp(flap.high, 0.0, 1.2), flap.cover);
  }

  // ── Powder snow: caps on the ledges of shut doors, a drift at the foot of the frame.
  let powder = vec3<f32>(0.62, 0.69, 0.82) * (0.62 + 0.38 * key) + AC_LAMP * (spill * 0.55 + seamLit * 0.30) * lampK;
  let lies = acLedge(id, g, live);
  if (lies > 0.0 && abs(q.x) < g.half1.x + 0.004) {
    let ends = smoothstep(0.0, 0.020, g.half1.x + 0.002 - abs(q.x));
    let high = 0.0165 * lies * ends * (0.40 + 0.85 * acNoise(vec2<f32>(p.x * 34.0, f32(id.y) * 7.0)) + 0.25 * acNoise(vec2<f32>(p.x * 120.0, 3.0)));
    let y = q.y - g.half1.y + 0.0022;
    let cap = smoothstep(-e, e, y) * smoothstep(e, -e, y - high) * (1.0 - flap.cover) * smoothstep(0.12, 0.03, a0);
    // It hangs over a little, and shades the door under it.
    col *= 1.0 - 0.40 * lies * ends * smoothstep(-0.010, 0.0, y) * smoothstep(e, -e, y) * (1.0 - flap.cover);
    col = mix(col, powder * (0.72 + 0.40 * smoothstep(0.0, max(high, 1e-4), y)), cap);
  }
  if (s3.z > 0.0) {
    let foot = p.y + 0.5 - 0.034;
    let heap = 0.55 + 0.80 * acNoise(vec2<f32>(p.x * 9.0, 2.0)) + 0.30 * acNoise(vec2<f32>(p.x * 45.0, 5.0)) + 1.5 * smoothstep(halfW - 0.16, halfW - 0.02, abs(p.x));
    let high = 0.0170 * s3.z * heap;
    let drift = smoothstep(-e, e, foot) * smoothstep(e, -e, foot - high) * smoothstep(-e, e, halfW - 0.034 - abs(p.x));
    col = mix(col, powder * (0.66 + 0.42 * smoothstep(0.0, max(high, 1e-4), foot)), drift * (1.0 - flap.cover));
  }
  // A door that swings open tips its ledge off, and the powder sifts down past the one below.
  var sift = 0.0;
  for (var j = 0; j <= 1; j++) {
    let k = id + vec2<i32>(0, j);
    let had = acLedge(k, g, live);
    if (had <= 0.0) { continue; }
    let loose = had * smoothstep(0.03, 0.30, acDoor(k, g, live));
    if (loose <= 0.0) { continue; }
    let to = p - acMid(k, g) - vec2<f32>(0.0, g.half1.y);
    let fell = -to.y / g.pitch.y;
    let side = smoothstep(g.half1.x * 1.04, g.half1.x * 0.86, abs(to.x + 0.004 * sin(to.y * 60.0 + t * 2.0)));
    sift += loose * side * smoothstep(-0.01, 0.03, fell) * exp(-fell * 1.5) * smoothstep(1.45, 1.0, fell);
  }
  if (sift > 0.0) {
    // The clock wraps where the pattern repeats.
    for (var k = 0; k < 2; k++) {
      let fk = f32(k);
      let sc = vec2<f32>(210.0 - 60.0 * fk, 84.0 - 26.0 * fk);
      let at = vec2<f32>(p.x + 0.0025 * sin(p.y * 50.0 + t * 1.7 + fk), p.y) * sc + vec2<f32>(0.0, fract(t * (0.105 + 0.040 * fk)) * 128.0);
      let gi = vec2<f32>(floor(at.x), floor(at.y) - 128.0 * floor(floor(at.y) / 128.0));
      let gh1 = acHash(gi + 300.0 + fk * 40.0);
      let off = (fract(at) - 0.3 - 0.4 * vec2<f32>(fract(gh1 * 57.0), fract(gh1 * 131.0))) / sc;
      let grain = smoothstep(0.0011 + px * 0.6, 0.0002, length(off * vec2<f32>(1.0, 0.30))) * step(0.62, gh1);
      col += powder * grain * min(sift, 1.0) * (0.35 + 0.75 * fract(gh1 * 211.0));
    }
    col += powder * 0.10 * min(sift, 1.0);
  }

  // ── Mica glitter on the painted snow and the stars.
  let gg = p * 150.0;
  let gi = floor(gg);
  let gh = acHash(gi + 200.0);
  if (gh > 0.80 && boxCover < 0.5 && glitterP > 0.0) {
    let gd = length(fract(gg) - 0.5) / 150.0;
    let face1 = pow(0.5 + 0.5 * sin(gh * 400.0 + t * (0.5 + gh) + dot(ptr, vec2<f32>(9.0, 7.0))), 14.0);
    let on = acIn(gd - 0.0011, px) * (0.05 + 3.0 * face1 * (1.0 + 1.6 * env.z));
    col += vec3<f32>(1.0, 0.94, 0.82) * on * glitterP * (0.05 + dot(col, vec3<f32>(0.9))) * (1.0 - flap.cover);
  }

  let vig = p / vec2<f32>(max(aspect, 0.6), 1.0);
  col *= 1.0 - 0.38 * smoothstep(0.12, 0.50, dot(vig, vig));

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = acAces(hdr * 0.92);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Board is solid. An open box is as solid as it is bright.
  let alpha = clamp(mix(0.96, 0.62 + 0.9 * lum, boxCover * (1.0 - flap.cover)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  // ── State for the next frame.
  var stored = vec4<f32>(0.0);
  // Treble shakes the powder down. In quiet it wastes away.
  let dusting = smoothstep(0.03, 0.35, env.z);
  if (coord.y == 0) {
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), AC_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, active1);
    } else if (coord.x == 2) {
      let hi = floor(phase * 256.0) / 256.0;
      stored = vec4<f32>(hi, phase - hi, stepNow, since);
    } else if (coord.x == 3) {
      stored = vec4<f32>(slow, held, clamp(s3.z + dt * (0.17 * dusting - 0.030), 0.0, 1.0), 0.0);
    }
  } else {
    let me = vec2<i32>(coord.x, coord.y - 1);
    if (acInside(me, g)) {
      var d = vec4<f32>(0.0);
      if (live) {
        d = clamp(textureLoad(dataTextureC, coord, 0), vec4<f32>(0.0, -12.0, 0.0, 0.0), vec4<f32>(AC_WIDE + 0.3, 12.0, 8.0, 1.0));
      }
      let h1 = acHash(vec2<f32>(me) + 31.0);
      let h2 = acHash(vec2<f32>(me) + 53.0);
      let beatOf = fract(phase * (2.0 + floor(h2 * 3.0)) + h1);
      var hold = max(d.z - dt, 0.0);
      // A click on this door keeps it open for a while.
      let n = min(u32(u.config.y), 50u);
      for (var i = 0u; i < n; i++) {
        let start = u.ripples[i].z;
        let age = t - start;
        if (start <= 0.0 || age < 0.0 || age > 0.35) { continue; }
        let at = (genRippleUv(i) - 0.5) * vec2<f32>(aspect, 1.0);
        if (all(vec2<i32>(floor((at - g.low) / g.pitch)) == me)) {
          // One that is open already rocks on its hinge.
          if (hold < 6.0 && d.x > 1.2) { d.y -= 7.0; }
          hold = 6.5;
        }
      }
      var goal = select(0.0, AC_WIDE, beatOf < 0.27 || hold > 0.0);
      if (all(me == hoverId)) {
        let nudge = (0.34 + 0.05 * sin(t * 5.0) + 0.45 * held) * smoothstep(0.03, 0.30, active1);
        goal = max(goal, nudge);
      }
      // Cold start: doors already where their beat has them.
      if (!live) { d.x = goal; }
      // It flies open, and eases shut.
      let stiff = select(9.0, 30.0, goal > d.x);
      var a = d.x;
      var v = d.y;
      for (var i = 0; i < 4; i++) {
        v += (stiff * (goal - a) - select(5.2, 6.4, goal > d.x) * v) * dt * 0.25;
        a += v * dt * 0.25;
        if (a < 0.0) {
          a = 0.0;
          v = -0.28 * v;
        }
      }
      if (goal <= 0.0 && a < 0.006 && abs(v) < 0.05) {
        a = 0.0;
        v = 0.0;
      }
      // Its ledge fills while it is shut, and empties in a couple of seconds once it swings.
      let gain = select(0.0, 0.24 * dusting * (0.6 + 0.8 * h2) - 0.030, a < 0.03);
      let ledge = clamp(d.w * exp(-dt * 1.25 * smoothstep(0.03, 0.30, a)) + dt * select(-0.05, gain, a < 0.03), 0.0, 1.0);
      stored = vec4<f32>(min(a, AC_WIDE + 0.3), v, hold, ledge);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
