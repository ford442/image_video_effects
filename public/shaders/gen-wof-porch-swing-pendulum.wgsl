// ═══════════════════════════════════════════════════════════════════
//  WoF Porch Swing Pendulum
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: two chains on a true parallel suspension, so the bench stays level
//         while they swing; every ray of the porchlight and of the cyan
//         lasers is tested against the link it passes through, so the light
//         strobes through the chain as it moves; the lit links leave damped
//         motion trails that stay behind the cast; a shove that rings down
//         and sends a whip wave up both chains.
//         Second pass: links worn bright where they bear on each other; hooks
//         that glint as the swing goes through plumb; the bench back's slats
//         laid on the floor by the lamp, sliding further than the bench; a
//         ring that runs up the links to the hook and back after a shove
//  A packing: rgb = chain trails (raw, linear, pre-ACES, capped at 5),
//             a = 1; texel (0,0) = (pointer x, pointer y, hold, 1 + latch);
//             texel (1,0) = (swing phase, push angle, push speed, fract(time));
//             texel (2,0) holds light in rgb and 1 + play in alpha
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Swing Amount   how far the swing goes on its own
//    p2 Light Power    porchlight shafts and cyan lasers
//    p3 Trail Memory   strength and persistence of the motion trails
//    p4 Face Radius    face guard from _wof.wgsl, default 0 = off
//  Pointer: a sideways sweep pushes the swing; holding takes the bench and
//  pulls it towards the pointer, and letting go sets it free.
//  Click: a hard shove away from the click that decays over a few swings. A
//  softer flare of light comes at 0.7 of every 10 s segment.
//  Audio: bass sets the tempo, mids sweep the lasers, treble glints links.
//  Music also brings up the worn links, the hooks and the slat shadows. The
//  second-pass ideas are all zero in silence without a click.
//  Behind the cast: a bound depth map (near is high) or, without one, what
//  is brighter than the picture's average hides the shafts and the trails.
//  No picture bound: a stand-in front porch at night.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const TAU = 6.2831853;
const CYAN = vec3<f32>(0.05, 0.85, 1.0);
const MAGENTA = vec3<f32>(1.0, 0.08, 0.72);
const HIST_CAP = 5.0;
const STATE_TEXELS = 2;

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn gauss(x: f32, w: f32) -> f32 {
  let q = x / w;
  return exp(-q * q);
}

// Integer hash of a lattice cell; safe for negative cells.
fn hash21(p: vec2<f32>) -> f32 {
  let q = bitcast<vec2<u32>>(vec2<i32>(floor(p)));
  var h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
  h = (h ^ (h >> 15u)) * 2246822519u;
  h = (h ^ (h >> 13u)) * 3266489917u;
  return f32((h ^ (h >> 16u)) >> 8u) / 16777216.0;
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = p - i;
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn sdCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn sdBox(p: vec2<f32>, h: vec2<f32>) -> f32 {
  let q = abs(p) - h;
  return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0);
}

// Coverage of a signed distance, one pixel soft.
fn cover(d: f32, pxH: f32) -> f32 {
  return 1.0 - smoothstep(-0.5 * pxH, pxH, d);
}

fn sampleSrc(scr: vec2<f32>) -> vec3<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

// Is a picture bound? Mean luma of a 4 x 4 grid of taps (0 with no source).
fn sourceProbe() -> f32 {
  var s = 0.0;
  for (var i = 0; i < 16; i++) {
    s += luma(sampleSrc(vec2<f32>(0.14 + 0.24 * f32(i % 4), 0.14 + 0.24 * f32(i / 4))));
  }
  return s / 16.0;
}

// Exact feedback load. The state texels hold no light.
fn histAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < STATE_TEXELS) {
    return vec3<f32>(0.0);
  }
  return clamp(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(0.0), vec3<f32>(HIST_CAP));
}

