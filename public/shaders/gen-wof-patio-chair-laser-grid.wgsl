// ═══════════════════════════════════════════════════════════════════
//  WoF Patio Chair Laser Grid
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: a projected shadow, not a drawn grid: every point of lawn and
//         footage looks back at the emitter through the chair, and the slat
//         or gap it meets there decides bar or dash; the light a bar steals
//         shows up on the slat that stole it; bright rims on every slat edge
//         that a click runs down the chair and across the yard; the dashes
//         burn a short afterglow into the grass
//  A packing: rgb = dash afterglow (raw, linear, pre-ACES, capped at 5),
//             a = 1; texel (0,0) = (pointer x, pointer y, hold, 1 + latch);
//             texel (1,0) = (eased bass, eased treble, 0, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Slat Spacing   pitch of the slats, so of the dashes and bars
//    p2 Laser Power    brightness of the dashes and depth of the bars
//    p3 Afterglow      how long the dashes stay in the grass
//    p4 Face Radius    face guard from _wof.wgsl, default 0 = off
//  Pointer: left and right turns the chair, up and down lifts the emitter
//  and slides the bars; holding thins the slats to slivers, all light.
//  Click: a flash runs down the slat edges and out along the bars' rims. A
//  softer one comes at 0.7 of every 10 s segment.
//  Audio: bass breathes the spacing and brightness of the dashes, mids drift
//  the fan, treble glitters on the aluminum.
//  Unlike gen-wof-suburban-fence-laser-web nothing here is a mesh or a web
//  of beams: the pattern exists only as the chair's shadow.
//  No picture bound: a stand-in backyard patio at night.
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

// Camera: focal length, eye height in metres, horizon in screen y, and the
// distance of the upright plane that carries the footage.
const FOCAL = 0.9;
const EYE = 1.2;
const HORIZON = 0.4;
const BACK_Z = 6.0;
// Chair: where it stands, half width, seat height, top of the back, seat depth.
const CHAIR = vec3<f32>(-0.72, 0.0, 2.2);
const HALF_U = 0.29;
const SEAT_Y = 0.35;
const TOP_Y = 0.92;
const SEAT_D = 0.44;
const FAN = 11.0;

struct Rig {
  n: vec2<f32>,
  emit: vec3<f32>,
  pitch: f32,
  bar: f32,
  drift: f32,
};

// What a point meets on its way back to the emitter.
struct Look {
  v: f32,
  a: f32,
  inBack: f32,
  inSeat: f32,
  seat: f32,
  dist: f32,
};

fn rayOf(p: vec2<f32>, cx: f32) -> vec3<f32> {
  return vec3<f32>((p.x - cx) / FOCAL, (HORIZON - p.y) / FOCAL, 1.0);
}

// Screen point to world: the lawn, then the upright plane behind it.
fn worldAt(p: vec2<f32>, cx: f32) -> vec3<f32> {
  let r = rayOf(p, cx);
  let z = select(BACK_Z, min(EYE / max(-r.y, 1e-4), BACK_Z), r.y < 0.0);
  return vec3<f32>(r.x * z, EYE + r.y * z, z);
}

fn project(w: vec3<f32>, cx: f32) -> vec2<f32> {
  let z = max(w.z, 0.1);
  return vec2<f32>(cx + FOCAL * w.x / z, HORIZON - FOCAL * (w.y - EYE) / z);
}

// Chair axes: u across the slats' length, a out over the seat.
fn chairPoint(g: Rig, across: f32, a: f32, y: f32) -> vec3<f32> {
  return vec3<f32>(CHAIR.x + g.n.y * across + g.n.x * a, y, CHAIR.z - g.n.x * across + g.n.y * a);
}

fn fanAngle(g: Rig, w: vec3<f32>) -> f32 {
  return atan2(w.x - g.emit.x, w.z - g.emit.z) * FAN + g.drift;
}

