// ═══════════════════════════════════════════════════════════════════
//  Pine Needle Bokeh
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Ideas: a macro photograph with one focal plane and a real lens in front of it: every
//         branch and every light has its own distance, and its blur follows from that
//         and from where the focus is; boughs carry needles all the way round the twig, at
//         their true foreshortened angles, thin and waxy with a groove; the lights are
//         seen as images of the aperture, bright-rimmed, seven-bladed, squeezed to cat's
//         eyes near the frame, and spread their light thinner as they grow; a few
//         needles stand edge-on to a light and catch it as a coloured rim; the focus is
//         on a spring, so it hunts a little before it settles.
//         Second pass, all of it at rest in silence: treble grows hoarfrost back from
//         the tips of some needles; bass hits and quick sweeps shake a pair of needles
//         loose, which turns down through the depth of the scene and snaps sharp only as
//         it crosses the focal plane; red and blue focus at different distances, so the
//         discs that burn brightest carry a coloured edge; the light of a click reaches
//         the boughs one after another, from far to near
//  A packing: state only, raw. Row 0: 0 = (fract time, magic, eased pointer x, y), 1 = (eased
//         bass, mids, treble, eased hold), 2 = (focus distance 0..1.3, its speed, frost
//         0..1, slow bass), 3..5 = loose needles (age 0..7 s, seed 0..1, place across the
//         picture 0..1, strength 0..1; all 0 = none). All other texels are 0.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PB_TAU: f32 = 6.28318530718;
const PB_MAGIC: f32 = 4.5625;
const PB_CLICKS: u32 = 5u;

fn pbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn pbHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn pbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = pbHash(i);
  let b = pbHash(i + vec2<f32>(1.0, 0.0));
  let c = pbHash(i + vec2<f32>(0.0, 1.0));
  let d = pbHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn pbRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// What the whole picture shares.
struct PbShot {
  t: f32,
  aspect: f32,
  px: f32,
  focus: f32,
  open1: f32,       // how wide the aperture is
  look: vec2<f32>,  // where the camera has moved to
  env: vec3<f32>,
  clicks: u32,
  frost: f32,       // rime on the needles, 0..1
  arrive: f32,      // light of a click that has just reached this distance
};

const PB_FALL: f32 = 7.0;               // seconds a loose needle is in the air

// The colour of the light that reaches a place from behind: warm and cool regions drift.
fn pbGlow(p: vec2<f32>, w: PbShot) -> vec3<f32> {
  let n = pbNoise(p * 2.3 + vec2<f32>(3.0 + 0.10 * w.t, 7.0));
  let warm = vec3<f32>(1.0, 0.52, 0.16) * (1.0 + 0.9 * w.env.x);
  let cool = vec3<f32>(0.20, 0.52, 1.0) * (1.0 + 0.9 * w.env.z);
  return mix(warm, cool, smoothstep(0.42, 0.62, n)) * (0.75 + 0.5 * w.env.y);
}

// How brightly a click has lit the cluster round c.
fn pbCluster(c: vec2<f32>, w: PbShot) -> f32 {
  var lit = 0.0;
  for (var i = 0u; i < min(w.clicks, PB_CLICKS); i++) {
    let ri = w.clicks - 1u - i;
    let start = u.ripples[ri].z;
    let age = w.t - start;
    if (start <= 0.0 || age < 0.0 || age > 5.0) { continue; }
    let to = c - (genRippleUv(ri) - 0.5) * vec2<f32>(w.aspect, 1.0);
    let d = length(to);
    // The nearest lights answer first.
    let since = max(age - d * 0.9, 0.0);
    lit += exp(-d * d / 0.034) * (1.0 - exp(-since * 11.0)) * exp(-since * 0.95) * smoothstep(5.0, 4.0, age);
  }
  return min(lit, 1.6);
}

