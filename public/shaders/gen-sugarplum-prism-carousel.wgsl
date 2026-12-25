// ═══════════════════════════════════════════════════════════════════
//  Sugarplum Prism Carousel
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): plum caustics (mids: each plum throws an eight-rayed,
//         colour-split caustic on the deck, tight when it rides low, wide when high);
//         spun sugar (held: fine threads wind out from the hem as a gauzy skirt that
//         trails behind the turn and melts away after release); finial beacon (click:
//         the crowning gem throws spectral rays that sweep with the ride over the
//         velvet and light the dust); climbing light (bass: bands of lamp light climb
//         the poles and the candy column)
//  Ideas: eight brilliant-cut sugarplums riding gold poles, each traced through its
//         own facets (entry plane, inner flight, exit plane) with a separate exit ray
//         for red, green and blue; a twelve-sided pagoda canopy of cut glass that
//         turns against the platform and tints whatever is seen through it; the turn
//         is integrated in A, so the pointer steers its speed and not its phase; a
//         prismatic shard burst whose ring lights every facet it passes
//  A packing: rows 1.. = glint halo rgb (raw), .a = coverage. Row 0 = state:
//         0 = (fract time, magic, turn hi, turn lo), 1 = (turns/s, tilt x, tilt z,
//         held), 2 = (eased bass, mids, treble, 0), 3 = (spun sugar 0..1, 0, 0, 0). The turn is split in two so it
//         survives rgba16float.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const SC_TAU: f32 = 6.28318530718;
const SC_MAGIC: f32 = 0.7265625;
const SC_FOV: f32 = 0.68;
const SC_CLICKS: u32 = 4u;
const SC_PIVOT: f32 = 0.72;          // canopy hinge height

const M_GOLD: f32 = 1.0;
const M_GEM: f32 = 2.0;
const M_FLOOR: f32 = 3.0;
const M_CANOPY: f32 = 4.0;
const M_CANDY: f32 = 5.0;
const M_BULB: f32 = 6.0;

var<private> scSpin: f32;            // radians, 0..TAU
var<private> scTilt: mat3x3<f32>;    // world -> canopy (tilt only)
var<private> scTime: f32;

fn scAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn scHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn scState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

fn scRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

fn scRotY(v: vec3<f32>, a: f32) -> vec3<f32> {
  let r = scRot(v.xz, a);
  return vec3<f32>(r.x, v.y, r.y);
}

fn scSpectrum(h: f32) -> vec3<f32> {
  return clamp(0.55 + 0.55 * cos(SC_TAU * (h + vec3<f32>(0.0, 0.33, 0.67))), vec3<f32>(0.0), vec3<f32>(1.2));
}

// Fold the plane into one of n sectors: (out from the axis, sideways, sector index).
fn scFold(v: vec2<f32>, n: f32) -> vec3<f32> {
  let r = length(v);
  let a = select(0.0, atan2(v.y, v.x), r > 1e-5);
  let w = SC_TAU / n;
  let id = round(a / w);
  let b = a - id * w;
  return vec3<f32>(r * cos(b), r * sin(b), id - n * floor(id / n));
}

// The confection's three colours: warm magenta, antique gold, glacial blue.
fn scSugar(i: f32) -> vec3<f32> {
  let k = i32(i + 0.5) % 3;
  if (k == 0) { return vec3<f32>(1.0, 0.16, 0.52); }
  if (k == 1) { return vec3<f32>(1.0, 0.66, 0.20); }
  return vec3<f32>(0.26, 0.70, 1.0);
}

// Brilliant-cut sugarplum: girdle, main and star facets, pavilion, table.
fn scGem(g: vec3<f32>) -> f32 {
  let r = length(g.xz);
  let a = select(0.0, atan2(g.z, g.x), r > 1e-5);
  let w = SC_TAU / 8.0;
  let x = r * cos(a - w * round(a / w));
  let y2 = a + 0.5 * w;
  let x2 = r * cos(y2 - w * round(y2 / w));
  var d = x - 0.25;
  d = max(d, dot(vec2<f32>(x - 0.25, g.y - 0.045), vec2<f32>(0.80, 0.60)));
  d = max(d, dot(vec2<f32>(x2 - 0.235, g.y - 0.085), vec2<f32>(0.53, 0.848)));
  d = max(d, dot(vec2<f32>(x - 0.25, g.y + 0.03), vec2<f32>(0.83, -0.558)));
  d = max(d, dot(vec2<f32>(x2 - 0.18, g.y + 0.16), vec2<f32>(0.905, -0.425)));
  return max(d, g.y - 0.19);
}

fn scGemNormal(g: vec3<f32>) -> vec3<f32> {
  let e = vec2<f32>(1.0, -1.0) * 0.0015;
  return normalize(e.xyy * scGem(g + e.xyy) + e.yyx * scGem(g + e.yyx) + e.yxy * scGem(g + e.yxy) + e.xxx * scGem(g + e.xxx)
                   + vec3<f32>(0.0, 1e-7, 0.0));
}

fn scGemHeight(id: f32) -> f32 {
  return -0.10 + 0.17 * sin(2.0 * scSpin + id * SC_TAU * 0.375);
}

// World -> the frame of the gem in this point's sector; w = turn that undoes it.
fn scGemFrame(p: vec3<f32>) -> vec4<f32> {
  let q = scRot(p.xz, -scSpin);
  let f = scFold(q, 8.0);
  return vec4<f32>(f.x - 1.08, p.y - scGemHeight(f.z), f.y, f.z);
}

fn scCanopyPos(p: vec3<f32>) -> vec3<f32> {
  return scRotY(scTilt * (p - vec3<f32>(0.0, SC_PIVOT, 0.0)), scSpin);
}

// Signed distance to the pagoda roof surface in the folded (out, up) plane.
fn scRoof(x: f32, y: f32) -> f32 {
  let d1 = dot(vec2<f32>(x - 1.66, y), vec2<f32>(0.435, 0.900));
  let d2 = dot(vec2<f32>(x - 0.78, y - 0.425), vec2<f32>(0.685, 0.728));
  return min(d1, d2);
}

fn scMap(p: vec3<f32>, glass: bool) -> vec2<f32> {
  var best = vec2<f32>(1e3, 0.0);

  // ── Turning platform: poles, sugarplums, twisted candy column.
  let q = scRot(p.xz, -scSpin);
  let f8 = scFold(q, 8.0);
  let pole = max(length(vec2<f32>(f8.x - 1.08, f8.y)) - 0.02, abs(p.y + 0.02) - 0.82);
  best = vec2<f32>(pole, M_GOLD);
  let g = vec3<f32>(f8.x - 1.08, p.y - scGemHeight(f8.z), f8.y);
  let gem = scGem(g);
  if (gem < best.x) { best = vec2<f32>(gem, M_GEM); }
  let collar = max(length(g.xz) - 0.07, abs(g.y - 0.215) - 0.028);
  if (collar < best.x) { best = vec2<f32>(collar, M_GOLD); }

  let tw = scRot(q, p.y * 2.6);
  let ang = scFold(tw, 6.0);
  let col = max((ang.x - 0.15) * 0.86, abs(p.y - 0.25) - 1.15);
  if (col < best.x) { best = vec2<f32>(col, M_CANDY); }

  let f16 = scFold(q, 16.0);
  let deck = max(f16.x - 1.62, abs(p.y + 0.95) - 0.10);
  let base = max(f16.x - 1.82, abs(p.y + 1.13) - 0.07);
  let plate = min(deck, base);
  if (plate < best.x) { best = vec2<f32>(plate, M_FLOOR); }
  let trim = min(length(vec2<f32>(f16.x - 1.62, p.y + 0.86)), length(vec2<f32>(f16.x - 1.82, p.y + 1.07))) - 0.024;
  if (trim < best.x) { best = vec2<f32>(trim, M_GOLD); }
  let bulb = length(vec3<f32>(f16.x - 1.645, p.y + 0.965, f16.y)) - 0.042;
  if (bulb < best.x) { best = vec2<f32>(bulb, M_BULB); }

  // ── Canopy, on its own hinge, turning the other way.
  let c = scCanopyPos(p);
  let f = scFold(c.xz, 12.0);
  let roof = scRoof(f.x, c.y);
  let seam = (abs(f.y) - f.x * 0.26795) * 0.966;
  let span = max(-c.y, c.y - 1.05);
  let rib = max(length(vec2<f32>(roof, seam)) - 0.02, span);
  if (rib < best.x) { best = vec2<f32>(rib, M_GOLD); }
  let hem = length(vec2<f32>(f.x - 1.655, c.y - 0.005)) - 0.026;
  if (hem < best.x) { best = vec2<f32>(hem, M_GOLD); }
  let spire = max(length(c.xz) - 0.10 + 0.22 * (c.y - 1.0), abs(c.y - 1.10) - 0.12);
  if (spire < best.x) { best = vec2<f32>(spire, M_GOLD); }
  let star = c - vec3<f32>(0.0, 1.37, 0.0);
  let topGem = (abs(star.x) + abs(star.z) + abs(star.y) * 0.62 - 0.17) * 0.62;
  if (topGem < best.x) { best = vec2<f32>(topGem, M_BULB); }
  if (glass) {
    let sheet = max(abs(roof) - 0.012, span);
    let drop = -0.17 - 0.085 * cos(f.y * 7.24);
    let valance = max(abs(f.x - 1.65) - 0.012, max(c.y, drop - c.y));
    let d = min(sheet, valance);
    if (d < best.x) { best = vec2<f32>(d, M_CANOPY); }
  }
  return best;
}

fn scNormal(p: vec3<f32>, h: f32, glass: bool) -> vec3<f32> {
  let e = vec2<f32>(1.0, -1.0) * h;
  return normalize(e.xyy * scMap(p + e.xyy, glass).x + e.yyx * scMap(p + e.yyx, glass).x
                   + e.yxy * scMap(p + e.yxy, glass).x + e.xxx * scMap(p + e.xxx, glass).x + vec3<f32>(0.0, 1e-7, 0.0));
}

// What the crystal sees: a dark room, three coloured soft boxes, a ring of small lamps.
fn scRoom(r: vec3<f32>) -> vec3<f32> {
  var c = mix(vec3<f32>(0.006, 0.008, 0.030), vec3<f32>(0.022, 0.030, 0.085), smoothstep(-0.6, 0.9, r.y));
  let b1 = smoothstep(0.86, 0.93, dot(r, vec3<f32>(-0.62, 0.55, 0.56)));
  let b2 = smoothstep(0.88, 0.94, dot(r, vec3<f32>(0.76, 0.30, 0.576)));
  let b3 = smoothstep(0.85, 0.93, dot(r, vec3<f32>(0.52, 0.78, -0.348)));
  let b4 = smoothstep(0.90, 0.95, dot(r, vec3<f32>(-0.70, -0.28, -0.657)));
  c += vec3<f32>(1.0, 0.86, 0.66) * 2.6 * b1 + vec3<f32>(0.34, 0.66, 1.0) * 2.0 * b2;
  c += vec3<f32>(1.0, 0.24, 0.56) * 1.7 * b3 + vec3<f32>(1.0, 0.62, 0.22) * 1.5 * b4;
  let a = select(0.0, atan2(r.z, r.x), abs(r.x) + abs(r.z) > 1e-5) * 18.0 / SC_TAU;
  let l = vec2<f32>(a - round(a), (r.y + 0.12) * 4.0);
  c += vec3<f32>(1.0, 0.74, 0.40) * 3.0 * exp(-dot(l, l) * 34.0);
  return c;
}

// Same room, one lookup per colour.
fn scRoomSplit(r: vec3<f32>, g: vec3<f32>, b: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(scRoom(r).r, scRoom(g).g, scRoom(b).b);
}

fn scOr(v: vec3<f32>, other: vec3<f32>) -> vec3<f32> {
  return select(other, v, dot(v, v) > 1e-6);
}

// Midnight velvet: broad soft folds, and the glow the carousel throws on them.
fn scVelvet(p: vec2<f32>, glow: f32) -> vec3<f32> {
  let u1 = p.x * 5.2 + 0.7 * sin(p.y * 1.9 + p.x * 1.4) + 0.3 * sin(p.y * 4.7);
  let fold = 0.5 + 0.5 * sin(u1 * 2.2 + 0.8 * sin(u1 * 0.7));
  let sheen = pow(fold, 5.0);
  var c = vec3<f32>(0.0022, 0.0026, 0.011) + vec3<f32>(0.0045, 0.0055, 0.022) * fold + vec3<f32>(0.007, 0.007, 0.026) * sheen;
  let d = p - vec2<f32>(0.0, -0.02);
  let halo = exp(-dot(d, d) * 5.0);
  c += (vec3<f32>(0.030, 0.007, 0.024) + vec3<f32>(0.010, 0.006, 0.0) * fold) * halo * (0.5 + 0.6 * fold) * glow;
  return c;
}

struct Hit {
  t: f32,
  mat: f32,
  near: f32,
}

fn scMarch(ro: vec3<f32>, rd: vec3<f32>, start: f32, stop: f32, steps: i32, pix: f32, glass: bool) -> Hit {
  var h = Hit(start, 0.0, 1e3);
  for (var i = 0; i < steps; i++) {
    let m = scMap(ro + rd * h.t, glass);
    h.near = min(h.near, m.x / (pix * h.t));
    if (m.x < pix * h.t * 0.6) {
      h.mat = m.y;
      break;
    }
    h.t += max(m.x * 0.82, 0.003);
    if (h.t > stop) { break; }
  }
  return h;
}

// Climbing light: bands that rise from the deck lamps, one pole a little behind the next.
fn scClimb(y: f32, lag: f32, bass: f32) -> f32 {
  let s = 0.5 + 0.5 * cos(SC_TAU * (y * 0.95 - scTime * 0.60 + lag));
  return smoothstep(0.04, 0.70, bass) * s * s * s * s * s * s;
}

// Plum caustic on the deck: q = deck point in the platform's frame.
fn scCaustic(q: vec2<f32>, split: f32) -> vec3<f32> {
  let f = scFold(q, 8.0);
  let v = vec2<f32>(f.x - 1.08, f.y);
  let high = clamp((scGemHeight(f.z) + 0.27) / 0.34, 0.0, 1.0);
  let r = length(v);
  let a = select(0.0, atan2(v.y, v.x), r > 1e-5);
  let size = mix(0.13, 0.27, high) * vec3<f32>(0.90, 1.0, 1.12) / vec3<f32>(1.0 + 0.25 * split, 1.0, 1.0 - 0.20 * split);
  let k = vec3<f32>(r) / size;
  let rays = 0.5 + 0.5 * cos(8.0 * a);
  let ring = (k - 0.78 - 0.16 * rays) * 7.5;
  let c = exp(-ring * ring) * (0.55 + 0.9 * rays) + exp(-k * k * 14.0) * 1.1 + rays * rays * rays * rays * exp(-k * 2.4) * smoothstep(vec3<f32>(1.5), vec3<f32>(0.9), k) * 0.7;
  return c * mix(vec3<f32>(1.0), scSugar(f.z), 0.70) * mix(1.25, 0.62, high);
}

// Spun sugar on one turning shell below the hem. Returns colour and cover.
fn scFloss(ro: vec3<f32>, rd: vec3<f32>, wound: f32, vel: f32, stop: f32, pix: f32) -> vec4<f32> {
  var sum = vec4<f32>(0.0);
  for (var s = 0; s < 3; s++) {
    let fs = f32(s);
    let rad = 1.70 + (0.10 + 0.17 * fs) * wound;
    let a = dot(rd.xz, rd.xz);
    let b = dot(ro.xz, rd.xz);
    let disc = b * b - a * (dot(ro.xz, ro.xz) - rad * rad);
    if (disc <= 0.0) { continue; }
    for (var side = -1.0; side < 1.5; side += 2.0) {
      let tt = (-b + side * sqrt(disc)) / a;
      if (tt <= 0.0 || tt > stop) { continue; }
      let pos = ro + rd * tt;
      let drop = (0.70 - 0.05 * fs - pos.y) / (0.12 + 0.66 * wound);
      if (drop < 0.0 || drop > 1.35) { continue; }
      // Threads turn with the canopy and lag behind it the further they hang.
      let ang = atan2(pos.z, pos.x) + scSpin + clamp(vel * 5.0, -0.9, 0.9) * drop * drop + 0.05 * sin(scTime * 0.9 + drop * 3.0);
      let end = 0.80 + 0.16 * sin(ang * 5.0 + fs * 2.0) + 0.10 * sin(ang * 13.0 + fs);
      let cnt = 44.0 + 18.0 * fs;
      let lace = ang * cnt / SC_TAU + 0.8 * sin(drop * 3.0 + ang * 3.0 + fs * 2.0) + 0.25 * sin(drop * 9.0 + ang * 7.0 + fs * 3.0);
      let face = max(abs(dot(rd.xz, pos.xz)) / rad, 0.12);
      let dv = pix * tt * cnt / (SC_TAU * rad) / face;
      let thin = 0.07 + dv;
      let thread = smoothstep(thin, 0.0, abs(fract(lace) - 0.5)) * min(0.13 / thin, 1.0);
      let id = floor(lace);
      let have = smoothstep(end, end - 0.30, drop) * smoothstep(0.0, 0.06, drop);
      let k = have * (thread * 0.75 + 0.05) * smoothstep(0.0, 0.25, wound);
      let tint = mix(vec3<f32>(1.0, 0.86, 0.80), scSugar(floor((ang + 20.0 * SC_TAU) / SC_TAU * 12.0)), 0.48);
      let spark = step(0.86, fract(id * 0.618 + floor(drop * 9.0) * 0.37)) * (0.5 + 0.5 * sin(scTime * 2.0 + id));
      sum += vec4<f32>(tint * (0.34 + 0.30 * drop + 0.9 * spark) * k, k);
    }
  }
  return sum;
}

struct Lit {
  col: vec3<f32>,
  glint: vec3<f32>,
}

// Solid parts of the ride. `flash` is the click ring passing this pixel.
fn scShade(pos: vec3<f32>, rd: vec3<f32>, mat: f32, pix: f32, split: f32, flash: f32, env: vec3<f32>) -> Lit {
  let key = vec3<f32>(-0.55, 0.62, 0.56);
  let cold = vec3<f32>(0.80, 0.25, 0.55);
  var o = Lit(vec3<f32>(0.0), vec3<f32>(0.0));

  if (mat == M_GEM) {
    // Work in the gem's own frame, where the facets are planes.
    let fr = scGemFrame(pos);
    let turn = scSpin + fr.w * SC_TAU / 8.0;
    let g = fr.xyz;
    let v = scRotY(rd, -turn);
    let n = scGemNormal(g);
    let ndv = clamp(-dot(n, v), 0.0, 1.0);
    let fres = 0.05 + 0.95 * pow(1.0 - ndv, 5.0);
    let tint = scSugar(fr.w);
    var dir = scOr(refract(v, n, 0.64), v);
    var at = g + dir * 0.012;
    var path = 0.0;
    var light = vec3<f32>(0.0);
    var weight = 0.85;
    // Two inner flights: some light leaves at each wall, the rest is folded back in.
    for (var b = 0; b < 2; b++) {
      for (var i = 0; i < 9; i++) {
        let d = -scGem(at);
        if (d < 0.001) { break; }
        at += dir * d;
        path += d;
      }
      let nn = -scGemNormal(at);
      let er = refract(dir, nn, 1.50 - 0.16 * split);
      let eg = refract(dir, nn, 1.50);
      let eb = refract(dir, nn, 1.50 + 0.16 * split);
      let back = reflect(dir, nn);
      let out = scRoomSplit(scRotY(scOr(er, back), turn), scRotY(scOr(eg, back), turn), scRotY(scOr(eb, back), turn));
      light += out * weight * exp(-(vec3<f32>(1.0) - tint) * path * 5.5);
      weight *= 0.55;
      dir = back;
      at += dir * 0.012;
    }
    let refl = scRoom(reflect(rd, scRotY(n, turn)));
    let inner = tint * (0.09 + 0.10 * env.y) * (0.5 + 0.5 * n.y + 0.4 * ndv);
    o.col = light * (1.15 + 0.5 * env.z) + refl * fres * 1.3 + inner;
    o.col += (tint * 0.8 + scSpectrum(n.x * 0.9 + n.y * 1.3) * 0.6) * flash;
    o.glint = max(o.col - vec3<f32>(0.85), vec3<f32>(0.0)) * (0.45 + 0.6 * env.z);
    return o;
  }

  let n = scNormal(pos, max(pix * 5.0, 0.002), false);
  let ndv = clamp(-dot(n, rd), 0.0, 1.0);
  let occ = clamp(0.25 + scMap(pos + n * 0.16, false).x * 5.0, 0.0, 1.0);
  let dif = clamp(dot(n, key), 0.0, 1.0);
  let rim = clamp(dot(n, cold), 0.0, 1.0);
  let mirror = scRoom(reflect(rd, n));
  if (mat == M_GOLD) {
    let gold = vec3<f32>(1.0, 0.64, 0.24);
    o.col = gold * (0.045 + 0.24 * dif + mirror * (0.62 + 0.5 * pow(1.0 - ndv, 4.0))) * occ + vec3<f32>(0.10, 0.18, 0.30) * rim * 0.25;
    if (env.x > 0.04) {
      let f = scFold(scRot(pos.xz, -scSpin), 8.0);
      let on = step(length(vec2<f32>(f.x - 1.08, f.y)), 0.032) * step(pos.y, 0.80);
      let lit = scClimb(pos.y, f.z * 0.25, env.x) * on;
      o.col += vec3<f32>(1.0, 0.70, 0.34) * lit * 2.4;
      o.glint += vec3<f32>(1.0, 0.62, 0.28) * lit * 0.55;
    }
  } else if (mat == M_BULB) {
    let warm = select(vec3<f32>(1.0, 0.62, 0.26), vec3<f32>(0.75, 0.90, 1.0), pos.y > 1.0);
    let id = scFold(scRot(pos.xz, -scSpin), 16.0).z;
    let chase = 0.55 + 0.45 * cos(id * SC_TAU * 0.25 - scSpin * 4.0);
    o.col = warm * (0.8 + 1.5 * chase + 1.4 * env.x) * (0.45 + 0.7 * ndv) + mirror * 0.3 + warm * flash;
    o.glint = warm * (0.30 + 0.35 * chase + 0.5 * env.x);
  } else if (mat == M_CANDY) {
    // Pulled-sugar column: magenta, cream and a hair of blue wound around it.
    let q = scRot(scRot(pos.xz, -scSpin), pos.y * 1.1);
    let s = fract(select(0.0, atan2(q.y, q.x), length(q) > 1e-4) / SC_TAU * 3.0 + pos.y * 1.6);
    var c = vec3<f32>(0.86, 0.78, 0.70);
    c = mix(c, vec3<f32>(0.82, 0.05, 0.30), smoothstep(0.0, 0.03, s) * smoothstep(0.42, 0.39, s));
    c = mix(c, vec3<f32>(0.10, 0.42, 0.78), smoothstep(0.62, 0.64, s) * smoothstep(0.73, 0.71, s));
    o.col = c * (0.05 + 0.5 * dif + 0.16 * rim + 0.10 * env.y) * occ + mirror * (0.06 + 0.7 * pow(1.0 - ndv, 5.0));
    if (env.x > 0.04) {
      let lit = scClimb(pos.y, 0.5, env.x);
      o.col += (c * 1.1 + vec3<f32>(0.40, 0.24, 0.10)) * lit * (0.4 + 0.6 * ndv);
      o.glint += c * lit * 0.22;
    }
  } else {
    // Sugar-glass deck: wedge tiles, sanded with crystals, mirroring the ride.
    let q = scRot(pos.xz, -scSpin);
    let f = scFold(q, 16.0);
    let ring = f.x * 4.2;
    let line = min(abs(ring - round(ring)) / 4.2, abs(abs(f.y) - f.x * 0.1989));
    let inlay = smoothstep(0.016, 0.006, line) * step(0.6, n.y);
    let tile = scSugar(f.z + floor(ring + 0.5));
    let sand = scHash(floor(q * 90.0));
    let sparkle = pow(sand, 40.0) * step(0.6, n.y);
    var c = mix(tile * vec3<f32>(0.16, 0.13, 0.18), vec3<f32>(0.55, 0.34, 0.12), inlay);
    let r = reflect(rd, n);
    var seen = mirror * 0.45;
    if (n.y > 0.6) {
      // A short look along the mirror ray picks up the poles and plums above.
      let m = scMarch(pos + n * 0.02, r, 0.02, 1.8, 22, pix * 4.0, false);
      if (m.mat > 0.5) {
        let at = pos + r * m.t;
        let id = scFold(scRot(at.xz, -scSpin), 8.0).z;
        let base = select(vec3<f32>(0.75, 0.46, 0.17), scSugar(id) * 0.9, m.mat == M_GEM);
        seen = base * (0.28 + 0.25 * env.y);
      }
    }
    o.col = c * (0.10 + 0.75 * dif * occ + 0.25 * rim) + seen * (0.14 + 0.86 * pow(1.0 - ndv, 4.0)) * mix(0.5, 1.0, occ);
    o.col += tile * sparkle * (0.7 + 1.5 * env.z) + tile * flash * 0.25;
    o.glint = tile * sparkle * 0.25;
    let thrown = smoothstep(0.03, 0.55, env.y);
    if (thrown > 0.0 && n.y > 0.6) {
      let ca = scCaustic(q, split) * thrown * (0.7 + 0.5 * min(env.y, 1.2));
      o.col += ca * (0.55 + 0.45 * c);
      o.glint += ca * 0.10;
    }
  }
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
  let fit = max(1.0, 1.12 / aspect);          // keep the whole ride in view when narrow
  let scr = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);
  let p = scr * fit;
  let t = u.config.x;

  let spinAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let split = clamp(u.zoom_params.y, 0.0, 1.0);
  let cut = clamp(u.zoom_params.z, 0.0, 1.0);
  let dust = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let pointer = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) * 2.0 - 1.0;
  let down = u.zoom_config.w > 0.5;

  // ── Ride state from last frame. Every pixel does the same small sum.
  let s0 = scState(0);
  let live = abs(s0.y - SC_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s1 = select(vec4<f32>(0.04, 0.0, 0.0, 0.0), clamp(scState(1), vec4<f32>(-2.0), vec4<f32>(2.0)), live);
  let s2 = select(vec4<f32>(0.0), clamp(scState(2), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s2.xyz + (bands - s2.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 6.0), vec3<f32>(11.0, 11.0, 26.0), bands > s2.xyz)));
  let held = s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 6.0));
  // Turns per second: a slow waltz, plus the pointer's pull left or right, plus bass.
  let steer = pointer.x * mix(0.06, 0.20, spinAmt) * (1.0 + 1.1 * held);
  let waltz = mix(0.004, 0.075, spinAmt);
  let goal = (waltz + steer) * (1.0 + 0.8 * env.x);
  let vel = s1.x + (goal - s1.x) * (1.0 - exp(-dt * 2.2));
  let tiltGoal = vec2<f32>(-pointer.y, -pointer.x) * mix(0.13, 0.20, held);
  let tilt = s1.yz + (tiltGoal - s1.yz) * (1.0 - exp(-dt * 4.0));
  let turn = fract(select(0.06, s0.z + s0.w, live) + vel * dt + 1.0);
  scSpin = turn * SC_TAU;
  scTime = t;
  // Spun sugar is wound while the pointer is held, and melts once it is let go.
  let was = select(0.0, clamp(scState(3).x, 0.0, 1.0), live);
  var floss = max(was * exp(-dt * 0.45) - 0.05 * dt, 0.0);
  if (down && live) { floss = was + (1.0 - was) * (1.0 - exp(-dt * 0.9)); }
  let cx = cos(tilt.x);
  let sx = sin(tilt.x);
  let cz = cos(tilt.y);
  let sz = sin(tilt.y);
  scTilt = mat3x3<f32>(vec3<f32>(cz, sz, 0.0), vec3<f32>(-sz, cz, 0.0), vec3<f32>(0.0, 0.0, 1.0))
         * mat3x3<f32>(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(0.0, cx, sx), vec3<f32>(0.0, -sx, cx));

  // ── Click bursts: a prismatic ring, and shards flung out of it.
  var flash = 0.0;
  var burst = vec3<f32>(0.0);
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, SC_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.6) { continue; }
    let d = scr - (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    let r = length(d);
    let fade = 1.0 - smoothstep(0.7, 2.6, age);
    let front = 0.62 * (1.0 - exp(-age * 1.9));
    let w = 0.010 + 0.016 * age;
    let off = (vec3<f32>(r - front) - vec3<f32>(0.012, 0.0, -0.012) * (0.4 + 1.8 * split)) / w;
    burst += exp(-off * off) * fade * fade * 0.16;
    let g = (r - front) / 0.075;
    flash += exp(-g * g) * fade;
    let fall = d + vec2<f32>(0.0, 0.10 * age * age);
    let fr = length(fall);
    let a = select(0.0, atan2(fall.y, fall.x), fr > 1e-4) / SC_TAU;
    for (var k = 0; k < 2; k++) {
      let cnt = 19.0 + 12.0 * f32(k);
      let id = round(a * cnt);
      let idw = id - cnt * floor(id / cnt);
      let h = scHash(vec2<f32>(idw + 40.0 * f32(k), fract(start) * 97.0));
      let h2 = scHash(vec2<f32>(idw + 7.5, h * 31.0));
      let reach = (0.12 + 0.62 * h) * (1.0 - exp(-age * (1.6 + 1.5 * h2)));
      let q = vec2<f32>((fr - reach) / (0.010 + 0.020 * exp(-age * 3.0)), sin((a - id / cnt) * SC_TAU) * fr / 0.0042);
      let tw = 0.45 + 0.55 * cos(age * (11.0 + 9.0 * h2) + h * 40.0);
      burst += scSpectrum(h2 + 0.3 * h) * exp(-dot(q, q)) * tw * fade * 1.9;
    }
  }
  flash = min(flash, 1.4) * 0.6;

  // ── The ride.
  let ro = vec3<f32>(0.0, 1.05, 6.3);
  let fwd = normalize(vec3<f32>(0.0, 0.20, 0.0) - ro);
  let up = normalize(vec3<f32>(0.0, 1.0, 0.0) - fwd * fwd.y);
  let rd = normalize(fwd + vec3<f32>(p.x * SC_FOV, 0.0, 0.0) + up * p.y * SC_FOV);
  let pix = SC_FOV * fit / dimsF.y;
  let back = scVelvet(p, 1.0 + 0.7 * env.x);
  var col = back;
  var glint = vec3<f32>(0.0);
  var cover = 0.0;
  var depth = 0.03;
  var solidAt = 1e3;
  let oc = ro - vec3<f32>(0.0, 0.42, 0.0);
  let bq = dot(oc, rd);
  let disc = bq * bq - (dot(oc, oc) - 2.45 * 2.45);
  if (disc > 0.0) {
    let sq = sqrt(disc);
    let stop = -bq + sq;
    let h = scMarch(ro, rd, max(-bq - sq, 0.1), stop, 76, pix, true);
    if (h.mat > 0.5) {
      let pos = ro + rd * h.t;
      cover = 1.0;
      solidAt = h.t;
      depth = clamp(1.0 - (h.t - 3.8) / 5.2, 0.08, 1.0);
      if (h.mat == M_CANOPY) {
        // Canopy glass: a flat pane, its cut facets, and the ride seen through both.
        var nrm = scNormal(pos, 0.0018, true);
        if (dot(nrm, rd) > 0.0) { nrm = -nrm; }
        let c = scCanopyPos(pos);
        let f = scFold(c.xz, 12.0);
        let tint = scSugar(f.z);
        let cells = mix(3.0, 9.0, cut);
        let g = vec2<f32>(f.y, length(vec2<f32>(1.66 - f.x, c.y))) * cells;
        let sk = vec2<f32>(g.x + g.y * 0.5, g.y);
        let cell = floor(sk);
        let fr = fract(sk);
        let upper = step(1.0, fr.x + fr.y);
        let key = vec2<f32>(cell.x + 0.5 * upper + f.z * 31.0, cell.y);
        let bend = vec3<f32>(scHash(key), scHash(key + 13.0), scHash(key + 29.0)) - 0.5;
        let nc = normalize(nrm + bend * mix(0.10, 0.62, cut));
        let ev = min(min(fr.x, fr.y), abs(1.0 - fr.x - fr.y));
        let groove = smoothstep(0.07, 0.0, ev) * mix(0.25, 1.0, cut);
        let k = 0.05 + 0.30 * split;
        let split3 = scRoomSplit(scOr(refract(rd, nc, 0.69 - k * 0.5), rd), scOr(refract(rd, nc, 0.69), rd), scOr(refract(rd, nc, 0.69 + k * 0.5), rd));
        let ndv = clamp(-dot(nc, rd), 0.0, 1.0);
        let mirror = scRoom(reflect(rd, nc));
        let bent = normalize(rd + (nrm - nc) * 0.10);
        let h2 = scMarch(pos, bent, 0.05, stop - h.t, 58, pix, false);
        var behind = back * 1.5;
        if (h2.mat > 0.5) {
          let l = scShade(pos + bent * h2.t, bent, h2.mat, pix, split, flash, env);
          behind = l.col;
          glint += l.glint * tint * 0.4;
        }
        let body = mix(vec3<f32>(1.0), tint, 0.72);
        var glass = behind * body * 0.86 + split3 * body * (0.34 + 0.25 * env.z) + mirror * (0.05 + 0.95 * pow(1.0 - ndv, 5.0));
        glass += tint * (0.020 + 0.05 * env.y) + mix(tint, vec3<f32>(1.0), 0.5) * groove * 0.10;
        glass += (tint * 0.55 + scSpectrum(scHash(key + 5.0)) * 0.7) * flash * (0.35 + 0.65 * scHash(key + 3.0));
        col = glass;
        glint += max(glass - vec3<f32>(0.8), vec3<f32>(0.0)) * (0.35 + 0.6 * env.z);
      } else {
        let l = scShade(pos, rd, h.mat, pix, split, flash, env);
        col = l.col;
        glint = l.glint;
      }
    } else {
      cover = clamp(1.0 - h.near, 0.0, 1.0) * 0.5;
      col = mix(back, vec3<f32>(0.05, 0.04, 0.07), cover);
    }
  }

  if (floss > 0.0) {
    let spun = scFloss(ro, rd, floss, vel, solidAt, pix);
    let veil = 1.0 - exp(-spun.w * 0.75);
    col = col * (1.0 - 0.60 * veil) + spun.rgb * (1.0 + 0.35 * env.z);
    glint += max(spun.rgb - vec3<f32>(0.45), vec3<f32>(0.0)) * 0.4;
    cover = max(cover, veil * 0.7);
  }

  // Finial beacon: the crowning gem catches the burst and throws seven spectral rays.
  var beacon = vec3<f32>(0.0);
  for (var i = 0u; i < min(n, SC_CLICKS); i++) {
    let start = u.ripples[n - 1u - i].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.10 || age > 3.6) { continue; }
    let crown = vec3<f32>(0.0, SC_PIVOT, 0.0) + vec3<f32>(0.0, 1.37, 0.0) * scTilt - ro;
    let away = max(dot(crown, fwd), 0.1) * SC_FOV;
    let d = p - vec2<f32>(crown.x, dot(crown, up)) / away;
    // The fan turns with the ride, plus a sweep of its own so it moves when the ride rests.
    let f = scFold(scRot(d, scSpin - (age - 0.10) * 0.22), 7.0);
    let wide1 = 0.008 + 0.075 * max(f.x, 0.0);
    let y = f.y / wide1;
    let front = smoothstep(0.0, 0.10, (age - 0.10) * 1.9 - f.x);
    let fade = smoothstep(0.10, 0.25, age) * (1.0 - smoothstep(1.4, 3.6, age));
    let body = exp(-y * y * 1.1) * exp(-f.x * 1.5) * front * fade * step(0.0, f.x);
    let gap = mix(0.25, 0.62, split);
    let hue = vec3<f32>(exp(-(y + gap) * (y + gap) * 2.6), exp(-y * y * 2.6), exp(-(y - gap) * (y - gap) * 2.6));
    beacon += hue * body + vec3<f32>(1.0, 0.95, 0.9) * exp(-dot(d, d) * 900.0) * fade * 0.8;
  }
  beacon = min(beacon, vec3<f32>(1.6));

  // ── Sugar-crystal dust: hexagonal grains tumbling around the ride.
  var motes = vec3<f32>(0.0);
  for (var l = 0; l < 4; l++) {
    let fl = f32(l);
    let sc = 7.0 + 5.5 * fl;
    let g = p * sc + vec2<f32>(0.6 * sin(t * 0.13 + fl * 2.0 + p.y * 2.2), t * (0.11 + 0.05 * fl) + 3.7 * fl);
    let id = floor(g);
    let h = scHash(id + vec2<f32>(fl * 17.0, 3.0));
    if (h > 0.18 + 0.62 * dust) { continue; }
    let h2 = scHash(id + vec2<f32>(5.0, fl * 23.0));
    let h3 = scHash(id + vec2<f32>(11.0, fl * 7.0));
    let c = 0.25 + 0.5 * vec2<f32>(h2, h3) + 0.10 * vec2<f32>(sin(t * 0.5 + h2 * 30.0), cos(t * 0.4 + h3 * 30.0));
    let q = scRot(fract(g) - c, t * (h2 - 0.5) + h3 * 6.0);
    let aq = abs(q);
    let hex = max(aq.x * 0.866 + aq.y * 0.5, aq.y);
    let size = 0.045 + 0.075 * h3 * h3;
    let grain = smoothstep(size, size * 0.55, hex);
    let turnFace = pow(0.5 + 0.5 * cos(t * (0.7 + 1.3 * h2) + h3 * 40.0), 14.0);
    let star = exp(-aq.x * 60.0 - aq.y * 14.0) + exp(-aq.y * 60.0 - aq.x * 14.0);
    let hue = mix(scSugar(floor(h2 * 3.0)), scSpectrum(h3 + 0.12 * sin(t + h2 * 9.0)), 0.25 + 0.6 * split);
    let near = 0.35 + 1.0 * exp(-dot(p, p) * 3.0);
    motes += mix(vec3<f32>(0.8, 0.85, 1.0), hue, 0.7) * near
           * (grain * (0.10 + 0.16 * smoothstep(size * 0.3, size, hex)) + (grain * 0.9 + star * 0.4) * turnFace * (0.7 + 1.6 * env.z)) * (0.35 + 0.85 * dust);
  }
  let lamp = max(beacon.r, max(beacon.g, beacon.b));
  if (lamp > 0.0) {
    // Behind the ride the beam lies on the velvet; its folds and the dust show it.
    col += beacon * mix(0.13 + 3.0 * back.b, 0.05, cover);
    motes *= 1.0 + 2.6 * beacon;
  }
  col += motes * mix(1.0, 0.55, cover) + burst;
  glint += motes * 0.10 + burst * 0.22;

  // ── Glint halo: highlights spread a little and fade, kept in A.
  let wide = max(i32(round(dimsF.y / 190.0)), 1);
  var halo = vec3<f32>(0.0);
  if (live) {
    let lo = vec2<i32>(0, 1);
    let hi = dimsI - 1;
    var ring = textureLoad(dataTextureC, clamp(coord + vec2<i32>(wide, 0), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord - vec2<i32>(wide, 0), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, wide), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord - vec2<i32>(0, wide), lo, hi), 0).rgb;
    let own = textureLoad(dataTextureC, clamp(coord, lo, hi), 0).rgb;
    halo = clamp(mix(own, ring * 0.25, 0.75), vec3<f32>(0.0), vec3<f32>(4.0)) * exp(-dt * 7.0);
  }
  halo = clamp(halo + min(glint, vec3<f32>(2.5)) * min(dt * 9.0, 0.3), vec3<f32>(0.0), vec3<f32>(4.0));
  col += halo * 0.75;

  // ── Display.
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = scAces(hdr * 0.85);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover * 0.96, 0.22 + 1.7 * lum), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(halo, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      let hiTurn = floor(turn * 64.0) / 64.0;
      stored = vec4<f32>(fract(t), SC_MAGIC, hiTurn, turn - hiTurn);
    } else if (coord.x == 1) {
      stored = vec4<f32>(vel, tilt, held);
    } else if (coord.x == 2) {
      stored = vec4<f32>(env, 0.0);
    } else if (coord.x == 3) {
      stored = vec4<f32>(floss, 0.0, 0.0, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