// Two of the cast, unimpressed. p is aspect space, feet on y = ground.
fn castCover(p: vec2<f32>, cx: f32, ground: f32, t: f32, pxH: f32) -> f32 {
  var d = 9.0;
  for (var k = 0; k < 2; k++) {
    let q = p - vec2<f32>(cx + mix(-0.13, 0.15, f32(k)) + 0.004 * sin(t * 0.9 + f32(k) * 2.0), ground);
    d = min(d, length(q - vec2<f32>(0.0, -0.4)) - 0.042);
    d = min(d, sdCapsule(q, vec2<f32>(0.0, -0.31), vec2<f32>(0.0, -0.17), 0.052));
    d = min(d, sdCapsule(q, vec2<f32>(-0.022, -0.14), vec2<f32>(-0.03, 0.0), 0.022));
    d = min(d, sdCapsule(q, vec2<f32>(0.022, -0.14), vec2<f32>(0.03, 0.0), 0.022));
  }
  return cover(d, pxH);
}

// Last frame's light, spread a touch: centre plus four neighbours.
fn histBlur(c: vec2<i32>, dims: vec2<i32>, spread: f32) -> vec3<f32> {
  let n = histAt(c + vec2<i32>(1, 0), dims) + histAt(c - vec2<i32>(1, 0), dims)
        + histAt(c + vec2<i32>(0, 1), dims) + histAt(c - vec2<i32>(0, 1), dims);
  return histAt(c, dims) * (1.0 - spread) + n * 0.25 * spread;
}

// Seconds since the state texel was written, from the fraction of a second it
// keeps. Absolute time would not survive the half-float texture tiers. Just
// under one means the clock stood still and the store rounded up.
fn frameStep(t: f32, stored: f32) -> f32 {
  let d = fract(fract(t) - stored + 1.0);
  return select(min(d, 0.05), 0.0, d > 0.95);
}

// Loudness as a slew: quick to wake, a few seconds to settle, and back to
// exactly 0 in silence whatever the state format.
fn playEase(was: f32, loudest: f32) -> f32 {
  let loud = smoothstep(0.02, 0.35, loudest);
  return clamp(was + clamp(loud - was, -0.006, 0.05), 0.0, 1.0);
}

const CHAIN_L = 0.83;
const HALF_W = 0.31;
// One period is a link seen flat and a link seen edge on.
const LINK = 0.054;
const WARM = vec3<f32>(1.0, 0.58, 0.22);
const BEAMS = 5;

// Offset from the middle of the nearest flat link (x) and edge-on link (y).
fn linkPhase(s: f32) -> vec2<f32> {
  return (fract(vec2<f32>(s / LINK, s / LINK + 0.5)) - 0.5) * LINK;
}

// Slip is how far the links have ridden over the hook at this angle.
// Chain at chain space (across, along): x coverage, y roundness, z openness.
fn chainAt(c: f32, s: f32, slip: f32, pxH: f32) -> vec3<f32> {
  if (abs(c) > 0.03 || s < 0.0 || s > CHAIN_L) {
    return vec3<f32>(0.0);
  }
  let f = linkPhase(s + slip);
  let ringD = abs(length(vec2<f32>(c, max(abs(f.x) - 0.0095, 0.0))) - 0.0082) - 0.0024;
  let edgeD = length(vec2<f32>(c, max(abs(f.y) - 0.0145, 0.0))) - 0.0031;
  let d = min(ringD, edgeD);
  return vec3<f32>(cover(d, pxH), clamp(-d / 0.0026, 0.0, 1.0), step(edgeD, ringD));
}

// Light let through at distance s along a chain: the flat links are open,
// the edge-on ones are not, and each ring adds a thin bar.
fn linkGate(s: f32) -> f32 {
  let f = abs(linkPhase(s));
  let shut = 1.0 - smoothstep(0.009, 0.014, f.y);
  let bar = 1.0 - smoothstep(0.001, 0.003, abs(f.x - 0.0175));
  return 1.0 - 0.92 * max(shut, 0.5 * bar);
}

