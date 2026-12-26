// ═══════════════════════════════════════════════════════════════════
//  Velvet Ribbon Gift Loom
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-26
//  Ideas: three true three-strand plaits (each ribbon runs x = sin a, height = sin 2a,
//         so over and under come out of the geometry) on two planes above a woven bed;
//         each cloth has its own light: velvet glows where its pile turns away, emerald
//         silk and gold lame carry one bright band across the threads that slides as
//         the ribbon rises and falls; velvet keeps the marks of the pointer, brushed
//         one way or the other, until the pile stands up again; gold thread stitched
//         down both edges and embroidered snowflakes that catch the light one stitch at
//         a time; a click pulls the loom taut, so the plaits tighten as the wave passes;
//         crushed velvet, whose pressed patches flare one by one as the light wanders;
//         twisted gold foil threads across the silk with dashes of light sliding along
//         them; a held ribbon gathers into a bow and plucks when let go; treble sends
//         sparks running from stitch to stitch
//  A packing: raw state, never tone-mapped. Rows 1 and up: rg = brushed nap direction
//         -1..1, b = afterglow of the gold glints 0..1, a = how freshly the pile was
//         pressed 0..1.
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y), 1 = (eased bass,
//         mids, treble, held), 2 = (last raw pointer x, y, 0, 0),
//         3 + i = (lift 0..1, place along the ribbon, flutter 0..1, snag) for ribbon i.
//         snag: 0..1 = how tightly the ribbon is gathered into a bow, below 0 = minus
//         the seconds since it was let go.
// ═══════════════════════════════════════════════════════════════════
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom). Pointer and clicks come from _gen_pointer.wgsl.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const VR_TAU: f32 = 6.28318530718;
const VR_MAGIC: f32 = 9.3125;
const VR_RIBBONS: i32 = 9;
const VR_CLICKS: u32 = 4u;
const VR_PULL: f32 = 0.80;             // speed of the tension wave, frame heights / s
const VR_LIGHT: vec3<f32> = vec3<f32>(-0.466, 0.545, 0.697);
const VR_GOLD: vec3<f32> = vec3<f32>(1.0, 0.66, 0.24);
// Per plait: centre x, y, angle, scale. The third one lies in front.
const VR_PLAIT: array<vec4<f32>, 3> = array<vec4<f32>, 3>(vec4<f32>(-0.10, 0.335, -0.30, 0.92), vec4<f32>(0.12, -0.345, -0.24, 1.0), vec4<f32>(0.02, 0.0, 0.46, 1.30));
const VR_Z: array<f32, 3> = array<f32, 3>(0.10, 0.12, 0.25);

fn vrAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn vrHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn vrNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = vrHash(i);
  let b = vrHash(i + vec2<f32>(1.0, 0.0));
  let c = vrHash(i + vec2<f32>(0.0, 1.0));
  let d = vrHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn vrState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

// ── The loom ────────────────────────────────────────────────────────
struct Loom {
  t: f32,
  sway: f32,
  cam: vec2<f32>,
  depth: f32,          // how far apart the planes stand
  taut: f32,           // 0 slack .. 1 pulled straight, at this pixel
  lift: f32,           // height of the tension wave here
  slope: vec2<f32>,    // and its gradient
}

struct Hit {
  d: f32,              // across the ribbon, -1..1 inside
  s: f32,              // along the ribbon
  z: f32,              // height used for over and under
  up: f32,             // extra height from the pointer and the wave, for light and shadow
  w: f32,              // half width, frame heights
  along: vec2<f32>,    // direction of the ribbon in the frame
  rise: f32,           // dz / ds
  kind: i32,           // 0 crimson velvet, 1 emerald silk, 2 gold lame
  fold: vec2<f32>,     // how far it is gathered 0..1, distance along from the knot
}

fn vrTurn(q: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(q.x * c - q.y * s, q.x * s + q.y * c);
}

