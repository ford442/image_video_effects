// ═══════════════════════════════════════════════════════════════════
//  Tree Box Houses
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day, bridge idea)
//  Ideas: a wall of wooden shadow boxes seen in true perspective; a tree
//         and a little lit house in every box, some up in the branches;
//         one slider walks the seasons from blossom to snow; string
//         lights on the frames; a click lights a house up
//         second pass: hearth flare (mids, click) rims the foliage that
//         faces the window; the held pointer winds the drifting motes
//         into an eddy; a click passes a lantern pulse to nearby boxes
//  A packing: display RGBA (not read back)
// ═══════════════════════════════════════════════════════════════════
//
//  A wall of wooden display boxes at night. Every box is a tiny
//  diorama: a painted night sky on the back, a floor of grass or snow,
//  a tree, and a little house with warm windows, either nestled at the
//  foot of the tree or built up in its branches with a ladder. The boxes
//  are real boxes: you look into each one from where the pointer is, so
//  the inner walls and floor shift as you move, and the tree and house
//  stand out from the back wall.
//
//  Sliders:
//    p1 Boxes    how many boxes: two across at 0, six across at 1
//    p2 Lights   window glow, fairy lights in the trees and string
//                lights on the frames (all dark at 0)
//    p3 Season   blossom at 0, summer at 0.35, autumn at 0.65, snow at 1,
//                with petals, fireflies, leaves or snow drifting inside
//    p4 Depth    how deep the boxes are, from shallow trays to deep cubbies
//
//  Pointer: you look into the boxes from where the pointer is. A click
//  on a box lights its house up, puffs the chimney and shakes the tree.
//  Audio: bass sways the trees, mids flicker the hearths, treble
//  twinkles the fairy lights. Every audio term is a bounded offset.
//  Holding the pointer stirs the snow, petals, leaves or fireflies of the
//  box under it. A click also warms the neighbouring boxes, each a moment
//  later and dimmer, without shaking them.
//
//  Screen space below is `scr` (y = 0 at the top). This is a pure
//  generator, so storage row 0 is shown at the bottom and `scr` flips
//  the storage uv. Inside a box, coordinates are y-up.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.2831853;
const FRAME: f32 = 0.06;

fn tbHash(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn tbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = tbHash(i);
  let b = tbHash(i + vec2<f32>(1.0, 0.0));
  let c = tbHash(i + vec2<f32>(0.0, 1.0));
  let d = tbHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn tbLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn tbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sdBox(p: vec2<f32>, b: vec2<f32>) -> f32 {
  let d = abs(p) - b;
  return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

// Isosceles triangle, apex up at (0, h), base half-width w at y = 0.
fn sdTri(p0: vec2<f32>, w: f32, h: f32) -> f32 {
  let p = vec2<f32>(abs(p0.x), p0.y);
  let e = normalize(vec2<f32>(h, w));
  let side = dot(p - vec2<f32>(0.0, h), e);
  return max(side, -p.y);
}

fn cover(d: f32, px: f32) -> f32 {
  return smoothstep(px, -px, d);
}

// Season palette. s: 0 blossom, 0.35 summer, 0.65 autumn, 1 winter.
fn leafColor(s: f32, h: f32) -> vec3<f32> {
  let blossom = mix(vec3<f32>(0.95, 0.6, 0.72), vec3<f32>(0.98, 0.85, 0.88), h);
  let summer = mix(vec3<f32>(0.12, 0.36, 0.1), vec3<f32>(0.22, 0.48, 0.14), h);
  let autumn = mix(vec3<f32>(0.85, 0.32, 0.06), vec3<f32>(0.95, 0.62, 0.12), h);
  let bare = vec3<f32>(0.16, 0.1, 0.06);
  var c = mix(blossom, summer, smoothstep(0.1, 0.3, s));
  c = mix(c, autumn, smoothstep(0.45, 0.62, s));
  return mix(c, bare, smoothstep(0.78, 0.92, s));
}

fn groundColor(s: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.2, 0.4, 0.14), vec3<f32>(0.16, 0.34, 0.1), smoothstep(0.1, 0.35, s));
  c = mix(c, vec3<f32>(0.38, 0.24, 0.1), smoothstep(0.5, 0.7, s));
  return mix(c, vec3<f32>(0.8, 0.84, 0.92), smoothstep(0.8, 0.95, s));
}