fn cross2(a: vec2<f32>, b: vec2<f32>) -> f32 {
  return a.x * b.y - a.y * b.x;
}

// Transmission from o to p past a chain hung at piv along dir.
fn pastChain(o: vec2<f32>, p: vec2<f32>, piv: vec2<f32>, dir: vec2<f32>, slip: f32) -> f32 {
  let v = p - o;
  let den = cross2(v, dir);
  if (abs(den) < 1e-4) {
    return 1.0;
  }
  let hit = cross2(piv - o, dir) / den;
  let s = dot(o + v * hit - piv, dir);
  // Soft at the chain itself, so shafts begin without a hard step.
  let on = smoothstep(1.0, 0.985, hit) * step(0.0, hit) * smoothstep(-0.01, 0.01, s) * smoothstep(CHAIN_L + 0.01, CHAIN_L - 0.01, s);
  return mix(1.0, linkGate(s + slip), on);
}

fn shove(age: f32) -> f32 {
  if (age < 0.0 || age > 7.0) {
    return 0.0;
  }
  return 0.44 * sin(2.5 * age) * exp(-0.62 * age) * smoothstep(7.0, 5.0, age);
}

// The ring a shove sends up the chain, `age` seconds on. It leaves the bench,
// turns at the hook and at the bench, and loses a third at every turn.
// x = where it is along the chain, y = its strength, z = +1 on the way up.
fn ringAt(age: f32) -> vec3<f32> {
  if (age < 0.0 || age > 2.6) {
    return vec3<f32>(0.0);
  }
  let run = age * 2.5 / CHAIN_L;
  let turns = floor(run);
  let rising = (turns * 0.5 - floor(turns * 0.5)) < 0.25;
  let part = run - turns;
  return vec3<f32>(CHAIN_L * select(part, 1.0 - part, rising), pow(0.66, turns) * smoothstep(2.6, 1.9, age), select(-1.0, 1.0, rising));
}

// The lamp's shadow of the bench back on the floor. x = shadow, y = how far
// inside the lit patch round it this point is.
fn slatShadow(p: vec2<f32>, lampX: f32, seatX: f32) -> vec2<f32> {
  let dy = p.y - 0.848;
  if (dy < 0.0) {
    return vec2<f32>(0.0);
  }
  // The floor row says how high on the bench its light passed. The shadow is
  // the bench magnified from the lamp, so it moves further than the bench.
  let up = dy * 1.08;
  let x = (p.x - lampX) / (1.2 + 1.3 * dy) + lampX - seatX;
  let soft = 0.0022 + 0.03 * up;
  let slatX = abs((fract(x / 0.062) - 0.5) * 0.062) - 0.011;
  let inBack = smoothstep(soft, -soft, abs(x) - HALF_W + 0.03) * smoothstep(0.134 + soft, 0.134 - soft, up);
  let slat = smoothstep(soft, -soft, slatX);
  let rail = smoothstep(soft, -soft, abs(up - 0.125) - 0.01);
  let seat = smoothstep(soft + 0.004, -soft, abs(up - 0.008) - 0.012) * smoothstep(soft, -soft, abs(x) - HALF_W - 0.03);
  let patch0 = exp(-pow(max(abs(x) - HALF_W, 0.0) / 0.12, 2.0)) * smoothstep(0.17, 0.12, up) * smoothstep(0.0, 0.012, dy);
  return vec2<f32>(max(max(slat, rail) * inBack, seat) * smoothstep(0.0, 0.01, dy), patch0);
}

