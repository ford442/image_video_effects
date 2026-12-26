// ═══════════════════════════════════════════════════════════════════
//  Frosted Cranberry Glass
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-26
//  Ideas: gold-ruby glass by absorption, so thin glass is amber, thick glass is ruby
//         and the ribs of the optic mould stripe the colour by themselves; the ribs,
//         the blower's waves and the seed bubbles are one height field that bends the
//         picture, focuses the candle and catches the rim light; fern fronds and holly
//         cut as real engraving: frosted where cut (the picture blurs behind it),
//         bevelled at the edge, clear along the veins; candlelight soaks into the
//         glass and spreads through it, so the glow trails behind the flame; a click
//         rings the glass, and the etched crystals answer as the chime passes; strings of
//         fine seeds hang deep in the wall, each a lens with a crescent of candle; deep
//         cut edges split the flame into a thin spectrum on their far side; the flame
//         leans, sinks and gutters when it is hurried, then flares; after a click the
//         medallion sings like a goblet rim, standing in four, six and eight antinodes
//  A packing: raw state, never tone-mapped. Rows 1 and up: rgb = light held in the
//         glass 0..4, a = chime energy in the etching 0..1.
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y), 1 = (eased bass,
//         mids, treble, picture seen 0..1), 2 = (eased hold, a picture has been seen,
//         probe phase 0..15, 0), 3 = (flame lean -1.3..1.3, lean speed, draught 0..1,
//         flare 0..1).
// ═══════════════════════════════════════════════════════════════════
//  With a picture bound, the glass stands in front of that picture. With none (or a
//  black one) it stands in front of a Victorian filament lantern in falling snow.
//  All drawing is done in screen space, centred, y up, in screen heights. Storage row
//  0 is the screen bottom until a picture has been seen and the top from then on, so a
//  picture that fades to black leaves the lantern the right way up. A picture that is
//  black from the start cannot be told from no source.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const CG_PI: f32 = 3.14159265359;
const CG_TAU: f32 = 6.28318530718;
const CG_MAGIC: f32 = 5.6875;
const CG_CLICKS: u32 = 4u;
const CG_CHIME: f32 = 0.95;            // speed of the chime through the glass, heights / s
const CG_RIBS: f32 = 8.5;              // optic ribs per screen height
// What each glass takes out of white light, per unit of thickness.
const CG_RUBY: vec3<f32> = vec3<f32>(0.10, 2.55, 1.75);
const CG_AMBER: vec3<f32> = vec3<f32>(0.03, 0.72, 2.30);
const CG_FLAME: vec3<f32> = vec3<f32>(1.0, 0.56, 0.20);

fn cgAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The scene value that the tone curve maps back to y, so clear glass keeps the picture's tones.
fn cgUnAces(y: vec3<f32>) -> vec3<f32> {
  let c = clamp(y, vec3<f32>(0.0), vec3<f32>(0.97));
  let a = 2.51 - 2.43 * c;
  let b = 0.03 - 0.59 * c;
  return (sqrt(b * b + 0.56 * a * c) - b) / (2.0 * a);
}

fn cgHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn cgNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = cgHash(i);
  let b = cgHash(i + vec2<f32>(1.0, 0.0));
  let c = cgHash(i + vec2<f32>(0.0, 1.0));
  let d = cgHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn cgSpectrum(h: f32) -> vec3<f32> {
  let c = 0.5 + 0.5 * cos(CG_TAU * (h + vec3<f32>(0.0, 0.67, 0.34)));
  return c * c * 1.5;
}

// Brightest of an n x n lattice over the source; at = the sample's place in its cell.
fn cgProbe(n: i32, at: vec2<f32>) -> f32 {
  var hit = 0.0;
  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      let o = (vec2<f32>(f32(i), f32(j)) + at) / f32(n);
      hit = max(hit, dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0)));
    }
  }
  return hit;
}

// ── The glass ───────────────────────────────────────────────────────
// Thickness, 0..1 or so: optic ribs that swirl a little, waves left by the blower's breath.
fn cgBody(p: vec2<f32>, clear: f32) -> f32 {
  let swirl = p.x + 0.16 * p.y + 0.030 * sin(p.y * 3.1 + 0.6);
  let rib = 0.5 - 0.5 * cos(swirl * CG_RIBS * CG_TAU);
  // The medallion was ground flat and polished: only a ghost of the mould is left there.
  let mould = mix(0.40, 0.085, clear);
  let wave = cgNoise(p * vec2<f32>(3.1, 2.2) + 4.0) + 0.45 * cgNoise(p * vec2<f32>(7.3, 5.1) + 11.0);
  let cord = cgNoise(vec2<f32>(p.x * 5.0 + 1.6 * cgNoise(p * 1.7), p.y * 26.0));
  return mould * sqrt(rib + 0.10) + 0.40 - 0.75 * mould + 0.34 * wave + 0.022 * cord;
}

// Seeds: small bubbles drawn long as the glass was pulled. xy = slope, z = rim light, w = inside.
fn cgSeeds(p: vec2<f32>) -> vec4<f32> {
  var out = vec4<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let sc = 6.0 + 7.0 * f32(k);
    let g = p * sc + f32(k) * 13.7;
    let id = floor(g);
    let h = cgHash(id + 71.0);
    if (h < 0.80) { continue; }
    let c = 0.25 + 0.5 * vec2<f32>(cgHash(id + 5.0), cgHash(id + 9.0));
    let r = 0.035 + 0.060 * fract(h * 17.0);
    let q = (fract(g) - c) / vec2<f32>(r, r * (1.3 + 1.2 * fract(h * 31.0)));
    let d = length(q);
    if (d > 1.3) { continue; }
    let in1 = smoothstep(1.06, 0.94, d);
    out += vec4<f32>(q * d * d * in1, exp(-(d - 0.93) * (d - 0.93) * 90.0), in1);
  }
  return out;
}