// The same light on its way to the lens: it strikes each distance in turn, far ones first.
fn pbArrive(p: vec2<f32>, far: f32, w: PbShot) -> f32 {
  var lit = 0.0;
  for (var i = 0u; i < min(w.clicks, PB_CLICKS); i++) {
    let ri = w.clicks - 1u - i;
    let start = u.ripples[ri].z;
    let age = w.t - start;
    if (start <= 0.0 || age < 0.0 || age > 5.0) { continue; }
    let to = p - (genRippleUv(ri) - 0.5) * vec2<f32>(w.aspect, 1.0);
    let since = age - length(to) * 0.7 - (1.00 - far) * 1.5;
    if (since <= 0.0) { continue; }
    lit += exp(-dot(to, to) / 0.110) * (1.0 - exp(-since * 14.0)) * exp(-since * 1.9);
  }
  return min(lit, 0.8);
}

// ── The lights, as the lens sees them ───────────────────────────────
fn pbLights(p: vec2<f32>, size: f32, w: PbShot) -> vec3<f32> {
  var sum = vec3<f32>(0.0);
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let far = 1.16 - 0.13 * fk;
    let cell = 0.185 + 0.050 * fk;
    let slide = w.look * (0.030 + 0.030 * fk) + vec2<f32>(0.010 * sin(w.t * 0.13 + fk * 2.0), 0.008 * sin(w.t * 0.17 + fk));
    let g = (p + slide) / cell + vec2<f32>(13.7, 5.3) * (fk + 1.0);
    let base = floor(g);
    // Out of focus, a point of light is an image of the aperture.
    let coc = abs(far - w.focus) * w.open1;
    for (var j = -1; j <= 1; j++) {
      for (var i = -1; i <= 1; i++) {
        let id = base + vec2<f32>(f32(i), f32(j));
        let h = pbHash(id + fk * 61.0);
        if (h > 0.60) { continue; }
        let h2 = pbHash(id + fk * 61.0 + 19.0);
        let h3 = pbHash(id + fk * 61.0 + 37.0);
        let at = id + 0.22 + 0.56 * vec2<f32>(h2, h3);
        let q = (g - at) * cell;
        let warm = h2 < 0.60;
        // Warm lights answer the bass, cool ones the treble, and all of them a little to the mids.
        let hear = select(w.env.z, w.env.x, warm) * 0.95 + 0.35 * w.env.y;
        let r = clamp((0.0075 + 0.128 * coc * size) * (0.78 + 0.44 * h3) * (1.0 + 0.07 * hear), 0.004, cell * 1.12);
        let reach = length(q);
        let halo = 0.020 * exp(-reach * reach / (r * r * 3.0 + 0.0012));
        let c = p - q;
        // Red and blue come to a focus a little apart. Only a disc that burns brighter than it
        // does at rest shows it: behind the focal plane blue is the wider of the two.
        let cluster = pbCluster(c, w);
        let burn = clamp((hear * 0.55 + cluster * 1.2) * (0.25 + 1.1 * fract(h * 29.0)), 0.0, 1.0);
        let apart = 0.070 * burn;
        let base1 = 0.0075 + 0.128 * coc * size;
        let kR = clamp((0.0075 + 0.128 * abs(far - w.focus - apart) * w.open1 * size) / base1, 0.86, 1.16);
        let kB = clamp((0.0075 + 0.128 * abs(far - w.focus + apart) * w.open1 * size) / base1, 0.86, 1.16);
        let lens = c / vec2<f32>(max(w.aspect, 1.0), 1.0) * 2.0;
        // Seven blades, nearly round; near the frame the barrel cuts the disc to a cat's eye.
        let ang = atan2(q.y, q.x + 1e-6) + 0.3;
        let s = PB_TAU / 7.0;
        let blade = cos(0.5 * s) / cos(ang - s * floor(ang / s + 0.5));
        let d1 = reach / (r * mix(1.0, blade * 1.045, 0.55));
        let d2 = length(q + lens * r * 0.42) / (r * 1.10);
        let d = max(d1, d2);
        let soft = 0.045 + w.px / r;
        if (d > (1.0 + soft) * max(max(kR, kB), 1.0) && halo < 0.0004) { continue; }
        let disc = smoothstep(1.0 + soft, 1.0 - soft, d);
        let rim = 0.74 + 0.62 * smoothstep(0.70, 0.97, d) + 0.022 * cos(d * 24.0) * smoothstep(0.012, 0.04, r);
        var hue = select(vec3<f32>(1.0, 0.46, 0.095), vec3<f32>(1.0, 0.68, 0.30), h3 > 0.45);
        hue = select(hue, vec3<f32>(1.0, 0.085, 0.045), h3 > 0.76);
        if (!warm) {
          hue = select(vec3<f32>(0.075, 0.28, 1.0), vec3<f32>(0.42, 0.68, 1.0), h3 > 0.52);
          hue = select(hue, vec3<f32>(0.045, 0.72, 0.42), h3 > 0.80);
        }
        let twinkle = 0.80 + 0.20 * sin(w.t * (0.45 + 0.9 * h) + h2 * 50.0);
        // The same light over a larger disc is thinner light.
        let thin = pow(0.046 / (r + 0.010), 1.15);
        let lit = twinkle * (0.55 + 0.75 * fract(h * 29.0)) * (1.0 + 1.55 * hear + 3.4 * cluster);
        sum += hue * (disc * rim * 0.25 * thin + halo * thin * 3.0) * lit * (1.0 - 0.13 * fk);
        if (burn > 0.0) {
          let dR = d / kR;
          let dB = d / kB;
          let discR = smoothstep(1.0 + soft, 1.0 - soft, dR) * (0.74 + 0.62 * smoothstep(0.70, 0.97, dR));
          let discB = smoothstep(1.0 + soft, 1.0 - soft, dB) * (0.74 + 0.62 * smoothstep(0.70, 0.97, dB));
          let level = dot(hue, vec3<f32>(0.40, 0.45, 0.15));
          // What each colour gains or loses at the edge, against the disc in the middle.
          let shift = vec3<f32>((discR - disc * rim) * (0.35 * level + 0.65 * hue.r), 0.0, (discB - disc * rim) * (0.85 * level + 0.40 * hue.b));
          sum = max(sum + shift * burn * 0.25 * thin * lit * (1.0 - 0.13 * fk), vec3<f32>(0.0));
        }
      }
    }
  }
  return sum;
}

