// ═══════════════════════════════════════════════════════════════════
//  Tinsel Mirrorball Caustics
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas: every light tile on the wall is solved backwards through the ball: the half
//         vector between lamp and wall point names the one facet that can light it, so
//         tiles, beams and the facets themselves turn together; gold and silver
//         mirrors throw gold and silver tiles, split red to blue at the edges; tinsel
//         wound between the facets throws hair-thin rainbow streaks; every tile
//         leaves a short specular trail; each facet mirrors the footage; a facet that
//         meets its lamp at a shallow angle smears its tile into a rainbow foil band;
//         where a warm tile and a cool tile cross, the overlap burns white with a
//         fringe; a flicked pointer knocks the ball, which swings on its wire and
//         nutates as a damped spring while the fringe lags
//  A packing: raw (trail light r, g, b in 0..4, trail cover 0..1) from row 1 up.
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y in 0..1, y up),
//         1 = (eased bass, mids, treble, picture seen 0..1), 2 = (ball turn hi,
//         turn lo, held, rotation burst), 3 = (wobble x, y, wobble speed x, y).
// ═══════════════════════════════════════════════════════════════════
//  With a picture bound, the ball hangs in front of that picture. With none (or a
//  black one) it lights a midnight-velvet parlour with fairy lights and a tree.
//  All drawing is done in screen space, y up, x in screen heights. Storage row 0
//  is the screen bottom with no source and the top with one.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const TM_PI: f32 = 3.14159265359;
const TM_TAU: f32 = 6.28318530718;
const TM_MAGIC: f32 = 0.4453125;
const TM_CLICKS: u32 = 4u;
const TM_R: f32 = 0.158;             // ball radius, screen heights
const TM_OUT: f32 = 0.40;            // how far the ball hangs from the wall

fn tmAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The scene value that the tone curve maps back to y, so an unlit picture keeps its colours.
fn tmUnAces(y: vec3<f32>) -> vec3<f32> {
  let c = clamp(y, vec3<f32>(0.0), vec3<f32>(0.97));
  let a = 2.51 - 2.43 * c;
  let b = 0.03 - 0.59 * c;
  return (sqrt(b * b + 0.56 * a * c) - b) / (2.0 * a);
}

fn tmHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn tmNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = tmHash(i);
  let b = tmHash(i + vec2<f32>(1.0, 0.0));
  let c = tmHash(i + vec2<f32>(0.0, 1.0));
  let d = tmHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn tmSpectrum(h: f32) -> vec3<f32> {
  let c = 0.5 + 0.5 * cos(TM_TAU * (h + vec3<f32>(0.0, 0.67, 0.34)));
  return c * c * 1.5;
}

// ── The stand-in room ───────────────────────────────────────────────
struct Lamp {
  at: vec2<f32>,
  r: f32,
  hue: vec3<f32>,
}

const TM_SWAG: i32 = 26;
const TM_LAMPS: i32 = 48;

fn tmLamp(i: i32, aspect: f32) -> Lamp {
  let fi = f32(i);
  let h = tmHash(vec2<f32>(fi, 3.0));
  let h2 = tmHash(vec2<f32>(fi, 11.0));
  var l = Lamp(vec2<f32>(0.0), 0.0, vec3<f32>(1.0, 0.62, 0.26));
  if (i < TM_SWAG) {
    // Two swags of fairy lights pinned along the curtain.
    let side = f32(i / 13);
    let k = (f32(i % 13) + 0.5) / 13.0;
    let sag = 4.0 * k * (1.0 - k);
    l.at = vec2<f32>((0.5 * side + 0.5 * k) * aspect, 0.74 - 0.17 * sag + 0.012 * (h - 0.5));
    l.r = 0.013 + 0.012 * h2;
    if (i % 5 == 2) { l.hue = vec3<f32>(1.0, 0.36, 0.20); }
  } else {
    // The tree in the corner, far out of focus.
    let k = h;
    let w = (1.0 - k) * 0.20 + 0.012;
    l.at = vec2<f32>(0.845 * aspect + (h2 * 2.0 - 1.0) * w, 0.17 + 0.47 * k);
    l.r = 0.014 + 0.014 * tmHash(vec2<f32>(fi, 29.0));
    if (i % 4 == 0) { l.hue = vec3<f32>(1.0, 0.14, 0.10); }
    if (i % 4 == 1) { l.hue = vec3<f32>(0.18, 0.80, 0.42); }
    if (i % 8 == 3) { l.hue = vec3<f32>(0.30, 0.48, 1.0); }
  }
  return l;
}

