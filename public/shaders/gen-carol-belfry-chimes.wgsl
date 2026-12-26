// ═══════════════════════════════════════════════════════════════════
//  Carol Belfry Chimes
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-26
//  Ideas: five bronze bells behind three stone arches, each a real pendulum with a
//         clapper of its own, so a note sounds when the swinging bell meets its clapper
//         and at no other time; every strike shakes the air at the lip, and the wave
//         field carries it out as concentric bronze rings that cross, beat and fade;
//         the moon hangs behind the bells and its light is marched through the arches,
//         so each swing sweeps dark lanes through the snowy shafts; a struck bell
//         glows along the four meridians of its hum note; each strike shakes frost off
//         the lip, which rolls into a pair of eddies; candlelight from the church below
//         lies in lancet pools on the lowest stones; a hand brushed over a bell damps
//         it and wakes its overtones; a click's peal climbs the moulding wires
//  A packing: raw state, never tone-mapped. Rows 1 and up: r = wave height,
//         g = wave velocity per second, b = bronze afterglow 0..1, a = shaft light 0..1
//         (averaged over frames, which removes the march noise).
//         Row 0 = state: 0 = (fract time, magic, last pointer x, y),
//         1 = (eased bass, mids, treble, slow bass level),
//         2 + i = (bell angle, speed, clapper angle, clapper speed),
//         7 + i = (ring energy 0..2, seconds since the strike 0..8, side struck, pointer grip),
//         12 + i and 17 + i = newest and older frost puff (age 0..8, strength, side,
//         bell angle at the strike), 22 + i = (overtone energy 0..1, place touched round
//         the bell -1.6..1.6, place touched down the bell 0..1, 0).
// ═══════════════════════════════════════════════════════════════════
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom), shrunk to fit on a narrow frame. Pointer and clicks come from
//  _gen_pointer.wgsl.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const CB_TAU: f32 = 6.28318530718;
const CB_MAGIC: f32 = 21.625;
const CB_BELLS: i32 = 5;
const CB_CLICKS: u32 = 4u;
const CB_FRONT: f32 = 0.85;            // speed of the click's peal wave, frame heights / s
const CB_SOUND: f32 = 0.30;            // speed of the bronze rings, frame heights / s
const CB_GAP: f32 = 0.25;              // clapper play inside the bell, radians
const CB_TALL: f32 = 1.72;             // bell height in lip radii
const CB_NECK: f32 = 0.20;             // pivot to crown in lip radii
const CB_PUFF: f32 = 1.8;              // life of a frost puff, seconds
const CB_SILL: f32 = -0.335;
const CB_MOON: vec2<f32> = vec2<f32>(0.158, 0.028);
const CB_LAMP: vec2<f32> = vec2<f32>(-0.262, -0.262);
const CB_BRONZE: vec3<f32> = vec3<f32>(1.0, 0.56, 0.22);
const CB_SILVER: vec3<f32> = vec3<f32>(0.62, 0.78, 1.0);
// Tenor in the middle, two trebles beside it, one bell in each side lancet.
const CB_PIVOT: array<vec2<f32>, 5> = array<vec2<f32>, 5>(vec2<f32>(0.0, 0.196), vec2<f32>(-0.238, 0.190), vec2<f32>(0.246, 0.190), vec2<f32>(-0.662, 0.156), vec2<f32>(0.662, 0.156));
const CB_RAD: array<f32, 5> = array<f32, 5>(0.142, 0.082, 0.074, 0.088, 0.080);
const CB_RATE: array<f32, 5> = array<f32, 5>(2.35, 2.95, 3.12, 2.78, 2.86);   // swing, radians / s
const CB_ORDER: array<f32, 5> = array<f32, 5>(4.0, 2.0, 0.0, 3.0, 1.0);       // place in a peal, high to low

fn cbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn cbHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn cbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = cbHash(i);
  let b = cbHash(i + vec2<f32>(1.0, 0.0));
  let c = cbHash(i + vec2<f32>(0.0, 1.0));
  let d = cbHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn cbState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

fn cbField(q: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(q, vec2<i32>(0, 1), dims - 1), 0);
}

// ── Architecture ────────────────────────────────────────────────────
// A pointed opening: two arcs that meet over the springline, straight jambs below.
fn cbLancet(q: vec2<f32>, w: f32, k: f32, spring: f32) -> f32 {
  let head = length(vec2<f32>(abs(q.x) + k, q.y - spring)) - (w + k);
  let jamb = abs(q.x) - w;
  return max(select(jamb, head, q.y > spring), CB_SILL - q.y);
}

// Distance to the nearest of the three openings, negative inside. y = which one.
fn cbArches(p: vec2<f32>) -> vec2<f32> {
  let a = cbLancet(p, 0.365, 0.10, 0.0);
  let b = cbLancet(vec2<f32>(abs(p.x) - 0.662, p.y), 0.138, 0.07, 0.135);
  return select(vec2<f32>(b, 1.0), vec2<f32>(a, 0.0), a < b);
}

// The oak beams the bells hang from.
fn cbBeam(p: vec2<f32>) -> f32 {
  let mid = max(abs(p.y - 0.196) - 0.021, abs(p.x) - 0.40);
  let side = max(abs(p.y - 0.156) - 0.016, abs(abs(p.x) - 0.662) - 0.16);
  return min(mid, side);
}

// ── Bells ───────────────────────────────────────────────────────────
struct Bell {
  pivot: vec2<f32>,
  r: f32,
  dir: vec2<f32>,      // cos, sin of the swing
  clap: vec2<f32>,     // clapper ball
  ring: vec4<f32>,
}

// Half width of the bell at depth v below the crown (0..1), in lip radii.
fn cbProfile(v: f32) -> f32 {
  let s = clamp(v, 0.0, 1.0);
  let k = 1.0 - min(s / 0.13, 1.0);
  return 0.56 * sqrt(max(1.0 - k * k, 0.0)) + 0.05 * s + 0.39 * pow(s, 3.6);
}

// Into the bell's own frame: pivot at the origin, crown above lip, in lip radii.
fn cbLocal(p: vec2<f32>, b: Bell) -> vec2<f32> {
  let q = (p - b.pivot) / b.r;
  return vec2<f32>(q.x * b.dir.x + q.y * b.dir.y, q.y * b.dir.x - q.x * b.dir.y);
}

fn cbBellD(q: vec2<f32>) -> f32 {
  let v = (-q.y - CB_NECK) / CB_TALL;
  let out = max(-v, v - 1.0) * CB_TALL;
  return max((abs(q.x) - cbProfile(v)) * 0.85, out);
}

// How much of the moon's light gets through at p: 1 in an open arch, 0 behind stone, oak or bronze.
fn cbOpen(p: vec2<f32>, bells: ptr<function, array<Bell, 5>>) -> f32 {
  var d = -max(cbArches(p).x + 0.02, -cbBeam(p));
  for (var i = 0; i < CB_BELLS; i++) {
    let b = (*bells)[i];
    let to = p - b.pivot;
    if (dot(to, to) > b.r * b.r * 4.9) { continue; }
    d = min(d, cbBellD(cbLocal(p, b)) * b.r);
  }
  return smoothstep(-0.004, 0.006, d);
}

