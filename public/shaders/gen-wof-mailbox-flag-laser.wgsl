// ═══════════════════════════════════════════════════════════════════
//  WoF Mailbox Flag Laser
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: the raised red flag is a mirror, so tipping it by an angle swings
//         the reflected streak by twice that and it lands on the pointer; a
//         thin specular streak that breaks into glints on the asphalt and
//         doubles in the wet road; warm porchlight wrapped round the domed
//         metal lid; a click that snaps the flag like a spring and sends one
//         packet of laser light down the street.
//         Second pass: dew on the lid that breaks the porchlight into pins
//         and runs off when the flag snaps; a brass house number only laser
//         light finds; stone facets in the road that each flash at one angle
//         of the held streak; the packet's double running down the wet road
//  A packing: rgb = streak afterglow (raw, linear, pre-ACES, capped at 5),
//             a = 1; texel (0,0) = (pointer x, pointer y, hold, 1 + latch);
//             texel (1,0) = (eased bass, eased treble, play 0..1, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Streak Length  how far down the street the streak carries
//    p2 Laser Power    brightness of the beam, the streak and the glint
//    p3 Porch Warmth   porchlight on the lid and spilling over the yard
//    p4 Face Radius    face guard from _wof.wgsl, default 0 = off
//  Pointer: tips the flag, so the streak runs through it; hold tightens and
//  brightens the streak.
//  Click: the flag snaps and rings down, and a short glint is fired. A softer
//  one comes by itself at 0.7 of every 10 s segment.
//  Audio: treble makes the flag tremble, bass lengthens the streak, mids
//  warm the porchlight. Music also brings up the dew and the house number.
//  The second-pass ideas are all zero in silence with nothing held or clicked.
//  No picture bound: a stand-in suburban street at dusk.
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