// Ribbon i near p. Ribbons 0..2, 3..5 and 6..8 are the three plaits.
fn vrRibbon(i: i32, p: vec2<f32>, l: Loom, hand: vec4<f32>) -> Hit {
  let g = i / 3;
  let strand = i % 3;
  let pl = VR_PLAIT[g];
  let sc = pl.w;
  let base = VR_Z[g] * l.depth;
  var c = pl.xy;
  let q = vrTurn(p - c - l.cam * base * 3.2, -pl.z);
  let k = 9.4 / sc;
  let amp = 0.108 * sc * (1.0 - 0.34 * l.taut);
  let w = 0.0665 * sc * (1.0 - 0.05 * l.taut);
  let fg = f32(g);
  // Cloth creeps along the loom, and the whole plait sways.
  let creep = l.t * (0.16 - 0.05 * fg) * select(1.0, -1.0, g == 1) + f32(strand) * VR_TAU / 3.0 + fg * 1.3;
  let sw = l.sway * 0.030 * sc;
  var s = q.x;
  var x = 0.0;
  var dx = 0.0;
  // One step toward the foot of the perpendicular keeps the width even on the bends.
  for (var n = 0; n < 2; n++) {
    let a = s * k + creep;
    let b = s * 2.3 + l.t * 0.62 + fg * 2.0;
    let e = s - hand.y;
    let fl = hand.z * exp(-abs(e) * 3.6) * 0.022;
    let ae = sqrt(e * e + 0.0025);
    let fa = ae * 30.0 - l.t * 11.0;
    x = amp * sin(a) + sw * sin(b) + fl * sin(fa);
    dx = amp * k * cos(a) + sw * 2.3 * cos(b) + fl * 30.0 * e / ae * cos(fa);
    if (n == 0) { s = s + clamp((q.y - x) * dx / (1.0 + dx * dx), -0.09, 0.09); }
  }
  let a2 = 2.0 * (s * k + creep);
  let e = s - hand.y;
  let bell = hand.x * exp(-e * e / 0.045);
  let fb = hand.z * exp(-abs(e) * 3.6) * 0.016;
  let ae = sqrt(e * e + 0.0025);
  let fa = ae * 30.0 - l.t * 11.0;
  // Snagged: pinched to a knot, a full loop on either side. Let go: a pluck runs out.
  let ago = max(-hand.w, 0.0);
  let snag = select(clamp(hand.w, 0.0, 1.0), exp(-ago * 12.0), hand.w < 0.0) * smoothstep(0.7, 0.3, ago);
  let far1 = abs(e);
  let pinch = snag * exp(-far1 * far1 / 0.0013);
  let loopE = far1 - 0.078;
  let loops = snag * exp(-loopE * loopE / 0.0019);
  let bowW = 1.0 - 0.56 * pinch + 0.27 * loops;
  let lead = far1 - 0.60 * ago;
  let pluck = select(0.0, exp(-lead * lead / 0.0040 - ago * 1.3) * smoothstep(0.04, 0.18, ago) * smoothstep(2.4, 1.7, ago), hand.w < 0.0);
  let relief = 0.030 * sc * (1.0 - 0.45 * l.taut);
  var h: Hit;
  let len = sqrt(1.0 + dx * dx);
  // Signed offset from the centre line, measured square to the ribbon.
  let off = vec2<f32>(q.x - s, q.y - x);
  let d = (off.y - off.x * dx) / len;
  h.d = (d - 0.009 * pluck * sin(lead * 62.0)) / (w * bowW);
  h.s = s * 1.22;
  h.w = w * bowW;
  h.fold = vec2<f32>(snag * exp(-far1 * 15.0), e);
  h.z = base + relief * sin(a2) + 0.004 * sc * (1.0 - min(h.d * h.d, 1.0));
  h.up = 0.115 * bell + fb * cos(fa) + l.lift * 0.05 + 0.030 * loops + 0.014 * pluck * cos(lead * 62.0);
  h.along = vrTurn(vec2<f32>(1.0, dx) / len, pl.z);
  h.rise = (relief * 2.0 * k * cos(a2) - 0.115 * bell * 2.0 * e / 0.045 - fb * 30.0 * e / ae * sin(fa)
    - sign(e) * (0.030 * loops * 2.0 * loopE / 0.0019 + 0.014 * 62.0 * pluck * sin(lead * 62.0))) / len;
  // Which cloth each strand is; the front plait is ordered differently.
  h.kind = (strand + g) % 3;
  return h;
}

// Can any ribbon of plait g reach p? Most of the frame is out of reach of most plaits.
fn vrReach(g: i32, p: vec2<f32>, l: Loom) -> bool {
  let pl = VR_PLAIT[g];
  let q = vrTurn(p - pl.xy - l.cam * VR_Z[g] * l.depth * 3.2, -pl.z);
  return abs(q.y) < pl.w * (0.108 * 1.12 + 0.069 + 0.030 * l.sway) + 0.075;
}

// The bed: broad ribbons in plain weave, a long way down.
fn vrBed(p: vec2<f32>, l: Loom) -> array<Hit, 2> {
  let q = vrTurn(p + l.cam * 0.10 * l.depth, 0.62) / 0.152;
  var out: array<Hit, 2>;
  let id = floor(q);
  let f = fract(q) - 0.5;
  let par = (id.x + id.y) - 2.0 * floor((id.x + id.y) * 0.5);
  let pi2 = 3.14159265;
  // u runs along x and is coloured by its row, v runs along y.
  let up = select(-1.0, 1.0, par < 0.5);
  var a: Hit;
  a.d = f.y / 0.46;
  a.s = q.x * 0.152;
  a.w = 0.070;
  a.z = -0.045 + 0.016 * up * cos(f.x * pi2);
  a.along = vrTurn(vec2<f32>(1.0, 0.0), -0.62);
  a.rise = -0.50 * up * sin(f.x * pi2);
  a.kind = i32(vrHash(vec2<f32>(id.y, 3.0)) * 2.4);
  var b: Hit;
  b.d = f.x / 0.46;
  b.s = q.y * 0.152;
  b.w = 0.070;
  b.z = -0.045 - 0.016 * up * cos(f.y * pi2);
  b.along = vrTurn(vec2<f32>(0.0, 1.0), -0.62);
  b.rise = 0.50 * up * sin(f.y * pi2);
  b.kind = i32(vrHash(vec2<f32>(id.x, 8.0)) * 2.4);
  out[0] = a;
  out[1] = b;
  return out;
}

