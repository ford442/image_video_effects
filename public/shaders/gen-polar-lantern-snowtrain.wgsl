// ═══════════════════════════════════════════════════════════════════
//  Polar Lantern Snowtrain
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-26
//  Ideas: one distance travelled drives everything that moves, so wheels, rods, chuffs,
//         trestle, valley and the clack of the rail joints keep time at any speed; steam
//         is a density field carried by curl noise, its own heat and the wind of the
//         train, fed one puff per turn of the wheels; the headlamp is marched through
//         that steam, so plumes catch the beam and throw shadow lanes down it; the
//         whistle blows a jet from the dome to wherever you click; each bass hit knocks
//         sparks from the wheels that fall through the trestle and light its timbers;
//         every carriage window lays a pool of gold on the drifts below; diamond dust
//         glints in the beam as the lamp turns, and bends a piece of ice halo across
//         it; the whistle's pressure front shoves steam and snow aside
//  A packing: raw state, never tone-mapped. Rows 1 and up: r = steam density 0..4,
//         g = steam heat 0..1, b = whistle steam 0..1, a = lamp light left after the
//         steam 0..1 (averaged over frames, which removes the march noise).
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y), 1 = (eased bass,
//         mids, treble, held), 2 = (distance whole, distance fraction, snow drift
//         whole, fraction), 3 = (lamp angle, gust 0..1, whistle 0..1, 0),
//         4 = (driver turns whole, fraction, rail joint phase 0..1, slow bass level),
//         5..7 = the last three bursts of sparks (age 0..8, strength 0..1, seed, wind).
// ═══════════════════════════════════════════════════════════════════
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom), shrunk to fit on a narrow frame. Pointer and clicks come from
//  _gen_pointer.wgsl.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PS_TAU: f32 = 6.28318530718;
const PS_MAGIC: f32 = 17.375;
const PS_CLICKS: u32 = 4u;
const PS_ROUTE: f32 = 1024.0;          // distance before the scenery repeats
const PS_DRIFT: f32 = 256.0;
// Driver turns before the wheel angle repeats. Every gearing (1.9, 2.0, 2.06 on eight
// spokes, and the half-turn chuff) comes back to where it started after this many.
const PS_TURNS: f32 = 50.0;
const PS_BRASS: vec3<f32> = vec3<f32>(1.0, 0.62, 0.22);
const PS_LAMP: vec3<f32> = vec3<f32>(1.0, 0.76, 0.40);
const PS_GOLD: vec3<f32> = vec3<f32>(1.0, 0.60, 0.20);
const PS_MOONLIGHT: vec3<f32> = vec3<f32>(0.60, 0.76, 1.0);
const PS_MOON: vec2<f32> = vec2<f32>(-0.56, 0.335);
// Places on the locomotive: u = from the front buffer, v = above the rail.
const PS_STACK: vec2<f32> = vec2<f32>(-0.066, 0.183);
const PS_WHISTLE: vec2<f32> = vec2<f32>(-0.212, 0.170);
const PS_HEAD: vec2<f32> = vec2<f32>(-0.012, 0.131);
const PS_BURSTS: i32 = 3;
const PS_SPARKS: i32 = 12;
// Where sparks come from: the drivers, the ash pan, the tender and the first bogies.
const PS_SPARK_AT: array<f32, 8> = array<f32, 8>(-0.137, -0.209, -0.281, -0.262, -0.262, -0.392, -0.482, -0.591);
const PS_WHEEL: f32 = 0.034;

fn psAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn psHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn psWrap(x: f32, n: f32) -> f32 {
  return x - n * floor(x / n);
}

// Value noise that repeats every n cells in x, so the scenery closes on itself.
fn psNoiseN(p: vec2<f32>, n: f32) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let x0 = psWrap(i.x, n);
  let x1 = psWrap(i.x + 1.0, n);
  let a = psHash(vec2<f32>(x0, i.y));
  let b = psHash(vec2<f32>(x1, i.y));
  let c = psHash(vec2<f32>(x0, i.y + 1.0));
  let d = psHash(vec2<f32>(x1, i.y + 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn psNoise(p: vec2<f32>) -> f32 {
  return psNoiseN(p, 65536.0);
}

fn psState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

fn psField(q: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(q, vec2<i32>(0, 1), dims - 1), 0);
}

// Last frame's steam at a point in texels, bilinear by hand. Row 0 is state.
fn psSteam(at: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let g = at - 0.5;
  let b = floor(g);
  let f = g - b;
  let i = vec2<i32>(b);
  let low = mix(psField(i, dims), psField(i + vec2<i32>(1, 0), dims), f.x);
  let high = mix(psField(i + vec2<i32>(0, 1), dims), psField(i + vec2<i32>(1, 1), dims), f.x);
  return clamp(mix(low, high, f.y), vec4<f32>(0.0), vec4<f32>(4.0));
}

fn psBox(q: vec2<f32>, c: vec2<f32>, h: vec2<f32>) -> f32 {
  let d = abs(q - c) - h;
  return max(d.x, d.y);
}

fn psSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 1e-9), 0.0, 1.0));
}

// The rail crosses the valley on a long, shallow hump.
fn psRail(x: f32) -> f32 {
  return -0.128 - 0.035 * x * x;
}

// ── Scenery ─────────────────────────────────────────────────────────
struct Range {
  top: f32,
  lit: f32,
}

// Snow peaks. x in cells, repeating every n; faces turn toward the moon or away from it.
fn psPeaks(x: f32, y: f32, n: f32, tall: f32, base: f32, seed: f32) -> Range {
  var h = 0.0;
  var a = 0.56;
  var f = 1.0;
  for (var o = 0; o < 4; o++) {
    let v = psNoiseN(vec2<f32>(x * f, seed + f32(o) * 7.0), n * f);
    h += a * (1.0 - abs(2.0 * v - 1.0));
    a *= 0.44;
    f *= 2.0;
  }
  let top = base + tall * h * h;
  let down = max(top - y, 0.0) / tall;
  // Spurs run down from the ridge; each has a moonlit side and a blue one.
  let crook = 0.55 * (psNoiseN(vec2<f32>(x * 4.0, seed + 30.0 + down * 5.0), n * 4.0) - 0.5);
  let spur = psNoiseN(vec2<f32>((x + crook * down) * 10.0 + down * 1.5, seed + 40.0 + down * 2.0), n * 10.0);
  let next = psNoiseN(vec2<f32>((x + crook * down) * 10.0 + down * 1.5 + 0.28, seed + 40.0 + down * 2.0), n * 10.0);
  let fine = psNoiseN(vec2<f32>(x * 40.0 + down * 9.0, seed + 90.0 + down * 34.0), n * 40.0) - 0.5;
  return Range(top, smoothstep(-0.07, 0.09, next - spur + 0.16 * fine));
}

// A bank of firs along a snow slope. Returns rgb and cover; beam lights the snow on them.
fn psFirs(p: vec2<f32>, x: f32, n: f32, cell: f32, ground: f32, tall: f32, dark: vec3<f32>, snow: vec3<f32>, px: f32) -> vec4<f32> {
  var cover = smoothstep(px, -px, p.y - ground);
  var c = snow * (0.72 + 0.45 * psNoiseN(vec2<f32>(x * 3.0, p.y * 60.0), n * 3.0)) * mix(1.0, 0.55, smoothstep(0.0, 0.12, ground - p.y));
  for (var k = 0; k < 2; k++) {
    let gx = x + 0.5 * f32(k);
    let id = psWrap(floor(gx), n);
    let h = psHash(vec2<f32>(id, 3.0 + f32(k)));
    if (h < 0.22) { continue; }
    let dx = (fract(gx) - 0.5 - 0.22 * (h - 0.6)) * cell;
    let tip = ground + tall * (0.50 + 0.62 * h) - 0.012 * f32(k);
    let up = tip - p.y;
    if (up < 0.0 || p.y < ground - 0.03) { continue; }
    let rows = 5.0 + 3.0 * h;
    let tier = fract(up / tall * rows);
    let half1 = 0.26 * up * (0.62 + 0.55 * tier) + 0.0012;
    let m = smoothstep(px, -px, abs(dx) - half1);
    let load1 = smoothstep(0.42, 0.10, tier + 0.35 * psNoise(vec2<f32>(dx * 300.0 + id, up * 160.0))) * 0.85;
    let side = 0.72 - 0.5 * clamp(dx / max(half1, 1e-4), -1.0, 1.0);
    c = mix(c, mix(dark, snow * 1.15 * side, load1), m);
    cover = max(cover, m);
  }
  return vec4<f32>(c, cover);
}