// ── A bough ─────────────────────────────────────────────────────────
struct PbBough {
  at: vec2<f32>,    // where it enters the picture
  dir: f32,         // the way it points
  bend: f32,
  long1: f32,
  needle: f32,      // needle length
  wide: f32,        // needle half width
  pitch: f32,
  far: f32,         // distance, in the units of the focus
  seed: f32,
};

fn pbOver(under: vec4<f32>, c: vec3<f32>, a: f32) -> vec4<f32> {
  return vec4<f32>(mix(under.rgb, c, a), under.a + (1.0 - under.a) * a);
}

// One turn of needles round the twig. open1 = how far they stand out of the picture plane.
fn pbNeedles(under: vec4<f32>, s: f32, d: f32, b: PbBough, shell: f32, spread: f32, dark: f32, blur: f32, thickness: f32, rimP: f32, glow: vec3<f32>, turn: vec2<f32>, w: PbShot) -> vec4<f32> {
  let axial = b.needle * 0.66;
  let side1 = select(-1.0, 1.0, d >= 0.0);
  let up = b.needle * 0.75 * spread;
  let dd = abs(d);
  if (dd > up * 1.25 + blur + 0.01) { return under; }
  let pitch = b.pitch / thickness;
  let from1 = s - dd * axial / max(up, 1e-3);
  let near = floor(from1 / pitch);
  var out = under;
  // The softer the needles, the more of them reach this pixel.
  let wide1 = i32(clamp(ceil(blur / pitch) + 1.0, 2.0, 5.0));
  for (var i = -wide1; i <= wide1; i++) {
    let k = near + f32(i);
    let key = vec2<f32>(k, shell * 7.0 + side1 + b.seed * 31.0);
    let h = pbHash(key);
    let h2 = pbHash(key + 53.0);
    let s0 = (k + 0.15 + 0.7 * h) * pitch;
    if (s0 < -0.34 || s0 > b.long1) { continue; }
    // Young needles near the tip are shorter and lie closer to the twig.
    let young = clamp((b.long1 - s0) / (b.needle * 0.9), 0.0, 1.0);
    let len = (0.80 + 0.36 * h2) * (0.42 + 0.58 * young);
    let tip = vec2<f32>(axial * (1.0 + 0.30 * (h - 0.5)) + b.needle * 0.22 * (1.0 - young), up * (1.0 + 0.34 * (h2 - 0.5)) * (0.55 + 0.45 * young)) * len;
    let q = vec2<f32>(s - s0, dd);
    let u1 = clamp(dot(q, tip) / max(dot(tip, tip), 1e-6), 0.0, 1.0);
    // Each needle has a slight bow of its own.
    let n = normalize(vec2<f32>(-tip.y, tip.x));
    let bow = n * b.needle * 0.07 * (h - 0.35) * 4.0 * u1 * (1.0 - u1);
    let off = q - tip * u1 - bow;
    let dist = length(off);
    var half1 = b.wide * (0.80 + 0.4 * h2) * (1.0 - 0.80 * u1 * u1 * u1 * u1) * smoothstep(-0.03, 0.05, u1);
    // Rime creeps back from the tips of some needles, in feathery crystals. The lens
    // smears the feathers and glints of a bough that is out of focus.
    var rime = 0.0;
    if (w.frost > 0.0) {
      let taken = smoothstep(0.54, 0.68, fract(h2 * 57.31)) * w.frost;
      let back = 1.0 - taken * (0.30 + 0.45 * h);
      let feather = 0.5 + 0.5 * sin(u1 * b.needle * 1500.0 + h * 90.0) * sin(dot(off, n) * 1900.0 + u1 * 37.0 + h2 * 70.0) * smoothstep(0.007, 0.001, blur);
      rime = smoothstep(back - 0.05, back + 0.12, u1 + 0.10 * (feather - 0.5)) * taken;
      half1 += b.wide * rime * (0.30 + 0.75 * feather);
    }
    let e = blur + w.px * 0.75;
    let cover = smoothstep(half1 + e, max(half1 - e, -e * 0.6), dist) * min(1.0, 1.9 * half1 / (half1 + blur * 0.62));
    if (cover < 0.004) { continue; }
    let x = clamp(dot(off, n) / max(half1, 1e-5), -1.0, 1.0);
    // Waxy green: a groove down the middle, a paler tip, darker toward the twig.
    let tone = mix(vec3<f32>(0.010, 0.050, 0.026), vec3<f32>(0.050, 0.150, 0.050), h);
    var c = tone * (0.35 + 0.80 * u1) * (1.0 - 0.45 * exp(-x * x * 22.0));
    c = mix(c, vec3<f32>(0.145, 0.185, 0.060), 0.55 * smoothstep(0.82, 1.0, u1));
    // Sheen: the side turned to the light.
    let nw = turn.x * n.x + turn.y * n.y * side1;
    let toward = clamp(0.5 + 0.5 * x * sign(nw + 1e-5), 0.0, 1.0);
    c += glow * 0.055 * toward * toward * (0.3 + 0.7 * u1);
    // A few stand edge-on to a light behind them.
    let stands = pbHash(key + 97.0);
    let picked = smoothstep(0.875, 0.915, stands);
    let edge = smoothstep(0.30, 0.95, toward) * smoothstep(0.02, 0.30, u1);
    let through = smoothstep(0.35, 1.0, u1) * 0.16;
    c += glow * picked * (edge * 1.7 + through) * rimP;
    if (w.arrive > 0.0) {
      // Light that has just come this far finds more edges than the resting light does.
      let struck = smoothstep(0.58, 0.64, stands);
      c += glow * struck * (edge * 2.7 + through) * w.arrive * (0.60 + 0.20 * rimP) * (0.45 + 0.55 / (1.0 + dot(c, vec3<f32>(1.0))));
    }
    if (rime > 0.0) {
      let glint = pow(0.5 + 0.5 * sin(w.t * (0.7 + 1.6 * h) + h2 * 80.0 + u1 * 14.0), 30.0) / (1.0 + blur * 260.0);
      let ice = vec3<f32>(0.30, 0.38, 0.47) * (0.35 + 0.65 * toward) + glow * 0.10 + (vec3<f32>(0.9, 1.0, 1.1) * 0.7 + glow * 0.8) * glint * w.frost;
      c = mix(c, ice, rime * 0.88);
    }
    out = pbOver(out, c * dark, cover);
  }
  return out;
}