struct Layer {
  col: vec3<f32>,
  cov: f32,
  glow: vec3<f32>,
};

fn over(base: Layer, top: vec3<f32>, a: f32) -> Layer {
  var r = base;
  r.col = mix(base.col, top, a);
  r.cov = max(base.cov, a);
  return r;
}

// A little house. b = base centre (bottom middle), s = scale, h = hash.
// Glow comes from the windows; `lit` is the window brightness.
fn house(q: vec2<f32>, b: vec2<f32>, s: f32, h: f32, lit: f32, snow: f32,
         night: f32, t: f32, puff: f32, px: f32) -> Layer {
  var L = Layer(vec3<f32>(0.0), 0.0, vec3<f32>(0.0));
  let p = (q - b) / s;
  let pxs = px / s;
  let wallC = mix(vec3<f32>(0.85, 0.72, 0.52), vec3<f32>(0.6, 0.32, 0.26), h);
  let roofC = mix(vec3<f32>(0.55, 0.12, 0.1), vec3<f32>(0.14, 0.26, 0.38), fract(h * 5.3));
  let shade = 0.35 + 0.25 * night;

  // Chimney, then its smoke when the house was just clicked.
  let chim = sdBox(p - vec2<f32>(0.2, 0.72), vec2<f32>(0.05, 0.14));
  L = over(L, vec3<f32>(0.32, 0.18, 0.14) * shade, cover(chim, pxs));
  let smokeP = p - vec2<f32>(0.2 + 0.08 * sin(p.y * 6.0 + t * 1.5), 0.9);
  let smoke = exp(-dot(smokeP * vec2<f32>(5.0, 2.0), smokeP * vec2<f32>(5.0, 2.0))) * step(0.0, smokeP.y + 0.1);
  L = over(L, vec3<f32>(0.55, 0.55, 0.6) * shade, smoke * (0.25 + 0.6 * puff));

  // Walls and the gable roof.
  let body = sdBox(p - vec2<f32>(0.0, 0.25), vec2<f32>(0.34, 0.25));
  L = over(L, wallC * shade, cover(body, pxs));
  let roof = sdTri(p - vec2<f32>(0.0, 0.48), 0.44, 0.38);
  L = over(L, roofC * shade, cover(roof, pxs));
  // Snow on the roof: the part of the roof whose top is open sky.
  let roofUp = sdTri(p - vec2<f32>(0.0, 0.48 - 0.07), 0.44, 0.38);
  let cap = cover(roof, pxs) * (1.0 - cover(roofUp, pxs)) * snow;
  L = over(L, vec3<f32>(0.85, 0.88, 0.95) * (0.4 + 0.3 * night), cap);

  // Door and two windows; the windows glow, with a mullion cross.
  let door = sdBox(p - vec2<f32>(0.12, 0.13), vec2<f32>(0.07, 0.13));
  L = over(L, vec3<f32>(0.25, 0.14, 0.08) * shade, cover(door, pxs));
  let warm = vec3<f32>(1.0, 0.68, 0.3);
  var win = 0.0;
  for (var i = 0; i < 2; i++) {
    let wc = select(vec2<f32>(-0.18, 0.3), vec2<f32>(0.0, 0.75), i == 1);
    let ws = select(vec2<f32>(0.08, 0.08), vec2<f32>(0.06, 0.06), i == 1);
    let wd = sdBox(p - wc, ws);
    let pane = cover(wd, pxs);
    let mull = 1.0 - 0.75 * max(cover(abs(p.x - wc.x) - 0.012, pxs), cover(abs(p.y - wc.y) - 0.012, pxs));
    win = max(win, pane * mull);
    L.glow += warm * lit * exp(-max(wd, 0.0) * 7.0) * 0.3;
  }
  L = over(L, mix(vec3<f32>(0.06, 0.05, 0.05), warm, clamp(lit, 0.0, 1.0)), win);
  L.glow += warm * lit * win * 2.6;
  return L;
}

