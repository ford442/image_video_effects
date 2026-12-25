// ═══════════════════════════════════════════════════════════════════
//  Mulled Spice Amber Swirl
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Ideas: a pot of warm spiced wine as a real viscous fluid (self-advection, one
//         pressure sweep a frame, slow convection rolls) that carries ground cinnamon;
//         the spice darkens the wine and its flakes flash gold along the streamlines;
//         star anise and orange wheels are bodies in row 0 that ride the current, spin
//         with it and nudge each other; an orange-oil film whose colours follow the
//         flow; hearth light from under the pot, so thin wine glows and thick wine is
//         garnet
//  A packing: raw (velocity x, velocity y in screen heights / s, pressure, cinnamon
//         0..1.5) from row 1 up. Row 0 = state: 0 = (fract time, magic, pointer x,
//         pointer y), 1 = (eased bass, mids, treble, held), 2 + 2i = body i position
//         (x hi, x lo, y hi, y lo), 3 + 2i = (turn hi, turn lo, spin, 0).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const MS_TAU: f32 = 6.28318530718;
const MS_MAGIC: f32 = 0.6171875;
const MS_BODIES: i32 = 7;            // 0..4 star anise, 5..6 orange wheels
const MS_CLICKS: u32 = 4u;

fn msAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn msHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn msNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = msHash(i);
  let b = msHash(i + vec2<f32>(1.0, 0.0));
  let c = msHash(i + vec2<f32>(0.0, 1.0));
  let d = msHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn msFbm(p: vec2<f32>) -> f32 {
  return 0.55 * msNoise(p) + 0.29 * msNoise(p * 2.03 + 7.1) + 0.16 * msNoise(p * 4.1 + 19.0);
}

fn msRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Fluid texel, kept off the state row and inside the frame.
fn msLoad(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(c, vec2<i32>(0, 1), dims - 1), 0);
}

