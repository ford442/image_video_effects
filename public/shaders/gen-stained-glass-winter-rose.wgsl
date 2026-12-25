// ═══════════════════════════════════════════════════════════════════
//  Stained Glass Winter Rose
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): snow shadows (mids: snow falling outside dims the panes it
//         passes, darkens the shafts and crosses the pool); bevel spectra (held,
//         treble: the twelve cut bosses throw a crown of small spectra round the pool,
//         blue outermost); peal of lancets (click: after the chime the twelve lancets
//         light one after another round the clock, in the glass, the shafts and the
//         pool); incense bank (bass: smoke rolls along the floor and takes the colour
//         of the shaft that crosses it)
//  Ideas: one leaded rose-window function used three times: seen in the wall, thrown
//         on the floor and columns, and marched through the air, so every shaft has
//         the colour of the pane it came from; seeded-glass caustics that bend red,
//         green and blue by different amounts before they land; the moon behind the
//         glass sits where the light comes from, so its glow and the shafts swing
//         together; a click rings the leads, and the ring travels down the shafts
//  A packing: rows 1.. = shaft light rgb, eased over frames (raw), .a = window cover.
//         Row 0 = state: 0 = (fract time, magic, light x, light y), 1 = (eased bass,
//         mids, treble, held).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const WR_TAU: f32 = 6.28318530718;
const WR_MAGIC: f32 = 0.4453125;
const WR_FLOOR: f32 = -1.18;
const WR_CENTRE = vec2<f32>(0.0, 0.60);
const WR_CLICKS: u32 = 3u;
const WR_FOV: f32 = 0.88;
const WR_DROP: f32 = 0.12;
const WR_STEPS: i32 = 26;
const WR_COLX: f32 = 1.86;
const WR_COLZ: f32 = 1.15;
const WR_COLR: f32 = 0.24;

const WR_COBALT = vec3<f32>(0.030, 0.13, 0.95);
const WR_RUBY = vec3<f32>(0.92, 0.020, 0.060);
const WR_EMERALD = vec3<f32>(0.015, 0.58, 0.20);
const WR_GOLD = vec3<f32>(1.0, 0.56, 0.085);
const WR_OPAL = vec3<f32>(0.80, 0.86, 0.95);

var<private> wrRing: array<vec4<f32>, 3>;   // click centre on the window, age, strength
var<private> wrRings: i32;
var<private> wrSnow: f32;                   // snow falling outside, 0..1
var<private> wrTime: f32;

fn wrAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn wrHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn wrNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = wrHash(i);
  let b = wrHash(i + vec2<f32>(1.0, 0.0));
  let c = wrHash(i + vec2<f32>(0.0, 1.0));
  let d = wrHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn wrState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

// Fold into one of n sectors: (out, sideways, sector index).
fn wrFold(r: f32, a: f32, n: f32) -> vec3<f32> {
  let w = WR_TAU / n;
  let id = round(a / w);
  let b = a - id * w;
  return vec3<f32>(r * cos(b), r * sin(b), id - n * floor(id / n));
}

// The click chime on the glass at w: a damped, ringing wave.
fn wrChime(w: vec2<f32>) -> f32 {
  var s = 0.0;
  for (var i = 0; i < wrRings; i++) {
    let c = wrRing[i];
    let x = length(w - c.xy) - c.z * 0.85;
    s += c.w * exp(-x * x * 34.0) * (0.55 + 0.45 * cos(x * 42.0));
    s += c.w * 0.30 * exp(-max(-x, 0.0) * 2.0) * step(x, 0.0) * (0.5 + 0.5 * cos(c.z * 17.0));
  }
  return min(s, 1.6);
}

// What happens to the moonlight before the glass colours it: 1 = nothing. It is asked wherever
// the window is used, so the wall, the air and the floor agree.
fn wrOutside(p: vec2<f32>) -> f32 {
  var m = 1.0;
  if (wrSnow > 0.0) {
    // Ideas: snow shadows. Two depths of flakes, larger and faster near the glass.
    for (var l = 0; l < 2; l++) {
      let fl = f32(l);
      let sc = 6.5 - 2.4 * fl;
      let g = vec2<f32>(p.x + 0.06 * sin(wrTime * 0.6 + p.y * 3.0 + fl * 2.0), p.y + wrTime * (0.16 + 0.10 * fl)) * sc;
      let id = floor(g);
      let h = wrHash(id + vec2<f32>(fl * 31.0, 47.0));
      let h2 = wrHash(id + vec2<f32>(12.0, fl * 17.0 + 3.0));
      let d = length(fract(g) - 0.36 - 0.28 * vec2<f32>(h, h2));
      let big = 0.20 + 0.14 * h2;
      m *= 1.0 - 0.82 * wrSnow * smoothstep(big, big * 0.45, d) * step(0.38, h);
    }
  }
  if (wrRings > 0) {
    // Peal of lancets: twelve strokes, clockwise from the top.
    let r = length(p);
    let band = smoothstep(0.335, 0.350, r) * smoothstep(0.745, 0.730, r);
    if (band > 0.0) {
      let id = wrFold(r, atan2(p.y, p.x), 12.0).z;
      let turn = 3.0 - id;
      let stroke = 0.45 + 0.155 * (turn - 12.0 * floor(turn / 12.0));
      for (var i = 0; i < wrRings; i++) {
        let since = wrRing[i].z - stroke;
        if (since > 0.0) {
          m += 3.6 * band * smoothstep(0.0, 0.05, since) * exp(-since * 2.6) * (1.0 - smoothstep(2.9, 3.4, wrRing[i].z));
        }
      }
    }
  }
  return m;
}

// Spectra thrown by the twelve bevelled bosses, at window-space point w outside the image.
fn wrBevels(w: vec2<f32>, soft: f32, lively: f32) -> vec3<f32> {
  let r = length(w);
  if (r < 1.02 || r > 1.95) { return vec3<f32>(0.0); }
  let a = atan2(w.y, w.x);
  var c = vec3<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let f = wrFold(r, a + fk * WR_TAU / 24.0, 12.0);
    let h = wrHash(vec2<f32>(f.z, 80.0 + fk));
    let from1 = 1.10 + 0.34 * fk + 0.10 * h;
    let x = (f.x - from1) / (0.30 + 0.12 * h);
    let y = f.y / (0.024 + 0.026 * clamp(x, 0.0, 1.0) + soft);
    if (x < -0.2 || x > 1.2) { continue; }
    // The prism bends blue the most, so red lies nearest the pool.
    let hue = clamp(vec3<f32>(1.0 - abs(x - 0.12) * 3.4, 1.0 - abs(x - 0.47) * 3.6, 1.0 - abs(x - 0.82) * 3.2), vec3<f32>(0.0), vec3<f32>(1.0));
    let wink = 0.55 + 0.45 * sin(wrTime * (0.7 + h) + h * 30.0) + 0.7 * lively * h;
    c += hue * exp(-y * y) * wink * (1.0 - 0.45 * fk);
  }
  return c;
}