// The diorama painted on the middle plane of one box.
// q is in box units, y up, floor at y = -oy. Returns colour, coverage and glow.
fn diorama(q: vec2<f32>, ox: f32, oy: f32, hb: f32, season: f32, lights: f32,
           t: f32, bass: f32, mids: f32, treble: f32, flash: f32, px: f32) -> Layer {
  var L = Layer(vec3<f32>(0.0), 0.0, vec3<f32>(0.0));
  let H = 2.0 * oy;
  let floorY = -oy;
  let snow = smoothstep(0.8, 0.95, season);
  let night = 1.0;
  let conifer = tbHash(vec2<f32>(hb, 1.3)) > 0.62;
  let inTree = tbHash(vec2<f32>(hb, 2.7)) < 0.45;
  let side = select(-1.0, 1.0, tbHash(vec2<f32>(hb, 4.1)) > 0.5);
  let tx = select(side * 0.42 * ox, 0.0, inTree);

  // Sway: grows with height; bass leans it a little further; a click shakes it.
  let rise = clamp((q.y - floorY) / H, 0.0, 1.0);
  let sway = (0.012 + 0.01 * bass) * sin(t * 1.3 + hb * TAU) + flash * 0.02 * sin(t * 18.0);
  let qs = vec2<f32>(q.x - sway * rise * rise, q.y);

  // Trunk.
  let trunkTop = floorY + H * 0.55;
  let tw = 0.035 * (1.0 - 0.4 * rise) + 0.01;
  let trunk = max(abs(qs.x - tx) - tw, max(floorY - qs.y, qs.y - trunkTop));
  L = over(L, vec3<f32>(0.2, 0.12, 0.07) * 0.45, cover(trunk, px));

  // Canopy, with the season's colour and a snow cap on top in winter.
  let leafH = tbHash(vec2<f32>(hb, 7.7));
  var canopy: f32;
  var capped: f32;
  let cc = vec2<f32>(tx, floorY + H * 0.66);
  if (conifer) {
    canopy = 1e3;
    capped = 1e3;
    for (var k = 0; k < 3; k++) {
      let kf = f32(k);
      let base = vec2<f32>(tx, floorY + H * (0.22 + 0.2 * kf));
      let w = (0.3 - 0.07 * kf) * H;
      let hgt = 0.34 * H;
      canopy = min(canopy, sdTri(qs - base, w, hgt));
      capped = min(capped, sdTri(qs - base + vec2<f32>(0.0, 0.03), w, hgt));
    }
  } else {
    let r = 0.27 * H;
    let rel = (qs - cc) / r;
    let lumpy = 0.16 * (tbNoise(rel * 3.0 + hb * 9.0) - 0.5) + 0.08 * (tbNoise(rel * 7.0) - 0.5);
    let blob = min(length(rel * vec2<f32>(0.85, 1.05)), min(length((rel - vec2<f32>(-0.55, -0.25)) * 1.3), length((rel - vec2<f32>(0.55, -0.2)) * 1.3)));
    // Bare branches in winter: the canopy thins to a twiggy lace.
    let bare = smoothstep(0.78, 0.92, season);
    let twig = (tbNoise(rel * 14.0 + hb) - 0.5) * 0.9 * bare;
    canopy = (blob - 1.0 + lumpy + max(twig, 0.0) + 0.18 * bare) * r;
    let relU = (qs + vec2<f32>(0.0, 0.03) - cc) / r;
    let blobU = min(length(relU * vec2<f32>(0.85, 1.05)), min(length((relU - vec2<f32>(-0.55, -0.25)) * 1.3), length((relU - vec2<f32>(0.55, -0.2)) * 1.3)));
    capped = (blobU - 1.0 + lumpy + max(twig, 0.0) + 0.18 * bare) * r;
  }
  let leafTex = 0.75 + 0.5 * tbNoise(qs * 60.0 + hb * 13.0);
  var leaf = leafColor(season, leafH) * leafTex;
  if (conifer) {
    leaf = mix(vec3<f32>(0.08, 0.25, 0.12), vec3<f32>(0.12, 0.32, 0.16), leafH) * leafTex;
  }
  let cv = cover(canopy, px);
  L = over(L, leaf * 0.5, cv);
  let capA = cv * (1.0 - cover(capped, px)) * snow;
  L = over(L, vec3<f32>(0.85, 0.88, 0.95) * 0.7, capA);

  // Fairy lights scattered through the canopy, twinkling with the treble.
  let fg = qs * 22.0;
  let fc = floor(fg);
  let fh = tbHash(fc + hb * 17.0);
  let fo = fract(fg) - 0.5 - (vec2<f32>(tbHash(fc + 3.3), tbHash(fc + 8.8)) - 0.5) * 0.5;
  let inside = step(canopy, -0.004);
  let bulbCol = 0.55 + 0.45 * cos(TAU * (fh * 3.0 + vec3<f32>(0.0, 0.33, 0.67)));
  let twk = 0.55 + 0.45 * sin(t * (2.0 + 3.0 * fh) + fh * TAU) + 0.6 * treble * fh;
  let bulb = exp(-dot(fo, fo) * 260.0) * step(0.55, fh) * inside;
  L.glow += bulbCol * bulb * twk * lights * 1.8;

  // The house: up in the branches on a platform with a ladder, or at the foot.
  var hbse: vec2<f32>;
  var hs: f32;
  if (inTree) {
    hbse = vec2<f32>(tx + 0.02, cc.y - 0.06 * H);
    hs = 0.25 * H;
    let plank = sdBox(q - hbse + vec2<f32>(0.0, 0.012), vec2<f32>(hs * 0.55, 0.012));
    L = over(L, vec3<f32>(0.3, 0.18, 0.09) * 0.45, cover(plank, px));
    let lx = q.x - (tx - 0.06);
    let rails = abs(abs(lx) - 0.025) - 0.004;
    let rungs = max(abs(fract((q.y - floorY) * 40.0) - 0.5) / 40.0 - 0.003, abs(lx) - 0.025);
    let ladder = max(min(rails, rungs), max(floorY - q.y, q.y - hbse.y));
    L = over(L, vec3<f32>(0.34, 0.22, 0.12) * 0.45, cover(ladder, px));
  } else {
    hbse = vec2<f32>(-side * 0.3 * ox, floorY);
    hs = 0.4 * H;
  }
  let hearth = 0.85 + 0.15 * sin(t * 6.0 + hb * 20.0) * (0.4 + 0.6 * mids);
  let lit = lights * hearth + flash * 1.5;
  let hl = house(q, hbse, hs, tbHash(vec2<f32>(hb, 9.9)), lit, snow, night, t, flash, px);
  // Hearth spill: when the hearth flares, the canopy and trunk take a warm rim
  // on the side that faces the lower window, fading with distance from it.
  let flare = lights * mids * (0.6 + 0.4 * sin(t * 6.0 + hb * 20.0)) + flash * 0.8;
  let winP = hbse + vec2<f32>(-0.18, 0.3) * hs;
  let toWin = winP - qs;
  let wdist = length(toWin);
  // Rim: the outer few leaves of the canopy, on the side turned to the window.
  // A house up in the branches lights the leaves around it from inside instead.
  let rim = clamp(1.0 + canopy / (0.045 * H), 0.0, 1.0) * cv;
  let outward = normalize(qs - cc + vec2<f32>(1e-4, 0.0));
  let turned = select(clamp(0.2 + 0.8 * dot(outward, toWin / max(wdist, 1e-4)), 0.0, 1.0), 0.7, inTree);
  let reach = exp(-wdist * wdist / (0.12 * H * H));
  let trunkLit = cover(trunk, px) * (1.0 - cv) * clamp(0.5 + 0.5 * sign(toWin.x) * (qs.x - tx) / tw, 0.0, 1.0);
  let foliage = (0.12 * cv + rim * turned) * leafTex + 0.35 * trunkLit;
  L.glow += vec3<f32>(1.0, 0.6, 0.25) * flare * reach * foliage * 0.8 * (1.0 - hl.cov);
  L = over(L, hl.col, hl.cov);
  L.glow += hl.glow;
  return L;
}

