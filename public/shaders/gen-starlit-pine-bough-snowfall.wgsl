// ═══════════════════════════════════════════════════════════════════
//  Starlit Pine Bough Snowfall
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): northern glow (mids: a low green arc with faint rays behind the far
//         pines, which rims the crowns of the snow on the boughs); diamond dust (treble:
//         ice plates in the near air flash as they rock, and draw a pillar of light over
//         the cabin windows and through the moon); bough recoil (held, then let go: the
//         hand weighs a bough down, and it springs back past its rest and throws its
//         powder up in a plume); shooting star (click: a meteor runs away from the click,
//         glints with the treble and passes its light over the snow)
//  Ideas: seven boughs drawn needle by needle, each a spring with its own load of snow:
//         a brushed bough swings, drops its load and slowly fills again; the snow it
//         drops is a real powder field that falls, spreads and rides the wind; one wind
//         moves everything (boughs, powder, six planes of flakes) and the bass leans on
//         it; a click opens a gust front that crosses the frame carrying crystals; frost
//         on the moon side of each needle; a far cabin's windows as warm bokeh whose
//         light reaches the lowest snow
//  A packing: raw (powder 0..4, powder velocity x, y in screen heights / s, fresh glitter
//         0..2) from row 1 up. Row 0 = state: 0 = (fract time, magic, pointer x,
//         pointer y), 1 = (eased bass, mids, treble, held), 2 = (wind run hi, lo, wind,
//         0), 3 + i = bough i (bend, bend speed, snow load 0..1, shake 0..1), 10 + i =
//         (what half precision rounds off that load, 0, 0, 0), 17 + i = (how far the hand
//         has pulled that bough down 0..1, 0, 0, 0).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PB_TAU: f32 = 6.28318530718;
const PB_MAGIC: f32 = 0.7265625;
const PB_BOUGHS: i32 = 7;
const PB_CLICKS: u32 = 4u;

// v with the ten mantissa bits that rgba16float feedback keeps. The clock and the pointer are rounded before they are used as
// well as stored, so a repeated frame time is no time at all and a still pointer is still.
fn pbKept(v: vec2<f32>) -> vec2<f32> {
  let r = bitcast<vec2<f32>>((bitcast<vec2<u32>>(v) + vec2<u32>(0x1000u)) & vec2<u32>(0xffffe000u));
  return select(vec2<f32>(0.0), r, abs(v) >= vec2<f32>(6.2e-5));
}

fn pbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn pbHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn pbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = pbHash(i);
  let b = pbHash(i + vec2<f32>(1.0, 0.0));
  let c = pbHash(i + vec2<f32>(0.0, 1.0));
  let d = pbHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn pbFbm(p: vec2<f32>) -> f32 {
  return 0.55 * pbNoise(p) + 0.29 * pbNoise(p * 2.03 + 7.1) + 0.16 * pbNoise(p * 4.1 + 19.0);
}

fn pbRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

fn pbLoad(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(c, vec2<i32>(0, 1), dims - 1), 0);
}