// Fine seeds hanging in the depth of the wall, in strings drawn out by the pull. far = unit
// vector away from the flame, slip = parallax. x = crescents of candle, y = their dark rims.
fn cgDeepSeeds(p: vec2<f32>, far: vec2<f32>, slip: vec2<f32>, px: f32) -> vec2<f32> {
  var out = vec2<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let sc = 23.0 + 13.0 * fk;
    let w = p + slip * (0.020 + 0.026 * fk) + fk * 5.3;
    let string1 = cgNoise(vec2<f32>((w.x + 0.05 * sin(w.y * 2.3)) * 9.0, w.y * 1.4 + 30.0 * fk));
    if (string1 < 0.52) { continue; }
    let g = w * sc;
    let id = floor(g);
    let h = cgHash(id + 133.0 + fk * 9.0);
    if (h < 0.58) { continue; }
    let r = (0.10 + 0.13 * fract(h * 29.0)) * smoothstep(0.52, 0.66, string1);
    let c = 0.28 + 0.44 * vec2<f32>(cgHash(id + 41.0), cgHash(id + 43.0));
    let q = (fract(g) - c) / max(r, 1e-3);
    let d = length(q);
    if (d > 1.7) { continue; }
    let soft = 0.16 + px * sc / max(r, 1e-3);
    let ball = smoothstep(1.0 + soft, 1.0 - soft, d);
    let side = clamp(dot(q, far) / max(d, 1e-3), 0.0, 1.0);
    let crescent = exp(-(d - 0.70) * (d - 0.70) * 16.0) * side * side;
    let point = exp(-dot(q - far * 0.35, q - far * 0.35) * 22.0);
    let fade = smoothstep(0.02, 0.10, r) * (1.0 - 0.35 * fk);
    out += vec2<f32>((crescent + 0.9 * point) * ball, exp(-(d - 0.95) * (d - 0.95) * 30.0)) * fade;
  }
  return out;
}

// ── The engraving ───────────────────────────────────────────────────
// A frond along an arc from b, heading th, bending left by 1 / rad.
fn cgFern(q: vec2<f32>, b: vec2<f32>, th: f32, rad: f32, len: f32, big: f32, px: f32) -> f32 {
  let c = b + rad * vec2<f32>(-sin(th), cos(th));
  let v = q - c;
  let r = length(v);
  if (abs(r - abs(rad)) > big * 1.15) { return 0.0; }
  var a = atan2(v.y, v.x) - (th - 0.5 * CG_PI);
  a = a - CG_TAU * floor(a / CG_TAU + 0.5);
  let s = a * rad;
  let d = r - rad;
  let u1 = s / len;
  if (u1 < -0.10 || u1 > 1.05) { return 0.0; }
  let ad = abs(d);
  let stem = smoothstep(px, -px, ad - 0.0042 * (1.0 - 0.75 * clamp(u1, 0.0, 1.0))) * step(0.0, u1) * step(u1, 1.0);
  // Leaflets lean toward the tip, close ranks, and shorten along the frond.
  let pitch = 0.0235;
  let sl = s - ad * 0.62 - ad * ad * 2.4;
  let g = sl / pitch + 0.5 * step(0.0, d);
  let id = floor(g);
  let uc = clamp((id + 0.5) * pitch / len, 0.0, 1.0);
  let long1 = big * pow(1.0 - uc, 0.75) * smoothstep(-0.06, 0.30, uc) * (0.94 + 0.12 * cgHash(vec2<f32>(id, sign(d))));
  if ((id + 0.5) * pitch < 0.0 || uc >= 1.0 || long1 < 0.004) { return stem; }
  let k = ad / long1;
  let lobes = 0.70 + 0.30 * abs(cos(ad / pitch * 4.4));
  let half1 = pitch * 0.47 * sqrt(max(1.0 - k * k, 0.0)) * lobes;
  let e = abs(fract(g) - 0.5) * pitch;
  let leaf = smoothstep(px, -px, e - half1) * step(k, 1.0);
  let vein = smoothstep(0.0006 + px, 0.0006, e) * step(k, 0.86);
  return max(stem, leaf * (0.60 + 0.40 * clamp((half1 - e) / (pitch * 0.3), 0.0, 1.0)) * (1.0 - 0.75 * vein));
}

// A holly leaf from b along angle th: spines where the scallops meet, veins left clear.
fn cgHolly(q0: vec2<f32>, b: vec2<f32>, th: f32, len: f32, px: f32) -> f32 {
  let c = cos(th);
  let s = sin(th);
  let r = q0 - b;
  let q = vec2<f32>(r.x * c + r.y * s, r.y * c - r.x * s) / len;
  if (q.x < -0.05 || q.x > 1.05 || abs(q.y) > 0.40) { return 0.0; }
  let k = clamp(q.x, 0.0, 1.0);
  let y = q.y - 0.05 * sin(k * CG_PI);
  let spine = 1.0 - abs(sin((k * 0.94 + 0.03) * CG_PI * 4.0));
  let half1 = (0.17 + 0.17 * spine * spine) * pow(sin(CG_PI * clamp(k * 0.93 + 0.05, 0.0, 1.0)), 0.65);
  let m = smoothstep(px / len, -px / len, abs(y) - half1);
  let mid = smoothstep(0.012 + px / len, 0.008, abs(y));
  let vg = (k - abs(y) * 0.75) * 7.0;
  let side = smoothstep(0.10 + 5.0 * px / len, 0.05, abs(fract(vg) - 0.5)) * step(abs(y), half1 * 0.80);
  return m * (0.66 + 0.34 * clamp((half1 - abs(y)) * 9.0, 0.0, 1.0)) * (1.0 - 0.85 * max(mid, 0.6 * side));
}