// One burst of sparks: rgb, and how much it lights what is near.
fn psEmbers(p: vec2<f32>, nose: f32, b: vec4<f32>, px: f32) -> vec4<f32> {
  var out = vec4<f32>(0.0);
  if (b.y <= 0.0 || b.x > 1.25) { return out; }
  for (var j = 0; j < PS_SPARKS; j++) {
    let fj = f32(j);
    let h1 = psHash(vec2<f32>(b.z + 0.5, fj));
    let h2 = psHash(vec2<f32>(b.z + 0.5, fj + 40.0));
    let h3 = psHash(vec2<f32>(b.z + 0.5, fj + 80.0));
    let a = b.x - 0.16 * h3;
    let life = 0.55 + 0.50 * h2;
    if (a <= 0.0 || a > life || h1 > 0.35 + 0.65 * b.y) { continue; }
    let x0 = nose + PS_SPARK_AT[i32(h2 * 7.99)] + 0.012 * (h3 - 0.5);
    let v0 = vec2<f32>(-0.10 - 0.34 * h1 - 0.22 * b.w, mix(-0.30, 0.10, h3));
    // Air drag on the throw, then gravity; the wind has the last word.
    let ease = (1.0 - exp(-2.2 * a)) / 2.2;
    let at = vec2<f32>(x0, psRail(x0) - 0.004) + v0 * ease + vec2<f32>(-0.05 * b.w * a * a, -0.34 * a * a);
    let vel = v0 * exp(-2.2 * a) + vec2<f32>(-0.10 * b.w * a, -0.68 * a);
    let d = psSeg(p, at, at - vel * 0.020);
    let cool = a / life;
    let bright = smoothstep(0.0, 0.03, a) * (1.0 - cool) * (0.65 + 0.35 * sin(a * 38.0 + h1 * 40.0)) * (0.5 + 0.5 * b.y);
    let hue = mix(mix(vec3<f32>(1.0, 0.86, 0.52), vec3<f32>(1.0, 0.45, 0.10), smoothstep(0.0, 0.4, cool)), vec3<f32>(0.8, 0.12, 0.02), smoothstep(0.4, 1.0, cool));
    let core = 0.0011 + 0.55 * px;
    out += vec4<f32>(hue * (exp(-d * d / (core * core)) * 2.6 + 0.10 * exp(-d * 130.0)), 0.16 * exp(-dot(p - at, p - at) * 420.0)) * bright;
  }
  return out;
}

// ── Rolling stock ───────────────────────────────────────────────────
fn psOver(base: vec4<f32>, c: vec3<f32>, m: f32) -> vec4<f32> {
  return vec4<f32>(mix(base.rgb, c, m), max(base.a, m));
}

// Light on a horizontal cylinder, s = -1 bottom .. 1 top.
fn psTube(s: f32) -> f32 {
  let k = clamp(s, -1.0, 1.0);
  return 0.20 + 0.55 * max(k, 0.0) * sqrt(max(1.0 - k * k * 0.6, 0.0)) + 0.55 * exp(-(k - 0.46) * (k - 0.46) * 60.0) + 0.16 * exp(-(k + 0.72) * (k + 0.72) * 14.0);
}

fn psWheelAt(base: vec4<f32>, q: vec2<f32>, c: vec2<f32>, r: f32, turn: f32, px: f32, spokes: f32, weight: f32) -> vec4<f32> {
  let v = q - c;
  let d = length(v);
  if (d > r + 2.0 * px) { return base; }
  var o = psOver(base, vec3<f32>(0.010, 0.010, 0.014), smoothstep(px, -px, d - r) * 0.80);
  let a = atan2(v.y, v.x + 1e-6) - turn;
  let k = (fract(a / PS_TAU * spokes) - 0.5) / spokes * PS_TAU * d;
  let sp = smoothstep(0.0011 + px, 0.0011 - px, abs(k)) * step(d, r * 0.88);
  let light = 0.65 + 0.45 * v.y / r;
  o = psOver(o, vec3<f32>(0.34, 0.022, 0.026) * light, sp);
  let ring = smoothstep(px, -px, abs(d - r * 0.92) - r * 0.085);
  o = psOver(o, mix(vec3<f32>(0.30, 0.020, 0.024), vec3<f32>(0.42, 0.44, 0.50), step(r * 0.93, d)) * light, ring);
  if (weight > 0.0) {
    let ca = cos(a);
    let cw = smoothstep(px, -px, max(r * 0.42 - d * -ca, d - r * 0.86));
    o = psOver(o, vec3<f32>(0.24, 0.017, 0.022) * light, cw);
  }
  return psOver(o, PS_BRASS * 0.42 * light, smoothstep(px, -px, d - r * 0.18));
}