// ── Embroidery: a six-armed snowflake, distance in motif radii.
fn vrFlake(q0: vec2<f32>) -> f32 {
  let r = length(q0);
  if (r > 1.25) { return 1.0; }
  var q = abs(q0);
  // Fold into one twelfth.
  q = select(q, vec2<f32>(q.x * 0.5 + q.y * 0.8660254, abs(q.x * 0.8660254 - q.y * 0.5)), q.y > q.x * 0.57735);
  let stem = max(abs(q.y), q.x - 1.0);
  let b1 = abs(dot(q - vec2<f32>(0.52, 0.0), vec2<f32>(-0.8660254, 0.5)));
  let t1 = dot(q - vec2<f32>(0.52, 0.0), vec2<f32>(0.5, 0.8660254));
  let b2 = abs(dot(q - vec2<f32>(0.76, 0.0), vec2<f32>(-0.8660254, 0.5)));
  let t2 = dot(q - vec2<f32>(0.76, 0.0), vec2<f32>(0.5, 0.8660254));
  let arm1 = max(b1, max(t1 - 0.34, -t1));
  let arm2 = max(b2, max(t2 - 0.19, -t2));
  return min(stem, min(arm1, arm2)) - 0.055;
}

struct Cloth {
  col: vec3<f32>,
  glint: f32,
}

