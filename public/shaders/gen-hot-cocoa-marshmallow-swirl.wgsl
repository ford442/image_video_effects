// ═══════════════════════════════════════════════════════════════════
//  Hot Cocoa Marshmallow Swirl
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): meniscus gloss (mids: the cocoa climbs the wall and the foot of each
//         marshmallow, and that lip catches a flickering line of hearth light); bobbing
//         wakes (bass hits, click: each marshmallow floats on its own spring, and rings
//         run out from its foot and push the fluid); caramel thread (held: the spoon lets
//         out a thread whose points ride the simulated current, so it winds into the
//         vortex, thins and dissolves); table hum (bass: the round surface stands in rings
//         and lobes, and the window shivers in it)
//  Ideas: a mug of cocoa seen from above as a real viscous fluid (self-advection, one
//         pressure sweep a frame, a wall that holds it still); the cream is a second
//         phase that pulls itself into clean ribbons (Allen-Cahn) while the stir winds
//         them up, with the amount of cream held steady by sampling the whole mug;
//         toasted marshmallows ride the current, bump each other and melt, each leaving
//         its own trail of foam; cinnamon is a fine powder carried by the same flow; a
//         lit window bends in the glossy surface; steam rises over everything
//  A packing: raw (velocity x, velocity y in screen heights / s, pressure, cream 0..1)
//         from row 1 up. Row 0 = state: 0 = (fract time, magic, pointer x, pointer y),
//         1 = (eased bass, mids, treble, held), 2 = (mean cream, 0, 0, 0), 3 + 2i =
//         marshmallow i (x hi, x lo, y hi, y lo), 4 + 2i = (turn hi, turn lo, spin, 0),
//         15 + i = marshmallow i (bob, bob speed, 0, 0), 21 = (next thread slot, wait, slow
//         bass, thread life), 22 + 2j = thread point j (x hi, x lo, y hi, y lo), 23 + 2j =
//         (strength 0..1, starts a thread, 0, 0).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const HC_TAU: f32 = 6.28318530718;
const HC_MAGIC: f32 = 0.6640625;
const HC_BODIES: i32 = 6;
const HC_CLICKS: u32 = 4u;
const HC_THREAD: i32 = 20;
const HC_FLOAT: f32 = 8.2;             // how fast a marshmallow bobs, rad / s

// v with the ten mantissa bits that rgba16float feedback keeps. The clock and the pointer are rounded before they are used as
// well as stored, so a repeated frame time is no time at all and a still pointer is still.
fn hcKept(v: vec2<f32>) -> vec2<f32> {
  let r = bitcast<vec2<f32>>((bitcast<vec2<u32>>(v) + vec2<u32>(0x1000u)) & vec2<u32>(0xffffe000u));
  return select(vec2<f32>(0.0), r, abs(v) >= vec2<f32>(6.2e-5));
}

fn hcAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hcHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn hcNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = hcHash(i);
  let b = hcHash(i + vec2<f32>(1.0, 0.0));
  let c = hcHash(i + vec2<f32>(0.0, 1.0));
  let d = hcHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn hcFbm(p: vec2<f32>) -> f32 {
  return 0.55 * hcNoise(p) + 0.29 * hcNoise(p * 2.03 + 7.1) + 0.16 * hcNoise(p * 4.1 + 19.0);
}

fn hcRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Fluid texel, kept off the state row and inside the frame.
fn hcLoad(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(c, vec2<i32>(0, 1), dims - 1), 0);
}

