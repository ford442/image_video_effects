// ═══════════════════════════════════════════════════════════════════
//  Wrapping Paper Foil Crinkle
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Ideas: crumpled foil as flat facets at three sizes, each a plane with its own tilt, so a
//         facet lights up all at once; a crease holds every normal between its two
//         facets, so it glints exactly when a light lies between them, and valleys
//         stay dark; five coloured strip lights slide over the room the foil mirrors;
//         the print (snowflakes, stars, firs, dots) is inked in metal and matte and
//         bends with the paper; the pointer presses a dent that whole facets lean into
//         and that relaxes when it leaves; a click pops a star of folds, and each facet
//         lets go of it in its own time.
//         Second pass, all of it at rest in silence: music draws a satin ribbon across the
//         sheet both ways, whole facets lean in to the trough it pulls and the bass pulls
//         it tighter; mids rake a strip of clear tape that holds the crumple flat and
//         mirrors the lamps harder; holding tears the nearest corner loose and curls it
//         over to its pale paper backing; three fronts, one for each band, cross the
//         sheet and light bare facets one whole plane at a time
//  A packing: raw. Rows 1 and up: xy = tilt pressed into the paper -2..2, z = how hard it is
//         pressed 0..1, w = 0. Row 0 = state: 0 = (fract time, magic, eased pointer x, y),
//         1 = (eased bass, mids, treble, picture seen 0..1), 2 = (eased hold, a picture
//         has been seen, probe phase 0..15, pointer activity 0..1), 3 = (music 0..1, how far
//         the corner is torn 0..1, which corner 0..3, 0).
// ═══════════════════════════════════════════════════════════════════
//  With a picture bound, the picture is what the paper is printed with, and the motifs go
//  over it as thin gold. With none (or a black one) the paper is crimson foil. Drawing
//  is done in screen space, centred, y up, in screen heights. Storage row 0 is the
//  screen bottom until a picture has been seen and the top from then on.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const WP_TAU: f32 = 6.28318530718;
const WP_MAGIC: f32 = 3.8125;
const WP_CLICKS: u32 = 5u;
const WP_LAMPS: i32 = 5;

fn wpAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The scene value that the tone curve maps back to y, so the picture keeps its tones.
fn wpUnAces(y: vec3<f32>) -> vec3<f32> {
  let c = clamp(y, vec3<f32>(0.0), vec3<f32>(0.97));
  let a = 2.51 - 2.43 * c;
  let b = 0.03 - 0.59 * c;
  return (sqrt(b * b + 0.56 * a * c) - b) / (2.0 * a);
}

fn wpHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn wpHash2(p: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(wpHash(p + 11.0), wpHash(p + 47.0));
}

fn wpNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = wpHash(i);
  let b = wpHash(i + vec2<f32>(1.0, 0.0));
  let c = wpHash(i + vec2<f32>(0.0, 1.0));
  let d = wpHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

// Brightest of an n x n lattice over the source; at = the sample's place in its cell.
fn wpProbe(n: i32, at: vec2<f32>) -> f32 {
  var hit = 0.0;
  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      let o = (vec2<f32>(f32(i), f32(j)) + at) / f32(n);
      hit = max(hit, dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0)));
    }
  }
  return hit;
}

// Everything a facet needs to know to work out its own tilt.
struct WpPaper {
  dims: vec2<f32>,
  t: f32,
  pictured: bool,
  live: bool,
  shimmer: f32,
  env: vec3<f32>,
  clicks: u32,
  ribbon: f32,        // how far the ribbon has been drawn across, 0 = not there
  tight: f32,         // how hard it is pulled
};

fn wpToUv(p: vec2<f32>, w: WpPaper) -> vec2<f32> {
  let x = p.x * w.dims.y / max(w.dims.x, 1.0) + 0.5;
  return vec2<f32>(x, select(p.y + 0.5, 0.5 - p.y, w.pictured));
}

