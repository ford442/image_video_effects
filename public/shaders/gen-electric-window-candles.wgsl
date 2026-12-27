// ═══════════════════════════════════════════════════════════════════
//  Electric Window Candles
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-27
//  Upgraded: 2026-12-27
//  Ideas: a candle arch of plastic tapers with moulded drips, each with a flame-shaped bulb that
//         has a filament inside it, so a bulb that goes out turns to clear glass with a
//         dying red wire; every bulb stands in a blown chimney that glows from within,
//         bright along the edges where one looks through the most glass; the window
//         behind holds each light three times: as a soft spill, and as two ghosts from
//         its two panes; frost ferns creep in from the edges of every pane, and draw
//         back from the warmth of the bulbs, so a candle that is out lets the frost in.
//         Second pass, all of it at rest in silence: mids bead the cold, clear glass away
//         from the bulbs, each bead a lens with the lamplight on its far side, and heavy
//         ones run down; the bass brings up a polish on the sill that stands every candle
//         on its own image; a flame that the pointer leans takes its lit air, the wall
//         of its chimney and its light on the sill along; a candle that a click puts
//         out has frost climb its chimney, which clears from the bulb outward when it
//         catches, and leaves drops behind
//  A packing: state only, raw. Row 0: 0 = (fract time, magic, eased pointer x, y), 1 = (eased
//         bass, mids, treble, eased hold), 2 = (frost growth 0..1, pointer activity 0..1,
//         moisture on the glass 0..1, polish on the sill 0..1). Row 1, column i = candle i:
//         (lean -1.4..1.4, its speed, seconds until it burns steadily again 0..4, warmth
//         given to the glass 0..1). Row 2, column i = candle i: (frost on its chimney 0..1,
//         melt drops on it 0..1, 0, 0). Other texels are 0.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const EC_MAGIC: f32 = 7.1875;
const EC_MAX: i32 = 9;
const EC_SILL: f32 = -0.335;           // where the candles stand
const EC_OUT: f32 = 3.6;               // seconds a click takes a candle away for
const EC_BULB: vec3<f32> = vec3<f32>(1.0, 0.52, 0.17);