// Four exact loads, blended by hand: C is raw state and is never filtered.
fn hcSample(at: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let q = at - 0.5;
  let i = vec2<i32>(floor(q));
  let f = fract(q);
  return mix(mix(hcLoad(i, dims), hcLoad(i + vec2<i32>(1, 0), dims), f.x),
             mix(hcLoad(i + vec2<i32>(0, 1), dims), hcLoad(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// Curl of a Gaussian hill: a round eddy with no divergence.
fn hcEddy(d: vec2<f32>, r: f32) -> vec2<f32> {
  return vec2<f32>(-d.y, d.x) / r * exp(0.5 - 0.5 * dot(d, d) / (r * r));
}

// The stir: one wide vortex whose eye wanders, with two slower eddies in its lee. d from the
// middle of the mug, r = mug radius.
fn hcStir(d: vec2<f32>, r: f32, t: f32) -> vec2<f32> {
  let eye = vec2<f32>(sin(t * 0.17), cos(t * 0.13)) * r * 0.16;
  var v = 0.26 * hcEddy(d - eye, r * 0.46);
  v -= 0.13 * hcEddy(d - r * vec2<f32>(0.62 * cos(t * 0.071), 0.62 * sin(t * 0.071)), r * 0.17);
  v -= 0.10 * hcEddy(d - r * vec2<f32>(0.60 * cos(t * 0.053 + 2.5), 0.60 * sin(t * 0.053 + 2.5)), r * 0.15);
  return v;
}

// Warm cells turning over: divergence-free, neighbours turn opposite ways.
fn hcCells(d: vec2<f32>, t: f32) -> vec2<f32> {
  let a = d * 13.0 + vec2<f32>(t * 0.21, 0.8 * sin(t * 0.19));
  let b = d.yx * 21.0 + vec2<f32>(-t * 0.27, 0.8 * cos(t * 0.23));
  return vec2<f32>(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y)) + 0.5 * vec2<f32>(-cos(b.y) * sin(b.x), sin(b.y) * cos(b.x));
}

// Cream as it is poured into a turning mug: a noise field wound into a spiral that turns
// with the stir and slowly changes. d in mug radii, area = wanted share of cream.
fn hcPour(d: vec2<f32>, t: f32, area: f32) -> f32 {
  let w = hcRot(d, 5.4 * exp(-length(d) * 2.1) - 0.25 * t);
  let n = hcFbm(w * vec2<f32>(3.8, 6.0) + vec2<f32>(3.0 + 0.031 * t, 3.0 - 0.043 * t));
  return smoothstep(0.03, -0.03, abs(n - 0.5) - 0.19 * area);
}

fn hcBodySize(i: i32, r: f32) -> f32 {
  return r * (0.150 - 0.013 * f32(i % 4));
}

struct Body {
  pos: vec2<f32>,    // from the middle of the mug
  turn: f32,
  spin: f32,
}

fn hcBodyRead(i: i32, mugR: f32, live: bool) -> Body {
  if (!live) {
    let fi = f32(i);
    let a = fi * 2.39996 + 0.7;
    return Body(vec2<f32>(cos(a), sin(a)) * mugR * (0.30 + 0.42 * fract(fi * 0.618)), fract(fi * 0.37), 0.0);
  }
  let a = textureLoad(dataTextureC, vec2<i32>(3 + 2 * i, 0), 0);
  let b = textureLoad(dataTextureC, vec2<i32>(4 + 2 * i, 0), 0);
  return Body(clamp(vec2<f32>(a.x + a.y, a.z + a.w), vec2<f32>(-1.0), vec2<f32>(1.0)), fract(b.x + b.y + 1.0), clamp(b.z, -2.0, 2.0));
}

fn hcBodyStep(i: i32, mid: vec2<f32>, mugR: f32, dt: f32, dims: vec2<i32>, ptr: vec2<f32>, held: f32) -> Body {
  var b = hcBodyRead(i, mugR, true);
  let h = f32(dims.y);
  let r = hcBodySize(i, mugR);
  let at = b.pos + mid;
  // The current under four points of the rim gives both the drift and the spin.
  let e = hcSample((at + vec2<f32>(r * 0.7, 0.0)) * h, dims).xy;
  let w = hcSample((at - vec2<f32>(r * 0.7, 0.0)) * h, dims).xy;
  let n = hcSample((at + vec2<f32>(0.0, r * 0.7)) * h, dims).xy;
  let s = hcSample((at - vec2<f32>(0.0, r * 0.7)) * h, dims).xy;
  var v = (e + w + n + s) * 0.25;
  let curl = ((e.y - w.y) - (n.x - s.x)) / (2.8 * r);
  for (var j = 0; j < HC_BODIES; j++) {
    if (j == i) { continue; }
    let d = b.pos - hcBodyRead(j, mugR, true).pos;
    let l = max(length(d), 1e-3);
    v += d / l * 2.4 * max((r + hcBodySize(j, mugR)) * 1.04 - l, 0.0);
  }
  // The spoon pushes them aside; the mug wall turns them back.
  let dp = at - ptr;
  let lp = max(length(dp), 1e-3);
  v += dp / lp * mix(0.03, 0.30, held) * smoothstep(r + 0.07, r * 0.7, lp);
  let l = length(b.pos);
  v -= b.pos / max(l, 1e-3) * max(l + r * 1.05 - mugR * 0.97, 0.0) * 5.0;
  // The middle of the mug sits a little lower, so they gather loosely round it.
  v -= b.pos * 0.45 * smoothstep(0.45, 0.95, l / mugR);
  v *= min(1.0, 0.7 / max(length(v), 1e-4));
  b.pos += v * dt;
  b.pos *= min(1.0, (mugR - r * 0.8) / max(length(b.pos), 1e-4));
  b.spin += (clamp(curl * 0.5, -4.0, 4.0) / HC_TAU - b.spin) * (1.0 - exp(-dt * 2.5));
  b.turn = fract(b.turn + b.spin * dt + 1.0);
  return b;
}

// How a marshmallow floats: (height, speed), 0 at rest.
fn hcBob(i: i32, live: bool) -> vec2<f32> {
  return select(vec2<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(15 + i, 0), 0).xy, vec2<f32>(-1.0, -9.0), vec2<f32>(1.0, 9.0)), live);
}

struct Bead {
  pos: vec2<f32>,    // from the middle of the mug
  left: f32,         // 1 fresh .. 0 dissolved
  first: bool,       // a new thread starts here
}

fn hcBead(j: i32) -> Bead {
  let k = (j + HC_THREAD) % HC_THREAD;
  let a = textureLoad(dataTextureC, vec2<i32>(22 + 2 * k, 0), 0);
  let b = textureLoad(dataTextureC, vec2<i32>(23 + 2 * k, 0), 0);
  return Bead(clamp(vec2<f32>(a.x + a.y, a.z + a.w), vec2<f32>(-1.0), vec2<f32>(1.0)), clamp(b.x, 0.0, 1.0), b.y > 0.5);
}

// Distance to a segment, and how far along it.
fn hcSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  let ab = b - a;
  let k = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-7), 0.0, 1.0);
  return vec2<f32>(length(p - a - ab * k), k);
}