fn psLoco(q: vec2<f32>, roll: f32, px: f32, fire: f32, aim: f32, t: f32) -> vec4<f32> {
  var o = vec4<f32>(0.0);
  let green = vec3<f32>(0.018, 0.075, 0.050);
  let red = vec3<f32>(0.30, 0.018, 0.024);
  let iron = vec3<f32>(0.022, 0.024, 0.031);
  // Frame and the dark between the wheels.
  o = psOver(o, iron * 0.5, smoothstep(px, -px, psBox(q, vec2<f32>(-0.175, 0.040), vec2<f32>(0.165, 0.014))));
  // Boiler, smokebox, bands.
  let s = (q.y - 0.092) / 0.036;
  let barrel = psBox(q, vec2<f32>(-0.140, 0.092), vec2<f32>(0.118, 0.036));
  let bm = smoothstep(px, -px, barrel);
  if (bm > 0.0) {
    let smoke = step(-0.092, q.x);
    var c = mix(green, iron * 0.9, smoke) * psTube(s) * 2.1 + PS_MOONLIGHT * 0.12 * smoothstep(0.72, 1.0, s) ;
    let band = min(min(abs(q.x + 0.094), abs(q.x + 0.150)), min(abs(q.x + 0.200), abs(q.x + 0.026)));
    c = mix(c, PS_BRASS * psTube(s) * 0.95, smoothstep(0.0022 + px, 0.0022, band));
    let rivet = length(vec2<f32>((fract(q.x / 0.0085) - 0.5) * 0.0085, abs(abs(s) - 0.72) * 0.036));
    c += vec3<f32>(0.10, 0.11, 0.14) * smoke * smoothstep(0.0013, 0.0004, rivet) * step(-0.088, q.x);
    // Holly garland along the handrail, with small lamps.
    let sag = 0.105 + 0.0055 * cos(q.x / 0.036 * PS_TAU);
    let g = psNoise(vec2<f32>(q.x * 620.0, q.y * 620.0));
    let gm = smoothstep(0.0062, 0.0030, abs(q.y - sag) + 0.0022 * g) * step(q.x, -0.034);
    c = mix(c, mix(vec3<f32>(0.008, 0.050, 0.022), vec3<f32>(0.05, 0.17, 0.08), g), gm);
    let li = floor(q.x / 0.018);
    let ld = length(vec2<f32>((fract(q.x / 0.018) - 0.5) * 0.018, q.y - sag + 0.002));
    let lc = select(select(vec3<f32>(1.0, 0.62, 0.22), vec3<f32>(1.0, 0.13, 0.08), psWrap(li, 3.0) < 0.5), vec3<f32>(0.25, 0.85, 0.40), psWrap(li, 3.0) > 1.5);
    c += lc * (smoothstep(0.0030, 0.0012, ld) * 1.5 + 0.20 * exp(-ld * 190.0)) * step(q.x, -0.034) * (0.75 + 0.25 * sin(t * 1.7 + li * 2.1));
    o = psOver(o, c, bm);
  }
  // Front plate with its brass star.
  o = psOver(o, iron * 2.0 * (0.7 + 0.5 * s), smoothstep(px, -px, psBox(q, vec2<f32>(-0.0185, 0.092), vec2<f32>(0.0045, 0.030))));
  // Chimney with a flared brass cap.
  let cy = (q.y - 0.126) / 0.056;
  let cw = 0.0120 + 0.0060 * smoothstep(0.0, 1.0, cy) + 0.0045 * smoothstep(0.16, 0.0, cy);
  let cx = (q.x + 0.066) / cw;
  let chim = smoothstep(px, -px, max(abs(q.x + 0.066) - cw, abs(cy - 0.5) * 0.056 - 0.028));
  let round1 = sqrt(max(1.0 - cx * cx, 0.0));
  let gleam = 0.22 + 0.55 * round1 * round1 + 0.7 * exp(-(cx + 0.42) * (cx + 0.42) * 26.0);
  o = psOver(o, mix(iron * 1.6, PS_BRASS * 0.62, step(0.80, cy)) * gleam + vec3<f32>(1.0, 0.35, 0.08) * fire * 0.35 * smoothstep(0.86, 1.0, cy), chim);
  // Sand dome, bell and steam dome.
  let d1 = length(vec2<f32>((q.x + 0.121) / 0.015, max(q.y - 0.128, 0.0) / 0.020)) - 1.0;
  o = psOver(o, green * 2.4 * (0.35 + 0.8 * clamp(0.5 - (q.x + 0.121) * 26.0 + (q.y - 0.13) * 20.0, 0.0, 1.0)), smoothstep(px, -px, max(d1 * 0.015, 0.120 - q.y)));
  let d2x = (q.x + 0.176) / 0.018;
  let d2 = length(vec2<f32>(d2x, max(q.y - 0.136, 0.0) / 0.021)) - 1.0;
  let domeL = 0.18 + 0.42 * sqrt(max(1.0 - d2x * d2x, 0.0)) + 0.95 * exp(-(d2x + 0.40) * (d2x + 0.40) * 22.0);
  o = psOver(o, PS_BRASS * 0.80 * domeL, smoothstep(px, -px, max(d2 * 0.018, 0.120 - q.y)));
  o = psOver(o, PS_BRASS * 0.75, smoothstep(px, -px, psBox(q, PS_WHISTLE - vec2<f32>(0.0, 0.020), vec2<f32>(0.0026, 0.020))));
  o = psOver(o, PS_BRASS * 0.95, smoothstep(px, -px, psBox(q, PS_WHISTLE - vec2<f32>(0.0, 0.004), vec2<f32>(0.0046, 0.0032))));
  // Running board, cylinder, cowcatcher.
  o = psOver(o, red * (0.8 + 9.0 * (q.y - 0.050)), smoothstep(px, -px, psBox(q, vec2<f32>(-0.150, 0.053), vec2<f32>(0.142, 0.0058))));
  o = psOver(o, PS_BRASS * 0.60, smoothstep(px, -px, psBox(q, vec2<f32>(-0.150, 0.0592), vec2<f32>(0.142, 0.0014))));
  let bar = 0.046 - (q.x + 0.010) * 0.85;
  let cat = max(max(-0.012 - q.x, q.y - bar), 0.006 - q.y);
  let slat = 0.55 + 0.45 * smoothstep(0.30, 0.45, abs(fract((q.x - q.y * 0.45) / 0.0082) - 0.5));
  o = psOver(o, red * 1.15 * slat, smoothstep(px, -px, cat));
  o = psOver(o, PS_BRASS * 0.5, smoothstep(px, -px, abs(q.y - bar) - 0.0016) * step(-0.012, q.x) * step(0.006, q.y) * step(q.x, 0.042));
  // Cab, with the fire lighting it from inside.
  let cab = psBox(q, vec2<f32>(-0.300, 0.108), vec2<f32>(0.050, 0.060));
  if (cab < 2.0 * px) {
    var c = red * (0.70 + 3.4 * (q.y - 0.09));
    let line1 = abs(psBox(q, vec2<f32>(-0.300, 0.082), vec2<f32>(0.040, 0.024)));
    c = mix(c, PS_BRASS * 0.55, smoothstep(0.0011 + px, 0.0006, line1));
    let win = psBox(q, vec2<f32>(-0.296, 0.137), vec2<f32>(0.030, 0.019));
    let inner = PS_GOLD * (0.75 + 1.05 * fire) * (1.0 - 9.0 * abs(q.y - 0.130)) + vec3<f32>(1.0, 0.30, 0.06) * fire * exp(-length(q - vec2<f32>(-0.272, 0.122)) * 90.0) * 1.5;
    // The driver leans at the window.
    let man = min(length((q - vec2<f32>(-0.306, 0.138)) * vec2<f32>(1.0, 0.85)) - 0.0070, max(length(q - vec2<f32>(-0.307, 0.116)) - 0.0135, 0.0));
    let cap = psBox(q, vec2<f32>(-0.3045, 0.1445), vec2<f32>(0.0082, 0.0017));
    let pane = mix(max(inner, vec3<f32>(0.02)), vec3<f32>(0.030, 0.012, 0.010), smoothstep(px, -px, min(man, cap)));
    c = mix(c, PS_BRASS * 0.5, smoothstep(px, -px, win - 0.0028));
    c = mix(c, pane, smoothstep(px, -px, win));
    o = psOver(o, c, smoothstep(px, -px, cab));
  }
  let roof = max(psBox(q, vec2<f32>(-0.300, 0.172), vec2<f32>(0.061, 0.0045)), 0.0);
  o = psOver(o, iron * 2.0, smoothstep(0.0012 + px, 0.0, roof));
  let snowTop = 0.1765 + 0.0075 * smoothstep(0.061, 0.035, abs(q.x + 0.300)) + 0.002 * psNoise(vec2<f32>(q.x * 90.0, 2.0));
  o = psOver(o, PS_MOONLIGHT * 0.34 * (0.75 + 26.0 * (q.y - 0.176)), smoothstep(px, -px, max(max(q.y - snowTop, 0.1750 - q.y), abs(q.x + 0.300) - 0.060)));
  // Wheels, then the rods that couple them.
  o = psWheelAt(o, q, vec2<f32>(-0.044, 0.017), 0.017, -roll * 2.0, px, 8.0, 0.0);
  o = psWheelAt(o, q, vec2<f32>(-0.083, 0.017), 0.017, -roll * 2.0 + 0.3, px, 8.0, 0.0);
  o = psWheelAt(o, q, vec2<f32>(-0.137, PS_WHEEL), PS_WHEEL, -roll, px, 13.0, 1.0);
  o = psWheelAt(o, q, vec2<f32>(-0.209, PS_WHEEL), PS_WHEEL, -roll, px, 13.0, 1.0);
  o = psWheelAt(o, q, vec2<f32>(-0.281, PS_WHEEL), PS_WHEEL, -roll, px, 13.0, 1.0);
  let cyl = psBox(q, vec2<f32>(-0.064, 0.037), vec2<f32>(0.024, 0.0125));
  o = psOver(o, mix(iron * 1.8, PS_BRASS * 0.7, step(0.019, abs(q.x + 0.064))) * psTube((q.y - 0.037) / 0.0125) * 1.6, smoothstep(px, -px, cyl));
  let pin = 0.0165 * vec2<f32>(cos(roll), -sin(roll));
  let axle = vec2<f32>(-0.209, PS_WHEEL) + pin;
  let steel = vec3<f32>(0.42, 0.45, 0.52);
  let rod1 = psSeg(q, vec2<f32>(-0.137, PS_WHEEL) + pin, vec2<f32>(-0.281, PS_WHEEL) + pin) - 0.0027;
  let cross1 = vec2<f32>(-0.105 + pin.x, 0.037);
  let rod2 = min(psSeg(q, axle, cross1) - 0.0021, psSeg(q, cross1, vec2<f32>(-0.088, 0.037)) - 0.0016);
  o = psOver(o, steel * 0.8, smoothstep(px, -px, rod2));
  o = psOver(o, steel, smoothstep(px, -px, rod1));
  // Headlamp: a brass drum on its bracket, turned to where it looks.
  let hv = q - PS_HEAD;
  let hq = vec2<f32>(hv.x * cos(aim) + hv.y * sin(aim), hv.y * cos(aim) - hv.x * sin(aim));
  o = psOver(o, iron * 1.8, smoothstep(px, -px, psBox(q, PS_HEAD - vec2<f32>(0.003, 0.012), vec2<f32>(0.0035, 0.007))));
  let drum = psBox(hq, vec2<f32>(-0.002, 0.0), vec2<f32>(0.0115, 0.0105 + 0.0025 * smoothstep(-0.010, 0.009, hq.x)));
  o = psOver(o, PS_BRASS * (psTube(hq.y / 0.012) * 1.15), smoothstep(px, -px, drum));
  return o;
}

fn psTender(q: vec2<f32>, roll: f32, px: f32) -> vec4<f32> {
  var o = vec4<f32>(0.0);
  let coal = 0.112 + 0.016 * smoothstep(0.062, 0.02, abs(q.x)) + 0.006 * psNoise(vec2<f32>(q.x * 130.0, 1.0));
  let lump = psNoise(q * 260.0);
  o = psOver(o, mix(vec3<f32>(0.010, 0.010, 0.014), PS_MOONLIGHT * 0.20, smoothstep(0.62, 0.85, lump + 26.0 * (q.y - coal + 0.004))), smoothstep(px, -px, max(max(q.y - coal, 0.09 - q.y), abs(q.x) - 0.060)));
  let tank = psBox(q, vec2<f32>(0.0, 0.074), vec2<f32>(0.068, 0.038));
  var c = vec3<f32>(0.018, 0.075, 0.050) * (0.8 + 9.0 * (q.y - 0.05));
  c = mix(c, PS_BRASS * 0.55, smoothstep(0.0012 + px, 0.0006, abs(psBox(q, vec2<f32>(0.0, 0.074), vec2<f32>(0.058, 0.028)))));
  // A painted star.
  let sv = q - vec2<f32>(0.0, 0.074);
  let sa = atan2(sv.x, sv.y + 1e-6);
  c = mix(c, PS_BRASS * 0.62, smoothstep(px, -px, length(sv) - 0.0085 - 0.0095 * pow(1.0 - 2.0 * abs(fract(sa / PS_TAU * 5.0 + 0.5) - 0.5), 1.5)));
  o = psOver(o, c, smoothstep(px, -px, tank));
  o = psOver(o, vec3<f32>(0.016, 0.017, 0.022), smoothstep(px, -px, psBox(q, vec2<f32>(0.0, 0.032), vec2<f32>(0.070, 0.007))));
  for (var k = 0; k < 3; k++) {
    o = psWheelAt(o, q, vec2<f32>(-0.045 + 0.045 * f32(k), 0.018), 0.018, -roll * 1.9 + f32(k), px, 8.0, 0.0);
  }
  return o;
}