// Painted night sky on the back wall of a box.
fn backWall(b: vec2<f32>, ox: f32, oy: f32, hb: f32, season: f32, t: f32, treble: f32) -> vec3<f32> {
  let v = clamp((b.y + oy) / (2.0 * oy), 0.0, 1.0);
  var col = mix(vec3<f32>(0.03, 0.045, 0.1), vec3<f32>(0.005, 0.01, 0.035), v);
  // Stars, a few per box.
  let sg = b * 30.0 + hb * 37.0;
  let sc = floor(sg);
  let sh = tbHash(sc);
  let sf = fract(sg) - 0.5;
  col += vec3<f32>(0.8, 0.85, 1.0) * step(0.93, sh) * exp(-dot(sf, sf) * 60.0)
    * (0.5 + 0.5 * sin(t * (1.0 + 2.0 * sh) + sh * TAU) + 0.5 * treble) * smoothstep(0.35, 0.7, v);
  // A moon in some boxes.
  if (tbHash(vec2<f32>(hb, 5.5)) > 0.5) {
    let mc = vec2<f32>(select(-0.5, 0.5, tbHash(vec2<f32>(hb, 6.6)) > 0.5) * ox, 0.55 * oy);
    let md = length(b - mc);
    col += vec3<f32>(0.9, 0.88, 0.75) * smoothstep(0.075, 0.07, md) * 0.6 + vec3<f32>(0.2, 0.22, 0.3) * exp(-md * 9.0) * 0.4;
  }
  // Distant painted hills along the bottom.
  let hill = -oy + 0.18 * oy + 0.1 * oy * tbNoise(vec2<f32>(b.x * 4.0 + hb * 11.0, 0.0));
  let snowy = smoothstep(0.8, 0.95, season);
  col = mix(col, mix(vec3<f32>(0.02, 0.05, 0.04), vec3<f32>(0.25, 0.28, 0.36), snowy), smoothstep(0.004, -0.004, b.y - hill));
  return col;
}