fn ecAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ecHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn ecNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = ecHash(i);
  let b = ecHash(i + vec2<f32>(1.0, 0.0));
  let c = ecHash(i + vec2<f32>(0.0, 1.0));
  let d = ecHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn ecBox(p: vec2<f32>, b: vec2<f32>) -> f32 {
  let d = abs(p) - b;
  return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

fn ecIn(d: f32, e: f32) -> f32 {
  return smoothstep(e, -e, d);
}

// ── The row ─────────────────────────────────────────────────────────
struct EcRow {
  n: i32,
  gap: f32,     // from candle to candle
  size: f32,    // scale of one candle
};

fn ecLayout(halfW: f32, many: f32) -> EcRow {
  var r: EcRow;
  // Odd numbers only, so one stands in the middle.
  r.n = 3 + 2 * i32(clamp(floor(many * 3.0 + 0.5), 0.0, 3.0));
  let room = max(2.0 * halfW - 0.10, 0.3);
  r.gap = min(room / f32(r.n), 0.40);
  r.size = clamp(r.gap / 0.275, 0.30, 1.08);
  return r;
}

fn ecAt(i: i32, r: EcRow) -> f32 {
  return (f32(i) - 0.5 * f32(r.n - 1)) * r.gap;
}

// Height of the top of the taper: the row is an arch, highest in the middle.
fn ecTall(i: i32, r: EcRow) -> f32 {
  let k = 1.0 - abs(f32(i) - 0.5 * f32(r.n - 1)) / max(0.5 * f32(r.n - 1), 1.0);
  return 0.205 + 0.115 * k;
}

fn ecBulbAt(i: i32, r: EcRow) -> vec2<f32> {
  return vec2<f32>(ecAt(i, r), EC_SILL + (ecTall(i, r) + 0.075) * r.size);
}

fn ecState(i: i32, live: bool) -> vec4<f32> {
  if (!live) { return vec4<f32>(0.0, 0.0, 0.0, 1.0); }
  return clamp(textureLoad(dataTextureC, vec2<i32>(i, 1), 0), vec4<f32>(-1.4, -20.0, 0.0, 0.0), vec4<f32>(1.4, 20.0, 4.0, 1.0));
}

// x = frost on a candle's chimney, y = the drops it leaves when it melts.
fn ecChill(i: i32, live: bool) -> vec2<f32> {
  if (!live) { return vec2<f32>(0.0); }
  return clamp(textureLoad(dataTextureC, vec2<i32>(i, 2), 0).xy, vec2<f32>(0.0), vec2<f32>(1.0));
}

// How brightly a bulb burns, 0..1.5. left = seconds until it is steady again.
fn ecBurn(i: i32, left: f32, t: f32, wobble: f32, env: vec3<f32>) -> f32 {
  let fi = f32(i);
  let slow = 0.045 * sin(t * 2.1 + fi * 1.7) + 0.035 * sin(t * 5.3 + fi * 4.1 + 1.4 * sin(t * 1.3 + fi));
  let beat = 0.30 * env.x + 0.10 * env.z * sin(t * 9.0 + fi * 2.6);
  var b = 1.0 + (slow * (0.6 + env.x) * 2.0 + beat * 0.8) * wobble;
  if (left > 0.0) {
    // Out at once; dark for a while; then it stutters and catches.
    let gone = EC_OUT - left;
    let out = exp(-gone * 16.0);
    let back = smoothstep(1.45, 3.45, gone);
    let stutter = smoothstep(0.62 - 0.75 * back, 0.72 - 0.62 * back, ecNoise(vec2<f32>(gone * 9.0, fi * 7.0 + 3.0)));
    b *= clamp(out + smoothstep(1.40, 1.60, gone) * mix(stutter * (0.35 + 0.65 * back), 1.0, back * back), 0.0, 1.0);
  }
  return clamp(b, 0.0, 1.6);
}

// ── Frost ───────────────────────────────────────────────────────────
// Ferns along one edge. a = distance in from the edge, v = place along it.
fn ecFerns(a: f32, v: f32, gap: f32, reach: f32, seed: f32, px: f32) -> f32 {
  if (a > reach * 1.35 || a < 0.0) { return 0.0; }
  let base = floor(v / gap);
  var cover = 0.0;
  for (var i = -1; i <= 1; i++) {
    let k = base + f32(i);
    let h = ecHash(vec2<f32>(k, seed));
    let h2 = ecHash(vec2<f32>(k, seed + 41.0));
    let long1 = reach * (0.40 + 0.90 * h);
    let u1 = a / max(long1, 1e-4);
    if (u1 > 1.0) { continue; }
    let stemAt = (k + 0.28 + 0.44 * h2) * gap + (h2 - 0.5) * 1.1 * a + 0.55 * (h - 0.5) * a * a / max(gap, 1e-3);
    let x = v - stemAt;
    let ax = abs(x);
    let wing = gap * 0.78 * pow(1.0 - u1, 0.8) * (0.35 + 0.65 * smoothstep(0.0, 0.25, u1));
    let stem = smoothstep(0.0016 + px, 0.0004, ax - 0.0012 * (1.0 - u1));
    // Barbs lean toward the tip and carry barbs of their own.
    let pitch = 0.0125;
    let s = (a - ax * 0.75) / pitch + 0.5 * step(0.0, x);
    let bar = abs(fract(s) - 0.5) * pitch;
    let r = ax / max(wing, 1e-4);
    let barb = smoothstep(0.0021 * (1.0 - r) + px, 0.0, bar) * step(r, 1.0);
    let s2 = (ax + (fract(s) - 0.5) * pitch * 0.9 * sign(fract(s) - 0.5)) / 0.0062;
    let tiny = smoothstep(0.34, 0.12, abs(fract(s2) - 0.5)) * smoothstep(0.0050, 0.0022, bar) * step(r, 0.88);
    cover = max(cover, max(stem, max(barb, tiny * 0.55)) * smoothstep(1.0, 0.82, u1));
  }
  return cover;
}

// Beads of water on glass, one to a cell at most. wet = 0..1, how many there are and how full.
// xy = place in the bead, -1..1, z = its cover, w = how big it is.
fn ecBeads(p: vec2<f32>, cell: f32, wet: f32, seed: f32, px: f32) -> vec4<f32> {
  // The lattice is turned, each size another way, so no rows show.
  let cs = vec2<f32>(cos(seed), sin(seed));
  let g = vec2<f32>(dot(p, cs), dot(p, vec2<f32>(-cs.y, cs.x))) / cell;
  let id = floor(g);
  let h = ecHash(id + seed);
  let grown = smoothstep(h * 0.80, h * 0.80 + 0.30, wet) * step(h, 0.74);
  if (grown <= 0.0) { return vec4<f32>(0.0); }
  let h2 = ecHash(id + seed + 23.0);
  let h3 = ecHash(id + seed + 57.0);
  let r = cell * (0.13 + 0.25 * h2 * h2) * grown;
  let room = 0.5 - r / cell;
  let at = 0.5 + (vec2<f32>(h3, fract(h2 * 71.0)) - 0.5) * 2.0 * room * 0.9;
  let to = (g - id - at) * cell;
  var o = vec2<f32>(to.x * cs.x - to.y * cs.y, to.x * cs.y + to.y * cs.x);
  // Water hangs: a bead is fuller at the foot than at the head.
  o = o * vec2<f32>(1.0 + 0.45 * clamp(o.y / max(r, 1e-5), 0.0, 1.0), 0.86) / max(r, 1e-5);
  let e = px / max(r, 1e-5);
  return vec4<f32>(o, smoothstep(1.0 + e, 1.0 - e, length(o)), r);
}

// A bead is a small thick lens: what is behind it stands on its head, so the light that comes
// from one side shows as a crescent on the other. toLamp = unit vector.
fn ecWater(under: vec3<f32>, b: vec4<f32>, toLamp: vec2<f32>, warm: vec3<f32>, cool: vec3<f32>) -> vec3<f32> {
  let r = length(b.xy);
  let away = -dot(b.xy, toLamp);
  let crescent = smoothstep(0.15, 0.85, away) * smoothstep(1.02, 0.80, r);
  let dark = smoothstep(-0.10, -0.85, away) * smoothstep(0.35, 0.95, r);
  let spot = b.xy - toLamp * 0.48;
  let lens = under * (1.0 - 0.55 * dark) + warm * (0.16 + 1.35 * crescent) + cool * (0.10 + 0.35 * smoothstep(0.6, 1.0, r) * smoothstep(-0.2, 0.7, -b.y));
  return lens + (warm * 0.9 + cool) * exp(-dot(spot, spot) * 38.0);
}

// ── The night outside ───────────────────────────────────────────────
fn ecNight(p: vec2<f32>, t: f32, px: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.028, 0.046, 0.115), vec3<f32>(0.0045, 0.0100, 0.0360), smoothstep(-0.25, 0.48, p.y));
  let moon = p - vec2<f32>(0.40, 0.33);
  let md = length(moon);
  c += vec3<f32>(0.30, 0.36, 0.48) * (0.45 * smoothstep(0.036, 0.024, md) + 0.075 * exp(-md * 7.0));
  // Hills under snow.
  let h1 = -0.075 + 0.045 * sin(p.x * 3.1 + 0.6) + 0.016 * sin(p.x * 7.3);
  c = mix(c, mix(vec3<f32>(0.026, 0.044, 0.095), vec3<f32>(0.050, 0.075, 0.140), smoothstep(h1 - 0.16, h1, p.y)), smoothstep(0.012, -0.012, p.y - h1));
  // Neighbours' windows, out of focus.
  let vg = p.x * 2.15 + 0.62;
  let vi = floor(vg);
  let vh = ecHash(vec2<f32>(vi, 5.0));
  if (vh > 0.20) {
    let q = vec2<f32>((fract(vg) - 0.5) / 2.15, p.y - (-0.150 + 0.035 * vh)) * 0.78;
    let house = max(abs(q.x) - 0.050, max(q.y - 0.052 - max(0.040 - abs(q.x) * 0.72, 0.0), -q.y - 0.07));
    c = mix(c, vec3<f32>(0.018, 0.026, 0.056), smoothstep(0.010, -0.010, house));
    let roof = abs(q.y - 0.054 - max(0.040 - abs(q.x) * 0.72, 0.0));
    c += vec3<f32>(0.055, 0.075, 0.120) * smoothstep(0.013, 0.004, roof) * smoothstep(0.060, 0.050, abs(q.x));
    let wq = vec2<f32>(abs(q.x) - 0.021, q.y - 0.018);
    let on = 0.8 + 0.2 * sin(t * 0.4 + vh * 40.0);
    c += EC_BULB * (0.55 * smoothstep(0.016, 0.004, length(wq * vec2<f32>(1.0, 0.8))) + 0.050 * exp(-dot(q, q) * 420.0)) * on;
  }
  let h2 = -0.205 + 0.028 * sin(p.x * 2.3 + 2.0);
  c = mix(c, vec3<f32>(0.060, 0.085, 0.150), smoothstep(0.010, -0.010, p.y - h2));
  // Snow falling at three distances.
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let sc = 15.0 - 4.2 * fk;
    let g = vec2<f32>(p.x + 0.030 * sin(t * (0.31 + 0.07 * fk) + p.y * 3.0 + fk * 2.0), p.y) * sc + vec2<f32>(fk * 7.7, 0.0);
    // The clock is wrapped where the pattern repeats, so it can fall for ever.
    let fall = fract(t * (0.0105 + 0.0040 * fk)) * 64.0;
    let y = g.y + fall;
    let id = vec2<f32>(floor(g.x), floor(y) - 64.0 * floor(floor(y) / 64.0));
    let h = ecHash(id + fk * 29.0);
    if (h < 0.45) { continue; }
    let at = 0.25 + 0.5 * vec2<f32>(fract(h * 77.0), fract(h * 191.0));
    let d = length(vec2<f32>(fract(g.x), fract(y)) - at) / sc;
    let r = 0.0022 + 0.0017 * fk + 0.0020 * fract(h * 13.0);
    c += vec3<f32>(0.30, 0.38, 0.55) * smoothstep(r + 0.002 + px, r * 0.3, d) * (0.22 + 0.20 * fk);
  }
  return c;
}