// Bilinear feedback at a fractional storage pixel, from four exact loads.
fn histLerp(px: vec2<f32>, dims: vec2<i32>) -> vec3<f32> {
  let b = px - 0.5;
  let i = vec2<i32>(floor(b));
  let f = b - floor(b);
  return mix(mix(histAt(i, dims), histAt(i + vec2<i32>(1, 0), dims), f.x),
             mix(histAt(i + vec2<i32>(0, 1), dims), histAt(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// Front of the mailbox: a loaf, half circle over a box. 0 = its centre.
const BOX_R = 0.05;
// How the loaf runs back from the front, on screen.
const BOX_E = vec2<f32>(0.155, -0.045);
const FLAG_L = 0.15;

fn loaf(q: vec2<f32>) -> f32 {
  return min(length(q) - BOX_R, sdBox(q - vec2<f32>(0.0, 0.0275), vec2<f32>(BOX_R, 0.0275)));
}

// Centre of the flag's plate for a tilt from upright.
fn platePos(hinge: vec2<f32>, a: f32) -> vec2<f32> {
  let up = vec2<f32>(sin(a), -cos(a));
  return hinge + up * (FLAG_L - 0.02) + vec2<f32>(cos(a), sin(a)) * 0.021;
}

// A flag twang `age` seconds after the snap: zero at both ends.
fn twang(age: f32) -> f32 {
  if (age < 0.0 || age > 2.2) {
    return 0.0;
  }
  return -sin(age * 21.0) * exp(-3.2 * age) * smoothstep(2.2, 1.6, age);
}

// Loudness as a slew: quick to wake, a few seconds to settle, and back to
// exactly 0 in silence whatever the state format.
fn playEase(was: f32, loudest: f32) -> f32 {
  let loud = smoothstep(0.02, 0.35, loudest);
  return clamp(was + clamp(loud - was, -0.006, 0.05), 0.0, 1.0);
}

// How far the dew in one column has run, 0..1, `age` seconds after the snap.
fn dewRun(age: f32, h: f32) -> f32 {
  return clamp((age - 0.05 - 0.4 * h) / 0.7, 0.0, 1.0);
}

// Dew on the loaf. q is relative to the loaf's centre at depth s; beads are
// placed in the lid's own unrolled surface, (depth, distance from the crown),
// and drawn round on screen. x = pins on the side of `lampDir`, y = crescents
// on the far side, z = pins towards `laserDir`, w = coverage.
fn lidDew(q: vec2<f32>, s: f32, lampDir: vec2<f32>, laserDir: vec2<f32>, age: f32, grow: f32, pxH: f32) -> vec4<f32> {
  const CELL = 0.0125;
  let ell = length(BOX_E);
  let a = atan2(q.x, -q.y);
  let turn = select(-1.0, 1.0, a >= 0.0);
  // Beyond a quarter turn the dome becomes the straight wall.
  let arc = select(abs(a) * BOX_R, 0.25 * TAU * BOX_R + q.y, q.y > 0.0);
  var sum = vec4<f32>(0.0);
  for (var i = -1; i <= 1; i++) {
    let col = floor(s * ell / CELL) + f32(i);
    let hc = hash21(vec2<f32>(col, 31.0 + turn));
    let run = dewRun(age, hc);
    let gone = select(1.0 - smoothstep(0.75, 1.0, run), smoothstep(1.3, 2.9, age), age > 1.3);
    let slide = select(0.045 * run * run, 0.0, age > 1.3);
    for (var j = -1; j <= 1; j++) {
      let row = floor((arc - slide) / CELL) + f32(j);
      let id = vec2<f32>(col, row + 60.0 * turn);
      let h = hash21(id);
      // Dew settles on what faces the sky.
      if (row < 0.0 || h > mix(0.92, 0.3, smoothstep(2.0, 7.0, row))) {
        continue;
      }
      let at = (vec2<f32>(col, row) + 0.25 + 0.5 * vec2<f32>(hash21(id + 200.0), hash21(id + 400.0))) * CELL + vec2<f32>(0.0, slide);
      let ang = min(at.y / BOX_R, 0.25 * TAU);
      let c = BOX_E * (at.x / ell - s) + vec2<f32>(turn * sin(ang) * BOX_R, -cos(ang) * BOX_R + max(at.y - 0.25 * TAU * BOX_R, 0.0));
      let r = max(CELL * (0.2 + 0.34 * hash21(id + 700.0)), 0.9 * pxH) * grow * gone;
      if (r < 0.3 * pxH) {
        continue;
      }
      let d = (q - c) / r;
      let e = length(d);
      let on = 1.0 - smoothstep(1.0 - pxH / r, 1.0 + 0.5 * pxH / r, e);
      let pin = d - lampDir * 0.42;
      let las = d - laserDir * 0.42;
      let far = pow(max(-dot(d, lampDir), 0.0), 2.0) * smoothstep(0.25, 0.85, e);
      sum = max(sum, vec4<f32>(exp(-dot(pin, pin) * 13.0), far, exp(-dot(las, las) * 13.0), 1.0) * on);
    }
  }
  return sum;
}

// House number 417 on the side wall. x runs back along the wall, y down it,
// both in digit heights.
fn numerals(p: vec2<f32>) -> f32 {
  let r = 0.0;
  var d = sdCapsule(p, vec2<f32>(0.4, 0.0), vec2<f32>(0.0, 0.66), r);
  d = min(d, sdCapsule(p, vec2<f32>(0.0, 0.66), vec2<f32>(0.56, 0.66), r));
  d = min(d, sdCapsule(p, vec2<f32>(0.4, 0.0), vec2<f32>(0.4, 1.0), r));
  d = min(d, sdCapsule(p, vec2<f32>(1.0, 0.0), vec2<f32>(1.0, 1.0), r));
  d = min(d, sdCapsule(p, vec2<f32>(1.0, 0.0), vec2<f32>(0.84, 0.2), r));
  d = min(d, sdCapsule(p, vec2<f32>(1.42, 0.0), vec2<f32>(1.96, 0.0), r));
  return min(d, sdCapsule(p, vec2<f32>(1.96, 0.0), vec2<f32>(1.6, 1.0), r));
}

// Stone facets in the road, fixed to the ground in the street's perspective.
// Each has one angle; it flashes when the streak's angle `aim` matches it.
fn facets(p: vec2<f32>, vp: vec2<f32>, aim: f32, pxH: f32) -> f32 {
  let dep = p.y - vp.y;
  if (dep < 0.06) {
    return 0.0;
  }
  let g = vec2<f32>((p.x - vp.x) / dep * 34.0, 13.0 / dep);
  let id = floor(g);
  let c = id + 0.3 + 0.4 * vec2<f32>(hash21(id + 90.0), hash21(id + 170.0));
  let cd = 13.0 / max(c.y, 1e-3);
  let at = vec2<f32>(vp.x + c.x / 34.0 * cd, vp.y + cd);
  let r = max(0.0017, 0.75 * pxH);
  let fire = pow(0.5 + 0.5 * cos(aim * 46.0 + hash21(id) * TAU), 14.0);
  return exp(-dot(p - at, p - at) / (r * r)) * fire * smoothstep(0.06, 0.16, dep);
}

// a = how much of the pixel is wet tarmac.
fn street(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec4<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let vp = vec2<f32>(0.84 * aspect, 0.55);
  var col = mix(vec3<f32>(0.014, 0.02, 0.07), vec3<f32>(0.17, 0.06, 0.09), smoothstep(0.0, 0.56, scr.y));
  // Rooflines stepping away towards the end of the street.
  for (var k = 0; k < 4; k++) {
    let z = 1.0 / (1.0 + 0.85 * f32(k));
    let c = vec2<f32>(vp.x + (0.3 * aspect - vp.x) * z, vp.y);
    let q = (p - c) / z;
    let roof = -0.2 + max(abs(q.x) - 0.03, 0.0) * 0.45;
    let body = smoothstep(roof - pxH, roof + pxH, q.y) * cover((abs(q.x) - 0.2) * z, pxH) * cover(p.y - vp.y - 0.07 * z, pxH);
    col = mix(col, vec3<f32>(0.03, 0.026, 0.045) * (0.7 + 0.25 * f32(k)), body);
    let win = cover(sdBox(q - vec2<f32>(0.07, -0.06), vec2<f32>(0.03, 0.026)) * z, pxH);
    col = mix(col, vec3<f32>(0.6, 0.32, 0.09), win * step(0.4, hash21(vec2<f32>(f32(k), 5.0))));
  }
  // Lawn, then the road running to the vanishing point.
  let ground = smoothstep(vp.y - pxH, vp.y + pxH, scr.y);
  let blades = vnoise(vec2<f32>(p.x * 170.0, scr.y * 40.0));
  col = mix(col, vec3<f32>(0.014, 0.045, 0.026) * (0.5 + blades), ground);
  let dep = max(scr.y - vp.y, 1e-4);
  let lane = (p.x - vp.x) / dep;
  let aa = 2.0 * pxH / dep;
  let road = smoothstep(-2.3 - aa, -2.3 + aa, lane) * (1.0 - smoothstep(1.4 - aa, 1.4 + aa, lane)) * ground;
  let tar = 0.6 + 0.5 * vnoise(vec2<f32>(lane * 60.0, 9.0 / dep));
  col = mix(col, vec3<f32>(0.035, 0.036, 0.048) * tar, road);
  let curb = gauss(lane + 2.36, 0.05) * ground;
  col = mix(col, vec3<f32>(0.12, 0.115, 0.12), curb * 0.8);
  let dash = gauss(lane + 0.45, 0.035) * step(0.5, fract(0.5 / dep)) * ground;
  col = mix(col, vec3<f32>(0.24, 0.19, 0.06), dash * 0.8);
  let who = castCover(p, 0.52 * aspect, 0.86, t, pxH);
  return vec4<f32>(mix(col, vec3<f32>(0.009, 0.009, 0.016), who), road * (1.0 - who));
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

  let reach = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let warmth = clamp(u.zoom_params.z, 0.0, 1.0);
  let bassE = mix(clamp(st1.x, 0.0, 1.5), bass, 0.2);
  let trebE = mix(clamp(st1.y, 0.0, 1.5), treble, 0.25);
  let play = playEase(clamp(st1.z, 0.0, 1.0), max(bass, max(mids, treble)));
  let state1 = vec4<f32>(bassE, trebE, play, 1.0);

  // ── Hits: up to four clicks, and one softer hit from the segment.
  let segAge = (segmentPhase(t, SEGMENT_10S, 0.0) - 0.7) * SEGMENT_10S;
  let drop = clamp(max(dropFromClicks(t, 0.02, 0.7), 0.55 * dropEnvelope(segAge, 0.02, 0.7)), 0.0, 1.0);
  var ring = 0.55 * twang(segAge);
  var snapAge = select(99.0, segAge, segAge >= 0.0);
  if (clicks > 0u) {
    let age = t - u.ripples[clicks - 1u].z;
    // The newest snap owns the flag.
    if (u.ripples[clicks - 1u].z > 0.0 && age >= 0.0 && (segAge < 0.0 || age < segAge)) {
      ring = twang(age);
      snapAge = age;
    }
  }
  // What wakes the second-pass ideas. All three are exactly 0 at rest.
  let grip = smoothstep(0.03, 0.7, hold);
  let hit = dropFromClicks(t, 0.02, 0.7);

  // ── The flag is a mirror. At rest it throws the beam down the street;
  // tipped by a, it swings the streak by 2a, so half the turn aims it.
  let front = vec2<f32>(0.17 * aspect, 0.66);
  let hinge = front + BOX_E * 0.32 + vec2<f32>(BOX_R, 0.002);
  let rest = 0.1;
  let toPtr = ptr - platePos(hinge, 0.0);
  let want = clamp(atan2(toPtr.y, max(toPtr.x, 0.09)), -1.0, 1.0);
  let tremor = trebE * (0.016 * sin(t * 27.0) + 0.011 * sin(t * 41.0 + 1.3));
  let tilt = 0.5 * (want - rest) + tremor;
  let flagA = clamp(tilt + 0.6 * ring, -1.1, 1.1);
  let plate = platePos(hinge, flagA);
  let aim = rest + 2.0 * tilt + 0.16 * ring;
  let dir = vec2<f32>(cos(aim), sin(aim));

  // ── Beam in, from the backyard behind the house.
  let gain = power * (0.9 + 0.35 * bassE) * (1.0 + 0.7 * drop + 0.5 * hold);
  let muzzle = vec2<f32>(-0.03, 0.2);
  let inv = plate - muzzle;
  let inLen = max(length(inv), 1e-3);
  let inDir = inv / inLen;
  let ir = p - muzzle;
  let inAlong = dot(ir, inDir);
  let inSide = ir.x * inDir.y - ir.y * inDir.x;
  let air = 0.6 + 0.6 * vnoise(p * vec2<f32>(9.0, 14.0) + vec2<f32>(-t * 0.35, t * 0.1));
  let inOn = smoothstep(inLen + 0.002, inLen - 0.002, inAlong);
  let beamIn = (gauss(inSide, 0.0017) + 0.1 * exp(-abs(inSide) / 0.009)) * inOn * air;

  // ── Streak out. Thin, long, and only as solid as what it lands on.
  let rel = p - plate;
  let along = dot(rel, dir);
  let side = rel.x * dir.y - rel.y * dir.x;
  let far = max(along, 0.0);
  let len = mix(0.18, 1.5, reach) * (1.0 + 0.55 * bassE + 0.25 * drop);
  let w = (0.0014 + 0.0016 * far) * mix(1.0, 0.7, hold);
  let carry = exp(-1.7 * far / len) * smoothstep(0.0, 0.006, along);
  // Asphalt grain: flecks fixed to the ground, lit as the streak crosses.
  let cell = p * vec2<f32>(150.0, 260.0);
  let fleck = hash21(cell);
  let grit = smoothstep(0.55, 1.0, fleck) * (0.5 + 0.5 * sin(t * (1.5 + 3.0 * fleck) + fleck * 60.0));
  let onRoad = smoothstep(0.56, 0.68, scr.y);
  let core = gauss(side, w) * mix(1.0, 0.45 + 1.5 * grit, 0.75 * onRoad);
  let halo = 0.13 * exp(-abs(side) / (0.007 + 0.012 * far));
  var streak = (core + halo) * carry;
  // Wet road: the streak again, mirrored in the tarmac and smeared.
  let my = vec2<f32>(p.x, 2.0 * 0.66 - p.y) - plate;
  let mAlong = dot(my, dir);
  let mSide = my.x * dir.y - my.y * dir.x;
  let ripple = 0.004 * (vnoise(vec2<f32>(p.x * 30.0, p.y * 120.0 + t * 0.6)) - 0.5);
  let wet = gauss(mSide + ripple, 0.007) * exp(-1.7 * max(mAlong, 0.0) / len) * smoothstep(0.0, 0.05, mAlong) * smoothstep(0.66, 0.7, scr.y);

  // ── Glint: a packet of light fired down the streak by every snap.
  var glint = 0.0;
  for (var k = 0u; k < 5u; k++) {
    var age = segAge;
    var amp = 0.55;
    if (k < 4u) {
      if (k >= clicks) {
        continue;
      }
      let start = u.ripples[clicks - 1u - k].z;
      age = select(-1.0, t - start, start > 0.0);
      amp = 1.0;
    }
    if (age < 0.0 || age > 1.4) {
      continue;
    }
    let head = age * 1.9;
    let tail = exp(min(along - head, 0.0) * 16.0) * smoothstep(head + 0.012, head - 0.004, along);
    glint += amp * tail * (gauss(side, w * 1.7) + 0.3 * exp(-abs(side) / 0.012)) * smoothstep(0.0, 0.01, along) * exp(-1.4 * age) * smoothstep(1.4, 1.1, age);
  }

  let scene = street(scr, aspect, t, pxH);
  let tarmac = select(scene.a, 0.7, hasSource);
  let ground = smoothstep(0.66, 0.7, scr.y) * tarmac;

  // ── Second pass 3, held facets: the held streak rakes the road, and only
  // the stones tilted to its angle answer. A sweep fires different ones.
  var spark = 0.0;
  if (grip > 0.0) {
    let rake = exp(-abs(side) / 0.05) * carry + 0.8 * exp(-abs(mSide) / 0.045) * exp(-1.2 * max(mAlong, 0.0) / len) * step(0.0, mAlong);
    spark = facets(p, vec2<f32>(0.84 * aspect, 0.55), aim, pxH) * rake * grip * tarmac * smoothstep(0.58, 0.66, scr.y);
  }

  // ── Second pass 4, road packet: the double of every packet runs down the
  // wet road under the streak and lights the tar it passes. The segment's own
  // packet has one only while music plays. Its track is flatter than the
  // mirrored streak, so it stays on the tarmac: nothing here is above the road.
  let track = -clamp(0.45 * aim, -0.3, 0.13);
  let td = vec2<f32>(cos(track), sin(track));
  let rp = p - vec2<f32>(plate.x, 1.32 - plate.y);
  let rAlong = dot(rp, td);
  let rSide = rp.x * td.y - rp.y * td.x + 2.0 * ripple;
  let stones = 0.25 + 1.1 * vnoise(p * vec2<f32>(190.0, 480.0));
  var skim = 0.0;
  for (var k = 0u; k < 5u; k++) {
    var age = segAge;
    var amp = 0.55 * play;
    if (k < 4u) {
      if (k >= clicks) {
        continue;
      }
      let start = u.ripples[clicks - 1u - k].z;
      age = select(-1.0, t - start, start > 0.0);
      amp = 1.0;
    }
    if (amp <= 0.0 || age < 0.0 || age > 1.6 || ground <= 0.0) {
      continue;
    }
    let head = age * 1.5;
    let back = rAlong - head;
    let tail = exp(min(back, 0.0) * 9.0) * smoothstep(0.014, -0.006, back) * smoothstep(0.0, 0.03, rAlong);
    let smear = gauss(rSide, 0.0075) * (0.35 + 1.2 * grit) + 0.16 * exp(-abs(rSide) / 0.022);
    let pool = exp(-back * back / 0.0055 - rSide * rSide / 0.0016) * stones;
    skim += amp * (tail * smear + 0.55 * pool) * exp(-1.2 * age) * smoothstep(1.6, 1.2, age);
  }
  skim *= ground;

  // ── Star where the beam meets the flag.
  let sr = length(rel);
  let arms = exp(-abs(rel.x) / 0.0016 - abs(rel.y) / 0.03) + exp(-abs(rel.y) / 0.0016 - abs(rel.x) / 0.05);
  let star = gauss(sr, 0.007) * 1.6 + 0.16 * exp(-sr / 0.02) + arms * (0.35 + 1.6 * drop);

  // ── Afterglow: the streak leaves light in A, carried down the street.
  var past = vec3<f32>(0.0);
  if (inited) {
    let flow = dir * dimsF.y * 0.0011;
    past = histLerp(vec2<f32>(coord) + 0.5 - vec2<f32>(flow.x, select(-flow.y, flow.y, hasSource)), dimsI);
  }
  let feed = (CYAN * streak * 0.1 + mix(CYAN, vec3<f32>(1.0), 0.4) * glint * 0.3) * gain;
  var kept = min(past * 0.93 + feed, vec3<f32>(HIST_CAP));
  if (skim + spark > 0.0) {
    kept = min(kept + mix(CYAN, vec3<f32>(1.0), 0.4) * (skim * 0.12 + spark * 0.5) * gain, vec3<f32>(HIST_CAP));
  }
  var stored = vec4<f32>(kept, 1.0);

  // ── Picture.
  var src = vec4<f32>(scene.rgb, 1.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  }
  let sheen = wet * (0.2 + 0.8 * grit) * tarmac;
  var base = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Porchlight, up and to the left, breathing slowly.
  let warmC = vec3<f32>(1.0, 0.56, 0.2);
  let porch = vec2<f32>(0.03 * aspect, 0.3);
  let glow = warmth * (0.93 + 0.07 * sin(t * 1.7) + 0.35 * mids);
  let pd = length(p - porch);
  var warm = warmC * glow * (0.3 * exp(-pd * 3.4) + 1.2 * gauss(pd, 0.014)) * (0.4 + 1.2 * luma(base) + 0.4 * onRoad);

  // ── Mailbox: post, then the loaf traced back from its front face.
  var solid = 0.0;
  let pq = p - front - BOX_E * 0.5;
  let post = cover(sdBox(pq - vec2<f32>(0.0, 0.24), vec2<f32>(0.017, 0.19)), pxH);
  let woodG = 0.6 + 0.6 * vnoise(vec2<f32>(pq.x * 260.0, pq.y * 14.0));
  base = mix(base, vec3<f32>(0.055, 0.038, 0.027) * woodG * (1.0 + 2.0 * glow * smoothstep(0.012, -0.017, pq.x)), post);
  solid = max(solid, post);
  let bq = p - front;
  let eLen = length(BOX_E);
  var metalSpec = vec3<f32>(0.0);
  if (bq.x > -0.07 && bq.x < 0.23 && bq.y > -0.12 && bq.y < 0.08) {
    var s = 0.0;
    var near = 9.0;
    for (var i = 0; i < 16; i++) {
      let d = loaf(bq - BOX_E * s);
      near = min(near, d);
      if (d < 0.0002 || s >= 1.0) {
        break;
      }
      s = min(s + d / eLen, 1.0);
    }
    let body = cover(near, pxH);
    let q = bq - BOX_E * s;
    let faceOn = 1.0 - smoothstep(0.0, 0.02, s);
    // Side and dome normals; the walls below the dome face straight out.
    let nr = select(vec2<f32>(sign(q.x), 0.0), q / max(length(q), 1e-4), q.y < 0.0);
    let n = normalize(mix(vec3<f32>(nr, 0.45), vec3<f32>(0.0, 0.0, 1.0), faceOn));
    let toP = normalize(vec3<f32>(porch - p, 0.35));
    let brushed = 0.75 + 0.5 * vnoise(vec2<f32>(s * 7.0, mix(atan2(q.y, q.x) * 55.0, q.y * 420.0, faceOn)));
    let diff = max(dot(n, toP), 0.0);
    let hv = normalize(toP + vec3<f32>(0.0, 0.0, 1.0));
    let spec = pow(max(dot(n, hv), 0.0), 26.0) * brushed;
    var metal = vec3<f32>(0.075, 0.08, 0.095) * brushed * (0.5 + 0.7 * max(-n.y, 0.0));
    metal += warmC * glow * diff * 0.42;
    // Door seam and latch on the front.
    let seam = gauss(loaf(q) + 0.007, 0.0014) * faceOn + gauss(s - 0.07, 0.008) * (1.0 - faceOn);
    metal *= 1.0 - 0.6 * seam;
    metal = mix(metal, vec3<f32>(0.2, 0.17, 0.12), cover(sdBox(q - vec2<f32>(0.0, -0.036), vec2<f32>(0.004, 0.008)), pxH) * faceOn);
    base = mix(base, metal, body);
    warm = mix(warm, warmC * glow * spec * 3.4, body);
    // The flag's laser spills cyan down the dome.
    let spill = exp(-length(p - plate) * 13.0);
    metalSpec = CYAN * gain * body * spill * (0.3 + 1.3 * pow(max(dot(n, normalize(vec3<f32>(plate - p, 0.12))), 0.0), 5.0)) * brushed;

    // ── Second pass 1, dew: beads on the dome, each a lens with a pin of
    // porchlight on the lamp side and a warm crescent on the far side.
    let wetLid = smoothstep(0.05, 0.9, play) * body * (1.0 - faceOn);
    if (wetLid > 0.0) {
      let dew = lidDew(q, s, normalize(porch - p), normalize(plate - p + vec2<f32>(0.0, 1e-4)), snapAge, smoothstep(0.05, 0.9, play), pxH) * wetLid;
      base = mix(base, base * 0.55, 0.8 * dew.w);
      warm += warmC * glow * (dew.x * 3.6 + dew.y * 1.2);
      metalSpec += mix(CYAN, vec3<f32>(1.0), 0.5) * gain * spill * dew.z * (1.6 + 2.0 * trebE);
    }
    // ── Second pass 2, house number: brass numerals that only the laser
    // finds. The sheen slides along them as the flag tips.
    let wake = clamp(0.6 * play + 0.8 * grip + hit, 0.0, 1.4) * body * (1.0 - faceOn);
    if (wake > 0.0 && q.x > 0.0 && q.y > 0.0) {
      let run = s * eLen;
      let num = numerals(vec2<f32>(run - 0.075, q.y - 0.009) / 0.036) * 0.036;
      let ink = cover(num - 0.0019, pxH);
      let sheen = 0.35 + 1.1 * gauss(run - 0.11 - 0.14 * flagA, 0.03);
      let near = 0.45 * exp(-length(p - plate) * 7.0) + 1.6 * exp(-abs(side) / 0.045) * carry;
      base = mix(base, vec3<f32>(0.2, 0.14, 0.05), 0.5 * ink * min(wake, 1.0));
      metalSpec += mix(CYAN, vec3<f32>(1.0, 0.86, 0.5), 0.45) * ink * sheen * near * wake * gain * 2.4;
    }
    solid = max(solid, body);
  }

  // ── Flag: arm and plate, in the flag's own axes.
  let fr = p - hinge;
  let ax = vec2<f32>(cos(flagA), sin(flagA));
  let up = vec2<f32>(sin(flagA), -cos(flagA));
  let fq = vec2<f32>(dot(fr, ax), dot(fr, up));
  let arm = sdCapsule(fq, vec2<f32>(0.0), vec2<f32>(0.0, FLAG_L), 0.0038);
  let flagD = min(arm, sdBox(fq - vec2<f32>(0.021, FLAG_L - 0.02), vec2<f32>(0.021, 0.017)) - 0.003);
  let flagC = cover(flagD, pxH);
  let edgeL = smoothstep(-0.004, 0.0, flagD);
  let red = vec3<f32>(0.5, 0.025, 0.02) * (0.55 + 0.45 * edgeL + 0.7 * glow * smoothstep(0.05, -0.01, fq.x));
  base = mix(base, red, flagC);
  let flagLit = flagC * gain * (vec3<f32>(1.0, 0.25, 0.3) * 0.5 * exp(-sr / 0.03) + CYAN * edgeL * 0.35);
  solid = max(solid, flagC);

  // ── Light. The streak shows more on what it can glance off.
  let land = 0.6 + 0.7 * smoothstep(0.03, 0.5, luma(src.rgb));
  let white = vec3<f32>(0.75, 0.97, 1.0);
  let hot = mix(CYAN, white, 0.55 * smoothstep(0.35, 1.0, core * carry));
  let front0 = 1.0 - solid;
  var road = vec3<f32>(0.0);
  if (skim + spark > 0.0) {
    road = (mix(CYAN, white, 0.6) * skim * 1.5 + white * spark * 3.2) * gain * front0;
  }
  let emissive = clamp(CYAN * beamIn * gain * 1.1 * mix(1.0, 0.25, solid)
    + (hot * streak * 1.9 * land + CYAN * sheen * land) * gain * mix(1.0, 0.35, solid)
    + white * glint * gain * 3.0
    + mix(CYAN, white, 0.5) * star * gain * 1.5
    + kept * 0.55 * front0 * land
    + warm + metalSpec + flagLit + road, vec3<f32>(0.0), vec3<f32>(8.0));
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
