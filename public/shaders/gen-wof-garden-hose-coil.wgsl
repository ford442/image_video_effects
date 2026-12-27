// ═══════════════════════════════════════════════════════════════════
//  WoF Garden Hose Coil
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: the hose is one continuous light guide, so cyan and magenta pulses
//         keep their place along its real arc length, round every turn and
//         out along the loose end; rubber ribs that light up as a pulse goes
//         under them; light lost only where the hose bends, opening on the
//         grass as cusp caustics that A keeps; a click that sends a swelling
//         pressure pulse through the coil and pops at the nozzle.
//         Second pass: water beads on the outer ribs that magnify the pulse
//         under them and are thrown off by the pressure pulse; a glint down
//         the brass that opens in a star with the pop; a kink where the held
//         end is folded back, with the light piled up behind it; a wet trail
//         on the grass behind the dragged nozzle
//  A packing: rgb = caustic light (raw, linear, pre-ACES, capped at 5),
//             a = 1 + wetness of the grass (exactly 1 when dry);
//             texel (0,0) = (tip x, tip y, hold, 1 + latch); texel (1,0) =
//             (pulse phase in cycles, eased treble, play 0..1, fract(time))
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Laser Power     light launched into the hose
//    p2 Ridge Sparkle   how strongly the ribs catch it
//    p3 Caustic Memory  strength and persistence of the leaks on the lawn
//    p4 Face Radius     face guard from _wof.wgsl, default 0 = off
//  Pointer: drags the loose end about; holding is a thumb over the nozzle,
//  which narrows and brightens the jet of light. Dragging while held wets the
//  grass, and folding the end back over the coil kinks the hose.
//  Click: a pressure pulse races round the coil and bursts from the nozzle.
//  A softer one starts by itself at 0.3 of every 10 s segment.
//  Audio: bass drives the speed of the pulses, treble sparkles the ribs,
//  mids open the leaks. Music also brings up the beads.
//  The second-pass ideas are all zero in silence with nothing held or clicked.
//  No picture bound: a stand-in back lawn at dusk.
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