struct Wall {
  col: vec3<f32>,      // colour under the room's own light
  skin: vec3<f32>,     // how it answers the thrown light
  a: f32,
}

fn tmParlour(p: vec2<f32>, aspect: f32, t: f32, mids: f32) -> Wall {
  let floorY = 0.135;
  let onFloor = p.y < floorY;
  var q = p;
  if (onFloor) { q.y = floorY + (floorY - p.y) * 1.6; }
  // Velvet: deep folds whose nap brightens where it turns away.
  let wave = q.x * 25.0 + 1.5 * sin(q.x * 6.1 + 0.6) + 0.35 * sin(q.y * 3.0 + q.x * 9.0);
  let fold = 0.5 + 0.5 * sin(wave);
  let nap = 0.75 + 0.5 * tmNoise(q * vec2<f32>(210.0, 46.0));
  let rim = pow(1.0 - abs(cos(wave)), 3.0);
  var c = mix(vec3<f32>(0.0045, 0.0055, 0.020), vec3<f32>(0.020, 0.022, 0.082), fold * fold) * nap;
  c += vec3<f32>(0.030, 0.026, 0.085) * rim * (1.0 - fold) * nap;
  c += vec3<f32>(0.060, 0.030, 0.018) * exp(-abs(q.y - 0.63) * 5.0) * (0.35 + 0.65 * fold);
  var skin = mix(vec3<f32>(0.10, 0.10, 0.22), vec3<f32>(0.42, 0.38, 0.58), fold) * (0.75 + 0.25 * nap);
  // The tree as a soft dark cone.
  let tk = clamp((q.y - 0.13) / 0.56, 0.0, 1.0);
  let tx = abs(q.x - 0.845 * aspect) - (1.0 - tk) * 0.215 * (0.84 + 0.16 * sin(tk * 34.0));
  let tree = smoothstep(0.022, -0.022, tx) * smoothstep(0.70, 0.66, q.y);
  let needles = tmNoise(q * vec2<f32>(48.0, 80.0));
  c = mix(c, vec3<f32>(0.006, 0.026, 0.016) * (0.5 + 1.2 * needles), tree);
  skin = mix(skin, vec3<f32>(0.14, 0.36, 0.22) * (0.5 + needles), tree);
  for (var i = 0; i < TM_LAMPS; i++) {
    let l = tmLamp(i, aspect);
    let d = length(q - l.at);
    if (d > 0.16) { continue; }
    let tw = 0.72 + 0.28 * sin(t * (0.6 + 0.9 * tmHash(vec2<f32>(f32(i), 5.0))) + f32(i) * 2.3) + 0.35 * mids;
    let edge = 0.60 + 0.40 * smoothstep(l.r * 0.45, l.r, d);
    c += l.hue * tw * (smoothstep(l.r + 0.0035, l.r - 0.0035, d) * edge * 0.55 + 0.035 * exp(-d * 30.0));
  }
  if (onFloor) {
    // Polished boards: the room again, dimmer and stretched.
    let board = smoothstep(0.02, 0.06, abs(fract((p.x - 0.5 * aspect) / (0.55 + 1.6 * (floorY - p.y)) * 7.0) - 0.5));
    c = c * vec3<f32>(0.42, 0.34, 0.32) * board + vec3<f32>(0.010, 0.005, 0.004);
    skin = vec3<f32>(0.42, 0.26, 0.17) * (0.55 + 0.45 * board);
  }
  let trim = smoothstep(0.006, 0.0025, abs(p.y - floorY - 0.004));
  c = mix(c, vec3<f32>(0.080, 0.045, 0.020), trim);
  return Wall(c, skin, 1.0);
}