struct Pane {
  col: vec3<f32>,
  lead: f32,     // distance to the nearest came
  id: f32,
  dome: f32,     // 0 at the lead, 1 in the middle of a pane
}

// The window itself, unit radius: a Christmas rose in a ring of twelve lancets
// and a ring of twenty-four roundels.
fn wrRose(p: vec2<f32>) -> Pane {
  let r = length(p);
  let a = select(0.0, atan2(p.y, p.x), r > 1e-5);
  var o = Pane(vec3<f32>(0.0), 1.0, 0.0, 0.0);
  if (r < 0.345) {
    // Christmas rose: gold stamens, five opal petals, five ruby sepals, holly leaves.
    let f = wrFold(r, a - 0.25 * WR_TAU, 5.0);
    let g = wrFold(r, a + 0.25 * WR_TAU, 5.0);
    let inner = length(vec2<f32>(f.x - 0.128, f.y * 0.98)) - 0.088;
    let outer = length(vec2<f32>(g.x - 0.205, g.y * 0.82)) - 0.108;
    let leaf = wrFold(r, a, 10.0);
    let eye = r - 0.062;
    o.lead = min(abs(eye), 0.345 - r);
    if (eye < 0.0) {
      let st = wrFold(r, a, 10.0);
      o.col = WR_GOLD * (0.8 + 0.5 * smoothstep(0.012, 0.0, length(st.xy - vec2<f32>(0.042, 0.0))));
      o.id = 1.0;
    } else if (inner < 0.0) {
      // Each petal is split by a vein and blushes toward the heart.
      o.lead = min(o.lead, abs(inner));
      o.col = mix(vec3<f32>(1.0, 0.42, 0.50), WR_OPAL, smoothstep(0.06, 0.19, r)) * (0.86 + 0.14 * smoothstep(0.0, 0.012, abs(f.y)));
      o.id = 2.0 + f.z;
    } else if (outer < 0.0) {
      o.lead = min(o.lead, min(abs(outer), abs(inner)));
      o.lead = min(o.lead, abs(g.y) + 0.006);
      o.col = WR_RUBY * (0.75 + 0.6 * smoothstep(0.31, 0.15, r));
      o.id = 8.0 + g.z + 5.0 * step(0.0, g.y);
    } else {
      o.lead = min(o.lead, min(abs(outer), abs(inner)));
      o.lead = min(o.lead, abs(leaf.y) + 0.002);
      o.col = WR_EMERALD * 1.1;
      o.id = 20.0 + leaf.z;
    }
  } else if (r < 0.735) {
    // Lancets: a pointed cobalt light with a gold boss, emerald and ruby between.
    let f = wrFold(r, a, 12.0);
    let k = (f.x - 0.365) / 0.345;
    let half1 = 0.118 * sqrt(max(k, 0.0)) * (1.0 - smoothstep(0.62, 1.03, k));
    let edge = (half1 - abs(f.y)) * 0.86;
    let boss = length(f.xy - vec2<f32>(0.585, 0.0)) - 0.040;
    o.lead = min(r - 0.345, 0.735 - r);
    if (edge > 0.0 && k > 0.0) {
      o.lead = min(o.lead, edge);
      if (boss < 0.0) {
        o.col = select(WR_GOLD, WR_RUBY, fract(f.z * 0.5) < 0.25);
        o.lead = min(o.lead, -boss);
        o.id = 40.0 + f.z;
      } else {
        // Chevron quarries climb the light, each a slightly different blue.
        let ch = (f.x + abs(f.y) * 0.8) * 13.5;
        o.lead = min(o.lead, min(boss, min(abs(ch - round(ch)) / 17.3, abs(f.y) + step(0.54, f.x))));
        o.id = 60.0 + f.z * 12.0 + floor(ch + 0.0) + 0.5 * step(0.0, f.y);
        o.col = mix(WR_COBALT, vec3<f32>(0.10, 0.38, 1.0), wrHash(vec2<f32>(o.id, 2.0)) * 0.8);
      }
    } else {
      let g = wrFold(r, a + WR_TAU / 24.0, 12.0);
      let gem = abs(g.x - 0.645) * 0.8 + abs(g.y) - 0.052;
      o.lead = min(o.lead, min(abs(edge), abs(gem) * 0.78));
      o.id = 220.0 + g.z + 12.0 * step(gem, 0.0) + 24.0 * step(g.x, 0.50);
      o.col = select(select(WR_EMERALD, WR_RUBY, g.x < 0.50), WR_GOLD, gem < 0.0);
      o.lead = min(o.lead, abs(g.x - 0.50));
    }
  } else {
    // Roundels, ruby and gold and emerald, in a cobalt border of small wedges.
    let f = wrFold(r, a + WR_TAU / 48.0, 24.0);
    let c = length(f.xy - vec2<f32>(0.852, 0.0)) - 0.080;
    let star = wrFold(length(f.xy - vec2<f32>(0.852, 0.0)), atan2(f.y, f.x - 0.8521), 6.0);
    o.lead = min(min(r - 0.735, abs(1.0 - r)), abs(c));
    if (c < 0.0) {
      let snow = star.x * 0.9 + abs(star.y) * 1.6 - 0.046;
      let k = i32(f.z) % 3;
      o.col = select(select(WR_EMERALD, WR_GOLD, k == 1), WR_RUBY, k == 0);
      o.col = mix(o.col, WR_OPAL, smoothstep(0.004, -0.004, snow) * 0.85);
      o.lead = min(o.lead, abs(snow) * 0.55 + 0.002);
      o.id = 300.0 + f.z;
    } else {
      o.lead = min(o.lead, abs(f.y) + 0.001);
      o.col = WR_COBALT * 0.9;
      o.id = 340.0 + f.z * 4.0 + 2.0 * step(0.0, f.y) + step(0.852, f.x);
    }
  }
  o.dome = smoothstep(0.0, 0.045, o.lead);
  // Hand-made glass: no two panes quite the same strength.
  o.col *= 0.62 + 0.76 * wrHash(vec2<f32>(o.id, 9.0));
  return o;
}