// Rounded box; the marshmallows are soft barrels, some on end, some on their side.
fn hcPuff(q: vec2<f32>, i: i32) -> f32 {
  let side = (i % 3) == 1;
  let b = select(vec2<f32>(0.30, 0.30), vec2<f32>(0.42, 0.24), side);
  let d = abs(q) - b;
  return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0) - select(0.62, 0.52, side);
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
  let mid = vec2<f32>(0.5 * aspect, 0.5);
  let mugR = 0.452 * min(1.0, aspect * 1.02);
  let d0 = p - mid;
  let r0 = length(d0);

  let stir = clamp(u.zoom_params.x, 0.0, 1.0);
  let cream = clamp(u.zoom_params.y, 0.0, 1.0);
  let spice = clamp(u.zoom_params.z, 0.0, 1.0);
  let steam = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let ptr = hcKept(clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(aspect, 1.0));

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - HC_MAGIC) < 0.01;
  let clock = hcKept(vec2<f32>(fract(t), 0.0)).x;
  let dt = select(0.0, min(fract(clock - s0.x + 1.0), 0.05), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(2.2, 2.5, 6.0), vec3<f32>(8.0, 10.0, 26.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 7.0)), 0.0, 1.0);
  let want = mix(0.16, 0.58, cream);
  let mean = select(want, clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0).x, 0.0, 1.0), live);
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(aspect, 1.0) + 0.01), live);
  var ptrV = (ptr - ptrWas) / max(dt, 0.004);
  ptrV *= min(1.0, 2.2 / max(length(ptrV), 1e-4));

  // ── The cocoa. It starts already half stirred: cream wound into a spiral.
  let wall = smoothstep(mugR, mugR * 0.86, r0);
  let flow = hcStir(d0, mugR, t) * mix(0.30, 1.9, stir) * wall;
  let first = hcPour(d0 / mugR, t, want);
  var f = vec4<f32>(flow, 0.0, first);
  if (live && dt <= 0.0) {
    // The same moment drawn again: the pressure, drag and wall steps count frames, so skip them.
    f = hcLoad(coord, dimsI);
  } else if (live) {
    // Trace back along the current (midpoint), then read what was there.
    let here = hcLoad(coord, dimsI);
    let q1 = hcSample(vec2<f32>(coord) + 0.5 - clamp(here.xy, vec2<f32>(-3.0), vec2<f32>(3.0)) * dt * dimsF.y * 0.5, dimsI);
    let from1 = vec2<f32>(coord) + 0.5 - clamp(q1.xy, vec2<f32>(-3.0), vec2<f32>(3.0)) * dt * dimsF.y;
    f = clamp(hcSample(from1, dimsI), vec4<f32>(-4.0, -4.0, -8.0, 0.0), vec4<f32>(4.0, 4.0, 8.0, 1.0));
    // Cocoa is thick: it carries its own motion only weakly, so a spin does not fling it out.
    f = vec4<f32>(mix(here.xy, f.xy, 0.25), f.zw);
    // One pressure sweep a frame, warm-started: keeps the flow from piling up.
    let eR = hcLoad(coord + vec2<i32>(1, 0), dimsI);
    let eL = hcLoad(coord - vec2<i32>(1, 0), dimsI);
    let eU = hcLoad(coord + vec2<i32>(0, 1), dimsI);
    let eD = hcLoad(coord - vec2<i32>(0, 1), dimsI);
    let div = 0.5 * (eR.x - eL.x + eU.y - eD.y);
    f.z = clamp(0.25 * (eR.z + eL.z + eU.z + eD.z - div) * 0.995, -8.0, 8.0);
    f = vec4<f32>(f.xy - 0.5 * vec2<f32>(eR.z - eL.z, eU.z - eD.z), f.zw);
    // Thick cocoa: neighbours drag on each other, and the spoon's work dies away.
    f = vec4<f32>(mix(f.xy, 0.25 * (eR.xy + eL.xy + eU.xy + eD.xy), 0.12), f.zw);
    f = vec4<f32>(mix(f.xy, flow, 1.0 - exp(-dt * mix(1.6, 0.95, stir))), f.zw);
    // Bass: warm cells well up and turn over, gently.
    let warm = hcCells(d0, t) * (0.05 + 0.46 * env.x) * (0.8 + 0.2 * sin(t * 1.3));
    // The spoon drags the cocoa with it and winds a vortex round itself.
    let d = p - ptr;
    let reach = mix(0.050, 0.080, held);
    let g = exp(-dot(d, d) / (reach * reach));
    let whirl = hcEddy(d, reach) * mix(0.10, 0.66, held) * mix(0.6, 1.3, stir);
    let drag = (ptrV * 0.75 - f.xy) * g * min(length(ptrV) * 3.0, 1.0) * (1.0 - exp(-dt * 14.0));
    f = vec4<f32>(f.xy + (warm + whirl * 3.2) * dt + drag, f.zw);

    // Cream and cocoa part into clean ribbons. The threshold leans so the total stays put.
    let avg = 0.25 * (eR.w + eL.w + eU.w + eD.w);
    let split = clamp(0.5 + 1.3 * (mean - want), 0.30, 0.70);
    var c = f.w;
    c += c * (1.0 - c) * (c - split) * min(dt * 5.0, 0.4);
    c += (avg - here.w) * 0.02;
    // The spiral keeps being poured, so ribbons are stretched thin but never run out.
    c += (first - c) * (1.0 - exp(-dt * 1.25));
    // A pressed spoon folds cream and cocoa into a two-armed spiral.
    let ld = max(length(d), 1e-4);
    let arms = cos(2.0 * select(0.0, atan2(d.y, d.x), ld > 2e-4) + 7.0 * log(ld / reach) - t * 5.0);
    c += (smoothstep(-0.05, 0.35, arms) - c) * held * exp(-ld * ld / (reach * reach * 2.6)) * (1.0 - exp(-dt * 5.0));
    // A thread of cream is poured in on one side, dark cocoa wells up on the other.
    let pa = t * 0.31;
    let pour = mid + mugR * vec2<f32>(cos(pa), sin(pa)) * (0.52 + 0.22 * sin(t * 0.23));
    let well = mid + mugR * vec2<f32>(cos(pa * 0.8 + 2.7), sin(pa * 0.8 + 2.7)) * (0.46 + 0.26 * cos(t * 0.19));
    let dw = p - well;
    let dq = p - pour;
    c += exp(-dot(dq, dq) / (0.00032 + 0.00050 * cream)) * dt * 9.0 * step(mean, want + 0.05);
    c -= exp(-dot(dw, dw) / 0.0011) * dt * 7.0 * step(want - 0.05, mean);
    // Marshmallows melt at the waterline.
    for (var i = 0; i < HC_BODIES; i++) {
      let r = hcBodySize(i, mugR);
      let l = length(d0 - hcBodyRead(i, mugR, true).pos) / r;
      c += smoothstep(1.13, 0.98, l) * dt * mix(1.6, 5.0, cream) * step(mean, want + 0.10);
    }
    f.w = c;
    // A bobbing marshmallow pumps the cocoa round its foot.
    for (var i = 0; i < HC_BODIES; i++) {
      let bob = hcBob(i, true);
      if (bob.y == 0.0) { continue; }
      let e = d0 - hcBodyRead(i, mugR, true).pos;
      let l = max(length(e), 1e-4);
      let x = (l - hcBodySize(i, mugR)) / 0.030;
      f = vec4<f32>(f.xy - e / l * bob.y * exp(-x * x) * dt * 0.55, f.zw);
    }
  }

  // ── Clicks: a drop of cream falls in, spreads into a flower and rings the surface.
  var ringH = 0.0;
  var ringN = vec2<f32>(0.0);
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, HC_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.2) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let d = p - c;
    let r = length(d);
    let dir = d / max(r, 1e-4);
    let x = r - age * 0.26;
    let fade = smoothstep(0.0, 0.05, age) * exp(-age * 1.05) * (1.0 - smoothstep(2.3, 3.2, age));
    let pack = exp(-x * x * 300.0) * fade;
    ringH += pack * cos(x * 98.0);
    ringN += dir * pack * sin(x * 98.0);
    if (live && age < 0.36) {
      let a = select(0.0, atan2(d.y, d.x), r > 1e-5);
      let petal = 0.050 + 0.016 * cos(a * 5.0 + r * 60.0);
      f.w += smoothstep(petal, petal * 0.55, r) * dt * 11.0;
      f = vec4<f32>(f.xy + (dir * exp(-r * r * 150.0) * smoothstep(0.0, 0.03, r) * 2.4 + hcEddy(d, 0.055) * 3.0) * dt, f.zw);
    }
  }
  // Bobbing wakes: rings run out from the foot of each marshmallow while it bobs.
  if (r0 < mugR * 1.02) {
    for (var i = 0; i < HC_BODIES; i++) {
      let bob = hcBob(i, live);
      let swing = length(vec2<f32>(bob.x, bob.y / HC_FLOAT));
      if (swing < 0.002) { continue; }
      let e = d0 - hcBodyRead(i, mugR, live).pos;
      let l = max(length(e), 1e-4);
      let x = l - hcBodySize(i, mugR) * 0.96;
      let pack = swing * exp(-max(x, 0.0) * 12.0) * smoothstep(-0.012, 0.010, x);
      let wave = x * 118.0 - t * HC_FLOAT;
      ringH += pack * cos(wave) * 1.5;
      ringN += e / l * pack * sin(wave) * 1.7;
    }
    // Table hum: standing rings and six lobes, as in a cup beside a loudspeaker.
    if (env.x > 0.002) {
      let k = r0 / mugR;
      let out = d0 / max(r0, 1e-4);
      let a = select(0.0, atan2(d0.y, d0.x), r0 > 1e-4);
      let hum = min(env.x, 1.3) * smoothstep(1.0, 0.90, k);
      let rings = sin(k * 34.0 - 0.785) / sqrt(1.0 + k * 9.0) * sin(t * 7.3);
      let lobes = smoothstep(0.12, 0.42, k) * sin(t * 5.9 + 1.0);
      ringN += out * hum * (rings * 1.25 + sin(k * 27.0) * cos(a * 6.0) * lobes * 0.50);
      ringN += vec2<f32>(-out.y, out.x) * hum * cos(k * 27.0) * sin(a * 6.0) * lobes * 0.42;
      ringH += hum * cos(k * 34.0 - 0.785) / sqrt(1.0 + k * 9.0) * sin(t * 7.3) * 0.85;
    }
  }
  let sp0 = length(f.xy);
  let grip = select(smoothstep(mugR * 1.005, mugR * 0.93, r0), 1.0, live && dt <= 0.0);
  f = clamp(vec4<f32>(f.xy * grip * min(1.0, 2.4 / max(sp0, 1e-4)), f.z, f.w), vec4<f32>(-4.0, -4.0, -8.0, 0.0), vec4<f32>(4.0, 4.0, 8.0, 1.0));
  if (r0 > mugR * 1.01) { f.w = 0.0; }
  let vel = f.xy;
  let speed = length(vel);
  let foam0 = f.w;

  // ── Surface: soft cream relief, milk that has bled out of it, rings.
  var milk = foam0;
  var grad = vec2<f32>(0.0);
  if (live && r0 < mugR * 1.02) {
    var sum = 0.0;
    for (var k = 0; k < 8; k++) {
      let a = f32(k) * HC_TAU / 8.0;
      let o = vec2<f32>(cos(a), sin(a));
      let near1 = hcLoad(vec2<i32>(floor((p + o * 0.0060) * dimsF.y)), dimsI).w;
      let wide = hcLoad(vec2<i32>(floor((p + o * 0.0190) * dimsF.y)), dimsI).w;
      grad += o * (near1 + 0.7 * wide) * 0.25;
      sum += near1 + 1.6 * wide;
    }
    milk = sum / (8.0 * 2.6);
  }
  let chop = vec2<f32>(hcNoise(d0 * 9.0 + t * 0.23) - 0.5, hcNoise(d0 * 9.0 + vec2<f32>(31.0, -t * 0.20)) - 0.5);
  let edgeUp = smoothstep(mugR - 0.030, mugR, r0);              // the cocoa climbs the wall a little
  let dirOut = d0 / max(r0, 1e-4);
  let nrm = normalize(vec3<f32>(-grad * 0.62 - ringN * 0.72 - chop * (0.12 + 0.30 * env.x) - dirOut * edgeUp * 0.9 + vel * 0.28, 1.0));
  let key = normalize(vec3<f32>(-0.48, 0.60, 0.70));
  let nl = clamp(dot(nrm, key), 0.0, 1.0);

  // Foam bubbles, carried by the current in two overlapping turns.
  var bubble = 0.0;
  var dustC = 0.0;                      // cinnamon cover
  var spark = 0.0;
  for (var k = 0; k < 2; k++) {
    let cyc = t / 2.6 + 0.5 * f32(k);
    let ph = fract(cyc);
    let deal = floor(cyc) - 4096.0 * floor(cyc / 4096.0);
    let w = 1.0 - abs(ph * 2.0 - 1.0);
    let c1 = vel * (ph - 0.5) * 2.6;
    let carry = d0 - c1 * min(1.0, 0.22 / max(length(c1), 1e-4));
    // Where the powder lies: long clouds drawn out by the stir.
    let warp = hcRot(carry, 2.6 * exp(-dot(carry, carry) * 9.0)) * vec2<f32>(7.0, 11.0);
    let cloud = smoothstep(0.50, 0.74, hcFbm(warp + vec2<f32>(5.0 + deal * 0.21, 2.0)));
    for (var l = 0; l < 2; l++) {
      let sc = 105.0 + 95.0 * f32(l);
      let g = hcRot(carry, 0.5 + 1.9 * f32(l) + 0.9 * f32(k)) * sc;
      let id = floor(g);
      let key1 = id + vec2<f32>(deal * 1.7 + f32(k) * 57.0, f32(l) * 91.0);
      let h = hcHash(key1);
      let h2 = hcHash(key1 + vec2<f32>(3.3, 8.1));
      let dd = fract(g) - 0.18 - 0.64 * vec2<f32>(h2, hcHash(key1 + 21.0));
      let have = step(h, (0.03 + 0.62 * cloud) * spice);
      let soft = max(0.030 + 0.050 * h2, pix * pix * sc * sc * 0.25);
      dustC += have * exp(-dot(dd, dd) / soft) * w * (0.55 + 0.45 * h2);
      spark += have * exp(-dot(dd, dd) / soft) * w * pow(0.5 + 0.5 * cos(t * (1.0 + 2.0 * h2) + h * 90.0), 10.0);
      // Bubbles share the grid, one per cell, only where there is foam.
      let bd = length(fract(g * 0.62 + 0.37) - 0.5);
      let bh = hcHash(floor(g * 0.62 + 0.37) + vec2<f32>(deal + f32(k) * 13.0, 7.0 + f32(l)));
      let br = 0.18 + 0.26 * bh;
      bubble += w * step(0.55, bh) * (smoothstep(br, br - 0.12, bd) - 1.7 * smoothstep(0.10, 0.0, abs(bd - br)));
    }
  }

  // ── Colour: dark chocolate, milk chocolate where cream has bled, ivory foam on top.
  let foam = smoothstep(0.30, 0.70, foam0);
  let bleed = clamp(milk * 1.15, 0.0, 1.0);
  let dark = mix(vec3<f32>(0.050, 0.0155, 0.0060), vec3<f32>(0.082, 0.028, 0.0110), hcFbm(d0 * 6.0 - vel * 0.7 + t * 0.02));
  let milky = vec3<f32>(0.330, 0.150, 0.066);
  let ivory = vec3<f32>(0.900, 0.735, 0.520);
  var body = mix(dark, milky, smoothstep(0.02, 0.62, bleed) * 0.80);
  let plump = smoothstep(0.35, 0.95, milk);
  body = mix(body, mix(vec3<f32>(0.600, 0.375, 0.205), ivory, plump), foam);
  body *= 1.0 + 0.10 * clamp(bubble, -1.5, 1.0) * foam * smoothstep(0.0034, 0.0014, pix);
  // Powder darkens the foam and warms the cocoa.
  let powder = clamp(dustC * 0.85, 0.0, 0.92);
  body = mix(body, mix(vec3<f32>(0.300, 0.100, 0.026), vec3<f32>(0.250, 0.080, 0.020), foam), powder);
  let shade = 0.30 + 0.95 * nl;
  let bounce = vec3<f32>(1.0, 0.45, 0.15) * (0.09 + 0.10 * env.x) * clamp(0.5 - nrm.y * 0.9 + nrm.x * 0.4, 0.0, 1.0);
  var col = body * (vec3<f32>(1.0, 0.90, 0.76) * shade + bounce);
  // Warm currents show as a glow from below, where the cocoa is thin.
  let cell = 0.5 + 0.5 * sin(d0.x * 13.0 + t * 0.21) * sin(d0.y * 13.0 + 0.8 * sin(t * 0.19));
  col += vec3<f32>(0.34, 0.105, 0.022) * env.x * cell * cell * (1.0 - 0.75 * foam) * 0.42;
  col += vec3<f32>(1.0, 0.56, 0.20) * spark * (0.10 + 0.55 * env.z) * 0.7 * spice;
  col += vec3<f32>(1.0, 0.72, 0.44) * max(ringH, 0.0) * 0.17;

  // A lit window in the glossy surface, bent by every ripple; tree lights along the far wall.
  let gloss = 1.0 - 0.72 * foam;
  let look = d0 / mugR + nrm.xy * 1.25;
  let wq = hcRot(look - vec2<f32>(-0.36, 0.45), 0.24);
  let pane = smoothstep(0.215, 0.175, abs(wq.x)) * smoothstep(0.165, 0.125, abs(wq.y)) * smoothstep(0.010, 0.030, abs(wq.x)) * smoothstep(0.010, 0.030, abs(wq.y));
  col += vec3<f32>(1.0, 0.80, 0.56) * pane * gloss * 0.40;
  let la = atan2(look.y, look.x);
  let bulbId = floor(la * 4.2);
  let bulb = vec2<f32>((fract(la * 4.2) - 0.5) / 4.2, length(look) - 0.86);
  let bh2 = hcHash(vec2<f32>(bulbId, 5.0));
  let bulbCol = select(select(vec3<f32>(1.0, 0.55, 0.18), vec3<f32>(1.0, 0.14, 0.07), bh2 > 0.55), vec3<f32>(0.22, 0.85, 0.32), bh2 > 0.80);
  col += bulbCol * exp(-dot(bulb, bulb) * 1100.0) * gloss * (0.22 + 0.13 * sin(t * (0.8 + bh2) + bh2 * 30.0) + 0.35 * env.y);
  let sheen = pow(clamp(dot(nrm, normalize(key + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 70.0);
  col += vec3<f32>(1.0, 0.86, 0.66) * sheen * (0.10 + 0.22 * gloss);

  // Meniscus gloss: the cocoa climbs the wall, so its lip curves up to face the hearth on one side
  // and the window on the other. Foam is too stiff to climb.
  let fireside = normalize(vec3<f32>(0.66, -0.52, 0.55));
  let lipLit = min(env.y * 1.4, 1.4) * (0.86 + 0.14 * sin(t * 5.1) * sin(t * 3.3 + 1.0)) * (1.0 - 0.60 * foam);
  if (lipLit > 0.002 && r0 < mugR) {
    let climb = exp(-(mugR - r0) / 0.0170);
    let ln = normalize(vec3<f32>(-dirOut * climb * 2.6 + chop * 0.35 + nrm.xy * 0.25, 1.0));
    col *= 1.0 - 0.45 * climb * min(lipLit, 1.0);
    let hot = pow(clamp(dot(ln, normalize(fireside + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 54.0);
    let pale = pow(clamp(dot(ln, normalize(key + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 80.0);
    col += (vec3<f32>(1.0, 0.44, 0.12) * hot * 3.4 + vec3<f32>(1.0, 0.84, 0.62) * pale * 1.0) * smoothstep(0.08, 0.40, climb) * lipLit;
  }

  // Caramel thread: a chain of points let out by the held spoon and carried by the current. Each
  // point bends a short curve between its neighbours.
  let reel = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(21, 0), 0), live);
  if (reel.w > 0.0 && r0 < mugR) {
    let newest = i32(clamp(reel.x, 0.0, f32(HC_THREAD - 1))) - 1;
    var near1 = 1.0;                   // distance to the thread, in thread widths
    var fresh = 0.0;
    var warmth = 0.0;
    for (var n1 = 0; n1 < HC_THREAD - 1; n1++) {
      let b = hcBead(newest - n1);
      if (b.left <= 0.0) { continue; }
      // Older neighbour (none where a thread starts), newer neighbour (the spoon for the newest).
      let older = hcBead(newest - n1 - 1);
      let newer = hcBead(newest - n1 + 1);
      let joinA = !b.first && older.left > 0.0 && n1 < HC_THREAD - 2;
      let joinB = n1 > 0 && !newer.first;
      let a0 = select(b.pos, 0.5 * (older.pos + b.pos), joinA);
      let c0 = select(b.pos, 0.5 * (newer.pos + b.pos), joinB);
      let span = length(a0 - b.pos) + length(c0 - b.pos);
      if (length(d0 - b.pos) > span + 0.06) { continue; }
      let whole = b.left * smoothstep(0.30, 0.16, span);
      if (whole <= 0.0) { continue; }
      var dd = 1.0;
      var from1 = a0;
      for (var k = 1; k <= 4; k++) {
        let x = f32(k) / 4.0;
        let to1 = mix(mix(a0, b.pos, x), mix(b.pos, c0, x), x);
        dd = min(dd, hcSeg(d0, from1, to1).x);
        from1 = to1;
      }
      let wide = 0.0135 * mix(0.45, 1.0, smoothstep(0.0, 0.6, b.left)) * mix(1.0, 0.60, smoothstep(0.03, 0.14, span));
      if (dd / wide < near1) {
        near1 = dd / wide;
        fresh = whole;
      }
      warmth = max(warmth, exp(-dd / 0.022) * whole);
    }
    // Sugar darkens the cocoa it touches to amber, and the thread itself is a glossy round bead.
    col += vec3<f32>(0.300, 0.094, 0.012) * warmth * 0.42;
    let shape = smoothstep(1.0, 1.0 - max(pix / 0.0135, 0.14), near1) * smoothstep(0.0, 0.35, fresh);
    let dome = sqrt(max(1.0 - near1 * near1, 0.0));
    let amber = mix(vec3<f32>(0.130, 0.030, 0.004), vec3<f32>(0.600, 0.190, 0.018), dome * dome);
    col = mix(col, amber * (0.45 + 0.75 * nl) + vec3<f32>(1.0, 0.86, 0.60) * smoothstep(0.90, 1.0, dome) * 0.30, shape * 0.92);
  }

  // ── Marshmallows: soft barrels, toasted on top, lit through at the rim.
  var solid = 0.0;
  for (var i = 0; i < HC_BODIES; i++) {
    let b = hcBodyRead(i, mugR, live);
    let lift = hcBob(i, live).x;                              // seen from above, a raised one is nearer
    let r = hcBodySize(i, mugR) * (1.0 + 0.085 * lift);
    let d = d0 - b.pos + nrm.xy * 0.003;
    let l = length(d);
    if (l > r * 1.9) { continue; }
    // Shadow away from the window, then a thin wet line round the foot.
    let sq = hcRot(d + vec2<f32>(-0.012, 0.015) * (1.0 + 0.9 * lift), -b.turn * HC_TAU) / r;
    col *= 1.0 - 0.50 * smoothstep(0.30, -0.28, hcPuff(sq, i));
    let q = hcRot(d, -b.turn * HC_TAU) / r;
    let sd = hcPuff(q, i) + 0.030 * (hcNoise(q * 2.7 + f32(i) * 9.0) - 0.5);
    let cov = smoothstep(pix / r, -pix / r, sd);
    col += vec3<f32>(0.62, 0.42, 0.24) * smoothstep(0.075, 0.0, abs(sd - 0.02)) * 0.16;
    if (lipLit > 0.002 && sd > -0.05) {
      // The same lip at the foot of the marshmallow, leaning the other way.
      let climb = exp(-max(sd, 0.0) * r / 0.0100);
      let ln = normalize(vec3<f32>(d / max(l, 1e-4) * climb * 2.4 + nrm.xy * 0.25, 1.0));
      let hot = pow(clamp(dot(ln, normalize(fireside + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 40.0);
      col *= 1.0 - 0.35 * climb * min(lipLit, 1.0);
      col += vec3<f32>(1.0, 0.44, 0.12) * hot * smoothstep(0.12, 0.45, climb) * lipLit * 3.2;
    }
    if (cov <= 0.0) { continue; }
    // Domed height and its slope.
    let e = 0.03;
    let gx = hcPuff(q + vec2<f32>(e, 0.0), i) - hcPuff(q - vec2<f32>(e, 0.0), i);
    let gy = hcPuff(q + vec2<f32>(0.0, e), i) - hcPuff(q - vec2<f32>(0.0, e), i);
    let rim = clamp(1.0 + sd / 0.46, 0.0, 1.0);
    let lumps = vec2<f32>(hcNoise(q * 4.0 + 3.0 + f32(i)), hcNoise(q * 4.0 + 30.0 + f32(i))) - 0.5;
    let slope = hcRot(vec2<f32>(gx, gy) / (2.0 * e) * rim * rim * 1.7 + lumps * 0.42, b.turn * HC_TAU);
    let mn = normalize(vec3<f32>(slope, 1.0));
    let ml = clamp((dot(mn, key) + 0.35) / 1.35, 0.0, 1.0);
    // Toast: gold spreading to brown blisters, strongest on the crown.
    let crust = hcFbm(q * 2.1 + f32(i) * 5.3) + 0.24 * (1.0 - rim) - 0.10 * rim;
    let gold = smoothstep(0.40, 0.68, crust);
    let brown = smoothstep(0.60, 0.80, crust + 0.10 * hcNoise(q * 11.0));
    var skin = mix(vec3<f32>(0.930, 0.830, 0.690), vec3<f32>(0.760, 0.430, 0.165), gold * 0.85);
    skin = mix(skin, vec3<f32>(0.300, 0.110, 0.034), brown * 0.80);
    let hl = pow(clamp(dot(mn, normalize(key + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), mix(14.0, 34.0, gold));
    var m = skin * (vec3<f32>(1.0, 0.91, 0.78) * (0.22 + 0.95 * ml) + vec3<f32>(1.0, 0.42, 0.14) * (0.14 + 0.12 * env.x) * rim * rim);
    m += vec3<f32>(1.0, 0.80, 0.52) * hl * mix(0.10, 0.30, gold);
    m *= 1.0 - 0.35 * smoothstep(-0.10, 0.0, sd);
    col = mix(col, m, cov);
    solid = max(solid, cov);
  }

  // ── The mug: a red glazed ring with snow-white dashes, and the table under it.
  let inMug = smoothstep(mugR + pix, mugR - pix, r0);
  let lipW = 0.030 * mugR / 0.452;
  let k0 = (r0 - mugR - lipW) / lipW;
  let hub = mid + vec2<f32>(0.9205, -0.3907) * (mugR + lipW * 3.2);
  let hq = hcRot(p - hub, 0.4014);
  let loop1 = abs(length(hq * vec2<f32>(1.0, 0.86)) - 0.074) - 0.0170;
  let lipD = min(r0 - mugR - 2.0 * lipW, max(loop1, mugR + lipW - r0));
  // Table: dark boards, a lamp's pool of light, the mug's shadow.
  let board = floor(p.y * 4.3);
  let fy = fract(p.y * 4.3);
  let grain = hcFbm(vec2<f32>(p.x * 2.6 + board * 7.0, p.y * 52.0 + 2.5 * hcNoise(vec2<f32>(p.x * 3.1, board))));
  var table = mix(vec3<f32>(0.030, 0.0125, 0.0060), vec3<f32>(0.105, 0.046, 0.0190), grain);
  table *= 1.0 - 0.75 * smoothstep(0.020, 0.0, min(fy, 1.0 - fy));
  let pool = length((p - vec2<f32>(0.10 * aspect, 0.92)) / vec2<f32>(max(aspect, 0.6), 1.0));
  table *= 0.35 + 1.7 * exp(-pool * pool * 3.4) + 0.12 * env.x;
  let sh = p - mid - vec2<f32>(0.030, -0.040);
  let shH = hcRot(p - hub - vec2<f32>(0.022, -0.030), 0.4014);
  let shadowD = min(length(sh) - mugR - 2.0 * lipW, abs(length(shH * vec2<f32>(1.0, 0.86)) - 0.074) - 0.017);
  table *= 1.0 - 0.80 * smoothstep(0.055, -0.03, shadowD);
  // A peppermint cane on the boards.
  let ca = vec2<f32>(max(0.115 * aspect, 0.06), 0.30);
  let cq = hcRot(p - ca, -0.16);
  let hook = length(cq - vec2<f32>(0.052, 0.34)) - 0.052;
  let shaftD = abs(cq.x) + max(max(-cq.y, cq.y - 0.34), 0.0) * 1.0;
  let caneD = select(select(length(cq), shaftD, cq.y > 0.0), min(abs(hook), 9.0), cq.y > 0.34) - 0.0175;
  let endD = max(caneD, 0.0);
  let along = select(cq.y, 0.34 + atan2(cq.y - 0.34, 0.052 - cq.x) * 0.052, cq.y > 0.34);
  let ck = clamp(select(cq.x, hook, cq.y > 0.34) / 0.0175, -1.0, 1.0);
  table *= 1.0 - 0.55 * smoothstep(0.022, 0.0, endD);
  let stripe = smoothstep(0.42, 0.50, abs(fract(along * 17.0 + ck * 0.36) - 0.5) * 2.0);
  let cn = vec3<f32>(ck * 0.9, 0.25, sqrt(max(1.0 - ck * ck, 0.0)) + 0.05);
  var cane = mix(vec3<f32>(0.80, 0.72, 0.64), vec3<f32>(0.56, 0.020, 0.022), stripe) * (0.10 + 0.55 * max(dot(normalize(cn), normalize(vec3<f32>(-0.45, 0.45, 0.6))), 0.0));
  cane += vec3<f32>(1.0, 0.86, 0.66) * exp(-(ck + 0.42) * (ck + 0.42) * 46.0) * 0.26;
  table = mix(table, cane, smoothstep(pix, -pix, caneD));
  // Glaze.
  let onRing = r0 < mugR + 2.0 * lipW;
  let lk = clamp(select(loop1 / 0.017 + 1.0, k0, onRing), -1.0, 1.0);
  let gradH = normalize(hcRot(hq * vec2<f32>(1.0, 0.74), -0.4014) + vec2<f32>(1e-4, 0.0)) * select(-1.0, 1.0, length(hq * vec2<f32>(1.0, 0.86)) > 0.074);
  let gn = normalize(vec3<f32>(select(gradH, dirOut, onRing) * lk, sqrt(max(1.0 - lk * lk, 0.0)) + 0.08));
  let dashes = smoothstep(0.30, 0.22, abs(fract(atan2(d0.y, d0.x) / HC_TAU * 48.0) - 0.5)) * smoothstep(0.42, 0.30, abs(k0)) * select(0.0, 1.0, onRing);
  var glaze = mix(vec3<f32>(0.330, 0.0125, 0.0160), vec3<f32>(0.78, 0.70, 0.60), dashes);
  glaze *= vec3<f32>(1.0, 0.88, 0.74) * (0.13 + 0.95 * max(dot(gn, key), 0.0));
  glaze += vec3<f32>(1.0, 0.84, 0.62) * pow(max(dot(gn, normalize(key + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 60.0) * 0.85;
  glaze += vec3<f32>(1.0, 0.40, 0.12) * pow(max(dot(gn, normalize(vec3<f32>(0.7, -0.5, 0.6))), 0.0), 14.0) * 0.11;
  // The wall throws a shadow on the cocoa on the window side.
  col *= 1.0 - 0.55 * smoothstep(0.055, 0.0, mugR - r0) * (0.45 + 0.55 * clamp(dot(dirOut, key.xy) * 1.3, 0.0, 1.0));
  var scene = mix(table, glaze, smoothstep(pix, -pix, lipD));
  scene = mix(scene, col, inMug);

  // ── Steam: ribbons that rise off the cocoa, curl and thin out.
  let sq = vec2<f32>(p.x * 2.1, p.y * 1.05 - t * 0.085);
  let curl = vec2<f32>(hcFbm(sq * 1.5 + vec2<f32>(0.0, -t * 0.035)), hcFbm(sq * 1.5 + vec2<f32>(9.0, t * 0.025))) - 0.5;
  let wisp = hcFbm(sq * vec2<f32>(2.0, 0.85) + curl * 2.5);
  let thread = pow(clamp(1.0 - abs(wisp - 0.5) * 7.0, 0.0, 1.0), 2.2);
  let veil = smoothstep(0.42, 0.78, hcFbm(sq * 1.2 + curl * 1.4 + 40.0));
  let over = exp(-pow(abs(d0.x) / (mugR * 0.95), 4.0)) * smoothstep(0.02, 0.45, p.y);
  let mist = clamp((thread * 0.52 + veil * 0.30) * (0.30 + 0.70 * veil) * over * steam * 1.25 * (1.0 + 0.35 * env.y + 0.25 * env.x), 0.0, 0.62);
  scene = mix(scene, vec3<f32>(0.62, 0.52, 0.43) * (0.55 + 0.45 * p.y), mist);
  scene *= 1.0 - 0.35 * smoothstep(0.55, 1.15, length(d0 / vec2<f32>(max(aspect, 0.8), 1.0)) * 1.6);

  // ── Display.
  let hdr = clamp(scene, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = hcAces(hdr * 0.82);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Foam, marshmallows and mug are solid; dark cocoa and the table let a little through.
  let mugA = max(smoothstep(pix, -pix, lipD) * (1.0 - inMug), smoothstep(pix, -pix, caneD) * (1.0 - inMug));
  let alpha = clamp(max(max(mugA, solid * inMug), max(0.74 + 0.4 * lum, inMug * (0.84 + 0.16 * foam))) + 0.2 * mist, 0.0, 1.0);
  let depth = clamp(mix(mix(0.10, 0.62, smoothstep(pix, -pix, lipD)), 0.34 + 0.07 * foam + 0.06 * ringH + 0.26 * solid, inMug), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = f;
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(clock, HC_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      // How much cream is in the mug: 96 samples on a sunflower.
      var m = want;
      if (live) {
        m = 0.0;
        for (var i = 0; i < 96; i++) {
          let a = f32(i) * 2.39996;
          let at = mid + vec2<f32>(cos(a), sin(a)) * mugR * 0.96 * sqrt((f32(i) + 0.5) / 96.0);
          m += hcLoad(vec2<i32>(floor(at * dimsF.y)), dimsI).w / 96.0;
        }
      }
      stored = vec4<f32>(m, 0.0, 0.0, 0.0);
    } else if (coord.x < 3 + 2 * HC_BODIES) {
      let i = (coord.x - 3) / 2;
      var b = hcBodyRead(i, mugR, live);
      if (live) { b = hcBodyStep(i, mid, mugR, dt, dimsI, ptr, held); }
      if ((coord.x & 1) == 1) {
        let hi = floor(b.pos * 64.0) / 64.0;
        stored = vec4<f32>(hi.x, b.pos.x - hi.x, hi.y, b.pos.y - hi.y);
      } else {
        let hi = floor(b.turn * 64.0) / 64.0;
        stored = vec4<f32>(hi, b.turn - hi, b.spin, 0.0);
      }
    } else if (coord.x < 22 + 2 * HC_THREAD) {
      let s21 = select(vec4<f32>(0.0, -1.0, bands.x, 0.0), clamp(textureLoad(dataTextureC, vec2<i32>(21, 0), 0), vec4<f32>(0.0, -1.0, 0.0, 0.0), vec4<f32>(f32(HC_THREAD), 1.0, 2.0, 1.0)), live);
      let slot = i32(s21.x) % HC_THREAD;
      let letOut = down && live && dt > 0.0 && length(ptr - mid) < mugR * 0.93;
      let due = letOut && s21.y - dt <= 0.0;
      if (coord.x < 21) {
        // A float on a spring: a bass hit dunks it, a click's ring rocks it as it passes.
        let i = coord.x - 15;
        var bob = hcBob(i, live);
        let b = hcBodyRead(i, mugR, live);
        let hit = clamp(bands.x - s21.z * 1.15 - 0.08, 0.0, 1.0);
        var push = -hit * 62.0 * (0.65 + 0.35 * fract(f32(i) * 0.618));
        for (var k = 0u; k < min(n, HC_CLICKS); k++) {
          let rk = n - 1u - k;
          let age = t - u.ripples[rk].z;
          if (u.ripples[rk].z <= 0.0 || age < 0.0 || age > 2.4) { continue; }
          let x = length(b.pos + mid - genRippleUv(rk) * vec2<f32>(aspect, 1.0)) - age * 0.26;
          push += exp(-x * x * 420.0) * exp(-age * 0.9) * 46.0;
        }
        bob.y += (push - HC_FLOAT * HC_FLOAT * bob.x) * dt;
        bob.y *= exp(-dt * 1.9);
        bob.x += bob.y * dt;
        if (abs(bob.x) < 0.004 && abs(bob.y) < 0.04 && push == 0.0) { bob = vec2<f32>(0.0); }
        stored = vec4<f32>(clamp(bob, vec2<f32>(-1.0, -9.0), vec2<f32>(1.0, 9.0)), 0.0, 0.0);
      } else if (coord.x == 21) {
        let slow = s21.z + (bands.x - s21.z) * (1.0 - exp(-dt * 1.6));
        let wait = select(select(-1.0, s21.y - dt, letOut), 0.150, due);
        stored = vec4<f32>(select(f32(slot), f32((slot + 1) % HC_THREAD), due), wait, slow, select(max(s21.w - dt / 6.5, 0.0), 1.0, due));
      } else {
        let j = (coord.x - 22) / 2;
        var b = hcBead(j);
        if (!live) { b = Bead(vec2<f32>(0.0), 0.0, false); }
        if (due && j == slot) {
          // The spoon goes round as it lets the thread out.
          let a = f32(j) * HC_TAU * 3.0 / f32(HC_THREAD);
          b = Bead(ptr - mid + 0.030 * vec2<f32>(cos(a), sin(a)), 1.0, s21.y < -0.5);
        } else if (b.left > 0.0) {
          b.pos += clamp(hcSample((b.pos + mid) * dimsF.y, dimsI).xy, vec2<f32>(-2.4), vec2<f32>(2.4)) * dt * 0.55;   // it is heavier than the cocoa, and lags
          b.pos *= min(1.0, mugR * 0.96 / max(length(b.pos), 1e-4));
          b.left = max(b.left - dt / 6.5, 0.0);
        }
        if (b.left <= 0.0) {
          stored = vec4<f32>(0.0);
        } else if ((coord.x & 1) == 0) {
          let hi = floor(b.pos * 64.0) / 64.0;
          stored = vec4<f32>(hi.x, b.pos.x - hi.x, hi.y, b.pos.y - hi.y);
        } else {
          stored = vec4<f32>(b.left, select(0.0, 1.0, b.first), 0.0, 0.0);
        }
      }
    }
  }
  textureStore(dataTextureA, coord, stored);
}