// ── Outside: midnight, the moon, a village under snow ───────────────
fn cbVillage(p: vec2<f32>, t: f32, drift: f32) -> vec4<f32> {
  // rgb, and how solid (the moon shines through none of it).
  var out = vec4<f32>(0.0);
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let sc = 7.0 - 1.9 * fk;
    let x = p.x + drift * (0.3 + 0.35 * fk) + fk * 0.31;
    let base = -0.165 - 0.052 * fk + 0.022 * sin(x * 4.1 + fk * 2.3) + 0.008 * sin(x * 11.0);
    let g = x * sc + 20.0;
    let id = floor(g);
    let h = cbHash(vec2<f32>(id, fk + 3.0));
    let h2 = cbHash(vec2<f32>(id, fk + 9.0));
    let u1 = (fract(g) - 0.5) / sc;
    var top = base;
    var roof = 0.0;
    var win = 0.0;
    if (h < 0.52) {
      // A gabled house with snow on the roof and a light left on.
      let w = (0.28 + 0.12 * h2) / sc;
      let wall = base + 0.020 + 0.020 * h2 + 0.006 * fk;
      let gable = wall + (w * 1.12 - abs(u1)) * 0.95;
      if (abs(u1) < w * 1.12) {
        top = max(top, gable);
        roof = smoothstep(0.016, 0.004, gable - p.y);
      }
      let c = vec2<f32>(abs(u1) - w * 0.45, p.y - wall + 0.008);
      win = smoothstep(0.0052, 0.0036, max(abs(c.x), abs(c.y) * 0.72)) * step(0.35, cbHash(vec2<f32>(id + sign(u1) * 0.25, 5.0)));
    } else {
      // Firs, laden.
      let tall = 0.07 + 0.07 * h2 + 0.012 * fk;
      let bough = 0.007 * (1.0 - abs(fract((p.y - base) * 62.0) * 2.0 - 1.0));
      let fir = base + tall - (abs(u1) + bough * 0.5) * (3.6 + h2);
      if (fir > base) {
        top = fir;
        roof = 0.35 * smoothstep(0.02, 0.0, fir - p.y) * step(0.5, fract((p.y - base) * 62.0));
      }
    }
    let m = smoothstep(-0.0018, 0.0018, top - p.y);
    let snow = max(roof, smoothstep(0.004, -0.004, p.y - base));
    let lit = 0.35 + 0.65 * smoothstep(0.7, 0.0, abs(p.x - CB_MOON.x));
    let near = vec3<f32>(0.030, 0.045, 0.092) * (1.0 - 0.22 * fk);
    var c = mix(near * 0.30, near * 1.9 * lit + vec3<f32>(0.010, 0.012, 0.02), snow);
    c += CB_SILVER * roof * lit * 0.075;
    let tw = 0.82 + 0.18 * sin(t * (0.7 + h) + id * 3.0);
    c += vec3<f32>(1.0, 0.50, 0.15) * win * 1.6 * tw;
    out = mix(out, vec4<f32>(c, 1.0), m);
  }
  return out;
}

fn cbSky(p: vec2<f32>, t: f32, drift: f32) -> vec4<f32> {
  let to = p - CB_MOON;
  let d = length(to);
  var c = mix(vec3<f32>(0.016, 0.029, 0.078), vec3<f32>(0.0025, 0.005, 0.020), smoothstep(-0.2, 0.42, p.y));
  c += vec3<f32>(0.055, 0.085, 0.16) * exp(-d * 5.2) + vec3<f32>(0.20, 0.24, 0.32) * exp(-d * 17.0);
  // Thin cloud crossing the moon, bright where it is thin.
  let q = p * vec2<f32>(2.4, 6.0) + vec2<f32>(t * 0.018, 0.0);
  let cloud = smoothstep(0.42, 0.86, 0.6 * cbNoise(q) + 0.4 * cbNoise(q * 2.7 + 5.0));
  let star = p * 46.0;
  let sid = floor(star);
  let sh = cbHash(sid);
  let sd = length(fract(star) - 0.25 - 0.5 * vec2<f32>(sh, cbHash(sid + 7.0)));
  c += vec3<f32>(0.75, 0.86, 1.0) * step(0.80, sh) * smoothstep(0.075, 0.0, sd) * (0.35 + 0.35 * sin(t * (0.8 + sh * 2.0) + sh * 60.0)) * (1.0 - cloud) * smoothstep(0.12, 0.3, d);
  c += CB_SILVER * cloud * (0.012 + 0.13 * exp(-d * 6.0));
  // The moon itself, seas and all.
  let r = 0.062;
  let disc = smoothstep(r + 0.0015, r - 0.0015, d);
  let seas = 0.62 * cbNoise(to * 38.0 + 3.0) + 0.38 * cbNoise(to * 90.0);
  c = mix(c, vec3<f32>(1.0, 0.97, 0.88) * (1.65 - 0.95 * smoothstep(0.35, 0.75, seas)) * (0.75 + 0.25 * sqrt(max(1.0 - d * d / (r * r), 0.0))) * (1.0 - 0.45 * cloud), disc);
  let v = cbVillage(p, t, drift);
  return vec4<f32>(mix(c, v.rgb, v.a), v.a);
}

// ── Stone ───────────────────────────────────────────────────────────
struct Stone {
  tone: f32,
  n: vec2<f32>,        // slope of the face
  joint: f32,
}

fn cbBlock(q: vec2<f32>, size: vec2<f32>, seed: f32) -> Stone {
  let row = floor(q.y / size.y);
  let shift = 0.5 * (row - 2.0 * floor(row * 0.5)) + 0.22 * (cbHash(vec2<f32>(row, seed)) - 0.5);
  let gx = q.x / size.x + shift;
  let id = vec2<f32>(floor(gx), row + seed * 31.0);
  let f = vec2<f32>(fract(gx), fract(q.y / size.y)) - 0.5;
  let e = (0.5 - abs(f)) * size;
  // Worn arrises: the edge wanders a little.
  let edge = min(e.x, e.y) - 0.0018 * cbNoise(q * 60.0);
  let h = cbHash(id);
  let bevel = smoothstep(0.008, 0.0015, edge);
  let dir = select(vec2<f32>(0.0, sign(f.y)), vec2<f32>(sign(f.x), 0.0), e.x < e.y);
  let pit = vec2<f32>(cbNoise(q * 95.0 + 3.0), cbNoise(q * 95.0 + 11.0)) - 0.5;
  let broad = vec2<f32>(cbNoise(q * 26.0), cbNoise(q * 26.0 + 9.0)) - 0.5;
  let tilt = (vec2<f32>(h, cbHash(id + 5.0)) - 0.5) * 0.30;
  return Stone(0.72 + 0.5 * h, dir * bevel * 0.9 + pit * 0.55 + broad * 0.55 + tilt, smoothstep(0.0026, 0.0006, edge));
}

// ── A small wreath on each pier ─────────────────────────────────────
fn cbWreath(q0: vec2<f32>, t: f32) -> vec4<f32> {
  let q = q0 / 0.056;
  let r = length(q);
  if (r > 1.75) { return vec4<f32>(0.0); }
  let a = select(atan2(q.y, q.x), 0.0, r < 1e-4);
  let tuft = 0.5 + 0.5 * sin(a * 23.0 + r * 9.0);
  let needle = cbNoise(vec2<f32>(a * 19.0 + r * 5.0, r * 11.0));
  let band = abs(r - 0.92) - 0.30 - 0.13 * needle * tuft;
  let m = smoothstep(0.05, -0.05, band);
  var c = mix(vec3<f32>(0.004, 0.020, 0.012), vec3<f32>(0.030, 0.095, 0.045), needle * (0.4 + 0.6 * tuft));
  c += vec3<f32>(0.22, 0.27, 0.36) * smoothstep(0.62, 0.9, needle + 0.35 * q.y) * step(0.0, q.y + 0.7);
  // Berries, then the bow.
  let ba = (fract(a / CB_TAU * 9.0) - 0.5) * CB_TAU / 9.0 * r;
  let bd = length(vec2<f32>(ba, r - 0.92 - 0.12 * sin(floor(a / CB_TAU * 9.0 + 0.0001) * 2.4))) / 0.105;
  c = mix(c, vec3<f32>(0.42, 0.018, 0.022) * (1.25 - 0.8 * bd * bd) + vec3<f32>(0.4, 0.35, 0.3) * smoothstep(0.45, 0.1, length(vec2<f32>(ba, r - 1.0) / 0.105)), smoothstep(1.0, 0.85, bd));
  var out = vec4<f32>(c, m);
  let b = q - vec2<f32>(0.0, -0.90);
  let loops = length(vec2<f32>(abs(b.x) - 0.33, b.y - 0.10 - 0.35 * abs(b.x)) / vec2<f32>(0.34, 0.20)) - 1.0;
  let tails = max(abs(abs(b.x) - 0.16 + 0.42 * (b.y)) - 0.085, max(b.y, -0.62 - b.y - 0.10 * abs(b.x)));
  let bow = min(min(loops * 0.22, tails), length(b) - 0.12);
  let sheen = 0.45 + 0.55 * smoothstep(-0.10, 0.28, b.y + 0.12 * sin(b.x * 18.0));
  out = mix(out, vec4<f32>(vec3<f32>(0.46, 0.020, 0.030) * sheen, 1.0), smoothstep(0.035, -0.02, bow));
  return out;
}