// Light one ribbon. nap = brushed direction, press = fresh dent, lamp = light that reaches it.
fn vrShade(h: Hit, l: Loom, nap: vec2<f32>, press: f32, lamp: f32, sheen: f32, gold: f32, env: vec4<f32>, px: f32, near: f32) -> Cloth {
  let t = l.t;
  let side = vec2<f32>(-h.along.y, h.along.x);
  let foot = px / h.w;
  // Pleats run into the knot; the knot itself is a turn of ribbon tied across.
  let tied = clamp(h.fold.x * 1.6, 0.0, 1.0) * smoothstep(0.0150, 0.0115, abs(h.fold.y));
  let camber = -0.30 * h.d * abs(h.d) - 0.55 * smoothstep(0.86, 1.0, abs(h.d)) * sign(h.d) + 0.85 * h.fold.x * (1.0 - tied) * cos(h.d * 12.5);
  let tz = mix(h.rise + dot(l.slope, h.along), -h.fold.y * 80.0, tied);
  let cz = camber + dot(l.slope, side);
  let ta = normalize(vec3<f32>(h.along, tz));
  let ac = normalize(vec3<f32>(side, cz));
  var n = normalize(cross(ta, ac));
  n = select(n, -n, n.z < 0.0);
  // The key light wanders a little, so the sheen is never still.
  let key = normalize(VR_LIGHT + vec3<f32>(0.16 * sin(t * 0.23), 0.12 * cos(t * 0.19), 0.0));
  let fill = normalize(vec3<f32>(0.62, -0.38, 0.60));
  let hk = normalize(key + vec3<f32>(0.0, 0.0, 1.0));
  let hf = normalize(fill + vec3<f32>(0.0, 0.0, 1.0));
  let nl = clamp(dot(n, key), 0.0, 1.0);
  let nf = clamp(dot(n, fill), 0.0, 1.0);
  let cold = vec3<f32>(0.20, 0.28, 0.46);
  let ember = vec3<f32>(1.0, 0.55, 0.24);
  let detail = near * smoothstep(0.022, 0.006, foot);
  var c = vec3<f32>(0.0);
  var glint = 0.0;
  if (h.kind == 0) {
    // Velvet: dark face on, bright where the pile leans away. Fingers and folds leave tracks.
    let crush = vec2<f32>(vrNoise(vec2<f32>(h.s * 13.0, h.d * 1.6 + 3.0)), vrNoise(vec2<f32>(h.s * 9.0 + 40.0, h.d * 2.1))) - 0.5;
    let lay = h.along * 0.42 + crush * 1.5 + nap * 1.9;
    let ll = lay / (0.35 + length(lay));
    let turned = 0.5 - 0.5 * dot(ll, normalize(key.xy));
    let pile = mix(1.0, 0.62 + 0.76 * vrNoise(vec2<f32>(h.s, h.d * h.w) * 640.0), detail);
    let edge = 1.0 - n.z;
    let rim = pow(clamp(edge * 2.1, 0.0, 1.0), 1.3);
    c = vec3<f32>(0.20, 0.0045, 0.014) * (0.10 + 0.55 * nl * lamp) * pile;
    c += vec3<f32>(0.98, 0.050, 0.085) * (0.05 + 1.25 * turned * turned * turned) * (0.17 + 1.05 * rim) * (0.10 + nl * lamp) * pile * mix(0.45, 1.35, sheen);
    c += vec3<f32>(0.50, 0.03, 0.10) * rim * nf * 0.28;
    if (near > 0.5) {
      // Crushed panne: pressed patches, each with its own fibre angle. Fibres shine
      // when they stand square to the half vector, so the patches take turns.
      let pg = vec2<f32>(h.s, h.d * h.w) * 21.0 + 0.7 * crush.yx;
      let pi1 = floor(pg);
      var lie = vec2<f32>(0.0);
      var sumW = 1e-4;
      for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
          let ci = pi1 + vec2<f32>(f32(i), f32(j));
          let r1 = vrHash(ci + vec2<f32>(19.0, 4.0));
          let r2 = vrHash(ci + vec2<f32>(2.0, 57.0));
          let to = ci + vec2<f32>(0.15 + 0.7 * r1, 0.15 + 0.7 * r2) - pg;
          let wgt = exp(-dot(to, to) * 5.5);
          let ang = fract(r1 * 7.0 + r2 * 3.0) * VR_TAU;
          lie += vec2<f32>(cos(ang), sin(ang)) * wgt;
          sumW += wgt;
        }
      }
      let fibre = normalize(n + vec3<f32>(lie / sumW * 0.85 + nap * 0.8, 0.0));
      let fh = dot(fibre, hk);
      let square1 = max(1.0 - fh * fh, 0.0);
      let flare = square1 * square1;
      c *= 1.0 - 0.14 * smoothstep(0.35, 0.0, square1);
      c += vec3<f32>(0.95, 0.075, 0.115) * flare * (0.30 + 0.9 * rim) * (0.06 + nl * lamp) * pile * mix(0.25, 0.95, sheen);
    }
    c *= 1.0 - 0.45 * press;
  } else {
    // Silk and lame: threads run along the ribbon, so the highlight is a band across it.
    let metal = h.kind == 2;
    let rib = sin(h.d * select(58.0, 84.0, metal));
    let slub = vrNoise(vec2<f32>(h.s * 24.0, h.d * 30.0)) - 0.5;
    let th = dot(ta, hk) + 0.020 * slub + 0.012 * rib * detail + 0.10 * camber * camber;
    let tf = dot(ta, hf) + 0.020 * slub;
    let sinH = sqrt(max(1.0 - th * th, 0.0));
    let sinF = sqrt(max(1.0 - tf * tf, 0.0));
    let tight = select(90.0, 64.0, metal);
    let band = pow(sinH, tight) * smoothstep(-0.1, 0.5, nl) * lamp;
    let wide = pow(sinH, 14.0) * nl * lamp;
    let warm = pow(sinF, 34.0) * nf;
    let shot = 1.0 + 0.16 * rib * detail;
    let deep = select(vec3<f32>(0.002, 0.066, 0.030), vec3<f32>(0.33, 0.145, 0.024), metal);
    let shine = select(vec3<f32>(0.10, 0.62, 0.30), vec3<f32>(1.0, 0.70, 0.28), metal);
    c = deep * (0.10 + 0.70 * nl * lamp + 0.22 * nf) * shot;
    c += deep * wide * select(1.9, 2.0, metal) * mix(0.6, 1.3, sheen);
    c += shine * band * select(0.62, 1.15, metal) * mix(0.15, 1.75, sheen) * shot;
    c += shine * ember * warm * select(0.16, 0.34, metal) * mix(0.3, 1.5, sheen);
    if (metal) {
      // Lame: single threads flash as they line up with the lamp.
      let cell = floor(vec2<f32>(h.s * 300.0, h.d * h.w * 420.0));
      let hh = vrHash(cell);
      let fl = pow(0.5 + 0.5 * sin(t * (0.6 + hh) + hh * 70.0 + tz * 30.0), 24.0) * step(0.80, hh) * detail;
      c += VR_GOLD * fl * (0.25 + 1.1 * env.z) * (0.2 + wide) * gold * 2.0;
      glint = max(glint, fl * env.z * 0.4 * gold);
    } else {
      // Two gold pinstripes woven in.
      let pin = smoothstep(0.030 + foot, 0.012, abs(abs(h.d) - 0.40));
      c = mix(c, VR_GOLD * (0.10 + 0.5 * wide + 0.8 * band) * (0.75 + 0.25 * sin(h.s * 900.0) * detail), pin * 0.75 * mix(0.4, 1.0, gold));
      if (near > 0.5) {
        // Lurex weft: flat foil, twisted, so each thread shows a few dashes of light,
        // and they slide along it as the key light sweeps or the ribbon tips.
        let lg = h.s / 0.0160;
        let li = floor(lg);
        let lh = vrHash(vec2<f32>(li, 23.0));
        if (lh > 0.60) {
          let ld = abs(fract(lg) - 0.35 - 0.3 * fract(lh * 19.0)) * 0.0160;
          let foil = smoothstep(0.0007 + px, 0.0003, ld) * smoothstep(0.80, 0.70, abs(h.d));
          let twist = h.d * h.w * (62.0 + 50.0 * lh) + lh * 400.0 + 22.0 * dot(key.xy, h.along) + 5.0 * tz + t * 0.35;
          let dash = pow(0.5 + 0.5 * cos(twist), 16.0);
          c = mix(c, VR_GOLD * (0.05 + 0.30 * nl * lamp), foil * mix(0.0, 0.42, gold));
          c += vec3<f32>(1.0, 0.80, 0.45) * foil * dash * (0.40 + 1.3 * env.z) * (0.15 + 0.85 * lamp) * gold * 1.2;
          glint = max(glint, foil * dash * (0.06 + 0.5 * env.z) * gold);
        }
      }
    }
  }

  // Needlework. On the gold ribbon the thread is crimson, so it still reads.
  let thread = select(VR_GOLD, vec3<f32>(0.62, 0.030, 0.045), h.kind == 2);
  let pitch = 0.0205;
  let g = h.s / pitch + 0.42 * sign(h.d);
  let sid = floor(g);
  let f = vec2<f32>((fract(g) - 0.5) * pitch, (abs(h.d) - 0.80) * h.w);
  let sl = vec2<f32>(f.x + 0.55 * f.y, f.y);
  let cap = length(vec2<f32>(max(abs(sl.x) - 0.0062, 0.0), sl.y));
  let r = 0.0030;
  let sm = smoothstep(r + px, r - px * 0.5, cap);
  // Shadow of the stitch on the cloth.
  c *= 1.0 - 0.55 * smoothstep(r * 2.6, r * 0.8, length(vec2<f32>(max(abs(sl.x + 0.0008) - 0.0062, 0.0), sl.y + 0.0016 * sign(h.d))));
  var hs = vrHash(vec2<f32>(sid, f32(h.kind) + 10.0 * sign(h.d) + h.w * 100.0));
  let round1 = sqrt(max(1.0 - cap * cap / (r * r), 0.0));
  let ply = 0.7 + 0.3 * sin((sl.x + sl.y * 1.6) * 1900.0);
  let wink = pow(0.5 + 0.5 * sin(t * (0.7 + 1.9 * hs) + hs * 90.0 + tz * 9.0), 14.0);
  var st = thread * (0.09 + 0.62 * round1 * lamp * nl + 0.10 * nf) * mix(1.0, ply, detail);
  st += mix(thread, vec3<f32>(1.0, 0.9, 0.7), 0.5) * wink * (0.35 + 1.5 * env.z) * (0.25 + 0.75 * lamp) * gold * 1.5;
  // Running stitches: treble chases a spark from stitch to stitch, down one edge and
  // up the other.
  let run = pow(0.5 + 0.5 * cos(sid * 0.45 - sign(h.d) * t * 5.5 + h.w * 90.0), 12.0) * min(env.z, 1.5);
  st += vec3<f32>(1.0, 0.86, 0.55) * run * (0.4 + 0.6 * round1) * mix(0.2, 2.6, gold);
  c = mix(c, st, sm * mix(0.55, 1.0, gold));
  glint = max(glint, sm * run * 0.75 * gold);
  glint = max(glint, sm * wink * (0.12 + env.z) * gold);
  // The knot throws a line of shade on the cloth it gathers.
  c *= 1.0 - 0.62 * clamp(h.fold.x * 1.6, 0.0, 1.0) * exp(-pow((abs(h.fold.y) - 0.0165) / 0.0036, 2.0));
  // Selvedge: a fine cord at the very edge.
  let cord = smoothstep(0.045 + foot, 0.02, abs(abs(h.d) - 0.955));
  c = mix(c, thread * (0.10 + 0.55 * nl * lamp) * (0.7 + 0.3 * sin(h.s * 820.0 + sign(h.d)) * detail), cord * 0.85);

  if (h.kind == 0) {
    // Snowflakes embroidered down the velvet, a big one and a small one in turn.
    let mp = 0.135;
    let mg = h.s / mp;
    let mi = floor(mg);
    let big = mi - 2.0 * floor(mi * 0.5) < 0.5;
    let rad = h.w * select(0.27, 0.50, big);
    var m = vec2<f32>((fract(mg) - 0.5) * mp, h.d * h.w) / rad;
    m = vrTurn(m, vrHash(vec2<f32>(mi, 2.0)) * 1.0);
    let fd = vrFlake(m);
    let mm = smoothstep(px / rad, -px / rad, fd);
    c *= 1.0 - 0.5 * smoothstep(0.12, 0.0, fd);
    hs = vrHash(floor(m * 7.0) + mi * 13.0);
    let mw = pow(0.5 + 0.5 * sin(t * (0.6 + 1.6 * hs) + hs * 60.0 + tz * 14.0), 16.0);
    let a = atan2(m.y, m.x + 1e-5);
    let satin = 0.6 + 0.4 * sin((m.x * cos(a * 3.0) + m.y) * 34.0);
    var fc = VR_GOLD * (0.10 + 0.62 * nl * lamp * mix(1.0, satin, detail) + 0.10 * nf);
    fc += vec3<f32>(1.0, 0.86, 0.6) * mw * (0.30 + 1.4 * env.z) * (0.25 + 0.75 * lamp) * gold;
    c = mix(c, fc, mm * mix(0.45, 1.0, gold));
    glint = max(glint, mm * mw * (0.10 + env.z) * gold);
  }
  return Cloth(c, clamp(glint, 0.0, 1.0));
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
  let toP = vec2<f32>(aspect, 1.0);
  let px = 1.0 / dimsF.y;
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let p = (suv - 0.5) * toP;
  let t = u.config.x;

  let swayP = clamp(u.zoom_params.x, 0.0, 1.0);
  let sheenP = clamp(u.zoom_params.y, 0.0, 1.0);
  let goldP = clamp(u.zoom_params.z, 0.0, 1.0);
  let depthP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;
  let raw = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * toP;

  // ── State.
  let s0 = vrState(0);
  let live = abs(s0.y - VR_MAGIC) < 0.01;
  let dtRaw = select(0.0, fract(fract(t) - s0.x + 1.0), live);
  let dt = min(dtRaw, 0.1);
  let s1 = select(vec4<f32>(0.0), clamp(vrState(1), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let want = vec4<f32>(bands, select(0.0, 1.0, down));
  let env = s1 + (want - s1) * (vec4<f32>(1.0) - exp(-dt * select(vec4<f32>(2.4, 2.4, 6.0, 4.0), vec4<f32>(8.0, 8.0, 24.0, 8.0), want > s1)));
  let ptr = select(raw, mix(s0.zw, raw, 1.0 - exp(-dt * 7.0)), live);
  let was = select(raw, vrState(2).xy, live);
  let stroke = raw - was;
  let speed = min(length(stroke) / max(dtRaw, 1e-3), 5.0);

  var loom: Loom;
  loom.t = t;
  // Bass leans on the sway through its eased level, never through the clock.
  loom.sway = mix(0.10, 1.35, swayP) + env.x * mix(0.25, 1.1, swayP);
  loom.cam = ptr * 0.16 + 0.05 * vec2<f32>(sin(t * 0.13), cos(t * 0.17));
  loom.depth = mix(0.45, 1.55, depthP);

  // ── Tension waves. The front lifts the cloth into a glossy ridge; behind it the
  //    plaits are pulled straight, then slacken with a small bounce.
  let n = min(u32(u.config.y), 50u);
  for (var c = 0u; c < min(n, VR_CLICKS); c++) {
    let ri = n - 1u - c;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 5.0) { continue; }
    let to = p - (genRippleUv(ri) - 0.5) * toP;
    let d = length(to);
    let dir = to / max(d, 1e-4);
    let f = d - age * VR_PULL;
    let fade = exp(-age * 0.75) * smoothstep(5.0, 4.0, age) * smoothstep(0.0, 0.05, d + 0.02);
    let wide = 0.0042 + 0.004 * age;
    let ridge = exp(-f * f / wide) * fade;
    // A second, smaller ridge follows.
    let f2 = f + 0.21;
    let ridge2 = 0.45 * exp(-f2 * f2 / wide) * fade;
    loom.lift += ridge + ridge2;
    loom.slope -= dir * (f * ridge + f2 * ridge2) * 2.0 / wide * 0.062;
    let since = max(-f / VR_PULL, 0.0);
    loom.taut += smoothstep(0.03, -0.05, f) * exp(-since * 1.5) * cos(since * 4.2) * fade * 1.25;
  }
  loom.lift = min(loom.lift, 1.5);
  loom.taut = clamp(loom.taut, -0.35, 1.0);

  var hands: array<vec4<f32>, 9>;
  for (var i = 0; i < VR_RIBBONS; i++) {
    hands[i] = select(vec4<f32>(0.0), clamp(vrState(3 + i), vec4<f32>(0.0, -4.0, 0.0, -3.0), vec4<f32>(1.5, 4.0, 1.0, 1.0)), live);
  }

  if (coord.y == 0) {
    var st = vec4<f32>(0.0);
    if (coord.x == 0) {
      st = vec4<f32>(fract(t), VR_MAGIC, ptr);
    } else if (coord.x == 1) {
      st = env;
    } else if (coord.x == 2) {
      st = vec4<f32>(raw, 0.0, 0.0);
    } else if (coord.x < 3 + VR_RIBBONS) {
      // Whichever ribbon lies on top under the pointer rises to it; the others settle.
      let mine = coord.x - 3;
      var best = -1e9;
      var pick = -1;
      var at = 0.0;
      for (var i = 0; i < VR_RIBBONS; i++) {
        // Judged without its own lift, so the choice does not chase itself. Off the
        // cloth, distance outweighs the order of the planes: the nearest ribbon answers.
        let h = vrRibbon(i, raw, loom, vec4<f32>(0.0));
        let score = h.z - 8.0 * max(abs(h.d) - 1.0, 0.0) * h.w + 0.03 * min(hands[i].x, 1.0);
        if (score > best) {
          best = score;
          pick = i;
        }
        if (i == mine) { at = h.s / 1.22; }
      }
      let old = hands[mine];
      let on = pick == mine;
      let goal = select(0.0, 0.62 + 0.75 * env.w, on);
      let lift = old.x + (goal - old.x) * (1.0 - exp(-dt * select(1.8, 5.0, on)));
      let place = select(old.y, select(at, mix(old.y, at, 1.0 - exp(-dt * select(9.0, 1.2, old.w < 0.0))), old.x > 0.05), on);
      let stir = select(0.0, clamp(speed * 0.55, 0.0, 1.0) + 0.35 * env.w, on);
      let flut = max(old.z * exp(-dt * 1.1) - 0.02 * dt, min(stir, 1.0));
      var snag = old.w;
      if (on && down) {
        snag = max(snag, 0.0);
        snag += (1.0 - snag) * (1.0 - exp(-dt * 3.2));
      } else if (snag > 0.4) {
        // Start the pluck's clock where its own falling tension matches, so nothing jumps.
        snag = min(log(snag) / 12.0, -1e-3);
      } else if (snag > 0.0) {
        snag = max(snag - dt * 1.6, 0.0);
      } else if (snag < 0.0) {
        snag = select(snag - dt, 0.0, snag < -2.4);
      }
      st = vec4<f32>(lift, place, flut, snag);
    }
    textureStore(dataTextureA, coord, st);
  }

  // ── The pile remembers the pointer.
  let mem = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1)), 0), vec4<f32>(-1.0, -1.0, 0.0, 0.0), vec4<f32>(1.0)), live);
  let pa = p - was;
  let hseg = clamp(dot(pa, stroke) / max(dot(stroke, stroke), 1e-8), 0.0, 1.0);
  let reach = length(pa - stroke * hseg);
  let brush = exp(-reach * reach / mix(0.0022, 0.0046, env.w));
  let hold = 1.0 - clamp(brush * speed * mix(5.0, 9.0, env.w) * dt * 6.0, 0.0, 1.0);
  var nap = mix(stroke / max(length(stroke), 1e-5), mem.rg, hold) * exp(-dt * 0.13);
  // The tension wave shakes the pile upright again.
  nap *= 1.0 - clamp(loom.lift * 2.4 * dt, 0.0, 0.9);
  let press = clamp(max(mem.a * exp(-dt * 0.9), brush * env.w * 0.9), 0.0, 1.0);

  // ── Who is on top here, who is just under.
  var a: Hit;
  var b: Hit;
  a.z = -9.0;
  b.z = -9.0;
  var covA = 0.0;
  var covB = 0.0;
  for (var i = 0; i < VR_RIBBONS; i++) {
    if (!vrReach(i / 3, p, loom)) { continue; }
    let h = vrRibbon(i, p, loom, hands[i]);
    let foot = px / h.w;
    let cov = smoothstep(1.0 + foot, 1.0 - foot, abs(h.d));
    if (cov <= 0.0) { continue; }
    if (h.z > a.z) {
      b = a;
      covB = covA;
      a = h;
      covA = cov;
    } else if (h.z > b.z) {
      b = h;
      covB = cov;
    }
  }
  let bed = vrBed(p, loom);
  let bedTop = select(1, 0, (bed[0].z > bed[1].z && abs(bed[0].d) < 1.0) || abs(bed[1].d) >= 1.0);
  let bedHit = bed[bedTop];
  let bedGap = abs(bedHit.d) >= 1.0;

  // ── Shadows: look back along the light from each surface and see what is in the way.
  let zs = vec3<f32>(a.z, b.z, bedHit.z);
  let ups = vec3<f32>(a.up, b.up, 0.0);
  var shade = vec3<f32>(1.0);
  let toward = VR_LIGHT.xy / VR_LIGHT.z;
  for (var k = 0; k < 3; k++) {
    if ((k == 0 && covA <= 0.0) || (k == 1 && (covB <= 0.0 || covA >= 1.0)) || (k == 2 && covA >= 1.0)) { continue; }
    var lit = 1.0;
    for (var i = 0; i < VR_RIBBONS; i++) {
      let mid = VR_Z[i / 3] * loom.depth + 0.05 * hands[i].x;
      let gap0 = max(mid - zs[k], 0.014);
      if (!vrReach(i / 3, p + toward * gap0, loom)) { continue; }
      let h = vrRibbon(i, p + toward * gap0, loom, hands[i]);
      let over = h.z - zs[k];
      if (over < 0.004) { continue; }
      let gap = over + max(h.up - ups[k], 0.0);
      let soft = (0.10 + 3.6 * gap) * 0.071 / h.w;
      let block = smoothstep(1.0 + soft, 1.0 - soft, abs(h.d)) * smoothstep(0.004, 0.018, over);
      lit *= 1.0 - block * mix(0.80, 0.62, clamp(gap * 3.0, 0.0, 1.0));
    }
    shade[k] = lit;
  }

  // ── Picture.
  var col = vec3<f32>(0.004, 0.0025, 0.004);
  var glint = 0.0;
  var z = 0.05;
  if (covA < 1.0) {
    if (!bedGap) {
      var deep = loom;
      deep.slope *= 0.4;
      let c = vrShade(bedHit, deep, vec2<f32>(0.0), 0.0, shade.z, sheenP * 0.8, goldP * 0.5, env * vec4<f32>(1.0, 1.0, 0.3, 1.0), px * 1.6, 0.35);
      // Far down: dimmer and cooler, more so as the planes move apart.
      let edge = smoothstep(1.0, 0.94, abs(bedHit.d));
      let far = mix(0.62, 0.30, depthP);
      col = mix(col, c.col * vec3<f32>(0.86, 0.90, 1.08) * far, edge);
      z = 0.12;
    }
    if (covB > 0.0) {
      let c = vrShade(b, loom, nap, press, shade.y, sheenP, goldP, env, px, 1.0);
      col = mix(col, c.col, covB);
      glint = c.glint * covB;
      z = mix(z, clamp(0.30 + b.z, 0.0, 1.0), covB);
    }
  }
  if (covA > 0.0) {
    let c = vrShade(a, loom, nap, press, shade.x, sheenP, goldP, env, px, 1.0);
    // Contact: the ribbon darkens a touch where it dives under a neighbour.
    let dive = 1.0 - 0.18 * smoothstep(0.02, -0.03, a.z - VR_Z[0] * loom.depth);
    col = mix(col, c.col * dive, covA);
    glint = mix(glint, c.glint, covA);
    z = mix(z, clamp(0.34 + 1.2 * (a.z + a.up), 0.0, 0.98), covA);
  }

  // The wave's own gloss rides over every cloth, warm on the near side.
  col += (vec3<f32>(1.0, 0.80, 0.55) * 0.10 + col * 0.8) * loom.lift * clamp(0.5 + dot(loom.slope, -VR_LIGHT.xy) * 0.9, 0.0, 1.5);
  // Glints linger for a moment and bloom into small crosses.
  let after = clamp(max(glint, mem.b * exp(-dt * 6.0)), 0.0, 1.0);
  var star = 0.0;
  if (live) {
    let hi = vec2<i32>(dims) - 1;
    let lo = vec2<i32>(0, 1);
    let step1 = max(dimsF.y / 540.0, 1.0);
    for (var k = 1; k <= 3; k++) {
      let r = i32(round(f32(k) * step1 * 1.6));
      let wgt = 0.42 / f32(k * k);
      star += wgt * (textureLoad(dataTextureC, clamp(coord + vec2<i32>(r, 0), lo, hi), 0).b
            + textureLoad(dataTextureC, clamp(coord - vec2<i32>(r, 0), lo, hi), 0).b
            + textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, r), lo, hi), 0).b
            + textureLoad(dataTextureC, clamp(coord - vec2<i32>(0, r), lo, hi), 0).b);
    }
  }
  col += vec3<f32>(1.0, 0.80, 0.46) * (after * 0.30 + clamp(star, 0.0, 2.0) * 0.42) * mix(0.0, 1.5, goldP);
  // Mids warm the room.
  col *= 1.0 + vec3<f32>(0.22, 0.13, 0.05) * env.y;

  let vig = suv - 0.5;
  col *= 1.0 - 0.60 * smoothstep(0.12, 0.60, dot(vig, vig) * 1.3);
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = vrAces(hdr * 1.05);
  // Ribbon is solid; the bed under it lets a little of the next layer through its gaps.
  let cover = 1.0 - (1.0 - covA) * (1.0 - covB);
  let alpha = clamp(mix(select(0.90, 0.62, bedGap), 1.0, cover) + 0.2 * after, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(z, 0.0, 1.0), 0.0, 0.0, 0.0));
  if (coord.y > 0) {
    textureStore(dataTextureA, coord, vec4<f32>(nap, after, press));
  }
}
