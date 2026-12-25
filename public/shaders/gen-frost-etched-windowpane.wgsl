// ═══════════════════════════════════════════════════════════════════
//  Frost Etched Windowpane
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): crazing (click: the warm halo shocks the ice round it, and
//         branching hairline cracks run out through whatever ice is left, then heal);
//         breath fog (held: a fog bank condenses round the melted portal, puts a
//         corona round the lights behind it and clears from the edge inward); crystal
//         colours (mids: ice against the polarised dusk sky shows interference
//         colours, by thickness and grain direction); struck leads (treble hits tap
//         the cames, and a line of glitter runs from the lead up the ferns)
//  Ideas: frost as a growing front, not a mask: a pixel freezes only once a
//         neighbour has, and the front runs fast along fern stems and slowly between
//         them, so ferns creep in from the leads and close up again the same way; the
//         ice left behind is a height field that bends and softens the view; warm
//         breath turns ice into water that beads, runs and then freezes from the rim;
//         candlelight inside, blue dusk outside, both caught in the relief
//  A packing: raw (ice thickness 0..1, melt water 0..1, ice relief height, warmth
//         0..1) from row 1 up. Row 0 = state: 0 = (fract time, magic, pointer x,
//         pointer y in screen heights, y up), 1 = (eased bass, mids, treble, picture
//         seen 0..1), 2 = (held, 0, 0, 0), 3 = breath fog (x, y, amount 0..1, radius),
//         4 = (slow treble level a hit must beat, front travel, front strength, 0).
// ═══════════════════════════════════════════════════════════════════
//  With a picture bound, the pane covers that picture. With none (or a black
//  one), it looks out on a snowy village at dusk with two candles on the sill.
//  All drawing is done in screen space, y up, x in screen heights. Storage row 0
//  is the screen bottom with no source and the top with one.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const FW_TAU: f32 = 6.28318530718;
const FW_MAGIC: f32 = 0.3828125;
const FW_COLS: f32 = 3.0;
const FW_ROWS: f32 = 2.0;
const FW_LEAD: f32 = 0.0085;         // half width of a lead came
const FW_CLICKS: u32 = 4u;

fn fwAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The scene value that the tone curve maps back to y, so clear glass shows the picture as it is.
fn fwUnAces(y: vec3<f32>) -> vec3<f32> {
  let c = clamp(y, vec3<f32>(0.0), vec3<f32>(0.97));
  let a = 2.51 - 2.43 * c;
  let b = 0.03 - 0.59 * c;
  return (sqrt(b * b + 0.56 * a * c) - b) / (2.0 * a);
}

fn fwHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn fwNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = fwHash(i);
  let b = fwHash(i + vec2<f32>(1.0, 0.0));
  let c = fwHash(i + vec2<f32>(0.0, 1.0));
  let d = fwHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn fwLoad(c: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, c, 0);
}