// Tilt that clicks have popped into the paper at c. h = the facet's own hash.
fn wpPop(c: vec2<f32>, h: f32, w: WpPaper) -> vec2<f32> {
  var g = vec2<f32>(0.0);
  let aspect = w.dims.x / max(w.dims.y, 1.0);
  for (var i = 0u; i < min(w.clicks, WP_CLICKS); i++) {
    let ri = w.clicks - 1u - i;
    let start = u.ripples[ri].z;
    let age = w.t - start;
    if (start <= 0.0 || age < 0.0 || age > 6.0) { continue; }
    let to = c - (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    let d = length(to);
    if (d > 0.52) { continue; }
    // The snap runs outward, overshoots, and every facet lets go at its own pace.
    let since = age - d * 0.30;
    if (since <= 0.0) { continue; }
    let snap = (1.0 - exp(-since * 26.0)) * (1.0 + 0.7 * exp(-since * 7.0) * cos(since * 34.0));
    let hold = exp(-since * (0.55 + 1.5 * h)) * smoothstep(6.0, 4.6, age);
    let n = to / max(d, 1e-4);
    let turn = atan2(n.y, n.x) / WP_TAU + 0.5;
    let folds = 14.0;
    let k = floor(fract(turn + 0.013 * f32(ri)) * folds);
    let side = 1.0 - 2.0 * (k - 2.0 * floor(k * 0.5));
    let reach = exp(-d * d / 0.030) * smoothstep(0.0, 0.03, d);
    g += (vec2<f32>(-n.y, n.x) * side * 0.46 - n * 0.24) * reach * snap * hold;
  }
  return g;
}

// Puckers that run out from a point where the paper gives way. to = place from that point.
// xy = tilt, z = ridge line, w = valley line, all in proportion to amp.
fn wpPucker(to: vec2<f32>, amp: f32, size: f32, seed: f32, px: f32) -> vec4<f32> {
  let d = length(to);
  if (amp < 0.004 || d > size * 2.4) { return vec4<f32>(0.0); }
  let n = to / max(d, 1e-4);
  // Folds wander as they run out, and are not evenly spaced.
  let wander = 0.050 * (wpNoise(vec2<f32>(d * 24.0, seed)) - 0.5);
  let turn = fract(atan2(n.y, n.x) / WP_TAU + 0.5 + wander + fract(seed * 0.37));
  let folds = 12.0;
  let a = turn * folds + 0.32 * sin(turn * WP_TAU * 3.0 + seed);
  let k = floor(a);
  let f = a - k;
  let side = 1.0 - 2.0 * (k - 2.0 * floor(k * 0.5));
  let r = d / size;
  let reach = exp(-r * r * 1.1) * smoothstep(0.0, 0.10, r);
  let sector = d * WP_TAU / folds;
  let wide = max(px * 1.4, 0.0016);
  // From an even fold to the next the paper rises, then it falls: ridges and valleys take turns.
  let toLow = f * sector;
  let toHigh = (1.0 - f) * sector;
  let ridge = smoothstep(wide * 1.6, wide * 0.2, select(toLow, toHigh, side > 0.0));
  let valley = smoothstep(wide * 1.6, wide * 0.2, select(toHigh, toLow, side > 0.0));
  let flat1 = smoothstep(0.0, wide, min(toLow, toHigh));
  return vec4<f32>((vec2<f32>(-n.y, n.x) * side * 0.60 * flat1 - n * 0.22) * reach * amp, vec2<f32>(ridge, valley) * reach * amp);
}

// The puckers of recent clicks, popped out with a snap and relaxing.
fn wpPuckers(p: vec2<f32>, px: f32, w: WpPaper) -> vec4<f32> {
  var sum = vec4<f32>(0.0);
  let aspect = w.dims.x / max(w.dims.y, 1.0);
  for (var i = 0u; i < min(w.clicks, WP_CLICKS); i++) {
    let ri = w.clicks - 1u - i;
    let start = u.ripples[ri].z;
    let age = w.t - start;
    if (start <= 0.0 || age < 0.0 || age > 6.0) { continue; }
    let to = p - (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    let since = age - length(to) * 0.30;
    if (since <= 0.0) { continue; }
    let snap = (1.0 - exp(-since * 26.0)) * (1.0 + 0.7 * exp(-since * 7.0) * cos(since * 34.0));
    sum += wpPucker(to, snap * exp(-since * 0.75) * smoothstep(6.0, 4.6, age), 0.150, fract(start) * 40.0, px);
  }
  return sum;
}

// ── The ribbon ──────────────────────────────────────────────────────
const WP_BAND: f32 = 0.0225;           // half its width

// Place on one of its two bands: x = across, y = along, z = how far the band has run past here.
fn wpBand(p: vec2<f32>, second: bool, w: WpPaper) -> vec3<f32> {
  let aspect = w.dims.x / max(w.dims.y, 1.0);
  let a = select(1.655, 0.075, second);
  let d = vec2<f32>(cos(a), sin(a));
  let to = p - vec2<f32>(-0.25 * aspect, -0.13);
  let along = dot(to, d);
  let half1 = select(0.75, 0.80 * aspect + 0.1, second);
  let head = mix(-half1, half1, smoothstep(0.0, 1.0, w.ribbon));
  return vec3<f32>(dot(to, vec2<f32>(d.y, -d.x)), along, head - along);
}

// The way a band runs, and the way across it.
fn wpBandDir(second: bool) -> vec4<f32> {
  let a = select(1.655, 0.075, second);
  return vec4<f32>(cos(a), sin(a), sin(a), -cos(a));
}

// How the paper leans in to the trough that the ribbon pulls into it.
fn wpTrough(c: vec2<f32>, w: WpPaper) -> vec2<f32> {
  var g = vec2<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let b = wpBand(c, k == 1, w);
    if (abs(b.x) > 0.30) { continue; }
    let dir = wpBandDir(k == 1);
    let bite = exp(-abs(b.x) / 0.058) * smoothstep(-0.02, 0.10, b.z);
    g += dir.zw * (b.x / (abs(b.x) + 0.012)) * bite;
  }
  return g * w.tight;
}

// Small puckers that run out from the ribbon's edges. Packed like wpPucker.
fn wpGather(p: vec2<f32>, px: f32, w: WpPaper) -> vec4<f32> {
  var sum = vec4<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let b = wpBand(p, k == 1, w);
    let out1 = abs(b.x) - WP_BAND;
    if (out1 < 0.0 || out1 > 0.11) { continue; }
    let dir = wpBandDir(k == 1);
    let pitch = 0.034;
    let lane = select(3.0, 19.0, b.x > 0.0) + 40.0 * f32(k);
    let a = b.y / pitch + 1.5 * wpNoise(vec2<f32>(b.y * 11.0, lane)) + 0.5 * wpNoise(vec2<f32>(out1 * 40.0, lane + 7.0));
    let i = floor(a);
    let f = a - i;
    let h = wpHash(vec2<f32>(i, lane));
    let side = 1.0 - 2.0 * (i - 2.0 * floor(i * 0.5));
    let reach = (0.25 + 0.75 * h) * exp(-out1 / (0.008 + 0.034 * h * h)) * smoothstep(0.0, 0.06, b.z) * w.tight;
    let wide = max(px * 1.4, 0.0016);
    let low = f * pitch;
    let high = (1.0 - f) * pitch;
    let ridge = smoothstep(wide * 1.6, wide * 0.2, select(low, high, side > 0.0));
    let valley = smoothstep(wide * 1.6, wide * 0.2, select(high, low, side > 0.0));
    sum += vec4<f32>(dir.xy * side * 0.55, ridge * 0.42, valley * 0.55) * reach;
  }
  return sum;
}