fn tmWall(p: vec2<f32>, aspect: f32, t: f32, mids: f32, hasSource: bool) -> Wall {
  if (!hasSource) { return tmParlour(p, aspect, t, mids); }
  let uv = clamp(vec2<f32>(p.x / aspect, 1.0 - p.y), vec2<f32>(0.0), vec2<f32>(1.0));
  let s = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let c = tmUnAces(s.rgb);
  return Wall(c * 0.70, min(c, vec3<f32>(1.6)) * 1.05 + 0.045, clamp(s.a, 0.0, 1.0));
}

// ── The ball ────────────────────────────────────────────────────────
struct Ball {
  ex: vec3<f32>,
  ey: vec3<f32>,       // spin axis
  ez: vec3<f32>,
  turn: f32,           // 0..1
  rows: f32,
}

struct Tile {
  at: vec2<f32>,       // position inside the facet, -0.5..0.5
  id: vec2<f32>,
  cols: f32,
}

fn tmTile(n: vec3<f32>, b: Ball) -> Tile {
  let l = vec3<f32>(dot(n, b.ex), clamp(dot(n, b.ey), -1.0, 1.0), dot(n, b.ez));
  let v = (asin(l.y) / TM_PI + 0.5) * b.rows;
  let row = clamp(floor(v), 0.0, b.rows - 1.0);
  let lat = ((row + 0.5) / b.rows - 0.5) * TM_PI;
  let cols = max(round(2.0 * b.rows * cos(lat)), 4.0);
  let flat = abs(l.x) + abs(l.z) < 1e-6;
  let lon = select(atan2(l.z, l.x), 0.0, flat) / TM_TAU;
  let c = fract(lon + b.turn + 1.0) * cols;
  let col = min(floor(c), cols - 1.0);
  return Tile(vec2<f32>(c - col - 0.5, v - row - 0.5), vec2<f32>(col, row), cols);
}

// The true normal of a facet, back in the room.
fn tmFacet(k: Tile, b: Ball) -> vec3<f32> {
  let lat = ((k.id.y + 0.5) / b.rows - 0.5) * TM_PI;
  let lon = ((k.id.x + 0.5) / k.cols - b.turn) * TM_TAU;
  let tilt = (vec2<f32>(tmHash(k.id + 0.5), tmHash(k.id + vec2<f32>(7.0, 2.5))) - 0.5) * 0.10;
  let la = lat + tilt.x;
  let lo = lon + tilt.y;
  let n = vec3<f32>(cos(la) * cos(lo), sin(la), cos(la) * sin(lo));
  return b.ex * n.x + b.ey * n.y + b.ez * n.z;
}

// Gold in slanting bands, silver between.
fn tmMetal(id: vec2<f32>) -> vec3<f32> {
  let h = tmHash(id + vec2<f32>(31.0, 4.0));
  let r = id.y - 4.0 * floor(id.y / 4.0);
  let gold = r < 0.5 || h > 0.86;
  return select(vec3<f32>(0.84, 0.92, 1.0), vec3<f32>(1.0, 0.71, 0.29), gold);
}

fn tmBox(q: vec2<f32>, w: f32, soft: f32) -> f32 {
  let d = max(abs(q.x), abs(q.y)) - w;
  return smoothstep(soft, -soft, d);
}

struct Throw {
  tile: vec3<f32>,
  tinsel: vec3<f32>,
}