fn cgBerry(q: vec2<f32>, b: vec2<f32>, r: f32, px: f32) -> f32 {
  let d = length(q - b);
  let glint = smoothstep(r * 0.34, r * 0.16, length(q - b - vec2<f32>(-r * 0.3, r * 0.3)));
  return smoothstep(px, -px, d - r) * (1.0 - 0.9 * glint) * (1.0 - 0.8 * smoothstep(0.0012 + px, 0.0006, abs(d - r * 0.80)));
}

fn cgSprig(q: vec2<f32>, b: vec2<f32>, th: f32, s: f32, px: f32) -> f32 {
  if (length(q - b) > 0.27 * s) { return 0.0; }
  var m = cgHolly(q, b, th + 0.62, 0.20 * s, px);
  m = max(m, cgHolly(q, b, th - 0.62, 0.20 * s, px));
  m = max(m, cgHolly(q, b, th + 2.55, 0.15 * s, px));
  let f = vec2<f32>(cos(th), sin(th));
  let l = vec2<f32>(-f.y, f.x);
  m = max(m * smoothstep(0.018 * s, 0.024 * s, length(q - b - f * 0.028 * s)), cgBerry(q, b + f * 0.030 * s, 0.0165 * s, px));
  m = max(m, cgBerry(q, b - f * 0.004 * s + l * 0.024 * s, 0.0155 * s, px));
  return max(m, cgBerry(q, b - f * 0.004 * s - l * 0.024 * s, 0.0150 * s, px));
}

// The oval medallion. x = signed distance, y = angle round it, z = scale of the pattern.
fn cgOval(p: vec2<f32>, halfW: f32) -> vec3<f32> {
  let k = clamp(halfW / 0.80, 0.42, 1.0);
  let q = p / k;
  let w = halfW / k;
  let ax = vec2<f32>(w * 0.60, min(0.34 / k, w * 0.72));
  let el = length(q / ax);
  let gd = length(q / (ax * ax));
  return vec3<f32>(el * (el - 1.0) / max(gd, 1e-4), atan2(abs(q.y) * ax.x, abs(q.x) * ax.y), k);
}

// x = ornament cut deep, y = satin ground lightly into the glass.
fn cgEtch(p: vec2<f32>, halfW: f32, px0: f32) -> vec2<f32> {
  // The pattern is cut to the frame: smaller on a narrow one.
  let oval = cgOval(p, halfW);
  let k = oval.z;
  let q = vec2<f32>(abs(p.x), p.y) / k;
  let w = halfW / k;
  let h = 0.5 / k;
  let px = px0 / k;
  // The clear medallion, framed by two cut lines and a row of pearls.
  let ed = oval.x;
  var orn = smoothstep(0.0030 + px, 0.0018, abs(ed)) * 0.9;
  orn = max(orn, smoothstep(0.0016 + px, 0.0006, abs(ed - 0.030)) * 0.8);
  let beads = 22.0;
  let ba = (fract(oval.y * beads / CG_PI + 0.5) - 0.5) * CG_PI / beads * length(q);
  orn = max(orn, smoothstep(0.0062 + px, 0.0045, length(vec2<f32>(ba, ed - 0.0155))));
  var ground = smoothstep(-px, px, ed) * (0.55 + 0.45 * smoothstep(0.0, 0.16, ed));

  orn = max(orn, cgFern(q, vec2<f32>(0.115, -h + 0.052), 0.10, 0.62, 0.86, 0.118, px));
  orn = max(orn, cgFern(q, vec2<f32>(w - 0.050, -0.075), 1.66, 0.52, 0.80, 0.105, px));
  // A young frond, still curled.
  orn = max(orn, cgFern(q, vec2<f32>(w - 0.235, -h + 0.045), 0.62, 0.17, 0.42, 0.055, px));
  orn = max(orn, cgSprig(q, vec2<f32>(0.0, -h + 0.075), 0.5 * CG_PI, 1.0, px));
  orn = max(orn, cgSprig(q, vec2<f32>(w - 0.080, -0.075), 2.75, 0.86, px));
  orn = max(orn, cgSprig(q, vec2<f32>(0.0, h - 0.060), -0.5 * CG_PI, 0.86, px));
  // Cut stars scattered over the satin ground.
  let g = q * 9.5 + 3.0;
  let id = floor(g);
  let sh = cgHash(id + 17.0);
  let sq = (fract(g) - 0.3 - 0.4 * vec2<f32>(sh, cgHash(id + 23.0))) / 9.5;
  let sr = 0.010 + 0.007 * fract(sh * 13.0);
  let hx = min(abs(sq.y), min(abs(dot(sq, vec2<f32>(0.8660254, 0.5))), abs(dot(sq, vec2<f32>(0.8660254, -0.5)))));
  let star = smoothstep(0.0011 + px, 0.0003, hx + max(length(sq) - sr, 0.0) + 0.0009 * length(sq) / sr) * step(0.45, sh);
  orn = max(orn, star * step(0.075, ed) * step(orn, 0.02) * 0.9);
  return vec2<f32>(orn, ground);
}

// ── What stands behind the glass when there is no picture ───────────
fn cgSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

