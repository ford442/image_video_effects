// ═══════════════════════════════════════════════════════════════════
//  WoF Lawn Sprinkler Lasers
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: ballistic water arcs whose release angle is that of the moment
//         each drop left the head, so the streams snake as the sprinkler
//         sways; cyan and magenta laser fans that barely show in clear
//         air and catch fire wherever they cross water; neon caustics
//         that the lit spray leaves in A, sinking and rippling over the
//         footage; a mist burst on click that lights the whole fan.
//         Second pass: rainbow beads round the drops that cross a beam;
//         a slower second arc in opposite phase; wind from the pointer's
//         sweep; a low lit bank of vapour rolling out on the drop
//  A packing: rgb = caustic light (raw, linear, pre-ACES, capped at 5),
//             a = 1; texel (0,0) = (pointer x, pointer y, hold, 1 + latch);
//             texel (1,0) = (wind x, wind y, eased mids, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Water Pressure   throw and body of the jets
//    p2 Laser Power      brightness of both fans
//    p3 Caustic Memory   strength and persistence of the neon caustics
//    p4 Face Radius      face guard from _wof.wgsl, default 0 = off
//  Pointer: the middle jet lands on it; hold narrows and thickens the fan.
//  A quick sweep blows the spray downwind.
//  Click: a dense mist burst and the lit bank, the drop. A softer surge
//  comes at 0.7 of every 10 s segment; the bank joins it with music.
//  Audio: treble sparkles the drops and rings them with rainbows, mids lean
//  the beam sweep and raise the second arc, bass swells the beams. The
//  second-pass ideas are all zero in silence with the pointer at rest.
//  No picture bound: a stand-in backyard at dusk.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const LAWN_CYAN = vec3<f32>(0.05, 0.85, 1.0);
const LAWN_MAGENTA = vec3<f32>(1.0, 0.08, 0.72);
const HIST_CAP = 5.0;
const GRAV = 1.25;
const JETS = 6;
const STEPS = 11;

const TAU = 6.2831853;

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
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

// Exact feedback load. The state texel holds no light.
fn histAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < 2) {
    return vec3<f32>(0.0);
  }
  return clamp(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(0.0), vec3<f32>(HIST_CAP));
}