// How far away a loose needle is: it falls toward the lens.
fn pbLooseFar(age: f32) -> f32 {
  return mix(0.96, 0.03, clamp(age / PB_FALL, 0.0, 1.0));
}

// A pair of needles that has let go. s = its state. Colour is multiplied by cover.
fn pbLoose(p: vec2<f32>, s: vec4<f32>, rimP: f32, w: PbShot) -> vec4<f32> {
  var out = vec4<f32>(0.0);
  if (s.w <= 0.0) { return out; }
  let k = clamp(s.x / PB_FALL, 0.0, 1.0);
  let far = pbLooseFar(s.x);
  let seed = s.y * PB_TAU;
  // It slides from side to side as a falling leaf does, and tips with each swing.
  let swing = s.x * 1.75 + seed;
  let near = 1.0 / (0.42 + 0.95 * far);
  let at = vec2<f32>((s.z - 0.5) * w.aspect * 0.86 + (0.050 * sin(swing) + 0.020 * sin(swing * 1.7 + 1.0)) * near, 0.60 - 1.26 * k + 0.018 * cos(swing * 2.0) * near) + w.look * 0.16 * (0.75 - far);
  let long1 = 0.098 * near;
  let to = p - at;
  let blur = abs(far - w.focus) * w.open1 * 0.052;
  if (dot(to, to) > (long1 + blur + 0.01) * (long1 + blur + 0.01)) { return out; }
  let face = seed + 0.95 * cos(swing) + 0.42 * s.x * select(-1.0, 1.0, s.y > 0.5);
  let q = pbRot(to, -face);
  // End over end: it is seen now at full length, now nearly end on.
  let seen = 0.50 + 0.50 * abs(cos(s.x * 0.95 + seed * 2.0));
  let e = blur + w.px * 0.75;
  let glow = pbGlow(at, w);
  let show = s.w * smoothstep(0.0, 0.06, k) * smoothstep(1.0, 0.93, k);
  for (var j = 0; j < 2; j++) {
    let side1 = f32(j) * 2.0 - 1.0;
    let tip = pbRot(vec2<f32>(long1 * 1.55 * seen, 0.0), side1 * (0.13 + 0.05 * sin(seed * 3.0)));
    let r = q + vec2<f32>(0.75 * long1 * seen, 0.0);
    let u1 = clamp(dot(r, tip) / dot(tip, tip), 0.0, 1.0);
    let n = normalize(vec2<f32>(-tip.y, tip.x));
    let off = r - tip * u1 - n * side1 * long1 * 0.16 * u1 * (1.0 - u1);
    let half1 = 0.0030 * near * (1.0 - 0.75 * u1 * u1 * u1);
    let cover = smoothstep(half1 + e, max(half1 - e, -e * 0.6), length(off)) * min(1.0, 1.9 * half1 / (half1 + blur * 0.62)) * show;
    if (cover < 0.004) { continue; }
    let x = clamp(dot(off, n) / half1, -1.0, 1.0);
    var c = mix(vec3<f32>(0.040, 0.140, 0.052), vec3<f32>(0.150, 0.220, 0.075), u1) * (1.0 - 0.4 * exp(-x * x * 22.0));
    // The sheath that held the two together.
    c = mix(vec3<f32>(0.20, 0.095, 0.036), c, smoothstep(0.06, 0.12, u1));
    // It flashes when its turn puts it edge on to the lights.
    let flash = pow(abs(sin(face + side1 * 0.2)), 5.0);
    c += glow * (0.10 + (0.35 + 1.2 * flash) * smoothstep(0.1, 0.95, x * side1 * 0.5 + 0.5)) * (0.35 + 0.65 * rimP);
    out = vec4<f32>(out.rgb * (1.0 - cover) + c * cover, out.a + (1.0 - out.a) * cover);
  }
  return out;
}