// Colour of the light that gets through at window point p; soft = penumbra.
fn wrThrough(p: vec2<f32>, soft: f32) -> vec3<f32> {
  let r2 = dot(p, p);
  if (r2 > 1.0) { return vec3<f32>(0.0); }
  let q = wrRose(p);
  let lead = smoothstep(0.004 - soft, 0.010 + soft, q.lead);
  let c = q.col * mix(lead, 0.72, clamp(soft * 14.0, 0.0, 0.8)) * smoothstep(1.0, 0.97 - soft, sqrt(r2));
  if (wrSnow > 0.0 || wrRings > 0) { return c * wrOutside(p); }
  return c;
}

// Seeds and reams in the glass: how far a ray through p is pushed aside.
fn wrReam(p: vec2<f32>) -> vec2<f32> {
  let q = p * 7.0;
  return vec2<f32>(wrNoise(q + vec2<f32>(3.1, 0.0)) - wrNoise(q + vec2<f32>(0.0, 8.7)),
                   wrNoise(q.yx + vec2<f32>(17.0, 2.0)) - wrNoise(q.yx + vec2<f32>(5.0, 23.0)));
}

// Bright folds where the pushed rays cross. Three turns of a warped sine web.
fn wrWeb(p: vec2<f32>, t: f32) -> f32 {
  var q = p * 5.6;
  var s = 0.0;
  for (var i = 0; i < 3; i++) {
    let fi = f32(i);
    q += 0.62 * vec2<f32>(sin(q.y * 1.7 + t * 0.21 + fi * 2.1), cos(q.x * 1.5 - t * 0.17 + fi * 1.3));
    s += 1.0 - abs(sin(q.x + q.y * 0.6 + fi));
    q = vec2<f32>(q.x * 0.8 - q.y * 0.6, q.x * 0.6 + q.y * 0.8) * 1.28;
  }
  return pow(clamp(s / 3.0, 0.0, 1.0), 4.0) * 3.4;
}