// Four exact loads, blended by hand: C is raw state and is never filtered.
fn msSample(at: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let q = at - 0.5;
  let i = vec2<i32>(floor(q));
  let f = fract(q);
  return mix(mix(msLoad(i, dims), msLoad(i + vec2<i32>(1, 0), dims), f.x),
             mix(msLoad(i + vec2<i32>(0, 1), dims), msLoad(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// Curl of a Gaussian hill: a round eddy with no divergence.
fn msEddy(p: vec2<f32>, c: vec2<f32>, r: f32) -> vec2<f32> {
  let d = p - c;
  return vec2<f32>(-d.y, d.x) / r * exp(0.5 - 0.5 * dot(d, d) / (r * r));
}

// The slow convection of a pot over a low fire.
fn msRolls(p: vec2<f32>, aspect: f32, t: f32) -> vec2<f32> {
  let c = vec2<f32>(0.5 * aspect, 0.5);
  var v = 0.085 * msEddy(p, c + vec2<f32>(0.10 * sin(t * 0.11), 0.05 * cos(t * 0.13)), 0.25);
  v -= 0.060 * msEddy(p, vec2<f32>(aspect * (0.17 + 0.03 * sin(t * 0.09)), 0.32), 0.14);
  v += 0.055 * msEddy(p, vec2<f32>(aspect * (0.15 + 0.02 * cos(t * 0.12)), 0.76), 0.12);
  v -= 0.060 * msEddy(p, vec2<f32>(aspect * (0.83 + 0.03 * cos(t * 0.10)), 0.70), 0.14);
  v += 0.055 * msEddy(p, vec2<f32>(aspect * (0.85 + 0.02 * sin(t * 0.14)), 0.22), 0.12);
  return v;
}

// Bass turbulence: small divergence-free swirls, the curl of two crossed waves.
fn msBoil(p: vec2<f32>, t: f32) -> vec2<f32> {
  let a = p * 17.0 + vec2<f32>(t * 0.7, sin(t * 0.4) * 2.0);
  let b = p.yx * 27.0 + vec2<f32>(-t * 0.9, cos(t * 0.5) * 2.0);
  return vec2<f32>(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y)) + 0.6 * vec2<f32>(-cos(b.y) * sin(b.x), sin(b.y) * cos(b.x));
}

fn msBodySize(i: i32) -> f32 {
  if (i >= 5) { return 0.108 - 0.016 * f32(i - 5); }
  return 0.088 - 0.008 * f32(i % 3);
}

struct Body {
  pos: vec2<f32>,
  turn: f32,
  spin: f32,
}

fn msBodyStart(i: i32, aspect: f32) -> Body {
  let fi = f32(i);
  let a = fi / f32(MS_BODIES) * MS_TAU + 0.6;
  let r = 0.27 + 0.09 * fract(fi * 0.618);
  return Body(vec2<f32>(0.5 * aspect, 0.5) + vec2<f32>(cos(a) * r * aspect * 0.92, sin(a) * r), fract(fi * 0.37), 0.0);
}

fn msBodyRead(i: i32, aspect: f32, live: bool) -> Body {
  if (!live) { return msBodyStart(i, aspect); }
  let a = textureLoad(dataTextureC, vec2<i32>(2 + 2 * i, 0), 0);
  let b = textureLoad(dataTextureC, vec2<i32>(3 + 2 * i, 0), 0);
  return Body(clamp(vec2<f32>(a.x + a.y, a.z + a.w), vec2<f32>(0.0), vec2<f32>(aspect, 1.0)), fract(b.x + b.y), clamp(b.z, -2.0, 2.0));
}

// Carry body i one step along the current.
fn msBodyStep(i: i32, aspect: f32, live: bool, dt: f32, dims: vec2<i32>, ptr: vec2<f32>, held: f32) -> Body {
  var b = msBodyRead(i, aspect, live);
  if (!live) { return b; }
  let h = f32(dims.y);
  let r = msBodySize(i);
  // The current under four points of the rim gives both the drift and the spin.
  let e = msSample((b.pos + vec2<f32>(r * 0.6, 0.0)) * h, dims).xy;
  let w = msSample((b.pos - vec2<f32>(r * 0.6, 0.0)) * h, dims).xy;
  let n = msSample((b.pos + vec2<f32>(0.0, r * 0.6)) * h, dims).xy;
  let s = msSample((b.pos - vec2<f32>(0.0, r * 0.6)) * h, dims).xy;
  var v = (e + w + n + s) * 0.25;
  let curl = ((e.y - w.y) - (n.x - s.x)) / (2.4 * r);
  for (var j = 0; j < MS_BODIES; j++) {
    if (j == i) { continue; }
    let o = msBodyRead(j, aspect, live).pos;
    let d = b.pos - o;
    let l = max(length(d), 1e-3);
    v += d / l * 0.55 * max((r + msBodySize(j)) * 1.05 - l, 0.0) * 4.0;
  }
  // The spoon pushes them off when it is pressed; the pot wall turns them back.
  let dp = b.pos - ptr;
  let lp = max(length(dp), 1e-3);
  v += dp / lp * held * 0.25 * smoothstep(r + 0.10, r, lp);
  let wall = r + 0.015;
  v += (max(vec2<f32>(wall) - b.pos, vec2<f32>(0.0)) - max(b.pos - vec2<f32>(aspect - wall, 1.0 - wall), vec2<f32>(0.0))) * 3.0;
  let vl = length(v);
  v *= min(1.0, 0.8 / max(vl, 1e-4));
  b.pos += v * dt;
  b.spin += (clamp(curl * 0.5, -4.0, 4.0) / MS_TAU + 0.006 * select(-1.0, 1.0, (i & 1) == 0) - b.spin) * (1.0 - exp(-dt * 2.0));
  b.turn = fract(b.turn + b.spin * dt + 1.0);
  return b;
}

struct Skin {
  col: vec3<f32>,
  glow: f32,     // how much hearth light comes through
  cover: f32,
  high: f32,     // height for the highlight
}

// Star anise, unit size: eight boat-shaped pods, split along the top, a seed in each.
fn msAnise(q: vec2<f32>, seed: f32, aa: f32) -> Skin {
  let r = length(q);
  let a = select(0.0, atan2(q.y, q.x), r > 1e-5);
  let w = MS_TAU / 8.0;
  let id = round(a / w);
  let h = msHash(vec2<f32>(id - 8.0 * floor(id / 8.0), seed));
  let b = a - id * w + (h - 0.5) * 0.16;
  let len = 0.80 + 0.20 * h;
  let x = r * cos(b) / len;
  let y = r * sin(b) / len;
  let k = clamp((x - 0.06) / 0.94, 0.0, 1.0);
  let half1 = 0.205 * pow(max(sin(3.14159 * pow(k, 0.72)), 0.0), 0.8) + 0.02 * (1.0 - k);
  let d = abs(y) - half1;
  let pod = smoothstep(aa, -aa, max(d, x - 1.0));
  let hub = smoothstep(0.15 + aa, 0.15 - aa, r);
  let split = smoothstep(0.55, 0.25, abs(y) / max(half1, 0.01)) * smoothstep(0.24, 0.36, k) * smoothstep(0.97, 0.80, k);
  let sd = length(vec2<f32>((x - 0.56) / 0.150, y / 0.078));
  let seedM = smoothstep(1.0 + aa * 8.0, 1.0 - aa * 8.0, sd);
  let ridge = 0.5 + 0.5 * cos(y * 74.0 + h * 6.0);
  var c = mix(vec3<f32>(0.085, 0.026, 0.009), vec3<f32>(0.160, 0.056, 0.018), ridge * 0.6 + 0.3 * h);
  c = mix(c, vec3<f32>(0.022, 0.006, 0.003), split);
  c = mix(c, vec3<f32>(0.200, 0.066, 0.018), seedM);
  let s2 = vec2<f32>(x - 0.52, y - 0.022);
  c += vec3<f32>(1.0, 0.72, 0.42) * exp(-dot(s2, s2) * 1500.0) * 0.8;
  let edge = smoothstep(-0.075, 0.0, d);
  return Skin(c, 0.05 + 0.35 * edge * pod, max(pod, hub), (1.0 - edge) * 0.6 + seedM * 0.4);
}

// Orange wheel, unit size: rind, pith, ten juicy segments lit from below.
fn msOrange(q: vec2<f32>, seed: f32, aa: f32) -> Skin {
  let r = length(q) * (1.0 + 0.012 * sin(atan2(q.y, q.x + 1e-5) * 3.0 + seed));
  let a = select(0.0, atan2(q.y, q.x), r > 1e-5);
  let w = MS_TAU / 10.0;
  let id = round(a / w);
  let b = a - id * w;
  let x = r * cos(b);
  let y = r * abs(sin(b));
  let wall = x * 0.3249 - y;
  let seg = smoothstep(0.012, 0.045, wall) * smoothstep(0.835, 0.79, r) * smoothstep(0.09, 0.15, r);
  let cells = msNoise(vec2<f32>(x * 7.0, b * 24.0 + id * 9.0)) * 0.6 + msNoise(vec2<f32>(x * 15.0, b * 60.0)) * 0.4;
  var c = vec3<f32>(0.74, 0.44, 0.17);
  c = mix(c, vec3<f32>(0.98, 0.27, 0.018) * (0.55 + 0.75 * cells), seg);
  let rind = smoothstep(0.885, 0.915, r);
  c = mix(c, vec3<f32>(0.78, 0.20, 0.010), rind);
  return Skin(c, mix(0.35, 0.95, seg) * (1.0 - 0.6 * rind), smoothstep(1.0 + aa, 1.0 - aa, r), 0.3 + 0.35 * seg * cells);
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
  let pix = 1.0 / max(dimsF.y, 1.0);
  let p = (vec2<f32>(coord) + 0.5) * pix;      // y up, x in screen heights
  let t = u.config.x;

  let swirl = clamp(u.zoom_params.x, 0.0, 1.0);
  let spice = clamp(u.zoom_params.y, 0.0, 1.0);
  let oil = clamp(u.zoom_params.z, 0.0, 1.0);
  let steam = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let ptr = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(aspect, 1.0);

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - MS_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.05), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(2.5, 2.5, 6.0), vec3<f32>(10.0, 10.0, 26.0), bands > s1.xyz)));
  let held = s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 7.0));
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(aspect, 1.0)), live);
  var ptrV = (ptr - ptrWas) / max(dt, 0.004);
  ptrV *= min(1.0, 2.2 / max(length(ptrV), 1e-4));

  // ── The wine. Ground cinnamon starts as streaks and is fed in wandering ribbons.
  let rolls = msRolls(p, aspect, t) * mix(0.35, 1.75, swirl);
  let streak = msFbm(p * vec2<f32>(4.6, 7.5) + vec2<f32>(0.0, 3.0));
  var f = vec4<f32>(rolls, 0.0, smoothstep(0.075, 0.015, abs(streak - 0.5)) + 0.5 * smoothstep(0.55, 0.75, streak));
  if (live) {
    // Trace back along the current (midpoint), then read what was there.
    let here = msLoad(coord, dimsI);
    let mid = msSample(vec2<f32>(coord) + 0.5 - clamp(here.xy, vec2<f32>(-3.0), vec2<f32>(3.0)) * dt * dimsF.y * 0.5, dimsI);
    let from1 = vec2<f32>(coord) + 0.5 - clamp(mid.xy, vec2<f32>(-3.0), vec2<f32>(3.0)) * dt * dimsF.y;
    f = clamp(msSample(from1, dimsI), vec4<f32>(-4.0, -4.0, -8.0, 0.0), vec4<f32>(4.0, 4.0, 8.0, 1.5));
    // One pressure sweep a frame, warm-started: keeps the flow from piling up.
    let eR = msLoad(coord + vec2<i32>(1, 0), dimsI);
    let eL = msLoad(coord - vec2<i32>(1, 0), dimsI);
    let eU = msLoad(coord + vec2<i32>(0, 1), dimsI);
    let eD = msLoad(coord - vec2<i32>(0, 1), dimsI);
    let div = 0.5 * (eR.x - eL.x + eU.y - eD.y);
    f.z = clamp(0.25 * (eR.z + eL.z + eU.z + eD.z - div) * 0.995, -8.0, 8.0);
    f = vec4<f32>(f.xy - 0.5 * vec2<f32>(eR.z - eL.z, eU.z - eD.z), f.zw);
    // Syrup: neighbours drag on each other.
    f = vec4<f32>(mix(f.xy, 0.25 * (eR.xy + eL.xy + eU.xy + eD.xy), 0.10), f.zw);
    f = vec4<f32>(mix(f.xy, rolls, 1.0 - exp(-dt * mix(0.9, 0.45, swirl))), f.zw);
    let boil = msBoil(p, t) * env.x * mix(0.25, 0.65, swirl);
    // The spoon: drags the wine with it and winds a vortex round itself.
    let d = p - ptr;
    let reach = mix(0.075, 0.115, held);
    let g = exp(-dot(d, d) / (reach * reach));
    let whirl = msEddy(p, ptr, reach) * mix(0.12, 0.62, held) * mix(0.6, 1.3, swirl);
    let drag = (ptrV * 0.75 - f.xy) * g * min(length(ptrV) * 3.0, 1.0) * (1.0 - exp(-dt * 14.0));
    f = vec4<f32>(f.xy + (boil + whirl * 3.2) * dt + drag, f.zw);
    // Feed and settle the spice.
    let ribbon = msFbm(vec2<f32>(p.x * 4.6 + 0.9 * sin(t * 0.07), p.y * 7.0 - t * 0.045) + 11.0);
    let feed = smoothstep(0.070, 0.012, abs(ribbon - 0.5)) + 0.5 * smoothstep(0.58, 0.74, ribbon);
    f.w += (feed - f.w) * dt * (0.10 + 0.16 * feed);
    // Keep the filaments crisp against numerical smearing.
    let crisp = f.w + (here.w - 0.25 * (eR.w + eL.w + eU.w + eD.w)) * min(dt * 3.0, 0.06);
    f.w = clamp(crisp, min(f.w, min(min(eR.w, eL.w), min(eU.w, eD.w))), max(f.w, max(max(eR.w, eL.w), max(eU.w, eD.w))));
  }

  // ── Clicks: a pinch of spice drops in and rings the surface.
  var ringH = 0.0;
  var ringN = vec2<f32>(0.0);
  var puff = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, MS_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.2) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let d = p - c;
    let r = length(d);
    let dir = d / max(r, 1e-4);
    let x = r - age * 0.30;
    let fade = smoothstep(0.0, 0.05, age) * exp(-age * 1.0) * (1.0 - smoothstep(2.3, 3.2, age));
    let pack = exp(-x * x * 260.0) * fade;
    ringH += pack * cos(x * 95.0);
    ringN += dir * pack * sin(x * 95.0);
    let blot = msNoise(d * 40.0 + 5.0) * 0.5 + msNoise(d * 90.0) * 0.5;
    if (live && age < 0.30) {
      let q = smoothstep(0.105, 0.02, r + 0.05 * (blot - 0.5));
      f.w += q * dt * 7.0 * (0.4 + blot);
      f = vec4<f32>(f.xy + (dir * exp(-r * r * 90.0) * smoothstep(0.0, 0.03, r) * 3.2 + msEddy(p, c, 0.07) * 2.0) * dt, f.zw);
    }
    puff += exp(-dot(d - vec2<f32>(0.03 * sin(age * 3.0), 0.16 * age), d - vec2<f32>(0.03 * sin(age * 3.0), 0.16 * age)) / (0.004 + 0.012 * age)) * fade;
  }
  // The pot's wall holds the wine.
  let toWall = min(min(p.x, aspect - p.x), min(p.y, 1.0 - p.y));
  let stay = smoothstep(0.0, 0.045, toWall);
  let speedIn = length(f.xy);
  f = clamp(vec4<f32>(f.xy * mix(0.6, 1.0, stay) * min(1.0, 2.6 / max(speedIn, 1e-4)), f.zw), vec4<f32>(-4.0, -4.0, -8.0, 0.0), vec4<f32>(4.0, 4.0, 8.0, 1.5));
  let vel = f.xy;
  let speed = length(vel);
  let cin = f.w;

  // ── Surface slope: spice relief, current and rings.
  var grad = vec2<f32>(0.0);
  if (live) {
    let wide = max(i32(round(dimsF.y / 300.0)), 1);
    let a = msLoad(coord + vec2<i32>(wide, 0), dimsI);
    let b = msLoad(coord - vec2<i32>(wide, 0), dimsI);
    let c = msLoad(coord + vec2<i32>(0, wide), dimsI);
    let e = msLoad(coord - vec2<i32>(0, wide), dimsI);
    grad = vec2<f32>(a.w - b.w + 1.4 * (length(a.xy) - length(b.xy)), c.w - e.w + 1.4 * (length(c.xy) - length(e.xy))) * dimsF.y / (300.0 * f32(wide));
  }
  let chop = vec2<f32>(msNoise(p * 6.0 + t * 0.21) - 0.5, msNoise(p * 6.0 + vec2<f32>(31.0, -t * 0.18)) - 0.5);
  let nrm = normalize(vec3<f32>(-grad * 0.9 - ringN * 0.75 - chop * 0.26, 1.0));

  // Golden streaks: noise smeared along the real streamline through this point, under a
  // window that slides downstream, so the silk is seen to flow.
  var silk = 0.0;
  if (live) {
    var sum = 0.0;
    let stepH = 0.0085;
    for (var side = -1.0; side < 1.5; side += 2.0) {
      var q = p;
      for (var k = 0; k < 9; k++) {
        let v = msLoad(vec2<i32>(floor(q * dimsF.y)), dimsI).xy;
        q += side * stepH * v / max(length(v), 0.012);
        let at = side * (f32(k) + 0.5) / 9.0;
        let win = (0.5 + 0.5 * cos((at - t * 0.45) * MS_TAU)) * (1.0 - at * at);
        silk += msNoise(q * 118.0) * win;
        sum += win;
      }
    }
    silk = smoothstep(0.46, 0.80, silk / max(sum, 1e-3)) * smoothstep(0.012, 0.09, speed);
  }

  // ── Hearth light under the pot: a deep amber bed that breathes and swells with the bass.
  let bed = msFbm(p * 2.1 + vec2<f32>(t * 0.05, -t * 0.09) + nrm.xy * 0.30);
  let mid2 = (p - vec2<f32>(0.5 * aspect, 0.46)) / vec2<f32>(aspect * 0.62, 0.62);
  let heart = exp(-dot(mid2, mid2) * 1.5);
  let hearth = (0.30 + 0.95 * heart) * (0.50 + 0.95 * bed) * (1.0 + 0.85 * env.x * smoothstep(0.30, 0.75, bed) + 0.25 * env.x);
  let thick = 0.72 + 1.75 * cin + 0.70 * (1.0 - heart) - 0.25 * ringH;
  let through = exp(-vec3<f32>(0.42, 1.75, 4.6) * max(thick, 0.05));
  var wine = vec3<f32>(1.0, 0.66, 0.30) * hearth * through * 1.5;
  // Ground cinnamon hangs in the wine and catches the light itself.
  let dusty = smoothstep(0.15, 1.0, cin);
  wine += vec3<f32>(0.46, 0.150, 0.026) * dusty * dusty * (0.10 + 0.34 * hearth) * mix(0.4, 1.3, spice);
  wine += vec3<f32>(1.0, 0.50, 0.12) * silk * (0.10 + 0.42 * hearth) * mix(0.35, 1.0, spice);
  wine += vec3<f32>(1.0, 0.55, 0.16) * max(ringH, 0.0) * 0.30 * (0.3 + hearth);

  // ── Orange-oil film: thickness follows the flow, colours stay in the warm half.
  let film = msFbm(p * 3.3 - vel * 0.9 + vec2<f32>(t * 0.021, 4.0)) * 1.15 + 0.38 * cin + 0.5 * speed + 0.25 * ringH;
  let phase = film * MS_TAU * 2.1;
  let band = 0.5 + 0.5 * cos(vec3<f32>(phase, phase * 1.19 + 0.7, phase * 1.42 + 1.5));
  let sheet = smoothstep(0.38, 0.62, msFbm(p * 1.9 + vec2<f32>(-t * 0.017, t * 0.012) - vel * 0.6 + 23.0));
  let sheen = band * vec3<f32>(1.0, 0.60, 0.34) * sheet;
  let lookUp = pow(clamp(nrm.y * 1.6 + 0.62, 0.0, 1.0), 3.0);
  wine += sheen * oil * (0.085 + 0.42 * lookUp) * (0.8 + 0.5 * env.y);

  // Lit window and hearth mirror in the surface.
  let sunA = normalize(vec3<f32>(-0.42, 0.55, 0.92));
  let sunB = normalize(vec3<f32>(0.60, -0.38, 0.86));
  let specA = pow(clamp(dot(nrm, sunA), 0.0, 1.0), 90.0);
  let specB = pow(clamp(dot(nrm, sunB), 0.0, 1.0), 60.0);
  wine += vec3<f32>(1.0, 0.84, 0.62) * specA * 0.75 + vec3<f32>(1.0, 0.45, 0.14) * specB * 0.55;

  // ── Glitter: cinnamon flakes carried by the current. Two sets of flakes take turns,
  // each moving with the wine for one period and re-dealt while it is dark.
  var glitter = vec3<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let cyc = t / 2.4 + 0.5 * f32(k);
    let ph = fract(cyc);
    let deal = floor(cyc) - 4096.0 * floor(cyc / 4096.0);
    let w = 1.0 - abs(ph * 2.0 - 1.0);
    let carry = vel * (ph - 0.5) * 2.4;
    for (var l = 0; l < 2; l++) {
      let sc = 62.0 + 58.0 * f32(l);
      let g = (p - carry * min(1.0, 0.25 / max(length(carry), 1e-4))) * sc;
      let id = floor(g);
      let key = id + vec2<f32>(deal * 1.7 + f32(k) * 57.0, f32(l) * 91.0);
      let h = msHash(key);
      let h2 = msHash(key + vec2<f32>(3.3, 8.1));
      let d = fract(g) - 0.28 - 0.44 * vec2<f32>(h2, msHash(key + 21.0));
      let have = step(1.0 - (0.10 + 0.72 * smoothstep(0.08, 0.9, cin)) * mix(0.15, 1.0, spice), h);
      let face = pow(0.5 + 0.5 * cos(t * (1.3 + 2.2 * h2) + h * 90.0 + dot(nrm.xy, vec2<f32>(9.0, 7.0))), 9.0);
      let spark = exp(-dot(d, d) * 85.0) * (0.13 + 2.3 * face * (1.0 + 1.3 * env.z));
      glitter += mix(vec3<f32>(1.0, 0.50, 0.12), vec3<f32>(1.0, 0.80, 0.42), face) * spark * have * w;
    }
  }
  wine += glitter * mix(0.0, 0.95, spice) * (0.45 + 0.7 * hearth);

  // ── Floating spices: shadow, lit skin, a thin bright meniscus.
  var solid = 0.0;
  var col = wine;
  for (var i = 0; i < MS_BODIES; i++) {
    let b = msBodyRead(i, aspect, live);
    let r = msBodySize(i);
    let bob = nrm.xy * 0.006;
    let d = p - b.pos + bob;
    let l = length(d);
    if (l > r * 1.75) { continue; }
    let sh = length(d - vec2<f32>(0.010, -0.014)) / r;
    col *= 1.0 - 0.45 * smoothstep(1.25, 0.55, sh);
    let q = msRot(d, -b.turn * MS_TAU) / r;
    let aa = pix / r * 1.2;
    var s = Skin(vec3<f32>(0.0), 0.0, 0.0, 0.0);
    if (i < 5) {
      s = msAnise(q, f32(i), aa);
    } else {
      s = msOrange(q, f32(i), aa);
    }
    let lamp = vec3<f32>(1.0, 0.80, 0.58) * (0.34 + 0.5 * s.high) + vec3<f32>(1.0, 0.42, 0.12) * s.glow * hearth * 0.95;
    var skin = s.col * lamp;
    skin += vec3<f32>(1.0, 0.75, 0.48) * pow(clamp(dot(normalize(vec3<f32>(nrm.xy * 1.2 + d / r * 0.35, 1.0)), sunA), 0.0, 1.0), 26.0) * 0.10 * s.high;
    let meniscus = select(smoothstep(0.14, 0.0, abs(l / r - 1.03)) * 0.10, 0.0, i < 5);
    col += vec3<f32>(1.0, 0.55, 0.2) * meniscus * hearth;
    col = mix(col, skin, s.cover);
    solid = max(solid, s.cover);
  }

  // ── Steam: slow wisps that rise, curl and thin out.
  let sp = vec2<f32>(p.x * 1.9, p.y * 0.95 - t * 0.075);
  let curl = vec2<f32>(msFbm(sp * 1.4 + vec2<f32>(0.0, -t * 0.03)), msFbm(sp * 1.4 + vec2<f32>(9.0, t * 0.02))) - 0.5;
  let wisp = msFbm(sp * vec2<f32>(1.9, 0.9) + curl * 2.3);
  let thread = pow(clamp(1.0 - abs(wisp - 0.5) * 7.5, 0.0, 1.0), 2.0);
  let veil = smoothstep(0.46, 0.78, msFbm(sp * 1.1 + curl * 1.2 + 40.0));
  let mist = clamp((thread * 0.42 + veil * 0.36) * (0.35 + 0.65 * veil) * steam * (1.0 + 0.35 * env.y) + puff * 0.20 * (0.4 + steam), 0.0, 0.6);
  col = mix(col, vec3<f32>(0.50, 0.34, 0.23) * (0.45 + 0.65 * heart), mist);

  // Dark copper shade at the pot's edge.
  col *= mix(0.30, 1.0, smoothstep(-0.02, 0.17, toWall));

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = msAces(hdr * 0.66);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Floating spice is solid, thick wine nearly so, thin bright wine lets a little through.
  let alpha = clamp(max(solid, 0.62 + 0.22 * clamp(thick * 0.6, 0.0, 1.0) + 0.5 * lum), 0.0, 1.0);
  let depth = clamp(0.30 + 0.12 * cin + 0.10 * ringH + 0.35 * solid, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = f;
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), MS_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x < 2 + 2 * MS_BODIES) {
      let i = (coord.x - 2) / 2;
      let b = msBodyStep(i, aspect, live, dt, dimsI, ptr, held);
      if ((coord.x & 1) == 0) {
        let hi = floor(b.pos * 64.0) / 64.0;
        stored = vec4<f32>(hi.x, b.pos.x - hi.x, hi.y, b.pos.y - hi.y);
      } else {
        let hi = floor(b.turn * 64.0) / 64.0;
        stored = vec4<f32>(hi, b.turn - hi, b.spin, 0.0);
      }
    }
  }
  textureStore(dataTextureA, coord, stored);
}
