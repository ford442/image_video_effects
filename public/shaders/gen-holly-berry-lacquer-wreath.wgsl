// ═══════════════════════════════════════════════════════════════════
//  Holly Berry Lacquer Wreath
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas: spined holly leaves with a real blistered surface (midrib valley, veins, edges
//         that curl up at one spine and down at the next) under two coats of lacquer, so
//         one warm lamp slides over the whole wreath in broken highlights; berries that
//         let the lamp in, glow from the far side and carry their own freezing dew;
//         hoarfrost that a click lays down as a wave and that then thaws to wet gloss;
//         hairline crazing in the top coat that follows the veins, seen only where it
//         breaks a highlight, and spreading where frost has shocked the lacquer; each
//         berry a ball lens that throws a ruby cusp of lamplight on its far side; frost
//         that sweats into star glints in the warmth round the pointer; the three
//         berries of a sprig answering bass, mids and treble in a chase round the ring
//  A packing: raw (laid frost 0..1, sparkle afterglow 0..1, berry warmth 0..1, melt
//         water 0..1) from row 1 up. Row 0 = state: 0 = (fract time, magic, eased pointer
//         x, y in 0..1, y up), 1 = (eased bass, mids, treble, held).
// ═══════════════════════════════════════════════════════════════════
//  Drawing space is storage space: y up on screen, x in screen heights.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const HW_PI: f32 = 3.14159265359;
const HW_TAU: f32 = 6.28318530718;
const HW_MAGIC: f32 = 0.5546875;
const HW_CLICKS: u32 = 4u;
const HW_R: f32 = 0.315;             // wreath ring radius
const HW_LAYERS: i32 = 6;
const HW_LEAVES: f32 = 13.0;         // per layer
const HW_SPRIGS: i32 = 9;            // three berries each

fn hwAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hwHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn hwNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = hwHash(i);
  let b = hwHash(i + vec2<f32>(1.0, 0.0));
  let c = hwHash(i + vec2<f32>(0.0, 1.0));
  let d = hwHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn hwSpectrum(h: f32) -> vec3<f32> {
  let c = 0.5 + 0.5 * cos(HW_TAU * (h + vec3<f32>(0.0, 0.67, 0.34)));
  return c * c * 1.5;
}

fn hwWrap(i: f32, n: f32) -> f32 {
  return i - n * floor(i / n);
}

// ── Night behind the wreath: blue dusk, soft pines, lamplight low in the middle.
fn hwNight(p: vec2<f32>, aspect: f32, t: f32, par: vec2<f32>, mids: f32) -> vec3<f32> {
  let c = vec2<f32>(0.5 * aspect, 0.5);
  var col = mix(vec3<f32>(0.013, 0.024, 0.052), vec3<f32>(0.003, 0.006, 0.022), smoothstep(0.1, 0.95, p.y));
  let q = p + par * 0.012;
  for (var i = 0; i < 11; i++) {
    let fi = f32(i);
    let h = hwHash(vec2<f32>(fi, 61.0));
    let bx = (fi + 0.2 + 0.6 * h) / 11.0 * aspect;
    let tall = 0.34 + 0.34 * h;
    let k = clamp(q.y / tall, 0.0, 1.0);
    let w = (1.0 - k) * tall * 0.24 * (0.80 + 0.20 * fract(k * -6.0));
    let m = smoothstep(0.020, -0.020, abs(q.x - bx) - w) * smoothstep(1.0, 0.9, k);
    col = mix(col, vec3<f32>(0.004, 0.011, 0.018) + vec3<f32>(0.010, 0.016, 0.028) * h, m * 0.8);
  }
  for (var i = 0; i < 16; i++) {
    let fi = f32(i);
    let h = hwHash(vec2<f32>(fi, 7.0));
    let h2 = hwHash(vec2<f32>(fi, 19.0));
    let at = vec2<f32>((fi + 0.5) / 16.0 * aspect, 0.16 + 0.42 * h2);
    let r = 0.013 + 0.018 * h;
    let d = length(p + par * 0.030 - at);
    let hue = select(vec3<f32>(1.0, 0.55, 0.20), vec3<f32>(1.0, 0.24, 0.13), i % 4 == 1);
    let tw = 0.65 + 0.35 * sin(t * (0.4 + 0.6 * h) + fi * 2.1) + 0.3 * mids;
    col += hue * tw * (smoothstep(r + 0.004, r - 0.004, d) * (0.7 + 0.3 * smoothstep(r * 0.4, r, d)) * 0.16 + 0.010 * exp(-d * 24.0));
  }
  let g = (p - c + vec2<f32>(0.0, 0.05)) * vec2<f32>(1.0, 1.15);
  let glow = exp(-dot(g, g) * 13.0);
  col = mix(col, vec3<f32>(0.125, 0.040, 0.009) * (0.35 + 0.65 * glow) * (1.0 + 0.25 * mids), glow * 0.92);
  return col;
}

// One sheet of falling snow. Returns coverage; sp sharpens a rare flake into a glint.
fn hwSnow(p: vec2<f32>, t: f32, scale: f32, speed: f32, seed: f32, thick: f32, blur: f32) -> f32 {
  let g = vec2<f32>(p.x + 0.04 * sin(t * 0.4 + p.y * 3.5 + seed), p.y + t * speed) * scale;
  let id = floor(g);
  let h = hwHash(id + vec2<f32>(seed * 41.0, 7.0));
  let h2 = hwHash(id + vec2<f32>(9.0, seed * 13.0));
  let o = 0.30 + 0.40 * vec2<f32>(h2, hwHash(id + vec2<f32>(3.0, seed * 29.0)));
  let r = 0.055 + 0.085 * h2;
  return smoothstep(r + blur, max(r - blur, 0.0), length(fract(g) - o)) * step(1.0 - thick, h);
}

// ── A holly leaf. q.x runs 0..1 from stalk to tip; q.y across, in leaf lengths.
struct Leaf {
  d: f32,              // signed distance, leaf lengths
  n: vec3<f32>,        // surface normal in leaf axes
  u: f32,              // 0 on the midrib, 1 at the edge
  vein: f32,
}

fn hwHalf(x: f32, ay: f32) -> f32 {
  let k = clamp(x, 0.0, 1.0);
  let body = 0.315 * pow(max(sin(HW_PI * pow(k, 0.88)), 0.0), 0.62);
  // Spines lean toward the tip; the edge is scooped out between them.
  let s = fract((x - ay * 0.42) * 4.4 + 0.10);
  let spine = pow(abs(s - 0.5) * 2.0, 2.6);
  return body * (0.60 + 0.44 * spine);
}

fn hwLeafAt(q: vec2<f32>, seed: f32) -> Leaf {
  let ay = abs(q.y);
  let half1 = hwHalf(q.x, ay);
  var d = (ay - half1) * 0.72;
  // A last spine at the tip, and the stalk.
  let tip = ay - 0.05 * clamp((1.07 - q.x) / 0.16, 0.0, 1.0);
  d = min(d, max(max(tip, 0.86 - q.x), q.x - 1.07) * 0.9);
  d = max(d, max(-q.x, q.x - 1.07));
  let stalk = max(abs(q.y + 0.03 * sin(q.x * 9.0)) - 0.014, max(-0.16 - q.x, q.x - 0.05));
  d = min(d, stalk);
  let u1 = clamp(ay / max(half1, 0.02), 0.0, 1.0);
  let sg = select(-1.0, 1.0, q.y >= 0.0);
  // Edges ride up at one spine and down at the next.
  let ph = (q.x - ay * 0.42) * 4.4 + 0.10 + 0.5 * step(q.y, 0.0) + seed;
  let wave = cos(ph * HW_TAU) * u1 * u1;
  let dome = (u1 * 1.15 - 0.42) * smoothstep(0.0, 0.10, u1);
  let rib = -1.1 * exp(-ay * 48.0);
  let vp = (q.x - ay * 0.95) * 8.0;
  let vd = abs(fract(vp) - 0.5) * 2.0;
  let vein = smoothstep(0.80, 1.0, vd) * smoothstep(0.02, 0.10, ay) * smoothstep(1.0, 0.7, u1);
  let puff = sin(vp * HW_TAU) * smoothstep(0.03, 0.12, ay) * (1.0 - u1) * 0.55;
  let gx = -0.62 * wave + puff + 0.35 * (q.x - 0.45);
  let gy = sg * (dome + rib - puff * 0.55) + 0.25 * wave;
  return Leaf(d, normalize(vec3<f32>(gx, gy, 1.25)), u1, vein);
}

// ── Light shared by every lacquered thing.
struct Lamp {
  at: vec3<f32>,       // position; the wreath lies in z = 0
  warm: f32,           // brightness
}

fn hwGloss(n: vec3<f32>, l: vec3<f32>, k: f32) -> f32 {
  let h = normalize(l + vec3<f32>(0.0, 0.0, 1.0));
  return pow(clamp(dot(n, h), 0.0, 1.0), k);
}

// What the lacquer mirrors: a tall cool window up left, snow light above, dark below.
fn hwMirror(n: vec3<f32>) -> vec3<f32> {
  let r = 2.0 * n.z * n - vec3<f32>(0.0, 0.0, 1.0);
  let w = r.xy - vec2<f32>(-0.52, 0.50);
  let pane = smoothstep(0.20, 0.13, abs(w.x)) * smoothstep(0.30, 0.22, abs(w.y));
  let bars = smoothstep(0.010, 0.030, abs(w.x)) * smoothstep(0.010, 0.030, abs(w.y - 0.02));
  return vec3<f32>(0.42, 0.60, 0.92) * pane * bars + vec3<f32>(0.050, 0.075, 0.125) * smoothstep(-0.1, 1.0, r.y);
}

// ── Dew: beads on a jittered grid, each a small lens. Returns (slope xy, cover, id hash).
fn hwDew(q: vec2<f32>, scale: f32, amount: f32, seed: f32) -> vec4<f32> {
  let g = q * scale;
  let id = floor(g);
  let h = hwHash(id + vec2<f32>(seed, 3.0));
  let h2 = hwHash(id + vec2<f32>(4.0, seed + 29.0));
  let r = (0.12 + 0.25 * h * h) * smoothstep(1.0 - amount, 1.12 - amount * 0.8, h2);
  if (r < 0.03) { return vec4<f32>(0.0); }
  let d = (fract(g) - 0.5 - 0.30 * (vec2<f32>(h2, h) - 0.5)) / r;
  let k = length(d);
  if (k > 1.15) { return vec4<f32>(0.0); }
  return vec4<f32>(d, smoothstep(1.12, 0.86, k), h);
}

struct Berry {
  at: vec2<f32>,
  r: f32,
}

fn hwBerry(i: i32, scale: f32) -> Berry {
  let sprig = f32(i / 3);
  let k = f32(i % 3);
  let h = hwHash(vec2<f32>(sprig, 83.0));
  let a = (sprig + 0.30 * (h - 0.5)) / f32(HW_SPRIGS) * HW_TAU + 0.35;
  let ring = HW_R + 0.052 * (hwHash(vec2<f32>(sprig, 17.0)) - 0.5);
  let r = 0.0285 + 0.0065 * hwHash(vec2<f32>(f32(i), 5.0));
  let b = k / 3.0 * HW_TAU + h * 5.0;
  return Berry((vec2<f32>(cos(a), sin(a)) * ring + vec2<f32>(cos(b), sin(b)) * 0.0335) * scale, r * scale);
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
  let p = (vec2<f32>(coord) + 0.5) * px;
  let t = u.config.x;

  let glossP = clamp(u.zoom_params.x, 0.0, 1.0);
  let berryP = clamp(u.zoom_params.y, 0.0, 1.0);
  let frostP = clamp(u.zoom_params.z, 0.0, 1.0);
  let snowP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - HW_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 6.0), vec3<f32>(11.0, 11.0, 26.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 6.0)), 0.0, 1.0);
  let ptrNow = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptr = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0)), ptrNow, 1.0 - exp(-dt * 6.0)), live);

  let c0 = vec2<f32>(0.5 * aspect, 0.5);
  let scale = min(0.96, aspect * 0.95);
  let q0 = p - c0;
  let hand = (ptr - 0.5) * vec2<f32>(aspect, 1.0);
  // The lamp hangs a little up and left of the pointer; holding brings it closer.
  let lamp = Lamp(vec3<f32>(hand * 0.95 + vec2<f32>(-0.10, 0.15), mix(0.40, 0.24, held)), 1.0 + 0.45 * held);
  let toLamp = lamp.at - vec3<f32>(q0, 0.0);
  let l = normalize(toLamp);
  let near = lamp.warm * 0.30 / (0.12 + dot(toLamp, toLamp));
  let warm = vec3<f32>(1.0, 0.72, 0.42);
  let cold = normalize(vec3<f32>(-0.45, 0.75, 0.48));

  // ── The click wave, and what it leaves behind.
  var wave = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, HW_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.6) { continue; }
    let d = length(p - genRippleUv(ri) * vec2<f32>(aspect, 1.0)) + 0.020 * (hwNoise(p * 14.0) - 0.5);
    let w = (d - age * 0.46 - 0.01) / 0.040;
    wave += exp(-w * w) * (1.0 - smoothstep(1.6, 2.6, age));
  }
  wave = min(wave, 1.0);
  let was = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1)), 0), vec4<f32>(0.0), vec4<f32>(1.0)), live);
  let breath = smoothstep(0.17, 0.05, length(q0 - hand)) * held;
  let thaw = was.x * (1.0 - exp(-dt * (0.16 + 2.4 * breath)));
  let laid = clamp(max(was.x - thaw, wave * 0.95), 0.0, 1.0);
  let spark = clamp(max(was.y * exp(-dt * 1.5), wave), 0.0, 1.0);
  let ember = clamp(max(was.z * exp(-dt * 0.9), max(wave * 0.75, breath * 0.8)), 0.0, 1.0);
  let melt = clamp(was.w * exp(-dt * 0.35) + thaw * 0.9 + breath * dt * 0.8, 0.0, 1.0);
  let frostAmt = clamp(frostP * 1.05 * (1.0 - 0.85 * breath) + 0.9 * laid, 0.0, 1.5);

  // ── Night, and the snow that falls behind the wreath.
  let par = -hand;
  var col = hwNight(p, aspect, t, par, env.y);
  let thick = 0.80 * pow(snowP, 1.35);
  if (snowP > 0.0) {
    for (var k = 0; k < 3; k++) {
      let fk = f32(k);
      let s = hwSnow(p + par * (0.015 + 0.020 * fk), t, 30.0 - 7.5 * fk, 0.030 + 0.020 * fk, fk + 1.0, thick, 0.05 + 0.02 * fk);
      col += (vec3<f32>(0.30, 0.38, 0.54) + warm * 0.35 * near) * s * (0.16 + 0.11 * fk);
    }
  }

  let q = q0 / scale;
  let r = length(q);
  let ang = select(atan2(q.y, q.x), 0.0, r < 1e-5);
  var solid = 0.0;
  var high = 0.0;
  let pxq = px / scale;

  // ── Berries first: they lie on top, and their shadow falls on the leaves.
  var berryCol = vec3<f32>(0.0);
  var berryA = 0.0;
  var shade = 1.0;
  var spill = 0.0;
  var caus = 0.0;
  if (r > 0.19 && r < 0.45) {
    var front = -1.0;
    var berryI = 0;
    var berryE = vec2<f32>(0.0);
    for (var i = 0; i < HW_SPRIGS * 3; i++) {
      let b = hwBerry(i, 1.0);
      let d = q - b.at;
      let k = length(d) / b.r;
      if (k > 3.2) { continue; }
      let sd = length(d - vec2<f32>(-l.x, -l.y) * 0.012) / b.r;
      shade *= 1.0 - 0.72 * smoothstep(1.45, 0.75, sd);
      spill = max(spill, exp(-max(k - 1.0, 0.0) * 1.9));
      // The berry is a ball lens: lamplight that went in comes to a cusp on its far side,
      // nearer the berry the higher the lamp stands.
      let ll = length(l.xy);
      let cq = d / b.r + l.xy * 1.9;
      let cl = length(cq);
      let arc = exp(-pow((cl - 0.62) * 5.5, 2.0)) * smoothstep(0.15, -0.45, dot(cq, l.xy) / max(ll * max(cl, 1e-3), 1e-3));
      caus += (exp(-cl * cl * 3.4) * 0.75 + arc * 0.55) * smoothstep(0.10, 0.45, ll);
      if (k > 1.0 + 2.0 * pxq / b.r) { continue; }
      let e = d / b.r;
      let z = sqrt(max(1.0 - dot(e, e), 0.0));
      // Nearer berry wins where two meet.
      let zz = z * b.r + 0.004 * f32(i % 3);
      if (zz < front) { continue; }
      front = zz;
      berryI = i;
      berryE = e;
      berryA = max(berryA, smoothstep(1.0 + pxq / b.r, 1.0 - pxq / b.r, k));
    }
    if (berryA > 0.0) {
      let e = berryE;
      let k = length(e);
      let z = sqrt(max(1.0 - k * k, 0.0));
      let fi = f32(berryI);
      let nb = normalize(vec3<f32>(e, z + 1e-3));
      // Dew sits on the skin as small lenses, thicker toward the bottom.
      let dew = hwDew(e * vec2<f32>(1.0, 0.92) + fi * 7.0, 3.6, 0.52 + 0.22 * laid, fi);
      let bn = normalize(nb + vec3<f32>(dew.xy * dew.z * 0.55, 0.0));
      let diff = clamp(dot(nb, l), 0.0, 1.0);
      let wrap = clamp((dot(nb, l) + 0.55) / 1.55, 0.0, 1.0);
      // Light that entered on the lit side gathers inside and leaves opposite.
      let back = pow(clamp(dot(nb, normalize(vec3<f32>(-l.xy, 0.55))), 0.0, 1.0), 2.2);
      // A sprig is a chord: its three berries take bass, mids and treble, and the
      // swell runs round the ring.
      let voiceI = berryI % 3;
      let voice = select(select(env.z, env.y, voiceI == 1), env.x, voiceI == 0);
      let chase = 0.5 + 0.5 * sin(t * 1.7 - f32(berryI / 3) / f32(HW_SPRIGS) * HW_TAU * 2.0 + f32(voiceI) * 2.1);
      let pulse = 0.55 + 1.25 * env.x + 1.2 * ember + 1.7 * voice * chase;
      let inner = (0.05 + 0.80 * back + 0.10 * z * z) * (0.35 + 1.3 * berryP) * pulse;
      var c = vec3<f32>(0.50, 0.006, 0.014) * (0.05 + 0.95 * wrap * wrap) * near * 0.85;
      c += mix(vec3<f32>(0.62, 0.004, 0.018), vec3<f32>(1.0, 0.085, 0.022), back * back) * inner * 0.62;
      c *= 1.0 - 0.72 * pow(1.0 - z, 1.6);
      // The blossom end: a small dark star.
      let ca = hwHash(vec2<f32>(fi, 41.0)) * HW_TAU;
      let cq = e - vec2<f32>(cos(ca), sin(ca)) * 0.42;
      let cr = length(cq);
      let star = 0.085 + 0.045 * cos(5.0 * select(atan2(cq.y, cq.x), 0.0, cr < 1e-4) + fi);
      c = mix(c, vec3<f32>(0.020, 0.004, 0.004), smoothstep(star + 0.05, star - 0.02, cr) * 0.9);
      // Lacquer, cool window, frost rim on the upper side.
      let fres = 0.04 + 0.96 * pow(1.0 - z, 4.0);
      c += warm * (hwGloss(bn, l, 220.0) * 3.2 + hwGloss(bn, l, 26.0) * 0.20) * near * mix(0.45, 1.3, glossP);
      c += hwMirror(nb) * (0.30 + 1.6 * fres) * mix(0.35, 1.15, glossP);
      let crust = smoothstep(0.50, 1.05, length(e) + 0.34 * (hwNoise(e * 9.0 + fi * 3.0) - 0.5) + 0.38 * nb.y - 0.46 + 0.42 * frostAmt);
      let grit = 0.55 + 0.75 * hwNoise(e * 26.0 + fi);
      c = mix(c, vec3<f32>(0.46, 0.60, 0.86) * grit * (0.24 + 0.55 * clamp(dot(nb, cold), 0.0, 1.0)) + warm * diff * near * 0.30, crust * clamp(frostAmt, 0.0, 1.0) * 0.78);
      // Each bead: dark toward the light, a hot spot in front, a ruby caustic behind it.
      if (dew.z > 0.0) {
        let ld = dot(dew.xy, l.xy);
        c = mix(c, c * (0.62 - 0.38 * ld) + vec3<f32>(1.0, 0.16, 0.08) * smoothstep(0.2, 0.9, -ld) * (0.20 + 0.35 * near), dew.z * 0.8);
        let hs = dew.xy - l.xy * 0.45;
        let tw = 0.6 + 0.4 * sin(t * (1.5 + 3.0 * dew.w) + dew.w * 60.0);
        c += mix(warm, vec3<f32>(0.80, 0.92, 1.0), 0.55) * exp(-dot(hs, hs) * 16.0) * dew.z * (0.75 + 1.6 * env.z * tw + 2.6 * spark * tw);
      }
      c += vec3<f32>(0.62, 0.80, 1.0) * spark * pow(1.0 - z, 1.5) * 0.45;
      // A neighbour's caustic lands on this berry too.
      c += vec3<f32>(1.0, 0.20, 0.06) * min(caus, 1.5) * near * (0.25 + 0.75 * berryP) * 0.55;
      berryCol = c;
    }
  }

  // ── Leaves, front layer to back; the first one that covers the pixel is the one seen.
  if (r > 0.10 && r < 0.56 && berryA < 0.999) {
    var ao = 1.0;
    var got = false;
    // Under the leaves: a ring of dark twigs.
    let bed = smoothstep(0.075, 0.045, abs(r - HW_R));
    let twig = hwNoise(vec2<f32>(ang * 26.0 + r * 60.0, r * 90.0));
    var base = mix(col, vec3<f32>(0.0045, 0.0060, 0.0050) + vec3<f32>(0.020, 0.013, 0.007) * twig * near, bed);
    var cover = bed;
    for (var ly = 0; ly < HW_LAYERS; ly++) {
      let fl = f32(ly);
      let side = select(-1.0, 1.0, (ly & 1) == 0);
      let step1 = HW_TAU / HW_LEAVES;
      let off = fract(fl * 0.381966) * 1.0;
      let i0 = floor(ang / step1 - off);
      var best = Leaf(1.0, vec3<f32>(0.0, 0.0, 1.0), 0.0, 0.0);
      var bestDir = vec2<f32>(1.0, 0.0);
      var bestQ = vec2<f32>(0.0);
      var bestH = 0.0;
      var bestLen = 0.2;
      for (var j = -1; j <= 1; j++) {
        let id = hwWrap(i0 + f32(j), HW_LEAVES);
        let h = hwHash(vec2<f32>(id, fl + 1.0));
        let h2 = hwHash(vec2<f32>(id + 0.5, fl + 9.0));
        let a = (i0 + f32(j) + off + 0.35 * (h - 0.5)) * step1;
        let root = vec2<f32>(cos(a), sin(a)) * (HW_R + side * (0.006 + 0.014 * h2));
        let stir = 0.030 * sin(t * (0.45 + 0.4 * h) + h2 * 20.0) * (1.0 + 1.5 * env.x);
        // Leaves sweep round the ring, fanning outward and inward by turns.
        let turn = a + HW_PI * 0.5 - side * (0.62 + 0.42 * h2 - 0.05 * fl) + stir;
        let dir = vec2<f32>(cos(turn), sin(turn));
        let len = (0.172 + 0.040 * h) * select(0.88, 1.0, side > 0.0);
        let d = q - root;
        let lq = vec2<f32>(dot(d, dir), dot(d, vec2<f32>(-dir.y, dir.x))) / len;
        if (lq.x < -0.25 || lq.x > 1.25 || abs(lq.y) > 0.55) { continue; }
        // The blade bows sideways a little.
        let bq = vec2<f32>(lq.x, lq.y - (h - 0.5) * 0.30 * lq.x * lq.x);
        let lf = hwLeafAt(bq, h);
        if (lf.d * len < best.d * bestLen) {
          best = lf;
          bestDir = dir;
          bestQ = bq;
          bestH = h2;
          bestLen = len;
        }
      }
      let dd = best.d * bestLen;
      let a = smoothstep(pxq * 0.8, -pxq * 0.8, dd);
      if (a > 0.0) {
        let nl = best.n;
        let nw = normalize(vec3<f32>(bestDir * nl.x + vec2<f32>(-bestDir.y, bestDir.x) * nl.y + vec2<f32>(bestH - 0.5, 0.3 - bestH * 0.6) * 0.35, nl.z));
        let deep = 1.0 - 0.11 * fl;
        // Lacquered green, bluer in the hollows, yellower along the veins and rim.
        var tone = mix(vec3<f32>(0.006, 0.070, 0.030), vec3<f32>(0.022, 0.155, 0.040), bestH);
        tone = mix(tone, vec3<f32>(0.120, 0.230, 0.070), 0.55 * best.vein + 0.65 * exp(-abs(bestQ.y) * 70.0));
        tone = mix(tone, vec3<f32>(0.105, 0.190, 0.060), smoothstep(-0.018, -0.004, best.d) * 0.6);
        let diff = clamp(dot(nw, l), 0.0, 1.0);
        var c = tone * (warm * diff * near * 1.25 + vec3<f32>(0.16, 0.24, 0.40) * (0.35 + 0.65 * clamp(dot(nw, cold), 0.0, 1.0)) * 0.75);
        // A thin leaf passes some lamp from behind.
        c += tone * vec3<f32>(0.75, 0.9, 0.2) * near * 0.22 * smoothstep(0.2, 1.0, best.u);
        // Ruby light from the berries spills on the leaves round them.
        c += vec3<f32>(0.30, 0.010, 0.010) * spill * (0.10 + 0.30 * env.x + 0.35 * ember) * (0.35 + 1.1 * berryP);
        // Two coats: a hard bright one and a soft wide one, wetter where frost has melted.
        let wetK = clamp(glossP + 0.45 * melt, 0.0, 1.3);
        let hard = hwGloss(nw, l, mix(60.0, 340.0, clamp(wetK, 0.0, 1.0)));
        let soft = hwGloss(nw, l, 20.0);
        let fres = 0.05 + 0.95 * pow(clamp(1.0 - nw.z, 0.0, 1.0), 3.0);
        // Crazing: hairlines in the top coat that run with the veins and across them. They
        // do nothing to the leaf itself; they break whatever the lacquer is mirroring.
        let vp2 = (bestQ.x - abs(bestQ.y) * 0.95) * 8.0;
        let cz1 = hwNoise(vec2<f32>(vp2 * 2.6 + bestH * 31.0, bestQ.y * 46.0 + fl * 5.0));
        let cz2 = hwNoise(vec2<f32>(bestQ.x * 54.0 + fl * 7.0, vp2 * 3.4 + bestH * 17.0));
        let czw = 0.030 + 1.5 * pxq / bestLen;
        let hair = max(smoothstep(czw, 0.0, abs(cz1 - 0.5)), 0.8 * smoothstep(czw, 0.0, abs(cz2 - 0.5)));
        let craze = hair * clamp(0.32 + 0.9 * laid + 0.5 * spark, 0.0, 1.0) * mix(0.25, 1.0, glossP);
        c += warm * (hard * (1.0 - 0.85 * craze) * mix(0.4, 3.4, clamp(wetK, 0.0, 1.0)) + soft * 0.16) * near * (1.0 + 0.6 * env.z);
        c += hwMirror(nw) * (0.22 + 1.5 * fres) * mix(0.15, 1.10, clamp(wetK, 0.0, 1.0)) * (1.0 - 0.6 * craze);
        c += hwSpectrum(cz1 * 2.0 + cz2 + bestH) * craze * (hard * 1.3 + soft * 0.30) * near;
        // Hoarfrost: crystals crowd the rim and the spines, then creep along the veins.
        let world = q * 1.0;
        let grain = hwNoise(world * 190.0) * 0.6 + hwNoise(world * 420.0) * 0.4;
        let edge = exp(best.d * mix(62.0, 24.0, clamp(frostAmt, 0.0, 1.0)));
        let ice = clamp((edge * 1.25 + 0.30 * best.vein * frostAmt + 0.22 * laid) * (0.45 + 0.95 * grain) * frostAmt * (0.75 + 0.5 * nw.y), 0.0, 1.0);
        let icy = vec3<f32>(0.44, 0.60, 0.86) * (0.22 + 0.72 * clamp(dot(nw, cold), 0.0, 1.0)) + warm * diff * near * 0.42;
        c = mix(c, icy * (0.55 + 0.75 * grain), smoothstep(0.10, 0.75, ice) * 0.92);
        // Loose crystals that wink with the treble.
        let gi = floor(world * 230.0);
        let gh = hwHash(gi + 3.0);
        let wink = pow(0.5 + 0.5 * sin(t * (0.9 + 2.0 * gh) + gh * 90.0 + dot(l.xy, vec2<f32>(9.0, 7.0))), 16.0);
        let gd = fract(world * 230.0) - 0.5;
        c += vec3<f32>(0.80, 0.91, 1.0) * wink * step(0.80, gh) * exp(-dot(gd, gd) * 14.0) * (ice * 1.8 + 0.5 * spark) * (0.55 + 2.2 * env.z + 1.6 * spark);
        // In the lamp's warmth round the pointer the frost sweats: beads that throw small
        // four-point stars, warm on the lamp's side and cold on the other.
        let sweat = smoothstep(0.24, 0.05, length(q0 - hand)) * clamp(frostAmt * 1.4, 0.0, 1.0);
        if (sweat > 0.0) {
          let sg = world * 95.0;
          let si = floor(sg);
          let sh = hwHash(si + 11.0);
          let sv = fract(sg) - 0.5 - 0.30 * (vec2<f32>(hwHash(si + 5.0), hwHash(si + 23.0)) - 0.5);
          let star = exp(-abs(sv.x) * 26.0 - abs(sv.y) * 4.5) + exp(-abs(sv.y) * 26.0 - abs(sv.x) * 4.5) + 0.8 * exp(-dot(sv, sv) * 60.0);
          let stw = pow(0.5 + 0.5 * sin(t * (1.2 + 2.5 * sh) + sh * 70.0 + dot(hand, vec2<f32>(40.0, 31.0))), 3.0);
          let toward = 0.5 + 0.5 * dot(nw.xy, l.xy);
          c += mix(vec3<f32>(0.70, 0.86, 1.0), warm * 1.25, toward) * star * stw * step(0.62, sh) * sweat * (0.35 + 0.65 * ice) * (0.9 + 1.5 * env.z);
        }
        // Dew beads that stand proud of the lacquer.
        let dew = hwDew(vec2<f32>(bestQ.x + bestH * 9.0, bestQ.y + fl * 3.0), 13.0, 0.30 + 0.40 * melt + 0.15 * laid, bestH * 50.0);
        if (dew.z > 0.0) {
          let wd = bestDir * dew.x + vec2<f32>(-bestDir.y, bestDir.x) * dew.y;
          let ld = dot(wd, l.xy);
          c = mix(c, c * (0.60 - 0.35 * ld) + tone * (0.9 + 2.2 * near) * smoothstep(0.1, 0.9, -ld), dew.z * 0.85);
          let hs = wd - l.xy * 0.42;
          c += mix(warm, vec3<f32>(0.85, 0.94, 1.0), 0.5) * exp(-dot(hs, hs) * 18.0) * dew.z * (0.70 + 0.5 * near + 1.4 * env.z + 2.2 * spark);
        }
        c *= deep * ao * mix(1.0, shade, 0.9);
        // The berries' caustics fall inside their own shadows, so they go on after it.
        c += (tone * 2.2 + 0.05) * vec3<f32>(1.0, 0.15, 0.045) * min(caus, 1.5) * near * (0.35 + 1.2 * berryP) * (0.92 + 0.08 * sin(t * 7.3) * sin(t * 4.1) + 0.5 * env.y) * 2.4;
        base = mix(base, c, a);
        cover = max(cover, a);
        got = a > 0.98;
        if (got) { break; }
      }
      // A leaf above throws a soft shadow just outside its own edge.
      ao *= 1.0 - 0.50 * smoothstep(0.024, 0.0, max(dd, 0.0)) * step(0.0, dd);
    }
    if (!got) { base *= mix(1.0, ao, bed); }
    col = base;
    solid = cover;
    high = cover * 0.6;
  }
  col = mix(col, berryCol, berryA);
  solid = max(solid, berryA);
  high = max(high, berryA * 0.85);

  // ── The wave itself: a thin breath of ice in the air, brightest over the wreath.
  col += vec3<f32>(0.34, 0.55, 0.86) * wave * (0.035 + 0.12 * solid);

  // ── Near snow, out of focus, in front of everything.
  if (snowP > 0.0) {
    let s1a = hwSnow(p + par * 0.10, t, 9.5, 0.115, 7.0, thick * 0.42, 0.10);
    let s2a = hwSnow(p + par * 0.18, t, 5.2, 0.165, 9.0, thick * 0.26, 0.13);
    let flake = s1a * 0.34 + s2a * 0.20;
    col = mix(col, vec3<f32>(0.42, 0.52, 0.72) * 0.55 + warm * near * 0.22, flake);
    solid = max(solid, flake);
  }

  // ── Display.
  let v = q0 / vec2<f32>(aspect * 0.5, 0.5);
  col *= 1.0 - 0.32 * smoothstep(0.45, 1.8, dot(v, v));
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = hwAces(hdr);
  // Wreath and flakes are solid; the night behind them stays partly see-through.
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(mix(0.55 + 0.9 * lum, 1.0, solid), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.10 + high, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(laid, spark, ember, melt);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), HW_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