// One carriage. rgb and cover; window light is part of rgb.
fn psCarriage(q: vec2<f32>, id: f32, roll: f32, px: f32, t: f32, warm: f32) -> vec4<f32> {
  var o = vec4<f32>(0.0);
  o = psOver(o, vec3<f32>(0.014, 0.015, 0.020), smoothstep(px, -px, psBox(q, vec2<f32>(0.0, 0.030), vec2<f32>(0.188, 0.0065))));
  o = psOver(o, vec3<f32>(0.020, 0.018, 0.022), smoothstep(px, -px, psBox(q, vec2<f32>(0.0, 0.020), vec2<f32>(0.050, 0.008))));
  let bx = abs(q.x) - 0.128;
  o = psWheelAt(o, vec2<f32>(bx, q.y), vec2<f32>(-0.024, 0.0165), 0.0165, -roll * 2.06 * sign(q.x), px, 8.0, 0.0);
  o = psWheelAt(o, vec2<f32>(bx, q.y), vec2<f32>(0.024, 0.0165), 0.0165, -roll * 2.06 * sign(q.x), px, 8.0, 0.0);
  let body = psBox(q, vec2<f32>(0.0, 0.084), vec2<f32>(0.195, 0.049));
  if (body < 2.0 * px) {
    let odd = psWrap(id, 2.0) > 0.5;
    let paint = select(vec3<f32>(0.24, 0.015, 0.022), vec3<f32>(0.016, 0.070, 0.046), odd);
    var c = paint * (0.75 + 6.0 * (q.y - 0.05)) * (0.92 + 0.08 * sin(q.x * 900.0));
    c = mix(c, vec3<f32>(0.34, 0.25, 0.14) * 0.8, step(0.1225, q.y));
    let trim = min(abs(q.y - 0.0705), min(abs(q.y - 0.1225), abs(q.y - 0.0400)));
    c = mix(c, PS_BRASS * 0.62, smoothstep(0.0011 + px, 0.0005, trim));
    // Seven windows: arched, curtained, with the shapes of people behind some.
    let wx = q.x / 0.0520;
    let wi = clamp(round(wx), -3.0, 3.0);
    let w = vec2<f32>(q.x - wi * 0.0520, q.y - 0.0965);
    let arch = max(abs(w.x) - 0.0175, max(-0.0195 - w.y, w.y - 0.0135 - 0.0055 * sqrt(max(1.0 - w.x * w.x / 0.00031, 0.0))));
    let wh = psHash(vec2<f32>(wi, id + 5.0));
    let sway = 0.0008 * sin(t * 1.9 + wi + id);
    var glass = PS_GOLD * (1.05 + 0.35 * wh) * (0.72 + 0.55 * smoothstep(-0.02, 0.018, w.y)) * warm;
    // A lamp on every table.
    let lampD = length((w - vec2<f32>(0.0085, -0.004 + sway)) * vec2<f32>(1.0, 0.8));
    glass += vec3<f32>(1.0, 0.80, 0.48) * (exp(-lampD * lampD * 60000.0) * 1.6 + 0.35 * exp(-lampD * 150.0)) * warm;
    if (wh > 0.42) {
      let hx = -0.0055 + 0.004 * wh + sway * 1.5;
      let head = length((w - vec2<f32>(hx, -0.0035)) * vec2<f32>(1.0, 0.85)) - 0.0048;
      let hat = select(1.0, psBox(w, vec2<f32>(hx, 0.0020), vec2<f32>(0.0056, 0.0024)), wh > 0.78);
      let torso = length((w - vec2<f32>(hx - 0.0008, -0.0215)) * vec2<f32>(1.0, 0.75)) - 0.0100;
      glass = mix(glass, vec3<f32>(0.11, 0.035, 0.012) * warm, smoothstep(px, -px, min(min(head, hat), torso)) * 0.88);
    }
    let drape = 0.0175 - 0.0062 * smoothstep(-0.018, 0.016, w.y) - 0.0012 * sin(w.y * 600.0);
    glass = mix(glass, vec3<f32>(0.50, 0.055, 0.035) * (0.55 + 0.45 * sin(w.x * 2600.0)) * warm, smoothstep(px, -px, drape - abs(w.x)));
    c = mix(c, PS_BRASS * 0.45, smoothstep(px, -px, arch - 0.0028));
    c = mix(c, glass, smoothstep(px, -px, arch));
    // Doors at the ends.
    let door = psBox(vec2<f32>(abs(q.x), q.y), vec2<f32>(0.1835, 0.082), vec2<f32>(0.0075, 0.036));
    c = mix(c, paint * 0.55, smoothstep(px, -px, door));
    o = psOver(o, c, smoothstep(px, -px, body));
  }
  // Roof, snow, and the garland looped under the eaves.
  let ry = (q.y - 0.133) / 0.0165;
  let roof = max(abs(q.x) - 0.200, max(-ry, ry - sqrt(max(1.0 - pow(abs(q.x) / 0.204, 6.0), 0.0))) * 0.0165);
  o = psOver(o, vec3<f32>(0.045, 0.047, 0.060) * (0.6 + 0.9 * ry), smoothstep(px, -px, roof));
  let drift = 0.0040 + 0.0040 * psNoise(vec2<f32>(q.x * 40.0 + id * 9.0, 3.0)) - 0.03 * max(abs(q.x) - 0.186, 0.0);
  let sn = max(max(ry - 1.0 - drift / 0.0165, 0.62 - ry + 0.22 * psNoise(vec2<f32>(q.x * 120.0, id))) * 0.0165, abs(q.x) - 0.199);
  o = psOver(o, PS_MOONLIGHT * 0.36 * (0.55 + 0.45 * ry), smoothstep(px, -px, sn));
  let loop1 = fract(q.x / 0.052 + 0.5) - 0.5;
  let sag = 0.1285 - 0.0075 * (1.0 - 4.0 * loop1 * loop1);
  let g = psNoise(q * 640.0);
  o = psOver(o, mix(vec3<f32>(0.006, 0.040, 0.018), vec3<f32>(0.045, 0.15, 0.07), g), smoothstep(0.0040, 0.0018, abs(q.y - sag) + 0.0016 * g) * step(abs(q.x), 0.195));
  let lk = q.x / 0.0130;
  let li = floor(lk);
  let lx = (fract(lk) - 0.5) * 0.0130;
  let loopL = fract((li + 0.5) * 0.25 + 0.5) - 0.5;
  let ld = length(vec2<f32>(lx, q.y - 0.1275 + 0.0075 * (1.0 - 4.0 * loopL * loopL)));
  let pick = psWrap(li, 4.0);
  var lc = vec3<f32>(1.0, 0.66, 0.26);
  if (pick > 0.5 && pick < 1.5) { lc = vec3<f32>(1.0, 0.12, 0.08); }
  if (pick > 1.5 && pick < 2.5) { lc = vec3<f32>(0.22, 0.85, 0.40); }
  if (pick > 2.5) { lc = vec3<f32>(0.32, 0.55, 1.0); }
  let on = step(abs(q.x), 0.194) * (0.70 + 0.30 * sin(t * 1.4 + li * 1.7));
  o = vec4<f32>(o.rgb + lc * on * (smoothstep(0.0026, 0.0009, ld) * 1.5 + 0.16 * exp(-ld * 230.0)) * max(o.a, 0.3), max(o.a, on * smoothstep(0.0026, 0.0009, ld)));
  return o;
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
  let zoom = clamp(0.62 / (0.5 * aspect), 1.0, 1.9);
  let toP = vec2<f32>(aspect, 1.0) * zoom;
  let px = zoom / dimsF.y;
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let p = (suv - 0.5) * toP;
  let t = u.config.x;

  let speedP = clamp(u.zoom_params.x, 0.0, 1.0);
  let lampP = clamp(u.zoom_params.y, 0.0, 1.0);
  let steamP = clamp(u.zoom_params.z, 0.0, 1.0);
  let snowP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let raw = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * toP;

  // ── State.
  let s0 = psState(0);
  let live = abs(s0.y - PS_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(psState(1), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let want = vec4<f32>(bands, select(0.0, 1.0, down));
  let env = s1 + (want - s1) * (vec4<f32>(1.0) - exp(-dt * select(vec4<f32>(3.0, 2.4, 6.0, 5.0), vec4<f32>(12.0, 8.0, 24.0, 7.0), want > s1)));
  let ptr = select(raw, mix(clamp(s0.zw, vec2<f32>(-4.0), vec2<f32>(4.0)), raw, 1.0 - exp(-dt * 7.0)), live);
  let s2 = select(vec4<f32>(37.0, 0.25, 11.0, 0.5), psState(2), live);
  let s3 = select(vec4<f32>(0.0), clamp(psState(3), vec4<f32>(-1.6, 0.0, 0.0, 0.0), vec4<f32>(1.6, 1.0, 1.0, 1.0)), live);
  let s4 = select(vec4<f32>(0.0), clamp(psState(4), vec4<f32>(0.0), vec4<f32>(PS_TURNS)), live);
  // Bass leans on the regulator and on the wind. Both are summed, so nothing jumps.
  let speed = mix(0.10, 0.80, speedP) * (1.0 + 0.22 * env.x);
  let way = psWrap(s2.x + s2.y + speed * dt, PS_ROUTE);
  let gust = clamp(s3.y + (clamp(0.12 + 0.10 * sin(t * 0.37) + 0.72 * env.x, 0.0, 1.0) - s3.y) * (1.0 - exp(-dt * 2.6)), 0.0, 1.0);
  let blow = 0.30 + speed * 0.75 + 0.95 * gust;
  let drift = psWrap(s2.z + s2.w + blow * dt, PS_DRIFT);
  // Wheels and rail joints count for themselves: the route's length divides neither.
  let turns = psWrap(s4.x + s4.y + speed * dt / (PS_TAU * PS_WHEEL), PS_TURNS);
  let roll = turns * PS_TAU;
  let chuff = pow(0.5 + 0.5 * cos(roll * 0.5), 3.0);
  // Two axles over each rail joint: clack-clack, and the lamp shakes with it.
  let joint = fract(s4.z + speed * dt / 0.62);
  let clack = exp(-joint * 9.0) + 0.7 * exp(-max(joint - 0.22, 0.0) * 9.0) * step(0.22, joint);
  // A bass hit stands out from the slow level; it knocks sparks loose, but not at once
  // again. A steady drone settles and throws none.
  let slowBass = s4.w + (bands.x - s4.w) * (1.0 - exp(-dt * 2.4));
  let knock = clamp((bands.x - s4.w) * 1.7 - 0.14, 0.0, 1.0);
  let beatDim = clamp(1.0 - clack * (0.05 + 0.40 * min(env.x, 1.0)), 0.35, 1.0);

  // ── The train stands still in the frame; the valley runs past it.
  let nose = min(0.250, 0.5 * toP.x - 0.24);
  let jolt = 0.0007 * sin(roll) + 0.0011 * clack * (0.4 + env.x);
  let lx = nose - 0.17;
  let origin = vec2<f32>(nose, psRail(lx) + jolt);
  let tiltL = -0.07 * lx;
  let lq = vec2<f32>(p.x - origin.x, p.y - origin.y - tiltL * (p.x - lx));
  let headAt = origin + PS_HEAD + vec2<f32>(0.0, tiltL * (PS_HEAD.x + 0.17));
  let stackAt = origin + PS_STACK;
  let whistleAt = origin + PS_WHISTLE;

  // Lamp: it swivels to the pointer, but never looks back into the cab.
  let toPtr = ptr - headAt;
  let goal = clamp(atan2(toPtr.y, max(toPtr.x, 0.30 + 0.5 * max(-toPtr.x, 0.0))), -1.15, 1.15);
  let aim = select(goal, s3.x + (goal - s3.x) * (1.0 - exp(-dt * 6.0)), live);

  // ── Clicks: how hard the whistle blows and where its jet has got to.
  let n = min(u32(u.config.y), 50u);
  var toot = 0.0;
  var jet = vec4<f32>(0.0);             // density, heat, whistle, none
  var call = 0.0;
  var shove = vec2<f32>(0.0);           // what the pressure front does to the air here
  var shell = 0.0;                      // vapour condensing behind it
  for (var c = 0u; c < min(n, PS_CLICKS); c++) {
    let ri = n - 1u - c;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.0) { continue; }
    let at = (genRippleUv(ri) - 0.5) * toP;
    let blast = smoothstep(0.0, 0.06, age) * smoothstep(1.35, 0.75, age);
    toot = max(toot, blast);
    // An arc from the whistle, up and over to the click.
    let run = clamp(age / 0.85, 0.0, 1.0);
    let s = 1.0 - (1.0 - run) * (1.0 - run);
    let mid = 0.5 * (whistleAt + at) + vec2<f32>(0.0, 0.10 + 0.25 * abs(at.x - whistleAt.x));
    for (var k = 0; k < 5; k++) {
      let f = s * (f32(k) + 0.6) / 5.0;
      let a = mix(mix(whistleAt, mid, f), mix(mid, at, f), f);
      let r = 0.0085 + 0.034 * f + 0.010 * psNoise(vec2<f32>(t * 9.0, f32(k) * 3.0));
      let v = p - a - 0.6 * r * (vec2<f32>(psNoise(p * 34.0 + t * 2.0), psNoise(p * 34.0 + 9.0 - t * 2.0)) - 0.5);
      let g = exp(-dot(v, v) / (r * r));
      jet += vec4<f32>(g * mix(2.6, 1.9, f), g, g, 0.0) * blast;
    }
    // The note itself, thin rings through the snow.
    let d = distance(p, whistleAt);
    let ring = d - age * 0.85;
    // The blast itself runs ahead of the note and is spent sooner.
    let burst = d - age * 1.15;
    let force = exp(-age * 1.7) * smoothstep(0.0, 0.05, age) * (1.0 + 0.5 * min(env.y, 1.0));
    shove += (p - whistleAt) / max(d, 1e-3) * exp(-burst * burst / 0.0080) * force;
    let hollow = (burst + 0.055) / 0.036;
    shell += exp(-hollow * hollow) * force * exp(-age * 3.2);
    call += (exp(-ring * ring / 0.00016) + 0.6 * exp(-(ring + 0.045) * (ring + 0.045) / 0.00016)) * exp(-age * 1.7) * 0.5;
    let hit = distance(p, at);
    call += exp(-(hit - age * 0.30) * (hit - age * 0.30) / 0.00012) * exp(-age * 3.2) * 0.45;
  }

  if (coord.y == 0) {
    var st = vec4<f32>(0.0);
    if (coord.x == 0) {
      st = vec4<f32>(fract(t), PS_MAGIC, ptr);
    } else if (coord.x == 1) {
      st = env;
    } else if (coord.x == 2) {
      st = vec4<f32>(floor(way), fract(way), floor(drift), fract(drift));
    } else if (coord.x == 3) {
      st = vec4<f32>(aim, gust, max(toot, s3.z * exp(-dt * 1.5)), 0.0);
    } else if (coord.x == 4) {
      st = vec4<f32>(floor(turns), fract(turns), joint, slowBass);
    } else if (coord.x < 5 + PS_BURSTS && live) {
      let mine = coord.x - 5;
      let first = clamp(psState(5), vec4<f32>(0.0), vec4<f32>(8.0, 1.0, 64.0, 4.0));
      let fresh = dt > 0.0 && knock > 0.0 && (first.y <= 0.0 || first.x > 0.42);
      st = clamp(psState(select(coord.x, max(coord.x - 1, 5), fresh)), vec4<f32>(0.0), vec4<f32>(8.0, 1.0, 64.0, 4.0));
      st.x = min(st.x + dt, 8.0);
      if (fresh && mine == 0) {
        st = vec4<f32>(0.0, clamp(0.25 + knock, 0.0, 1.0), floor(fract(t * 0.618) * 64.0), blow);
      }
    }
    textureStore(dataTextureA, coord, st);
  }

  // ── Steam: carried by curl noise, lifted by its heat, swept back by the wind.
  let here = select(vec4<f32>(0.0), psField(coord, dimsI), live);
  var steam = clamp(here, vec4<f32>(0.0), vec4<f32>(4.0));    // held while time stands still
  if (live && dt > 0.0) {
    let hot = clamp(here.g, 0.0, 1.0);
    let e = 0.012;
    var curl = vec2<f32>(0.0);
    for (var o = 0; o < 2; o++) {
      let f = select(17.0, 6.5, o == 0);
      let q = p + vec2<f32>(t * (0.20 + 0.10 * f32(o)), -t * 0.06 - 5.0 * f32(o));
      let a0 = psNoise(q * f);
      let ax = psNoise((q + vec2<f32>(e, 0.0)) * f);
      let ay = psNoise((q + vec2<f32>(0.0, e)) * f);
      curl += vec2<f32>(ay - a0, a0 - ax) / (e * f) * select(0.15, 0.24, o == 0);
    }
    var wind = vec2<f32>(-(0.10 + speed * 0.62 + 0.28 * gust) * (1.0 - 0.72 * hot * hot), 0.034 + 0.42 * hot);
    wind += curl * (0.75 + 0.8 * gust + 0.5 * env.y);
    wind += shove * 0.75;
    // The train's own body sheds the air over its roof.
    let above = p.y - psRail(p.x);
    wind.y += 0.10 * smoothstep(0.21, 0.13, above) * step(0.0, above) * step(p.x, nose);
    let back = ((p - wind * dt) / toP + 0.5) * dimsF;
    steam = psSteam(back, dimsI);
    // Steam spreads as it cools.
    let sp1 = max(i32(round(dimsF.y / 260.0)), 1);
    let round4 = (psField(coord + vec2<i32>(sp1, 0), dimsI) + psField(coord - vec2<i32>(sp1, 0), dimsI) + psField(coord + vec2<i32>(0, sp1), dimsI) + psField(coord - vec2<i32>(0, sp1), dimsI)) * 0.25;
    steam = mix(steam, clamp(round4, vec4<f32>(0.0), vec4<f32>(4.0)), (1.0 - exp(-dt * 7.0)) * (1.0 - 0.6 * hot));
    let thin = mix(0.95, 0.30, steamP);
    steam = vec4<f32>(max(steam.r * exp(-dt * thin) - 0.012 * dt, 0.0), steam.g * exp(-dt * 1.5), steam.b * exp(-dt * 0.55), here.a);
    // Chimney: one soft beat for every half turn of the drivers. Cylinder cocks below.
    let sv = p - stackAt - vec2<f32>(0.0, 0.006);
    let puff = exp(-dot(sv, sv) / 0.00034) * (0.12 + 1.25 * chuff) * mix(0.0, 74.0, steamP) * (0.55 + 0.75 * speedP + 0.5 * env.x);
    let cv = p - origin - vec2<f32>(-0.052 + 0.02 * sin(t * 3.0), 0.016);
    let cock = exp(-dot(cv, cv) / 0.00016) * (0.25 + chuff) * mix(0.0, 13.0, steamP);
    steam.r = min(steam.r + (puff + cock) * dt + jet.r * dt * 3.4, 2.6);
    steam.g = clamp(max(steam.g, min(puff * 0.03 + cock * 0.03, 0.9) + min(jet.g, 1.0) * 0.8), 0.0, 1.0);
    steam.b = clamp(max(steam.b, min(jet.b, 1.0)), 0.0, 1.0);
  }

  // ── The beam, and what the steam leaves of it.
  let dir = vec2<f32>(cos(aim), sin(aim));
  let hv = p - headAt;
  let along = dot(hv, dir);
  let off = dot(hv, vec2<f32>(-dir.y, dir.x));
  let wide = 0.0100 + max(along, 0.0) * mix(0.200, 0.125, env.w);
  // A hard-edged cone with a hot axis, and a little spill round it.
  let k = off / wide;
  let core = 0.62 * smoothstep(1.10, 0.72, abs(k)) + 0.55 * exp(-k * k * 7.0) + 0.16 * exp(-k * k * 0.7);
  let power = mix(0.0, 1.75, lampP) * beatDim * (1.0 + 0.9 * env.w);
  var beam = core * smoothstep(-0.004, 0.016, along) / (1.0 + 0.55 * max(along, 0.0) + 0.9 * along * along);
  // A smaller lamp on the buffer beam keeps the track lit whatever the pointer does.
  let lowAt = origin + vec2<f32>(0.004, 0.040);
  let lv = p - lowAt;
  let ldir = vec2<f32>(0.992, -0.126);
  let la = dot(lv, ldir);
  let lo = dot(lv, vec2<f32>(-ldir.y, ldir.x));
  let lw = 0.006 + max(la, 0.0) * 0.12;
  beam += 0.40 * exp(-lo * lo / (lw * lw)) * smoothstep(0.0, 0.012, la) / (1.0 + 2.5 * max(la, 0.0));
  var clearA = 1.0;
  if (beam * power > 0.004 && live) {
    let jit = fract(52.9829189 * fract(dot(vec2<f32>(coord) + 5.588 * floor(fract(t * 61.803) * 64.0), vec2<f32>(0.06711056, 0.00583715))));
    var sum = 0.0;
    for (var i = 0; i < 9; i++) {
      let q = headAt + hv * ((f32(i) + jit) / 9.0);
      sum += min(psField(vec2<i32>((q / toP + 0.5) * dimsF), dimsI).r, 4.0);
    }
    clearA = exp(-sum / 9.0 * min(length(hv), 0.5) * 9.0);
  }
  let through = clamp(select(clearA, mix(here.a, clearA, 1.0 - exp(-dt * 11.0)), live && here.a > 0.0), 0.0, 1.0);
  let light = beam * power * through;

  // ── Picture. Sky, moon, peaks.
  let lean = ptr * 0.02;
  let sp = p + lean * 0.2;
  let mv = sp - vec2<f32>(max(PS_MOON.x, 0.10 - 0.5 * toP.x), PS_MOON.y);
  let md = length(mv);
  var col = mix(vec3<f32>(0.022, 0.044, 0.110), vec3<f32>(0.0025, 0.006, 0.026), smoothstep(-0.12, 0.42, p.y));
  col += vec3<f32>(0.070, 0.105, 0.19) * exp(-md * 4.4) + vec3<f32>(0.20, 0.24, 0.32) * exp(-md * 22.0);
  let sg = sp * 40.0;
  let si = floor(sg);
  let sh = psHash(si + 3.0);
  let sd = length(fract(sg) - 0.25 - 0.5 * vec2<f32>(sh, psHash(si + 11.0)));
  col += vec3<f32>(0.80, 0.88, 1.0) * step(0.76, sh) * smoothstep(0.070, 0.0, sd) * (0.40 + 0.30 * sin(t * (0.7 + 2.0 * sh) + sh * 70.0));
  // A curtain of green low over the peaks, barely there; mids lift it.
  let ax = sp.x * 2.2 + 0.5 * sin(sp.x * 3.0 + t * 0.09);
  let fold = psNoise(vec2<f32>(ax * 3.0 + t * 0.05, 2.0)) * 0.6 + psNoise(vec2<f32>(ax * 9.0 - t * 0.08, 5.0)) * 0.4;
  let ay = sp.y - 0.17 - 0.08 * sin(ax * 1.3 + t * 0.07);
  col += mix(vec3<f32>(0.03, 0.24, 0.15), vec3<f32>(0.13, 0.07, 0.24), smoothstep(0.0, 0.22, ay)) * fold * fold * smoothstep(-0.02, 0.05, ay) * exp(-max(ay, 0.0) * 9.0) * (0.42 + 0.9 * env.y);
  let mr = 0.036;
  let seas = psNoise(mv * 70.0 + 3.0);
  col = mix(col, vec3<f32>(1.0, 0.97, 0.88) * (1.45 - 0.7 * smoothstep(0.4, 0.8, seas)), smoothstep(mr + px, mr - px, md));

  let far = psPeaks(p.x * 1.35 + way * 0.03125 + lean.x, p.y, 32.0, 0.50, -0.10, 1.0);
  let fm = smoothstep(px, -px, p.y - far.top);
  let fall = clamp((far.top - p.y) * 2.6, 0.0, 1.0);
  col = mix(col, mix(vec3<f32>(0.022, 0.038, 0.088), vec3<f32>(0.125, 0.175, 0.30), far.lit * (1.0 - 0.75 * fall)) + vec3<f32>(0.012, 0.020, 0.046) * fall, fm);
  let nearP = psPeaks(p.x * 1.9 + way * 0.0625 + lean.x * 2.0, p.y, 64.0, 0.34, -0.19, 20.0);
  let nm = smoothstep(px, -px, p.y - nearP.top);
  let fall2 = clamp((nearP.top - p.y) * 3.4, 0.0, 1.0);
  col = mix(col, mix(vec3<f32>(0.011, 0.021, 0.054), vec3<f32>(0.085, 0.125, 0.23), nearP.lit * (1.0 - 0.70 * fall2)) + vec3<f32>(0.018, 0.030, 0.062) * fall2, nm);

  // Valley: three banks of firs, a hamlet, mist between them.
  var z = 0.08 + 0.08 * fm + 0.08 * nm;
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let cell = 0.040 + 0.030 * fk;
    let rate = array<f32, 3>(4.0, 5.0, 6.0)[k];          // whole cells per unit of way
    let x = p.x / cell + way * rate + fk * 13.0 + lean.x * 30.0;
    let nn = PS_ROUTE * rate;
    let hill = psNoiseN(vec2<f32>(x * 0.0625, 7.0 + fk), nn * 0.0625);
    let ground = -0.235 - 0.085 * fk + (0.12 - 0.02 * fk) * (hill - 0.5);
    let lit = 1.0 - 0.18 * fk;
    let bank = psFirs(p, x, nn, cell, ground, 0.062 + 0.034 * fk, vec3<f32>(0.010, 0.022, 0.040) * lit, vec3<f32>(0.085, 0.125, 0.225) * lit, px);
    var c = bank.rgb;
    // The lamp reaches the nearer banks.
    c += c * PS_LAMP * light * (1.0 + 2.2 * fk) * 2.6;
    // Window light: each pane of the carriages lands on the drifts as a slanted pool that
    // rides with the train. The snow runs through it, and only faces turned up to the
    // window take the light.
    let down1 = ground - p.y;
    let wd = nose - 0.512 - (p.x + 0.42 * down1);
    if (k > 0 && wd > -0.02 && down1 > -0.004) {
      let car = wd / 0.414;
      let along1 = (fract(car) - 0.5) * 0.414;
      let wx = along1 - clamp(round(along1 / 0.052), -3.0, 3.0) * 0.052;
      let soft = 0.005 + 0.10 * max(down1, 0.0);
      let paneX = smoothstep(0.0175 + soft, 0.0175 - soft, abs(wx));
      let paneY = smoothstep(-0.004, 0.010, down1) * exp(-max(down1, 0.0) * 15.0);
      let r0 = psNoiseN(vec2<f32>(x * 2.0, down1 * 70.0 + 3.0), nn * 2.0) + 0.5 * psNoiseN(vec2<f32>(x * 6.0, down1 * 160.0), nn * 6.0);
      let r1 = psNoiseN(vec2<f32>(x * 2.0 + 0.22, down1 * 70.0 + 3.0), nn * 2.0) + 0.5 * psNoiseN(vec2<f32>(x * 6.0 + 0.5, down1 * 160.0), nn * 6.0);
      let graze = clamp(0.45 + 2.0 * (r0 - r1), 0.05, 1.5);
      c += c * PS_GOLD * paneX * paneY * graze * smoothstep(-0.02, 0.02, wd) * (6.5 + 2.0 * env.y);
    }
    if (k == 1) {
      // Lit cottages far below.
      let hx = x * 0.125;
      let hid = psWrap(floor(hx), nn * 0.125);
      let hh = psHash(vec2<f32>(hid, 31.0));
      let hq = vec2<f32>((fract(hx) - 0.5) * 8.0 * cell, p.y - ground - 0.004);
      if (hh > 0.45) {
        let house = max(abs(hq.x) - 0.017, max(-hq.y - 0.01, hq.y - 0.013));
        let gable = max(hq.y - 0.030 + abs(hq.x) * 0.78, 0.011 - hq.y);
        c = mix(c, vec3<f32>(0.030, 0.026, 0.034), smoothstep(px, -px, house));
        c = mix(c, vec3<f32>(0.14, 0.19, 0.31), smoothstep(px, -px, gable));
        let pane = max(abs(abs(hq.x) - 0.0075) - 0.0028, abs(hq.y - 0.0035) - 0.0032);
        c += PS_GOLD * (smoothstep(px, -px, pane) * 1.3 + 0.10 * exp(-length(hq) * 55.0));
        col = mix(col, c, max(smoothstep(px, -px, min(house, gable)) , bank.a));
      } else {
        col = mix(col, c, bank.a);
      }
    } else {
      col = mix(col, c, bank.a);
    }
    z = mix(z, 0.22 + 0.08 * fk, bank.a);
    // Mist pools between the banks.
    let mist = exp(-pow((p.y - ground + 0.015) * 13.0, 2.0)) * (0.35 + 0.65 * psNoiseN(vec2<f32>(x * 0.25 - t * 0.1, p.y * 16.0 + fk), nn * 0.25));
    col = mix(col, vec3<f32>(0.075, 0.110, 0.195) + PS_LAMP * light * 0.5, mist * 0.42);
  }

  // ── Trestle: two rows of raking timber bents under the deck.
  let rail = psRail(p.x);
  let depthY = rail - p.y;
  var solid = 0.0;
  let winX = (p.x - nose + 0.72) / 0.052;
  let carLight = smoothstep(nose - 0.50, nose - 0.56, p.x);
  var embers = vec4<f32>(0.0);
  if (live && depthY > -0.03 && depthY < 0.62) {
    for (var i = 0; i < PS_BURSTS; i++) {
      embers += psEmbers(p, nose, clamp(psState(5 + i), vec4<f32>(0.0), vec4<f32>(8.0, 1.0, 64.0, 4.0)), px);
    }
  }
  var frontM = 0.0;
  for (var k = 0; k < 2; k++) {
    let back = k == 0;
    let bx = (p.x + select(0.0, 0.034, back)) / 0.16 + way * 6.25;
    let bi = psWrap(floor(bx), PS_ROUTE * 6.25);
    let q = vec2<f32>((fract(bx) - 0.5) * 0.16, depthY);
    if (q.y < 0.010) { continue; }
    let span = abs(q.x);
    // Legs splay as they go down; braces cross at every storey.
    let leg = abs(span - 0.017 - q.y * 0.060) - 0.0046;
    let storey = fract((q.y - 0.012) / 0.105);
    let w = 0.017 + q.y * 0.060;
    let sill = max(abs(storey - 0.5) * -0.105 + 0.0485, span - w - 0.006);
    let cx = (storey - 0.5) * 2.0 * w;
    let brace = max(min(abs(q.x - cx), abs(q.x + cx)) * 0.86 - 0.0022, span - w);
    // Long girts tie bent to bent.
    let girt = abs(storey - 0.03) * 0.105 - 0.0028;
    let d = min(min(leg, sill), min(brace, girt));
    let m = smoothstep(px, -px, d);
    if (m > 0.0) {
      let grain = 0.6 + 0.7 * psNoise(vec2<f32>(q.x * 420.0 + bi, q.y * 26.0));
      var c = vec3<f32>(0.040, 0.029, 0.024) * grain * select(1.0, 0.48, back);
      c += PS_MOONLIGHT * 0.045 * smoothstep(-0.0010, -0.0036, leg) * step(q.x, 0.0) * select(1.0, 0.4, back);
      let snowy = smoothstep(px, -px, min(sill, girt)) * step(0.5, fract(storey + 0.5) + 0.46) * smoothstep(0.35, 0.6, psNoiseN(vec2<f32>(p.x * 50.0 + way * 50.0, bi), PS_ROUTE * 50.0));
      c = mix(c, vec3<f32>(0.13, 0.18, 0.30) * select(1.0, 0.5, back), snowy * 0.75);
      // Lamp light and window light run down the timbers.
      c += vec3<f32>(0.32, 0.21, 0.13) * PS_LAMP * light * 1.8;
      c += vec3<f32>(0.30, 0.16, 0.06) * carLight * exp(-q.y * 13.0) * (0.35 + 0.35 * cos(winX * PS_TAU)) * 0.55;
      // Sparks on their way down show the grain of the nearest timbers.
      c += vec3<f32>(0.95, 0.34, 0.07) * grain * min(embers.w, 1.0) * select(1.3, 0.6, back);
      if (!back) { frontM = m; }
      col = mix(col, c, m * select(1.0, 0.85, back));
      solid = max(solid, m);
      z = mix(z, select(0.62, 0.52, back), m);
    }
  }
  // Deck: ties, stringer, snow, the bright line of the rail.
  let deck = smoothstep(px, -px, max(depthY - 0.021, 0.002 - depthY));
  if (deck > 0.0) {
    let tie = abs(fract(p.x / 0.0200 + way * 50.0) - 0.5) * 2.0;
    var c = mix(vec3<f32>(0.018, 0.014, 0.014), vec3<f32>(0.070, 0.050, 0.040), smoothstep(0.35, 0.45, tie) * step(depthY, 0.0085));
    c = mix(c, vec3<f32>(0.055, 0.040, 0.033) * (0.7 + 0.5 * psNoiseN(vec2<f32>(p.x * 14.0 + way * 14.0, depthY * 900.0), PS_ROUTE * 14.0)), step(0.0085, depthY));
    let cake = smoothstep(0.0095, 0.0055, depthY + 0.0045 * psNoiseN(vec2<f32>(p.x * 62.0 + way * 62.0, 3.0), PS_ROUTE * 62.0));
    c = mix(c, vec3<f32>(0.17, 0.23, 0.38), cake * 0.85);
    c += c * (PS_LAMP * light * 5.0 + PS_GOLD * carLight * (0.9 + 0.8 * cos(winX * PS_TAU)));
    col = mix(col, c, deck);
    solid = max(solid, deck);
    z = mix(z, 0.64, deck);
  }
  let railM = smoothstep(px, -px, abs(depthY) - 0.0017);
  col = mix(col, vec3<f32>(0.16, 0.19, 0.27) + PS_LAMP * light * 1.6 + PS_GOLD * carLight * 0.16, railM);
  solid = max(solid, railM);

  col += embers.rgb * (1.0 - 0.88 * max(frontM, deck));

  // ── Train.
  let du = p.x - nose;
  let fire = clamp(0.45 + 0.35 * chuff + 0.45 * env.x, 0.0, 1.5);
  let warm = 0.92 + 0.16 * env.y + 0.05 * sin(t * 2.3) * sin(t * 1.1);
  var train = vec4<f32>(0.0);
  if (p.y > rail - 0.03 && p.y < rail + 0.26) {
    if (du > -0.366) {
      train = psLoco(lq, roll, px, fire, aim, t);
    } else if (du > -0.512) {
      let cx = nose - 0.437;
      train = psTender(vec2<f32>(p.x - cx, p.y - psRail(cx) - jolt * 0.6 + 0.07 * cx * (p.x - cx)), roll, px);
    } else {
      let ci = floor((-du - 0.512) / 0.414);
      let cx = nose - 0.512 - 0.414 * (ci + 0.5);
      let bob = 0.0006 * sin(roll * 0.5 + ci * 1.9);
      let cq = vec2<f32>(p.x - cx, p.y - psRail(cx) - bob + 0.07 * cx * (p.x - cx));
      train = psCarriage(cq, ci, roll, px, t, warm);
      // Gangway between carriages.
      let gang = max(abs(cq.x) - 0.215, max(0.04 - cq.y, cq.y - 0.122));
      if (train.a < 0.5) { train = psOver(train, vec3<f32>(0.018, 0.016, 0.020), smoothstep(px, -px, gang)); }
    }
  }
  if (train.a > 0.0) {
    col = mix(col, train.rgb, train.a);
    solid = max(solid, train.a);
    z = mix(z, 0.74, train.a);
  }
  // Window glow in the cold air, and the fire under the cab.
  let gy = p.y - rail - 0.095;
  col += PS_GOLD * carLight * exp(-gy * gy * 190.0) * 0.045 * warm;
  col += PS_GOLD * carLight * exp(-max(depthY, 0.0) * 22.0) * step(0.0, depthY) * 0.030;
  let fv = p - origin - vec2<f32>(-0.262, 0.012);
  col += vec3<f32>(1.0, 0.30, 0.06) * exp(-dot(fv, fv) * 900.0) * fire * 0.30;

  // ── Steam over the train.
  let sd1 = steam.r;
  if (sd1 > 0.002) {
    let st = max(i32(round(dimsF.y / 240.0)), 1);
    let gx = psField(coord + vec2<i32>(st, 0), dimsI).r - psField(coord - vec2<i32>(st, 0), dimsI).r;
    let gyy = psField(coord + vec2<i32>(0, st), dimsI).r - psField(coord - vec2<i32>(0, st), dimsI).r;
    let wq = p + vec2<f32>(t * (0.12 + 0.3), -t * 0.05);
    let billow = 0.55 * psNoise(wq * 17.0) + 0.30 * psNoise(wq * 41.0 + 3.0) + 0.15 * psNoise(wq * 90.0);
    let dens = sd1 * (0.35 + 1.35 * billow * billow + 0.35 * billow);
    let cover = 1.0 - exp(-dens * 2.3);
    // Moon on the upper left of each billow, lantern colours from below.
    let face = clamp(0.5 + dot(vec2<f32>(gx, gyy), vec2<f32>(0.55, -0.83)) * 0.9 / (0.25 + sd1), 0.0, 1.0);
    var c = mix(vec3<f32>(0.105, 0.135, 0.225), vec3<f32>(0.62, 0.70, 0.88), face) * (0.62 + 0.75 * billow);
    let fs = p - stackAt;
    c += vec3<f32>(1.0, 0.42, 0.13) * fire * exp(-dot(fs, fs) * 260.0) * 1.0;
    c += PS_GOLD * carLight * exp(-abs(gy) * 11.0) * 0.16;
    c += vec3<f32>(1.0, 0.90, 0.74) * steam.b * (0.34 + 0.45 * face);
    c += PS_LAMP * light * 2.4;
    col = mix(col, c, cover);
    solid = max(solid, cover * 0.85);
    z = mix(z, 0.80, cover * 0.7);
  }

  // ── The beam in the air, with snow dust streaming through it.
  let air = psNoise(vec2<f32>(p.x * 9.0 + drift * 6.0, p.y * 16.0 + t * 0.4)) * 0.6 + psNoise(vec2<f32>(p.x * 26.0 + drift * 15.0, p.y * 40.0 + t * 0.9)) * 0.4;
  col += PS_LAMP * light * (0.20 + 0.42 * air + 0.26 * gust * air) * (1.0 - 0.35 * train.a);
  let hd = length(hv);
  if (light > 0.003) {
    // Diamond dust: a crystal glints when its face lines up with the lamp and with you.
    for (var i = 0; i < 2; i++) {
      let sc = 62.0 + 34.0 * f32(i);
      let cx = 17.0 + 8.0 * f32(i);          // whole cells per unit of drift
      let g = vec2<f32>(p.x * sc + drift * cx, p.y * sc + t * (1.1 + 0.5 * f32(i)));
      let id = floor(g);
      let key = vec2<f32>(psWrap(id.x, PS_DRIFT * cx), id.y + 391.0 * f32(i));
      let h = psHash(key + vec2<f32>(0.5, 5.0));
      if (h > 0.46) { continue; }
      let h2 = psHash(key + vec2<f32>(0.5, 9.0));
      let v = (fract(g) - 0.25 - 0.5 * vec2<f32>(h2, fract(h * 71.0))) / sc;
      let face = pow(0.5 + 0.5 * cos(h2 * 60.0 + aim * 34.0 + t * (0.7 + 2.2 * h)), 10.0);
      let s1c = 0.0010 + 0.55 * px;
      let spark = exp(-dot(v, v) / (s1c * s1c)) + 0.35 * exp(-abs(v.x) / (0.4 * s1c)) * exp(-abs(v.y) / (2.6 * s1c));
      col += mix(vec3<f32>(1.0, 0.92, 0.78), PS_MOONLIGHT, 0.4 * h2) * spark * face * light * (1.7 + 2.2 * env.z) * (1.0 - 0.8 * train.a);
    }
    // The same crystals bend the beam by one fixed angle: a piece of halo, red inside.
    let hx = (hd - 0.300) / 0.0150;
    let bow = exp(-(vec3<f32>(hx) - vec3<f32>(-1.0, 0.1, 1.2)) * (vec3<f32>(hx) - vec3<f32>(-1.0, 0.1, 1.2)) * 0.8);
    col += bow * vec3<f32>(1.0, 0.72, 0.95) * light * (0.06 + 0.24 * air) * (1.0 - 0.8 * train.a);
  }
  let eye = power * (0.55 + 0.45 * clamp(dot(dir, normalize(vec2<f32>(0.9, -0.1))), 0.0, 1.0));
  let lens = hv - dir * 0.0115;
  col += PS_LAMP * eye * (1.5 * exp(-dot(lens, lens) / 0.000075) + 0.22 * exp(-hd * 26.0) + 0.05 * exp(-hd * 7.0));
  // Flare: a long thin streak and a short cross.
  col += PS_LAMP * eye * (0.20 * exp(-abs(lens.y) / (0.0009 + 0.6 * px)) * exp(-abs(lens.x) * 9.0) + 0.12 * exp(-abs(lens.x) / (0.0009 + 0.6 * px)) * exp(-abs(lens.y) * 34.0));
  col += PS_LAMP * power * 0.7 * exp(-dot(lv, lv) / 0.00003);
  col += mix(PS_MOONLIGHT, PS_LAMP, 0.45) * call * 0.34;
  // Vapour wrung out of the cold air just behind the pressure front.
  if (shell > 0.004) {
    let fog = psNoise(p * 24.0 + vec2<f32>(t * 0.6, 0.0)) * 0.6 + psNoise(p * 61.0) * 0.4;
    let mist = clamp(shell * (0.30 + 0.9 * fog), 0.0, 0.75);
    col = mix(col, vec3<f32>(0.40, 0.48, 0.64) + PS_LAMP * light * 0.6, mist);
    solid = max(solid, mist);
  }

  // ── Snow: far flakes first, near ones long and soft, all bent back by speed and gusts.
  var flakes = 0.0;
  var flakeC = vec3<f32>(0.0);
  let rush = vec2<f32>(-blow, -0.30);
  let pb = p - shove * 0.026;           // the pressure front knocks the flakes outward
  let sdir = normalize(rush);
  for (var k = 0; k < 6; k++) {
    let fk = f32(k);
    let sc = 34.0 - 5.0 * fk;
    let cx = array<f32, 6>(12.0, 13.0, 14.0, 15.0, 14.0, 13.0)[k];  // whole cells per unit of drift
    let g = vec2<f32>(pb.x * sc + drift * cx, pb.y * sc + t * (3.4 + 0.75 * fk) + 0.35 * sin(p.x * 3.0 + t * 0.4 + fk * 2.0)) + lean * fk * 9.0;
    let id = floor(g);
    let key = vec2<f32>(psWrap(id.x, PS_DRIFT * cx), id.y + fk * 977.0);
    let h = psHash(key);
    if (h > mix(0.02, 0.44, snowP) + 0.14 * gust) { continue; }
    let h2 = psHash(key + vec2<f32>(0.5, 3.0));
    let c = vec2<f32>(0.30 + 0.40 * h2, 0.30 + 0.40 * fract(h * 53.0));
    let streak = min((0.015 + 0.075 * blow) * (0.55 + 0.12 * fk), 0.22);
    let d = psSeg(fract(g), c - sdir * streak, c + sdir * streak) / sc;
    let size = (0.00095 + 0.00062 * fk) * (0.7 + 0.6 * h2);
    let soft = 0.0006 + 0.00048 * fk + 0.7 * px;
    let m = smoothstep(size + soft, max(size - soft, 0.0), d) * (0.72 - 0.085 * fk);
    flakes = max(flakes, m);
  }
  if (flakes > 0.0) {
    flakeC = vec3<f32>(0.115, 0.155, 0.26) + PS_MOONLIGHT * 0.10 * exp(-md * 1.5) + PS_LAMP * light * 3.1
           + PS_GOLD * carLight * exp(-abs(gy) * 14.0) * 0.55 + PS_LAMP * exp(-hd * 16.0) * power * 0.5 + PS_LAMP * call * 0.8;
    // Treble glitters on the flakes the lamp has found.
    flakeC *= 1.0 + env.z * 0.9 * psHash(floor(p * 90.0) + floor(t * 6.0));
    col = mix(col, flakeC, clamp(flakes, 0.0, 1.0));
  }

  // ── Display.
  let vig = suv - 0.5;
  col *= 1.0 - 0.48 * smoothstep(0.16, 0.60, dot(vig, vig) * 1.35);
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = psAces(hdr * 1.2);
  // Timber, brass and thick steam are solid; the night is as solid as it is lit.
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(solid, 0.58 + 0.9 * lum + 0.25 * flakes), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(z + 0.05 * flakes, 0.0, 1.0), 0.0, 0.0, 0.0));
  if (coord.y > 0) {
    textureStore(dataTextureA, coord, vec4<f32>(steam.rgb, through));
  }
}