// Drifting petals, fireflies, leaves or snow on a plane near the front.
fn drifters(q: vec2<f32>, hb: f32, season: f32, t: f32) -> vec4<f32> {
  let scale = 9.0;
  let speed = mix(0.08, 0.16, smoothstep(0.5, 1.0, season));
  var acc = vec4<f32>(0.0);
  for (var layer = 0; layer < 2; layer++) {
    let lf = f32(layer);
    let g = vec2<f32>(q.x * scale + lf * 0.5, q.y * scale + t * speed * scale * (1.0 + 0.3 * lf) + hb * 10.0);
    let c = floor(g);
    let h = tbHash(c + lf * 7.0 + hb);
    let wob = vec2<f32>(0.3 * sin(t * (1.0 + h) + h * TAU), 0.0);
    let o = fract(g) - 0.5 - wob;
    let r2 = dot(o, o);
    let present = step(0.55, h);
    // Blossom and autumn: soft coloured flakes. Summer: glowing fireflies.
    let petal = vec3<f32>(0.98, 0.72, 0.8);
    let leafC = mix(vec3<f32>(0.9, 0.4, 0.08), vec3<f32>(0.95, 0.7, 0.15), h);
    let snowC = vec3<f32>(0.9, 0.92, 1.0);
    var col = mix(petal, vec3<f32>(1.0, 0.95, 0.4), smoothstep(0.15, 0.3, season));
    col = mix(col, leafC, smoothstep(0.45, 0.6, season));
    col = mix(col, snowC, smoothstep(0.8, 0.95, season));
    let firefly = smoothstep(0.15, 0.3, season) * (1.0 - smoothstep(0.45, 0.6, season));
    let size = mix(90.0, 160.0, firefly);
    let a = exp(-r2 * size) * present * (1.0 - firefly * (0.5 - 0.5 * sin(t * 3.0 + h * 20.0)));
    acc = vec4<f32>(acc.rgb + col * a, max(acc.a, a * (1.0 - firefly)));
  }
  return acc;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let px0 = 1.0 / max(dimsF.y, 1.0);

  let boxes = clamp(u.zoom_params.x, 0.0, 1.0);
  let lights = clamp(u.zoom_params.y, 0.0, 1.0);
  let season = clamp(u.zoom_params.z, 0.0, 1.0);
  let depthAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = u.zoom_config.yz;

  // Pure generator: storage row 0 is presented at the bottom. P is y-up.
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let P = vec2<f32>(scr.x * aspect, 1.0 - scr.y);

  // ── Grid of boxes.
  let cols = round(mix(2.0, 6.0, boxes));
  let cw = aspect / cols;
  let rows = max(1.0, round(1.0 / cw));
  let ch = 1.0 / rows;
  let cell = vec2<f32>(cw, ch);
  let ci = floor(P / cell);
  let cc = (ci + 0.5) * cell;
  let hb = tbHash(ci + vec2<f32>(0.37, 0.71));
  let L0 = (P - cc) / ch;
  let hx = 0.5 * cw / ch;
  let hy = 0.5;
  let ox = hx - FRAME;
  let oy = hy - FRAME;
  let px = px0 / ch;

  // ── Clicks: a click on this box lights the house and shakes the tree.
  var flash = 0.0;
  var lantern = 0.0;
  let nRip = min(u32(u.config.y), 50u);
  for (var i = 0u; i < nRip; i++) {
    let r = u.ripples[i];
    if (r.z <= 0.0) {
      continue;
    }
    let age = t - r.z;
    if (age < 0.0 || age > 5.0) {
      continue;
    }
    let rp = vec2<f32>(r.x * aspect, 1.0 - r.y);
    let hops = abs(floor(rp / cell) - ci);
    if (all(floor(rp / cell) == ci)) {
      flash = max(flash, exp(-age * 1.2) * smoothstep(0.0, 0.05, age));
    }
    // Lantern pulse: the boxes around the clicked one answer in turn,
    // each a quarter second later and dimmer, out to three boxes away.
    let far = hops.x + hops.y;
    if (far >= 1.0 && far <= 3.0) {
      let late = age - 0.25 * far;
      lantern = max(lantern, exp(-max(late, 0.0) * 1.5) * smoothstep(0.0, 0.12, late) * pow(0.6, far));
    }
  }
  let lightsIn = lights + lantern * 1.6;

  var col: vec3<f32>;
  var glow = vec3<f32>(0.0);
  var depth: f32;

  let inOpening = abs(L0.x) < ox && abs(L0.y) < oy;
  if (!inOpening) {
    // ── Wooden frame with grain, a bevel and string lights along the top.
    let grainDir = select(L0.x, L0.y, abs(L0.x) > ox);
    let grain = tbNoise(vec2<f32>(grainDir * 3.0 + hb * 20.0, (L0.x + L0.y) * 60.0));
    var wood = mix(vec3<f32>(0.3, 0.16, 0.07), vec3<f32>(0.45, 0.26, 0.12), grain) * 0.28;
    let edge = min(hx - abs(L0.x), hy - abs(L0.y));
    let inner = min(abs(abs(L0.x) - ox), abs(abs(L0.y) - oy));
    wood *= 0.75 + 0.35 * smoothstep(0.0, 0.015, edge) - 0.25 * smoothstep(0.012, 0.0, inner);
    // Bulbs along the top rail, alternating colours.
    let bx = L0.x / 0.11;
    let bi = floor(bx);
    let bo = vec2<f32>((fract(bx) - 0.5) * 0.11, L0.y - (hy - FRAME * 0.5));
    let bh = tbHash(vec2<f32>(bi, ci.x * 3.0 + ci.y * 17.0));
    let bulbC = select(select(vec3<f32>(1.0, 0.2, 0.15), vec3<f32>(0.2, 1.0, 0.35), bh > 0.33), vec3<f32>(1.0, 0.75, 0.25), bh > 0.66);
    let blink = 0.6 + 0.4 * sin(t * 2.0 + bi * 1.7) + 0.5 * treble;
    let bulb = exp(-dot(bo, bo) * 9000.0);
    let wire = smoothstep(0.003, 0.0, abs(bo.y + 0.004 * cos(fract(bx) * TAU)));
    col = mix(wood, vec3<f32>(0.04), wire * 0.8);
    col = mix(col, bulbC * 0.2, bulb);
    glow += bulbC * (bulb * 2.2 + exp(-dot(bo, bo) * 900.0) * 0.12) * blink * lights;
    // Lantern pulse on the frame: the string bulbs lift and the wood warms.
    glow += bulbC * (bulb * 2.5 + exp(-dot(bo, bo) * 500.0) * 0.35) * lantern;
    glow += vec3<f32>(1.0, 0.6, 0.25) * lantern * 0.35 * (0.5 + grain) * smoothstep(0.06, 0.0, inner);
    depth = 0.9;
  } else {
    // ── Look into the box from the pointer: a ray from an eye in front of
    // the wall, through this pixel, to the inner walls or the back.
    let eyeP = vec2<f32>(mouse.x * aspect, 1.0 - mouse.y);
    let eye = (eyeP - cc) / ch;
    let f = 1.8 / ch;
    let d = (L0 - eye) / f;
    let D = mix(0.25, 1.1, depthAmt);
    var zx = 1e3;
    var zy = 1e3;
    if (abs(d.x) > 1e-5) {
      zx = (sign(d.x) * ox - L0.x) / d.x;
    }
    if (abs(d.y) > 1e-5) {
      zy = (sign(d.y) * oy - L0.y) / d.y;
    }
    let zHit = min(D, min(max(zx, 0.0), max(zy, 0.0)));
    let hitP = L0 + d * zHit;
    let snow = smoothstep(0.8, 0.95, season);
    // Light from the house falls off with depth into the box.
    let fall = 1.0 - 0.55 * (zHit / max(D, 1e-3));

    if (zHit >= D - 1e-4) {
      col = backWall(hitP, ox, oy, hb, season, t, treble);
    } else if (zy <= zx) {
      if (d.y < 0.0) {
        // Floor: grass, earth or snow, darker toward the back.
        let gn = 0.8 + 0.4 * tbNoise(vec2<f32>(hitP.x, zHit) * 40.0 + hb * 5.0);
        col = groundColor(season) * gn * 0.35 * fall;
      } else {
        col = vec3<f32>(0.2, 0.12, 0.07) * 0.3 * fall;
      }
    } else {
      // Side walls: inner wood panelling, with board seams.
      let seam = smoothstep(0.004, 0.0, abs(fract(hitP.y * 6.0) - 0.5) - 0.49);
      col = vec3<f32>(0.26, 0.16, 0.08) * 0.32 * fall * (1.0 - 0.4 * seam);
    }

    // The tree and house on a plane in the middle of the box.
    let zd = D * 0.6;
    let q = L0 + d * zd;
    if (zd < zHit + 1e-4 && abs(q.x) < ox && abs(q.y) < oy) {
      let dio = diorama(q, ox, oy, hb, season, lightsIn, t, bass, mids, treble, flash, px * 1.2);
      col = mix(col, dio.col, dio.cov);
      glow += dio.glow;
      // Window light spills onto the walls and floor nearby.
      col += vec3<f32>(1.0, 0.6, 0.25) * lights * 0.05 * fall;
      col += vec3<f32>(1.0, 0.6, 0.25) * lantern * 0.14 * fall;
    }
    // Petals, fireflies, leaves or snow drifting near the front.
    let zp = D * 0.25;
    let qp = L0 + d * zp;
    // Stirred motes: the held pointer winds the motes of this box round itself.
    // `eye` is the pointer in this box's units; the twist dies off away from it.
    let held = step(0.5, u.zoom_config.w) * step(abs(eye.x), hx) * step(abs(eye.y), hy);
    let sv = qp - eye;
    let stir = held * exp(-dot(sv, sv) / 0.09);
    let sa = stir * (2.4 + 0.9 * sin(t * 1.7 + hb * TAU));
    let qStir = select(qp, eye + vec2<f32>(sv.x * cos(sa) - sv.y * sin(sa), sv.x * sin(sa) + sv.y * cos(sa)), held > 0.5);
    let dr = drifters(qStir, hb, season, t);
    let firefly = smoothstep(0.15, 0.3, season) * (1.0 - smoothstep(0.45, 0.6, season));
    col = mix(col, dr.rgb * (0.5 + 0.2 * snow), clamp(dr.a, 0.0, 1.0) * 0.9);
    glow += dr.rgb * firefly * 1.2;
    glow += dr.rgb * vec3<f32>(1.0, 0.75, 0.45) * stir * 1.6 * (0.4 + lights);
    depth = clamp(0.8 - 0.5 * (zHit / 1.1), 0.0, 1.0);
  }

  let light = tbAces(min(glow, vec3<f32>(8.0)));
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);
  let alpha = clamp(0.75 + 0.25 * max(tbLuma(lit), select(1.0, 0.0, inOpening)), 0.0, 1.0);
  let outColor = vec4<f32>(lit, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, outColor);
}