// Four exact loads, blended by hand: C is raw state and is never filtered.
fn pbSample(at: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let q = at - 0.5;
  let i = vec2<i32>(floor(q));
  let f = fract(q);
  return mix(mix(pbLoad(i, dims), pbLoad(i + vec2<i32>(1, 0), dims), f.x),
             mix(pbLoad(i + vec2<i32>(0, 1), dims), pbLoad(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// ── Boughs ──────────────────────────────────────────────────────────
struct Bough {
  root: vec2<f32>,   // x in 0..1 of the frame width, y in screen heights
  dir: f32,          // +1 grows right, -1 grows left
  slope: f32,        // rise per unit run
  droop: f32,        // how far the tip hangs
  len: f32,
  size: f32,         // needle and twig scale
  near: f32,         // 0 far .. 1 near
}

fn pbBough(i: i32) -> Bough {
  switch (i) {
    case 0: { return Bough(vec2<f32>(1.03, 0.60), -1.0, -0.03, 0.12, 0.52, 0.72, 0.15); }
    case 1: { return Bough(vec2<f32>(-0.03, 0.50), 1.0, 0.00, 0.13, 0.50, 0.76, 0.22); }
    case 2: { return Bough(vec2<f32>(1.04, 0.35), -1.0, 0.02, 0.15, 0.62, 0.92, 0.48); }
    case 3: { return Bough(vec2<f32>(-0.04, 0.27), 1.0, 0.05, 0.16, 0.66, 0.98, 0.58); }
    case 4: { return Bough(vec2<f32>(1.03, 0.93), -1.0, -0.06, 0.20, 0.78, 1.10, 0.72); }
    case 5: { return Bough(vec2<f32>(-0.04, 0.90), 1.0, -0.02, 0.24, 0.92, 1.26, 0.88); }
    default: { return Bough(vec2<f32>(1.05, 0.055), -1.0, 0.10, 0.14, 0.86, 1.32, 1.00); }
  }
}

// Length shrinks in a tall frame so the middle stays open.
fn pbFit(aspect: f32) -> f32 {
  return clamp(aspect / 1.6, 0.42, 1.0);
}

// Frame point to bough space: x along the bough, y above its bent centre line. "Up" stays up.
fn pbInto(p: vec2<f32>, b: Bough, bend: f32, aspect: f32) -> vec2<f32> {
  let l = b.len * pbFit(aspect);
  let x = b.dir * (p.x - b.root.x * aspect);
  let k = max(x, 0.0) / l;
  return vec2<f32>(x, p.y - b.root.y - b.slope * x + (b.droop * k * k + bend * k * k) * pbFit(aspect));
}

struct Cover {
  needle: f32,       // needle and wood cover
  frost: f32,        // rim frost on it
  snow: f32,         // snow cover
  lit: f32,          // snow shading, 0 underside .. 1 crown
  wood: f32,
}

// Nearest point on a twig: grows the snow heap that sits on it. e = pixel minus nearest point.
fn pbHeap(e: vec2<f32>, r: f32) -> f32 {
  let q = vec2<f32>(e.x * 0.62, e.y - r * 0.62);
  return length(q) - r;
}

fn pbDraw(q: vec2<f32>, b: Bough, seed: f32, load1: f32, frostP: f32, aspect: f32, px: f32) -> Cover {
  var c = Cover(0.0, 0.0, 0.0, 0.0, 0.0);
  let l = b.len * pbFit(aspect);
  let spread = 0.175 * b.size;
  if (q.x < -0.05 || q.x > l + 0.07 * b.size || abs(q.y) > spread + 0.05) { return c; }
  let nl = 0.034 * b.size;                                    // needle length
  let gap = 0.040 * b.size;                                   // twig spacing
  let ng = 0.0046 * b.size;                                   // needle spacing
  let fine = smoothstep(ng * 0.70, ng * 0.30, px);            // needles that a pixel can still show
  var heap = 1.0;
  var crown = 0.0;
  let side = select(-1.0, 1.0, q.y >= 0.0);
  let ay = abs(q.y);
  let base = floor((q.x - ay * 0.78) / gap);
  // Twig 4 is the leader: the bough's own stem and tip.
  for (var j = -2; j < 3; j++) {
    var from1 = vec2<f32>(0.0);
    var dir = vec2<f32>(1.0, 0.0);
    var len = l;
    var id = 991.0;
    var v2 = q;
    if (j < 2) {
      let ix = base + f32(j);
      id = ix * 2.0 + select(0.0, 1.0, side > 0.0);
      let h = pbHash(vec2<f32>(id, seed));
      let x0 = (ix + 0.5 + 0.35 * side + 0.5 * (h - 0.5)) * gap;
      if (x0 < 0.0 || x0 > l) { continue; }
      let k = x0 / l;
      len = spread * (0.30 + 0.70 * pow(1.0 - k, 0.55)) * (0.62 + 0.52 * fract(h * 7.7)) * smoothstep(-0.12, 0.25, k + 0.05);
      let a = mix(0.98, 0.62, k) + 0.30 * (fract(h * 13.1) - 0.5) - 0.10 * side;
      dir = vec2<f32>(cos(a), sin(a) * side);
      from1 = vec2<f32>(x0, 0.0);
      v2 = q - from1;
      // Twigs hang under their own weight.
      let run = clamp(dot(v2, dir) / max(len, 1e-3), 0.0, 1.2);
      v2.y += run * run * len * 0.20;
    }
    let u1 = dot(v2, dir);
    let v = dir.x * v2.y - dir.y * v2.x;
    let av = abs(v);
    let uc = clamp(u1, 0.0, len);
    let e = v2 - dir * uc;
    let dc = length(e);
    if (dc > nl * 1.6) { continue; }
    let k1 = uc / max(len, 1e-3);
    // Wood.
    let thick = select(0.0016, 0.0050, j == 2) * b.size * (1.0 - 0.75 * k1);
    let wood = smoothstep(thick + px, thick - px, dc);
    // Needles sweep forward from the twig on both sides, each its own length.
    let vs = select(-1.0, 1.0, v >= 0.0);
    let s1 = (u1 - av * 1.25) / ng;
    let ni = floor(s1);
    let hn = pbHash(vec2<f32>(ni * vs + 0.5 * vs, id + seed * 3.0));
    let reach = nl * (0.62 + 0.38 * hn) * (1.0 - 0.35 * k1) * smoothstep(-nl * 1.1, 0.0, u1 - av * 1.25 + nl * 0.9) * step(u1 - av * 1.25, len);
    let along = av / max(reach, 1e-4);
    let off = abs(fract(s1) - 0.5 - 0.24 * (hn - 0.5)) * ng;
    let half1 = ng * 0.36 * (1.0 - 0.66 * along);
    let one = smoothstep(half1 + px * 0.6, half1 - px * 0.6, off);
    let mass = 0.86 - 0.42 * along;
    let nc = mix(mass, one, fine) * smoothstep(1.02, 0.90, along);
    let cov = max(wood, nc);
    // Moon side: upper left, whatever way the bough points.
    let up1 = dot(normalize(vec2<f32>(e.x * b.dir, e.y) + vec2<f32>(1e-5, 1e-5)), vec2<f32>(-0.50, 0.87));
    let rime = nc * smoothstep(0.42, 0.95, along) * smoothstep(-0.25, 0.75, up1) * (0.35 + 0.65 * fract(hn * 5.3));
    c.frost = max(c.frost, rime * mix(0.12, 1.0, frostP));
    c.wood = max(c.wood, wood);
    c.needle = max(c.needle, cov);
    // Snow heaped on twigs and stem, in lumps.
    let at = from1 + dir * uc;
    let lump = pbNoise(vec2<f32>(at.x * 34.0 / b.size + id, id * 3.7)) * 0.75 + 0.25 * pbNoise(vec2<f32>(at.x * 90.0 / b.size, id));
    let rs = select(0.0155, 0.0190, j == 2) * b.size * smoothstep(0.22, 0.75, lump * (0.45 + 0.85 * load1)) * load1 * (1.0 - 0.45 * k1) * mix(0.18, 1.0, dir.x * dir.x);
    let hd = pbHeap(e, rs) + 0.0022 * (pbNoise(q * 300.0 / b.size) - 0.5);
    if (rs > 0.0008 && hd < heap) {
      heap = hd;
      crown = clamp((e.y - rs * 0.1) / (rs * 1.5), 0.0, 1.0);
    }
  }
  c.snow = smoothstep(px, -px, heap);
  c.lit = crown;
  return c;
}

// ── Wind ────────────────────────────────────────────────────────────
struct Gust {
  push: vec2<f32>,   // velocity added
  band: f32,         // how deep inside the front, 0..1
  dirX: f32,
  age: f32,
}

// A click's gust: a front that starts at the click and crosses toward the farther side.
fn pbGust(p: vec2<f32>, c: vec2<f32>, age: f32, aspect: f32) -> Gust {
  let dirX = select(-1.0, 1.0, c.x < 0.5 * aspect);
  let run = (p.x - c.x) * dirX;
  let front = age * 0.95 + 0.05 + 0.06 * sin(p.y * 9.0 + age * 4.0);
  let band = smoothstep(front, front - 0.16, run) * smoothstep(front - 1.15, front - 0.30, run) * smoothstep(-0.20, 0.10, run + age * 0.10);
  let life = smoothstep(0.0, 0.10, age) * exp(-age * 0.75) * (1.0 - smoothstep(2.6, 3.4, age));
  let hug = 0.35 + 0.65 * exp(-pow((p.y - c.y) / 0.34, 2.0));
  let w = band * life * hug;
  let a = vec2<f32>(run * 9.0 - age * 6.0, p.y * 11.0);
  let curl = vec2<f32>(sin(a.x) * cos(a.y), -cos(a.x) * sin(a.y));
  return Gust((vec2<f32>(dirX * 1.05, 0.10) + curl * vec2<f32>(dirX, 1.0) * 0.62) * w, w, dirX, age);
}

// Six-armed crystal, unit size.
fn pbCrystal(q: vec2<f32>, aa: f32) -> f32 {
  let r = length(q);
  if (r > 1.1) { return 0.0; }
  let a = atan2(q.y, q.x + 1e-6);
  let w = PB_TAU / 6.0;
  let b = abs(a - round(a / w) * w);
  let v = r * vec2<f32>(cos(b), sin(b));
  let arm = smoothstep(0.075 + aa, 0.075 - aa, v.y) * step(v.x, 1.0);
  let tw = abs(fract((v.x - v.y * 0.58) * 3.0) - 0.5) / 3.0;
  let barb = smoothstep(0.045 + aa, 0.045 - aa, tw) * step(v.y, 0.34 * (1.08 - v.x)) * step(0.25, v.x);
  return clamp(max(arm, barb) + smoothstep(0.20, 0.12, r), 0.0, 1.0);
}

// One plane of falling flakes. at = frame point already carried by the wind.
fn pbFlakes(at: vec2<f32>, sc: f32, r: f32, soft: f32, amount: f32, seed: f32, t: f32, shine: f32) -> f32 {
  let g = at * sc;
  let id = floor(g);
  let h = pbHash(id + vec2<f32>(seed, 3.0));
  if (h > amount) { return 0.0; }
  let h2 = pbHash(id + vec2<f32>(11.0, seed));
  let h3 = pbHash(id + vec2<f32>(seed, 29.0));
  let rad = r * (0.60 + 0.60 * h2);
  let room = max(0.5 - rad - soft, 0.0);
  let d = length(fract(g) - 0.5 - room * (vec2<f32>(h3, fract(h2 * 9.1)) * 2.0 - 1.0) * vec2<f32>(0.9 + 0.1 * sin(t + h3 * 9.0), 1.0));
  let tw = pow(0.5 + 0.5 * sin(t * (1.0 + 2.2 * h3) + h2 * 50.0), 12.0);
  return smoothstep(rad + soft, max(rad - soft, 0.0), d) * (0.55 + 0.45 * h2 + shine * tw);
}

// A meteor slows as it burns: way covered, 0..1, for time 0..1.
fn pbBurn(x: f32) -> f32 {
  let k = 1.0 - clamp(x, 0.0, 1.0);
  return 1.0 - k * k;
}

// One layer of ice plates hanging in the near air. Each is level most of the time and flashes
// when it rocks through the light. Returns brightness and a hue 0..1.
fn pbPlates(at: vec2<f32>, sc: f32, seed: f32, t: f32, px: f32) -> vec2<f32> {
  let g = at * sc;
  let id = floor(g);
  let h = pbHash(id + vec2<f32>(seed, 61.0));
  let h2 = pbHash(id + vec2<f32>(67.0, seed));
  let rock = pow(0.5 + 0.5 * sin(t * (1.3 + 2.1 * h2) + h * 80.0), 26.0);
  let d = (fract(g) - 0.5 - 0.6 * (vec2<f32>(h2, fract(h * 23.0)) - 0.5)) / sc;
  let a = abs(d);
  let r = max(0.0016, px * 0.9);
  let point = exp(-dot(d, d) / (r * r));
  let wink = exp(-a.x / (r * 3.6) - a.y / (r * 0.50)) + exp(-a.y / (r * 3.6) - a.x / (r * 0.50));
  return vec2<f32>((point * (0.10 + 1.5 * rock) + wink * rock * 1.1) * step(0.58, h), fract(h * 7.0));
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
  let p = (vec2<f32>(coord) + 0.5) * px;       // y up, x in screen heights
  let t = u.config.x;

  let fall = clamp(u.zoom_params.x, 0.0, 1.0);
  let windP = clamp(u.zoom_params.y, 0.0, 1.0);
  let frostP = clamp(u.zoom_params.z, 0.0, 1.0);
  let cabinP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let ptr = pbKept(clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(aspect, 1.0));

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - PB_MAGIC) < 0.01;
  let clock = pbKept(vec2<f32>(fract(t), 0.0)).x;
  let dt = select(0.0, min(fract(clock - s0.x + 1.0), 0.06), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(-300.0), vec4<f32>(300.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(2.0, 2.5, 6.0), vec3<f32>(8.0, 10.0, 26.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 8.0)), 0.0, 1.0);
  let ptrWas = select(ptr, clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(aspect, 1.0) + 0.01), live);
  var ptrV = (ptr - ptrWas) / max(dt, 0.004);
  ptrV *= min(1.0, 2.5 / max(length(ptrV), 1e-4));
  // A slow breeze that comes and goes; the bass leans on it.
  let breeze = (0.55 + 0.45 * sin(t * 0.23) * sin(t * 0.11 + 1.0)) * mix(0.004, 0.105, windP) + env.x * mix(0.015, 0.085, windP) * (0.6 + 0.4 * sin(t * 1.9));
  let wind = s2.z + (breeze - s2.z) * (1.0 - exp(-dt * 2.0));
  var run = s2.x + s2.y + wind * dt;
  if (run > 256.0) { run -= 256.0; }

  // ── Sky: indigo, a pale band low down, the Milky Way, a crescent moon.
  let horizon = 0.235;
  let hy = clamp((p.y - horizon) / (1.0 - horizon), 0.0, 1.0);
  var sky = mix(vec3<f32>(0.0200, 0.0300, 0.0950), vec3<f32>(0.0022, 0.0036, 0.0230), pow(hy, 0.55));
  sky += vec3<f32>(0.034, 0.018, 0.036) * exp(-hy * 7.5);
  let moonAt = vec2<f32>(0.525 * aspect, 0.835);
  let md = length(p - moonAt);
  sky += vec3<f32>(0.085, 0.125, 0.260) * exp(-md * 6.5) * 0.36 + vec3<f32>(0.30, 0.36, 0.50) * exp(-md * 26.0) * 0.30;
  let way = pbRot(p - vec2<f32>(0.60 * aspect, 0.72), -0.62);
  let dustW = pbFbm(way * vec2<f32>(3.2, 7.0) + 3.0);
  sky += vec3<f32>(0.026, 0.028, 0.062) * exp(-way.y * way.y * 38.0) * smoothstep(0.30, 0.72, dustW) * hy;
  // Northern glow: a low arc of aurora far behind the pines, sharp below and fading upward, with
  // faint rays that drift along it.
  let north = min(env.y * 1.35, 1.4);
  let glowC = vec3<f32>(0.085, 0.520, 0.255);
  if (north > 0.002) {
    let ax = p.x / aspect - 0.40;
    let over = p.y - (horizon + 0.165 - 0.42 * ax * ax + 0.012 * sin(p.x * 5.0 + t * 0.21));
    let ray = pbNoise(vec2<f32>(p.x * 30.0 + 2.0 * sin(t * 0.13), t * 0.30)) * 0.65 + 0.35 * pbNoise(vec2<f32>(p.x * 11.0 - t * 0.17, 7.0));
    let tall = mix(0.050, 0.200, ray * ray);
    let arc = smoothstep(-0.022, 0.016, over) * exp(-max(over, 0.0) / tall);
    let second = smoothstep(-0.05, 0.02, over - 0.115) * exp(-max(over - 0.115, 0.0) / (tall * 0.8)) * 0.35;
    sky += (mix(glowC, vec3<f32>(0.230, 0.130, 0.460), smoothstep(0.03, 0.26, over)) * (arc + second) * (0.35 + 0.85 * ray) + glowC * 0.16 * exp(-abs(over) * 7.0)) * north * 0.33;
  }
  // Stars: three sizes, each twinkling at its own pace, harder with the treble.
  for (var l = 0; l < 3; l++) {
    let fl = f32(l);
    let sc = 58.0 - 19.0 * fl;
    let g = pbRot(p, 0.3 + fl) * sc;
    let id = floor(g);
    let h = pbHash(id + vec2<f32>(fl * 23.0, 1.0));
    let have = step(0.90 - 0.10 * exp(-way.y * way.y * 30.0) + 0.025 * fl, h);
    if (have < 0.5) { continue; }
    let h2 = pbHash(id + vec2<f32>(5.0, fl * 17.0));
    let h3 = pbHash(id + vec2<f32>(fl * 7.0, 37.0));
    let d = (fract(g) - 0.5 - 0.5 * (vec2<f32>(h2, h3) - 0.5)) / sc;
    let big = (0.00085 + 0.00075 * fl) * (0.7 + 0.8 * h3);
    let r = max(big, px * 0.75);
    let beat = 0.5 + 0.5 * sin(t * (1.1 + 3.2 * h2) + h3 * 40.0);
    let tw = mix(0.78, 1.0, beat) * (1.0 + env.z * (2.6 * pow(beat, 4.0) - 0.45));
    let ad = abs(d);
    let cross1 = (exp(-ad.x / (r * 0.7) - ad.y / (r * 6.0)) + exp(-ad.y / (r * 0.7) - ad.x / (r * 6.0))) * select(0.0, 0.6, l == 2);
    let lum0 = exp(-dot(d, d) / (r * r)) * (big * big) / (r * r) * (1.0 + 0.8 * fl) + cross1 * (0.25 + 1.1 * env.z * beat);
    sky += mix(vec3<f32>(0.66, 0.78, 1.0), vec3<f32>(1.0, 0.86, 0.68), step(0.82, h2)) * lum0 * tw * smoothstep(0.02, 0.25, hy) * 0.95;
  }
  // Shooting stars: each click sends one down the sky, away from the click toward the farther side.
  var meteorLight = 0.0;
  for (var i = 0u; i < min(min(u32(u.config.y), 50u), PB_CLICKS); i++) {
    let ri = min(u32(u.config.y), 50u) - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start - 0.10;
    if (start <= 0.0 || age < 0.0 || age > 2.6) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let way1 = normalize(vec2<f32>(select(-1.0, 1.0, c.x < 0.5 * aspect), -0.30 - 0.12 * pbHash(vec2<f32>(start, 3.0))));
    let from1 = vec2<f32>(c.x, clamp(c.y + 0.06, 0.80, 0.955));
    let gone = 0.95 * pbBurn(age / 0.85);
    let head = from1 + way1 * gone;
    let burn = smoothstep(0.0, 0.10, age) * smoothstep(0.92, 0.62, age);
    let d = p - from1;
    let s1a = dot(d, way1);
    let off = abs(way1.x * d.y - way1.y * d.x);
    // The train glows where the head has been, longest where it passed last.
    let since = max(age - 0.85 * (1.0 - sqrt(max(1.0 - clamp(s1a / 0.95, 0.0, 1.0), 0.0))), 0.0);
    let train = step(0.0, s1a) * smoothstep(gone + 0.002, gone - 0.004, s1a) * (exp(-since * 6.5) + 0.16 * exp(-since * 1.5)) * smoothstep(0.0, 0.12, s1a);
    let w = px * 0.7 + 0.0011 + 0.0016 * smoothstep(0.0, 1.8, since);
    let hd = p - head;
    let ah = abs(pbRot(hd, 0.35));
    let hl = length(hd);
    let glint = 0.75 + 1.5 * min(env.z, 1.3) * (0.6 + 0.4 * sin(age * 21.0)) + 0.5 * min(env.x, 1.0);
    let star = exp(-hl * hl / (0.0045 * 0.0045)) * 2.2 + (exp(-ah.x / 0.0016 - ah.y / 0.022) + exp(-ah.y / 0.0016 - ah.x / 0.022)) * glint + exp(-hl / 0.030) * 0.16 * glint;
    sky += (vec3<f32>(0.62, 0.90, 0.86) * train * exp(-off * off / (w * w)) * 1.15 + vec3<f32>(0.92, 0.97, 1.0) * star * burn) * smoothstep(horizon, horizon + 0.05, p.y);
    meteorLight += burn * glint * exp(-hl * 3.6);
  }
  // Crescent with a trace of earthshine.
  let disc = smoothstep(0.0400 + px, 0.0400 - px, md);
  let bite = smoothstep(0.0385 - 0.004, 0.0385 + 0.006, length(p - moonAt - vec2<f32>(0.0185, 0.0105)));
  sky = mix(sky, vec3<f32>(0.030, 0.038, 0.075) + vec3<f32>(0.95, 0.93, 0.84) * bite * (0.88 + 0.12 * pbNoise(p * 90.0)) * 1.5, disc);
  var col = sky;
  var depth = 0.02;
  var solid = 0.0;

  // ── Far ridge of pines, two rows, and the snowfield.
  for (var l = 0; l < 2; l++) {
    let fl = f32(l);
    let cw = 0.052 + 0.030 * fl;
    let gx = p.x / cw + 7.3 * fl;
    let hill = 0.262 - 0.050 * fl + 0.022 * sin(p.x * 3.1 + 1.0 + 2.0 * fl) + 0.010 * sin(p.x * 7.3 + fl);
    var tree = 0.0;
    var snowy = 0.0;
    for (var j = -1; j < 2; j++) {
      let ix = floor(gx) + f32(j);
      let h = pbHash(vec2<f32>(ix, 71.0 + fl));
      let x0 = (ix + 0.5 + 0.6 * (h - 0.5) - 7.3 * fl) * cw;
      let tall = (0.060 + 0.085 * fract(h * 7.0)) * (1.0 + 0.55 * fl);
      let k = clamp((p.y - hill + 0.012) / tall, 0.0, 1.0);
      let tier = fract(k * (5.0 + fl));
      let w1 = (1.0 - k) * tall * 0.215 * (0.62 + 0.38 * (1.0 - tier)) + 0.0006;
      let m = smoothstep(px * 1.5, -px * 1.5, abs(p.x - x0) - w1) * step(k, 0.999);
      tree = max(tree, m);
      snowy = max(snowy, m * smoothstep(0.55, 1.0, 1.0 - tier) * smoothstep(0.4, -0.7, (p.x - x0) / max(w1, 1e-3)));
    }
    let treeC = mix(vec3<f32>(0.0125, 0.0200, 0.0480), vec3<f32>(0.0050, 0.0095, 0.0210), fl) + vec3<f32>(0.050, 0.070, 0.125) * snowy * mix(0.30, 0.62, fl);
    col = mix(col, treeC, tree);
    let ground = smoothstep(px, -px, p.y - hill);
    let drift = pbFbm(vec2<f32>(p.x * 2.6 + fl * 5.0, p.y * 11.0));
    let field = mix(vec3<f32>(0.030, 0.043, 0.098), vec3<f32>(0.058, 0.080, 0.165), drift) * mix(0.70, 1.0, smoothstep(0.0, 0.25, p.y));
    col = mix(col, field, ground * mix(0.80, 1.0, fl));
    solid = max(solid, max(tree, ground));
    depth = max(depth, max(tree, ground) * (0.10 + 0.07 * fl));
  }

  // ── The cabin: a dark gable, and its windows far out of focus.
  let cabin = vec2<f32>(0.615 * aspect, 0.222);
  let cq = p - cabin;
  let cs = clamp(aspect / 1.3, 0.6, 1.0);
  let wallD = max(abs(cq.x) - 0.066 * cs, abs(cq.y - 0.024) - 0.026);
  let roofD = max(abs(cq.x) * 0.62 + cq.y - 0.092, 0.046 - cq.y);
  col = mix(col, vec3<f32>(0.0100, 0.0090, 0.0140), smoothstep(0.004, -0.004, wallD));
  col = mix(col, vec3<f32>(0.090, 0.120, 0.215), smoothstep(0.004, -0.004, roofD));
  let hearth = (0.92 + 0.08 * sin(t * 5.3) * sin(t * 3.1)) * (1.0 + 0.45 * env.y) * mix(0.0, 1.55, cabinP);
  let ember = vec3<f32>(1.0, 0.47, 0.13);
  col += ember * exp(-length(cq * vec2<f32>(0.75, 1.5) - vec2<f32>(0.0, 0.02)) * 8.5) * 0.155 * hearth;
  col += ember * exp(-length((cq + vec2<f32>(0.0, 0.055)) * vec2<f32>(0.9, 3.4)) * 11.0) * 0.200 * hearth * step(p.y, 0.29);
  for (var i = 0; i < 12; i++) {
    let fi = f32(i);
    let h = pbHash(vec2<f32>(fi, 211.0));
    let h2 = pbHash(vec2<f32>(fi, 223.0));
    var at = vec2<f32>((f32(i % 4) - 1.5) * 0.036 * cs, 0.022 + 0.002 * sin(fi * 3.0));
    var r = 0.0170 + 0.0040 * h;
    var hue = mix(ember, vec3<f32>(1.0, 0.66, 0.30), h);
    var power = 0.62;
    if (i >= 4) {
      // A string of coloured lamps along the eaves and the fence.
      at = vec2<f32>((fi - 7.5) * 0.054 * cs + 0.010 * (h - 0.5), 0.060 - 0.020 * abs(fi - 7.5) + 0.018 * h2);
      r = 0.0085 + 0.0095 * h2;
      hue = select(select(vec3<f32>(1.0, 0.60, 0.20), vec3<f32>(1.0, 0.12, 0.07), i % 3 == 1), vec3<f32>(0.16, 0.80, 0.34), i % 3 == 2);
      power = 0.36 * (0.70 + 0.30 * sin(t * (0.6 + h) + fi * 2.1));
    }
    let d = length(cq - at);
    // Out-of-focus discs are a little brighter at the rim.
    col += hue * smoothstep(r + 0.0022 + px, r - 0.0022 - px, d) * (0.62 + 0.38 * smoothstep(r * 0.4, r, d)) * power * hearth;
  }

  // Diamond dust, far part: the hanging plates mirror every lamp as a pillar of light above it.
  let dustAmt = min(env.z * 1.4, 1.5);
  if (dustAmt > 0.002) {
    let fine = 0.45 + 1.1 * pow(pbNoise(vec2<f32>(p.x * 170.0, p.y * 42.0 + t * 1.1)), 2.0);
    let up = max(cq.y - 0.03, 0.0);
    let lamps = exp(-pow(cq.x / (0.056 * cs), 4.0)) * (0.55 + 0.45 * cos(cq.x / (0.036 * cs) * PB_TAU + 3.14159));
    col += ember * lamps * smoothstep(0.02, 0.07, cq.y) * exp(-up * 4.6) * fine * hearth * dustAmt * 0.30;
    let mv = p - moonAt;
    let beam = exp(-pow(mv.x / 0.017, 2.0)) * exp(-abs(mv.y) * 6.0) * smoothstep(0.036, 0.060, md);
    col += vec3<f32>(0.62, 0.72, 0.95) * beam * fine * dustAmt * 0.42;
  }

  // ── Gusts from clicks.
  var gust = Gust(vec2<f32>(0.0), 0.0, 1.0, 0.0);
  var gustSum = vec2<f32>(0.0);
  var crystal = vec3<f32>(0.0);
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, PB_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.4) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let g1 = pbGust(p, c, age, aspect);
    gustSum += g1.push;
    if (g1.band > gust.band) { gust = g1; }
    if (g1.band < 0.01) { continue; }
    // Crystals tumbling inside the front, in the front's own frame.
    for (var l = 0; l < 3; l++) {
      let fl = f32(l);
      let sc = 13.0 + 9.0 * fl;
      let loop1 = 0.045 * vec2<f32>(sin(age * (4.0 + fl) + p.y * 8.0), cos(age * (3.6 + fl) + p.x * 7.0));
      let q = vec2<f32>(p.x - g1.dirX * age * (0.62 + 0.16 * fl), p.y + 0.05 * age) + loop1;
      let gg = q * sc + fl * 17.0;
      let id = floor(gg);
      let h = pbHash(id + vec2<f32>(fl * 5.0, f32(ri)));
      if (h > 0.62) { continue; }
      let h2 = pbHash(id + vec2<f32>(41.0, fl));
      let r = 0.17 + 0.17 * h2;
      let d = fract(gg) - 0.5 - (0.48 - r) * (vec2<f32>(h2, fract(h * 9.7)) * 2.0 - 1.0);
      let flake = pbCrystal(pbRot(d / r, age * (1.5 + 3.0 * h) * g1.dirX + h * 6.0), px * sc / r);
      let glint = 0.40 + 1.3 * pow(0.5 + 0.5 * sin(age * 9.0 + h2 * 40.0), 6.0);
      crystal += vec3<f32>(0.62, 0.76, 1.0) * flake * glint * min(g1.band * 2.2, 1.0) * (0.85 - 0.18 * fl);
    }
  }

  // ── Boughs, far to near, with planes of snow falling between them.
  let amount = mix(0.05, 0.92, fall);
  let shine = 0.35 + 1.4 * env.z;
  var release = 0.0;
  var fling = vec2<f32>(0.0);            // powder thrown by a bough that springs back
  var whip = 0.0;
  var sprung = 0.0;
  let cold = vec3<f32>(0.46, 0.60, 0.95);
  for (var i = 0; i < PB_BOUGHS; i++) {
    let b = pbBough(i);
    if (i == 0 || i == 2 || i == 4 || i == 6) {
      let fl = f32(i) * 0.5;                                  // 0..3, far to near
      let sc = 31.0 - 6.6 * fl;
      let par = 0.45 + 0.35 * fl;
      let wob = 0.010 * sin(t * (0.55 + 0.1 * fl) + p.y * (9.0 - fl) + fl * 2.0);
      let at = vec2<f32>(p.x - run * par + wob + fl * 3.1, p.y + t * (0.036 + 0.021 * fl) + 0.05 * sin(run * 2.0 + fl));
      let f1 = pbFlakes(at, sc, 0.075 + 0.012 * fl, max(0.05, px * sc), amount, 5.0 + fl * 13.0, t, shine);
      col += cold * f1 * (0.13 + 0.060 * fl);
    }
    let raw = textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0);
    let st = select(vec4<f32>(0.0, 0.0, 0.80, 0.0), clamp(raw, vec4<f32>(-0.4, -4.0, 0.0, 0.0), vec4<f32>(0.4, 4.0, 1.0, 1.0)), live);
    let q = pbInto(p, b, st.x, aspect);
    if (live && !down) {
      let pull = clamp(textureLoad(dataTextureC, vec2<i32>(17 + i, 0), 0).x, 0.0, 1.0);
      if (pull > 0.0) {
        sprung = max(sprung, pull);
        let l = b.len * pbFit(aspect);
        // The air above it is swept up too, less and less with height.
        let part = smoothstep(0.05 * l, 0.75 * l, q.x) * smoothstep(l + 0.17, l - 0.08, q.x) * pull;
        fling += vec2<f32>(b.dir * 0.28, 1.0) * part * exp(-pow(q.y / select(0.070, 0.190, q.y > 0.0), 2.0));
        whip = max(whip, part * exp(-pow((q.y - 0.02) / 0.075, 2.0)));
      }
    }
    let c = pbDraw(q, b, 17.0 + 31.0 * f32(i), st.z, frostP, aspect, px);
    if (c.needle + c.snow < 0.002) { continue; }
    let warmth = exp(-length((p - cabin) * vec2<f32>(0.8, 1.1)) * 3.0) * hearth;
    // Silhouettes: far boughs keep some of the night's blue, near ones are almost black.
    var needleC = mix(vec3<f32>(0.0095, 0.0200, 0.0340), vec3<f32>(0.0022, 0.0062, 0.0080), b.near);
    needleC = mix(needleC, needleC * 0.7 + vec3<f32>(0.0050, 0.0028, 0.0016), c.wood);
    let moonNear = 0.55 + 0.75 * exp(-md * 1.7);
    needleC += cold * c.frost * moonNear * mix(0.42, 0.72, b.near) * (1.0 + 0.6 * env.z);
    needleC += ember * c.needle * warmth * 0.045;
    var snowC = mix(vec3<f32>(0.040, 0.060, 0.140), vec3<f32>(0.390, 0.490, 0.740), pow(c.lit, 0.85) * (0.58 + 0.42 * b.near)) * (0.62 + 0.48 * moonNear);
    snowC += ember * (1.0 - 0.75 * c.lit) * warmth * 0.34;
    if (north > 0.002) { snowC += glowC * smoothstep(0.55, 1.0, c.lit) * north * (0.22 + 0.34 * smoothstep(0.35, 0.95, p.y)); }
    if (meteorLight > 0.001) { snowC += vec3<f32>(0.55, 0.72, 0.80) * smoothstep(0.15, 0.9, c.lit) * meteorLight * 0.42; }
    // Sparkles in the settled snow.
    let sg = floor(q * 210.0);
    let sh = pbHash(sg + f32(i));
    snowC += vec3<f32>(0.75, 0.86, 1.0) * step(0.965, sh) * pow(0.5 + 0.5 * sin(t * (0.8 + 2.0 * sh) + sh * 900.0), 8.0) * (0.35 + 1.6 * env.z);
    col = mix(col, needleC, c.needle);
    col = mix(col, snowC, c.snow);
    let cov = max(c.needle, c.snow);
    solid = max(solid, cov);
    depth = mix(depth, 0.30 + 0.55 * b.near, cov);
    release += max(c.snow, 0.35 * c.needle) * st.w * st.z;
  }

  // ── Powder: thrown off a shaken bough, falls, billows, rides the wind.
  var f = vec4<f32>(0.0);
  if (live) {
    let here = pbLoad(coord, dimsI);
    f = here;
    // Spreading counts frames, so the same moment drawn again must skip it.
    if (dt > 0.0) {
      var carry = clamp(here.yz, vec2<f32>(-3.0), vec2<f32>(3.0));
      if (sprung > 0.0) {
        // A rising plume pushes the air ahead of it, so its crest thins out instead of piling up.
        for (var k = 1; k < 5; k++) {
          let far = f32(k) * 0.022;
          let below = pbLoad(coord - vec2<i32>(0, i32(far * dimsF.y)), dimsI);
          carry.y = max(carry.y, min(below.z, 3.0) * (1.0 - f32(k) * 0.2) * min(sprung * 8.0, 1.0));
        }
      }
      let from1 = vec2<f32>(coord) + 0.5 - carry * dt * dimsF.y;
      f = clamp(pbSample(from1, dimsI), vec4<f32>(0.0, -3.0, -3.0, 0.0), vec4<f32>(4.0, 3.0, 3.0, 2.0));
      let around = 0.25 * (pbLoad(coord + vec2<i32>(1, 0), dimsI) + pbLoad(coord - vec2<i32>(1, 0), dimsI) + pbLoad(coord + vec2<i32>(0, 1), dimsI) + pbLoad(coord - vec2<i32>(0, 1), dimsI));
      f = mix(f, around, vec4<f32>(0.06, 0.12, 0.12, 0.03));
      if (sprung > 0.0) {
        // Thrown powder billows: it spreads much faster than snow that only falls.
        let w = i32(max(0.016 * dimsF.y, 2.0));
        let wide = 0.25 * (pbLoad(coord + vec2<i32>(w, 0), dimsI) + pbLoad(coord - vec2<i32>(w, 0), dimsI) + pbLoad(coord + vec2<i32>(0, w), dimsI) + pbLoad(coord - vec2<i32>(0, w), dimsI));
        f = mix(f, wide, (1.0 - exp(-dt * 22.0)) * min(sprung * 4.0, 1.0));
      }
    }
  }
  let a1 = p * 15.0 + vec2<f32>(-t * 0.6, t * 0.35);
  let a2 = p.yx * 31.0 + vec2<f32>(t * 0.9, -t * 0.5);
  let billow = vec2<f32>(sin(a1.x) * cos(a1.y), -cos(a1.x) * sin(a1.y)) * 0.080 + vec2<f32>(-cos(a2.y) * sin(a2.x), sin(a2.y) * cos(a2.x)) * 0.045;
  let settle = vec2<f32>(wind * 1.6, -0.115) + billow;
  f = vec4<f32>(f.x, mix(f.yz, settle, 1.0 - exp(-dt * 1.5)), f.w);
  f = vec4<f32>(f.x, f.yz + gustSum * dt * 5.0, f.w);
  let dp = p - ptr;
  let hand = exp(-dot(dp, dp) / 0.0075);
  f = vec4<f32>(f.x, f.yz + ptrV * hand * min(dt * 6.0, 0.5), f.w);
  if (fling.y > 0.0) {
    // It goes up in puffs, some much higher than others, and thins as it climbs.
    let puff = 0.15 + 1.9 * pow(pbFbm(vec2<f32>(p.x * 12.0, p.y * 5.0 - t * 1.6)), 1.6);
    f = vec4<f32>(f.x, f.yz + fling * puff * dt * 9.0, f.w);
  }
  f.x *= exp(-dt * 2.4 * max(f.z - 0.12, 0.0));
  // Snow leaves only where the hand is, or everywhere on the bough when a gust hits it.
  let clump = 0.35 + 1.3 * pbNoise(p * 42.0 + t * 0.7);
  let shed = release * (exp(-dot(dp, dp) / 0.045) + 0.10 + 2.2 * gust.band) * clump;
  f.x = f.x * exp(-dt * 0.62) + shed * dt * 13.0;
  f.w = f.w * exp(-dt * 0.95) + shed * dt * 11.0;
  if (whip > 0.0) {
    let thrown = (release + 0.35 * whip) * whip * clump;
    f.x += thrown * dt * 3.6;
    f.w += thrown * dt * 9.0;
  }
  f.x += gust.band * dt * 1.25 * smoothstep(0.42, 0.78, pbFbm(p * vec2<f32>(6.0, 13.0) + vec2<f32>(-gust.dirX * gust.age * 5.0, 3.0)));
  f = clamp(f, vec4<f32>(0.0, -3.0, -3.0, 0.0), vec4<f32>(4.0, 3.0, 3.0, 2.0));

  let puffLit = vec3<f32>(0.30, 0.38, 0.60) * (0.62 + 0.60 * exp(-md * 1.6)) + ember * exp(-length(p - cabin) * 3.2) * hearth * 0.22;
  let veil = 1.0 - exp(-f.x * 0.85);
  col = mix(col, puffLit, veil * 0.60);
  // Glitter in the powder: grains that ride the flow in two overlapping turns.
  var grains = 0.0;
  let glitterAmt = min(f.w + 0.45 * f.x, 1.6);
  if (glitterAmt > 0.01) {
    for (var k = 0; k < 2; k++) {
      let cyc = t / 1.4 + 0.5 * f32(k);
      let ph = fract(cyc);
      let deal = floor(cyc) - 4096.0 * floor(cyc / 4096.0);
      let w = 1.0 - abs(ph * 2.0 - 1.0);
      let c1 = f.yz * (ph - 0.5) * 1.4;
      let at = p - c1 * min(1.0, 0.20 / max(length(c1), 1e-4));
      for (var l = 0; l < 2; l++) {
        let sc = 74.0 + 62.0 * f32(l);
        let g = pbRot(at, 0.4 + f32(l) * 1.3) * sc;
        let id = floor(g) + vec2<f32>(deal * 1.3 + f32(k) * 31.0, f32(l) * 77.0);
        let h = pbHash(id);
        let h2 = pbHash(id + vec2<f32>(9.0, 2.0));
        let d = fract(g) - 0.25 - 0.5 * vec2<f32>(h2, fract(h * 17.0));
        let r2 = max(0.0065 + 0.010 * h2, px * px * sc * sc * 0.45);
        let face = pow(0.5 + 0.5 * sin(t * (3.0 + 5.0 * h2) + h * 70.0), 5.0);
        grains += w * step(h, glitterAmt * 0.62) * exp(-dot(d, d) / r2) * (0.20 + 2.4 * face * (1.0 + 0.8 * env.z));
      }
    }
  }
  col += vec3<f32>(0.74, 0.87, 1.0) * grains * min(glitterAmt * 1.6, 1.0) * 0.80;

  // ── Nearest snow: two soft planes in front of everything, and the gust's crystals.
  for (var l = 0; l < 2; l++) {
    let fl = f32(l);
    let sc = 6.6 - 2.5 * fl;
    let wob = 0.020 * sin(t * 0.42 + p.y * 4.0 + fl * 3.0);
    let at = vec2<f32>(p.x - run * (2.0 + 0.7 * fl) + wob + fl * 7.7, p.y + t * (0.135 + 0.055 * fl));
    let f1 = pbFlakes(at, sc, 0.115 + 0.02 * fl, 0.070 + 0.03 * fl, amount * (0.62 - 0.18 * fl), 71.0 + fl * 9.0, t, shine * 0.25);
    col += (cold * 0.85 + 0.12) * f1 * (0.150 - 0.040 * fl);
  }
  // Diamond dust, near part: three depths of plates, most of them white, some split to a pure hue.
  if (dustAmt > 0.002) {
    for (var l = 0; l < 3; l++) {
      let fl = f32(l);
      let sway = 0.012 * vec2<f32>(sin(t * 0.31 + p.y * 5.0 + fl), sin(t * 0.27 + p.x * 4.0 + 2.0 * fl));
      let plate = pbPlates(vec2<f32>(p.x - run * (0.9 + 0.5 * fl) + fl * 5.3, p.y + t * (0.011 + 0.007 * fl)) + sway, 27.0 - 6.0 * fl, 19.0 + fl * 23.0, t, px);
      let hue = 0.5 + 0.5 * cos(PB_TAU * (plate.y + vec3<f32>(0.0, 0.33, 0.67)));
      col += mix(vec3<f32>(0.86, 0.94, 1.0), hue * 1.25, 0.32) * plate.x * dustAmt * (0.62 + 0.20 * fl);
    }
  }
  col += crystal + vec3<f32>(0.060, 0.085, 0.150) * gust.band * 0.9;
  col *= 1.0 - 0.30 * smoothstep(0.45, 1.10, length((p - vec2<f32>(0.5 * aspect, 0.52)) / vec2<f32>(max(aspect, 0.8), 1.0)) * 1.5);

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = pbAces(hdr);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Boughs, trees and ground are solid; open sky is thin and as strong as its light.
  let alpha = clamp(max(solid, 0.50 + 1.2 * lum + 0.35 * veil), 0.0, 1.0);
  depth = clamp(max(depth, 0.55 * veil), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = f;
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(clock, PB_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      let hi = floor(run * 4.0) / 4.0;
      stored = vec4<f32>(hi, run - hi, wind, 0.0);
    } else if (coord.x < 3 + 3 * PB_BOUGHS) {
      // One bough: a damped spring pushed by wind, hand and gusts. Its third texel keeps how
      // far the hand has pulled it down. Its second texel does the
      // same sum and keeps the rest of the load: snow settles by less than half precision
      // can hold in one frame, and without the rest a bared bough never fills up again.
      let i = (coord.x - 3) % PB_BOUGHS;
      let b = pbBough(i);
      let raw = textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0);
      let rest = select(0.0, clamp(textureLoad(dataTextureC, vec2<i32>(3 + PB_BOUGHS + i, 0), 0).x, -0.001, 0.001), live);
      var st = select(vec4<f32>(0.0, 0.0, 0.80, 0.0), clamp(raw, vec4<f32>(-0.4, -4.0, 0.0, 0.0), vec4<f32>(0.4, 4.0, 1.0, 1.0)), live);
      let l = b.len * pbFit(aspect);
      let q = pbInto(ptr, b, st.x, aspect);
      let touch = exp(-pow(q.y / 0.095, 2.0)) * smoothstep(-0.02, 0.05, q.x) * smoothstep(l + 0.08, l - 0.02, q.x);
      let lever = 0.35 + 0.65 * clamp(q.x / l, 0.0, 1.0);
      let speed = length(ptrV);
      let fi = f32(i);
      var force = -(ptrV.y * 5.0 + ptrV.x * b.dir * 1.6) * touch * lever;
      // Pressed: the hand grips the bough and shakes it.
      force += held * touch * 5.2 * sin(t * 21.0 + fi);
      force += wind * 1.7 * sin(t * (1.15 + 0.17 * fi) + fi * 1.9) + env.x * 0.30 * sin(t * 2.6 + fi * 2.3) * mix(0.3, 1.0, windP);
      // Held, the bough is weighed down by the hand; it stays in the grip as it sinks. Let go, the
      // weight is gone at once and the spring does the rest.
      let was = select(0.0, clamp(textureLoad(dataTextureC, vec2<i32>(17 + i, 0), 0).x, 0.0, 1.0), live);
      let grip = max(touch, step(0.12, was) * exp(-pow(q.y / 0.26, 2.0)) * smoothstep(-0.02, 0.05, q.x) * smoothstep(l + 0.10, l, q.x));
      let pull = select(max(was * exp(-dt * 4.2) - dt * 0.03, 0.0), was + (grip * lever - was) * (1.0 - exp(-dt * 2.6)), down);
      if (down) { force += pull * mix(34.0, 20.0, b.near) * 0.17; }
      var hit = 0.0;
      for (var k = 0u; k < min(n, PB_CLICKS); k++) {
        let rk = n - 1u - k;
        let age = t - u.ripples[rk].z;
        if (u.ripples[rk].z <= 0.0 || age < 0.0 || age > 3.4) { continue; }
        let tip = vec2<f32>(b.root.x * aspect + b.dir * l * 0.65, b.root.y);
        let g1 = pbGust(tip, genRippleUv(rk) * vec2<f32>(aspect, 1.0), age, aspect);
        hit = max(hit, g1.band);
        force += g1.band * 3.4 * sin(age * 9.0 + fi);
      }
      let stiff = mix(34.0, 20.0, b.near);
      let vel = clamp((st.y + (force - stiff * st.x) * dt) * exp(-dt * 1.9), -3.0, 3.0);
      let bend = clamp(st.x + vel * dt, -0.30, 0.30);
      let jolt = clamp(touch * (min(speed * 1.1, 1.0) + held * 0.85) + hit * 0.55, 0.0, 1.0);
      let shake = clamp(max(max(st.w * exp(-dt * 2.6), jolt), select(was * 1.2, 0.0, down)), 0.0, 1.0);
      let load1 = clamp(st.z + rest + (1.0 - st.z) * dt * 0.050 * mix(0.35, 1.5, fall) - st.z * shake * dt * 0.75, 0.0, 1.0);
      let kept = pbKept(vec2<f32>(load1, 0.0)).x;
      stored = select(vec4<f32>(load1 - kept, 0.0, 0.0, 0.0), vec4<f32>(bend, vel, kept, shake), coord.x < 3 + PB_BOUGHS);
      if (coord.x >= 3 + 2 * PB_BOUGHS) { stored = vec4<f32>(pull, 0.0, 0.0, 0.0); }
    }
  }
  textureStore(dataTextureA, coord, stored);
}