// Tilt of one facet: its own crumple, the dent it sits in, pops, and the shimmer of the music.
fn wpTilt(id: vec2<f32>, c: vec2<f32>, amp: f32, layer: f32, w: WpPaper) -> vec2<f32> {
  let h = wpHash2(id + layer * 91.0);
  let a = h.x * WP_TAU;
  var g = vec2<f32>(cos(a), sin(a)) * amp * (0.25 + 0.95 * h.y);
  if (w.live) {
    let at = clamp(vec2<i32>(wpToUv(c, w) * w.dims), vec2<i32>(0, 1), vec2<i32>(w.dims) - vec2<i32>(1));
    let dent = clamp(textureLoad(dataTextureC, at, 0).xyz, vec3<f32>(-2.0), vec3<f32>(2.0));
    // Pressed paper crumples harder as well as leaning in.
    g = g * (1.0 + 1.5 * clamp(dent.z, 0.0, 1.0)) + dent.xy * 0.24 * layer;
  }
  g += wpPop(c, h.y, w) * (0.30 + 0.30 * h.x) * layer;
  if (w.ribbon > 0.0) { g += wpTrough(c, w) * (0.22 + 0.20 * h.x) * layer; }
  let ph = h * 60.0;
  let wob = vec2<f32>(sin(w.t * (0.7 + 0.9 * h.x) + ph.x), cos(w.t * (0.8 + 0.8 * h.y) + ph.y));
  let quick = vec2<f32>(sin(w.t * (4.0 + 5.0 * h.y) + ph.y), sin(w.t * (4.5 + 4.0 * h.x) + ph.x));
  // Each facet listens to one band.
  let hear = select(select(w.env.z, w.env.y, h.x < 0.66), w.env.x, h.x < 0.33);
  return g + (wob * (0.012 + 0.05 * hear) + quick * 0.075 * hear) * w.shimmer * (0.6 + 0.5 * layer);
}

struct WpFacet {
  g: vec2<f32>,       // tilt here, blended over the last pixel before a crease
  other: vec2<f32>,   // tilt of the facet across the nearest crease
  line: f32,          // cover of that crease
  ridge: f32,         // > 0 a ridge, < 0 a valley
  id: f32,
  mid: vec2<f32>,     // where the facet's middle is
};

fn wpFacet(p: vec2<f32>, sc: f32, amp: f32, layer: f32, wide: f32, w: WpPaper) -> WpFacet {
  // Folds run long: the lattice is stretched, and each size is stretched another way.
  let turn = 0.65 + layer * 1.15;
  let cs = vec2<f32>(cos(turn), sin(turn));
  let long1 = select(vec2<f32>(0.52, 1.75), vec2<f32>(0.70, 1.42), layer < 0.5);
  let q = vec2<f32>(dot(p, cs), dot(p, vec2<f32>(-cs.y, cs.x))) * long1 * sc + layer * 17.3;
  let base = floor(q);
  var pts: array<vec2<f32>, 9>;
  var best = 0;
  var bd = 1e9;
  for (var k = 0; k < 9; k++) {
    let cell = base + vec2<f32>(f32(k % 3) - 1.0, f32(k / 3) - 1.0);
    pts[k] = cell + 0.08 + 0.84 * wpHash2(cell + layer * 7.0);
    let e = pts[k] - q;
    let d = dot(e, e);
    if (d < bd) {
      bd = d;
      best = k;
    }
  }
  var near = 1e9;
  var second = best;
  for (var k = 0; k < 9; k++) {
    if (k == best) { continue; }
    let e = pts[k] - q;
    let border = (dot(e, e) - bd) / max(2.0 * length(pts[k] - pts[best]), 1e-3);
    if (border < near) {
      near = border;
      second = k;
    }
  }
  let ua = (pts[best] - layer * 17.3) / sc / long1;
  let ub = (pts[second] - layer * 17.3) / sc / long1;
  let ca = ua.x * cs + ua.y * vec2<f32>(-cs.y, cs.x);
  let cb = ub.x * cs + ub.y * vec2<f32>(-cs.y, cs.x);
  let ga = wpTilt(floor(pts[best]), ca, amp, layer, w);
  let gb = wpTilt(floor(pts[second]), cb, amp, layer, w);
  let across = normalize(pts[second] - pts[best] + vec2<f32>(1e-5, 0.0)) * long1;
  let dist = near / (sc * length(across));
  var f: WpFacet;
  let blend = 0.5 * smoothstep(wide, 0.0, dist);
  // Paper is never quite flat between its folds.
  let bow = (p - ca) * sc * amp * 0.42;
  f.g = mix(ga, gb, blend) + bow;
  f.other = gb + bow;
  f.line = smoothstep(wide * 1.5, wide * 0.25, dist);
  f.ridge = dot(ga - gb, cb - ca) * sc;
  f.id = wpHash(floor(pts[best]) + layer * 131.0);
  f.mid = ca;
  return f;
}

// ── The room that the foil mirrors ──────────────────────────────────
struct WpLamp {
  dir: vec2<f32>,
  at: f32,
  wide: f32,
  col: vec3<f32>,
};

fn wpLamp(i: i32, t: f32, sway: f32, tint: f32) -> WpLamp {
  var l: WpLamp;
  let fi = f32(i);
  let a = 0.55 + fi * 1.21;
  l.dir = vec2<f32>(cos(a), sin(a));
  l.at = 0.95 * sin(t * (0.19 + 0.045 * fi) + fi * 2.3) + sway * sin(t * 0.9 + fi * 1.9);
  l.wide = 0.085 + 0.022 * fi;
  var c = vec3<f32>(1.0, 0.90, 0.72) * 1.8;
  if (i == 1) { c = vec3<f32>(1.0, 0.20, 0.42) * 1.8; }
  if (i == 2) { c = vec3<f32>(0.10, 0.62, 1.0) * 1.7; }
  if (i == 3) { c = vec3<f32>(0.16, 1.0, 0.42) * 1.25; }
  if (i == 4) { c = vec3<f32>(1.0, 0.56, 0.10) * 1.7; }
  l.col = mix(vec3<f32>(dot(c, vec3<f32>(0.30, 0.55, 0.15))) * vec3<f32>(1.05, 1.0, 0.92), c, tint);
  return l;
}