// Bilinear feedback at a fractional storage pixel, from four exact loads.
fn histLerp(px: vec2<f32>, dims: vec2<i32>) -> vec3<f32> {
  let b = px - 0.5;
  let i = vec2<i32>(floor(b));
  let f = b - floor(b);
  return mix(mix(histAt(i, dims), histAt(i + vec2<i32>(1, 0), dims), f.x),
             mix(histAt(i + vec2<i32>(0, 1), dims), histAt(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

fn backyard(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  var col = mix(vec3<f32>(0.012, 0.018, 0.06), vec3<f32>(0.11, 0.045, 0.085), smoothstep(0.0, 0.58, scr.y));
  // House with one lit window.
  let q = p - vec2<f32>(cx + 0.36, 0.45);
  let roof = -0.13 + max(abs(q.x) - 0.02, 0.0) * 0.5;
  let house = smoothstep(roof - pxH, roof + pxH, q.y) * (1.0 - smoothstep(0.25, 0.25 + pxH, abs(q.x)));
  col = mix(col, vec3<f32>(0.022, 0.02, 0.035), house);
  let win = 1.0 - smoothstep(0.0, 0.003, sdBox(q - vec2<f32>(0.05, 0.06), vec2<f32>(0.035, 0.03)));
  col = mix(col, vec3<f32>(0.55, 0.3, 0.09), win);
  // Fence and lawn.
  let fx = fract(p.x / 0.05) - 0.5;
  let top = 0.53 + 0.03 * abs(fx);
  let slat = (1.0 - smoothstep(0.38, 0.42, abs(fx))) * smoothstep(top - pxH, top + pxH, scr.y);
  let rail = 1.0 - smoothstep(0.008, 0.008 + pxH, abs(scr.y - 0.6));
  col = mix(col, vec3<f32>(0.035, 0.032, 0.045), max(slat, rail));
  let lawn = smoothstep(0.68 - pxH, 0.68 + pxH, scr.y);
  let blades = vnoise(vec2<f32>(p.x * 170.0, scr.y * 38.0));
  col = mix(col, vec3<f32>(0.012, 0.05, 0.024) * (0.5 + blades), lawn);
  // Two of the cast, unimpressed.
  for (var k = 0; k < 2; k++) {
    let q2 = p - vec2<f32>(cx + mix(-0.3, 0.22, f32(k)) + 0.004 * sin(t * 0.9 + f32(k) * 2.0), 0.82);
    var d = length(q2 - vec2<f32>(0.0, -0.4)) - 0.042;
    d = min(d, sdCapsule(q2, vec2<f32>(0.0, -0.31), vec2<f32>(0.0, -0.17), 0.052));
    d = min(d, sdCapsule(q2, vec2<f32>(-0.022, -0.14), vec2<f32>(-0.03, 0.0), 0.022));
    d = min(d, sdCapsule(q2, vec2<f32>(0.022, -0.14), vec2<f32>(0.03, 0.0), 0.022));
    col = mix(col, vec3<f32>(0.009, 0.009, 0.016), 1.0 - smoothstep(0.0, 0.003, d));
  }
  return col;
}

// Launch angle that carries a jet of speed v from the head to `goal`.
fn aimAngle(d: vec2<f32>, v: f32) -> f32 {
  var s = length(d) / v;
  for (var i = 0; i < 3; i++) {
    s = min(length(d - vec2<f32>(0.0, 0.5 * GRAV * s * s)) / v, 1.3);
  }
  let dir = d - vec2<f32>(0.0, 0.5 * GRAV * s * s);
  // Always up and out of the lawn.
  return clamp(atan2(dir.y, dir.x + 1e-5), -2.75, -0.4);
}

// Sway of the head at the moment a drop left it.
fn headSway(rel: f32, seed: f32) -> f32 {
  return 0.24 * sin(rel * 1.15) + 0.02 * sin(rel * 7.0 + seed);
}

// What the jets share this frame. fat scales the drops, slow picks the
// second arc's sway, wind is the drift a drop gathers per second squared.
struct Spray {
  head: vec2<f32>,
  wind: vec2<f32>,
  body: f32,
  sparkle: f32,
  fat: f32,
  slow: bool,
};

// One jet at a pixel. rel is the pixel's offset from the nearest big drop,
// ring how much of a bow that drop can carry.
struct JetHit {
  sheet: f32,
  drops: f32,
  side: f32,
  ring: f32,
  rel: vec2<f32>,
};

// Where a drop is, s seconds after leaving the head at time t - s.
fn jetPoint(w: Spray, a0: f32, v: f32, s: f32, t: f32, seed: f32) -> vec2<f32> {
  // Second arc: a slower swing against the first.
  let a = a0 + select(headSway(t - s, seed), -0.34 * sin((t - s) * 0.62), w.slow);
  // Wind: the longer a drop has been in the air, the further it has blown.
  return w.head + vec2<f32>(cos(a), sin(a)) * v * s + vec2<f32>(0.0, 0.5 * GRAV * s * s) + w.wind * s * s;
}

fn jet(p: vec2<f32>, w0: Spray, a0: f32, v: f32, t: f32, seed: f32) -> JetHit {
  var best = 9.0;
  var sBest = 0.0;
  var tang = vec2<f32>(0.0, -1.0);
  var a = w0.head;
  let ds = 1.9 / f32(STEPS);
  for (var i = 1; i <= STEPS; i++) {
    let b = jetPoint(w0, a0, v, f32(i) * ds, t, seed);
    let ba = b - a;
    let h = clamp(dot(p - a, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    let e = p - a - ba * h;
    let d2 = dot(e, e);
    if (d2 < best) {
      best = d2;
      sBest = (f32(i) - 1.0 + h) * ds;
      tang = ba / ds;
    }
    a = b;
  }
  if (best > 0.008) {
    return JetHit(0.0, 0.0, 0.0, 0.0, vec2<f32>(1.0));
  }
  // Refine on the true curve.
  let speed = max(length(tang), 1e-3);
  let dir = tang / speed;
  var e = p - jetPoint(w0, a0, v, sBest, t, seed);
  sBest = clamp(sBest + dot(e, dir) / speed, 0.0, 1.9);
  e = p - jetPoint(w0, a0, v, sBest, t, seed);
  let side = e.x * dir.y - e.y * dir.x;
  let miss = dot(e, dir);
  let w = 0.0035 + 0.02 * sBest;
  let fade = smoothstep(1.9, 1.3, sBest) * exp(-miss * miss / 0.00001);
  let sheet = exp(-side * side / (w * w)) * w0.body * fade * (0.55 + 0.45 * exp(-2.0 * sBest));
  // Drops keep the number they were released with, so they travel.
  var drops = 0.0;
  var ring = 0.0;
  var rel = vec2<f32>(1.0);
  for (var k = 0; k < 2; k++) {
    let rate = select(26.0, 61.0, k == 1);
    let ph = (t - sBest) * rate;
    let id = floor(ph);
    let r1 = hash21(vec2<f32>(id, seed * 13.0 + f32(k) * 31.0));
    let r2 = hash21(vec2<f32>(id + 517.0, seed * 7.0 + f32(k) * 17.0));
    let along = (ph - id - 0.5) * speed / rate;
    let off = side - (r1 - 0.5) * 2.2 * w;
    let rad = mix(0.0018, 0.0046, r2) * select(1.0, 0.65, k == 1) * w0.fat;
    let tw = 0.6 + w0.sparkle * (0.5 + 0.5 * sin(t * (5.0 + 9.0 * r1) + r2 * TAU));
    drops += exp(-(along * along + off * off) / (rad * rad)) * tw;
    if (k == 0) {
      rel = vec2<f32>(dir.y, -dir.x) * off - dir * along;
      ring = smoothstep(1.9, 1.3, sBest) * (0.55 + 0.45 * r2);
    }
  }
  return JetHit(sheet, drops * fade, side, ring, rel);
}

// Rainbow bead: the bow of one drop, red outside, violet inside.
fn dropBow(r: f32) -> vec3<f32> {
  let x = (vec3<f32>(r / 0.0145) - vec3<f32>(0.9, 0.72, 0.53)) / 0.13;
  return exp(-x * x);
}

// Lit bank: how much vapour a drop `age` seconds old has rolled out at d,
// the pixel's distance from the head in bank units.
fn bankRoll(d: f32, age: f32) -> f32 {
  if (age < 0.0 || age > 5.0) {
    return 0.0;
  }
  let front = 0.1 + 1.15 * (1.0 - exp(-1.5 * age));
  return smoothstep(front, front - 0.35, d) * smoothstep(0.0, 0.3, age) * exp(-0.75 * age) * smoothstep(5.0, 3.6, age);
}

// Four strands of a fan from o around angle mid.
fn laserFan(p: vec2<f32>, o: vec2<f32>, mid: f32, sweep: f32, width: f32) -> f32 {
  let rel = p - o;
  var s = 0.0;
  for (var i = 0; i < 4; i++) {
    let a = mid + (f32(i) - 1.5) * 0.17 + 0.13 * sin(sweep + f32(i) * 1.1);
    let dir = vec2<f32>(cos(a), sin(a));
    let along = dot(rel, dir);
    let side = rel.x * dir.y - rel.y * dir.x;
    let v = exp(-side * side / (width * width)) + 0.16 * exp(-abs(side) / (width * 6.0));
    s += v * exp(-0.3 * max(along, 0.0)) * smoothstep(0.0, 0.02, along);
  }
  return s;
}

// Light a jet's nearest drop bends into a bow, taken from both fans at the
// drop's own centre so the whole ring brightens together.
fn beadLight(p: vec2<f32>, w: JetHit, sweep: f32, aspect: f32, amt: f32) -> vec3<f32> {
  let r = length(w.rel);
  if (amt <= 0.0 || w.ring <= 0.0 || r > 0.019) {
    return vec3<f32>(0.0);
  }
  let c = p - w.rel;
  let hit = laserFan(c, vec2<f32>(-0.02, 0.2), 0.26, sweep, 0.006)
          + laserFan(c, vec2<f32>(aspect + 0.02, 0.16), TAU * 0.5 - 0.3, sweep * 0.87 + 2.0, 0.006);
  return dropBow(r) * smoothstep(0.35, 0.9, hit) * w.ring * amt * 1.5;
}

// Moving net of light, like the floor of a pool.
fn causticNet(p: vec2<f32>, t: f32) -> f32 {
  let w = vec2<f32>(vnoise(p * 9.0 + vec2<f32>(t * 0.31, 3.0)), vnoise(p * 9.0 + vec2<f32>(7.0, -t * 0.27))) - 0.5;
  let a = 1.0 - abs(2.0 * vnoise(p * 21.0 + w * 3.4 + vec2<f32>(0.0, t * 0.4)) - 1.0);
  let b = 1.0 - abs(2.0 * vnoise(p * 34.0 - w * 4.2 + vec2<f32>(t * 0.33, 5.0)) - 1.0);
  return pow(a, 7.0) + 0.7 * pow(b, 9.0);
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
  let mean = sourceProbe();
  let latch = select(0.0, st.w - 1.0, inited);
  let seen = select(max(latch - 0.011, 0.0), 1.0, mean > 0.006);
  let hasSource = seen > 0.005;

  // scr is screen uv, y = 0 at the top. Storage row 0 is the top with a
  // picture bound and the bottom in the generator stage. The helpers return
  // the generator's storage uv, so one genFlipY brings them to scr.
  let sgn = select(-1.0, 1.0, hasSource);
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * asp;
  let down = u.zoom_config.w > 0.5;
  let ptrRaw = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrUv = mix(select(ptrRaw, st.xy, inited), ptrRaw, 0.16);
  let ptr = ptrUv * asp;
  let hold = mix(select(0.0, clamp(st.z, 0.0, 1.0), inited), select(0.0, 1.0, down), 0.1);
  let clicks = min(u32(u.config.y), 50u);

  // Texel (1,0): wind pushed by the pointer's sweep, and eased mids. Both
  // come back to exactly zero, so a still, silent preset never moves.
  let st1 = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(1, 0), 0), inited);
  let lag = select(vec2<f32>(0.0), ptrRaw - st.xy, inited);
  let gust = lag * smoothstep(0.004, 0.03, length(lag)) * vec2<f32>(0.075, 0.03);
  let blown = clamp(st1.xy * 0.972 + gust, vec2<f32>(-0.3, -0.12), vec2<f32>(0.3, 0.12));
  let wind = select(vec2<f32>(0.0), blown, abs(blown) > vec2<f32>(0.002));
  let eased = mix(clamp(st1.z, 0.0, 1.5), mids, select(0.05, 0.25, mids > st1.z));
  let midsE = select(0.0, eased, eased > 0.004);
  let loud = smoothstep(0.08, 0.5, max(bass, max(mids, treble)));

  let water = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let memory = clamp(u.zoom_params.z, 0.0, 1.0);

  // ── Drop: a click bursts mist and lights the fan; the segment surges.
  let hit = dropFromClicks(t, 0.03, 1.4);
  let surge = segmentDrop(segmentPhase(t, SEGMENT_10S, 0.0), 0.7, SEGMENT_10S, 0.25, 1.6);
  let drop = clamp(max(hit, 0.6 * surge), 0.0, 1.0);

  // ── The jets.
  let head = vec2<f32>(0.5 * aspect, 0.93);
  let v = mix(0.95, 1.4, water);
  let aim = aimAngle(ptr - head, v);
  let spread = mix(0.19, 0.075, hold);
  let body = mix(0.16, 0.75, water) * (1.0 + 0.5 * hold + 0.4 * drop);
  var sheet = 0.0;
  var drops = 0.0;
  var bend = 0.0;
  var bows = vec3<f32>(0.0);
  let bowAmt = smoothstep(0.03, 0.6, treble) * power;
  let sweep = t * 0.42 + 0.6 * mids;
  if (water > 0.0) {
    let sparkle = 0.6 + 1.6 * treble;
    let still = all(wind == vec2<f32>(0.0));
    let calm = Spray(head, vec2<f32>(0.0), body, sparkle, 1.0, false);
    var spray = Spray(head, wind, body, sparkle, 1.0, false);
    for (var j = 0; j < JETS; j++) {
      let k = f32(j) - 0.5 * f32(JETS - 1);
      // Still air keeps its own branch: with the wind a constant zero, the
      // drops land on exactly the pixels they always did.
      var w: JetHit;
      if (still) {
        w = jet(p, calm, aim + k * spread, v * (1.0 - 0.02 * k * k), t, f32(j) + 1.0);
      } else {
        w = jet(p, spray, aim + k * spread, v * (1.0 - 0.02 * k * k), t, f32(j) + 1.0);
      }
      sheet += w.sheet;
      drops += w.drops;
      bend += w.side * w.sheet;
      bows += beadLight(p, w, sweep, aspect, bowAmt);
    }
    // Second arc: three low, slow jets of fat drops, leaning the other way.
    let arc = smoothstep(0.05, 0.6, midsE);
    if (arc > 0.0) {
      spray.body = body * 0.8 * arc;
      spray.fat = 1.55;
      spray.slow = true;
      let lean = -0.25 * TAU - 0.45 * (aim + 0.25 * TAU);
      for (var j = 0; j < 3; j++) {
        let k = f32(j) - 1.0;
        let w = jet(p, spray, lean + k * 0.36, v * (0.8 - 0.03 * k * k), t, f32(j) + 11.0);
        sheet += w.sheet;
        drops += w.drops * arc;
        bend += w.side * w.sheet;
        bows += beadLight(p, w, sweep, aspect, bowAmt * arc);
      }
    }
    drops *= smoothstep(0.0, 0.25, water);
  }

  // ── Mist: a puff per click that blooms, hangs and sinks.
  var mist = 0.0;
  for (var k = 0u; k < 4u; k++) {
    if (k >= clicks) {
      break;
    }
    let idx = clicks - 1u - k;
    let age = t - u.ripples[idx].z;
    if (u.ripples[idx].z <= 0.0 || age < 0.0 || age > 4.0) {
      continue;
    }
    let c = genFlipY(genRippleUv(idx)) * asp + vec2<f32>(0.0, 0.035 * age) + wind * age * 0.6;
    let r = 0.05 + 0.24 * (1.0 - exp(-2.2 * age));
    let d = p - c;
    let roll = vnoise(d * 11.0 / (0.5 + r) + vec2<f32>(age * 0.7, f32(idx) * 5.0)) * 0.6
             + vnoise(d * 29.0 + vec2<f32>(-age, 9.0)) * 0.4;
    mist += exp(-dot(d, d) / (r * r)) * (0.35 + 1.1 * roll) * smoothstep(0.0, 0.08, age) * exp(-1.1 * age) * smoothstep(4.0, 3.0, age);
  }
  mist = min(mist, 1.6);

  // ── Lit bank: vapour rolls out low from the head on the drop, and with
  // the segment surge as far as the music is loud.
  let bd = length((p - head) / vec2<f32>(1.15, 0.72));
  var bank = 0.0;
  for (var k = 0u; k < min(clicks, 4u); k++) {
    let start = u.ripples[clicks - 1u - k].z;
    if (start > 0.0) {
      bank = max(bank, bankRoll(bd, t - start));
    }
  }
  if (loud > 0.0) {
    bank = max(bank, 0.7 * loud * bankRoll(bd, (segmentPhase(t, SEGMENT_10S, 0.0) - 0.7) * SEGMENT_10S));
  }
  if (bank > 0.0) {
    let bq = (p - wind) * vec2<f32>(4.2, 6.5);
    let curl = vec2<f32>(vnoise(bq * 0.8 + vec2<f32>(t * 0.21, 4.0)), vnoise(bq * 0.8 + vec2<f32>(9.0, -t * 0.17))) - 0.5;
    let billow = vnoise(bq + curl * 2.4 + vec2<f32>(0.0, t * 0.35)) * 0.65 + vnoise(bq * 2.7 - curl * 3.1 + vec2<f32>(5.0, t * 0.5)) * 0.35;
    // Thick at the grass, torn at the top.
    let high = clamp((head.y - p.y) / 0.62, 0.0, 1.0);
    bank *= smoothstep(0.75 * high, 0.75 * high + 0.4, billow) * (1.0 - 0.55 * high);
  }
  // Fine grains hanging in the mist and the spray.
  let gp = p / 0.0075 + vec2<f32>(0.0, -t * 2.0);
  let g1 = hash21(gp);
  let gd = fract(gp) - vec2<f32>(0.3 + 0.4 * g1, 0.5);
  let grain = step(0.72, g1) * exp(-dot(gd, gd) * 26.0) * (0.5 + 0.5 * sin(t * (4.0 + 6.0 * g1) + g1 * 90.0));

  // ── Lasers. The clock is free of audio; mids push by a bounded phase.
  let width = 0.0021 * (1.0 + 0.3 * bass + 0.5 * drop);
  let gain = 1.7 * power * (0.85 + 0.45 * bass) * (1.0 + 1.3 * drop);
  let cy = laserFan(p, vec2<f32>(-0.02, 0.2), 0.26, sweep, width) * gain;
  let mg = laserFan(p, vec2<f32>(aspect + 0.02, 0.16), TAU * 0.5 - 0.3, sweep * 0.87 + 2.0, width) * gain;
  let beams = LAWN_CYAN * cy + LAWN_MAGENTA * mg;

  // Clear air shows almost nothing; water shows everything.
  let wet = min(sheet * 1.1 + mist * 1.2, 2.2);
  let glitter = min(drops * 2.6 + grain * (mist + 0.6 * sheet) * 3.0, 5.0);
  let caught = beams * (0.1 + 1.5 * wet + 1.2 * glitter);
  // Between beams, spray picks up the spill of the fan nearest to it.
  let near = smoothstep(0.0, aspect, p.x);
  let spill = mix(LAWN_CYAN, LAWN_MAGENTA, near) * power;
  let ambient = (vec3<f32>(0.32, 0.4, 0.5) * 0.4 + spill * (0.22 + 0.7 * drop)) * (sheet * 0.45 + drops * 0.8 + mist * 0.55 + grain * mist);

  // Both fans show through the bank as soft shafts.
  var shafts = vec3<f32>(0.0);
  if (bank > 0.0) {
    let sc = laserFan(p, vec2<f32>(-0.02, 0.2), 0.26, sweep, 0.013);
    let sm = laserFan(p, vec2<f32>(aspect + 0.02, 0.16), TAU * 0.5 - 0.3, sweep * 0.87 + 2.0, 0.013);
    shafts = ((LAWN_CYAN * sc + LAWN_MAGENTA * sm) * 0.95 + spill * 0.16) * power * bank + vec3<f32>(0.05, 0.06, 0.08) * bank;
  }

  // ── Caustics: lit water leaves light in A, which sinks and lingers.
  let sink = vec2<f32>(0.25 * (vnoise(p * 6.0 + vec2<f32>(t * 0.3, 0.0)) - 0.5), -0.7 * dimsF.y / 1024.0);
  var past = vec3<f32>(0.0);
  if (inited) {
    past = histLerp(vec2<f32>(coord) + 0.5 + vec2<f32>(sink.x, sink.y * sgn), dimsI);
  }
  let feed = beams * (wet * 0.5 + min(glitter, 3.0) * 0.8) * 0.16;
  let kept = min(past * mix(0.93, 0.992, memory) + feed, vec3<f32>(HIST_CAP));
  var stored = vec4<f32>(kept, 1.0);
  let net = causticNet(p, t);

  // ── Picture, bent a little by the water in front of it.
  let lens = vec2<f32>(clamp(bend * 1.6, -0.012, 0.012), 0.004 * mist);
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var seenThrough = vec3<f32>(0.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    seenThrough = sampleSrc(scr + lens / asp);
  } else {
    src = vec4<f32>(backyard(scr, aspect, t, pxH), 1.0);
    seenThrough = backyard(scr + lens / asp, aspect, t, pxH);
  }
  // Caustics land on what is there: brighter on lit surfaces.
  let land = 0.45 + 0.9 * smoothstep(0.02, 0.5, luma(seenThrough)) + 0.5 * smoothstep(0.6, 0.95, scr.y);
  let neon = kept * (0.22 + 2.3 * net) * land * mix(0.35, 1.25, memory);

  let emissive = clamp(caught + ambient + neon + bows + shafts, vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive);
  // The brass head on the grass.
  let hq = p - head;
  let brass = 1.0 - smoothstep(0.0, 0.002, min(sdBox(hq - vec2<f32>(0.0, 0.03), vec2<f32>(0.007, 0.03)), sdCapsule(hq, vec2<f32>(-0.016, 0.0), vec2<f32>(0.016, 0.0), 0.006)));
  let base = mix(clamp(seenThrough, vec3<f32>(0.0), vec3<f32>(1.0)), vec3<f32>(0.16, 0.11, 0.05), brass);
  let lit = base + light * (vec3<f32>(1.0) - base);
  let cover = brass;

  // ── Face guard, default off: inside the ellipse the source is untouched.
  let faceR = clamp(u.zoom_params.w, 0.0, 1.0) * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let shown = luma(light) * guard;
  let outCol = faceGuardApply(src, vec4<f32>(lit, clamp(max(src.a, max(luma(light), cover)), 0.0, 1.0)), guard);
  textureStore(writeTexture, coord, outCol);

  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depthIn, 0.85, shown), 0.0, 1.0), 0.0, 0.0, 0.0));

  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(ptrUv, hold, 1.0 + seen);
  } else if (coord.x == 1 && coord.y == 0) {
    stored = vec4<f32>(wind, midsE, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