fn band(x: f32, lo: f32, hi: f32, s: f32) -> f32 {
  return smoothstep(lo - s, lo + s, x) * (1.0 - smoothstep(hi - s, hi + s, x));
}

fn lookBack(g: Rig, w: vec3<f32>) -> Look {
  let d = w - g.emit;
  let c = CHAIR - g.emit;
  let den = dot(d.xz, g.n);
  let k = dot(c.xz, g.n) / select(den, 1e-4, abs(den) < 1e-4);
  let q = g.emit + d * k;
  let r = q.xz - CHAIR.xz;
  let across = r.x * g.n.y - r.y * g.n.x;
  let through = step(0.0, k) * step(k, 1.0);
  let soft = 0.012;
  let inBack = through * band(across, -HALF_U, HALF_U, soft) * band(q.y, SEAT_Y, TOP_Y, soft);
  // The same look through the seat, for light that comes down steeply.
  let ks = (g.emit.y - SEAT_Y) / max(g.emit.y - w.y, 1e-4);
  let sr = g.emit.xz + d.xz * ks - CHAIR.xz;
  let sa = dot(sr, g.n);
  let su = sr.x * g.n.y - sr.y * g.n.x;
  let inSeat = step(ks, 1.0) * band(su, -HALF_U, HALF_U, soft) * band(sa, 0.0, SEAT_D, soft);
  return Look(q.y, fanAngle(g, w), inBack, inSeat, sa, length(d));
}

// Slats at height v: x = 1 on a slat, y = its rims, z = its number. foot is
// how much of v one pixel covers, so far bars melt rather than shimmer.
fn slats(g: Rig, v: f32, foot: f32) -> vec3<f32> {
  let c = (v - 0.5 * (SEAT_Y + TOP_Y)) / g.pitch;
  let f = abs(fract(c) - 0.5);
  let half = 0.5 * g.bar;
  let s = 0.03 + foot / g.pitch;
  let on = 1.0 - smoothstep(half - s, half + s, f);
  let rim = gauss(f - half, 0.05 + s) * min(1.0, 0.09 / s);
  return vec3<f32>(mix(on, g.bar, smoothstep(0.3, 0.9, s)), rim, floor(c));
}

// The laser fan by angle: thin lines, cyan and magenta in turn.
fn fanLines(a: f32, foot: f32) -> vec3<f32> {
  let f = fract(a) - 0.5;
  let w = 0.045 + foot;
  let odd = abs(floor(a) - 2.0 * floor(floor(a) * 0.5));
  let col = select(CYAN, MAGENTA, odd > 0.5);
  return col * (gauss(f, w) * min(1.0, 0.075 / w) + 0.16 * exp(-abs(f) / 0.14));
}