fn fwSegment(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ba = b - a;
  let h = clamp(dot(p - a, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(p - a - ba * h);
}

// Fern relief along one lead: s runs along it, d away from it. 0..1.
fn fwFern(s: f32, d: f32, seed: f32, size: f32, fine: f32) -> f32 {
  let g = s / size;
  var best = 0.0;
  for (var i = -1; i <= 1; i++) {
    let c = floor(g) + f32(i);
    let h1 = fwHash(vec2<f32>(c, seed));
    let h2 = fwHash(vec2<f32>(c + 0.5, seed + 3.0));
    let len = size * (1.5 + 1.5 * h2);
    let k = d / len;
    if (k > 1.0) { continue; }
    // The stem leaves at an angle and curls over.
    let lean = (h1 - 0.5) * 0.9;
    let curl = (h2 - 0.5) * 1.5;
    let x = s - (c + 0.25 + 0.5 * h1) * size - lean * d - curl * d * k * 0.6;
    let ax = abs(x);
    let leaf = size * 0.62 * pow(max(1.0 - k, 0.0), 0.75) * (0.35 + 0.65 * smoothstep(0.0, 0.18, k));
    if (ax > leaf) { continue; }
    // Barbs at sixty degrees, and finer barbs along each of those.
    let gap = size * mix(0.115, 0.085, k);
    let b = (d - ax * 0.62 + 0.012 * sin(ax * 90.0 + c)) / gap;
    let across = abs(fract(b) - 0.5) * 2.0;
    let out = 1.0 - ax / leaf;
    let barb = smoothstep(0.75, 0.05, across) * smoothstep(0.0, 0.25, out);
    let m = fract((ax * 1.18 - across * gap * 0.55) / (gap * 0.42));
    let sub = (1.0 - abs(m * 2.0 - 1.0)) * smoothstep(1.0, 0.3, across) * fine;
    let stem = smoothstep(size * 0.030, 0.0, ax) * smoothstep(1.0, 0.8, k);
    best = max(best, max(stem, barb * 0.62 + sub * 0.34 * smoothstep(0.0, 0.2, out)) * (1.0 - 0.35 * k));
  }
  return best;
}

struct Pane {
  d: f32,        // distance to the nearest lead
  fern: f32,     // fern relief 0..1
  id: vec2<f32>,
}

fn fwPane(p: vec2<f32>, aspect: f32, px: f32) -> Pane {
  let size = vec2<f32>(aspect / FW_COLS, 1.0 / FW_ROWS);
  let id = clamp(floor(p / size), vec2<f32>(0.0), vec2<f32>(FW_COLS - 1.0, FW_ROWS - 1.0));
  let q = p - id * size;
  let e = vec4<f32>(q.x, size.x - q.x, q.y, size.y - q.y);
  let fine = smoothstep(0.0045, 0.0018, px);
  let seed = id.x * 7.0 + id.y * 31.0;
  var f = 0.0;
  f = max(f, fwFern(q.y, e.x, seed + 1.0, 0.135, fine));
  f = max(f, fwFern(q.y, e.y, seed + 2.0, 0.150, fine));
  f = max(f, fwFern(q.x, e.z, seed + 3.0, 0.165, fine));
  f = max(f, fwFern(q.x, e.w, seed + 4.0, 0.125, fine));
  // A short second growth fills the corners.
  f = max(f, 0.8 * fwFern(q.x + 0.03, min(e.z, e.w), seed + 5.0, 0.062, fine * 0.5));
  f = max(f, 0.8 * fwFern(q.y + 0.02, min(e.x, e.y), seed + 6.0, 0.056, fine * 0.5));
  return Pane(min(min(e.x, e.y), min(e.z, e.w)) - FW_LEAD, f, id);
}

fn fwDisc(p: vec2<f32>, c: vec2<f32>, r: f32, soft: f32) -> f32 {
  return smoothstep(r + soft, r - soft, length(p - c));
}

// Stand-in view: a village under falling snow at blue dusk. soft = blur radius.
fn fwVillage(p: vec2<f32>, aspect: f32, t: f32, soft: f32, glint: f32) -> vec3<f32> {
  let x = p.x / aspect;
  let s = 0.003 + soft;
  var c = mix(vec3<f32>(0.20, 0.17, 0.30), vec3<f32>(0.020, 0.045, 0.15), smoothstep(0.30, 0.95, p.y));
  c += vec3<f32>(0.34, 0.15, 0.09) * exp(-max(p.y - 0.33, 0.0) * 9.0) * 0.55;
  let md = length(p - vec2<f32>(0.23 * aspect, 0.80));
  c += vec3<f32>(0.75, 0.82, 0.95) * smoothstep(0.042 + s, 0.042 - s, md) * 0.9 + vec3<f32>(0.10, 0.14, 0.24) * exp(-md * 7.0);
  // Far hills, near hill, both snowed over.
  let h1 = 0.36 + 0.045 * sin(x * 7.0 + 1.0) + 0.02 * sin(x * 17.0);
  c = mix(c, vec3<f32>(0.075, 0.105, 0.21), smoothstep(h1 + s, h1 - s, p.y));
  // Pines on the ridge.
  for (var i = 0; i < 9; i++) {
    let fi = f32(i);
    let h = fwHash(vec2<f32>(fi, 61.0));
    let bx = (fi + 0.2 + 0.6 * h) / 9.0 * aspect;
    let by = 0.27 + 0.03 * sin(bx * 3.3);
    let tall = 0.13 + 0.11 * h;
    let k = clamp((p.y - by) / tall, 0.0, 1.0);
    let tier = 0.75 + 0.25 * fract(k * -5.0);
    let w = (1.0 - k) * tall * 0.30 * tier;
    let m = smoothstep(s, -s, abs(p.x - bx) - w) * step(by, p.y) * smoothstep(1.0, 0.98, k);
    c = mix(c, mix(vec3<f32>(0.012, 0.030, 0.042), vec3<f32>(0.20, 0.27, 0.42), smoothstep(0.72, 1.0, tier) * 0.35), m);
  }
  let h2 = 0.265 + 0.035 * sin(x * 5.2 + 3.7);
  let ground = smoothstep(h2 + s, h2 - s, p.y);
  c = mix(c, mix(vec3<f32>(0.085, 0.12, 0.25), vec3<f32>(0.15, 0.19, 0.34), smoothstep(0.0, h2, p.y)), ground);
  // Three cottages with lit windows, and their light on the snow.
  for (var i = 0; i < 3; i++) {
    let fi = f32(i);
    let b = vec2<f32>((0.40 + 0.215 * fi) * aspect, 0.245 - 0.018 * sin(fi * 2.0));
    let q = p - b;
    let hw = 0.062 - 0.008 * fi;
    let wall = max(abs(q.x) - hw, abs(q.y - 0.03) - 0.034);
    c = mix(c, vec3<f32>(0.045, 0.028, 0.030), smoothstep(s, -s, wall));
    let roof = max(abs(q.x) * 0.75 + q.y - 0.118, 0.056 - q.y);
    c = mix(c, vec3<f32>(0.33, 0.40, 0.56), smoothstep(s, -s, roof));
    let win = max(abs(abs(q.x) - 0.026) - 0.011, abs(q.y - 0.030) - 0.014);
    c += vec3<f32>(1.0, 0.50, 0.13) * (smoothstep(s, -s, win) * 1.6 + 0.20 * exp(-length(q - vec2<f32>(0.0, 0.01)) * 20.0));
    c += vec3<f32>(0.50, 0.20, 0.05) * exp(-length(q * vec2<f32>(1.0, 2.4) + vec2<f32>(0.0, 0.10)) * 14.0) * 0.55;
  }
  // A string of far lamps, out of focus.
  for (var i = 0; i < 11; i++) {
    let fi = f32(i);
    let h = fwHash(vec2<f32>(fi, 12.0));
    let a = vec2<f32>((fi + 0.5) / 11.0 * aspect, 0.48 + 0.16 * h - 0.10 * sin(fi / 10.0 * 3.14159));
    let r = 0.017 + 0.021 * fwHash(vec2<f32>(fi, 5.0));
    let hue = select(select(vec3<f32>(1.0, 0.60, 0.22), vec3<f32>(1.0, 0.16, 0.12), i % 3 == 0), vec3<f32>(0.20, 0.85, 0.45), i % 4 == 1);
    let tw = 0.7 + 0.3 * sin(t * (0.5 + h) + fi * 2.4);
    let rim = 0.65 + 0.35 * smoothstep(r * 0.5, r, length(p - a));
    c += hue * fwDisc(p, a, r + soft * 0.5, 0.004 + soft * 0.5) * rim * tw * 0.85 / (1.0 + soft * 40.0);
  }
  // Snowfall in three depths; the near flakes are soft discs.
  for (var l = 0; l < 3; l++) {
    let fl = f32(l);
    let sc = 15.0 - 4.4 * fl;
    let g = vec2<f32>(p.x + 0.05 * sin(t * 0.35 + p.y * 4.0 + fl * 2.0), p.y + t * (0.035 + 0.025 * fl)) * sc;
    let id = floor(g);
    let h = fwHash(id + vec2<f32>(fl * 41.0, 7.0));
    let hh = fwHash(id + vec2<f32>(9.0, fl * 13.0));
    let o = 0.28 + 0.44 * vec2<f32>(h, hh);
    let r = 0.09 + 0.07 * hh;
    let blur = 0.05 + soft * sc * 0.7;
    let m = smoothstep(r + blur, r - 0.05, length(fract(g) - o)) * step(0.36, h);
    let spark = pow(0.5 + 0.5 * sin(t * (1.2 + 2.0 * h) + h * 60.0), 10.0) * glint;
    c += vec3<f32>(0.62, 0.72, 0.92) * m * (0.17 + 0.05 * fl + 1.1 * spark) / (1.0 + soft * 22.0);
  }
  return c;
}

// Straight runs with sharp turns, as ice breaks. -0.5..0.5.
fn fwKink(x: f32, key: f32) -> f32 {
  let i = floor(x);
  return mix(fwHash(vec2<f32>(i, key)), fwHash(vec2<f32>(i + 1.0, key)), x - i) - 0.5;
}

// Hairline cracks in shocked ice round a click: spokes that wander and fork, tied by short
// arcs. d = offset from the click, reach = how far they have run. 0..1.
fn fwCraze(d: vec2<f32>, reach: f32, seed: f32, wide: f32) -> f32 {
  let r = length(d);
  if (r < 0.10 || r > reach) { return 0.0; }
  let a = atan2(d.y, d.x) / FW_TAU;
  var c = 0.0;
  for (var k = 0; k < 2; k++) {
    let cnt = 11.0 + 13.0 * f32(k);
    let v = a * cnt + 0.10 * sin(r * 9.0 + seed * 40.0 + f32(k) * 2.0);
    let id = round(v);
    let key = vec2<f32>(id - cnt * floor(id / cnt) + 50.0 * f32(k), seed);
    let h = fwHash(key);
    let kink = fwKink(r * 13.0, h * 90.0) * 0.62 + fwKink(r * 47.0, h * 50.0) * 0.13;
    let off = abs(v - id - kink * 0.8) / cnt * FW_TAU * r;
    // The forks start further out, and every crack has its own length.
    let run = smoothstep(0.0, 0.05, reach * (0.50 + 0.50 * h) - r) * smoothstep(0.0, 0.03, r - f32(k) * (0.27 + 0.12 * h));
    c = max(c, smoothstep(wide, 0.0, off) * run * (1.0 - 0.35 * f32(k)));
    if (k == 0) {
      let g = r / 0.085 + 0.5 * h + (a * cnt - id) * (h - 0.5) * 1.6;
      let tie = step(0.52, fwHash(vec2<f32>(key.x + 7.0, floor(g + 0.5))));
      c = max(c, smoothstep(wide, 0.0, abs(g - round(g)) * 0.085) * tie * run * 0.55);
    }
  }
  return c;
}

// Corona that fog puts round the lights behind it: white heart, blue-green, then a red ring.
fn fwCorona(d: f32, r: f32) -> vec3<f32> {
  let k = vec3<f32>(d) / (r * vec3<f32>(1.30, 1.08, 0.90));
  let ring = (k - 1.0) * 4.5;
  return exp(-k * k * 3.0) * 0.55 + exp(-ring * ring) * 0.45;
}

struct Eye {
  aspect: f32,
  t: f32,
  source: bool,
  glint: f32,
}

// What is behind the glass at screen point p, blurred by `soft` screen heights. a = source alpha.
fn fwBehind(p: vec2<f32>, e: Eye, soft: f32) -> vec4<f32> {
  if (!e.source) {
    let v = fwVillage(p, e.aspect, e.t, soft, e.glint);
    return vec4<f32>(v * (0.30 + 0.55 * clamp(dot(v, vec3<f32>(0.4)), 0.0, 1.0)), 1.0);
  }
  let uv = vec2<f32>(p.x / e.aspect, 1.0 - p.y);
  let r = vec2<f32>(soft / e.aspect, soft);
  var s = textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  if (soft > 0.0008) {
    // Two offset rings are enough for milky glass.
    for (var i = 0; i < 10; i++) {
      let a = f32(i) * 2.39996;
      let o = vec2<f32>(cos(a), sin(a)) * r * sqrt((f32(i) + 0.7) / 10.0) * 1.5;
      s += textureSampleLevel(readTexture, u_sampler, clamp(uv + o, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    }
    s /= 11.0;
  }
  return vec4<f32>(fwUnAces(s.rgb), s.a);
}

// One candle on the sill: flame and its light. xyz = colour added, w = wax cover.
fn fwCandle(p: vec2<f32>, at: vec2<f32>, tall: f32, t: f32, seed: f32, bass: f32) -> vec4<f32> {
  let sway = 0.006 * sin(t * 2.3 + seed) + 0.003 * sin(t * 5.9 + seed * 2.0);
  let q = p - at;
  let wax = smoothstep(0.0015, -0.0015, max(abs(q.x) - 0.021, abs(q.y - tall * 0.5) - tall * 0.5));
  let f = q - vec2<f32>(0.0, tall + 0.012);
  let k = clamp(f.y / 0.075, 0.0, 1.0);
  let bend = f.x - sway * k * k * 2.0;
  let w = 0.0145 * sqrt(max(k, 0.0)) * (1.0 - k) * 2.3;
  let body = smoothstep(0.004, -0.004, abs(bend) - w) * step(0.0, f.y) * step(f.y, 0.075);
  let core = exp(-dot(vec2<f32>(bend * 1.7, f.y - 0.026), vec2<f32>(bend * 1.7, f.y - 0.026)) * 3400.0);
  let flick = 1.0 + 0.07 * sin(t * 7.0 + seed * 3.0) * sin(t * 4.1 + seed) + 0.22 * bass;
  let d = length(f - vec2<f32>(0.0, 0.03));
  var c = vec3<f32>(1.0, 0.50, 0.12) * body * 1.7 + vec3<f32>(1.0, 0.86, 0.52) * core * 1.8;
  c += vec3<f32>(1.0, 0.40, 0.09) * (0.20 * exp(-d * 13.0) + 0.060 * exp(-d * 3.6)) * flick;
  return vec4<f32>(c, wax);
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
  let px = 1.0 / max(dimsF.y, 1.0);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;

  let creep = clamp(u.zoom_params.x, 0.0, 1.0);
  let chill = clamp(u.zoom_params.y, 0.0, 1.0);
  let bendAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let glintAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = fwLoad(vec2<i32>(0, 0));
  let live = abs(s0.y - FW_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(fwLoad(vec2<i32>(1, 0)), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let s2 = select(vec4<f32>(0.0), clamp(fwLoad(vec2<i32>(2, 0)), vec4<f32>(0.0), vec4<f32>(1.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 5.0), vec3<f32>(11.0, 11.0, 26.0), bands > s1.xyz)));
  let held = s2.x + (select(0.0, 1.0, down) - s2.x) * (1.0 - exp(-dt * 7.0));

  // Idea 4: a treble hit that beats the running level taps the leads.
  let s4 = select(vec4<f32>(0.0), clamp(fwLoad(vec2<i32>(4, 0)), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let slow = max(s4.x + (bands.z - s4.x) * (1.0 - exp(-dt * 1.6)) - 0.002 * dt, 0.0);
  var tapAt = s4.y + dt * 0.42;
  var tap = max(s4.z * exp(-dt * 2.0) - 0.04 * dt, 0.0);
  if (live && bands.z > slow * 1.25 + 0.12 && (tap < 0.02 || s4.y > 0.15)) {
    tapAt = 0.0;
    tap = min(0.45 + 0.7 * bands.z, 1.2);
  }
  tapAt = select(0.0, min(tapAt, 1.0), tap > 0.0);

  // Is a picture bound? The generator stage clears the source to black. A dark
  // moment in a video must not drop to the village, so the answer lingers.
  var probe = 0.0;
  for (var i = 0; i < 16; i++) {
    let o = vec2<f32>(f32(i % 4) + 0.5, f32(i / 4) + 0.5) * 0.25;
    probe = max(probe, dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0)));
  }
  let seen = select(max(s1.w - dt * 0.4, 0.0), 1.0, probe > 0.02);
  let hasSource = seen > 0.0;
  let ySign = select(1, -1, hasSource);
  let p = vec2<f32>(suv.x * aspect, select(suv.y, 1.0 - suv.y, hasSource));
  // genPointerUv() is the pointer with y up, which is this shader's drawing space in both modes.
  let ptr = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(aspect, 1.0);
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(-1.0), vec2<f32>(8.0)), live);
  let pane = fwPane(p, aspect, px);
  let onLead = pane.d < 0.0;

  // Idea 2: breath hangs where it was breathed, and shrinks once it stops.
  let s3 = select(vec4<f32>(0.0), clamp(fwLoad(vec2<i32>(3, 0)), vec4<f32>(-1.0), vec4<f32>(8.0)), live);
  var fog = vec4<f32>(s3.xy, max(s3.z * exp(-dt * 0.30) - 0.05 * dt, 0.0), max(s3.w * exp(-dt * 0.22) - 0.01 * dt, 0.0));
  if (down && live) {
    let at = select(mix(s3.xy, ptr, 1.0 - exp(-dt * 2.6)), ptr, s3.z < 0.02);
    fog = vec4<f32>(at, s3.z + (1.0 - s3.z) * (1.0 - exp(-dt * 1.5)), s3.w + (0.36 - s3.w) * (1.0 - exp(-dt * 1.7)));
  }
  if (fog.z <= 0.0) { fog = vec4<f32>(0.0); }

  // ── Frost, water and warmth.
  let lo = vec2<i32>(0, 1);
  let hi = dimsI - 1;
  let up = vec2<i32>(0, ySign);
  let cSelf = clamp(coord, lo, hi);
  let me = fwLoad(cSelf);
  let nR = fwLoad(clamp(cSelf + vec2<i32>(1, 0), lo, hi));
  let nL = fwLoad(clamp(cSelf - vec2<i32>(1, 0), lo, hi));
  let nU = fwLoad(clamp(cSelf + up, lo, hi));
  let nD = fwLoad(clamp(cSelf - up, lo, hi));
  let dA = fwLoad(clamp(cSelf + vec2<i32>(1, 1), lo, hi)).x;
  let dB = fwLoad(clamp(cSelf + vec2<i32>(-1, 1), lo, hi)).x;
  let dC = fwLoad(clamp(cSelf + vec2<i32>(1, -1), lo, hi)).x;
  let dD = fwLoad(clamp(cSelf + vec2<i32>(-1, -1), lo, hi)).x;

  // How far in the cold reaches, and how thick the ice may get here.
  let wob = fwNoise(p * 7.0) * 0.09 + fwNoise(p * 19.0) * 0.03;
  let reach = mix(0.015, 0.30, creep);
  let inset = pane.d + wob - 0.06;
  let body = clamp((reach - inset + 0.13 * (pane.fern - 0.25)) / 0.10, 0.0, 1.0);
  let limit = body * clamp(0.42 + 0.75 * pane.fern + 0.20 * creep, 0.0, 1.0);
  let early = clamp((reach * 0.55 - inset + 0.13 * (pane.fern - 0.25)) / 0.10, 0.0, 1.0);
  var ice = early * clamp(0.42 + 0.75 * pane.fern, 0.0, 1.0);
  var water = 0.0;
  var warm = 0.0;
  if (live) {
    ice = clamp(me.x, 0.0, 1.0);
    water = clamp(me.y, 0.0, 1.0);
    warm = clamp(me.w, 0.0, 1.0);
  }
  // Breath and fingertip: a soft round-ended stroke from last frame's pointer to this one.
  let stroke = fwSegment(p, ptrWas, ptr) + (fwNoise(p * 26.0) - 0.5) * 0.014;
  let tip = mix(0.075, 0.135, held);
  var heat = smoothstep(tip, tip * 0.45, stroke) * mix(0.75, 1.0, held);
  // A click breathes a warm round halo on the glass.
  var haloRim = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, FW_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 1.6) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let rad = 0.235 * (1.0 - exp(-age * 3.4));
    let d = length(p - c) + (fwNoise(p * 17.0) - 0.5) * 0.030;
    heat = max(heat, smoothstep(rad, rad - 0.035, d) * (1.0 - smoothstep(0.9, 1.5, age)));
    let w = (d - rad) / 0.016;
    haloRim += exp(-w * w) * (1.0 - smoothstep(0.2, 1.3, age));
  }
  let cool = mix(0.22, 0.95, chill);
  warm = max(warm * exp(-dt * cool), heat);
  let melt = min(ice, dt * 5.0 * warm * smoothstep(0.12, 0.6, warm));
  ice -= melt;
  water += melt * 0.85;
  // The front: only a pixel beside ice (or beside the cold lead) can freeze.
  let beside = max(max(max(nR.x, nL.x), max(nU.x, nD.x)), max(max(dA, dB), max(dC, dD)));
  let seedIce = select(0.0, 1.0, pane.d < 0.006);
  let ready = smoothstep(0.10, 0.22, max(beside, seedIce)) * (1.0 - smoothstep(0.08, 0.22, warm));
  let pace = mix(0.35, 1.7, chill) * dimsF.y / 360.0;
  let grow = min(max(limit - ice, 0.0), dt * pace * ready * (0.35 + 6.0 * pane.fern * pane.fern));
  ice += grow;
  ice -= min(max(ice - limit, 0.0), dt * 0.20);
  water = clamp(water - grow * 0.9 - water * dt * mix(0.05, 0.14, chill), 0.0, 1.0);
  // Beads slide: water is handed down a little, in narrow tracks.
  if (live) {
    let track = smoothstep(0.62, 0.80, fwNoise(vec2<f32>(p.x * 75.0, p.y * 1.5)));
    water = mix(water, max(water, clamp(nU.y, 0.0, 1.0) * 0.985), track * min(dt * 16.0, 0.9) * step(0.30, nU.y));
  }
  if (onLead) {
    ice = 0.55;
    water = 0.0;
  }
  let relief = ice * (0.25 + 0.75 * pane.fern);

  // ── Optics. The relief is last frame's, so its slope needs no extra fern lookups.
  var slope = vec2<f32>(0.0);
  if (live && !onLead) {
    slope = vec2<f32>(nR.z - nL.z, nU.z - nD.z) * 0.5 * dimsF.y / 360.0;
  }
  slope = clamp(slope, vec2<f32>(-0.5), vec2<f32>(0.5));
  let wet = water * (1.0 - smoothstep(0.05, 0.35, ice));

  // Beads of dew: two sizes, each a tiny lens that turns the view upside down.
  var bead = 0.0;
  var beadN = vec2<f32>(0.0);
  for (var l = 0; l < 2; l++) {
    let sc = 34.0 + 38.0 * f32(l);
    let g = p * sc;
    let id = floor(g);
    let h = fwHash(id + vec2<f32>(f32(l) * 19.0, 3.0));
    let h2 = fwHash(id + vec2<f32>(4.0, f32(l) * 29.0));
    let r = (0.16 + 0.24 * h) * smoothstep(0.15 + 0.55 * h2, 0.45 + 0.55 * h2, water * 1.25);
    let d = (fract(g) - 0.5 - 0.22 * (vec2<f32>(h, h2) - 0.5)) * vec2<f32>(1.0, 0.86);
    let k = length(d) / max(r, 0.01);
    if (k < 1.0 && r > 0.04) {
      bead = smoothstep(1.0, 0.75, k);
      beadN = d / max(r, 0.01);
    }
  }
  bead *= 1.0 - smoothstep(0.05, 0.25, ice);

  let eye = Eye(aspect, t, hasSource, glintAmt * (0.35 + 1.6 * env.x + 0.8 * env.z));
  let bend = slope * mix(0.02, 0.30, bendAmt) + (vec2<f32>(fwNoise(p * 5.0), fwNoise(p * 5.0 + 40.0)) - 0.5) * 0.007 * bendAmt
           - beadN * bead * 0.075;
  let milk = smoothstep(0.08, 0.75, ice);
  var mist = 0.0;
  if (fog.z > 0.0 && !onLead) {
    let fd = length(p - fog.xy) + (fwNoise(p * 9.0) - 0.5) * 0.09 + (fwNoise(p * 31.0) - 0.5) * 0.025;
    // Warm glass stays clear, beads have drunk their fog, and ice hides it.
    mist = fog.z * smoothstep(fog.w, fog.w * 0.45, fd) * (1.0 - smoothstep(0.30, 0.75, warm)) * (1.0 - 0.75 * milk) * (1.0 - 0.8 * bead);
  }
  let soft = milk * mix(0.006, 0.040, bendAmt) + wet * 0.004 * (1.0 - bead) + 0.016 * mist;
  let view = fwBehind(p + bend, eye, soft);
  var col = view.rgb;
  // Thick relief splits the view a little: red and blue leave at other angles.
  if (hasSource && milk > 0.02) {
    let fr = fwBehind(p + bend * 1.35, eye, 0.0).r;
    let fb = fwBehind(p + bend * 0.65, eye, 0.0).b;
    col = mix(col, vec3<f32>(fr, col.g, fb), 0.25 * milk * bendAmt);
  }

  // ── Light on the ice: dusk through it, candles across it.
  let flameA = vec2<f32>(0.845 * aspect, 0.215);
  let flameB = vec2<f32>(0.905 * aspect, 0.160);
  let toA = flameA - p;
  let near = 0.05 / (0.05 + dot(toA, toA));
  let nrm = normalize(vec3<f32>(-slope * 9.0, 1.0));
  let warmL = normalize(vec3<f32>(toA, 0.16));
  let coldL = normalize(vec3<f32>(-0.45, 0.72, 0.42));
  let warmLit = pow(clamp(dot(nrm, warmL), 0.0, 1.0), 2.0) * near * select(1.0, 0.35, hasSource);
  let coldLit = clamp(dot(nrm, coldL), 0.0, 1.0);
  let around = dot(view.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let base = mix(vec3<f32>(0.022, 0.040, 0.090), view.rgb + vec3<f32>(0.02, 0.03, 0.06), 0.45);
  var frost = base * (0.55 + 0.95 * pane.fern) + vec3<f32>(0.26, 0.36, 0.52) * coldLit * (0.06 + 0.85 * pane.fern * pane.fern) * (0.40 + 1.5 * around);
  frost += vec3<f32>(1.0, 0.52, 0.18) * warmLit * (0.18 + 0.75 * pane.fern);
  let opaque1 = clamp(milk * (0.34 + 0.62 * relief), 0.0, 0.94);
  col = mix(col, frost, opaque1);

  // Idea 3: crystal colours. Retardation grows with the ice; a barb goes dark when its grain
  // lies along the sky's polarisation.
  let polar = smoothstep(0.03, 0.55, env.y);
  if (polar > 0.0 && ice > 0.02 && !onLead) {
    let late = 0.35 + 1.5 * ice + 0.9 * pane.fern + 0.5 * fwNoise(p * 8.0);
    let grain = FW_TAU * fwNoise(p * 5.0 + 60.0) + slope.x * 9.0 - slope.y * 7.0 + 0.5 * sin(t * 0.23);
    let through = 0.25 + 0.75 * sin(grain) * sin(grain);
    let fringe = 0.5 - 0.5 * cos(FW_TAU * late * vec3<f32>(0.80, 1.0, 1.26));
    let hue = fringe * through * polar * milk * (0.35 + 0.65 * pane.fern);
    col = col * (1.0 - 0.45 * polar * milk * (1.0 - fringe)) + hue * (0.10 + 1.05 * around + 0.14 * near) * (0.6 + 0.6 * min(env.y, 1.2));
  }

  // Refreezing rim: a wet bright line where ice stops.
  let edgeIce = abs(nR.x - nL.x) + abs(nU.x - nD.x);
  let rim = select(0.0, smoothstep(0.10, 0.55, edgeIce) * smoothstep(0.02, 0.35, water + 0.6 * warm), live && !onLead);
  col += (vec3<f32>(0.50, 0.72, 0.95) * 0.50 + vec3<f32>(1.0, 0.6, 0.3) * warmLit) * rim * (0.35 + 0.8 * around);
  // Dew: dark lower edge, bright spot, faint film.
  col *= 1.0 - 0.38 * bead * smoothstep(0.1, 0.95, length(beadN)) * smoothstep(0.5, -0.8, beadN.y * -1.0);
  let spot = beadN - vec2<f32>(-0.32, 0.38);
  col += (vec3<f32>(0.75, 0.86, 1.0) * (0.25 + 0.9 * around) + vec3<f32>(1.0, 0.5, 0.15) * near * 0.4) * exp(-dot(spot, spot) * 26.0) * bead;
  col += (vec3<f32>(0.014, 0.020, 0.030)) * wet;
  col += vec3<f32>(1.0, 0.62, 0.32) * haloRim * (0.10 + 0.45 * ice);

  // Idea 2: the fog itself, and the coronas it gives the lights.
  if (mist > 0.0) {
    var bank = view.rgb * 0.55 + vec3<f32>(0.075, 0.100, 0.145) + vec3<f32>(0.10, 0.05, 0.02) * near;
    if (hasSource) {
      for (var i = 0; i < 8; i++) {
        let a = f32(i) * FW_TAU / 8.0;
        let s = fwBehind(p + 0.045 * vec2<f32>(cos(a), sin(a)), eye, 0.0).rgb;
        bank += max(s - vec3<f32>(0.9), vec3<f32>(0.0)) * 0.05;
      }
    } else {
      bank += vec3<f32>(0.62, 0.72, 0.90) * fwCorona(length(p - vec2<f32>(0.23 * aspect, 0.80)), 0.105) * 0.55;
      for (var i = 0; i < 3; i++) {
        let fi = f32(i);
        let b = vec2<f32>((0.40 + 0.215 * fi) * aspect, 0.275 - 0.018 * sin(fi * 2.0));
        bank += vec3<f32>(1.0, 0.62, 0.30) * fwCorona(length(p - b), 0.115) * 0.50;
      }
      for (var i = 0; i < 11; i++) {
        // The string of lamps, where fwVillage hangs it.
        let fi = f32(i);
        let a = vec2<f32>((fi + 0.5) / 11.0 * aspect, 0.48 + 0.16 * fwHash(vec2<f32>(fi, 12.0)) - 0.10 * sin(fi / 10.0 * 3.14159));
        bank += vec3<f32>(0.80, 0.62, 0.48) * fwCorona(length(p - a), 0.062) * 0.26;
      }
    }
    col = mix(col, bank, 0.86 * mist);
  }

  // Idea 1: crazing. The shock starts at the halo's rim; the cracks heal from their tips.
  var craze = 0.0;
  if (ice > 0.03 && !onLead) {
    for (var i = 0u; i < min(n, FW_CLICKS); i++) {
      let ri = n - 1u - i;
      let start = u.ripples[ri].z;
      let age = t - start;
      if (start <= 0.0 || age < 0.12 || age > 4.6) { continue; }
      let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
      let reach = (0.16 + 0.56 * (1.0 - exp(-(age - 0.12) * 5.5))) * (1.0 - 0.55 * smoothstep(2.0, 4.6, age));
      craze = max(craze, fwCraze(p - c, reach, fract(start * 0.37) + 0.1, max(0.0021, 1.3 * px)) * (1.0 - smoothstep(2.6, 4.6, age)));
    }
    craze *= smoothstep(0.03, 0.30, ice);
  }
  if (craze > 0.0) {
    col = col * (1.0 - 0.35 * craze) + (vec3<f32>(0.62, 0.80, 1.0) * (0.30 + 1.1 * around) + vec3<f32>(1.0, 0.55, 0.20) * near * 0.9) * craze;
  }

  // Idea 4: the tapped leads. Rime shaken loose glitters in a line that climbs the ferns.
  if (tap > 0.0 && ice > 0.03 && !onLead) {
    let back = tapAt - pane.d;
    let line = exp(-back * back * 5200.0) + 0.30 * exp(-max(back, 0.0) * 26.0) * step(0.0, back);
    let crumb = fwHash(floor(p * 210.0) + 77.0);
    col += mix(vec3<f32>(0.70, 0.88, 1.0), vec3<f32>(1.0, 0.72, 0.40), clamp(near * 1.2, 0.0, 1.0))
         * line * tap * pane.fern * smoothstep(0.05, 0.4, ice) * (0.34 + 3.0 * crumb * crumb * crumb) * (0.35 + 0.65 * glintAmt);
  }

  // ── Glints: single ice facets that catch the snow light and pulse with the music.
  let gg = p * 88.0;
  let gi = floor(gg);
  let gh = fwHash(gi + 3.0);
  let gd = fract(gg) - 0.3 - 0.4 * vec2<f32>(fwHash(gi + 8.0), fwHash(gi + 15.0));
  let face = pow(0.5 + 0.5 * cos(t * (0.5 + 1.1 * gh) + gh * 70.0 + slope.x * 14.0), 22.0);
  let star = exp(-dot(gd, gd) * 95.0) + 0.45 * (exp(-abs(gd.x) * 42.0 - abs(gd.y) * 7.0) + exp(-abs(gd.y) * 42.0 - abs(gd.x) * 7.0));
  let glint = star * face * step(0.52, gh) * smoothstep(0.12, 0.5, relief) * glintAmt * (0.55 + 2.2 * env.x + 1.8 * env.z);
  col += min(mix(vec3<f32>(0.72, 0.86, 1.0), vec3<f32>(1.0, 0.74, 0.42), clamp(near * 1.2, 0.0, 1.0)) * glint * 1.7, vec3<f32>(3.0));

  // ── Leads: round cames with a cold and a warm side, solder at the crossings.
  let size = vec2<f32>(aspect / FW_COLS, 1.0 / FW_ROWS);
  let toLine = p - round(p / size) * size;
  let vertical = abs(toLine.x) < abs(toLine.y);
  let leadMask = smoothstep(px, -px, pane.d);
  if (leadMask > 0.0) {
    let k = clamp(select(toLine.y, toLine.x, vertical) / FW_LEAD, -1.0, 1.0);
    let axis = select(vec2<f32>(0.0, k), vec2<f32>(k, 0.0), vertical);
    let ln = vec3<f32>(axis, sqrt(max(1.0 - k * k, 0.0)));
    let solder = smoothstep(FW_LEAD * 2.6, FW_LEAD * 1.6, length(toLine));
    var lead = vec3<f32>(0.020, 0.022, 0.028) * (0.6 + 0.5 * fwNoise(p * 140.0));
    lead += vec3<f32>(0.16, 0.21, 0.32) * pow(clamp(dot(ln, coldL), 0.0, 1.0), 6.0) * (0.5 + 0.8 * solder);
    lead += vec3<f32>(1.0, 0.48, 0.15) * pow(clamp(dot(ln, warmL), 0.0, 1.0), 5.0) * near * select(0.55, 0.2, hasSource);
    // Rime on the lead itself.
    let rime = smoothstep(0.55, 0.85, fwNoise(p * 95.0)) * creep;
    lead += vec3<f32>(0.17, 0.22, 0.30) * rime;
    col = mix(col, lead, leadMask);
  }

  // ── The room: a sill and two candles, only when no picture is bound.
  var front = 0.0;
  if (!hasSource) {
    let sill = smoothstep(px, -px, p.y - 0.062);
    let grain = fwNoise(vec2<f32>(p.x * 5.0, p.y * 90.0));
    let wood = vec3<f32>(0.070, 0.032, 0.015) * (0.6 + 0.7 * grain) * (0.3 + 3.2 * near) + vec3<f32>(0.20, 0.10, 0.04) * smoothstep(0.012, 0.0, abs(p.y - 0.058)) * (0.15 + near);
    col = mix(col, wood, sill);
    let ca = fwCandle(p, vec2<f32>(flameA.x, 0.050), 0.125, t, 1.0, env.x);
    let cb = fwCandle(p, vec2<f32>(flameB.x, 0.045), 0.070, t, 4.0, env.x);
    let wax = max(ca.w, cb.w);
    let lum = mix(0.22, 1.0, smoothstep(0.05, 0.19, p.y + 0.05 * step(aspect * 0.875, p.x)));
    col = mix(col, vec3<f32>(0.74, 0.45, 0.22) * lum, wax);
    col += ca.rgb + cb.rgb;
    front = max(sill, wax);
  }

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = fwAces(hdr);
  // Ice, lead and room are solid; clear glass passes the source's own alpha, thinned a little.
  let solid = max(max(opaque1, leadMask), max(front, clamp(glint + rim * 0.6 + bead * 0.5 + craze * 0.6 + mist * 0.55, 0.0, 1.0)));
  let alpha = clamp(mix(view.a * 0.90, 1.0, solid), 0.0, 1.0);
  let far = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let depth = mix(select(0.08, clamp(far, 0.0, 1.0) * 0.8, hasSource), 0.9, solid);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(ice, water, relief, warm);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), FW_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, seen);
    } else if (coord.x == 2) {
      stored = vec4<f32>(held, 0.0, 0.0, 0.0);
    } else if (coord.x == 3) {
      stored = fog;
    } else if (coord.x == 4) {
      stored = vec4<f32>(slow, tapAt, tap, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