// Moving net of light, like the floor of a pool.
fn causticNet(p: vec2<f32>, t: f32) -> f32 {
  let w = vec2<f32>(vnoise(p * 9.0 + vec2<f32>(t * 0.31, 3.0)), vnoise(p * 9.0 + vec2<f32>(7.0, -t * 0.27))) - 0.5;
  let a = 1.0 - abs(2.0 * vnoise(p * 21.0 + w * 3.4 + vec2<f32>(0.0, t * 0.4)) - 1.0);
  let b = 1.0 - abs(2.0 * vnoise(p * 34.0 - w * 4.2 + vec2<f32>(t * 0.33, 5.0)) - 1.0);
  return pow(a, 7.0) + 0.7 * pow(b, 9.0);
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

// The coil lives in a ground plane seen at a slant: plane = (p - c) / (1, SQ).
const SQ = 0.7;
const HOSE_R = 0.0148;
const R0 = 0.075;
const PITCH = 0.036;
// Turns end up and to the left, so the loose end leaves to the upper right.
const TH_END = 29.216;
const BENDS = 6;
const BEND_OFF = 1.8;
const SEGS = 18;
const PRESSURE = 3.4;

// Position (arc length) and strength of each pressure pulse in the hose.
var<private> front: array<vec2<f32>, 5>;

// How far the hose is pushed off a perfect spiral. The six lobes are the bends.
fn wobble(ph: f32) -> f32 {
  return 0.0045 * cos(6.0 * ph - BEND_OFF) + 0.005 * sin(2.0 * ph);
}

fn coilRadius(th: f32) -> f32 {
  return R0 + PITCH * th / TAU + wobble(th);
}

fn coilLen(th: f32) -> f32 {
  return R0 * th + PITCH * th * th / (2.0 * TAU);
}

fn bulge(s: f32) -> f32 {
  var b = 0.0;
  for (var i = 0; i < 5; i++) {
    b += front[i].y * gauss(s - front[i].x, 0.085);
  }
  return min(b, 1.2);
}

// Laser pulses at arc length s. Whole cycles of `ph` keep them seamless.
fn pulses(s: f32, ph: f32) -> vec2<f32> {
  let c = 0.5 + 0.5 * cos(TAU * (s * 2.3 - ph));
  let m = 0.5 + 0.5 * cos(TAU * (s * 1.7 - ph + 0.4));
  return vec2<f32>(pow(c, 5.0), pow(m, 5.0)) * exp(-0.11 * s) + vec2<f32>(0.035);
}

fn lightOf(k: vec2<f32>) -> vec3<f32> {
  return CYAN * k.x + MAGENTA * k.y;
}

// Nearest hose at a pixel: signed offset, arc length, radius, distance.
struct Hose {
  off: f32,
  s: f32,
  r: f32,
  d: f32,
};

fn coilAt(rho: f32, ph: f32) -> Hose {
  var best = Hose(0.0, 0.0, HOSE_R, 9.0);
  let n0 = round((rho - wobble(ph) - R0) / PITCH - ph / TAU);
  for (var j = -1; j <= 1; j++) {
    let th = ph + TAU * (n0 + f32(j));
    if (th < 0.0 || th > TH_END) {
      continue;
    }
    let s = coilLen(th);
    let off = rho - coilRadius(th);
    let r = HOSE_R * (1.0 + 0.42 * bulge(s));
    let d = abs(off) - r;
    if (d < best.d) {
      best = Hose(off, s, r, d);
    }
  }
  return best;
}

// How much water is left on the hose at arc length s: a pressure pulse
// throws it off as it passes, and it gathers again behind the pulse.
fn beaded(s: f32) -> f32 {
  var left = 1.0;
  for (var i = 0; i < 5; i++) {
    let since = (front[i].x - s) / PRESSURE;
    left *= 1.0 - min(front[i].y, 1.0) * smoothstep(-0.03, 0.01, since) * (1.0 - smoothstep(0.7, 2.3, since));
  }
  return left;
}

const RIB = 0.0125;

// Water on the rib crests. x = lens light, y = sky pin, z = coverage of the
// nearest bead, w = arc length seen through it, upside down.
fn ribBeads(h: Hose, grow: f32, pxH: f32) -> vec4<f32> {
  var best = vec4<f32>(0.0);
  let n = round(h.s / RIB + 0.18 * clamp(h.off / h.r, -1.0, 1.0));
  for (var j = -1; j <= 1; j++) {
    let id = n + f32(j);
    let hh = hash21(vec2<f32>(id, 61.0));
    if (hh > 0.46) {
      continue;
    }
    // They sit on the upper and outer side of the hose.
    let v0 = mix(-0.35, 0.72, hash21(vec2<f32>(id, 77.0)));
    let s0 = (id - 0.18 * v0) * RIB;
    let r = max(RIB * (0.34 + 0.62 * hash21(vec2<f32>(id, 93.0))), 1.1 * pxH) * grow * beaded(s0);
    if (r < 0.4 * pxH) {
      continue;
    }
    let d = vec2<f32>(h.s - s0, h.off - v0 * h.r) / r;
    let e = length(d);
    let on = 1.0 - smoothstep(1.0 - pxH / r, 1.0 + 0.6 * pxH / r, e);
    if (on > best.z) {
      let pin = d - vec2<f32>(0.0, 0.4);
      best = vec4<f32>((0.35 + 0.9 * smoothstep(0.95, 0.2, e)) * on, exp(-dot(pin, pin) * 14.0) * on, on, s0 - d.x * RIB * 5.0);
    }
  }
  return best;
}

// Drops in the air beside the hose just after a pulse has thrown them.
fn thrown(h: Hose, pxH: f32) -> f32 {
  let out = abs(h.off) - h.r;
  if (out < 0.0 || out > 0.075) {
    return 0.0;
  }
  let id = round(h.s / RIB);
  let a = hash21(vec2<f32>(id, 141.0));
  var sum = 0.0;
  for (var i = 0; i < 5; i++) {
    let since = (front[i].x - h.s) / PRESSURE - 0.05 * a;
    if (front[i].y <= 0.0 || since < 0.0 || since > 0.4) {
      continue;
    }
    let c = hash21(vec2<f32>(id, 163.0));
    let fly = (0.012 + 0.062 * c) * (1.0 - exp(-7.0 * since));
    let r = max(0.0013 + 0.0014 * a, 0.7 * pxH);
    let q = vec2<f32>(h.s - (id + 0.6 * a - 0.3) * RIB, out - fly);
    sum += front[i].y * step(a, 0.55) * exp(-dot(q, q) / (r * r)) * smoothstep(0.4, 0.15, since);
  }
  return sum;
}

fn lawn(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  var col = mix(vec3<f32>(0.012, 0.018, 0.06), vec3<f32>(0.12, 0.05, 0.1), smoothstep(0.0, 0.45, scr.y));
  // Garage wall with a spigot, and a hedge.
  let hedge = 0.35 + 0.025 * vnoise(vec2<f32>(p.x * 16.0, 2.0)) + 0.01 * vnoise(vec2<f32>(p.x * 70.0, 8.0));
  col = mix(col, vec3<f32>(0.01, 0.024, 0.02), smoothstep(hedge - pxH, hedge + pxH, scr.y));
  let wall = cover(sdBox(p - vec2<f32>(0.1 * aspect, 0.3), vec2<f32>(0.17 * aspect, 0.17)), pxH);
  let board = 0.8 + 0.2 * smoothstep(0.0, 0.12, fract(scr.y / 0.028));
  col = mix(col, vec3<f32>(0.05, 0.044, 0.06) * board, wall);
  col = mix(col, vec3<f32>(0.55, 0.3, 0.09), cover(sdBox(p - vec2<f32>(0.12 * aspect, 0.27), vec2<f32>(0.045, 0.04)), pxH));
  let grass = smoothstep(0.47 - pxH, 0.47 + pxH, scr.y);
  let far = clamp((scr.y - 0.47) / 0.53, 0.0, 1.0);
  let blades = vnoise(vec2<f32>(p.x * mix(260.0, 110.0, far), scr.y * mix(110.0, 34.0, far)));
  let mown = 0.85 + 0.25 * smoothstep(-0.1, 0.1, sin((p.x - 0.5 * aspect) / (0.12 + far) * 9.0));
  col = mix(col, vec3<f32>(0.014, 0.055, 0.026) * (0.35 + 1.1 * blades) * mown, grass);
  return mix(col, vec3<f32>(0.009, 0.009, 0.016), castCover(p, 0.5 * aspect, 0.62, t, pxH));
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

  let power = clamp(u.zoom_params.x, 0.0, 1.0);
  let sparkle = clamp(u.zoom_params.y, 0.0, 1.0);
  let memory = clamp(u.zoom_params.z, 0.0, 1.0);

  // ── Pulse clock, kept in A so the bass can change its speed and never its
  // place. One wrap is one whole cycle of every wave that reads it.
  let dt = select(0.0, frameStep(t, st1.w), inited);
  let phase = fract(select(0.0, st1.x, inited) + dt * (0.55 + 1.5 * bass));
  let trebE = mix(clamp(st1.y, 0.0, 1.5), treble, 0.25);
  let play = playEase(clamp(st1.z, 0.0, 1.0), max(bass, max(mids, treble)));
  let state1 = vec4<f32>(phase, trebE, play, fract(t));
  // Exactly 0 at rest, and again soon after the pointer lets go.
  let grip = smoothstep(0.03, 0.7, hold);

  // ── Loose end: a curve from the last turn to the pointer.
  let centre = vec2<f32>(0.5 * aspect, 0.755);
  let q = (p - centre) / vec2<f32>(1.0, SQ);
  let tip = (ptr - centre) / vec2<f32>(1.0, SQ);
  let sEnd = coilLen(TH_END);
  let p0 = vec2<f32>(cos(TH_END), sin(TH_END)) * coilRadius(TH_END);
  let t0 = vec2<f32>(-sin(TH_END), cos(TH_END));
  let p1 = p0 + t0 * clamp(0.6 * length(tip - p0), 0.06, 0.34);
  var sag = 0.0;
  for (var i = 1; i <= SEGS; i++) {
    let a = f32(i - 1) / f32(SEGS);
    let b = f32(i) / f32(SEGS);
    let pa = mix(mix(p0, p1, a), mix(p1, tip, a), a);
    let pb = mix(mix(p0, p1, b), mix(p1, tip, b), b);
    sag += length(pb - pa);
  }
  let sTip = sEnd + sag;

  // ── Second pass 3, kink: where the held end is folded back hardest the
  // hose gives way. `pinch` is how far, sK where along the hose.
  var pinch = 0.0;
  var sK = 0.0;
  var kinkAt = vec2<f32>(0.0);
  var kinkOut = vec2<f32>(1.0, 0.0);
  if (grip > 0.0) {
    let kb = p1 - p0;
    let ka = p0 - 2.0 * p1 + tip;
    let tk = clamp(-dot(kb, ka) / max(dot(ka, ka), 1e-6), 0.0, 1.0);
    let vel = kb + ka * tk;
    let speed = max(length(vel), 1e-3);
    let curve = abs(kb.x * ka.y - kb.y * ka.x) / (2.0 * speed * speed * speed);
    pinch = grip * smoothstep(4.5, 13.0, curve) * smoothstep(0.03, 0.12, tk) * smoothstep(0.97, 0.88, tk);
    kinkAt = mix(mix(p0, p1, tk), mix(p1, tip, tk), tk);
    let inward = ka - vel * dot(ka, vel) / (speed * speed);
    kinkOut = -inward / max(length(inward), 1e-5);
    sK = sEnd;
    for (var i = 1; i <= SEGS; i++) {
      let a = f32(i - 1) / f32(SEGS);
      let b = f32(i) / f32(SEGS);
      let pb = mix(mix(p0, p1, b), mix(p1, tip, b), b);
      sK += length(pb - mix(mix(p0, p1, a), mix(p1, tip, a), a)) * clamp((tk - a) * f32(SEGS), 0.0, 1.0);
    }
  }

  // ── Pressure pulses, and the burst when each reaches the nozzle.
  let segAge = (segmentPhase(t, SEGMENT_10S, 0.0) - 0.3) * SEGMENT_10S;
  var burst = 0.0;
  var flare = 0.0;
  var brassRun = 0.0;
  for (var k = 0u; k < 5u; k++) {
    var age = segAge;
    var amp = 0.6;
    if (k < 4u) {
      let start = select(0.0, u.ripples[max(clicks, k + 1u) - 1u - k].z, k < clicks);
      age = select(-1.0, t - start, start > 0.0);
      amp = 1.0;
    }
    let live = select(0.0, amp, age >= 0.0 && age < 6.0);
    front[k] = vec2<f32>(age * PRESSURE, live * smoothstep(0.0, 0.08, age));
    burst = max(burst, live * dropEnvelope(age - sTip / PRESSURE, 0.04, 0.9));
    // Second pass 2: the same arrival, for the brass. The segment's own pulse
    // glints only while music plays.
    let shine = live * select(play, 1.0, k < 4u);
    if (shine > 0.0) {
      let late = age - sTip / PRESSURE;
      flare = max(flare, shine * dropEnvelope(late, 0.05, 0.55));
      let ringAt = (late + 0.2) / 0.22 * 0.05;
      brassRun += shine * gauss(dot(q - tip, tip - mix(p1, tip, 0.95)) / max(length(tip - mix(p1, tip, 0.95)), 1e-4) - ringAt, 0.008) * step(-0.2, late) * step(late, 0.12);
    }
  }

  // ── The hose at this pixel: loose end over the coil, if it reaches here.
  let rho = length(q);
  let ph = atan2(q.y, q.x + 1e-6);
  var h = coilAt(rho, ph);
  let coilD = h.d;
  var loose = Hose(0.0, sEnd, HOSE_R, 9.0);
  var run = sEnd;
  var pa = p0;
  var tipDir = t0;
  for (var i = 1; i <= SEGS; i++) {
    let b = f32(i) / f32(SEGS);
    let pb = mix(mix(p0, p1, b), mix(p1, tip, b), b);
    let ba = pb - pa;
    let l = max(length(ba), 1e-5);
    let e = q - pa;
    let x = clamp(dot(e, ba) / (l * l), 0.0, 1.0);
    let m = e - ba * x;
    let dist = length(m);
    if (dist < loose.d) {
      loose = Hose(dist * sign(e.x * ba.y - e.y * ba.x), run + x * l, HOSE_R, dist);
    }
    run += l;
    tipDir = ba / l;
    pa = pb;
  }
  loose.r = HOSE_R * (1.0 + 0.42 * bulge(loose.s));
  if (pinch > 0.0) {
    // Flat in the crease, swollen on either side of it.
    let ds = loose.s - sK;
    loose.r *= 1.0 - pinch * (0.55 * gauss(ds, 0.012) - 0.2 * gauss(abs(ds) - 0.034, 0.018));
  }
  loose.d -= loose.r;
  // Loose end throws a shadow on whatever is under it.
  let shade = 1.0 - 0.5 * smoothstep(0.02, 0.0, loose.d + 0.004);
  let over = loose.d < 0.5 * pxH || loose.d < h.d;
  if (over) {
    h = loose;
  }
  let body = cover(h.d, pxH * 1.2);
  let grounded = 1.0 - 0.55 * smoothstep(0.022, 0.0, min(coilD, loose.d));

  // ── Rubber, ribs, and the light running under them.
  let v = clamp(h.off / h.r, -1.0, 1.0);
  let nz = sqrt(max(1.0 - v * v, 0.0));
  let ribAt = h.s / 0.0125 + 0.18 * v;
  let ribFade = 1.0 - smoothstep(0.22, 0.5, pxH / 0.0125);
  let rib = mix(0.5, 0.5 + 0.5 * cos(TAU * ribAt), ribFade);
  let swell = bulge(h.s);
  let k = pulses(h.s, phase);
  let bendy = pow(0.5 + 0.5 * cos(6.0 * ph - BEND_OFF), 5.0) * select(1.0, 0.25, over);
  let gain = power * (0.85 + 0.4 * bass);
  let ribId = floor(ribAt);
  let tw = hash21(vec2<f32>(ribId, 3.0 + floor(v * 2.0)));
  let twinkle = smoothstep(0.45, 1.0, tw) * (0.5 + 0.5 * sin(t * (3.0 + 5.0 * tw) + tw * 70.0));
  let guide = lightOf(k) * (0.12 + 0.88 * nz * nz) * mix(0.75, 0.3 + 1.25 * rib, sparkle);
  let spark = (lightOf(k) + vec3<f32>(0.12)) * pow(rib, 6.0) * nz * twinkle * sparkle * (0.7 + 3.0 * trebE);
  let push = mix(lightOf(k), vec3<f32>(1.0, 0.95, 1.0), 0.6) * swell * nz * 1.3;
  var hoseLight = (guide * (1.0 + 0.9 * bendy) * 1.05 + spark * 1.6 + push) * gain * body * select(shade, 1.0, over);
  if (pinch > 0.0) {
    // Light backs up behind the crease and little gets past it.
    let ds = h.s - sK;
    let backed = 1.0 + 2.6 * pinch * exp(min(ds, 0.0) / 0.07) * step(ds, 0.0);
    hoseLight *= backed * (1.0 - 0.72 * pinch * smoothstep(0.0, 0.02, ds));
    hoseLight += vec3<f32>(0.75, 0.8, 0.95) * pinch * gauss(ds, 0.0035) * nz * gain * body;
  }

  // ── Second pass 1, rib beads: water on the outer turns, each drop a small
  // bright picture of the pulse under it. The pressure pulse throws it off.
  let wetHose = smoothstep(0.05, 0.9, play) * smoothstep(1.9, 2.5, h.s);
  var bead = vec4<f32>(0.0);
  var beadLight = vec3<f32>(0.0);
  if (wetHose > 0.0) {
    if (body > 0.0) {
      bead = ribBeads(h, wetHose, pxH) * body;
      beadLight = (lightOf(pulses(bead.w / max(body, 1e-3), phase)) * bead.x * 1.7 + vec3<f32>(0.75, 0.88, 1.0) * bead.y * (0.55 + 0.9 * trebE)) * gain;
    }
    beadLight += (lightOf(pulses(h.s + 0.02, phase)) * 0.6 + vec3<f32>(0.7, 0.85, 1.0)) * thrown(h, pxH) * wetHose * gain * 1.6;
  }
  let gloss = pow(max(nz * 0.8 - v * 0.55, 0.0), 14.0);
  let rubber = vec3<f32>(0.012, 0.05, 0.027) * (0.35 + 0.9 * nz) * (0.65 + 0.5 * rib) + vec3<f32>(0.09, 0.1, 0.13) * gloss * (0.5 + 0.5 * rib);

  // ── Leaks: at each bend of the outer turn light escapes along the tangent
  // and folds into a cusp, two bright edges that open as distance^1.5.
  var leak = vec3<f32>(0.0);
  for (var i = 0; i < BENDS; i++) {
    let bph = (BEND_OFF + TAU * f32(i)) / 6.0;
    let th = bph + TAU * floor((TH_END - bph) / TAU);
    let nrm = vec2<f32>(cos(th), sin(th));
    let tan0 = vec2<f32>(-nrm.y, nrm.x);
    let lean = 0.42 + 0.1 * sin(t * 0.5 + f32(i) * 1.7);
    let dir = normalize(tan0 + nrm * lean);
    let rel = q - nrm * (coilRadius(th) + HOSE_R * 0.6);
    let a = dot(rel, dir);
    if (a <= 0.0 || a > 0.75) {
      continue;
    }
    let side = abs(rel.x * dir.y - rel.y * dir.x);
    let sBend = coilLen(th);
    let open = (0.62 + 0.3 * mids) * pow(a, 1.5) + 0.0025;
    let x = side / open;
    let fold = gauss(x - 1.0, 0.13 + 0.0012 / open) + 0.3 * (1.0 - smoothstep(0.85, 1.05, x));
    // The pulse that is passing the bend rides out along the leak.
    let lit = pulses(sBend, fract(phase - a * 0.9));
    let sw = bulge(sBend - a * 0.8);
    leak += (lightOf(lit) * 1.7 + vec3<f32>(0.8, 0.9, 1.0) * sw * 1.4) * fold * exp(-5.5 * a) * smoothstep(0.0, 0.012, a) * smoothstep(0.75, 0.5, a);
  }
  leak *= gain * (1.0 + 0.5 * mids);
  if (pinch > 0.0) {
    // The crease lets some of the piled-up light out on the outer side.
    let rel = q - kinkAt - kinkOut * HOSE_R * 0.4;
    let a = dot(rel, kinkOut);
    let side = abs(rel.x * kinkOut.y - rel.y * kinkOut.x);
    let open = 0.004 + 0.75 * max(a, 0.0);
    let fan = gauss(side / open - 0.75, 0.3) + 0.35 * gauss(side, 0.004 + 0.1 * max(a, 0.0));
    leak += (lightOf(pulses(sK, phase)) + vec3<f32>(0.25, 0.3, 0.35)) * fan * exp(-13.0 * max(a, 0.0)) * smoothstep(0.0, 0.01, a) * pinch * gain * 1.5;
  }

  // ── Nozzle: brass, and the jet of light it lets out.
  let nEnd = tip + tipDir * 0.045;
  let nq = q - tip;
  let na = dot(nq, tipDir);
  let ns = nq.x * tipDir.y - nq.y * tipDir.x;
  let nozzle = cover(max(sdCapsule(q, tip, nEnd, mix(HOSE_R * 1.15, HOSE_R * 0.55, clamp(na / 0.045, 0.0, 1.0))), -na - 0.004), pxH * 1.2);
  let jr = q - nEnd;
  let ja = dot(jr, tipDir);
  let js = jr.x * tipDir.y - jr.y * tipDir.x;
  let spread = mix(0.3, 0.05, hold);
  let jw = 0.004 + spread * max(ja, 0.0);
  let jet = exp(-pow(js / jw, 2.0)) * smoothstep(0.0, 0.01, ja) * exp(-max(ja, 0.0) * mix(7.0, 2.6, hold)) * mix(0.5, 1.2, hold);
  let kTip = pulses(sTip, fract(phase - ja * 0.7));
  // The two colours leave on opposite sides of the bore.
  let lean = clamp(js / jw, -1.0, 1.0);
  let jetCol = CYAN * (kTip.x + 0.2) * (1.0 + 0.7 * lean) + MAGENTA * (kTip.y + 0.2) * (1.0 - 0.7 * lean);
  let pop = burst * (exp(-length(jr) / 0.05) * 1.3 + 2.4 * exp(-pow(js / (jw * 1.5), 2.0)) * smoothstep(0.0, 0.01, ja) * exp(-2.2 * max(ja, 0.0)));
  var jetLight = (jetCol * jet * 1.5 + mix(jetCol, vec3<f32>(1.0), 0.5) * pop) * gain;
  if (pinch > 0.0) {
    jetLight *= 1.0 - 0.6 * pinch;
  }

  // ── Second pass 2, brass glint: a warm ring runs down the nozzle just ahead
  // of the pop, and a four-point star opens at the bore with it.
  var brassLight = vec3<f32>(0.0);
  if (flare + brassRun > 0.0) {
    let ax = normalize(tipDir * vec2<f32>(1.0, SQ));
    let sp = jr * vec2<f32>(1.0, SQ);
    let sa = abs(dot(sp, ax));
    let sb = abs(sp.x * ax.y - sp.y * ax.x);
    let thin = max(0.0016, 0.7 * pxH);
    let star = exp(-sa / 0.07 - sb / thin) + exp(-sb / 0.05 - sa / thin) + 0.8 * gauss(length(sp), 0.0075) + 0.16 * exp(-length(sp) / 0.022);
    let knurl = 0.65 + 0.35 * cos(na * 1100.0);
    brassLight = vec3<f32>(1.0, 0.76, 0.34) * nozzle * (brassRun * 1.5 + flare * 0.5 * knurl) + mix(vec3<f32>(1.0, 0.8, 0.42), vec3<f32>(1.0), 0.45) * star * flare * 1.7;
    brassLight *= power;
  }

  // ── Second pass 4, wet trail: the held nozzle wets the grass along the way
  // it was dragged. The water is kept in A's alpha and dries by itself.
  var wet = 0.0;
  if (inited && (coord.y > 0 || coord.x >= STATE_TEXELS)) {
    wet = clamp(textureLoad(dataTextureC, coord, 0).a - 1.0, 0.0, 1.0);
    if (wet > 0.0) {
      wet = max(wet * (1.0 - 0.7 * dt) - 0.13 * dt, 0.0);
    }
    let was = (st.xy * asp - centre) / vec2<f32>(1.0, SQ);
    let moved = length(tip - was);
    if (grip > 0.0 && moved > 0.0006) {
      let lead = tipDir * 0.06;
      let d = sdCapsule(q, was + lead, tip + lead, 0.0) + 0.03 * (vnoise(q * 26.0) - 0.5);
      wet = max(wet, grip * smoothstep(0.0006, 0.003, moved) * smoothstep(0.05, 0.014, d) * smoothstep(0.52, 0.62, scr.y));
    }
  }

  // ── Caustics stay on the lawn in A, and spread a little as they fade.
  var past = vec3<f32>(0.0);
  if (inited) {
    past = histBlur(coord, dimsI, 0.12);
  }
  let feed = leak * 0.1 + jetLight * 0.06;
  let kept = min(past * mix(0.9, 0.985, memory) + feed * mix(1.0, 0.45, memory), vec3<f32>(HIST_CAP));
  var stored = vec4<f32>(kept, 1.0 + wet);
  let net = causticNet(q, t);

  // ── Picture.
  var src = vec4<f32>(lawn(scr, aspect, t, pxH), 1.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  }
  var base = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * grounded;
  var sheen = vec3<f32>(0.0);
  if (wet > 0.0) {
    // Wet blades: darker, and shiny where light lands near them.
    var turf = wet;
    if (!hasSource) {
      turf *= 1.0 - castCover(p, 0.5 * aspect, 0.62, t, pxH);
    }
    // The grain of the stand-in lawn, so the shine lies along its blades.
    let far = clamp((scr.y - 0.47) / 0.53, 0.0, 1.0);
    let blade = vnoise(vec2<f32>(p.x * mix(260.0, 110.0, far), scr.y * mix(110.0, 34.0, far)) + 0.35);
    let cell = p * vec2<f32>(95.0, 130.0);
    let dq = (fract(cell) - 0.2 - 0.6 * vec2<f32>(hash21(cell + 40.0), hash21(cell + 80.0))) / vec2<f32>(95.0, 130.0);
    let drops = step(0.72, hash21(cell)) * gauss(length(dq), max(0.0013, 0.7 * pxH));
    let shine = 0.3 + 1.7 * blade * blade + 3.0 * drops;
    base *= 1.0 - 0.6 * turf;
    // The dusk sky, plus whatever the lasers drop near by.
    sheen = (vec3<f32>(0.045, 0.06, 0.1) + kept * 2.6 + leak * 0.7 + jetLight * 0.45 + lightOf(kTip) * 0.09 * power * exp(-5.0 * length(q - nEnd))) * shine * turf;
  }
  if (bead.z > 0.0) {
    base *= 1.0 - 0.45 * bead.z;
  }
  base = mix(base, rubber * select(shade, 1.0, over), body);
  let brass = vec3<f32>(0.3, 0.19, 0.06) * (0.35 + 0.9 * sqrt(max(1.0 - pow(ns / 0.018, 2.0), 0.0)));
  base = mix(base, brass, nozzle);
  // Brass coupling where the light goes in.
  let cq = q - vec2<f32>(coilRadius(0.0), 0.0);
  let coupling = cover(sdBox(cq, vec2<f32>(HOSE_R * 1.15, 0.009)) - 0.002, pxH * 1.2) * step(0.0, loose.d);
  base = mix(base, vec3<f32>(0.3, 0.19, 0.06) * (0.4 + 0.8 * gauss(cq.x + 0.004, 0.009)), coupling);
  let solid = max(body, max(nozzle, coupling));

  let land = 0.55 + 0.8 * smoothstep(0.02, 0.5, luma(src.rgb));
  let onLawn = (leak * (0.35 + 1.3 * net) * 0.8 + kept * (0.25 + 2.1 * net) * mix(0.4, 1.3, memory)) * land * (1.0 - 0.8 * solid);
  var extra = brassLight;
  if (wet + wetHose > 0.0) {
    extra += sheen * (1.0 - solid) + beadLight * (1.0 - max(nozzle, coupling));
  }
  let emissive = clamp(hoseLight * (1.0 - max(nozzle, coupling)) + onLawn + jetLight * (1.0 - 0.7 * solid) + extra, vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive);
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
  }
  textureStore(dataTextureA, coord, stored);
}