// Lays the loose needles that are between two distances over what lies behind them.
fn pbLay(under: vec4<f32>, hi: f32, lo: f32, loose: array<vec4<f32>, 3>, drawn: array<vec4<f32>, 3>) -> vec4<f32> {
  var out = under;
  for (var i = 0; i < 3; i++) {
    let far = pbLooseFar(loose[i].x);
    if (drawn[i].a <= 0.0 || far > hi || far <= lo) { continue; }
    out = vec4<f32>(out.rgb * (1.0 - drawn[i].a) + drawn[i].rgb, out.a + (1.0 - out.a) * drawn[i].a);
  }
  return out;
}

fn pbBough(under: vec4<f32>, p: vec2<f32>, b: PbBough, thickness: f32, rimP: f32, shot: PbShot) -> vec4<f32> {
  var w = shot;
  let sway = 0.016 * sin(w.t * (0.47 + 0.07 * b.seed) + b.seed * 2.1) + 0.007 * sin(w.t * 1.31 + b.seed * 4.0) + 0.012 * w.env.x * sin(w.t * 2.3 + b.seed);
  let r = pbRot(p + w.look * 0.16 * (0.75 - b.far) - b.at, -(b.dir + sway));
  let s = r.x;
  let d = r.y - b.bend * s * s;
  let blur = abs(b.far - w.focus) * w.open1 * 0.052;
  if (s < -0.40 || s > b.long1 + b.needle * 1.2 || abs(d) > b.needle * 0.98 + blur) { return under; }
  let glow = pbGlow(p, w) * (1.0 + 1.6 * pbCluster(p, w));
  if (w.clicks > 0u) { w.arrive = pbArrive(p, b.far, w); }
  // Light comes down from behind the upper middle of the picture.
  let turn = pbRot(normalize(vec2<f32>(-p.x * 0.8, 0.75 - p.y)), -(b.dir + sway));
  var c = under;
  c = pbNeedles(c, s, d, b, 1.0, 0.97, 0.42, blur, thickness, rimP * 0.7, glow, turn, w);
  c = pbNeedles(c, s, d, b, 2.0, 0.62, 0.52, blur, thickness, rimP * 0.7, glow, turn, w);
  // The twig, scaly, with a bud at its end.
  let along = clamp(s, -0.34, b.long1 + 0.012);
  let bud = smoothstep(b.long1 - 0.030, b.long1 + 0.002, s) * smoothstep(b.long1 + 0.020, b.long1 + 0.004, s);
  let half1 = b.wide * (1.9 + 1.7 * (1.0 - along / b.long1) + 0.6 * abs(sin(s * 190.0 + 2.0 * sign(d))) + 2.0 * bud);
  let e = blur + w.px * 0.75;
  let cover = smoothstep(half1 + e, half1 - e, length(vec2<f32>(s - along, d))) * min(1.0, 1.9 * half1 / (half1 + blur * 0.6));
  if (cover > 0.004) {
    let x = clamp(d / half1, -1.0, 1.0);
    let bark = mix(vec3<f32>(0.060, 0.030, 0.016), vec3<f32>(0.125, 0.060, 0.026), pbNoise(vec2<f32>(s * 120.0, d * 300.0 + b.seed * 9.0)) * 0.7 + 0.5 * bud);
    c = pbOver(c, bark * (0.45 + 0.65 * sqrt(max(1.0 - x * x, 0.0))) + glow * 0.09 * rimP * smoothstep(0.35, 1.0, x * sign(turn.y + 1e-5)), cover);
  }
  c = pbNeedles(c, s, d, b, 3.0, 0.86, 0.95, blur, thickness, rimP, glow, turn, w);
  c = pbNeedles(c, s, d, b, 4.0, 0.44, 1.10, blur, thickness, rimP, glow, turn, w);
  return pbNeedles(c, s, d, b, 5.0, 0.20, 1.20, blur, thickness * 0.7, rimP, glow, turn, w);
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
  let t = u.config.x;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);

  let focusP = clamp(u.zoom_params.x, 0.0, 1.0);
  let bokehP = clamp(u.zoom_params.y, 0.0, 1.0);
  let needleP = clamp(u.zoom_params.z, 0.0, 1.0);
  let rimP = clamp(u.zoom_params.w, 0.0, 1.0) * 2.0;
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.5));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - PB_MAGIC) < 0.01;
  // Under half-float storage a repeated time can read back a hair late: that is no time at all.
  let step1 = fract(fract(t) - s0.x + 1.0);
  let dt = select(0.0, min(step1, 0.1), live && step1 < 0.9);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(1.5)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.6, 2.6, 4.5), vec3<f32>(16.0, 9.0, 18.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 5.0)), 0.0, 1.0);
  let ptrNow = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let ptr = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0)), ptrNow, 1.0 - exp(-dt * 4.0)), live);

  // The focus ring: up the picture is far, down is near. It overshoots and settles.
  let wish = clamp(mix(0.10, 0.80, focusP) + 1.10 * ptrNow.y, 0.06, 1.14);
  let s2 = select(vec4<f32>(wish, 0.0, 0.0, 0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0, -8.0, 0.0, 0.0), vec4<f32>(1.3, 8.0, 1.0, 1.5)), live);
  var focus = s2.x;
  var pull = s2.y;
  for (var i = 0; i < 4; i++) {
    pull += (46.0 * (wish - focus) - 7.5 * pull) * dt * 0.25;
    focus = clamp(focus + pull * dt * 0.25, 0.0, 1.3);
  }

  // Treble grows the frost over a few seconds; in quiet it melts away again.
  let frost = clamp(s2.z + dt * (0.32 * smoothstep(0.03, 0.35, bands.z) * (1.05 - s2.z) - 0.045), 0.0, 1.0);
  let slow = s2.w + (bands.x - s2.w) * (1.0 - exp(-dt * 1.4));

  // ── Loose needles. A beat, or a quick sweep of the pointer, shakes one off.
  var loose: array<vec4<f32>, 3>;
  var waited = 9.0;
  var free = 3;
  for (var i = 0; i < 3; i++) {
    var n1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0), vec4<f32>(0.0), vec4<f32>(8.0, 1.0, 1.0, 1.0)), live);
    if (n1.w > 0.0) {
      n1.x += dt;
      waited = min(waited, n1.x);
      if (n1.x >= PB_FALL) { n1 = vec4<f32>(0.0); }
    }
    if (n1.w <= 0.0 && free == 3) { free = i; }
    loose[i] = n1;
  }
  let hit = bands.x > s2.w + 0.10 && bands.x > 0.14;
  let swept = live && length(ptrNow - ptr) > 0.22;
  if (free < 3 && dt > 0.0 && waited > 1.3 && (hit || swept)) {
    let key = vec2<f32>(floor(fract(t * 0.013) * 4096.0), f32(free) + 5.0);
    // A sweep takes the needle from where the hand is.
    let from1 = select(0.12 + 0.76 * pbHash(key + 3.0), clamp(ptrNow.x / max(aspect * 0.86, 1e-3) + 0.5, 0.06, 0.94), swept);
    loose[free] = vec4<f32>(0.001, 0.02 + 0.96 * pbHash(key), from1, 1.0);
  }

  var w: PbShot;
  w.frost = frost;
  w.arrive = 0.0;
  w.t = t;
  w.aspect = aspect;
  w.px = px;
  w.focus = focus;
  // Holding the button opens the aperture.
  w.open1 = 1.0 + 0.55 * held;
  w.look = vec2<f32>(ptr.x, 0.0);
  w.env = env;
  w.clicks = min(u32(u.config.y), 50u);

  // ── Behind everything: a dark tree, too far out of focus to be more than colour.
  let blob = pbNoise(p * 2.6 + 9.0) * 0.6 + pbNoise(p * 5.3 + 21.0) * 0.4;
  var back = mix(vec3<f32>(0.0045, 0.0110, 0.0125), vec3<f32>(0.014, 0.030, 0.024), blob);
  back += pbGlow(p * 0.8 + 0.2, w) * 0.020 * (0.35 + blob) * (1.0 + 0.6 * env.x);
  back += pbLights(p, mix(0.35, 1.45, bokehP), w);

  // ── The boughs, far to near.
  let thickness = mix(0.45, 1.45, needleP);
  var c = vec4<f32>(back, 0.0);
  var b: PbBough;
  b.at = vec2<f32>(halfW + 0.05, 0.36);
  b.dir = 3.36;
  b.bend = 0.16;
  b.long1 = 0.62;
  b.needle = 0.135;
  b.wide = 0.0019;
  b.pitch = 0.0100;
  b.far = 0.66;
  b.seed = 3.0;
  // Loose needles go in between the boughs, each at its own distance.
  let drawn = array<vec4<f32>, 3>(pbLoose(p, loose[0], rimP, w), pbLoose(p, loose[1], rimP, w), pbLoose(p, loose[2], rimP, w));
  c = pbLay(c, 9.0, 0.66, loose, drawn);
  c = pbBough(c, p, b, thickness, rimP, w);
  c = pbLay(c, 0.66, 0.50, loose, drawn);
  b.at = vec2<f32>(-halfW - 0.06, 0.30);
  b.dir = -0.50;
  b.bend = 0.13;
  b.long1 = 0.80;
  b.needle = 0.205;
  b.wide = 0.0029;
  b.pitch = 0.0125;
  b.far = 0.50;
  b.seed = 1.0;
  c = pbBough(c, p, b, thickness, rimP, w);
  c = pbLay(c, 0.50, 0.40, loose, drawn);
  b.at = vec2<f32>(halfW + 0.08, -0.44);
  b.dir = 2.80;
  b.bend = -0.15;
  b.long1 = 0.92;
  b.needle = 0.255;
  b.wide = 0.0036;
  b.pitch = 0.0145;
  b.far = 0.40;
  b.seed = 2.0;
  c = pbBough(c, p, b, thickness, rimP, w);
  c = pbLay(c, 0.40, 0.10, loose, drawn);
  b.at = vec2<f32>(-halfW * 0.62, -0.66);
  b.dir = 0.72;
  b.bend = -0.30;
  b.long1 = 0.46;
  b.needle = 0.34;
  b.wide = 0.0062;
  b.pitch = 0.0260;
  b.far = 0.10;
  b.seed = 5.0;
  c = pbBough(c, p, b, thickness, rimP, w);
  c = pbLay(c, 0.10, -1.0, loose, drawn);

  var col = c.rgb;
  let vig = p / vec2<f32>(max(aspect, 0.6), 1.0);
  col *= 1.0 - 0.50 * smoothstep(0.10, 0.52, dot(vig, vig));

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = pbAces(hdr);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Needles are solid, lights as solid as they are bright, the dark between them mostly clear.
  let alpha = clamp(max(c.a, 0.40 + 1.2 * lum), 0.0, 1.0);
  let depth = clamp(mix(0.08, 0.78, c.a), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(0.0);
  if (coord.y == 0) {
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), PB_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      stored = vec4<f32>(focus, pull, frost, slow);
    } else if (coord.x < 6) {
      stored = loose[coord.x - 3];
    }
  }
  textureStore(dataTextureA, coord, stored);
}