fn cgLantern(p: vec2<f32>, blur: f32, t: f32, heat: f32, size: f32) -> vec3<f32> {
  // Blue dusk over snow.
  var c = mix(vec3<f32>(0.034, 0.050, 0.125), vec3<f32>(0.005, 0.009, 0.034), smoothstep(-0.30, 0.42, p.y));
  let bank = -0.285 + 0.030 * sin(p.x * 3.3 + 0.7) + 0.012 * sin(p.x * 8.0);
  let lampAt = vec2<f32>(0.0, -0.005);
  let to = p - lampAt;
  let r = length(to);
  let glowC = CG_FLAME * (0.9 + 0.8 * heat);
  let snowC = vec3<f32>(0.075, 0.100, 0.19) + glowC * 0.42 * exp(-r * 4.2);
  c = mix(c, snowC, smoothstep(0.012 + blur, -0.012 - blur, p.y - bank));
  // Snow bokeh: soft discs with a bright rim, near ones larger; the lantern warms them.
  for (var k = 0; k < 4; k++) {
    let fk = f32(k);
    let sc = 9.5 - 2.0 * fk;
    let g = p * sc + vec2<f32>(0.45 * sin(t * (0.21 + 0.04 * fk) + fk * 2.1 + p.y * 2.0) + fk * 5.3 - t * 0.05, t * (0.24 + 0.10 * fk));
    let id = floor(g);
    let h = cgHash(id + fk * 37.0);
    if (h < 0.42) { continue; }
    let o = 0.30 + 0.40 * vec2<f32>(cgHash(id + 3.0), cgHash(id + 6.0));
    let d = length(fract(g) - o) / sc;
    let sz = (0.008 + 0.0075 * fk) * (0.55 + 0.75 * fract(h * 23.0));
    let soft = 0.0025 + blur * 0.8;
    let disc = smoothstep(sz + soft, sz - soft, d) * (0.55 + 0.45 * smoothstep(sz * 0.4, sz, d));
    let tone = mix(vec3<f32>(0.34, 0.46, 0.78), glowC * 1.25, clamp(exp(-r * 3.6) * 1.5, 0.0, 1.0));
    c += tone * disc * (0.16 + 0.34 * fract(h * 7.0)) * (0.75 + 0.25 * sin(t * (0.5 + h) + h * 40.0));
  }
  // The lantern's light in the snowy air.
  c += glowC * (0.34 * exp(-r * 6.0) + 0.030 * exp(-r * 2.2));

  // Hanging chain, brass crown, blown globe, base.
  let q = to / (0.225 * size);
  let bl = blur / (0.225 * size) + 0.004;
  if (abs(q.x) < 1.1 && q.y > -1.55) {
    let chain = max(abs(q.x) - 0.022 - 0.016 * step(0.0, sin(q.y * 34.0)), 1.55 - q.y);
    let globe = length(vec2<f32>(q.x / 0.62, q.y / 0.86)) - 1.0;
    let gin = smoothstep(bl * 2.0, -bl * 2.0, globe);
    if (gin > 0.0) {
      var g2 = c * 0.35 + glowC * (0.30 + 0.75 * exp(-dot(q, q) * 2.4));
      // A squirrel-cage filament on its glass stem.
      var fd = 1e3;
      let rot = 0.25 * sin(t * 0.11);
      for (var k = 0; k < 9; k++) {
        let a0 = (f32(k) / 9.0) * CG_TAU + rot;
        let a1 = (f32(k) + 0.5) / 9.0 * CG_TAU + rot;
        let a2 = (f32(k) + 1.0) / 9.0 * CG_TAU + rot;
        let top = vec2<f32>(0.20 * cos(a1), 0.36 + 0.030 * sin(a1));
        fd = min(fd, cgSeg(q, vec2<f32>(0.26 * cos(a0), -0.34 + 0.040 * sin(a0)), top));
        fd = min(fd, cgSeg(q, top, vec2<f32>(0.26 * cos(a2), -0.34 + 0.040 * sin(a2))));
      }
      let thin = 0.010 + bl * 0.8;
      let core = exp(-fd * fd / (thin * thin)) * 0.014 / (0.006 + bl * 0.55 + 0.008);
      g2 += vec3<f32>(1.0, 0.74, 0.36) * core * (2.0 + 2.4 * heat) + glowC * exp(-fd * 11.0) * (0.8 + 1.0 * heat);
      let stem = max(abs(q.x) - 0.020, max(q.y - 0.36, -0.80 - q.y));
      g2 = mix(g2, glowC * 0.55, 0.55 * smoothstep(bl, -bl, stem));
      // Highlights on the globe itself.
      let e = 1.0 + globe;
      g2 += vec3<f32>(0.75, 0.62, 0.50) * smoothstep(0.86, 0.99, e) * 0.35;
      g2 += vec3<f32>(0.55, 0.65, 0.9) * smoothstep(0.05 + bl, 0.0, abs(length(q - vec2<f32>(0.10, 0.0)) - 0.60)) * smoothstep(-0.25, -0.40, q.x) * 0.45;
      c = mix(c, g2, gin);
    }
    let dome = max(length(vec2<f32>(q.x / 0.50, (q.y - 0.72) / 0.40)) - 1.0, 0.72 - q.y) * 0.4;
    let brim = max(abs(q.x) - 0.60, abs(q.y - 0.72) - 0.035);
    let knob = length(q - vec2<f32>(0.0, 1.17)) - 0.075;
    let loop1 = abs(length(q - vec2<f32>(0.0, 1.40)) - 0.13) - 0.026;
    let foot = max(abs(q.x) - 0.40 - 0.22 * smoothstep(-0.80, -1.06, q.y), abs(q.y + 0.92) - 0.13);
    let bars = max(min(abs(abs(q.x) - 0.60 * sqrt(max(1.0 - q.y * q.y * 0.95, 0.0))), abs(q.x)) - 0.014, abs(q.y + 0.04) - 0.76);
    let brass = min(min(min(dome, brim), min(knob, loop1)), min(foot, min(bars, chain)));
    let bm = smoothstep(bl, -bl, brass);
    if (bm > 0.0) {
      let bend = clamp(q.x / 0.5, -1.0, 1.0);
      let shine = 0.12 + 0.75 * pow(clamp(1.0 - abs(bend + 0.45) * 1.7, 0.0, 1.0), 2.0) + 0.30 * pow(clamp(1.0 - abs(bend - 0.62) * 3.0, 0.0, 1.0), 2.0);
      let under = clamp(0.5 - q.y * 0.45, 0.0, 1.0);
      var b1 = vec3<f32>(1.0, 0.60, 0.20) * shine * (0.45 + 0.6 * under) + glowC * 0.10 * under;
      // Snow on the crown.
      b1 = mix(b1, vec3<f32>(0.42, 0.50, 0.70), smoothstep(0.02, -0.02, dome) * smoothstep(0.92, 1.02, q.y + 0.12 * cgNoise(q * 9.0)));
      c = mix(c, b1, bm);
    }
  }
  return c;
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
  let halfW = 0.5 * aspect;
  let px = 1.0 / max(dimsF.y, 1.0);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;

  let rubyP = clamp(u.zoom_params.x, 0.0, 1.0);
  let etchP = clamp(u.zoom_params.y, 0.0, 1.0);
  let candleP = clamp(u.zoom_params.z, 0.0, 1.0);
  let bendP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - CG_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.2, 2.0, 6.0), vec3<f32>(12.0, 7.0, 24.0), bands > s1.xyz)));
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0, 1.0, 15.0, 0.0)), live);
  let held0 = s2.x;
  let held = held0 + (select(0.0, 1.0, down) - held0) * (1.0 - exp(-dt * 6.0));
  // genPointerUv() has y up, which is this shader's drawing space in both modes.
  let ptrNow = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let ptr = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0)), ptrNow, 1.0 - exp(-dt * 5.0)), live);

  // Is a picture bound? The generator stage clears the source to black. A dark
  // moment in a video must not drop to the lantern, so the answer lingers. One state
  // texel searches a 32 x 32 lattice that steps through 16 places in its cells, so a
  // small bright subject is found too; everyone else reads its answer a frame later.
  // A cold start has no answer yet, so each pixel takes a quick look for itself.
  var seen = s1.w;
  if (!live) {
    seen = select(0.0, 1.0, cgProbe(4, vec2<f32>(0.5)) > 0.02);
  }
  let hasSource = seen > 0.0;
  let pictured = hasSource || s2.y > 0.5;
  let p = vec2<f32>((suv.x - 0.5) * aspect, select(suv.y - 0.5, 0.5 - suv.y, pictured));

  // ── The candle circles behind the glass on the side the pointer calls it to. Left
  //    alone in the middle, it walks a slow orbit of its own.
  let call = length(ptr);
  let idle = vec2<f32>(0.40 * cos(t * 0.27), 0.23 * sin(t * 0.27) - 0.03) * vec2<f32>(min(halfW / 0.6, 1.0), 1.0);
  let orbit = ptr / max(call, 1e-4) * clamp(call, 0.17, 0.95);
  let candle = mix(idle, orbit, smoothstep(0.03, 0.17, call));
  let flick = 1.0 + 0.055 * sin(t * 8.3 + 1.3 * sin(t * 3.1)) + 0.035 * sin(t * 13.7);
  // Hurried along, the flame leans back on a spring, sinks and gutters; then it flares.
  let s3 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3, 0), 0), vec4<f32>(-1.3, -14.0, 0.0, 0.0), vec4<f32>(1.3, 14.0, 1.0, 1.0)), live);
  let rush = select(vec2<f32>(0.0), (ptrNow - clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0))) * 5.0, live);
  let gale = clamp(length(rush) * 0.75 - 0.10, 0.0, 1.0);
  let draught = s3.z + (gale - s3.z) * (1.0 - exp(-dt * select(1.9, 9.0, gale > s3.z)));
  let flare = s3.w + (clamp((draught - gale) * 1.7, 0.0, 1.0) * (1.0 - draught) * 2.0 - s3.w) * (1.0 - exp(-dt * 6.0));
  var lean = s3.xy;
  for (var i = 0; i < 4; i++) {
    lean.y += (-95.0 * lean.x - 4.6 * lean.y - 70.0 * clamp(rush.x, -1.6, 1.6)) * dt * 0.25;
    lean.x = clamp(lean.x + lean.y * dt * 0.25, -1.3, 1.3);
  }
  let gutter = (1.0 - 0.46 * draught + 0.34 * flare) * (1.0 + 0.06 * draught * sin(t * 15.0 + 2.0 * sin(t * 6.1)));
  let warmth = flick * gutter * mix(0.15, 1.75, candleP) * (1.0 + 0.55 * env.x + 0.85 * held);

  // ── The chime: a ring through the glass, and the bow it leaves in the surface.
  var front = 0.0;
  var ringSlope = vec2<f32>(0.0);
  let oval = cgOval(p, halfW);
  let rimN = p / max(length(p), 1e-3);
  let rimBand = exp(-oval.x * oval.x / 0.0011);
  var sing = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, CG_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.5) { continue; }
    let to = p - (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    let d = length(to);
    let f = d - age * CG_CHIME;
    let fade = exp(-age * 0.95) * smoothstep(3.5, 2.6, age);
    front = max(front, exp(-f * f / 0.0020) * fade);
    let wake = smoothstep(0.02, -0.02, f) * exp(f * 7.0) * fade;
    ringSlope += to / max(d, 1e-4) * sin(f * 105.0) * (wake + exp(-f * f / 0.002) * fade) * 0.55;
    // Goblet ring: once the front has reached the rim of the medallion it stands in
    // antinodes, turned to face the click. Even and odd modes all close round the oval.
    let since = age - d / CG_CHIME;
    if (since > 0.0 && rimBand > 0.004) {
      let at = p - to;
      let turn1 = atan2(p.y, p.x + 1e-5) - atan2(at.y, at.x + 1e-5);
      let loud = (vec3<f32>(0.42, 0.30, 0.22) + vec3<f32>(0.75, 0.70, 0.75) * min(env, vec3<f32>(1.2))) * exp(-since * vec3<f32>(0.75, 1.05, 1.4));
      let mode = dot(loud, cos(turn1 * vec3<f32>(2.0, 3.0, 4.0)) * cos(since * vec3<f32>(4.3, 6.1, 8.3)));
      sing += mode * smoothstep(0.0, 0.16, since) * smoothstep(3.5, 2.5, age);
    }
  }

  sing = clamp(sing, -1.6, 1.6) * rimBand;
  ringSlope += rimN * sing * cos(oval.x * 120.0) * 1.5;

  // ── Surface: slope of the glass here, seeds, and the whole pane curving away at the sides.
  let eps = 0.0024;
  let clear = smoothstep(0.015, -0.06, oval.x);
  let b0 = cgBody(p, clear);
  let slope = vec2<f32>(cgBody(p + vec2<f32>(eps, 0.0), clear) - b0, cgBody(p + vec2<f32>(0.0, eps), clear) - b0) / eps;
  let seeds = cgSeeds(p);
  let turn = p.x / halfW;
  let away = vec2<f32>(turn * abs(turn) * turn * turn, 0.0) * 0.55;

  // The engraving and the bevel along its edges.
  var cut = vec2<f32>(0.0);
  var bevel = vec2<f32>(0.0);
  if (etchP > 0.0) {
    cut = cgEtch(p, halfW, px);
    let ee = max(px * 1.1, 0.0011);
    bevel = vec2<f32>(cgEtch(p + vec2<f32>(ee, 0.0), halfW, px).x, cgEtch(p + vec2<f32>(0.0, ee), halfW, px).x) - cut.x;
  }
  let ornament = cut.x * smoothstep(0.0, 0.35, etchP);
  let frost = clamp(ornament * (0.45 + 0.55 * etchP) + cut.y * 0.50 * etchP * etchP * (1.0 - ornament * 0.4), 0.0, 1.0);

  // ── Light through: bend the view, split it a little, blur it where the glass is cut.
  let lens = mix(0.0, 0.024, bendP);
  let refr = (slope * 0.105 + away * 1.6 + ringSlope * 0.30) * lens - seeds.xy * 0.030 * (0.3 + bendP) - bevel * 0.020 * etchP;
  let q = p + clamp(refr, vec2<f32>(-0.12), vec2<f32>(0.12));
  let blurR = 0.0010 + 0.030 * frost * (0.35 + 0.65 * etchP);
  let heat = clamp(0.35 + 0.95 * env.x + 0.35 * held, 0.0, 2.0) * mix(0.7, 1.25, candleP);
  var back = vec3<f32>(0.0);
  var backA = 1.0;
  if (hasSource) {
    let toUv = vec2<f32>(1.0 / aspect, -1.0);
    let split = refr * mix(0.10, 0.22, bendP);
    let taps = select(3, 9, frost > 0.04);
    var acc = vec3<f32>(0.0);
    var accA = 0.0;
    let spin = cgHash(vec2<f32>(coord)) * CG_TAU;
    for (var i = 0; i < taps; i++) {
      let a = f32(i) * 2.39996 + spin * step(3.5, f32(taps));
      let r = blurR * sqrt((f32(i) + 0.3) / f32(taps));
      let o = r * vec2<f32>(cos(a), sin(a));
      let c0 = clamp((q + o + split) * toUv + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
      let c1 = clamp((q + o) * toUv + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
      let c2 = clamp((q + o - split) * toUv + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
      let m = textureSampleLevel(readTexture, u_sampler, c1, 0.0);
      acc += vec3<f32>(textureSampleLevel(readTexture, u_sampler, c0, 0.0).r, m.g, textureSampleLevel(readTexture, u_sampler, c2, 0.0).b);
      accA += m.a;
    }
    back = cgUnAces(acc / f32(taps)) * 1.25;
    backA = clamp(accA / f32(taps), 0.0, 1.0);
  } else {
    back = cgLantern(q, blurR * 0.8, t, heat, oval.z) * 1.10;
  }

  // ── The flame itself, seen through the same glass.
  let fq = q - candle;
  let fr = length(fq);
  let tall = 0.052 * (1.0 + 0.30 * held + 0.12 * env.x) * (1.0 - 0.42 * draught + 0.30 * flare);
  let leanX = 0.10 * sin(t * 2.3) + 0.05 * sin(t * 5.9);
  let fy = fq.y / tall;
  let bow1 = max(fy + 0.4, 0.0);
  let fx = (fq.x - leanX * bow1 * 0.016 - lean.x * bow1 * bow1 * 0.026) / (tall * 0.36);
  let shape = length(vec2<f32>(fx * (1.0 + 0.55 * max(fy, 0.0)), fy - 0.08));
  let fsoft = 0.18 + blurR * 26.0;
  let flame = smoothstep(1.0 + fsoft, 1.0 - fsoft - 0.35, shape);
  back += mix(vec3<f32>(1.0, 0.42, 0.10), vec3<f32>(1.0, 0.83, 0.48), smoothstep(0.95, 0.25, shape)) * flame * 2.7 * warmth * smoothstep(0.0, 0.12, candleP + 0.02);
  // Starved of air, only the blue root still burns well.
  back += vec3<f32>(0.10, 0.28, 1.0) * draught * flame * smoothstep(0.1, -0.8, fy) * 1.8 * smoothstep(0.0, 0.12, candleP + 0.02);
  back += CG_FLAME * warmth * (0.15 * exp(-fr * 8.0) + 0.016 / (0.05 + fr * fr * 34.0));

  // ── Gold-ruby absorption. Heat and thin glass strike amber, thick glass ruby.
  let thick = clamp(0.30 + 0.95 * b0 + 0.35 * dot(away, away) * 3.0 - 0.45 * seeds.w, 0.08, 2.2);
  let toC = p - candle;
  let near = exp(-dot(toC, toC) * 6.5);
  let hearth = select(0.55 * exp(-dot(p, p) * 26.0), 0.0, hasSource);
  let amber = clamp(hearth + 0.66 * near * min(warmth, 1.6) + 0.16 * smoothstep(0.62, 0.34, b0) + 0.42 * smoothstep(-0.22, -0.54, p.y) - 0.08, 0.0, 1.0);
  let sigma = mix(CG_RUBY, CG_AMBER, amber) * mix(0.06, 1.75, rubyP);
  let pass1 = exp(-sigma * thick);
  var col = back * pass1;
  // A thread of white light always leaks past the colour, so the picture stays readable.
  col += dot(back, vec3<f32>(0.25, 0.55, 0.20)) * vec3<f32>(0.095, 0.046, 0.058);

  // ── Caustics inside the wall: two webs that slide against each other as the flame moves.
  let cq = p + toC * 0.10;
  let warp1 = vec2<f32>(cgNoise(cq * 5.0 + candle * 3.0), cgNoise(cq * 5.0 + 8.0 - candle * 3.0)) - 0.5;
  let w1 = cgNoise(cq * vec2<f32>(15.0, 7.5) + warp1 * 2.6 - candle * 7.0 + vec2<f32>(t * 0.10, 0.0));
  let w2 = cgNoise(cq * vec2<f32>(11.0, 9.0) - warp1 * 2.2 + candle * 5.0 + vec2<f32>(20.0, -t * 0.12));
  let web = 0.50 * pow(clamp(1.0 - abs(w1 + w2 - 1.0) * 1.7, 0.0, 1.0), 4.0) + 0.30 * pow(clamp(1.0 - abs(w1 - w2) * 1.9, 0.0, 1.0), 5.0);
  // The ribs are lenses too: each throws a bright line on the side away from the flame.
  let throw1 = clamp(-dot(slope, toC / max(length(toC), 1e-3)) * 0.10, 0.0, 1.0);
  let reach = exp(-length(toC) * 3.1);
  let caustic = (web * 0.85 + 1.5 * throw1 * throw1) * reach * warmth * (1.0 + 0.5 * env.y);
  col += mix(vec3<f32>(1.0, 0.16, 0.10), vec3<f32>(1.0, 0.66, 0.26), clamp(amber + 0.35 * web, 0.0, 1.0)) * caustic * 0.30;
  // Fine seeds deep in the wall, behind the engraving.
  let farSide = toC / max(length(toC), 1e-3);
  let deep = cgDeepSeeds(p + refr * 0.5, farSide, candle, px);
  col *= 1.0 - 0.22 * deep.y * (1.0 - 0.8 * frost);
  col += (mix(vec3<f32>(1.0, 0.52, 0.34), vec3<f32>(1.0, 0.84, 0.52), amber) * reach * warmth * 1.5 + vec3<f32>(0.20, 0.10, 0.12)) * deep.x * (1.0 - 0.85 * frost);

  // ── Subsurface: the glass drinks the candle's light, passes it on, and lets it go slowly.
  let at = max(coord, vec2<i32>(0, 1));
  let was = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, at, 0), vec4<f32>(0.0), vec4<f32>(4.0)), live);
  let st = max(i32(round(dimsF.y / 200.0)), 1);
  let lo = vec2<i32>(0, 1);
  let hi = dimsI - 1;
  let around = (textureLoad(dataTextureC, clamp(at + vec2<i32>(st, 0), lo, hi), 0).rgb
              + textureLoad(dataTextureC, clamp(at - vec2<i32>(st, 0), lo, hi), 0).rgb
              + textureLoad(dataTextureC, clamp(at + vec2<i32>(0, st), lo, hi), 0).rgb
              + textureLoad(dataTextureC, clamp(at - vec2<i32>(0, st), lo, hi), 0).rgb) * 0.25;
  let soak = CG_FLAME * warmth * (1.5 * exp(-dot(toC, toC) * 34.0) + 0.34 * exp(-dot(toC, toC) * 7.5) + 0.8 * caustic);
  var body = soak * 0.35;
  if (live) {
    let spread = mix(was.rgb, clamp(around, vec3<f32>(0.0), vec3<f32>(4.0)), 0.72);
    // Red travels farthest in this glass, blue hardly at all.
    let keep = exp(-dt * vec3<f32>(1.15, 1.75, 3.2));
    body = clamp(spread * keep + soak * dt * 1.35, vec3<f32>(0.0), vec3<f32>(4.0));
  }
  let ember = body * mix(vec3<f32>(1.0, 0.085, 0.11), vec3<f32>(1.0, 0.44, 0.12), amber) * (0.25 + 0.55 * thick);
  col += ember * 0.36 * mix(0.55, 1.15, rubyP);

  // ── Frost: cut glass scatters what reaches it, white with a blush.
  let grain = 0.80 + 0.40 * cgNoise(p * 330.0) * smoothstep(0.004, 0.0015, px);
  let sky = vec3<f32>(0.17, 0.18, 0.25);
  let glow = body * vec3<f32>(1.0, 0.66, 0.50) * 0.85 + CG_FLAME * reach * warmth * 0.26;
  let lum = dot(back, vec3<f32>(0.25, 0.55, 0.20));
  let milk = (sky * (0.42 + 1.15 * ornament) + glow + vec3<f32>(1.0, 0.80, 0.80) * lum * 0.42) * grain;
  col = mix(col, milk, frost * mix(0.40, 0.84, etchP));
  // Bevels: the side turned to the flame burns gold, the other side drops to garnet.
  let toFlame = -toC / max(length(toC), 1e-3);
  let bl = dot(bevel, -toFlame) * etchP;
  col += CG_FLAME * clamp(bl, 0.0, 1.0) * (0.35 + 1.5 * reach * warmth) + vec3<f32>(0.42, 0.50, 0.66) * clamp(dot(bevel, vec2<f32>(0.5, -0.86)), 0.0, 1.0) * 0.30 * etchP;
  col *= 1.0 - 0.45 * clamp(-bl, 0.0, 1.0);
  // Prism fringes: past a deep edge, on the side away from the flame, its light comes
  // out sorted: amber next to the cut, then green, then violet.
  let prism = max(reach * warmth - 0.03, 0.0) * etchP * etchP;
  if (prism > 0.004 && cut.x < 0.98) {
    // One look back toward the flame at a softened cut: how far down its slope this
    // place lies is how far the light has been turned.
    let sw = max(0.0016, px * 0.8);
    let v = cgEtch(p + toFlame * sw * 1.4, halfW, px + sw).x * (1.0 - cut.x);
    let g = (v - 0.42) / 0.17;
    let b1 = (v - 0.19) / 0.12;
    col += (vec3<f32>(1.0, 0.46, 0.06) * smoothstep(0.42, 0.85, v) + vec3<f32>(0.10, 0.80, 0.34) * 0.45 * exp(-g * g) + vec3<f32>(0.36, 0.20, 1.0) * 0.55 * exp(-b1 * b1) * smoothstep(0.02, 0.10, v)) * min(prism, 1.2) * 1.5;
  }
  // The singing rim: gold along the cut lines, swelling at each antinode.
  col += vec3<f32>(1.0, 0.76, 0.46) * sing * sing * (0.34 + 1.6 * ornament) * (0.45 + 0.55 * cos(oval.x * 120.0));

  // ── Chime: etched crystals flash as the ring passes and twinkle on in their own pitch.
  let ringing = clamp(max(front * (0.10 + 0.90 * frost), was.a * exp(-dt * 1.7) - 0.01 * dt), 0.0, 1.0);
  let cg = p * 118.0;
  let cid = floor(cg);
  let ch = cgHash(cid + 31.0);
  let cd = fract(cg) - 0.5 - 0.5 * (vec2<f32>(cgHash(cid + 3.0), cgHash(cid + 8.0)) - 0.5);
  let facet = exp(-dot(cd, cd) * 30.0) + 0.6 * exp(-abs(cd.x) * 34.0) * exp(-abs(cd.y) * 6.0) + 0.6 * exp(-abs(cd.y) * 34.0) * exp(-abs(cd.x) * 6.0);
  let wink = pow(0.5 + 0.5 * sin(t * (1.0 + 3.0 * ch) + ch * 80.0), 10.0);
  let ping = pow(0.5 + 0.5 * sin(t * (7.0 + 9.0 * ch) + ch * 50.0), 3.0);
  let crystal = facet * step(0.62, ch) * frost;
  col += crystal * mix(vec3<f32>(1.0, 0.90, 0.80), cgSpectrum(ch * 3.0 + length(p) * 2.0), 0.55)
       * (wink * (0.25 + 1.8 * env.z) + ringing * (0.8 + 4.0 * ping)) * 0.75;
  col += (vec3<f32>(0.90, 0.92, 1.0) * 1.5 * ornament + vec3<f32>(1.0, 0.42, 0.36) * 0.12) * ringing * (0.30 + 0.70 * front);
  col += vec3<f32>(1.0, 0.74, 0.62) * front * front * (0.20 + 0.75 * frost);

  // ── Surface light: warm Fresnel along every rib and round the turned-away sides.
  let nn = normalize(vec3<f32>(-slope * 0.16 - away * 1.9 - ringSlope * 0.35 + seeds.xy * 0.9, 1.0));
  let fres = 0.03 + 0.97 * pow(1.0 - clamp(nn.z, 0.0, 1.0), 3.4);
  let warmSide = 0.35 + 0.65 * clamp(dot(nn.xy, toFlame) * 1.4 + 0.4, 0.0, 1.0);
  col += vec3<f32>(1.0, 0.50, 0.18) * fres * warmSide * (0.55 + 0.75 * reach * warmth + 0.35 * env.x);
  // Window light, a tall soft pane mirrored in each rib.
  let hv = normalize(vec3<f32>(-0.42, 0.34, 1.0));
  let spec = pow(clamp(dot(nn, hv), 0.0, 1.0), 220.0);
  col += vec3<f32>(0.85, 0.90, 1.0) * spec * 0.55 * (1.0 - 0.8 * frost) * (0.6 + 0.4 * smoothstep(-0.3, 0.3, p.y));
  let gl = normalize(vec3<f32>(toFlame * 0.55, 1.0));
  col += CG_FLAME * pow(clamp(dot(nn, gl), 0.0, 1.0), 90.0) * reach * warmth * 0.50 * (1.0 - 0.7 * frost);
  col += (vec3<f32>(1.0, 0.72, 0.46) * reach * warmth * 0.9 + vec3<f32>(0.30, 0.22, 0.24)) * seeds.z * 0.26;

  // ── Display.
  let vig = suv - 0.5;
  col *= 1.0 - 0.42 * smoothstep(0.16, 0.60, dot(vig, vig) * 1.35);
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = cgAces(hdr);
  // Clear glass keeps some of the picture's own alpha; frost, colour and light are solid.
  let show = clamp(dot(rgb, vec3<f32>(0.35, 0.40, 0.25)), 0.0, 1.0);
  let alpha = clamp(mix(backA * (0.66 + 0.22 * rubyP), 1.0, max(frost, show)), 0.0, 1.0);
  let far = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let depth = mix(select(0.25, clamp(far, 0.0, 1.0) * 0.7, hasSource), 0.80 + 0.12 * clamp(b0, 0.0, 1.0), 0.45 + 0.50 * frost);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(body, ringing);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), CG_MAGIC, ptr);
    } else if (coord.x == 1) {
      let k = i32(s2.z);
      let found = cgProbe(32, (vec2<f32>(f32(k % 4), f32(k / 4)) + 0.5) * 0.25) > 0.02;
      stored = vec4<f32>(env, select(max(seen - dt * 0.4, 0.0), 1.0, found));
    } else if (coord.x == 2) {
      stored = vec4<f32>(held, select(0.0, 1.0, pictured), (s2.z + 1.0) % 16.0, 0.0);
    } else if (coord.x == 3) {
      stored = vec4<f32>(lean, draught, flare);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