// Coloured light landing on a surface point.
fn wrLand(pos: vec3<f32>, light: vec3<f32>, seeds: f32, t: f32, sharp: f32) -> vec3<f32> {
  let run = pos.z / light.z;
  let w = pos.xy - light.xy * run - WR_CENTRE;
  if (dot(w, w) > 1.25) { return vec3<f32>(0.0); }
  let push = (wrReam(w) * 0.055 + wrReam(w * 3.7 + 4.0) * 0.040) * seeds * min(run, 2.0);
  let soft = (0.007 + 0.008 * run) * sharp;
  var c: vec3<f32>;
  c.r = wrThrough(w + push * 0.70, soft).r;
  c.g = wrThrough(w + push, soft).g;
  c.b = wrThrough(w + push * 1.42, soft).b;
  let k = vec2<f32>(0.018, 0.010) * seeds;
  let web = vec3<f32>(wrWeb(w - k, t), wrWeb(w, t), wrWeb(w + k, t));
  return c * mix(vec3<f32>(1.0), 0.22 + 1.7 * web, seeds) * (1.0 + 1.5 * wrChime(w));
}

// Ashlar: (joint distance, block id hash, rough).
fn wrStone(q: vec2<f32>, size: vec2<f32>) -> vec3<f32> {
  let row = floor(q.y / size.y);
  let x = q.x / size.x + 0.5 * fract(row * 0.5) * 2.0 * 0.5;
  let cell = vec2<f32>(floor(x), row);
  let f = vec2<f32>(fract(x), fract(q.y / size.y));
  let e = min(f, 1.0 - f) * size;
  let rough = 0.6 * wrNoise(q * 23.0) + 0.4 * wrNoise(q * 61.0);
  return vec3<f32>(min(e.x, e.y), wrHash(cell), rough);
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
  let fit = max(1.0, 1.15 / aspect);
  let asp = vec2<f32>(aspect, 1.0) * fit;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * asp;
  let t = u.config.x;

  let shaftAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let jewel = clamp(u.zoom_params.y, 0.0, 1.0);
  let seeds = clamp(u.zoom_params.z, 0.0, 1.0);
  let haze = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let pointer = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * 2.0 - 1.0;
  let down = u.zoom_config.w > 0.5;

  // ── Eased moon and audio from last frame.
  let s0 = wrState(0);
  let live = abs(s0.y - WR_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.0), clamp(wrState(1), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(2.5, 2.5, 6.0), vec3<f32>(9.0, 9.0, 24.0), bands > s1.xyz)));
  let held = s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 5.0));
  // Steeper light lands nearer the wall, higher on screen: the pool goes where the pointer goes.
  let goal = vec2<f32>(pointer.x * 0.95, -1.22 - 0.45 * pointer.y);
  let swing = select(goal, mix(clamp(s0.zw, vec2<f32>(-2.0), vec2<f32>(2.0)), goal, 1.0 - exp(-dt * 3.2)), live);
  // A cloud's worth of drift keeps the still picture alive.
  let light = vec3<f32>(swing + 0.035 * vec2<f32>(sin(t * 0.17), cos(t * 0.13)), 1.0);
  let lightDir = normalize(light);

  wrTime = t;
  wrSnow = smoothstep(0.03, 0.60, env.y);
  let bevel = clamp(0.95 * smoothstep(0.02, 1.0, held) + 0.75 * smoothstep(0.04, 0.70, env.z), 0.0, 1.3);
  let bank = smoothstep(0.05, 0.80, env.x);

  // ── Camera, standing in the nave.
  let ro = vec3<f32>(0.0, 0.35, 4.9);
  let rd = normalize(vec3<f32>(p.x * WR_FOV, p.y * WR_FOV - WR_DROP, -1.0));
  let pix = WR_FOV * fit / dimsF.y;

  // ── Click chimes, placed on the window plane under the click.
  wrRings = 0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, WR_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start > 0.0 && age >= 0.0 && age < 3.4) {
      let cp = (genRippleUv(ri) - 0.5) * asp;
      let cd = vec2<f32>(cp.x * WR_FOV, cp.y * WR_FOV - WR_DROP);
      // A click on the floor rings the pane that lights that spot; one off the glass rings the
      // nearest point of the rim.
      let reach = min(ro.z, (WR_FLOOR - ro.y) / min(cd.y, -1e-3));
      let on = ro.xy + cd * reach - light.xy * (ro.z - reach) - WR_CENTRE;
      let c = on / max(length(on), 1.0);
      wrRing[wrRings] = vec4<f32>(c, age, smoothstep(0.0, 0.06, age) * exp(-age * 0.9) * (1.0 - smoothstep(2.4, 3.4, age)));
      wrRings += 1;
    }
  }

  // ── What the eye ray meets: back wall, floor, or a column.
  let toWall = ro.z / -rd.z;
  let toFloor = select(1e4, (WR_FLOOR - ro.y) / rd.y, rd.y < -1e-4);
  var hitT = min(toWall, toFloor);
  var kind = select(0, 1, toFloor < toWall);
  var side = 0.0;
  for (var s = -1.0; s < 1.5; s += 2.0) {
    let oc = ro.xz - vec2<f32>(s * WR_COLX, WR_COLZ);
    let a = dot(rd.xz, rd.xz);
    let b = dot(oc, rd.xz);
    // The shaft stands on a wider base.
    let c = dot(oc, oc) - WR_COLR * WR_COLR;
    let dd = b * b - a * c;
    if (dd > 0.0) {
      let tc = (-b - sqrt(dd)) / a;
      if (tc > 0.0 && tc < hitT) {
        hitT = tc;
        kind = 2;
        side = s;
      }
    }
  }
  let pos = ro + rd * hitT;
  let moonGlow = 0.85 + 0.45 * env.y + 0.25 * held;
  let power = (1.2 + 0.7 * env.x + 0.6 * held) * mix(0.55, 1.5, shaftAmt);
  let night = vec3<f32>(0.024, 0.030, 0.056);
  // Coloured light that bounces off the lit flags onto everything near them.
  let pool = pos - vec3<f32>(light.x * 1.45, WR_FLOOR, 1.45);
  let ambient = night + mix(WR_RUBY, WR_COBALT, 0.62) * 0.075 * power / (1.0 + 1.6 * dot(pool, pool));
  var col = vec3<f32>(0.0);
  var cover = 0.0;
  var depth = 0.15;

  if (kind == 0) {
    let w = pos.xy - WR_CENTRE;
    let r = length(w);
    let aa = pix * toWall;
    let st = wrStone(pos.xy + vec2<f32>(0.21, 0.0), vec2<f32>(0.52, 0.26));
    var stone = vec3<f32>(0.42, 0.42, 0.46) * (0.55 + 0.35 * st.y + 0.45 * st.z) * mix(0.35, 1.0, smoothstep(0.002, 0.014, st.x));
    // Moulded surround: three rolls and a hollow, lit by the glass inside them.
    let m = clamp((r - 1.0) / 0.21, 0.0, 1.0);
    let roll = select(0.0, abs(sin(m * 9.4248)), r < 1.21);
    let vous = abs(fract(atan2(w.y, w.x + 1e-5) / WR_TAU * 32.0) - 0.5);
    let ringed = step(r, 1.21);
    stone = mix(stone, vec3<f32>(0.50, 0.49, 0.50) * (0.35 + 0.75 * roll) * mix(1.0, 0.5, smoothstep(0.47, 0.495, vous)), ringed);
    let near = wrThrough(w / max(r, 1e-4) * 0.93, 0.05) + wrThrough(w / max(r, 1e-4) * 0.62, 0.05);
    let spill = near * (0.050 + 0.10 * jewel) * exp(-max(r - 1.0, 0.0) * 5.0) * (0.4 + 0.9 * ringed * roll) * moonGlow;
    col = stone * (ambient * (0.6 + 1.0 * exp(-r * 0.7)) + spill);

    // The glass.
    let inside = smoothstep(1.0 + aa, 1.0 - aa, r);
    if (inside > 0.0) {
      let push = wrReam(w * 1.7) * 0.012 * seeds;
      let q = wrRose(w + push * 0.25);
      let came = smoothstep(0.0055 - aa * 0.5, 0.0055 + aa, q.lead);
      // The moon behind the pane: a wide glow with a bright heart that follows the light.
      let look = max(dot(rd, -lightDir), 0.0);
      let moonAt = w - (-light.xy) * 0.62;
      let moon = 0.62 + 1.5 * exp(-dot(moonAt, moonAt) * 2.2) + 0.5 * pow(look, 6.0);
      let reams = 0.80 + 0.40 * wrNoise(w * vec2<f32>(26.0, 9.0) + q.id) + 0.18 * (wrNoise(w * 70.0) - 0.5);
      let sd = floor(w * 46.0);
      let sh = wrHash(sd + 71.0);
      let so = fract(w * 46.0) - 0.3 - 0.4 * vec2<f32>(sh, wrHash(sd + 19.0));
      let seed = smoothstep(0.16, 0.05, length(so)) * step(0.72, sh) * seeds;
      let chime = wrChime(w);
      let shimmer = 1.0 + 0.10 * sin(t * (0.5 + wrHash(vec2<f32>(q.id, 4.0))) + q.id) + 0.35 * env.z * step(0.7, wrHash(vec2<f32>(q.id, floor(t * 5.0))));
      var pane = q.col * moon * reams * shimmer * (0.42 + 0.95 * jewel) * moonGlow * (0.62 + 0.38 * q.dome);
      pane += (q.col * 0.6 + 0.10) * seed * moon * 0.9;
      pane *= 1.0 + 1.5 * chime;
      if (wrSnow > 0.0 || wrRings > 0) { pane *= wrOutside(w); }
      pane += vec3<f32>(0.9, 0.95, 1.0) * 0.14 * chime * q.dome;
      // Lead cames: dark, with a cold edge toward the moon and solder at the joints.
      let lead = vec3<f32>(0.010, 0.011, 0.015) + vec3<f32>(0.05, 0.05, 0.06) * smoothstep(0.004, 0.0, q.lead) * (0.6 + 1.5 * chime);
      // Stone tracery between the rings.
      let bar = min(min(abs(r - 0.345), abs(r - 0.735)), 1.0 - r);
      let tracery = smoothstep(0.016 + aa, 0.016, bar);
      let glass = mix(lead, pane, came);
      col = mix(col, mix(glass, vec3<f32>(0.030, 0.029, 0.034) * (0.4 + 0.8 * smoothstep(0.016, 0.0, bar)), tracery), inside);
      cover = inside;
    }
    depth = 0.15 + 0.1 * cover;
  } else if (kind == 1) {
    let st = wrStone(pos.xz + vec2<f32>(0.33, 0.1), vec2<f32>(0.66, 0.66));
    let joint = smoothstep(0.003, 0.016, st.x);
    let albedo = vec3<f32>(0.46, 0.44, 0.44) * (0.50 + 0.35 * st.y + 0.45 * st.z) * mix(0.3, 1.0, joint);
    let lit = wrLand(pos, light, seeds, t, 1.0) * power * 1.9 * lightDir.y * -1.0;
    // Worn flags: a dim mirror of the window under the grazing eye.
    let rough = (wrNoise(pos.xz * 9.0) - 0.5) * 0.10 + (st.y - 0.5) * 0.05;
    let up = reflect(rd, normalize(vec3<f32>(rough, 1.0, rough * 0.6)));
    let run = pos.z / max(-up.z, 0.05);
    let img = pos.xy + up.xy * run - WR_CENTRE;
    let fres = 0.03 + 0.55 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 5.0);
    let mirror = wrThrough(img, 0.045) * fres * (0.5 + 0.8 * jewel) * moonGlow * joint;
    col = albedo * (ambient * 1.1 + lit) + mirror;
    if (bevel > 0.0) {
      let bw = pos.xy - light.xy * pos.z - WR_CENTRE;
      col += albedo * wrBevels(bw, 0.004 * pos.z, env.z) * bevel * power * 0.55;
    }
    depth = clamp(0.2 + pos.z / 4.9, 0.0, 1.0);
  } else {
    let nrm = vec3<f32>((pos.x - side * WR_COLX) / WR_COLR, 0.0, (pos.z - WR_COLZ) / WR_COLR);
    let ang = atan2(nrm.x, nrm.z);
    // Clustered shafts, a banded ring and drum joints.
    let flute = abs(sin(ang * 5.0));
    let ring = smoothstep(0.05, 0.03, abs(pos.y - 0.15)) + smoothstep(0.12, 0.10, abs(pos.y - WR_FLOOR - 0.06));
    let rough = 0.6 * wrNoise(vec2<f32>(ang * 5.0, pos.y * 17.0)) + 0.4 * wrNoise(vec2<f32>(ang * 13.0, pos.y * 47.0));
    let drum = abs(fract(pos.y * 1.7) - 0.5) * 2.0;
    let albedo = vec3<f32>(0.44, 0.43, 0.46) * (0.55 + 0.6 * rough) * mix(0.35 + 0.65 * flute, 1.0, clamp(ring, 0.0, 1.0)) * mix(0.5, 1.0, smoothstep(1.0, 0.97, drum));
    let facing = clamp(dot(nrm, -lightDir), 0.0, 1.0);
    let lit = wrLand(pos, light, seeds, t, 1.4) * power * 2.2 * facing;
    // The side toward the window always catches some of its colour.
    let edge = clamp(-side * nrm.x * 0.8 - nrm.z * 0.6, 0.0, 1.0);
    let spill = mix(WR_COBALT, WR_RUBY, 0.35 + 0.25 * sin(pos.y * 3.0)) * 0.035 * edge * jewel * moonGlow;
    col = albedo * (ambient * (0.5 + 0.8 * edge) + lit + spill);
    if (bevel > 0.0) {
      let bw = pos.xy - light.xy * pos.z - WR_CENTRE;
      col += albedo * wrBevels(bw, 0.006 * pos.z, env.z) * bevel * power * 0.70 * facing;
    }
    depth = 0.55;
  }

  // ── Shafts: walk the eye ray through the nave, asking what colour reaches each spot.
  let grain = fract(52.9829189 * fract(dot(vec2<f32>(coord), vec2<f32>(0.06711056, 0.00583715))) + fract(t * 7.13));
  // The light through a round window is a slanted cylinder: solve where the eye ray is in it.
  let wa = ro.xy - light.xy * ro.z - WR_CENTRE;
  let wb = rd.xy - light.xy * rd.z;
  let qa = max(dot(wb, wb), 1e-6);
  let qb = dot(wa, wb);
  let qd = qb * qb - qa * (dot(wa, wa) - 1.0);
  var first = 0.0;
  var stepLen = 0.0;
  if (qd > 0.0) {
    first = max((-qb - sqrt(qd)) / qa, 0.05);
    stepLen = max(min((-qb + sqrt(qd)) / qa, hitT) - first, 0.0) / f32(WR_STEPS);
  }
  var air = vec3<f32>(0.0);
  if (stepLen > 0.0) {
    for (var i = 0; i < WR_STEPS; i++) {
      let q = ro + rd * (first + stepLen * (f32(i) + grain));
      let run = q.z / light.z;
      let w = q.xy - light.xy * run - WR_CENTRE;
      if (dot(w, w) < 1.0) {
        // Incense drifting through the beam.
        let smoke = wrNoise(q.xy * 2.6 + vec2<f32>(q.z * 1.3 + t * 0.07, -t * 0.05)) * 0.65 + wrNoise(q.zy * 5.3 + vec2<f32>(-t * 0.06, t * 0.04)) * 0.35;
        var dens = mix(1.0, 2.3 * smoothstep(0.22, 0.80, smoke), 0.25 + 0.7 * haze);
        if (bank > 0.0) {
          // Incense bank: billows that roll toward the nave, lit by whatever pane is above them.
          let roll = wrNoise(vec2<f32>(q.x * 2.2 + t * 0.05, q.z * 2.0 - t * 0.22)) * 0.65 + wrNoise(vec2<f32>(q.x * 5.1, q.z * 4.6 - t * 0.35) + q.y * 3.0) * 0.35;
          dens += bank * 6.5 * smoothstep(0.30, 0.72, roll) * smoothstep(0.62 * roll + 0.12, 0.0, q.y - WR_FLOOR);
        }
        // Per-pane streaks: the shafts are separate rods of colour, brightest at the glass.
        air += wrThrough(w, 0.012) * dens * exp(-run * 0.30) * (1.0 + 1.4 * wrChime(w));
      }
    }
  }
  // Light scattered forward is brighter when the eye looks up the beam.
  let mu = dot(rd, -lightDir);
  let phase = 0.55 + 0.9 * pow(clamp(mu * 0.5 + 0.5, 0.0, 1.0), 4.0);
  air *= stepLen * phase * power * mix(0.12, 1.0, shaftAmt) * mix(0.45, 1.25, haze);
  // Compress by the strongest channel, so loud music brightens the colours instead of bleaching them.
  air /= 1.0 + 0.95 * max(air.r, max(air.g, air.b));
  let prev = textureLoad(dataTextureC, vec2<i32>(coord.x, max(coord.y, 1)), 0);
  let smoothAir = select(air, mix(clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(4.0)), air, 1.0 - exp(-dt * 8.0)), live);
  col = col * exp(-0.10 * haze * hitT * 0.5) + smoothAir;
  if (bank > 0.0) {
    // Outside the beam the same bank is only a pale layer over the flags, lit by the pool.
    let low = 1.0 - smoothstep(0.0, 0.42, pos.y - WR_FLOOR);
    let sw = pos.xz * vec2<f32>(1.3, 1.0);
    let veil = wrNoise(sw * 1.5 + vec2<f32>(t * 0.05, -t * 0.22)) * 0.6 + wrNoise(sw * 3.9 + vec2<f32>(3.0, -t * 0.33)) * 0.4;
    let mist = bank * low * select(0.35, 1.0, kind == 1) * smoothstep(0.30, 0.75, veil);
    col = mix(col, ambient * 1.35 + col * 0.45, 0.60 * mist);
  }

  // ── Motes that light up only inside a shaft.
  for (var l = 0; l < 2; l++) {
    let fl = f32(l);
    let sc = 15.0 + 12.0 * fl;
    let g = p * sc + vec2<f32>(0.8 * sin(t * 0.11 + p.y * 3.0 + fl), t * (0.10 + 0.05 * fl));
    let id = floor(g);
    let h = wrHash(id + vec2<f32>(fl * 13.0, 2.0));
    let d = length(fract(g) - 0.3 - 0.4 * vec2<f32>(h, wrHash(id + 5.0)));
    let tw = pow(0.5 + 0.5 * sin(t * (0.6 + h) + h * 50.0), 6.0);
    col += (smoothAir * 3.5 + dot(smoothAir, vec3<f32>(0.33)) * 1.5) * smoothstep(0.11, 0.02, d) * step(0.55, h) * tw * (0.6 + 1.6 * env.z) * (0.4 + haze);
  }

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = wrAces(hdr * 0.95);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover * 0.95, 0.30 + 1.9 * lum), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(smoothAir, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), WR_MAGIC, swing);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