// Half width of the chimney at height y above its gallery (0 .. 0.27).
fn ecChimney(y: f32) -> f32 {
  let k = clamp(y / 0.27, 0.0, 1.0);
  let bulge = exp(-(k - 0.30) * (k - 0.30) * 15.0);
  return 0.036 + 0.036 * bulge + 0.010 * smoothstep(0.80, 1.0, k) + 0.004 * smoothstep(0.10, 0.0, k);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let halfW = 0.5 * aspect;
  let px = 1.0 / max(dimsF.y, 1.0);
  let e = px * 0.8;
  let t = u.config.x;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);

  let row = ecLayout(halfW, clamp(u.zoom_params.x, 0.0, 1.0));
  let glowP = mix(0.35, 1.65, clamp(u.zoom_params.y, 0.0, 1.0));
  let frostP = clamp(u.zoom_params.z, 0.0, 1.0);
  let wobP = clamp(u.zoom_params.w, 0.0, 1.0) * 2.0;
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.5));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - EC_MAGIC) < 0.01;
  // Under half-float storage a repeated time can read back a hair late: that is no time at all.
  let step1 = fract(fract(t) - s0.x + 1.0);
  let dt = select(0.0, min(step1, 0.1), live && step1 < 0.9);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(1.5)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.6, 2.6, 4.5), vec3<f32>(16.0, 9.0, 18.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 6.0)), 0.0, 1.0);
  let ptrNow = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let was = select(ptrNow, clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0)), live);
  let ptr = mix(was, ptrNow, 1.0 - exp(-dt * 12.0));
  let s2 = select(vec4<f32>(0.45, 0.0, 0.0, 0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0)), live);
  // Creeping in over the first minute.
  let grown = s2.x + (1.0 - s2.x) * (1.0 - exp(-dt * 0.075));
  let active1 = clamp(max(s2.y * exp(-dt * 0.55), max(held, smoothstep(0.003, 0.02, length(ptrNow - was)))), 0.0, 1.0);
  let nearest = clamp(i32(floor(ptr.x / row.gap + 0.5 * f32(row.n - 1) + 0.5)), 0, row.n - 1);

  // Mids fog the glass up over some seconds, the bass brings up the polish; both go off slowly.
  let breath = smoothstep(0.03, 0.35, bands.y);
  let moist = clamp(s2.z + dt * (0.30 * breath * (1.08 - s2.z) - 0.045), 0.0, 1.0);
  let thump = smoothstep(0.03, 0.30, bands.x);
  let shineTo = s2.w + (thump - s2.w) * (1.0 - exp(-dt * select(0.8, 1.6, thump > s2.w)));
  let polish = select(shineTo, 0.0, thump <= 0.0 && shineTo < 0.004);

  // ── What every candle gives to the glass, the wood and the frost at this pixel.
  var spill = 0.0;
  var ghosts = vec3<f32>(0.0);
  var warmed = 0.0;
  var wood = 0.0;
  var toward = vec2<f32>(0.0);
  let chim = 1.0 + 0.85 * env.y;
  for (var i = 0; i < min(row.n, EC_MAX); i++) {
    let st = ecState(i, live);
    let burn = ecBurn(i, st.z, t, wobP, env);
    let at = ecBulbAt(i, row);
    let to = p - at;
    let d2 = dot(to, to) / (row.size * row.size);
    spill += burn * (0.0085 / (0.012 + d2) + 0.13 * exp(-d2 * 9.0));
    warmed += st.w * exp(-dot(to, to) / (0.032 * row.size));
    wood += burn * 0.024 / (0.040 + d2);
    toward -= to * burn / (0.02 + d2 * d2);
    // The two panes each hold an image of the bulb, further apart toward the sides.
    let part = vec2<f32>(at.x * 0.085 + 0.020, 0.030);
    for (var k = 1; k <= 2; k++) {
      let fk = f32(k);
      let g = (to - part * fk) / row.size;
      let lean = st.x * 0.020 * clamp(g.y / 0.05 + 0.6, 0.0, 1.6);
      let gd = length(vec2<f32>((g.x - lean) * (1.5 + 0.9 * clamp(g.y / 0.05, 0.0, 1.0)), g.y * 0.72));
      ghosts += EC_BULB * burn * (0.30 / fk) * smoothstep(0.042, 0.010, gd);
    }
  }
  spill *= glowP;
  wood *= glowP;

  // ── Glass: the night, then what the candles leave on it.
  let columns = max(floor(2.0 * halfW / 0.44 + 0.5), 1.0);
  let paneW = 2.0 * halfW / columns;
  let paneX = (p.x + halfW) / paneW;
  let paneLow = EC_SILL + 0.012;
  let paneH = (0.5 - paneLow) / 2.0;
  let paneY = (p.y - paneLow) / paneH;
  let paneId = vec2<f32>(floor(paneX), floor(paneY));
  let inPane = vec2<f32>(fract(paneX) * paneW, fract(paneY) * paneH);
  let bar = 0.0125;
  let toX = min(inPane.x, paneW - inPane.x) - bar;
  let toY = min(inPane.y, paneH - inPane.y) - bar;
  let ph = ecHash(paneId + 3.0);
  // Old glass: each pane bends the view a little its own way.
  let bend1 = vec2<f32>(ecNoise(p * 5.0 + paneId * 9.0) - 0.5, ecNoise(p * 6.0 + paneId * 5.0 + 30.0) - 0.5) * 0.016;
  var col = ecNight(p + bend1 + (ph - 0.5) * 0.010, t, px);

  // Frost: ferns from all four edges, thick rime in the corners, thinner where it is warm.
  let melt = clamp(warmed, 0.0, 1.0);
  let thickEdge = frostP * grown * (1.0 - 0.72 * melt) * (0.80 + 0.45 * ph);
  let reach = 0.215 * thickEdge;
  let sideX = step(0.5, fract(paneX));
  let sideY = step(0.5, fract(paneY));
  let seed = paneId.x * 7.0 + paneId.y * 31.0;
  var fern = 0.0;
  var rime = 0.0;
  if (reach > 0.002 && p.y > EC_SILL) {
    fern = ecFerns(toX, p.y, 0.062, reach, seed + sideX * 3.0, px);
    fern = max(fern, ecFerns(toY, p.x, 0.058, reach * 0.95, seed + 11.0 + sideY * 5.0, px));
    fern = max(fern, 0.7 * ecFerns(toX, p.y + 0.5, 0.027, reach * 0.52, seed + 19.0 + sideX * 3.0, px));
    fern = max(fern, 0.7 * ecFerns(toY, p.x + 0.5, 0.025, reach * 0.52, seed + 23.0 + sideY * 5.0, px));
    let corner = min(toX, toY) + 0.35 * max(min(max(toX, toY), 0.2) - 0.06, 0.0);
    let ragged = 0.6 * ecNoise(p * 34.0) + 0.4 * ecNoise(p * 90.0);
    rime = smoothstep(reach * (0.15 + 0.75 * ragged), 0.0, corner) * (0.55 + 0.45 * ecNoise(p * 210.0));
  }
  // Behind a candle that has gone cold the same ferns run on toward it.
  var chilled = 0.0;
  for (var i = 0; i < min(row.n, EC_MAX); i++) {
    let ice = ecChill(i, live).x;
    if (ice <= 0.0) { continue; }
    let from1 = p - ecBulbAt(i, row);
    chilled += ice * exp(-dot(from1, from1) * (32.0 - 17.0 * row.size));
  }
  if (chilled > 0.0 && p.y > EC_SILL) {
    let further = 0.2 * frostP * grown * (1.0 - 0.72 * melt) * (0.80 + 0.45 * ph) * (1.0 + 1.05 * min(chilled, 1.0));
    fern = max(fern, ecFerns(toX, p.y, 0.062, further, seed + sideX * 3.0, px));
    fern = max(fern, ecFerns(toY, p.x, 0.058, further * 0.95, seed + 11.0 + sideY * 5.0, px));
  }
  let frost = clamp(max(fern * 0.85, rime), 0.0, 1.0);
  // The spill shows on the film that every winter window has.
  let film = 0.60 + 0.55 * ecNoise(p * vec2<f32>(7.0, 4.0) + paneId * 3.0);
  col += EC_BULB * spill * 0.090 * film;
  col += ghosts * glowP * (1.0 - 0.7 * frost);
  let coldLight = vec3<f32>(0.135, 0.185, 0.300);
  let sparkle = pow(ecNoise(p * 320.0), 9.0) * (1.0 + 3.0 * env.z) * (0.6 + 0.4 * sin(t * 1.7 + 60.0 * ecNoise(p * 70.0)));
  let frostLit = coldLight + EC_BULB * spill * 0.46 + (vec3<f32>(0.5, 0.65, 1.0) + EC_BULB * spill * 2.0) * sparkle * 0.9;
  col = mix(col, frostLit, frost * 0.80);

  // Condensation gathers where the glass is cold and clear.
  let clearCold = smoothstep(0.62, 0.20, warmed) * (1.0 - smoothstep(0.05, 0.35, frost)) * step(EC_SILL, p.y);
  var bead = 0.0;
  if (moist > 0.0 && clearCold > 0.0) {
    let toLamp = toward / max(length(toward), 1e-4);
    let warm = EC_BULB * (spill * 0.72 + 0.020);
    let cool = vec3<f32>(0.10, 0.14, 0.22);
    // Heavy ones let go: each lane has one that slides, stops and slides on, and wipes a track.
    let lane = floor(p.x / 0.058);
    let lh = ecHash(vec2<f32>(lane, paneId.y + 70.0));
    let trip = fract(t * (0.060 + 0.022 * fract(lh * 13.0)) + lh * 7.0);
    let slid = clamp(trip * 1.25 + 0.035 * sin(trip * 44.0), 0.0, 1.2);
    let headY = paneH - bar - slid * paneH;
    let laneX = (lane + 0.5) * 0.058 + (lh - 0.5) * 0.026 + 0.0035 * sin(inPane.y * 34.0 + lh * 20.0);
    let runs = smoothstep(0.42, 0.75, moist) * step(0.45, fract(lh * 31.0)) * smoothstep(0.0, 0.04, trip);
    let off = vec2<f32>(p.x - laneX, inPane.y - headY);
    let track = runs * smoothstep(0.0058, 0.0034, abs(off.x)) * step(0.0, off.y);
    let wet = moist * clearCold * (1.0 - track);
    // Fine mist between the beads, no more than a breath of it.
    col = mix(col, EC_BULB * spill * 0.13 + vec3<f32>(0.050, 0.066, 0.105), 0.20 * wet);
    let small = ecBeads(p, 0.0115, wet, 11.0, px);
    let large = ecBeads(p + vec2<f32>(0.013, 0.007), 0.0310, wet * 0.95, 29.0, px);
    col = mix(col, ecWater(col, small, toLamp, warm, cool), small.z * clearCold);
    col = mix(col, ecWater(col, large, toLamp, warm, cool), large.z * clearCold);
    // The bright lip of the track, and the drop at the end of it.
    col += (warm * 0.55 + cool * 0.25) * runs * clearCold * smoothstep(0.0016, 0.0, abs(abs(off.x) - 0.0046)) * step(0.0, off.y) * exp(-off.y * 6.0);
    let drop = vec4<f32>(off / vec2<f32>(0.0062, 0.0088 + 0.0040 * step(0.0, off.y)), 0.0, 0.0);
    let dropIn = smoothstep(1.15, 0.85, length(drop.xy)) * runs;
    col = mix(col, ecWater(col, drop, toLamp, warm, cool), dropIn * clearCold);
    bead = max(max(small.z, large.z) , dropIn) * clearCold;
  }

  // ── Woodwork: glazing bars and frame, painted, lit from the room side by the row.
  let barD = min(toX, toY);
  let isBar = ecIn(barD, e) * step(EC_SILL, p.y);
  let paint = vec3<f32>(0.40, 0.39, 0.38) * (0.93 + 0.10 * ecNoise(p * vec2<f32>(20.0, 160.0)));
  let round1 = clamp(-barD / bar, 0.0, 1.0);
  let bevel = 0.45 + 0.55 * smoothstep(0.0, 0.55, round1);
  let woodLit = vec3<f32>(0.030, 0.040, 0.070) + vec3<f32>(1.0, 0.60, 0.29) * wood * 0.58;
  col = mix(col, paint * bevel * woodLit * 1.25, isBar);
  // Snow that has settled on the outside of the lower bars.
  let ledge = inPane.y - bar - 0.011 * (0.6 + 0.5 * sin(p.x * 31.0 + ph * 9.0) * 0.5) * smoothstep(0.0, 0.05, toX);
  col = mix(col, vec3<f32>(0.16, 0.21, 0.32) + EC_BULB * spill * 0.16, ecIn(ledge, e + 0.0015) * (1.0 - isBar) * step(EC_SILL, p.y) * 0.85);

  // The sill: a painted board with a rounded nose, shining a little.
  var depth = mix(0.12, 0.34, max(isBar, 0.5 * frost));
  let top = EC_SILL + 0.012;
  if (p.y < top + e) {
    let nose = -0.425;
    let k = clamp((top - p.y) / (top - nose), 0.0, 1.0);
    var lit = 0.0;
    var pool = 0.0;
    var shine = 0.0;
    for (var i = 0; i < min(row.n, EC_MAX); i++) {
      let st = ecState(i, live);
      let burn = ecBurn(i, st.z, t, wobP, env) * glowP;
      let x = (p.x - ecAt(i, row)) / row.size;
      // A flame that leans carries its light along the board.
      var xl = x;
      if (st.x != 0.0) { xl -= st.x * 0.085; }
      lit += burn * 0.0125 / (0.022 + xl * xl);
      // The foot of the candle shades the board right under it.
      pool += exp(-x * x * 160.0) * exp(-(k - 0.18) * (k - 0.18) * 30.0);
      shine += burn * exp(-xl * xl * 900.0 / (1.0 + 5.0 * k));
    }
    let grain = 0.90 + 0.13 * ecNoise(vec2<f32>(p.x * 11.0, p.y * 190.0));
    var board = vec3<f32>(0.42, 0.41, 0.40) * grain;
    let onTop = smoothstep(nose - e, nose + e, p.y);
    var s = board * (vec3<f32>(0.028, 0.036, 0.060) + vec3<f32>(1.0, 0.62, 0.32) * lit * mix(0.95, 0.56, k)) * (1.0 - 0.55 * min(pool, 1.0));
    s += EC_BULB * shine * 0.085 * (1.0 - k) * smoothstep(0.0, 0.2, k);
    // Polish: each candle stands on its own image. The board rounds off toward the room, which
    // squeezes the image more and more, and the grain breaks it up.
    if (polish > 0.0) {
      let mi = clamp(i32(floor(p.x / row.gap + 0.5 * f32(row.n - 1) + 0.5)), 0, row.n - 1);
      let ms = ecState(mi, live);
      let mb = ecBurn(mi, ms.z, t, wobP, env) * glowP;
      let deep = (EC_SILL - 0.004 - p.y) / row.size;
      if (deep > 0.0) {
        let up = deep * (1.5 + 24.0 * deep * row.size);
        let mt = ecTall(mi, row);
        let shake = (ecNoise(vec2<f32>(p.x * 14.0, p.y * 230.0)) - 0.5) * 0.030 * smoothstep(0.0, 0.25, up);
        let mx = (p.x - ecAt(mi, row)) / row.size + shake;
        let soft = 0.0030 + 0.016 * up;
        let foot = smoothstep(0.066 + soft, 0.060 - soft, abs(mx)) * smoothstep(0.020, 0.010, up);
        let wax = smoothstep(0.0230 + soft, 0.0220 - soft, abs(mx)) * smoothstep(0.012, 0.020, up) * smoothstep(mt + 0.01, mt - 0.02, up);
        let round1 = sqrt(max(1.0 - mx * mx / 0.00060, 0.0));
        let hb = vec2<f32>(mx - ms.x * 0.034, (up - mt - 0.055) * 0.62);
        let blob = exp(-dot(hb, hb) * 1500.0);
        let halo = exp(-dot(hb, hb) * 190.0);
        let wall = smoothstep(0.020, 0.0, abs(abs(mx) - ecChimney(up - mt + 0.030))) * smoothstep(mt - 0.04, mt, up) * smoothstep(mt + 0.25, mt + 0.12, up);
        var image = vec3<f32>(0.62, 0.36, 0.115) * foot * (0.10 + 0.55 * mb);
        image += vec3<f32>(0.82, 0.68, 0.46) * wax * (0.45 + 0.75 * round1) * (0.03 + mb * (0.10 + 0.55 * exp(-(mt - up) * 9.0)));
        image += (vec3<f32>(1.0, 0.62, 0.24) * blob * 1.9 + EC_BULB * (halo * 0.40 + wall * 0.22)) * mb;
        // Varnish shows least looking down on it and most where it turns away.
        let sheen = polish * (0.42 + 0.35 * k) * (0.78 + 0.35 * ecNoise(vec2<f32>(p.x * 9.0, p.y * 160.0)));
        s = s * (1.0 - 0.30 * polish * max(foot, wax)) + image * sheen * smoothstep(0.0, 0.006, deep);
      }
    }
    let under = clamp((nose - p.y) / 0.075, 0.0, 1.0);
    let face = board * (vec3<f32>(0.020, 0.026, 0.045) + EC_BULB * lit * 0.24 * exp(-under * 1.6)) * (1.0 - 0.35 * under);
    let lip = smoothstep(0.006, 0.0, abs(p.y - nose + 0.003));
    s = mix(face, s, onTop) + board * EC_BULB * lit * lip * 0.75;
    col = mix(col, s, ecIn(p.y - top, e));
    depth = mix(depth, 0.55 + 0.20 * k, ecIn(p.y - top, e));
  }

  // ── The candle that stands here.
  let ci = clamp(i32(floor(p.x / row.gap + 0.5 * f32(row.n - 1) + 0.5)), 0, row.n - 1);
  let st = ecState(ci, live);
  let burn = ecBurn(ci, st.z, t, wobP, env);
  let lamp = burn * glowP;
  // A candle that is out still stands in the light of the others.
  let round2 = lamp + 0.30 * wood;
  let tall = ecTall(ci, row);
  let q = (p - vec2<f32>(ecAt(ci, row), EC_SILL)) / row.size;
  let qe = e / row.size;
  let hc = ecHash(vec2<f32>(f32(ci), 12.0));
  var solid = 0.0;
  if (abs(q.x) < 0.13 && q.y > -0.05 && q.y < tall + 0.34) {
    let upLit = lamp * 0.022 / (0.012 + (q.y - tall) * (q.y - tall));
    // Brass foot: a dish, a step and a finger loop.
    let foot = min(ecBox(q - vec2<f32>(0.0, 0.004), vec2<f32>(0.064, 0.003)) - 0.005, ecBox(q - vec2<f32>(0.0, 0.020), vec2<f32>(0.024 + 0.018 * smoothstep(0.032, 0.008, q.y), 0.012)) - 0.003);
    let loop1 = abs(length((q - vec2<f32>(0.078, 0.020)) * vec2<f32>(1.0, 1.15)) - 0.015) - 0.0032;
    let brassD = min(foot, loop1);
    let bx = q.x / 0.066;
    let gleam = 0.10 + 0.85 * exp(-(bx + 0.35) * (bx + 0.35) * 22.0) + 0.45 * exp(-(bx - 0.55) * (bx - 0.55) * 40.0) + 0.45 * smoothstep(0.0, 0.011, q.y) * smoothstep(0.018, 0.010, q.y);
    let brass = vec3<f32>(0.62, 0.36, 0.115) * gleam * (0.10 + 0.80 * round2) + vec3<f32>(0.010, 0.013, 0.022);
    let brassIn = ecIn(brassD, qe);
    col = mix(col, brass, brassIn);
    solid = max(solid, brassIn);
    // Ivory taper, with drips cast into it.
    let ang = q.x / 0.0235;
    let drip = 0.0040 * max(0.0, sin(q.x * 330.0 + hc * 20.0)) * smoothstep(tall - 0.045 - 0.075 * abs(sin(q.x * 165.0 + hc * 10.0)), tall - 0.010, q.y);
    let tube = max(abs(q.x) - 0.0225 - drip, max(q.y - tall, 0.030 - q.y));
    let side1 = sqrt(max(1.0 - ang * ang, 0.0));
    let glowIn = exp(-(tall - q.y) * 11.0);
    let run = smoothstep(0.004, 0.0, abs(q.y - (tall - 0.030 - 0.060 * abs(sin(q.x * 165.0 + hc * 10.0)))));
    let ivory = vec3<f32>(0.82, 0.76, 0.64);
    var wax = ivory * (vec3<f32>(0.018, 0.024, 0.042) + vec3<f32>(1.0, 0.70, 0.42) * (lamp * (0.05 + 0.42 * glowIn) + 0.13 * wood) * (0.45 + 0.75 * side1));
    wax += ivory * EC_BULB * min(upLit, 2.0) * 0.16 * side1;
    wax *= 1.0 - 0.30 * run * smoothstep(tall - 0.12, tall, q.y);
    wax += vec3<f32>(0.9, 0.75, 0.55) * exp(-(ang + 0.42) * (ang + 0.42) * 26.0) * 0.050 * (0.4 + lamp);
    let tubeIn = ecIn(tube, qe);
    col = mix(col, wax, tubeIn);
    solid = max(solid, tubeIn);

    // Inside the chimney: the lit air, the socket, the bulb.
    let y1 = q.y - (tall - 0.030);
    let inside = ecChimney(y1);
    let chimD = max(abs(q.x) - inside, max(-y1, y1 - 0.27));
    let chimIn = ecIn(chimD, qe);
    let b = q - vec2<f32>(0.0, tall + 0.010);
    // The lit air goes with the flame when the pointer leans it.
    let sway = st.x;
    var bd = b - vec2<f32>(0.0, 0.050);
    if (sway != 0.0) { bd -= vec2<f32>(sway * 0.030, -0.006 * abs(sway)); }
    let air = exp(-dot(bd, bd) * 95.0) + 0.38 * exp(-dot(bd * vec2<f32>(1.2, 0.55), bd * vec2<f32>(1.2, 0.55)) * 70.0);
    col = mix(col, col * vec3<f32>(0.90, 0.87, 0.82), chimIn * (1.0 - solid));
    col += EC_BULB * lamp * chim * air * 0.27 * chimIn;
    let sock = ecBox(q - vec2<f32>(0.0, tall + 0.006), vec2<f32>(0.0125, 0.008)) - 0.002;
    col = mix(col, vec3<f32>(0.50, 0.30, 0.10) * (0.20 + 1.2 * lamp) * (0.4 + 0.8 * exp(-(q.x * 90.0 + 0.4) * (q.x * 90.0 + 0.4))), ecIn(sock, qe));
    solid = max(solid, ecIn(sock, qe));

    // The bulb: blown like a flame, and it bows like one.
    let k = clamp(b.y / 0.112, 0.0, 1.0);
    let quiver = wobP * (0.10 * sin(t * 3.1 + hc * 9.0) + 0.07 * sin(t * 7.3 + hc * 23.0) + env.x * 0.42 * sin(t * 8.7 + hc * 31.0));
    let lean = clamp(st.x + quiver, -1.15, 1.15);
    let bowed = b.x - lean * (0.014 * k + 0.038 * k * k) - 0.0035 * sin(k * 5.0);
    let half1 = 0.0275 * pow(sin(3.14159 * pow(max(k, 1e-4), 0.62)), 0.82) * (1.0 - 0.22 * k) + 0.0005;
    let bulbD = max((abs(bowed) - half1) * 0.82, max(-b.y, b.y - 0.112));
    let bulbIn = ecIn(bulbD, qe);
    let bx1 = clamp(bowed / max(half1, 1e-4), -1.0, 1.0);
    let hot = smoothstep(0.0, 0.85, burn);
    // The filament: a tall loop on two wires.
    let fy = (b.y - 0.034) / 0.024;
    let wire = min(abs(length(vec2<f32>(bowed / 0.0078, fy)) - 1.0) * 0.0072, max(abs(abs(bowed) - 0.0060), b.y - 0.030) + step(0.032, b.y));
    let thread = exp(-wire * wire / (0.0000030 + qe * qe * 0.6));
    let ember = clamp(burn + 0.35 * exp(-max(EC_OUT - st.z, 0.0) * 1.7) * step(0.01, st.z), 0.0, 1.6);
    var glass = col * 0.86 + vec3<f32>(0.035, 0.045, 0.070) * pow(abs(bx1), 3.0);
    glass += vec3<f32>(0.50, 0.55, 0.62) * exp(-(bx1 + 0.48) * (bx1 + 0.48) * 30.0) * smoothstep(0.1, 0.4, k) * smoothstep(0.85, 0.5, k) * (0.10 + 0.25 * lamp);
    let heart = exp(-dot(vec2<f32>(bowed * 1.2, b.y - 0.040), vec2<f32>(bowed * 1.2, b.y - 0.040)) * 1500.0);
    let flame = mix(vec3<f32>(1.0, 0.30, 0.050), vec3<f32>(1.0, 0.66, 0.26), clamp(heart * 1.2 + 0.35 * (1.0 - abs(bx1)), 0.0, 1.0)) * (0.60 + 2.0 * heart + 0.25 * (1.0 - k));
    glass = mix(glass, flame * max(lamp, 0.0), hot * 0.93);
    glass += mix(vec3<f32>(1.0, 0.16, 0.03), vec3<f32>(1.0, 0.80, 0.46), hot) * thread * ember * (0.8 + 2.4 * hot) * mix(0.6, 1.0, glowP);
    col = mix(col, glass, bulbIn);
    solid = max(solid, bulbIn * 0.9);

    // The chimney's glass in front: most of it seen at the edges, where it lies along the view.
    if (chimIn > 0.0 || chimD < 0.02) {
      let cx = clamp(q.x / max(inside, 1e-4), -1.0, 1.0);
      let graze = pow(abs(cx), 7.0);
      let fall = exp(-(y1 - 0.085) * (y1 - 0.085) * 55.0);
      // The wall that the flame leans to flares, and the far one goes dim.
      let rimC = EC_BULB * lamp * chim * (0.95 * fall + 0.10) + vec3<f32>(0.045, 0.060, 0.095);
      col += rimC * graze * chimIn * 0.62;
      if (sway != 0.0) {
        col += EC_BULB * lamp * chim * 0.95 * fall * clamp(cx * sway * 1.25, -0.80, 1.5) * graze * chimIn * 0.62;
        let hs = vec2<f32>((cx - sign(sway) * 0.80) * inside, (y1 - 0.105) * 0.55);
        col += EC_BULB * lamp * chim * min(abs(sway), 1.2) * exp(-dot(hs, hs) * 2600.0) * 0.75 * chimIn;
      }
      // Long window lights, bent to the shape of the glass.
      let l1 = exp(-(cx + 0.66) * (cx + 0.66) * 190.0) * smoothstep(0.012, 0.06, y1) * smoothstep(0.255, 0.17, y1);
      let l2 = exp(-(cx - 0.74) * (cx - 0.74) * 320.0) * smoothstep(0.03, 0.08, y1) * smoothstep(0.19, 0.12, y1);
      col += (vec3<f32>(0.40, 0.45, 0.55) * 0.16 + vec3<f32>(1.0, 0.72, 0.42) * lamp * chim * 0.22) * (l1 + 0.6 * l2) * chimIn;
      // The bulb, mirrored small in the far wall.
      var mq = vec2<f32>((abs(cx) - 0.52) * 0.055, y1 - 0.088);
      if (sway != 0.0) { mq.x -= 0.0088 * sway * sign(cx); }
      col += EC_BULB * lamp * chim * exp(-dot(mq * vec2<f32>(1.0, 0.45), mq * vec2<f32>(1.0, 0.45)) * 16000.0) * 0.55 * chimIn;
      // Out in the cold: ferns climb the glass from its rim and its gallery. When the bulb is
      // back they clear from the light outward, and run together into drops.
      let cold = ecChill(ci, live);
      if (cold.x > 0.0 && chimIn > 0.0) {
        let turn = asin(cx * 0.985) * inside;
        let want = cold.x * smoothstep(0.0, 0.25, frostP);
        let grow = want * 0.185;
        let sd = f32(ci) * 13.0;
        var ice = ecFerns(0.272 - y1, turn + 0.2, 0.034, grow, 101.0 + sd, qe);
        ice = max(ice, ecFerns(y1 + 0.002, turn + 0.2, 0.030, grow * 0.90, 131.0 + sd, qe));
        let edge1 = min(0.272 - y1, y1 + 0.004);
        let crust = smoothstep(grow * (0.18 + 0.75 * ecNoise(vec2<f32>(turn * 60.0, y1 * 60.0) + sd)), 0.0, edge1) * (0.55 + 0.45 * ecNoise(vec2<f32>(turn, y1) * 330.0));
        let thaw = 0.150 * smoothstep(0.12, 0.90, st.w) * smoothstep(0.05, 0.6, burn);
        let far = length(vec2<f32>(turn, (y1 - 0.092) * 0.80));
        let ringed = smoothstep(thaw * 0.80, thaw * 1.10 + 0.002, far + 0.012 * (ecNoise(vec2<f32>(turn, y1) * 90.0) - 0.5));
        let iced = clamp(max(ice * 0.95, crust), 0.0, 1.0) * ringed * chimIn;
        let iceLit = vec3<f32>(0.175, 0.235, 0.360) + EC_BULB * (spill * 0.34 + lamp * 0.55 * exp(-far * 9.0)) + vec3<f32>(0.35, 0.45, 0.60) * graze * 0.5;
        col = mix(col, iceLit, iced * 0.84);
        solid = max(solid, iced * 0.9);
      }
      if (cold.y > 0.0 && chimIn > 0.0) {
        let turn = asin(cx * 0.985) * inside;
        // Drops creep down the glass as they gather.
        let wb = ecBeads(vec2<f32>(turn + 0.5, y1 + 0.012 * (1.0 - cold.y)), 0.0135, cold.y, 211.0 + f32(ci) * 5.0, qe);
        let toLamp = normalize(vec2<f32>(-turn, 0.092 - y1) + vec2<f32>(1e-4, 0.0));
        col = mix(col, ecWater(col, wb, toLamp, EC_BULB * (0.10 + 0.75 * lamp * exp(-abs(y1 - 0.092) * 7.0)), vec3<f32>(0.12, 0.16, 0.24)), wb.z * chimIn);
      }
      // Ground lip at the top, brass gallery at the foot.
      let lipD = length(vec2<f32>(q.x / inside, (y1 - 0.268) / 0.0052)) - 1.0;
      let lipIn = smoothstep(0.32, 0.0, abs(lipD)) * step(abs(q.x), inside * 1.2);
      col += (EC_BULB * lamp * chim * 0.42 + vec3<f32>(0.060, 0.075, 0.110)) * lipIn;
      let gal = ecBox(q - vec2<f32>(0.0, tall - 0.031), vec2<f32>(0.041, 0.0045)) - 0.0015;
      let teeth = 0.75 + 0.35 * cos(q.x * 520.0);
      let gx = q.x / 0.042;
      col = mix(col, vec3<f32>(0.62, 0.36, 0.115) * teeth * (0.15 + 0.9 * lamp) * (0.25 + 0.9 * exp(-(gx + 0.35) * (gx + 0.35) * 14.0) + 0.35 * exp(-(gx - 0.6) * (gx - 0.6) * 30.0)), ecIn(gal, qe));
      solid = max(solid, max(ecIn(gal, qe), chimIn * (0.25 + 0.6 * graze)));
    }
    depth = mix(depth, 0.86, clamp(solid, 0.0, 1.0));
  }

  // Bloom of every bulb, over glass and wood alike.
  col += EC_BULB * spill * 0.050 * (1.0 + 0.5 * env.y);
  let vig = p / vec2<f32>(max(aspect, 0.6), 1.0);
  col *= 1.0 - 0.42 * smoothstep(0.12, 0.52, dot(vig, vig));

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = ecAces(hdr);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Wood, wax and brass are solid, frost nearly so; clear glass lets the next layer through.
  let sillIn = ecIn(p.y - top, e);
  let alpha = clamp(max(max(solid, max(isBar, sillIn)), 0.46 + 0.42 * max(frost, 0.45 * bead) + 0.9 * lum), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  // ── State for the next frame.
  var stored = vec4<f32>(0.0);
  if (coord.y == 0) {
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), EC_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      stored = vec4<f32>(grown, active1, moist, polish);
    }
  } else if (coord.y == 2 && coord.x < row.n) {
    // A dark bulb lets the frost climb; a burning one melts it into drops, which dry in time.
    let me = ecState(coord.x, live);
    var ice = ecChill(coord.x, live);
    if (me.z > 0.0 && ecBurn(coord.x, me.z, t, 0.0, env) < 0.45) {
      ice.x += (1.0 - ice.x) * (1.0 - exp(-dt * 0.95));
    } else if (ice.x > 0.0) {
      ice.y = min(ice.y + dt * ice.x * 0.9, 1.0);
      ice.x = max(ice.x * exp(-dt * 0.55) - dt * 0.03, 0.0);
    }
    ice.y = max(ice.y * exp(-dt * 0.12) - dt * 0.012, 0.0);
    stored = vec4<f32>(ice, 0.0, 0.0);
  } else if (coord.y == 1 && coord.x < row.n) {
    let me = ecState(coord.x, live);
    let at = ecBulbAt(coord.x, row);
    // A draught from the pointer: it leans the nearest flame, and hurrying past throws it over.
    var goal = 0.0;
    var gust = 0.0;
    if (coord.x == nearest) {
      let to = ptr - at;
      let close = exp(-dot(to, to) / (0.16 * row.size));
      goal = clamp(to.x / (0.10 * row.size), -1.0, 1.0) * close * active1 * (0.75 + 0.35 * held);
      gust = clamp((ptrNow.x - was.x) * 60.0, -9.0, 9.0) * close;
    }
    var a = me.x;
    var v = me.y;
    for (var i = 0; i < 4; i++) {
      v += (92.0 * (goal - a) - 4.2 * v + gust * 12.0) * dt * 0.25;
      a = clamp(a + v * dt * 0.25, -1.4, 1.4);
    }
    var left = max(me.z - dt, 0.0);
    let n = min(u32(u.config.y), 50u);
    for (var i = 0u; i < n; i++) {
      let start = u.ripples[i].z;
      let age = t - start;
      if (start <= 0.0 || age < 0.0 || age > 0.30) { continue; }
      let cx = (genRippleUv(i).x - 0.5) * aspect;
      let hit = clamp(i32(floor(cx / row.gap + 0.5 * f32(row.n - 1) + 0.5)), 0, row.n - 1);
      if (hit == coord.x && left < EC_OUT - 0.6) { left = EC_OUT; }
    }
    let warmGoal = clamp(ecBurn(coord.x, left, t, 0.0, env) * glowP, 0.0, 1.0);
    let warm = me.w + (warmGoal - me.w) * (1.0 - exp(-dt * 1.1));
    stored = vec4<f32>(a, v, left, warm);
  }
  textureStore(dataTextureA, coord, stored);
}