fn patio(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  var col = mix(vec3<f32>(0.01, 0.015, 0.05), vec3<f32>(0.075, 0.04, 0.09), smoothstep(0.0, 0.4, scr.y));
  // The house fills the back plane: siding, a sliding door, a string of bulbs.
  let q = p - vec2<f32>(cx, 0.0);
  let wall = smoothstep(0.17 - pxH, 0.17 + pxH, scr.y) * cover(abs(q.x) - 0.74, pxH);
  let lap = fract(scr.y / 0.03);
  col = mix(col, vec3<f32>(0.06, 0.055, 0.075) * (0.75 + 0.25 * smoothstep(0.0, 0.15, lap)), wall);
  col = mix(col, vec3<f32>(0.03, 0.026, 0.04), wall * (1.0 - smoothstep(0.195 - pxH, 0.195 + pxH, scr.y)));
  let dq = q - vec2<f32>(0.4, 0.42);
  let glass = cover(sdBox(dq, vec2<f32>(0.15, 0.13)), pxH);
  col = mix(col, vec3<f32>(0.36, 0.21, 0.085) * (0.6 + 0.6 * vnoise(p * 6.0)) * (1.0 - 0.85 * gauss(dq.x, 0.005)), glass);
  let sagY = 0.235 + 0.03 * pow(fract(q.x / 0.5 + 0.5) * 2.0 - 1.0, 2.0) * -1.0;
  let bx = (fract(q.x / 0.07) - 0.5) * 0.07;
  col += vec3<f32>(1.0, 0.6, 0.25) * gauss(length(vec2<f32>(bx, scr.y - sagY)), 0.0045) * 0.5;
  // Lawn from the foot of the wall, paving nearest to us.
  let foot = HORIZON + FOCAL * EYE / BACK_Z;
  let w = worldAt(p, cx);
  let grass = smoothstep(foot - pxH, foot + pxH, scr.y);
  let blades = vnoise(vec2<f32>(w.x * 60.0, w.z * 26.0)) * 0.6 + 0.4 * vnoise(vec2<f32>(p.x * 190.0, p.y * 60.0));
  col = mix(col, vec3<f32>(0.016, 0.05, 0.028) * (0.4 + 1.1 * blades), grass);
  return mix(col, vec3<f32>(0.01, 0.01, 0.018), castCover(p, cx + 0.08, 0.7, t, pxH));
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

  let spacing = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let after = clamp(u.zoom_params.z, 0.0, 1.0);
  let bassE = mix(clamp(st1.x, 0.0, 1.5), bass, 0.18);
  let trebE = mix(clamp(st1.y, 0.0, 1.5), treble, 0.25);
  let state1 = vec4<f32>(bassE, trebE, 0.0, 1.0);
  let cx = 0.5 * aspect;

  // ── Chair and emitter. The emitter sits just behind the back, on our side,
  // and sways a little so the whole grid is never quite still.
  let yaw = 0.18 + (ptrUv.x - 0.5) * 1.5 + 0.05 * sin(t * 0.37);
  var g: Rig;
  g.n = vec2<f32>(sin(yaw), cos(yaw));
  g.emit = vec3<f32>(CHAIR.x - 0.055 + 0.03 * sin(t * 0.53), 0.66 + (0.5 - ptrUv.y) * 0.2 + 0.022 * sin(t * 0.8), CHAIR.z - 0.31);
  g.pitch = mix(0.03, 0.078, spacing) * (1.0 + 0.22 * bassE);
  g.bar = mix(0.5, 0.2, hold);
  g.drift = 0.55 * sin(t * 0.21) + 0.6 * mids;

  // ── Drop: when it fires, a rim flash runs down the slats.
  let segAge = (segmentPhase(t, SEGMENT_10S, 0.0) - 0.7) * SEGMENT_10S;
  let hit = dropFromClicks(t, 0.02, 0.9);
  let drop = clamp(max(hit, 0.5 * dropEnvelope(segAge, 0.05, 0.9)), 0.0, 1.0);
  var runAge = segAge;
  if (clicks > 0u) {
    let age = t - u.ripples[clicks - 1u].z;
    if (u.ripples[clicks - 1u].z > 0.0 && age >= 0.0 && (segAge < 0.0 || age < segAge)) {
      runAge = age;
    }
  }
  let runV = TOP_Y + 0.05 - 0.85 * max(runAge, 0.0);

  // ── Look back at the emitter from here, and from one pixel over and down
  // to learn how much of the chair a pixel covers.
  let w = worldAt(p, cx);
  let lk = lookBack(g, w);
  let ly = lookBack(g, worldAt(p + vec2<f32>(0.0, pxH), cx));
  let lx = lookBack(g, worldAt(p + vec2<f32>(pxH, 0.0), cx));
  let footV = max(abs(ly.v - lk.v), abs(lx.v - lk.v));
  let footS = max(abs(ly.seat - lk.seat), abs(lx.seat - lk.seat));
  let footA = min(max(abs(ly.a - lk.a), abs(lx.a - lk.a)), 0.5);
  let back = slats(g, lk.v, footV);
  let seatS = slats(g, lk.seat, footS);
  let block = max(back.x * lk.inBack, seatS.x * lk.inSeat);
  let rims = max(back.y * lk.inBack, seatS.y * lk.inSeat);
  // Light only leaves the emitter forwards.
  let ahead = smoothstep(0.02, 0.2, dot(w.xz - g.emit.xz, vec2<f32>(0.1, 0.995)));
  let fall = ahead * 1.5 / (1.0 + 0.09 * lk.dist * lk.dist);
  let gain = power * (0.85 + 0.65 * bassE) * (1.0 + 0.5 * drop);
  let sliced = max(lk.inBack, lk.inSeat);
  let fan = fanLines(lk.a, footA);
  let gritId = hash21(vec2<f32>(p.x * 240.0, p.y * 240.0));
  let grit = 0.75 + 0.5 * gritId;
  // Through the chair: dashes. Past its sides: the bare lines, faint.
  let dashes = fan * (1.0 - block) * fall * mix(0.2, 1.0, sliced) * grit;
  let sheet = mix(CYAN, MAGENTA, 0.5 + 0.5 * sin(lk.a * 0.35)) * 0.07 * (1.0 - block) * sliced * fall;
  let runG = gauss(lk.v - runV, 0.07) * step(0.0, runAge);
  let rimCol = mix(vec3<f32>(0.75, 0.95, 1.0), MAGENTA, 0.35 * smoothstep(0.0, 0.5, fract(lk.v / g.pitch)));
  let rimLight = rimCol * rims * fall * (0.05 + drop * (0.35 + 1.6 * runG));

  // ── Afterglow in the grass.
  var past = vec3<f32>(0.0);
  if (inited) {
    past = histBlur(coord, dimsI, 0.08);
  }
  let feed = (dashes * 0.11 + rimLight * 0.07) * gain;
  let kept = min(past * mix(0.8, 0.972, after) + feed * mix(1.0, 0.4, after), vec3<f32>(HIST_CAP));
  var stored = vec4<f32>(kept, 1.0);

  // ── Picture, with the chair's shadow bars laid over it.
  var src = vec4<f32>(patio(scr, aspect, t, pxH), 1.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  }
  var base = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  let land = 0.55 + 0.8 * smoothstep(0.02, 0.5, luma(base));
  base *= 1.0 - 0.5 * sqrt(power) * block * ahead;

  // ── The chair itself, by the same measures: seat, then back and frame.
  let r = rayOf(p, cx);
  var solid = 0.0;
  var alu = vec3<f32>(0.0);
  var onChair = vec3<f32>(0.0);
  let skin = vec3<f32>(0.17, 0.18, 0.2);
  let wq = 2.0 * pxH / FOCAL * CHAIR.z;
  if (r.y < -0.05) {
    let k = (SEAT_Y - EYE) / r.y;
    let q = vec3<f32>(r.x * k, SEAT_Y, k);
    let e = q.xz - CHAIR.xz;
    let a = dot(e, g.n);
    let across = e.x * g.n.y - e.y * g.n.x;
    let sl = slats(g, a, wq * 2.0);
    let m = band(across, -HALF_U, HALF_U, 0.4 * wq) * band(a, 0.0, SEAT_D, wq);
    solid = m * sl.x;
    alu = skin * 0.55;
    onChair = m * (rimCol * sl.y * drop * 0.9 + fanLines(fanAngle(g, q), 0.05) * sl.x * 0.35 * gain);
  }
  // Legs and arms.
  var tube = 9.0;
  for (var i = 0; i < 2; i++) {
    let across = select(-1.0, 1.0, i == 1) * (HALF_U + 0.012);
    let rT = 0.0125 * FOCAL / CHAIR.z;
    let hip = project(chairPoint(g, across, 0.0, SEAT_Y), cx);
    let knee = project(chairPoint(g, across, SEAT_D, SEAT_Y), cx);
    let armB = project(chairPoint(g, across, 0.0, 0.6), cx);
    let armF = project(chairPoint(g, across, SEAT_D * 0.9, 0.58), cx);
    tube = min(tube, sdCapsule(p, hip, project(chairPoint(g, across, -0.06, 0.0), cx), rT));
    tube = min(tube, sdCapsule(p, knee, project(chairPoint(g, across, SEAT_D + 0.05, 0.0), cx), rT));
    tube = min(tube, sdCapsule(p, hip, knee, rT));
    tube = min(tube, sdCapsule(p, armB, armF, rT * 1.5));
    tube = min(tube, sdCapsule(p, armF, knee, rT));
    tube = min(tube, sdCapsule(p, hip, project(chairPoint(g, across, 0.0, TOP_Y), cx), rT));
  }
  let topL = project(chairPoint(g, -HALF_U - 0.012, 0.0, TOP_Y), cx);
  let topR = project(chairPoint(g, HALF_U + 0.012, 0.0, TOP_Y), cx);
  tube = min(tube, sdCapsule(p, topL, topR, 0.0051));
  let den = dot(r.xz, g.n);
  if (den > 0.05) {
    let k = dot(CHAIR.xz, g.n) / den;
    let q = vec3<f32>(r.x * k, EYE + r.y * k, k);
    let e = q.xz - CHAIR.xz;
    let across = e.x * g.n.y - e.y * g.n.x;
    let sl = slats(g, q.y, wq * 0.5);
    let m = band(across, -HALF_U, HALF_U, 0.5 * wq) * band(q.y, SEAT_Y, TOP_Y, 0.5 * wq);
    let on = m * sl.x;
    // Rolled aluminum: a bright crown on each slat, brushed along its length.
    let crown = 1.0 - abs(fract((q.y - 0.5 * (SEAT_Y + TOP_Y)) / g.pitch) - 0.5) * 2.0 / max(g.bar, 0.05);
    let brush = 0.75 + 0.5 * vnoise(vec2<f32>(across * 9.0, q.y * 420.0));
    alu = mix(alu, skin * brush * (0.35 + 0.95 * clamp(crown, 0.0, 1.0)), on);
    // The light the shadow bars are missing.
    let caught = fanLines(fanAngle(g, q), 0.03) * 1.5 * gain;
    let runC = gauss(q.y - runV, 0.06) * step(0.0, runAge);
    let tw = hash21(vec2<f32>(across * 90.0, sl.z));
    let spark = smoothstep(0.8, 1.0, tw) * (0.5 + 0.5 * sin(t * (3.0 + 4.0 * tw) + tw * 80.0)) * trebE;
    onChair = mix(onChair, vec3<f32>(0.0), on);
    onChair += on * (caught * brush + vec3<f32>(0.9, 0.95, 1.0) * spark * power);
    onChair += m * rimCol * sl.y * (0.1 * gain + drop * (0.6 + 2.6 * runC));
    solid = max(solid, on);
  }
  let tubeC = cover(tube, pxH);
  alu = mix(alu, skin * (0.5 + 0.9 * smoothstep(0.0, -0.004, tube)), tubeC);
  onChair = mix(onChair, (vec3<f32>(0.35, 0.6, 0.7) * 0.25 + rimCol * drop * 0.5) * gain, tubeC);
  solid = max(solid, tubeC);
  base = mix(base, alu, solid);

  // ── The emitter: a small puck of light behind the back.
  let ed = length(p - project(g.emit, cx));
  let puck = (gauss(ed, 0.007) * 1.6 + 0.12 * exp(-ed / 0.03)) * mix(1.0, 0.25, solid);

  let ground = ((dashes * 2.1 + sheet) * gain + rimLight * power + kept * mix(0.3, 0.9, after)) * land * (1.0 - solid);
  let emissive = clamp(ground + onChair + mix(CYAN, vec3<f32>(1.0), 0.4) * puck * gain, vec3<f32>(0.0), vec3<f32>(8.0));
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