// Frost shaken off a lip: two eddies turning against each other, sinking and thinning.
// x = density, y = grains that catch the light.
fn cbFrost(p: vec2<f32>, i: i32, f: vec4<f32>) -> vec2<f32> {
  let a = f.x;
  if (f.y <= 0.0 || a >= CB_PUFF) { return vec2<f32>(0.0); }
  let r = CB_RAD[i];
  let ax = vec2<f32>(cos(f.w), sin(f.w));
  let lip = CB_PIVOT[i] + r * (CB_NECK + CB_TALL * 0.94) * vec2<f32>(ax.y, -ax.x) + ax * f.z * r * 0.96;
  let slow = 1.0 - exp(-2.2 * a);
  let c = lip + vec2<f32>(f.z * (0.045 + 0.55 * r) * slow, 0.010 - 0.030 * a - 0.026 * a * a);
  let size = 0.012 + 0.10 * r + (0.026 + 0.16 * r) * (1.0 - exp(-1.5 * a));
  let v = (p - c) / size;
  if (dot(v, v) > 9.0) { return vec2<f32>(0.0); }
  var out = vec2<f32>(0.0);
  for (var e = 0; e < 2; e++) {
    let s = f32(e) * 2.0 - 1.0;
    let w = v - vec2<f32>(0.0, 0.62 * s);
    let rr = dot(w, w);
    // Wound up tighter toward the middle, so the powder is drawn out into a spiral.
    let ang = -s * f.z * 3.4 * (1.0 - exp(-1.3 * a)) / (0.55 + 1.1 * rr);
    let ca = cos(ang);
    let sa = sin(ang);
    let q = vec2<f32>(w.x * ca - w.y * sa, w.x * sa + w.y * ca) + vec2<f32>(f32(i) * 7.0, 11.0 * s);
    let wisp = 0.66 * cbNoise(q * vec2<f32>(1.2, 2.3)) + 0.34 * cbNoise(q * vec2<f32>(3.4, 5.6));
    let body = exp(-rr * 1.25);
    out.x += smoothstep(0.30, 0.85, wisp) * body;
    let g = q * 7.0;
    let id = floor(g);
    let h = cbHash(id + 51.0);
    let d = length(fract(g) - 0.3 - 0.4 * vec2<f32>(h, cbHash(id + 77.0)));
    out.y += step(0.62, h) * smoothstep(0.24, 0.05, d) * body * pow(0.5 + 0.5 * sin(a * (5.0 + 6.0 * h) + h * 50.0), 3.0);
  }
  return out * min(f.y, 1.4) * smoothstep(0.0, 0.07, a) * smoothstep(CB_PUFF, 0.45, a);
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
  let zoom = max(1.0, 0.43 / (0.5 * aspect));          // a narrow frame steps back from the arch
  let toP = vec2<f32>(aspect, 1.0) * zoom;
  let px = zoom / dimsF.y;
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let p = (suv - 0.5) * toP;
  let t = u.config.x;

  let swingP = clamp(u.zoom_params.x, 0.0, 1.0);
  let resP = clamp(u.zoom_params.y, 0.0, 1.0);
  let shaftP = clamp(u.zoom_params.z, 0.0, 1.0);
  let snowP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let pointer = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * toP;
  let nClicks = min(u32(u.config.y), 50u);

  let s0 = cbState(0);
  let live = abs(s0.y - CB_MAGIC) < 0.01;
  let dtRaw = select(0.0, fract(fract(t) - s0.x + 1.0), live);
  let dt = min(dtRaw, 0.1);
  let s1 = select(vec4<f32>(0.0), clamp(cbState(1), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 2.0, 6.0), vec3<f32>(14.0, 8.0, 24.0), bands > s1.xyz)));

  // ── State row: two pendulums per bell and the moment they meet.
  if (coord.y == 0) {
    var st = vec4<f32>(0.0);
    if (coord.x == 0) {
      st = vec4<f32>(fract(t), CB_MAGIC, pointer);
    } else if (coord.x == 1) {
      st = vec4<f32>(env, s1.w + (bands.x - s1.w) * (1.0 - exp(-dt * 2.2)));
    } else if (coord.x < 2 + 5 * CB_BELLS) {
      let i = (coord.x - 2) % CB_BELLS;
      let fi = f32(i);
      let w = CB_RATE[i];
      let r = CB_RAD[i];
      let phase = t * w + fi * 1.7;
      var m = vec4<f32>(0.42 * sin(phase), 0.42 * w * cos(phase), 0.0, 0.0);
      var k = vec4<f32>(0.0, 8.0, 1.0, 0.0);
      if (live) {
        m = clamp(cbState(2 + i), vec4<f32>(-1.3, -9.0, -1.7, -14.0), vec4<f32>(1.3, 9.0, 1.7, 14.0));
        k = clamp(cbState(2 + CB_BELLS + i), vec4<f32>(0.0, 0.0, -1.0, 0.0), vec4<f32>(2.0, 8.0, 1.0, 1.0));
      }
      var puffA = vec4<f32>(8.0, 0.0, 1.0, 0.0);
      var puffB = puffA;
      var over = vec4<f32>(0.0);
      if (live) {
        puffA = clamp(cbState(2 + 2 * CB_BELLS + i), vec4<f32>(0.0, 0.0, -1.0, -1.3), vec4<f32>(8.0, 2.0, 1.0, 1.3));
        puffB = clamp(cbState(2 + 3 * CB_BELLS + i), vec4<f32>(0.0, 0.0, -1.0, -1.3), vec4<f32>(8.0, 2.0, 1.0, 1.3));
        over = clamp(cbState(2 + 4 * CB_BELLS + i), vec4<f32>(0.0, -1.6, 0.0, 0.0), vec4<f32>(1.0, 1.6, 1.0, 0.0));
      }
      puffA.x = min(puffA.x + dt, 8.0);
      puffB.x = min(puffB.x + dt, 8.0);
      k.x *= exp(-dt * mix(2.6, 0.55, resP) / (1.0 + 0.5 * env.y));
      k.y = min(k.y + dt, 8.0);
      if (dt > 0.0) {
        // Bell ringers take turns: each rope is pulled harder for a while, then rests.
        let turn = 0.5 + 0.5 * sin(t * 0.29 + CB_ORDER[i] * 1.2566);
        let reach = clamp(mix(0.04, 0.92, swingP) * (0.66 + 0.44 * turn) + 0.22 * env.x * (0.3 + swingP), 0.0, 0.88);
        // A bass hit is a pull on the rope.
        let pull = clamp((bands.x - s1.w) * 1.4 - 0.12, 0.0, 1.0) * mix(0.3, 1.3, swingP);
        m.y += select(-1.0, 1.0, m.y >= 0.0) * pull * dt * 5.5 * (0.5 + 0.5 * turn);

        // A hand brushed over the bronze: the swing is damped and the overtones wake.
        // A pointer that rests on the bell does nothing.
        let hq = cbLocal(pointer, Bell(CB_PIVOT[i], r, vec2<f32>(cos(m.x), sin(m.x)), vec2<f32>(0.0), k));
        let rub = smoothstep(0.10, -0.02, cbBellD(hq)) * clamp(length(pointer - s0.zw) / max(dtRaw, 1e-3) * 0.9 - 0.04, 0.0, 1.0);
        over.x *= exp(-dt * 2.1);
        if (rub > 0.0) {
          let hv = clamp((-hq.y - CB_NECK) / CB_TALL, 0.0, 1.0);
          let place = vec2<f32>(asin(clamp(hq.x / max(cbProfile(hv), 0.05), -1.0, 1.0)), hv);
          let ease = select(1.0, 1.0 - exp(-dt * 10.0), over.x > 0.05);
          over = vec4<f32>(max(over.x, rub), mix(over.yz, place, ease), 0.0);
        }
        m.y *= exp(-over.x * 1.9 * dt);

        // The pointer has one clapper on a string: the nearest.
        var best = 1e9;
        var mine = -1;
        for (var j = 0; j < CB_BELLS; j++) {
          let sj = cbState(2 + j);
          let len = CB_RAD[j] * (CB_NECK + CB_TALL);
          let c = CB_PIVOT[j] + len * vec2<f32>(sin(sj.z), -cos(sj.z));
          let d = distance(pointer, c);
          if (d < best) {
            best = d;
            mine = j;
          }
        }
        let grip = select(0.0, exp(-best * best / 0.05), mine == i);
        let to = pointer - CB_PIVOT[i];
        let aim = clamp(select(0.0, atan2(to.x, -to.y), dot(to, to) > 1e-6), -1.2, 1.2);
        let stroke = clamp((pointer.x - s0.z) / max(dtRaw, 1e-3), -4.0, 4.0);
        k.w = grip;

        // Peal wave: the front swings each clapper home as it passes, then the
        // ringers answer with two rounds, high bell to low.
        for (var c = 0u; c < min(nClicks, CB_CLICKS); c++) {
          let ri = nClicks - 1u - c;
          let start = u.ripples[ri].z;
          let age = t - start;
          if (start <= 0.0 || age < 0.0 || age > 5.0) { continue; }
          let cp = (genRippleUv(ri) - 0.5) * toP;
          let hang = CB_PIVOT[i] - vec2<f32>(0.0, r);
          let hit = age - distance(cp, hang) / CB_FRONT;
          if (hit >= 0.0 && hit < dtRaw + 5e-4) {
            let side = select(-1.0, 1.0, hang.x >= cp.x);
            m.y += side * 0.9;
            m.z = m.x + side * CB_GAP;
            m.w = m.y;
            k = vec4<f32>(1.8, 0.0, side, k.w);
          }
          for (var e = 0; e < 2; e++) {
            let fe = f32(e);
            let back = age - 1.7 - 1.25 * fe - 0.19 * CB_ORDER[i];
            if (back >= 0.0 && back < dtRaw + 5e-4) {
              let side = -k.z;
              m.z = m.x + side * CB_GAP;
              m.w = m.y;
              k = vec4<f32>(1.35 - 0.4 * fe, 0.0, side, k.w);
            }
          }
        }

        for (var n = 0; n < 4; n++) {
          let h = dt * 0.25;
          // The rope tops the swing up to its height and no further.
          let amp2 = m.x * m.x + m.y * m.y / (w * w);
          let feed = clamp((reach * reach - amp2) * 2.4, -1.6, 0.9) * m.y + 0.22 * sin(phase) * step(amp2, 0.02) * swingP;
          let grabBell = select(0.0, 7.0, down) * grip * (aim - m.x);
          let acc = -w * w * sin(m.x) + feed - 0.05 * m.y + grabBell;
          m.y += acc * h;
          m.x = clamp(m.x + m.y * h, -1.0, 1.0);
          // The headstock runs into its stays before the bell can go over.
          if (abs(m.x) > 0.90 && m.x * m.y > 0.0) { m.y *= 1.0 - min(h * 14.0, 0.9); }
          let wc = w * 1.32;
          let hand = grip * (select(3.5, 60.0, down) * (aim - m.z) + stroke * 26.0 - select(0.0, 7.0, down) * m.w);
          m.w += (-wc * wc * sin(m.z) - 0.35 * m.w - 0.28 * acc + hand) * h;
          m.z += m.w * h;
          let rel = m.z - m.x;
          if (abs(rel) > CB_GAP) {
            let side = sign(rel);
            let speed = (m.w - m.y) * side;
            m.z = m.x + side * CB_GAP;
            if (speed > 0.0) {
              if (speed > 0.35 && (k.y > 0.22 || k.z != side)) {
                k = vec4<f32>(clamp(0.42 + 0.36 * speed, k.x, 1.7), 0.0, side, k.w);
              }
              // Bronze on iron: a small bounce, and the bell feels it.
              m.w = m.y - side * speed * 0.38;
              m.y += side * speed * 0.03;
            }
          }
        }
      }
      // A strike sets k.y to exactly 0. The older puff has faded before it is replaced.
      if (dt > 0.0 && k.y == 0.0 && puffA.x > 0.5 * CB_PUFF) {
        puffB = puffA;
        puffA = vec4<f32>(0.0, k.x, k.z, m.x);
      }
      switch ((coord.x - 2) / CB_BELLS) {
        case 0: { st = m; }
        case 1: { st = k; }
        case 2: { st = puffA; }
        case 3: { st = puffB; }
        default: { st = over; }
      }
    }
    textureStore(dataTextureA, coord, st);
  }

  // ── This frame's bells.
  var bells: array<Bell, 5>;
  var force = 0.0;
  var bronze = 0.0;
  var spill = vec3<f32>(0.0);
  var peal = 0.0;
  var ladder: array<vec2<f32>, 5>;       // seconds since a click's peal struck this bell, strength
  for (var i = 0; i < CB_BELLS; i++) {
    let fi = f32(i);
    let m = select(vec4<f32>(0.42 * sin(t * CB_RATE[i] + fi * 1.7), 0.0, 0.0, 0.0), clamp(cbState(2 + i), vec4<f32>(-1.7), vec4<f32>(1.7)), live);
    let k = select(vec4<f32>(0.0, 8.0, 1.0, 0.0), clamp(cbState(2 + CB_BELLS + i), vec4<f32>(-1.0), vec4<f32>(8.0)), live);
    let r = CB_RAD[i];
    // A struck bell shivers for a moment.
    let ang = m.x + 0.010 * k.x * exp(-k.y * 5.0) * sin(k.y * 71.0);
    let len = r * (CB_NECK + CB_TALL + 0.08);
    let b = Bell(CB_PIVOT[i], r, vec2<f32>(cos(ang), sin(ang)), CB_PIVOT[i] + len * vec2<f32>(sin(m.z), -cos(m.z)), k);
    bells[i] = b;
    // The lip shakes the air: a bigger bell, a lower note, a longer wave.
    let lip = b.pivot + r * (CB_NECK + CB_TALL * 0.92) * vec2<f32>(b.dir.y, -b.dir.x);
    let d = length(p - lip) - r * 0.95;
    let note = CB_TAU * CB_SOUND / (0.040 + 0.20 * r);
    let shake = sin(k.y * note) * exp(-k.y * 5.0) * smoothstep(1.1, 0.7, k.y);
    force += k.x * shake * exp(-d * d / 0.00020);
    // No sound crosses the metal, so a ring leaves the lip outward only.
    bronze = max(bronze, smoothstep(-0.10 * r, -0.65 * r, d));
    let out = max(d, 0.0);
    peal += k.x * exp(-k.y * 1.1);
    ladder[i] = vec2<f32>(9.0, 0.0);
    for (var c = 0u; c < min(nClicks, CB_CLICKS); c++) {
      let ri = nClicks - 1u - c;
      let start = u.ripples[ri].z;
      let age = t - start;
      if (start <= 0.0 || age < 0.0 || age > 5.0) { continue; }
      let cp = (genRippleUv(ri) - 0.5) * toP;
      // The same three moments at which the state row strikes the bell.
      let first = age - distance(cp, CB_PIVOT[i] - vec2<f32>(0.0, r)) / CB_FRONT;
      let next1 = age - 1.7 - 0.19 * CB_ORDER[i];
      if (first >= 0.0 && first < ladder[i].x) { ladder[i] = vec2<f32>(first, 1.0); }
      if (next1 >= 0.0 && next1 < ladder[i].x) { ladder[i] = vec2<f32>(next1, 0.85); }
      if (next1 >= 1.25 && next1 - 1.25 < ladder[i].x) { ladder[i] = vec2<f32>(next1 - 1.25, 0.65); }
    }
    spill += CB_BRONZE * k.x / (1.0 + k.x) * exp(-k.y * 1.8) * exp(-out * 16.0) * 0.17;
  }

  // ── Clicks: a crest of moonlit bronze, and the blow that starts it.
  var crest = 0.0;
  for (var c = 0u; c < min(nClicks, CB_CLICKS); c++) {
    let ri = nClicks - 1u - c;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.2) { continue; }
    let d = distance(p, (genRippleUv(ri) - 0.5) * toP);
    force += 1.5 * sin(age * 30.0) * exp(-age * 6.0) * exp(-(d - 0.025) * (d - 0.025) / 0.0002);
    let front = age * CB_FRONT;
    for (var e = 0; e < 3; e++) {
      let f = d - front + 0.034 * f32(e);
      let wide = 0.0024 + 0.004 * age;
      crest += exp(-f * f / (wide * wide)) * exp(-age * 1.25 - 0.75 * f32(e));
    }
  }

  // ── The air: a wave equation in frame heights and seconds, so rings run at the
  //    same speed at every resolution.
  let stride = max(i32(round(dimsF.y / 150.0)), 1);
  let cell = f32(stride) * px;
  let here = select(vec4<f32>(0.0), cbField(coord, dimsI), live);
  let fe = cbField(coord + vec2<i32>(stride, 0), dimsI);
  let fw = cbField(coord - vec2<i32>(stride, 0), dimsI);
  let fn1 = cbField(coord + vec2<i32>(0, stride), dimsI);
  let fs = cbField(coord - vec2<i32>(0, stride), dimsI);
  let diag = select(0.0, cbField(coord + vec2<i32>(stride, stride), dimsI).r + cbField(coord + vec2<i32>(-stride, stride), dimsI).r + cbField(coord + vec2<i32>(stride, -stride), dimsI).r + cbField(coord - vec2<i32>(stride, stride), dimsI).r, live);
  let dtw = clamp(dt, 0.004, 0.034);
  let c2 = min(CB_SOUND * CB_SOUND * dtw * dtw / (cell * cell), 0.46);
  // Nine points, so the rings stay round.
  let lap = select(0.0, (4.0 * (fe.r + fw.r + fn1.r + fs.r) + diag - 20.0 * here.r) / 6.0, live);
  let edge = min(min(suv.x, 1.0 - suv.x), min(suv.y, 1.0 - suv.y));
  let hush = mix(1.9, 0.42, resP) / (1.0 + 0.6 * env.y) + 9.0 * smoothstep(0.05, 0.0, edge);
  var air = here.r;
  var airV = here.g;
  if (live && dt > 0.0) {
    // The last term pulls the air back to rest, so notes travel but no slow swell builds up.
    airV = (clamp(here.g, -90.0, 90.0) + c2 / dtw * lap + (clamp(force, -4.0, 4.0) * 150.0 - 90.0 * here.r) * dtw) * exp(-(hush + 34.0 * bronze) * dt);
    air = clamp(here.r + airV * dtw, -2.0, 2.0) * exp(-(0.35 + 12.0 * bronze) * dt);
  }
  let grad = select(vec2<f32>(0.0), vec2<f32>(fe.r - fw.r, fn1.r - fs.r), live);
  // Only the crests are drawn, by their curvature. Loud and soft notes both read, and
  // a full peal cannot wash the picture out.
  let bow = max(-lap, 0.0);
  let ridge = smoothstep(0.08, 1.02, bow / (bow + 0.016));
  // Afterglow: metal dust the ring has lit, cooling behind it.
  let glow = clamp(max(ridge * ridge * 0.85, here.b * exp(-dt * mix(3.4, 0.9, resP) / (1.0 + 0.5 * env.y))), 0.0, 1.0);

  // ── Moonlight marched through the arches. The jitter changes every frame and
  //    the average in A smooths it away.
  let seed = fract(t * 61.803);
  let jit = fract(52.9829189 * fract(dot(vec2<f32>(coord) + 5.588 * floor(seed * 64.0), vec2<f32>(0.06711056, 0.00583715))));
  let ray = CB_MOON - p;
  var sum = 0.0;
  for (var i = 0; i < 14; i++) {
    let s = (f32(i) + jit) / 14.0;
    sum += cbOpen(p + ray * s, &bells) * (1.0 - 0.55 * s);
  }
  let farD = length(ray);
  let beam = pow(clamp(sum / 10.4, 0.0, 1.0), 2.2);
  let shaft = clamp(select(beam, mix(here.a, beam, 1.0 - exp(-dt * 9.0)), live && here.a > 0.0), 0.0, 1.0);

  // ── Picture: through the arches first.
  let bend = clamp(grad * 0.020, vec2<f32>(-0.012), vec2<f32>(0.012));
  let arch = cbArches(p);
  let open = smoothstep(px, -px, arch.x + 0.022);
  let lean = clamp(pointer, vec2<f32>(-0.9), vec2<f32>(0.9)) * 0.012;
  var col = vec3<f32>(0.0);
  var solid = 0.0;
  var z = 0.05;
  if (open > 0.0) {
    let sky = cbSky(p + bend + lean, t, -lean.x * 2.0);
    col = sky.rgb;
    solid = sky.a * 0.35;
    z = 0.05 + 0.12 * sky.a;
  }

  // Lantern flame on the sill, warm on everything near it.
  let flick = 0.88 + 0.07 * sin(t * 7.3) * sin(t * 4.1 + 1.0) + 0.05 * sin(t * 11.0) + 0.25 * env.x;
  let lampV = p - CB_LAMP;
  let lampD = length(lampV);
  let warm = vec3<f32>(1.0, 0.47, 0.13) * flick;

  // ── Stone, with its splayed reveal.
  if (open < 1.0) {
    var s: Stone;
    let ring = arch.x;
    if (ring > 0.0 && ring < 0.056 && p.y > CB_SILL) {
      // Voussoirs, cut to the curve.
      let side = arch.y > 0.5;
      let c = select(vec2<f32>(p.x, p.y), vec2<f32>(abs(p.x) - 0.662, p.y - 0.135), side);
      let kk = select(0.10, 0.07, side);
      let rad = select(0.465, 0.208, side);
      let a = atan2(c.y, abs(c.x) + kk) * rad;
      s = cbBlock(vec2<f32>(select(a, c.y, c.y < 0.0) + 5.0 * step(0.0, c.x), ring), vec2<f32>(0.058, 0.056), 3.0 + arch.y);
    } else {
      s = cbBlock(p + vec2<f32>(3.0, 3.0), vec2<f32>(0.135, 0.068), 1.0);
    }
    let reveal = smoothstep(px, -px, ring) * step(CB_SILL, p.y);
    let grime = 0.55 + 0.6 * cbNoise(p * vec2<f32>(7.0, 3.0) + 2.0);
    let albedo = mix(vec3<f32>(0.20, 0.205, 0.235), vec3<f32>(0.23, 0.205, 0.18), s.tone - 0.6) * s.tone * grime * (1.0 - 0.72 * s.joint);
    let ll = normalize(vec3<f32>(-lampV, 0.13));
    let n = normalize(vec3<f32>(s.n, 1.0));
    var light = vec3<f32>(0.030, 0.043, 0.082) * (0.75 + 0.5 * n.y);
    light += warm * clamp(dot(n, ll), 0.0, 1.0) * 0.021 / (lampD * lampD + 0.016);
    // Sanctuary glow: candles in the church below shine up through a row of lancets.
    // The pools blur as they climb and catch the undersides of the blocks.
    let rise = max(p.y + 0.5, 0.0);
    if (rise < 0.42) {
      let lx = (abs(fract(p.x / 0.19) - 0.5)) * 0.19;
      let ly = p.y + 0.438;
      let pane = select(lx - 0.046, length(vec2<f32>(lx + 0.034, ly)) - 0.080, ly > 0.0);
      let blur = 0.007 + 0.09 * rise;
      let mullion = smoothstep(0.0025, 0.0065 + 0.02 * rise, lx);
      let pool = smoothstep(blur, -blur, pane) * mix(0.40, 1.0, mullion) * exp(-rise * 2.6);
      let choir = 0.80 + 0.07 * sin(t * 1.27) + 0.05 * sin(t * 2.9 + p.x * 3.0) + 0.45 * min(env.y, 1.2) + 0.22 * min(peal, 2.5);
      let under = clamp(0.62 - 1.1 * n.y, 0.15, 1.6);
      light += vec3<f32>(1.0, 0.52, 0.19) * choir * under * (0.62 * pool + 0.06 * exp(-rise * 7.5) * smoothstep(0.42, 0.25, rise));
    }
    // A ring that crosses the wall lifts the arrises it runs over.
    light += CB_BRONZE * glow * (0.10 + 0.4 * clamp(dot(n.xy, normalize(grad + vec2<f32>(1e-4, 0.0))), 0.0, 1.0)) * 1.0;
    light += CB_SILVER * shaft * mix(0.12, 0.8, shaftP) * exp(-farD * 2.0) * 0.55;
    // The reveal faces the opening, so the moon reaches the far jamb.
    let gx = vec2<f32>(cbArches(p + vec2<f32>(0.004, 0.0)).x - ring, cbArches(p + vec2<f32>(0.0, 0.004)).x - ring);
    let into = -gx / max(length(gx), 1e-5);
    let toMoon = ray / max(farD, 1e-4);
    light += CB_SILVER * reveal * clamp(dot(into, toMoon) + 0.15, 0.0, 1.0) * 0.95 / (1.0 + 7.0 * farD * farD);
    // Hood mould: one bright roll around each head, with a shadow under it.
    let roll = (ring - 0.062) / 0.008;
    let hood = select(0.0, smoothstep(1.25, 0.9, abs(roll)), p.y > select(0.0, 0.12, arch.y > 0.5));
    light *= 1.0 + hood * 0.9 * clamp(0.4 - roll, 0.0, 1.0) - 0.6 * smoothstep(3.6, 1.0, roll) * step(1.0, roll) * step(0.0, p.y);
    var stone = albedo * light;
    // Snow drifted onto the sill and caught along the hood moulds.
    let drift = CB_SILL + 0.012 + 0.010 * cbNoise(vec2<f32>(p.x * 9.0, 2.0)) + 0.005 * cbNoise(vec2<f32>(p.x * 34.0, 7.0));
    let sill = smoothstep(px, -px, p.y - drift) * smoothstep(-0.030 - px, -0.030 + px, p.y - CB_SILL + 0.012 * cbNoise(vec2<f32>(p.x * 22.0, 1.0)));
    let cap = hood * smoothstep(0.2, 0.9, roll) * smoothstep(0.35, 0.75, into.y * -1.0 + 0.25 * cbNoise(p * 40.0));
    let ends = select(0.150 - abs(abs(p.x) - 0.662), 0.385 - abs(p.x), abs(p.x) < 0.45) + 0.012 * cbNoise(vec2<f32>(p.x * 30.0, p.y * 30.0));
    let round2 = 0.012 - ends;
    let sillM = sill * smoothstep(px, -px, max(round2, 0.0) + (p.y - CB_SILL) * 0.6 - 0.010);
    let snowM = max(sillM, cap);
    let bump = 0.80 + 0.22 * cbNoise(p * vec2<f32>(26.0, 90.0)) + 0.16 * cbNoise(p * 210.0) + 9.0 * (p.y - CB_SILL) * sillM;
    let snowL = vec3<f32>(0.055, 0.080, 0.145) + CB_SILVER * shaft * 0.5 + warm * 0.013 / (lampD * lampD + 0.012) + CB_BRONZE * glow * 0.35;
    stone = mix(stone, snowL * bump, snowM);
    let wq = vec2<f32>(abs(p.x) - 0.456, p.y - 0.005);
    let wr = cbWreath(wq, t);
    let sh = cbWreath(wq + vec2<f32>(-0.004, 0.010), t).a;
    stone *= 1.0 - 0.45 * sh;
    stone = mix(stone, wr.rgb * (vec3<f32>(0.30, 0.38, 0.55) + light * 3.0), wr.a);
    col = mix(stone, col, open);
    solid = mix(1.0, solid, open);
    z = mix(0.86 + 0.05 * snowM + 0.06 * wr.a, z, open);
  }

  // ── Beams.
  let bd = cbBeam(p);
  let bm = smoothstep(px, -px, bd) * open;
  let mid = abs(p.x) < 0.45;
  let by = p.y - select(0.156, 0.196, mid);
  if (bm > 0.0) {
    let half1 = select(0.016, 0.021, mid);
    let grain = cbNoise(vec2<f32>(p.x * 9.0, by * 420.0)) * 0.6 + cbNoise(vec2<f32>(p.x * 30.0, by * 900.0)) * 0.4;
    let round1 = clamp(by / half1, -1.0, 1.0);
    var wood = vec3<f32>(0.075, 0.046, 0.028) * (0.35 + 0.9 * grain) * (0.55 + 0.35 * round1);
    wood += CB_SILVER * 0.10 * smoothstep(0.55, 1.0, round1) + warm * vec3<f32>(0.075, 0.05, 0.03) * smoothstep(0.1, -1.0, round1) * exp(-lampD * 3.5) * 2.2;
    wood += spill * 0.10;
    col = mix(col, wood, bm);
    solid = max(solid, bm);
    z = mix(z, 0.55, bm);
  }
  // Snow lying along the beam.
  let lie = 0.006 + 0.009 * cbNoise(vec2<f32>(p.x * 17.0, 4.0));
  let onBeam = by - select(0.016, 0.021, mid);
  let bs = smoothstep(px, -px, onBeam - lie) * smoothstep(-0.004, -0.001, onBeam) * open;
  col = mix(col, vec3<f32>(0.075, 0.105, 0.185) * (0.6 + 40.0 * max(onBeam, 0.0)) + CB_SILVER * shaft * 0.18, bs);
  solid = max(solid, bs);

  // ── Bells, tenor last. They hang behind the wall: whatever they cover is cut back
  //    to the opening afterwards.
  let behind = col;
  let behindSolid = solid;
  let behindZ = z;
  for (var n = 0; n < CB_BELLS; n++) {
    let i = CB_BELLS - 1 - n;
    let b = bells[i];
    let to = p - b.pivot;
    if (open <= 0.0 || dot(to, to) > b.r * b.r * 5.6) { continue; }
    let loud = clamp(b.ring.x, 0.0, 2.0) * exp(-b.ring.y * 0.35);
    let e = loud / (1.0 + 0.7 * loud);
    let q = cbLocal(p, b);
    let foot = px / b.r;
    let v = (-q.y - CB_NECK) / CB_TALL;
    let wide = max(cbProfile(v), 1e-3);
    let xn = clamp(q.x / wide, -1.0, 1.0);
    let nz = sqrt(max(1.0 - xn * xn, 0.0));
    // We stand a little below: every hoop on the bell bows upward in front.
    let tip = 0.15;
    let lipY = -(CB_NECK + CB_TALL);
    let mouthY = (q.y - lipY) / tip;
    let mouth = length(vec2<f32>(q.x, mouthY)) - 1.0;
    let inMouth = smoothstep(foot * 3.0, -foot * 3.0, mouth);
    let frontLip = lipY + tip * sqrt(max(1.0 - q.x * q.x, 0.0));
    let moonDir = normalize(CB_MOON - (b.pivot - vec2<f32>(0.0, b.r)) + vec2<f32>(1e-4, 0.0));
    let ml = vec2<f32>(moonDir.x * b.dir.x + moonDir.y * b.dir.y, moonDir.y * b.dir.x - moonDir.x * b.dir.y);

    // Dark mouth, its far wall catching the lantern and the ring.
    if (inMouth > 0.0) {
      let inner = vec3<f32>(0.010, 0.007, 0.006) + CB_BRONZE * (0.03 * flick * smoothstep(0.5, -1.0, mouthY) + 0.22 * e * smoothstep(0.6, -1.0, mouthY));
      let brim = smoothstep(0.10, 0.0, abs(mouth)) * smoothstep(0.1, -0.5, mouthY);
      col = mix(col, inner + (CB_BRONZE * 0.20 + CB_SILVER * 0.12) * brim, inMouth);
      solid = max(solid, inMouth);
      z = mix(z, 0.60, inMouth);
    }

    // Clapper: rod, ball and flight, iron-dark with a bright edge. The nearest one
    // to the pointer glints.
    let rod = b.clap - b.pivot;
    let along = clamp(dot(to, rod) / dot(rod, rod), 0.0, 1.12);
    let rodD = length(to - rod * along) - b.r * (0.030 + 0.012 * step(1.0, along));
    let ball = p - b.clap;
    let ballR = b.r * 0.135;
    let clapD = min(rodD, length(ball) - ballR);
    let clapM = smoothstep(px, -px, clapD);
    if (clapM > 0.0) {
      let k = ball / ballR;
      let lit = clamp(dot(k, moonDir), 0.0, 1.0);
      let iron = vec3<f32>(0.022, 0.021, 0.025) + CB_SILVER * 0.55 * lit * lit + warm * 0.12 * clamp(-k.y, 0.0, 1.0) + CB_BRONZE * (0.55 * b.ring.w + 0.5 * e * exp(-b.ring.y * 5.0));
      col = mix(col, iron, clapM);
      solid = max(solid, clapM);
      z = mix(z, 0.62, clapM);
    }

    // Body.
    let bodyD = max(cbBellD(q), frontLip - q.y);
    let body = smoothstep(foot, -foot, bodyD);
    if (body > 0.0) {
      let vv = clamp(v + tip * wide * nz / CB_TALL, 0.0, 1.0);
      let slope = (cbProfile(vv - 0.02) - cbProfile(vv + 0.02)) / (0.04 * CB_TALL);
      var n3 = normalize(vec3<f32>(xn, slope, nz));
      let phi = asin(clamp(xn, -1.0, 1.0));
      // Moulding wires, and a frieze between them like cast lettering.
      let hoops = array<f32, 6>(0.17, 0.205, 0.33, 0.70, 0.86, 0.90);
      var wire = 0.0;
      var rungs = vec3<f32>(0.0);
      for (var h = 0; h < 6; h++) {
        let y = (vv - hoops[h]) / 0.012;
        n3.y += y * exp(-y * y) * 1.3;
        wire = max(wire, exp(-y * y));
        // Carillon ladder: the partials light from the lip up, one wire each.
        let since = ladder[i].x - 0.085 * f32(5 - h);
        if (since > 0.0 && since < 1.6) {
          let voice = select(select(env.z, env.y, h > 1), env.x, h > 3);
          let tone = mix(CB_BRONZE, vec3<f32>(1.0, 0.90, 0.72), f32(5 - h) / 5.0);
          rungs += tone * exp(-y * y * 0.35) * ladder[i].y * smoothstep(0.0, 0.05, since) * exp(-since * 3.4) * (0.55 + 0.9 * min(voice, 1.2));
        }
      }
      let fr = vec2<f32>(phi * 5.2 + f32(i), (vv - 0.268) / 0.045);
      let gid1 = floor(fr.x * 1.6);
      let gf = vec2<f32>(fract(fr.x * 1.6) - 0.5, fr.y * 0.5);
      let gh = cbHash(vec2<f32>(gid1, f32(i) + 2.0));
      let glyph = min(abs(abs(gf.x) - 0.22), min(abs(gf.y - 0.32 * sign(gh - 0.5)), abs(gf.y + (gh - 0.5) * 0.4)));
      let letter = smoothstep(0.10, 0.03, glyph) * step(abs(gf.x), 0.29) * step(abs(gf.y), 0.40);
      n3 = normalize(n3 + vec3<f32>(0.0, 0.35 * letter, 0.0));
      let patina = cbNoise(vec2<f32>(phi * 4.0 + f32(i) * 3.0, vv * 6.0)) * 0.6 + cbNoise(vec2<f32>(phi * 13.0, vv * 21.0)) * 0.4;
      let metal = mix(vec3<f32>(0.62, 0.34, 0.14), vec3<f32>(0.20, 0.32, 0.27), smoothstep(0.52, 0.80, patina) * 0.55);

      // Backlit: the moon only finds the edges, so the bell reads as a silhouette.
      let rim = pow(1.0 - nz, 2.2);
      let toward = clamp(dot(n3.xy, ml), 0.0, 1.0);
      var c = metal * vec3<f32>(0.014, 0.017, 0.028);
      c += mix(CB_SILVER, metal * 1.6, 0.45) * rim * toward * 2.1 * mix(0.75, 1.15, shaftP);
      c += mix(CB_SILVER, metal, 0.5) * pow(clamp(n3.y, 0.0, 1.0), 3.0) * 0.16;
      // Lantern below: a long warm streak down the waist and under each moulding.
      let la = normalize(vec3<f32>((CB_LAMP - b.pivot + vec2<f32>(0.0, b.r)), 0.34));
      let hv = normalize(la + vec3<f32>(0.0, 0.0, 1.0));
      let spec = pow(clamp(dot(n3, hv), 0.0, 1.0), 26.0);
      c += metal * warm * (0.045 * clamp(dot(n3, la), 0.0, 1.0) + 0.42 * spec);
      c += metal * CB_BRONZE * wire * 0.07 * (0.4 + nz);
      c += metal * CB_BRONZE * letter * 0.10 * nz;
      // Hum note: four standing meridians that glow, strongest at the lip.
      let mode = pow(abs(cos(2.0 * phi + 0.6 * b.ring.z)), 3.0);
      c += CB_BRONZE * e * (0.012 + 0.30 * mode * vv * vv + 0.55 * exp(-(1.0 - vv) * 26.0)) * (0.30 + 0.70 * nz);
      c += metal * ridge * 0.12;
      c += rungs * (0.25 + 0.75 * nz) * 1.25;
      // Overtones: fine meridians that run away from the place the hand touched.
      let over = select(vec4<f32>(0.0), cbState(2 + 4 * CB_BELLS + i), live);
      if (over.x > 0.01) {
        let dp = abs(phi - over.y);
        let dv = vv - over.z;
        let run = pow(0.5 + 0.5 * cos(17.0 * dp - t * 8.0), 4.0) + 0.6 * pow(0.5 + 0.5 * cos(27.0 * dp - t * 11.0 + 1.0), 4.0);
        c += mix(CB_BRONZE, vec3<f32>(1.0, 0.93, 0.80), 0.55) * min(over.x, 1.0) * run * exp(-dp * 0.9 - dv * dv * 7.0) * (0.35 + 0.65 * nz) * (0.50 + 0.5 * min(env.z, 1.0));
      }
      col = mix(col, c, body);
      solid = max(solid, body);
      z = mix(z, 0.64 + 0.06 * nz, body);
    }

    // Snow on the shoulder, shaken off as the bell rings.
    let cap = smoothstep(0.035, 0.0, abs(q.y + CB_NECK + 0.10 + 0.52 * q.x * q.x) - 0.035 * (1.0 - 0.6 * min(e, 1.0)) * cbNoise(vec2<f32>(q.x * 9.0, f32(i)))) * smoothstep(0.52, 0.40, abs(q.x));
    col = mix(col, vec3<f32>(0.12, 0.165, 0.27) + CB_SILVER * 0.25 * clamp(ml.y * 0.5 + 0.5 + ml.x * q.x, 0.0, 1.0), cap * 0.9);
    solid = max(solid, cap);

    // Crown staple and oak headstock with iron straps.
    let staple = max(abs(q.x) - 0.17, abs(q.y + 0.13) - 0.10);
    let yoke = max(abs(q.x) - 0.62 + 0.5 * max(q.y, 0.0), abs(q.y - 0.02) - 0.125);
    let ym = smoothstep(foot, -foot, min(yoke, staple));
    if (ym > 0.0) {
      let strap = smoothstep(0.075, 0.055, abs(abs(q.x) - 0.36));
      let g = cbNoise(vec2<f32>(q.x * 3.0 + f32(i) * 7.0, q.y * 46.0));
      var c = mix(vec3<f32>(0.050, 0.030, 0.019) * (0.5 + g), vec3<f32>(0.030, 0.031, 0.038), max(strap, step(0.0, yoke)));
      c += CB_SILVER * (0.13 * smoothstep(0.06, 0.14, q.y) + 0.16 * strap * smoothstep(0.02, 0.10, q.y));
      c += warm * 0.045 * smoothstep(0.0, -0.10, q.y);
      let pin = length(q - vec2<f32>(0.0, 0.02)) - 0.055;
      c = mix(c, vec3<f32>(0.10, 0.085, 0.07) + CB_SILVER * 0.25 * clamp(q.y * 12.0, 0.0, 1.0), smoothstep(foot, -foot, pin));
      col = mix(col, c, ym);
      solid = max(solid, ym);
      z = mix(z, 0.70, ym);
    }
  }
  // ── Frost shed from the rims, in front of the bells and behind the wall.
  if (live && open > 0.0) {
    var frost = vec2<f32>(0.0);
    for (var n = 0; n < 2 * CB_BELLS; n++) {
      frost += cbFrost(p, n % CB_BELLS, cbState(2 + 2 * CB_BELLS + n));
    }
    let haze = 1.0 - exp(-frost.x * mix(0.45, 1.15, snowP));
    let frostL = vec3<f32>(0.10, 0.14, 0.23) + CB_SILVER * (0.16 + 0.75 * shaft) + warm * 0.012 / (lampD * lampD + 0.03);
    col = mix(col, frostL, haze * 0.72);
    col += mix(CB_SILVER, vec3<f32>(1.0, 0.85, 0.62), 0.35) * frost.y * (0.30 + 0.55 * shaft + 0.8 * env.z) * mix(0.5, 1.1, snowP);
    solid = max(solid, haze * 0.6);
  }
  col = mix(behind, col, open);
  solid = mix(behindSolid, solid, open);
  z = mix(behindZ, z, open);

  // ── The lantern on the sill.
  if (lampD < 0.11) {
    let q = lampV / 0.048;
    let glass = max(abs(q.x) - 0.50 - 0.10 * (q.y + 0.5) * 0.5, abs(q.y + 0.10) - 0.78);
    let roof = max(abs(q.x) - (1.42 - q.y) * 0.95, max(0.68 - q.y, q.y - 1.25));
    let foot = max(abs(q.x) - 0.60, abs(q.y + 1.0) - 0.13);
    let bar = min(abs(q.x), abs(abs(q.x) - 0.50 - 0.05 * (q.y + 0.5)));
    let gm = smoothstep(0.03, -0.03, glass);
    let ff = vec2<f32>(q.x + 0.05 * sin(t * 6.0 + q.y * 3.0) * (q.y + 0.4), q.y + 0.18);
    let flame = exp(-(ff.x * ff.x * 55.0 + ff.y * ff.y * select(26.0, 6.5, ff.y > 0.0)));
    var c = warm * (0.42 + 0.35 * exp(-dot(q, q) * 1.6)) + vec3<f32>(1.0, 0.86, 0.55) * flame * 3.0;
    c = mix(c, vec3<f32>(0.75, 0.62, 0.42) * 0.55, smoothstep(0.03, -0.03, max(abs(q.x) - 0.16, abs(q.y + 0.62) - 0.24)));
    let tin = vec3<f32>(0.030, 0.026, 0.026);
    c = mix(c, tin, smoothstep(0.075, 0.045, bar));
    col = mix(col, c, gm);
    let frame = smoothstep(0.04, -0.03, min(roof, foot));
    col = mix(col, tin + vec3<f32>(0.07, 0.10, 0.17) * smoothstep(0.9, 1.3, q.y + abs(q.x) * 0.9), frame);
    let hoop = smoothstep(0.07, 0.03, abs(length(q - vec2<f32>(0.0, 1.38)) - 0.16));
    col = mix(col, tin * 1.6, hoop);
    solid = max(solid, max(gm, max(frame, hoop)));
    z = mix(z, 0.92, max(gm, frame));
  }
  col += warm * (0.030 * exp(-lampD * 9.0) + 0.05 * exp(-lampD * 30.0));

  // ── Air over everything: shafts, rings, dust, snow.
  let veil = shaft * mix(0.0, 1.5, shaftP) * (0.14 + 0.92 * exp(-farD * 2.0));
  let dustN = 0.72 + 0.56 * cbNoise(p * 7.0 + vec2<f32>(t * 0.05, t * 0.09)) * cbNoise(p * 3.0 - vec2<f32>(t * 0.03, 0.0));
  col += vec3<f32>(0.30, 0.42, 0.66) * veil * dustN * 0.62;

  let tilt = dot(grad, vec2<f32>(0.55, 0.83));
  let slopeLight = tilt / (abs(tilt) + 0.10);
  let metalAir = CB_BRONZE * (glow * 0.09 + ridge * 0.50 + max(slopeLight, 0.0) * 0.16);
  col += metalAir * (0.55 + 0.9 * shaft) + vec3<f32>(1.0, 0.86, 0.62) * pow(ridge, 5.0) * 0.10;
  col *= 1.0 - 0.22 * max(-slopeLight, 0.0);
  col += min(spill, vec3<f32>(0.22)) + mix(CB_BRONZE, CB_SILVER, 0.35) * min(crest, 1.5) * (0.40 + 0.5 * shaft);

  // Frost dust hangs in the shafts and is lit again by each ring.
  let dg = (p + bend * 2.0) * 58.0 + vec2<f32>(0.9 * sin(t * 0.21), -t * 0.35);
  let did = floor(dg);
  let dh = cbHash(did + 40.0);
  let dd = length(fract(dg) - 0.2 - 0.6 * vec2<f32>(dh, cbHash(did + 90.0)));
  let blink = pow(0.5 + 0.5 * sin(t * (1.2 + 2.4 * dh) + dh * 90.0), 6.0);
  let shimmer = (0.15 + 1.6 * env.z) * blink + 1.8 * glow;
  col += mix(CB_SILVER, vec3<f32>(1.0, 0.8, 0.5), glow) * step(0.55, dh) * smoothstep(0.11, 0.0, dd) * shimmer * (0.12 + shaft) * mix(0.35, 1.1, snowP);

  var flakes = 0.0;
  for (var k = 0; k < 5; k++) {
    let fk = f32(k);
    let sc = 30.0 - 5.4 * fk;
    // Far flakes only exist outside.
    let where1 = select(1.0, open, k < 2);
    if (where1 <= 0.0) { continue; }
    let sway = 0.35 * sin(t * (0.31 + 0.05 * fk) + fk * 1.7) + 0.22 * sin(p.y * 5.0 + t * 0.5 + fk);
    let g = (p + bend * (1.0 + fk) + lean * fk * 0.7) * sc + vec2<f32>(sway - t * 0.22, t * (1.15 + 0.32 * fk));
    let id = floor(g);
    let h = cbHash(id + vec2<f32>(fk * 19.0, 8.0));
    if (h > 0.16 + 0.60 * snowP) { continue; }
    let h2 = cbHash(id + vec2<f32>(3.0, fk * 7.0));
    let d = length(fract(g) - 0.25 - 0.5 * vec2<f32>(h2, fract(h * 37.0))) / sc;
    let size = (0.0011 + 0.0008 * fk) * (0.7 + 0.6 * h2);
    let soft = 0.0007 + 0.0006 * fk + px * 0.7;
    flakes += smoothstep(size + soft, max(size - soft, 0.0), d) * where1 * (0.75 - 0.08 * fk);
  }
  let flakeL = vec3<f32>(0.11, 0.15, 0.25) + vec3<f32>(0.62, 0.78, 1.0) * shaft * (0.45 + 0.6 * shaftP) * exp(-farD * 0.9) + warm * 0.010 / (lampD * lampD + 0.02) + metalAir * 1.6;
  col = mix(col, flakeL, clamp(flakes, 0.0, 1.0) * 0.85);

  // ── Display.
  let vig = suv - 0.5;
  col *= 1.0 - 0.55 * smoothstep(0.18, 0.62, dot(vig, vig) * 1.35);
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = cbAces(hdr * 1.25);
  // Stone, oak and bronze are solid; the night outside is as solid as it is lit.
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(solid, 0.55 + 0.9 * lum + 0.3 * flakes), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(z + 0.05 * flakes, 0.0, 1.0), 0.0, 0.0, 0.0));
  if (coord.y > 0) {
    textureStore(dataTextureA, coord, vec4<f32>(air, airV, glow, shaft));
  }
}