// Light that lamp L sends along direction d by way of the ball. foot = blur in facet widths.
fn tmThrow(d: vec3<f32>, lamp: vec3<f32>, b: Ball, foot: f32, t: f32, treble: f32, tinsel: f32) -> Throw {
  let h = d + lamp;
  let hl = length(h);
  if (hl < 0.05) { return Throw(vec3<f32>(0.0), vec3<f32>(0.0)); }
  // A facet edge-on to the lamp catches nothing.
  let fd = dot(h / hl, lamp);
  let face = smoothstep(0.10, 0.62, fd);
  let k = tmTile(h / hl, b);
  let h1 = tmHash(k.id + vec2<f32>(13.0, 1.0));
  let h2 = tmHash(k.id + vec2<f32>(2.0, 47.0));
  // Facets are glued on by hand, so no two tiles land quite in line.
  let q = k.at - (vec2<f32>(h1, h2) - 0.5) * 0.42;
  let w = 0.135 + 0.050 * h2;
  let soft = 0.030 + foot;
  let split = vec2<f32>(0.026, 0.014);
  let box3 = vec3<f32>(tmBox(q - split, w, soft), tmBox(q, w, soft), tmBox(q + split, w, soft));
  let halo = exp(-dot(q, q) * 22.0) * 0.07;
  let shimmer = 1.0 + 0.9 * treble * sin(t * (4.0 + 5.0 * h1) + h2 * 40.0);
  let bright = face * (0.22 + 1.05 * h1 * h1) * max(shimmer, 0.0) * step(0.10, h2);
  let metal = tmMetal(k.id);
  // Tinsel: hairs that run up the ball between the mirrors, coloured along their length.
  let cell = floor((k.at.x + 0.5) * 3.0);
  let th = tmHash(k.id * 3.0 + vec2<f32>(cell, 9.0));
  let tx = fract((k.at.x + 0.5) * 3.0) - 0.5 + 0.30 * sin(k.at.y * 5.0 + th * 20.0);
  let hair = smoothstep(0.085 + foot * 2.0, 0.0, abs(tx)) * smoothstep(0.50, 0.22, abs(k.at.y));
  let on = step(1.0 - 0.46 * tinsel, th) * (0.55 + 0.45 * sin(t * (0.8 + 1.4 * th) + th * 50.0));
  let rainbow = tmSpectrum(k.at.y * 0.9 + th * 3.0) * hair * on * face * (0.55 + 0.9 * treble);
  // Rainbow foil: at a shallow angle the mirror's backing spreads the lamp into a full
  // band along the same axis the tile edges split on.
  let graze = smoothstep(0.08, 0.26, fd) * smoothstep(0.58, 0.30, fd);
  let sd = normalize(split);
  let along = dot(q, sd) / (w * 3.0);
  let across = dot(q, vec2<f32>(-sd.y, sd.x));
  let band = smoothstep(w * 0.8 + soft, w * 0.8 - soft, abs(across)) * smoothstep(1.0, 0.55, abs(along));
  let foil = tmSpectrum(0.80 - 0.42 * along) * band * graze * (0.20 + 0.80 * h1) * step(0.10, h2) * (0.34 + 0.5 * treble);
  return Throw(metal * (box3 + halo) * bright + foil, rainbow);
}