// Mirror direction (xy) of a facet tilted by g, seen from in front of the sheet's middle.
fn wpMirror(g: vec2<f32>, p: vec2<f32>) -> vec2<f32> {
  let n = normalize(vec3<f32>(-g, 1.0));
  let v = normalize(vec3<f32>(-p * 0.55, 1.7));
  return (2.0 * dot(n, v) * n - v).xy;
}

fn wpRoom(r: vec2<f32>, rough: f32, t: f32, sway: f32, tint: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.010, 0.008, 0.018), vec3<f32>(0.115, 0.095, 0.120), smoothstep(-0.7, 0.9, r.y + 0.3 * r.x));
  for (var i = 0; i < WP_LAMPS; i++) {
    let l = wpLamp(i, t, sway, tint);
    let wide = l.wide * (1.0 + 2.2 * rough);
    let x = (dot(r, l.dir) - l.at) / wide;
    let along = dot(r, vec2<f32>(-l.dir.y, l.dir.x));
    c += l.col * (0.72 * exp(-x * x) + 1.5 * exp(-x * x * 10.0)) * exp(-along * along * 1.6) / (1.0 + 1.6 * rough);
  }
  return c;
}

// A crease turns through every tilt between its two sides, and catches each lamp in between.
fn wpGlint(ra: vec2<f32>, rb: vec2<f32>, t: f32, sway: f32, tint: f32) -> vec3<f32> {
  var c = vec3<f32>(0.0);
  for (var i = 0; i < WP_LAMPS; i++) {
    let l = wpLamp(i, t, sway, tint);
    let xa = dot(ra, l.dir) - l.at;
    let xb = dot(rb, l.dir) - l.at;
    let miss = max(min(xa, xb), -max(xa, xb));
    c += l.col * smoothstep(l.wide, -l.wide * 0.3, miss);
  }
  return c;
}

// The lamps in something smooth and clear: thin, hard and nearly white.
fn wpHard(r: vec2<f32>, t: f32, sway: f32, tint: f32) -> vec3<f32> {
  var c = vec3<f32>(0.0);
  for (var i = 0; i < WP_LAMPS; i++) {
    let l = wpLamp(i, t, sway, tint);
    let x = (dot(r, l.dir) - l.at) / l.wide;
    let along = dot(r, vec2<f32>(-l.dir.y, l.dir.x));
    c += mix(l.col, vec3<f32>(1.5), 0.45) * (2.4 * exp(-x * x * 22.0) + 0.30 * exp(-x * x * 1.6)) * exp(-along * along * 1.2);
  }
  return c;
}

// A front runs over the sheet, and each facet that it passes lights up once, as one plane.
fn wpRun(mid: vec2<f32>, id: f32, t: f32, k: i32) -> f32 {
  let fk = f32(k);
  let a = 0.5 + 2.3 * fk;
  let span = 2.9;
  let front = (fract(t * (0.150 + 0.034 * fk) + 0.37 * fk) - 0.5) * span;
  let x = dot(mid, vec2<f32>(cos(a), sin(a))) + 0.10 * (id - 0.5) - front;
  // It rises at once and dies away behind the front.
  return select(exp(-x * x * 900.0), exp(-x / 0.050), x > 0.0) * step(0.42, fract(id * 7.3));
}

// ── The print ───────────────────────────────────────────────────────
fn wpSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

fn wpFlake(q: vec2<f32>) -> f32 {
  let s = WP_TAU / 6.0;
  var a = atan2(q.y, q.x);
  a = abs(a - s * floor(a / s + 0.5));
  let r = length(q);
  let f = vec2<f32>(r * cos(a), r * sin(a));
  var d = wpSeg(f, vec2<f32>(0.03, 0.0), vec2<f32>(0.94, 0.0)) - 0.034;
  d = min(d, wpSeg(f, vec2<f32>(0.42, 0.0), vec2<f32>(0.63, 0.22)) - 0.030);
  d = min(d, wpSeg(f, vec2<f32>(0.66, 0.0), vec2<f32>(0.83, 0.17)) - 0.028);
  d = min(d, wpSeg(f, vec2<f32>(0.25, 0.0), vec2<f32>(0.217, 0.125)) - 0.034);
  return min(d, length(f - vec2<f32>(0.99, 0.0)) - 0.050);
}

fn wpStar(q: vec2<f32>, r: f32, rin: f32) -> f32 {
  let s = WP_TAU / 5.0;
  var a = atan2(q.x, q.y);
  a = abs(a - s * floor(a / s + 0.5));
  let l = length(q);
  let f = vec2<f32>(l * cos(a), l * sin(a));
  let tip = vec2<f32>(r, 0.0);
  let nook = rin * vec2<f32>(cos(s * 0.5), sin(s * 0.5));
  let e = nook - tip;
  let n = normalize(vec2<f32>(e.y, -e.x));
  return dot(f - tip, n);
}

fn wpFir(q: vec2<f32>) -> f32 {
  var d = max(abs(q.x) - 0.075, abs(q.y + 0.80) - 0.14);
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let top = 0.86 - 0.42 * fk;
    let foot = top - 0.62 - 0.05 * fk;
    let half1 = (top - q.y) * (0.56 + 0.10 * fk);
    let scallop = 0.025 * abs(sin(q.x * 15.0));
    d = min(d, max((abs(q.x) - half1) * 0.85, foot + scallop - q.y));
  }
  return d;
}