// Front porch at night. a = 1 where one of the cast stands.
fn porch(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec4<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  // Clapboard wall.
  let lap = fract(scr.y / 0.036);
  var col = vec3<f32>(0.05, 0.047, 0.066) * (0.72 + 0.3 * smoothstep(0.0, 0.14, lap) - 0.12 * lap);
  // Lit window and a door.
  let wq = p - vec2<f32>(cx + 0.42, 0.42);
  let pane = cover(sdBox(wq, vec2<f32>(0.11, 0.14)), pxH);
  let bars = max(gauss(wq.x, 0.004), gauss(wq.y, 0.004));
  col = mix(col, vec3<f32>(0.5, 0.29, 0.1) * (0.75 + 0.35 * vnoise(p * 7.0)) * (1.0 - 0.8 * bars), pane);
  col = mix(col, vec3<f32>(0.075, 0.02, 0.026), cover(sdBox(p - vec2<f32>(cx - 0.4, 0.52), vec2<f32>(0.115, 0.28)), pxH));
  // Ceiling boards and floor.
  let ceil = 1.0 - smoothstep(0.075 - pxH, 0.075 + pxH, scr.y);
  col = mix(col, vec3<f32>(0.03, 0.045, 0.055) * (0.8 + 0.3 * step(0.1, fract((p.x - cx) / (0.13 - scr.y) * 0.6))), ceil);
  let floorM = smoothstep(0.8 - pxH, 0.8 + pxH, scr.y);
  let plank = smoothstep(0.0, 0.08, fract((p.x - cx) / (scr.y - 0.42) * 3.2));
  col = mix(col, vec3<f32>(0.05, 0.036, 0.034) * (0.45 + 0.55 * plank) * (0.8 + 0.4 * vnoise(p * vec2<f32>(20.0, 90.0))), floorM);
  let who = castCover(p, cx, 0.88, t, pxH);
  return vec4<f32>(mix(col, vec3<f32>(0.01, 0.01, 0.018), who), who);
}

fn depthAt(scr: vec2<f32>) -> f32 {
  return textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
}