// Four long points and four short ones, split into colour toward the tips.
fn tmStar(q: vec2<f32>, size: f32) -> vec3<f32> {
  let e = q / size;
  let r = length(e);
  if (r > 1.6) { return vec3<f32>(0.0); }
  let g = vec2<f32>(e.x + e.y, e.x - e.y) * 0.70711;
  let long1 = exp(-abs(e.x) * 60.0 - abs(e.y) * 4.2) + exp(-abs(e.y) * 60.0 - abs(e.x) * 4.2);
  let short1 = exp(-abs(g.x) * 70.0 - abs(g.y) * 9.0) + exp(-abs(g.y) * 70.0 - abs(g.x) * 9.0);
  let fade = smoothstep(1.6, 0.6, r);
  let tint = mix(vec3<f32>(1.0), tmSpectrum(0.95 - r * 0.85) * 1.15, smoothstep(0.10, 0.75, r));
  return (tint * (long1 + 0.6 * short1) + vec3<f32>(1.0, 0.95, 0.86) * exp(-r * r * 90.0) * 1.4) * fade;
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
  let px = 1.0 / max(dimsF.y, 1.0);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;

  let spinP = clamp(u.zoom_params.x, 0.0, 1.0);
  let tilesP = clamp(u.zoom_params.y, 0.0, 1.0);
  let tinselP = clamp(u.zoom_params.z, 0.0, 1.0);
  let trailP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - TM_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(0.0), vec4<f32>(1.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 6.0), vec3<f32>(9.0, 9.0, 24.0), bands > s1.xyz)));
  let held = s2.z + (select(0.0, 1.0, down) - s2.z) * (1.0 - exp(-dt * 6.0));
  // A bass hit that outruns its own average kicks the motor; the kick then runs down.
  let burst = max(s2.w * exp(-dt * 1.5), clamp((bands.x - s1.x) * 1.6 - 0.15, 0.0, 1.0) * select(0.0, 1.0, live));
  // genPointerUv() has y up, which is this shader's drawing space in both modes.
  let ptrNow = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptr = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0)), ptrNow, 1.0 - exp(-dt * 5.0)), live);
  // A flick knocks the ball: the pointer's speed drives a damped spring that rings near 1 Hz.
  let s3 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(3, 0), 0), vec4<f32>(-4.0), vec4<f32>(4.0)), live);
  let flick = clamp((ptr - clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0))) / max(dt, 0.004), vec2<f32>(-3.0), vec2<f32>(3.0)) * select(0.0, 1.0, live && dt > 0.0);
  let wobV = clamp(s3.zw + (9.0 * flick - 40.0 * s3.xy - 2.2 * s3.zw) * dt, vec2<f32>(-4.0), vec2<f32>(4.0));
  let wob = clamp(s3.xy + wobV * dt, vec2<f32>(-0.6), vec2<f32>(0.6));
  let rate = mix(0.003, 0.042, spinP) + 0.030 * env.x + 0.20 * burst + 0.045 * min(length(wobV), 2.0);
  let turn = fract(s2.x + s2.y + rate * dt);

  // Is a picture bound? The generator stage clears the source to black. A dark
  // moment in a video must not drop to the parlour, so the answer lingers.
  var probe = 0.0;
  for (var i = 0; i < 16; i++) {
    let o = vec2<f32>(f32(i % 4) + 0.5, f32(i / 4) + 0.5) * 0.25;
    probe = max(probe, dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0)));
  }
  let seen = select(max(s1.w - dt * 0.4, 0.0), 1.0, probe > 0.02);
  let hasSource = seen > 0.0;
  let p = vec2<f32>(suv.x * aspect, select(suv.y, 1.0 - suv.y, hasSource));

  // ── The ball, its axis leaning toward the pointer, and the lamps.
  let lean = (ptr - 0.5) * 2.0;
  let swing = 0.075 * wob.x;
  let hub = vec2<f32>(0.5 * aspect, 0.765) + vec2<f32>(0.010 * lean.x + swing, -0.5 * swing * swing);
  let leanW = lean + wob * 1.7;
  let axis = normalize(vec3<f32>(0.75 * leanW.x + 0.10, 1.0, -0.55 * leanW.y + 0.10));
  let ex = normalize(cross(axis, vec3<f32>(0.0, 0.0, 1.0)));
  let ball = Ball(ex, axis, cross(ex, axis), turn, round(mix(16.0, 40.0, tilesP)));
  let lampA = normalize(vec3<f32>(-0.62, 0.10 + 0.12 * lean.y, 0.74));
  let lampB = normalize(vec3<f32>(0.70, -0.18 + 0.12 * lean.y, 0.66));
  // Held: a hand torch aimed at the ball from the pointer.
  let lampC = normalize(vec3<f32>(lean.x * 0.9, lean.y * 0.7 - 0.3, 0.8));

  // ── Clicks: how hard the room is flashing, and the stars themselves.
  var flash = 0.0;
  var stars = vec3<f32>(0.0);
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, TM_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.4) { continue; }
    let q = p - genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let rise = smoothstep(0.0, 0.06, age);
    let glow = rise * exp(-age * 2.6) * (1.0 - smoothstep(1.7, 2.4, age));
    flash = max(flash, glow);
    let a = age * 0.35;
    let qr = vec2<f32>(cos(a) * q.x - sin(a) * q.y, sin(a) * q.x + cos(a) * q.y);
    stars += tmStar(qr, 0.20 + 0.16 * (1.0 - exp(-age * 5.0))) * glow * 2.6;
    // A ring of little mirrors runs outward from the star.
    let r = length(q);
    let front = 0.52 * (1.0 - exp(-age * 2.2));
    let ang = select(atan2(q.y, q.x), 0.0, r < 1e-5) / TM_TAU + 0.5;
    for (var k = 0; k < 3; k++) {
      let fk = f32(k);
      let c = fract(ang + 0.013 * fk) * 26.0;
      let id = vec2<f32>(floor(c), fk + 5.0);
      let h = tmHash(id);
      let rr = front * (0.62 + 0.19 * fk + 0.12 * h);
      let cell = vec2<f32>((fract(c) - 0.5) * TM_TAU * max(r, 0.02) / 26.0, r - rr);
      let sz = 0.0060 * (0.5 + h) + 0.001;
      let fl = 0.55 + 0.45 * sin(age * (10.0 + 9.0 * h) + h * 30.0);
      stars += mix(tmMetal(id), tmSpectrum(h * 2.0), 0.45) * tmBox(cell, sz, px * 1.5) * glow * fl * 1.9;
    }
  }

  // ── Light on the wall.
  let wall = tmWall(p, aspect, t, env.y, hasSource);
  let to = vec3<f32>(p - hub, -TM_OUT);
  let dist = length(to);
  let dir = to / dist;
  // One facet covers this much wall, so a pixel blurs the tile by this much of a facet.
  let foot = clamp(px * ball.rows / (TM_TAU * dist) * 1.2, 0.0, 0.3);
  let shine = env.z;
  let ta = tmThrow(dir, lampA, ball, foot, t, shine, tinselP);
  let tb = tmThrow(dir, lampB, ball, foot, t, shine, tinselP);
  let fall = pow(TM_OUT / dist, 1.35);
  let gain = 2.7 * fall * (1.0 + 0.35 * env.x + 1.3 * flash);
  var light = (ta.tile * vec3<f32>(1.0, 0.90, 0.76) + tb.tile * vec3<f32>(0.78, 0.88, 1.0) * 0.85) * gain;
  // Where a warm tile and a cool tile cross, the two lamps add to white, with a fringe
  // of the colour each lamp lacks along the overlap's edge.
  let kiss = min(max(ta.tile.r, max(ta.tile.g, ta.tile.b)), max(tb.tile.r, max(tb.tile.g, tb.tile.b)));
  let kissK = smoothstep(0.12, 0.60, kiss);
  light += (vec3<f32>(1.0, 0.97, 0.92) * kissK * kissK * 1.2 + vec3<f32>(1.0, 0.34, 0.80) * kissK * (1.0 - kissK) * 0.9) * gain * (0.55 + 0.9 * env.x);
  light += (ta.tinsel + tb.tinsel) * tinselP * gain * 0.95;
  if (held > 0.01) {
    let tc = tmThrow(dir, lampC, ball, foot, t, shine, tinselP);
    light += (tc.tile * vec3<f32>(1.0, 0.62, 0.70) * 1.1 + tc.tinsel * tinselP) * gain * held;
  }
  light = clamp(light, vec3<f32>(0.0), vec3<f32>(4.0));

  // ── Specular trails: light lands at once and lets go slowly.
  let was = textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1)), 0);
  let let1 = exp(-dt / mix(0.05, 1.30, trailP * trailP));
  var trail = vec4<f32>(light, clamp(dot(light, vec3<f32>(0.33)), 0.0, 1.0));
  if (live) {
    // Blue lets go first, so a trail warms as it fades.
    let keep = pow(vec3<f32>(let1), vec3<f32>(0.85, 1.0, 1.25));
    trail = vec4<f32>(max(light, clamp(was.rgb, vec3<f32>(0.0), vec3<f32>(4.0)) * keep), max(trail.a, clamp(was.a, 0.0, 1.0) * let1));
  }
  let lit = light + max(trail.rgb - light, vec3<f32>(0.0)) * 0.20;

  // Room light sinks a little so the tiles read; each tile re-lights what it lands on.
  var col = wall.col * (1.0 + 0.10 * flash) + wall.skin * lit + lit * lit * 0.030;

  // ── Dust in the air shows the same beams on their way out.
  let off = p - hub;
  let r = length(off);
  let q2 = off / max(r, 1e-4);
  let bdir = normalize(vec3<f32>(q2, -0.10));
  let bf = 0.10 + 0.16 * smoothstep(0.1, 0.9, r);
  let ba = tmThrow(bdir, lampA, ball, bf, t, shine, 0.0).tile;
  let bb = tmThrow(bdir, lampB, ball, bf, t, shine, 0.0).tile;
  let dust = 0.45 + 0.9 * tmNoise(p * 5.0 + vec2<f32>(t * 0.06, -t * 0.04)) * tmNoise(p * 13.0 - t * 0.05);
  let air = smoothstep(TM_R * 0.9, TM_R * 1.25, r) * exp(-r * 3.3) * dust;
  col += (ba * vec3<f32>(1.0, 0.82, 0.60) + bb * vec3<f32>(0.62, 0.78, 1.0)) * air * (0.17 + 0.25 * env.x + 0.7 * flash);
  col += vec3<f32>(0.10, 0.085, 0.075) * exp(-max(r - TM_R, 0.0) * 9.0) * (0.35 + env.x * 0.5 + flash);

  // ── Shadow of the ball on the wall, then its wire and cap.
  let sh = length(p - hub - vec2<f32>(0.0, -0.045));
  col *= 1.0 - 0.35 * smoothstep(TM_R * 1.35, TM_R * 0.85, sh);
  var solid = 0.0;
  let wire = smoothstep(0.0022 + px, 0.0022 - px, abs(off.x + swing * off.y / (1.03 - hub.y))) * step(TM_R, off.y);
  let twist = 0.5 + 0.5 * sin(off.y * 420.0 + off.x * 900.0);
  col = mix(col, vec3<f32>(0.42, 0.36, 0.26) * (0.25 + twist), wire);
  let capY = off.y - TM_R - 0.004;
  let cap = smoothstep(px, -px, max(abs(off.x) - 0.024 + 0.25 * max(capY, 0.0), abs(capY) - 0.013));
  let capK = clamp(off.x / 0.024, -1.0, 1.0);
  col = mix(col, vec3<f32>(0.90, 0.58, 0.20) * (0.10 + 0.9 * pow(1.0 - abs(capK + 0.35), 2.0) + 0.5 * pow(max(1.0 - abs(capK - 0.6) * 3.0, 0.0), 2.0)), cap);
  solid = max(wire, cap);

  // ── Tinsel fringe under the ball: twisting ribbons that flash as they turn over.
  if (tinselP > 0.0 && abs(off.x) < TM_R && off.y < 0.0 && off.y > -TM_R - 0.26) {
    for (var i = 0; i < 23; i++) {
      let fi = f32(i);
      let h = tmHash(vec2<f32>(fi, 71.0));
      let a = fi / 23.0 * TM_TAU + turn * TM_TAU;
      let ring = 0.052 * (0.6 + 0.4 * h);
      let topY = -TM_R * 0.94;
      let k = (topY - off.y) / ((0.10 + 0.10 * h) * (0.45 + 0.75 * tinselP));
      if (k < 0.0 || k > 1.0) { continue; }
      let x = cos(a) * ring * (1.0 + 0.8 * k) - 0.05 * wobV.x * k * k + 0.007 * k * sin(t * 1.7 + fi * 1.9 + k * 4.0) * (1.0 + 2.0 * env.x + 3.0 * burst);
      let tw = sin(k * (7.0 + 6.0 * h) + a * 2.0 + t * 0.9);
      let w = 0.0014 + 0.0016 * abs(tw);
      let m = smoothstep(w + px, w - px * 0.5, abs(off.x - x)) * (0.55 + 0.45 * sin(a));
      let face = pow(abs(tw), 10.0);
      let foil = mix(vec3<f32>(0.55, 0.62, 0.72), vec3<f32>(0.86, 0.60, 0.24), step(0.55, h));
      let sheen = foil * (0.22 + 0.30 * abs(tw)) + mix(foil, tmSpectrum(k * 1.6 + h * 3.0 + turn * 6.0), 0.65) * face * (1.4 + 1.6 * shine);
      col = mix(col, sheen, clamp(m, 0.0, 1.0));
      solid = max(solid, clamp(m, 0.0, 1.0));
    }
  }

  // ── The mirrors.
  let rim = smoothstep(TM_R + px, TM_R - px, r);
  if (rim > 0.0) {
    let e = off / TM_R;
    let nz = sqrt(max(1.0 - dot(e, e), 0.0));
    let nrm = normalize(vec3<f32>(e, nz + 1e-3));
    let k = tmTile(nrm, ball);
    let nf = tmFacet(k, ball);
    // Each mirror is flat, with a touch of curve so it is not one dead colour.
    let nm = normalize(mix(nf, nrm, 0.22));
    let ref1 = 2.0 * nm.z * nm - vec3<f32>(0.0, 0.0, 1.0);
    let look = vec2<f32>(0.5 * aspect, 0.42) + ref1.xy * vec2<f32>(0.55 * aspect, 0.55);
    let room = tmWall(clamp(look, vec2<f32>(0.0), vec2<f32>(aspect, 1.0)), aspect, t, env.y, hasSource);
    let metal = tmMetal(k.id);
    let h = tmHash(k.id + vec2<f32>(5.0, 8.0));
    var m = (room.col * 1.5 + vec3<f32>(0.022, 0.024, 0.032)) * metal * (0.65 + 0.7 * h);
    let ga = pow(clamp(dot(ref1, lampA), 0.0, 1.0), 26.0);
    let gb = pow(clamp(dot(ref1, lampB), 0.0, 1.0), 26.0);
    let gc = pow(clamp(dot(ref1, lampC), 0.0, 1.0), 26.0) * held;
    m += metal * (vec3<f32>(1.0, 0.86, 0.66) * ga + vec3<f32>(0.72, 0.86, 1.0) * gb + vec3<f32>(1.0, 0.66, 0.74) * gc) * 3.6;
    // Soft ceiling and floor glow give the round form.
    m += metal * (0.055 * smoothstep(-0.2, 1.0, ref1.y) + vec3<f32>(0.09, 0.045, 0.02) * smoothstep(0.1, -0.9, ref1.y));
    let tint = pow(clamp(1.0 - nz, 0.0, 1.0), 3.0);
    m += tmSpectrum(nm.x * 1.4 + nm.y * 0.9 + turn * 3.0) * (0.008 + 0.09 * tint + 0.10 * shine * h);
    m *= 1.0 + 0.7 * flash;
    // Dark grout, a bright bevel on the upper edge.
    let cw = TM_R * TM_PI / ball.rows;
    let ed = 0.5 - max(abs(k.at.x), abs(k.at.y));
    let aa = clamp(px / cw / max(nz, 0.15), 0.01, 0.4);
    let grout = smoothstep(0.035, 0.035 + aa, ed);
    m += metal * 0.16 * smoothstep(0.13, 0.05, ed) * step(0.0, k.at.y);
    m = mix(vec3<f32>(0.006, 0.006, 0.009), m, grout);
    col = mix(col, m * mix(0.5, 1.0, smoothstep(0.0, 0.45, nz)), rim);
    solid = max(solid, rim);
  }

  // Where a facet stands square to a lamp it flares; the flare dies as the facet turns off.
  for (var i = 0; i < 2; i++) {
    let l = select(lampB, lampA, i == 0);
    let nh = normalize(l + vec3<f32>(0.0, 0.0, 1.0));
    let k = tmTile(nh, ball);
    let nf = tmFacet(k, ball);
    let on = pow(clamp(dot(nf, nh), 0.0, 1.0), 260.0);
    let tone = select(vec3<f32>(0.80, 0.90, 1.0), vec3<f32>(1.0, 0.88, 0.70), i == 0);
    col += tmStar(off - nf.xy * TM_R, 0.105 + 0.03 * shine) * tone * on * (0.75 + 0.8 * shine + flash);
  }
  col += stars;

  // ── Display. A gentle vignette, then the tone curve on clamped light.
  let v = (p - vec2<f32>(0.5 * aspect, 0.52)) / vec2<f32>(aspect * 0.5, 0.5);
  col *= 1.0 - 0.20 * smoothstep(0.5, 1.7, dot(v, v));
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = tmAces(hdr);
  // The ball is solid, thrown light nearly so; the unlit picture keeps its own alpha.
  let glow = clamp(dot(lit + stars, vec3<f32>(0.30)), 0.0, 1.0);
  let alpha = clamp(mix(wall.a * 0.88, 1.0, max(solid, glow)), 0.0, 1.0);
  let far = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let depth = mix(select(0.12, clamp(far, 0.0, 1.0) * 0.8, hasSource), 0.92, solid);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = trail;
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 3) {
      stored = vec4<f32>(wob, wobV);
    } else if (coord.x == 0) {
      stored = vec4<f32>(fract(t), TM_MAGIC, ptr);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, seen);
    } else if (coord.x == 2) {
      let hi = floor(turn * 64.0) / 64.0;
      stored = vec4<f32>(hi, turn - hi, held, burst);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