// x = silver ink (matte), y = gold leaf, z = green foil. Cover 0..1 each.
fn wpPrint(p0: vec2<f32>, size: f32, px: f32) -> vec3<f32> {
  let tilt = 0.20;
  let p = vec2<f32>(p0.x * cos(tilt) - p0.y * sin(tilt), p0.x * sin(tilt) + p0.y * cos(tilt)) / size;
  let e = px / size;
  // Half-drop repeat: every other column hangs half a motif lower.
  let col = floor(p.x + 0.5);
  let odd = col - 2.0 * floor(col * 0.5);
  let y = p.y + 0.5 * odd;
  let row = floor(y + 0.5);
  let q = vec2<f32>(p.x - col, y - row);
  let pick = col + row * 2.0;
  let kind = pick - 3.0 * floor(pick / 3.0);
  var ink = vec3<f32>(0.0);
  let s = 0.335;
  if (kind < 0.5) {
    ink.x = smoothstep(e, -e, wpFlake(q / s) * s);
  } else if (kind < 1.5) {
    let d = wpStar(q, s * 0.86, s * 0.37);
    ink.y = max(smoothstep(e, -e, d), smoothstep(e, -e, abs(d - 0.045) - 0.0075));
  } else {
    let f = q / s;
    let d = wpFir(f) * s;
    ink.z = smoothstep(e, -e, d);
    ink.y = smoothstep(e, -e, wpStar(f - vec2<f32>(0.0, 0.93), 0.24, 0.10) * s);
    // Baubles on the fir.
    let b = min(min(length(f - vec2<f32>(-0.12, 0.33)), length(f - vec2<f32>(0.17, 0.02))), min(length(f - vec2<f32>(-0.24, -0.33)), length(f - vec2<f32>(0.32, -0.45))));
    ink.y = max(ink.y, smoothstep(e, -e, (b - 0.062) * s));
    ink.z *= 1.0 - ink.y;
  }
  // Small gold dots at the corners of the repeat, a ring of silver round them.
  let c = vec2<f32>(p.x - floor(p.x) - 0.5, p.y + 0.25 - floor((p.y + 0.25) * 2.0 + 0.5) * 0.5);
  let dd = length(c);
  ink.y = max(ink.y, smoothstep(e, -e, dd - 0.030));
  ink.x = max(ink.x, smoothstep(e, -e, abs(dd - 0.062) - 0.006));
  return ink;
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

  let crinkleP = clamp(u.zoom_params.x, 0.0, 1.0);
  let motifP = clamp(u.zoom_params.y, 0.0, 1.0);
  let lightP = clamp(u.zoom_params.z, 0.0, 1.0);
  let shimmerP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.5));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - WP_MAGIC) < 0.01;
  // Under half-float storage a repeated time can read back a hair late: that is no time at all.
  let step1 = fract(fract(t) - s0.x + 1.0);
  let dt = select(0.0, min(step1, 0.1), live && step1 < 0.9);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(1.5)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.2, 3.0, 5.0), vec3<f32>(14.0, 12.0, 24.0), bands > s1.xyz)));
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0, 1.0, 15.0, 1.0)), live);
  let held = s2.x + (select(0.0, 1.0, down) - s2.x) * (1.0 - exp(-dt * 9.0));
  let ptrNow = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let was = clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0));
  let ptr = select(ptrNow, mix(was, ptrNow, 1.0 - exp(-dt * 16.0)), live);
  // A pointer that lies still stops pressing, unless it is held down.
  let moving = select(0.0, smoothstep(0.004, 0.03, length(ptrNow - was)), live);
  let active1 = clamp(max(s2.w * exp(-dt * 0.9), moving), 0.0, 1.0);
  let s3 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0, 1.0, 3.0, 0.0)), live);
  // Music draws the ribbon in over a couple of seconds, and quiet lets it slide out again.
  let playing = smoothstep(0.03, 0.22, max(bands.x, max(bands.y, bands.z)));
  var music = s3.x + (playing - s3.x) * (1.0 - exp(-dt * select(0.55, 1.5, playing > s3.x)));
  if (playing <= 0.0 && music < 0.004) { music = 0.0; }
  // The corner that is nearest when the pulling starts is the one that tears.
  var tear = select(max(s3.y - dt * 0.30, 0.0), min(s3.y + dt * 0.42, 1.0), down);
  let near2 = select(0.0, 1.0, ptrNow.x > 0.0) + select(0.0, 2.0, ptrNow.y > 0.0);
  let corner = select(s3.z, near2, s3.y <= 0.0);

  // ── Is a picture bound? The generator stage clears the source to black. The answer
  //    lingers, so a dark moment in a video does not drop to the crimson paper.
  var seen = s1.w;
  if (!live) {
    seen = select(0.0, 1.0, wpProbe(4, vec2<f32>(0.5)) > 0.02);
  }
  let hasSource = seen > 0.0;
  let pictured = hasSource || s2.y > 0.5;
  let p = vec2<f32>((suv.x - 0.5) * aspect, select(suv.y - 0.5, 0.5 - suv.y, pictured));

  var paper: WpPaper;
  paper.dims = dimsF;
  paper.t = t;
  paper.pictured = pictured;
  paper.live = live;
  paper.shimmer = shimmerP * 2.0;
  paper.env = env;
  paper.clicks = min(u32(u.config.y), 50u);
  paper.ribbon = music;
  paper.tight = music * (0.70 + 0.75 * env.x);

  // The dent as it was left by the last frame.
  var dentWas = vec3<f32>(0.0);
  if (live && coord.y > 0) {
    dentWas = clamp(textureLoad(dataTextureC, coord, 0).xyz, vec3<f32>(-2.0), vec3<f32>(2.0));
  }
  let pressed = clamp(dentWas.z, 0.0, 1.0);

  // ── The crumple: broad folds, the facets between them, and small crushed ones.
  let amp = mix(0.08, 1.30, crinkleP);
  let warp1 = p + 0.020 * vec2<f32>(sin(p.y * 7.0 + 1.0), sin(p.x * 6.0));
  let f0 = wpFacet(warp1, 2.3, 0.20 * amp, 0.0, max(px * 1.3, 0.0022), paper);
  let f1 = wpFacet(warp1, 6.1, 0.27 * amp, 1.0, max(px * 1.1, 0.0015), paper);
  let f2 = wpFacet(warp1, 15.5, 0.15 * amp, 2.0, max(px * 0.9, 0.0009), paper);
  // Hair-fine wrinkles comb every facet, each in its own direction.
  let comb = f1.id * WP_TAU + 0.6 * f2.id;
  let cd = vec2<f32>(cos(comb), sin(comb));
  let cq = vec2<f32>(dot(p, cd) * 88.0, dot(p, vec2<f32>(-cd.y, cd.x)) * 9.0);
  let fine = wpNoise(cq + 0.5) - wpNoise(cq - vec2<f32>(0.5, 0.0) + vec2<f32>(0.0, 0.5));
  let hair = cd * fine * amp * 0.20 * smoothstep(0.55, 0.20, 88.0 * px);
  // Where a click has popped it, or a finger is pushing, the sheet puckers.
  var pucker = wpPuckers(p, px, paper);
  if (live) {
    pucker += wpPucker(p - ptr, 0.55 * active1 + 0.50 * held, 0.105, 3.0, px);
  }
  if (music > 0.0) { pucker += wpGather(p, px, paper); }
  var g = f0.g + f1.g + f2.g + hair + pucker.xy;

  // ── Tape: a strip pressed over the crumple, which it holds flat. Only raking light shows it.
  var tape = 0.0;
  var tapeEdge = 0.0;
  let taped = music * smoothstep(0.05, 0.45, env.y);
  if (taped > 0.0) {
    let ta = 0.42;
    let to = p - vec2<f32>(0.235 * aspect, 0.165);
    let q = vec2<f32>(dot(to, vec2<f32>(cos(ta), sin(ta))), dot(to, vec2<f32>(-sin(ta), cos(ta))));
    // The cutter leaves a row of teeth at either end.
    let teeth = 0.0065 * (abs(fract(q.y / 0.0125) - 0.5) * 2.0);
    let d = max(abs(q.x) - min(0.215, 0.30 * aspect) + teeth, abs(q.y) - 0.041);
    tape = smoothstep(px, -px, d) * taped;
    tapeEdge = smoothstep(px * 1.6 + 0.0008, 0.0, abs(d + 0.0012)) * taped;
    g = mix(g, g * 0.26 + vec2<f32>(0.05, 0.13) * sin(t * 0.55 + q.x * 1.6), tape);
  }

  // ── The print rides on the paper, so it breaks at every fold.
  let bent = p - g * 0.014;
  let size = mix(0.15, 0.44, motifP);
  let ink = wpPrint(bent, size, px * 0.8);

  // ── Light.
  let tint = lightP;
  let bright = mix(0.20, 0.80, lightP) * (1.0 + 0.20 * env.x);
  let sway = 0.10 + 0.13 * env.x;
  let mirror = wpMirror(g, p);
  let sharp = wpRoom(mirror, 0.0, t, sway, tint) * bright;
  let soft = wpRoom(mirror, 1.0, t, sway, tint) * bright;
  let n = normalize(vec3<f32>(-g, 1.0));
  let lit = clamp(dot(n, normalize(vec3<f32>(-0.45, 0.60, 0.9))), 0.0, 1.0);

  // Bare foil: the metal colours what it mirrors, a thin lacquer mirrors it as it is.
  var metal = vec3<f32>(0.95, 0.030, 0.055);
  var body = metal * 0.055 * (0.35 + 0.65 * lit);
  var coat = 0.105;
  var pictureA = 1.0;
  if (hasSource) {
    let at = clamp(wpToUv(p - g * 0.020, paper), vec2<f32>(0.0), vec2<f32>(1.0));
    let src = textureSampleLevel(readTexture, u_sampler, at, 0.0);
    let pic = wpUnAces(src.rgb);
    metal = clamp(pic * 0.95 + 0.04, vec3<f32>(0.0), vec3<f32>(1.2));
    body = pic * (0.40 + 0.55 * lit);
    coat = 0.16;
    pictureA = clamp(src.a, 0.0, 1.0);
  }
  var col = body + sharp * (metal * 1.15 + coat);
  let inkOn = select(vec3<f32>(1.0), vec3<f32>(0.34, 0.62, 0.0), hasSource);
  let silver = vec3<f32>(0.80, 0.84, 0.92);
  col = mix(col, silver * (0.26 * (0.4 + 0.6 * lit) + 0.80 * soft), ink.x * inkOn.x);
  col = mix(col, vec3<f32>(0.045, 0.20, 0.085) * (0.3 + 0.7 * lit) + sharp * vec3<f32>(0.07, 0.58, 0.19) + sharp * 0.09, ink.z * inkOn.z);
  col = mix(col, vec3<f32>(0.20, 0.115, 0.022) * (0.3 + 0.7 * lit) + sharp * vec3<f32>(1.10, 0.74, 0.27) * 1.25, ink.y * inkOn.y);

  // Paper under strain, where it is pressed or has just been popped, shines along its folds.
  let strain = 1.0 + 1.6 * min(length(pucker.xy), 1.0) + 0.7 * pressed;
  // ── Creases: ridges flash when a lamp lies between their two sides, valleys fall dark.
  let m0 = wpMirror(g - f0.g + f0.other, p);
  let m1 = wpMirror(g - f1.g + f1.other, p);
  let deep = clamp(-f0.ridge * 1.6, 0.0, 1.0) * f0.line * 0.55 + clamp(-f1.ridge * 1.6, 0.0, 1.0) * f1.line * 0.50 + clamp(-f2.ridge * 2.0, 0.0, 1.0) * f2.line * 0.35;
  col *= 1.0 - min(deep, 0.8);
  let up0 = clamp(f0.ridge * 1.9, 0.0, 1.0) * f0.line;
  let up1 = clamp(f1.ridge * 1.9, 0.0, 1.0) * f1.line;
  let edgeTone = mix(metal, vec3<f32>(1.0), 0.55) * bright;
  // One front for each band runs from facet to facet, over bare foil only.
  let runs = vec3<f32>(wpRun(f1.mid, f1.id, t, 0), wpRun(f1.mid, f1.id, t, 1), wpRun(f2.mid, f2.id, t, 2)) * env;
  let bare = 1.0 - clamp(ink.x + ink.y + ink.z, 0.0, 1.0);
  col += (metal * 1.15 + vec3<f32>(0.085)) * (0.25 + 0.9 * lit * lit) * bright * dot(runs, vec3<f32>(1.0, 0.95, 1.1)) * bare * (0.35 + 1.3 * shimmerP) * (1.0 - tape);
  col *= 1.0 - 0.60 * clamp(pucker.w, 0.0, 1.0);
  col += (edgeTone * 0.55 + soft * 1.2) * clamp(pucker.z, 0.0, 1.3);
  col += wpGlint(mirror, m0, t, sway, tint) * edgeTone * up0 * 0.55 * strain;
  col += wpGlint(mirror, m1, t, sway, tint) * edgeTone * up1 * 0.40 * strain;
  col += edgeTone * (up0 * 0.10 + up1 * 0.07 + clamp(f2.ridge * 2.0, 0.0, 1.0) * f2.line * (0.05 + 0.25 * env.z * shimmerP + 0.10 * (strain - 1.0)));

  // ── Glitter: the smallest facets wink, treble wakes more of them.
  let wink = pow(0.5 + 0.5 * sin(t * (1.1 + 2.2 * f2.id) + f2.id * 90.0), 26.0);
  let spark = wink * step(0.55, fract(f2.id * 13.7)) * (0.25 + 1.7 * env.z) * shimmerP;
  col += (soft * 1.6 + 0.10) * mix(metal, vec3<f32>(1.0), 0.6) * spark;

  var solid = 0.0;
  var lift = 0.0;
  if (tape > 0.0 || tapeEdge > 0.0) {
    // Clear film: it adds its own hard reflection, and traps air where a crease runs under it.
    let film = wpHard(mirror, t, sway, tint) * bright;
    let air = max(f0.line, f1.line) * smoothstep(0.42, 0.75, wpNoise(p * 95.0)) + 0.5 * smoothstep(0.80, 0.90, wpNoise(p * 60.0 + 7.0));
    col = mix(col, col * 0.90 + vec3<f32>(0.020, 0.021, 0.024) + film * 0.62 + (soft * 0.35 + 0.030) * air, tape);
    col += (soft * 0.9 + 0.05) * tapeEdge;
    solid = 0.5 * tape;
  }
  if (music > 0.0) {
    // Satin: threads run along the band, so its light spreads across it.
    for (var k = 1; k >= 0; k--) {
      let b = wpBand(p, k == 1, paper);
      let out1 = abs(b.x) - WP_BAND;
      if (out1 > 0.07 || b.z < -0.05) { continue; }
      let dir = wpBandDir(k == 1);
      // Cut to a swallow's tail at the end that is being pulled.
      let tail = b.z - (WP_BAND - abs(b.x)) * 1.1;
      col *= 1.0 - 0.62 * exp(-max(out1, 0.0) / 0.011) * smoothstep(0.0, 0.03, b.z);
      let cover = smoothstep(px, -px, out1) * smoothstep(-px, px, tail);
      if (cover <= 0.0) { continue; }
      let c = clamp(b.x / WP_BAND, -1.0, 1.0);
      // It is never drawn quite flat: it rolls a little along its run, less the tighter it is.
      let roll1 = sin(b.y * 9.0 + 2.0 * f32(k)) + 0.7 * sin(b.y * 23.0 + 3.0 * c + 1.0);
      let gr = dir.zw * (-c * abs(c) * 0.50 + 0.16 * roll1) + dir.xy * (0.34 * roll1 / (0.7 + 0.5 * paper.tight)) + g * 0.06;
      let mr = wpMirror(gr, p);
      let light = wpRoom(mr, 1.0, t, sway, tint) * bright;
      let nr = normalize(vec3<f32>(-gr, 1.0));
      let litR = clamp(dot(nr, normalize(vec3<f32>(-0.45, 0.60, 0.9))), 0.0, 1.0);
      let weave = 1.0 + 0.10 * sin(b.y * 1100.0) * smoothstep(0.0024, 0.0008, px);
      var satin = (vec3<f32>(0.60, 0.51, 0.36) * (0.030 + 0.26 * litR * litR * litR + 0.75 * light) + wpHard(mr, t, sway, tint) * bright * 0.10) * weave * (1.0 - 0.45 * c * c * c * c);
      let hem = smoothstep(px, -px, abs(abs(b.x) - WP_BAND + 0.0034) - 0.0011);
      satin = mix(satin, vec3<f32>(0.62, 0.40, 0.12) * (0.18 + 0.4 * litR + 1.6 * light), hem);
      // The band that lies underneath is shaded where the other crosses it.
      if (k == 1) {
        let over = wpBand(p, false, paper);
        satin *= 1.0 - 0.55 * exp(-max(abs(over.x) - WP_BAND, 0.0) / 0.010) * smoothstep(0.0, 0.03, over.z);
      }
      col = mix(col, satin, cover);
      solid = max(solid, cover);
      lift = max(lift, 0.10 * cover);
    }
  }

  // ── The torn corner: the sheet folds over along a slanting line and shows its paper side.
  var hole = 0.0;
  if (tear > 0.0) {
    let to = vec2<f32>(select(-1.0, 1.0, corner == 1.0 || corner == 3.0), select(-1.0, 1.0, corner >= 2.0));
    let from1 = to * vec2<f32>(0.5 * aspect, 0.5);
    let n1 = -normalize(to * vec2<f32>(0.80, 1.0));
    let away = tear * tear * (3.0 - 2.0 * tear) * min(0.25, 0.30 * aspect);
    let s = dot(p - from1, n1);
    let past = s - away;
    // The place on the sheet that has been turned over on to this one.
    let m = p - 2.0 * past * n1;
    let rag = 0.020 * (wpNoise(m * 34.0) - 0.35) + 0.007 * (wpNoise(m * 130.0) - 0.5);
    let inside = min(0.5 * aspect - abs(m.x), 0.5 - abs(m.y)) - max(rag, 0.0) * smoothstep(0.0, 0.05, away);
    let roll = 0.016 * smoothstep(0.0, 0.06, away);
    if (past < 0.0) {
      // What was wrapped: plain board, in the shadow of the fold.
      let board = vec3<f32>(0.30, 0.185, 0.095) * (0.85 + 0.25 * wpNoise(p * vec2<f32>(18.0, 210.0)));
      hole = smoothstep(-px, px, -past - roll * 0.5);
      let under = board * (0.10 + 0.85 * smoothstep(0.0, 0.10, -past)) * (0.35 + 0.65 * soft);
      // On the bend itself the foil side is still seen, end on and bright.
      col = mix(edgeTone * (0.30 + 2.2 * soft), under, hole);
      solid = max(solid, 1.0 - hole);
    } else {
      let fibre = 0.0065 + 0.006 * wpNoise(m * 60.0);
      let cover = smoothstep(-px, px, inside);
      col *= 1.0 - 0.62 * exp(min(inside, 0.0) / 0.020) * smoothstep(0.0, 0.02, away);
      if (cover > 0.0) {
        // Uncoated paper, with the print just showing through from the other side.
        let ghost = wpPrint(m, size, px * 2.0);
        let bend1 = clamp(past / max(roll * 2.2, 1e-4), 0.0, 1.0);
        let curl = 0.42 + 0.75 * sin(bend1 * 2.2) - 0.18 * smoothstep(0.02, 0.12, past);
        let grain = 0.92 + 0.10 * wpNoise(m * 160.0) + 0.05 * wpNoise(m * vec2<f32>(40.0, 300.0));
        var back = vec3<f32>(0.66, 0.61, 0.53) * grain * (1.0 - 0.13 * max(ghost.x, max(ghost.y, ghost.z)));
        back *= 1.0 - 0.22 * f0.line - 0.14 * f1.line;
        back *= (0.16 + 0.34 * lit) * curl + 0.34 * soft;
        // Torn, not cut: the core of the paper stands out white along the edge.
        let raw = smoothstep(fibre, fibre * 0.4, inside);
        back = mix(back, vec3<f32>(0.90, 0.88, 0.84) * (0.30 + 0.30 * lit + 0.35 * soft), raw * 0.85);
        col = mix(col, back, cover);
        solid = max(solid, cover);
        lift = max(lift, 0.22 * cover);
      }
    }
  }

  let vig = p / vec2<f32>(max(aspect, 0.6), 1.0);
  col *= 1.0 - 0.45 * smoothstep(0.10, 0.52, dot(vig, vig));

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = wpAces(hdr);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Foil is close to solid; lacquer over a see-through picture stays a little see-through.
  // Satin and paper backing are solid; where the corner is torn away there is no paper at all.
  let sheet = max(pictureA * (0.86 + 0.14 * max(ink.x, max(ink.y, ink.z))), solid);
  let alpha = clamp(sheet * (1.0 - 0.62 * hole) + 0.30 * lum, 0.0, 1.0);
  let depth = clamp(0.62 + 0.16 * dot(g, vec2<f32>(0.5, 0.7)) + 0.10 * (up0 + up1) - 0.12 * deep + lift - 0.30 * hole, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  // ── The dent: pressed in quickly, relaxing slowly.
  var stored = vec4<f32>(0.0);
  if (coord.y == 0) {
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), WP_MAGIC, ptr);
    } else if (coord.x == 1) {
      let k = i32(s2.z);
      let found = wpProbe(32, (vec2<f32>(f32(k % 4), f32(k / 4)) + 0.5) * 0.25) > 0.02;
      stored = vec4<f32>(env, select(max(seen - dt * 0.4, 0.0), 1.0, found));
    } else if (coord.x == 2) {
      stored = vec4<f32>(held, select(0.0, 1.0, pictured), (s2.z + 1.0) % 16.0, active1);
    } else if (coord.x == 3) {
      stored = vec4<f32>(music, tear, corner, 0.0);
    }
  } else {
    let old = dentWas * exp(-dt * 0.75);
    let to = p - ptr;
    let r2 = dot(to, to) / (0.115 * 0.115);
    let press = clamp(0.55 * active1 + 0.95 * held, 0.0, 1.25);
    let dent = vec3<f32>(to / 0.115 * exp(-r2 * 0.8) * 2.0, exp(-r2 * 0.7)) * press;
    let take = (1.0 - exp(-dt * 13.0)) * clamp(dent.z * 1.6, 0.0, 1.0);
    let next = mix(old, dent, take);
    stored = vec4<f32>(clamp(next, vec3<f32>(-2.0, -2.0, 0.0), vec3<f32>(2.0, 2.0, 1.0)), 0.0);
  }
  textureStore(dataTextureA, coord, stored);
}