// Who stands in front of the swing's light, 0..1, with a picture bound.
fn subjectMask(uv: vec2<f32>) -> f32 {
  var lo = 1.0;
  var hi = 0.0;
  var mean = 0.0;
  for (var i = 0; i < 20; i++) {
    let g = vec2<f32>(0.1 + 0.2 * f32(i % 5), 0.14 + 0.24 * f32(i / 5));
    let z = depthAt(g);
    lo = min(lo, z);
    hi = max(hi, z);
    mean += luma(sampleSrc(g)) / 20.0;
  }
  // Broad luma, so texture inside a figure does not punch holes.
  var broad = 0.0;
  for (var i = 0; i < 9; i++) {
    let o = vec2<f32>(f32(i % 3) - 1.0, f32(i / 3) - 1.0) * 0.012;
    broad += luma(sampleSrc(uv + o)) / 9.0;
  }
  let byLuma = 0.75 * smoothstep(mean + 0.02, mean + 0.2, broad);
  let byDepth = smoothstep(0.45, 0.6, (depthAt(uv) - lo) / max(hi - lo, 1e-3));
  return mix(byLuma, byDepth, smoothstep(0.12, 0.3, hi - lo));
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
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);

  // ── State texel (0,0): eased pointer, hold ease, 1 + picture latch. The
  // latch rides out black frames in a clip so the stand-in never flashes in.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.99 && st.w < 2.01;
  let latch = select(0.0, st.w - 1.0, inited);
  let seen = select(max(latch - 0.011, 0.0), 1.0, sourceProbe() > 0.006);
  let hasSource = seen > 0.005;

  // scr is screen uv, y = 0 at the top. Storage row 0 is the top with a
  // picture bound and the bottom in the generator stage. The helpers return
  // the generator's storage uv, so one genFlipY brings them to scr.
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * asp;
  let down = u.zoom_config.w > 0.5;
  let ptrRaw = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrUv = mix(select(ptrRaw, st.xy, inited), ptrRaw, 0.16);
  let ptr = ptrUv * asp;
  let hold = mix(select(0.0, clamp(st.z, 0.0, 1.0), inited), select(0.0, 1.0, down), 0.1);
  let clicks = min(u32(u.config.y), 50u);
  let st1 = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(1, 0), 0), inited);

  let amount = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let memory = clamp(u.zoom_params.z, 0.0, 1.0);

  // ── Pendulum, kept in A: a free swing whose phase the bass hurries, plus a
  // damped push from the pointer. The click shove is a closed form on top.
  let dt = select(0.0, frameStep(t, st1.w), inited);
  let phase = (st1.x + dt * (1.75 + 1.9 * bass)) % TAU;
  let free = mix(0.0, 0.3, amount) * sin(phase);
  let sweep = clamp((ptrRaw.x - select(ptrRaw.x, st.x, inited)) * aspect, -0.5, 0.5);
  let cx = 0.5 * aspect;
  let grab = clamp((ptr.x - cx) / CHAIN_L, -0.6, 0.6);
  let force = sweep * 16.0 + hold * 26.0 * (grab - free - st1.y);
  let vel = clamp(st1.z + dt * (force - 6.2 * st1.y - (1.1 + 5.0 * hold) * st1.z), -4.0, 4.0);
  let pushed = clamp(st1.y + dt * vel, -0.7, 0.7);
  let state1 = vec4<f32>(phase, pushed, vel, fract(t));
  let was2 = select(1.0, textureLoad(dataTextureC, vec2<i32>(2, 0), 0).a, inited);
  let play = playEase(clamp(was2 - 1.0, 0.0, 1.0), max(bass, max(mids, treble)));

  var kick = 0.0;
  var whip = 0.0;
  for (var k = 0u; k < min(clicks, 4u); k++) {
    let rp = u.ripples[clicks - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0) {
      continue;
    }
    let away = select(-1.0, 1.0, rp.x < 0.5);
    kick += away * shove(age);
    // The jolt runs up the chain from the bench as a travelling kink.
    whip += away * exp(-1.6 * age) * smoothstep(0.0, 0.05, age) * smoothstep(4.0, 3.0, age);
  }
  let angle = clamp(free + pushed + kick, -0.85, 0.85);
  let dir = vec2<f32>(sin(angle), cos(angle));
  let slip = angle * 0.09;
  let drop = clamp(max(dropFromClicks(t, 0.03, 1.1), 0.55 * segmentDrop(segmentPhase(t, SEGMENT_10S, 0.0), 0.7, SEGMENT_10S, 0.2, 1.4)), 0.0, 1.0);

  let pivL = vec2<f32>(cx - HALF_W, -0.01);
  let pivR = vec2<f32>(cx + HALF_W, -0.01);

  // ── Picture, and who is in front.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var who = 0.0;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    who = subjectMask(suv);
  } else {
    let s = porch(scr, aspect, t, pxH);
    src = vec4<f32>(s.rgb, 1.0);
    who = s.a;
  }
  let behind = 1.0 - 0.94 * who;

  // ── Porchlight: a lamp on the left whose rays pass both chains.
  let lamp = vec2<f32>(0.045 * aspect, 0.24);
  let lr = p - lamp;
  let ld = length(lr);
  let warmT = pastChain(lamp, p, pivL, dir, slip) * pastChain(lamp, p, pivR, dir, slip);
  let dust = 0.65 + 0.6 * vnoise(p * vec2<f32>(5.0, 8.0) + vec2<f32>(t * 0.12, -t * 0.08));
  let gain = power * (1.0 + 0.9 * drop);
  // Past the first chain the shafts matter; before it only a soft pool.
  let shafts = warmT * exp(-1.15 * ld) * dust * 0.5 * smoothstep(0.02, 0.3, ld);
  let bulb = gauss(ld, 0.016) * 2.2 + 0.35 * exp(-ld / 0.045);

  // ── Cyan lasers from the right, chopped by the same links.
  let gun = vec2<f32>(aspect + 0.02, 0.34);
  let gr = p - gun;
  var beam = 0.0;
  for (var i = 0; i < BEAMS; i++) {
    let a = TAU * 0.5 - 0.02 + (f32(i) - 2.0) * 0.155 + 0.07 * sin(t * 0.5 + f32(i) * 1.3) + 0.09 * mids * sin(f32(i) * 2.1 + 1.0);
    let bd = vec2<f32>(cos(a), sin(a));
    let along = dot(gr, bd);
    let side = cross2(gr, bd);
    beam += (gauss(side, 0.0019) + 0.13 * exp(-abs(side) / 0.01)) * exp(-0.28 * max(along, 0.0)) * smoothstep(0.0, 0.02, along);
  }
  let coldT = pastChain(gun, p, pivR, dir, slip) * pastChain(gun, p, pivL, dir, slip);
  let laser = beam * coldT * (0.75 + 0.35 * dust);

  // ── The chains.
  var chain = vec3<f32>(0.0);
  var linkId = 0.0;
  var linkC = 0.0;
  var linkS = 0.0;
  for (var j = 0; j < 2; j++) {
    let piv = select(pivL, pivR, j == 1);
    let r = p - piv;
    let s = dot(r, dir);
    let up = (CHAIN_L - s) / CHAIN_L;
    let kink = 0.011 * whip * sin(s * 17.0 + t * 11.0) * smoothstep(0.0, 0.12, up) * smoothstep(1.0, 0.8, up);
    let c = chainAt(cross2(r, dir) + kink, s, slip, pxH);
    if (c.x > chain.x) {
      chain = c;
      linkId = floor((s + slip) / LINK * 2.0) + 40.0 * f32(j);
      linkC = cross2(r, dir) + kink;
      linkS = s;
    }
  }
  let glintR = hash21(vec2<f32>(linkId, 7.0));
  let glint = smoothstep(0.35, 1.0, glintR) * (0.5 + 0.5 * sin(t * (2.0 + 4.0 * glintR) + glintR * 50.0)) * treble;
  let steel = vec3<f32>(0.1, 0.105, 0.12) * (0.3 + 0.9 * chain.y);
  let warmHit = WARM * exp(-0.9 * ld) * 0.95;
  let coldHit = CYAN * (0.16 + min(beam, 1.5) * 1.6);
  let chainLit = (warmHit + coldHit) * chain.x * (0.2 + 0.8 * chain.y * chain.y) * gain + vec3<f32>(0.9, 0.95, 1.0) * chain.x * glint * power * 1.2;


  // ── Second pass 1, worn links: bright metal where one link bears on the
  // next. Each point has its own angle, so the shine walks along the chain as
  // it swings. The top links carry most and are worn most.
  var newLight = vec3<f32>(0.0);
  // Links that hang in front of the cast or the head area get none of it.
  let heads = behind * faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.37), vec2<f32>(0.24 / aspect, 0.17), 0.05));
  if (play > 0.0 && chain.x > 0.0) {
    let f = abs(linkPhase(linkS + slip));
    let fine = max(0.0036, 0.8 * pxH);
    let worn = gauss(f.x - 0.0172, fine) * gauss(linkC, max(0.0052, pxH)) + 0.5 * gauss(f.y - 0.0145, fine) * gauss(linkC, max(0.0036, pxH));
    let shine = pow(0.5 + 0.5 * cos(angle * 24.0 - linkS * 15.0 + 1.6 * hash21(vec2<f32>(linkId, 23.0))), 5.0);
    let load = mix(1.0, 0.6, linkS / CHAIN_L);
    newLight += (WARM * exp(-0.6 * ld) + vec3<f32>(0.42, 0.55, 0.62)) * worn * (0.3 + 2.4 * shine) * load * chain.x * play * gain * heads * 1.5;
  }

  // ── Second pass 4, ringing links: a shove rings the chain. Whole links
  // flash as the ring goes by, up to the hook and back down, weaker at each
  // turn, with a little glow round them. Dark in front of the cast, and off
  // the head area.
  var hookHit = 0.0;
  var swingV = mix(0.0, 0.3, amount) * 1.75 * cos(phase) + vel;
  for (var j = 0u; j < min(clicks, 4u); j++) {
    let rp = u.ripples[clicks - 1u - j];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 7.0) {
      continue;
    }
    swingV += select(-1.0, 1.0, rp.x < 0.5) * 1.1 * cos(2.5 * age) * exp(-0.62 * age);
    let turnAt = CHAIN_L / 2.5;
    let since = age - turnAt * (1.0 + 2.0 * max(floor((age / turnAt - 1.0) * 0.5), 0.0));
    hookHit = max(hookHit, step(0.0, since) * exp(-7.0 * since) * exp(-1.1 * age) * 1.4 * smoothstep(2.6, 1.9, age));
    let ring = ringAt(age);
    if (ring.y <= 0.0) {
      continue;
    }
    for (var i = 0; i < 2; i++) {
      let r = p - select(pivL, pivR, i == 1);
      let s = dot(r, dir);
      let off = abs(cross2(r, dir));
      if (off > 0.07 || s < 0.0 || s > CHAIN_L) {
        continue;
      }
      let mid = (floor((s + slip) / LINK * 2.0) + 0.5) * LINK * 0.5 - slip;
      let behindIt = (mid - ring.x) * ring.z;
      let flash = gauss(behindIt, 0.034) + 0.4 * exp(-max(behindIt, 0.0) / 0.1) * step(0.0, behindIt);
      let glow = gauss(s - ring.x, 0.045) * exp(-off / 0.011) * smoothstep(0.07, 0.03, off);
      newLight += (vec3<f32>(1.0, 0.92, 0.7) * flash * chain.x * 4.0 + vec3<f32>(1.0, 0.72, 0.36) * glow * 0.9) * ring.y * power * heads;
    }
  }

  // ── Second pass 2, hook glint: steel eyes at the ceiling, seen by their lit
  // rim, that flare as the swing goes through plumb and the chain pulls most.
  let haul = gauss(angle, 0.085) * smoothstep(0.08, 0.5, abs(swingV));
  let hookOn = play + hookHit;
  if (hookOn > 0.0 && scr.y < 0.16) {
    for (var j = 0; j < 2; j++) {
      let at = vec2<f32>(select(pivL.x, pivR.x, j == 1), 0.017);
      let e = p - at;
      let l = length(e);
      let eye = cover(min(abs(l - 0.0125) - 0.0026, sdBox(e + vec2<f32>(0.0, 0.017), vec2<f32>(0.019, 0.0035))), pxH);
      let side = 0.5 + 0.5 * dot(e / max(l, 1e-4), normalize(select(gun, lamp, j == 0) - at));
      let tint = mix(CYAN, WARM, select(0.35, 0.85, j == 0));
      let flare = (play * haul * (0.8 + 0.5 * treble) + hookHit) * power;
      let fine = max(0.0014, 0.7 * pxH);
      let arms = exp(-abs(e.x) / 0.045 - abs(e.y) / fine) + exp(-abs(e.y) / 0.03 - abs(e.x) / fine);
      newLight += tint * eye * (0.25 + 1.3 * side * side) * min(hookOn, 1.0) * power
        + mix(tint, vec3<f32>(1.0), 0.6) * (arms * 1.2 + 0.9 * gauss(l, 0.008)) * flare
        + tint * exp(-length(e * vec2<f32>(1.0, 1.7)) / 0.045) * flare * 0.32;
    }
  }

  // ── Second pass 3, slat shadows on the floor, never on the cast.
  var slat = vec2<f32>(0.0);
  if (play > 0.0) {
    slat = slatShadow(p, lamp.x, 0.5 * (pivL.x + pivR.x) + dir.x * CHAIN_L) * play * (1.0 - who) * smoothstep(0.0, 0.3, power);
  }

  // ── Bench, always level: it hangs from both chains and only translates.
  let seat = 0.5 * (pivL + pivR) + dir * CHAIN_L;
  let bq = p - seat;
  let seatD = sdBox(bq - vec2<f32>(0.0, 0.014), vec2<f32>(HALF_W + 0.03, 0.013)) - 0.003;
  let railD = sdBox(bq + vec2<f32>(0.0, 0.125), vec2<f32>(HALF_W - 0.02, 0.008)) - 0.003;
  let slatX = (fract(bq.x / 0.062) - 0.5) * 0.062;
  let slatD = max(sdBox(vec2<f32>(slatX, bq.y + 0.06), vec2<f32>(0.011, 0.062)), abs(bq.x) - HALF_W + 0.03);
  let benchD = min(seatD, min(railD, slatD));
  let bench = cover(benchD, pxH);
  let rim = smoothstep(-0.005, 0.0, benchD) * bench;
  let grainW = 0.7 + 0.5 * vnoise(vec2<f32>(bq.x * 24.0, bq.y * 240.0));
  let wood = vec3<f32>(0.075, 0.05, 0.036) * grainW + WARM * rim * 0.14 * gain * exp(-0.9 * ld);

  // ── Trails: lit links are written to A and fade there.
  var past = vec3<f32>(0.0);
  if (inited) {
    past = histBlur(coord, dimsI, 0.1);
  }
  let feed = (chainLit * 0.36 + (WARM + CYAN) * rim * 0.02 * gain) * smoothstep(0.0, 0.02, memory);
  var kept = min(past * mix(0.86, 0.978, memory) + feed, vec3<f32>(HIST_CAP));
  if (chain.x > 0.0 && play + hookHit > 0.0) {
    kept = min(kept + newLight * 0.1 * chain.x * smoothstep(0.0, 0.02, memory), vec3<f32>(HIST_CAP));
  }
  var stored = vec4<f32>(kept, 1.0);

  // ── Light. Shafts, lasers and trails pass behind the cast; the swing
  // itself hangs in front.
  let surface = 0.6 + 0.7 * smoothstep(0.02, 0.5, luma(src.rgb));
  let solid = max(chain.x, bench);
  var rear = (WARM * shafts * 1.05 + CYAN * laser * 1.5) * gain * surface + kept * mix(0.4, 1.35, memory);
  if (slat.y > 0.0) {
    // The lamp's patch on the floor, cut by the slats.
    rear = rear * (1.0 - 0.7 * slat.x) + WARM * 0.2 * gain * exp(-0.35 * ld) * slat.y * (1.0 - min(slat.x / max(play, 1e-3), 1.0));
  }
  let emissive = clamp(newLight + rear * behind * (1.0 - 0.8 * solid) + WARM * bulb * power * behind + chainLit * 1.5 + CYAN * beam * bench * gain * 0.35, vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive);
  var base = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  if (slat.x > 0.0) {
    base *= 1.0 - 0.6 * slat.x;
  }
  base = mix(base, wood, bench);
  base = mix(base, steel, chain.x);
  let lit = base + light * (vec3<f32>(1.0) - base);

  // ── Face guard, default off: inside the ellipse the source is untouched.
  let faceR = clamp(u.zoom_params.w, 0.0, 1.0) * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let shown = max(luma(light), solid) * guard;
  let outCol = faceGuardApply(src, vec4<f32>(lit, clamp(max(src.a, max(luma(light), solid)), 0.0, 1.0)), guard);
  textureStore(writeTexture, coord, outCol);

  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depthIn, 0.85, shown), 0.0, 1.0), 0.0, 0.0, 0.0));

  if (coord.y == 0 && coord.x == 0) {
    stored = vec4<f32>(ptrUv, hold, 1.0 + seen);
  } else if (coord.y == 0 && coord.x == 1) {
    stored = state1;
  } else if (coord.y == 0 && coord.x == 2) {
    stored.a = 1.0 + play;
  }
  textureStore(dataTextureA, coord, stored);
}
