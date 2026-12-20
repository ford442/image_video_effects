// ═══════════════════════════════════════════════════════════════════════════════
//  gen-gingerbread-sdf-village
//
//  Category: generative
//  Features: raymarching, mouse-driven, audio-reactive, generated-depth
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas: curling chimney smoke from every built cottage; frosted-window
//         candlelight (edge frost + a flickering candle scattered by it);
//         parallax snow planes (layers slide against the orbit by depth, two
//         far planes added); audio twinkle (icing glints on treble, windows
//         pulse ring by ring from the square on bass).
//
//  A small raymarched gingerbread village on moonlit snow.
//    - Gingerbread cottages on a 5 x 5 lot grid (Village Size fills the lots
//      from the square outward), each with its own proportions, a gable roof
//      frosted with dripping icing and sprinkles, a chimney, piped icing on the
//      corners and window frames, warm candy-glass windows with icing muntins,
//      a chocolate door facing the square, and two gumdrops by the step.
//    - A frosted tree in the square with a spiral string of twinkling bulbs, a
//      gold star and four candy canes around it.
//    - Windows spill warm light onto the snow; the snow glitters under the moon;
//      soft moon shadows and ambient occlusion.
//    - Falling snow in four depth layers that pass behind nearer cottages.
//    - Chimney smoke curls up from every cottage, leaning downwind, moonlit grey
//      with a warm underside; more hearth (Window Glow), more smoke.
//    - Windows are frosted at their edges, with a candle low in each pane.
//    - Six snow planes slide against the camera orbit by their depth, so the
//      snow parallaxes with the village instead of sitting on the screen.
//    - The camera circles slowly; the pointer steers the orbit and the tilt.
//  Audio: bass swells the windows (a pulse that rolls outward ring by ring from
//  the square), mids twinkle the tree, treble the snow glitter and icing glints.
//
//  Orientation: generator stage, storage row 0 at the screen bottom, so +y in
//  storage is screen-up and the pointer acts at 1 - mouse.y.
//  A packing: HDR display RGB (pre-ACES) + coverage alpha; not read back.
//  Depth: 1 near, 0 at the far limit and in the sky.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Village Size, y=Snowfall, z=Window Glow, w=Camera Height

const TAU: f32 = 6.2831853;
const CELL: f32 = 3.2;        // lot size
const GRID: f32 = 2.0;        // lots -2..2 on each axis
const MAX_T: f32 = 45.0;
const MAX_STEPS: i32 = 140;
const ROOF_TOP: f32 = 2.6;    // nothing in the village stands higher than this

// ── hashes and noise ────────────────────────────────────────────────────────────
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash42(p: vec2<f32>) -> vec4<f32> {
  var p4 = fract(vec4<f32>(p.xyxy) * vec4<f32>(0.1031, 0.1030, 0.0973, 0.1099));
  p4 += dot(p4, p4.wzxy + 33.33);
  return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  let a = hash12(i);
  let b = hash12(i + vec2<f32>(1.0, 0.0));
  let c = hash12(i + vec2<f32>(0.0, 1.0));
  let d = hash12(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, s.x), mix(c, d, s.x), s.y);
}

// ── SDF primitives ──────────────────────────────────────────────────────────────
fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
  let q = abs(p) - b;
  return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdBox2(p: vec2<f32>, b: vec2<f32>) -> f32 {
  let q = abs(p) - b;
  return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0);
}

// Isosceles triangle, apex at the origin, base at y = q.y (iq).
fn sdTriIso(pIn: vec2<f32>, q: vec2<f32>) -> f32 {
  let p = vec2<f32>(abs(pIn.x), pIn.y);
  let a = p - q * clamp(dot(p, q) / dot(q, q), 0.0, 1.0);
  let b = p - q * vec2<f32>(clamp(p.x / q.x, 0.0, 1.0), 1.0);
  let s = -sign(q.y);
  let d = min(vec2<f32>(dot(a, a), s * (p.x * q.y - p.y * q.x)),
              vec2<f32>(dot(b, b), s * (p.y - q.y)));
  return -sqrt(d.x) * sign(d.y);
}

// Capped cone centred on the origin, half-height h, bottom radius r1, top r2 (iq).
fn sdCappedCone(p: vec3<f32>, h: f32, r1: f32, r2: f32) -> f32 {
  let q = vec2<f32>(length(p.xz), p.y);
  let k1 = vec2<f32>(r2, h);
  let k2 = vec2<f32>(r2 - r1, 2.0 * h);
  let ca = vec2<f32>(q.x - min(q.x, select(r2, r1, q.y < 0.0)), abs(q.y) - h);
  let cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
  let s = select(1.0, -1.0, cb.x < 0.0 && ca.y < 0.0);
  return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

fn sdEllipsoid(p: vec3<f32>, r: vec3<f32>) -> f32 {
  let k0 = length(p / r);
  let k1 = length(p / (r * r));
  return k0 * (k0 - 1.0) / max(k1, 1e-4);
}

fn sdCapsuleY(p: vec3<f32>, h: f32, r: f32) -> f32 {
  let q = vec3<f32>(p.x, p.y - clamp(p.y, 0.0, h), p.z);
  return length(q) - r;
}

// ── the lot under a point ───────────────────────────────────────────────────────
struct Lot {
  q: vec3<f32>,      // point in the cottage's own frame (door on +z)
  size: vec3<f32>,   // half width, half wall height, half depth
  roofH: f32,
  h: vec4<f32>,
  cell: vec2<f32>,
  isTree: bool,
  built: bool,
  bound: f32,        // safe step: distance to the walls shared with neighbour lots
};

fn lotAt(p: vec3<f32>) -> Lot {
  var lot: Lot;
  let c = clamp(round(p.xz / CELL), vec2<f32>(-GRID), vec2<f32>(GRID));
  var q = p - vec3<f32>(c.x * CELL, 0.0, c.y * CELL);
  let half = CELL * 0.5;
  // Footprints stay within 1.05 of the lot centre, so a neighbour's cottage is at
  // least 0.5 past the shared wall: distance to that wall + 0.35 never overshoots.
  let bx = min(select(half - q.x, 1e3, c.x >= GRID), select(half + q.x, 1e3, c.x <= -GRID));
  let bz = min(select(half - q.z, 1e3, c.y >= GRID), select(half + q.z, 1e3, c.y <= -GRID));
  lot.bound = min(bx, bz) + 0.35;
  lot.cell = c;
  let h = hash42(c + vec2<f32>(17.0, 41.0));
  lot.h = h;
  lot.isTree = c.x == 0.0 && c.y == 0.0;
  // Village Size fills lots from the square outward, in a hashed order.
  let ring = max(abs(c.x), abs(c.y));
  lot.built = !lot.isTree && (h.x * 0.75 + ring * 0.12) < 0.12 + u.zoom_params.x * 0.9;
  if (!lot.isTree) {
    q.x -= (h.z - 0.5) * 0.4;
    q.z -= (h.w - 0.5) * 0.4;
    // Doors face the square: turn the cottage so its +z points toward the centre lot.
    let toC = -c;
    if (abs(toC.x) > abs(toC.y)) {
      q = select(vec3<f32>(q.z, q.y, -q.x), vec3<f32>(-q.z, q.y, q.x), toC.x > 0.0);
    } else if (toC.y < 0.0) {
      q = vec3<f32>(-q.x, q.y, -q.z);
    }
  }
  lot.q = q;
  lot.size = vec3<f32>(0.5 + 0.28 * fract(h.x * 7.13),
                       0.36 + 0.22 * fract(h.y * 5.31),
                       0.45 + 0.24 * fract(h.z * 3.77));
  lot.roofH = 0.38 + 0.3 * fract(h.w * 4.19);
  return lot;
}

// x = distance, y = material
// 1 snow  2 gingerbread wall  3 roof  4 gumdrop  5 tree  6 star  7 trunk  8 candy cane
// Idea 1: world-space top of a lot's chimney, the inverse of lotAt's frame for
// the chimney box in sdCottage. w = 1 when the lot is built, 0 otherwise.
fn chimneyTop(c: vec2<f32>) -> vec4<f32> {
  let h = hash42(c + vec2<f32>(17.0, 41.0));
  let ring = max(abs(c.x), abs(c.y));
  let isTree = c.x == 0.0 && c.y == 0.0;
  let built = !isTree && (h.x * 0.75 + ring * 0.12) < 0.12 + u.zoom_params.x * 0.9;
  let w = 0.5 + 0.28 * fract(h.x * 7.13);
  let hw = 0.36 + 0.22 * fract(h.y * 5.31);
  let d = 0.45 + 0.24 * fract(h.z * 3.77);
  let rh = 0.38 + 0.3 * fract(h.w * 4.19);
  let q = vec3<f32>(w * 0.45, 2.0 * hw + rh + rh * 0.1, -d * 0.4);
  var q0 = q;
  let toC = -c;
  if (abs(toC.x) > abs(toC.y)) {
    q0 = select(vec3<f32>(-q.z, q.y, q.x), vec3<f32>(q.z, q.y, -q.x), toC.x > 0.0);
  } else if (toC.y < 0.0) {
    q0 = vec3<f32>(-q.x, q.y, -q.z);
  }
  let wp = q0 + vec3<f32>(c.x * CELL + (h.z - 0.5) * 0.4, 0.0, c.y * CELL + (h.w - 0.5) * 0.4);
  return vec4<f32>(wp, select(0.0, 1.0, built));
}

fn sdCottage(lot: Lot) -> vec2<f32> {
  let q = lot.q;
  let w = lot.size.x;
  let hw = lot.size.y;
  let d = lot.size.z;
  let rh = lot.roofH;

  var body = sdBox(q - vec3<f32>(0.0, hw, 0.0), vec3<f32>(w, hw, d)) - 0.02;
  let winY = hw * 1.15;
  let winZ = sdBox(vec3<f32>(abs(q.x) - w * 0.5, q.y - winY, abs(q.z) - d), vec3<f32>(0.11, 0.13, 0.05));
  let winX = sdBox(vec3<f32>(abs(q.x) - w, q.y - winY, q.z), vec3<f32>(0.05, 0.13, 0.13));
  let door = sdBox(vec3<f32>(q.x, q.y - 0.24, q.z - d), vec3<f32>(0.12, 0.24, 0.05));
  body = max(body, -min(min(winZ, winX), door));

  let apexY = 2.0 * hw + rh;
  let chimney = sdBox(q - vec3<f32>(w * 0.45, apexY - rh * 0.35, -d * 0.4), vec3<f32>(0.08, rh * 0.45, 0.08));
  body = min(body, chimney);

  let tri = sdTriIso(vec2<f32>(q.x, apexY - q.y), vec2<f32>(w + 0.14, rh + 0.08));
  let ez = abs(q.z) - (d + 0.1);
  let wv = vec2<f32>(tri, ez);
  let roof = min(max(wv.x, wv.y), 0.0) + length(max(wv, vec2<f32>(0.0))) - 0.015;

  let gq = vec3<f32>(abs(q.x) - (w * 0.62), q.y - 0.06, q.z - (d + 0.24));
  let gum = sdEllipsoid(gq, vec3<f32>(0.09, 0.1, 0.09));

  var res = vec2<f32>(body, 2.0);
  if (roof < res.x) { res = vec2<f32>(roof, 3.0); }
  if (gum < res.x) { res = vec2<f32>(gum, 4.0); }
  return res;
}

fn sdSquare(q: vec3<f32>) -> vec2<f32> {
  let trunk = sdBox(q - vec3<f32>(0.0, 0.18, 0.0), vec3<f32>(0.08, 0.18, 0.08));
  let t1 = sdCappedCone(q - vec3<f32>(0.0, 0.72, 0.0), 0.42, 0.85, 0.32);
  let t2 = sdCappedCone(q - vec3<f32>(0.0, 1.28, 0.0), 0.36, 0.66, 0.2);
  let t3 = sdCappedCone(q - vec3<f32>(0.0, 1.8, 0.0), 0.32, 0.46, 0.02);
  let tree = min(t1, min(t2, t3));
  let sp = q - vec3<f32>(0.0, 2.24, 0.0);
  let star = (abs(sp.x) * 1.4 + abs(sp.y) + abs(sp.z) * 2.5 - 0.15) * 0.36;

  // Four candy canes on the diagonals, hooks turned away from the tree.
  let cq = vec3<f32>(abs(q.x), q.y, abs(q.z)) - vec3<f32>(0.85, 0.0, 0.85);
  let stick = sdCapsuleY(cq, 0.46, 0.035);
  let along = (cq.x + cq.z) * 0.7071;
  let side = (cq.x - cq.z) * 0.7071;
  let ring = length(vec2<f32>(along - 0.092, cq.y - 0.46)) - 0.092;
  let hook = max(length(vec2<f32>(ring, side)) - 0.035, 0.46 - cq.y);
  let cane = min(stick, hook);

  var res = vec2<f32>(tree, 5.0);
  if (trunk < res.x) { res = vec2<f32>(trunk, 7.0); }
  if (star < res.x) { res = vec2<f32>(star, 6.0); }
  if (cane < res.x) { res = vec2<f32>(cane, 8.0); }
  return res;
}

fn snowHeight(xz: vec2<f32>) -> f32 {
  return 0.06 * (vnoise(xz * 0.9) - 0.5) + 0.025 * (vnoise(xz * 2.7 + 11.0) - 0.5);
}

// x = distance, y = material, z = safe step bound
fn map(p: vec3<f32>) -> vec3<f32> {
  var res = vec2<f32>(p.y - snowHeight(p.xz), 1.0);
  if (p.y > ROOF_TOP) {
    return vec3<f32>(min(res.x, p.y - ROOF_TOP + 0.05), res.y, 1e3);
  }
  let lot = lotAt(p);
  if (lot.isTree) {
    let s = sdSquare(lot.q);
    if (s.x < res.x) { res = s; }
  } else if (lot.built) {
    let c = sdCottage(lot);
    if (c.x < res.x) { res = c; }
  }
  return vec3<f32>(res, lot.bound);
}

fn calcNormal(p: vec3<f32>, eps: f32) -> vec3<f32> {
  let k = vec2<f32>(1.0, -1.0);
  return normalize(k.xyy * map(p + k.xyy * eps).x +
                   k.yyx * map(p + k.yyx * eps).x +
                   k.yxy * map(p + k.yxy * eps).x +
                   k.xxx * map(p + k.xxx * eps).x);
}

fn softShadow(ro: vec3<f32>, rd: vec3<f32>) -> f32 {
  var res = 1.0;
  var t = 0.03;
  for (var i = 0; i < 28; i++) {
    let p = ro + rd * t;
    if (p.y > ROOF_TOP) { break; }
    let h = map(p).x;
    res = min(res, 10.0 * h / t);
    if (res < 0.02) { break; }
    t += clamp(h, 0.03, 0.4);
  }
  return clamp(res, 0.0, 1.0);
}

fn calcAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
  var occ = 0.0;
  var sca = 1.0;
  for (var i = 1; i <= 4; i++) {
    let h = 0.05 * f32(i);
    occ += (h - map(p + n * h).x) * sca;
    sca *= 0.7;
  }
  return clamp(1.0 - 2.5 * occ, 0.0, 1.0);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn skyColor(rd: vec3<f32>, moonDir: vec3<f32>, time: f32) -> vec3<f32> {
  let up = clamp(rd.y, 0.0, 1.0);
  var col = mix(vec3<f32>(0.05, 0.06, 0.14), vec3<f32>(0.006, 0.012, 0.045), pow(up, 0.6));
  // stars on a fixed azimuth / elevation lattice (80 cells round, so no seam)
  let sv = vec2<f32>((atan2(rd.z, rd.x) / TAU + 0.5) * 80.0, up * 26.0);
  let cell = floor(sv);
  let r = hash42(cell + vec2<f32>(3.0, 9.0));
  let sd = length(fract(sv) - 0.5 - (r.yz - 0.5) * 0.6);
  let star = step(0.86, r.x) * smoothstep(0.08, 0.0, sd) * (0.6 + 0.4 * sin(time * (0.6 + r.w) + r.w * TAU));
  col += vec3<f32>(0.9, 0.92, 1.0) * star * smoothstep(0.05, 0.25, up) * 1.4;
  // moon and its halo
  let md = dot(rd, moonDir);
  col += vec3<f32>(1.0, 0.97, 0.88) * smoothstep(0.99935, 0.9996, md) * 3.0;
  col += vec3<f32>(0.35, 0.42, 0.65) * pow(max(md, 0.0), 60.0) * 0.5;
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= vec2<i32>(dims))) {
    return;
  }
  let res = vec2<f32>(dims);
  // y up: the generator stage shows storage row 0 at the bottom
  let uv = (vec2<f32>(gid.xy) + 0.5 - 0.5 * res) / res.y;
  let time = u.config.x;

  let villageSize = u.zoom_params.x;
  let snowfall = u.zoom_params.y;
  let windowGlow = u.zoom_params.z;
  let camHeight = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);

  // Camera: a slow constant orbit, offset by the pointer; Camera Height lifts it.
  let az = time * 0.06 + (mouse.x - 0.5) * 3.1;
  let camR = 9.0 - camHeight * 1.8 + villageSize * 1.2;
  let ro = vec3<f32>(sin(az) * camR, 1.1 + camHeight * 5.0, cos(az) * camR);
  let ta = vec3<f32>(0.0, 0.7 + (mouse.y - 0.5) * 1.2, 0.0);
  let fwd = normalize(ta - ro);
  let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
  let upv = cross(right, fwd);
  let rd = normalize(uv.x * right + uv.y * upv + 1.6 * fwd);

  let moonDir = normalize(vec3<f32>(-0.55, 0.62, -0.42));
  let moonCol = vec3<f32>(0.55, 0.65, 0.95) * 1.15;
  let warm = vec3<f32>(1.0, 0.56, 0.2);
  let glowAmt = windowGlow * (0.85 + 0.15 * sin(time * 1.7) * sin(time * 2.9) + bass * 0.5);

  // ── march ──
  var t = 0.05;
  var hit = false;
  var mat = 0.0;
  for (var i = 0; i < MAX_STEPS; i++) {
    let p = ro + rd * t;
    if (p.y > ROOF_TOP + 0.1 && rd.y > 0.0) { break; }
    let m = map(p);
    if (m.x < 0.001 * (1.0 + t)) {
      hit = true;
      mat = m.y;
      break;
    }
    t += max(min(m.x, m.z) * 0.85, 0.002);
    if (t > MAX_T) { break; }
  }

  let horizon = vec3<f32>(0.05, 0.06, 0.14);
  var col = skyColor(rd, moonDir, time);
  var alpha = 0.22;
  var depth = 0.0;

  if (hit) {
    let p = ro + rd * t;
    let n = calcNormal(p, 0.0008 * (1.0 + t));
    let v = -rd;
    let lot = lotAt(p);
    let q = lot.q;
    let w = lot.size.x;
    let hw = lot.size.y;
    let dd = lot.size.z;

    var albedo = vec3<f32>(0.85, 0.9, 1.0);
    var emit = vec3<f32>(0.0);
    var gloss = 0.0;      // 0 matte .. 1 glossy
    var glintMask = 0.0;  // Idea 4: sugar-crystal glints on icing
    let ringK = max(abs(lot.cell.x), abs(lot.cell.y));
    // Idea 4: on bass the windows pulse in a wave that rolls outward ring by ring.
    let ringPulse = 1.0 + bass * 0.8 * (0.5 + 0.5 * sin(time * 5.0 - ringK * 1.8));

    if (mat < 1.5) {
      // snow: blue-white, glitter facets under the moon
      albedo = vec3<f32>(0.82, 0.88, 1.0);
      let g = hash42(floor(p.xz * 55.0));
      let glint = step(0.993, g.x) * pow(max(dot(reflect(rd, n), moonDir), 0.0), 6.0);
      emit += vec3<f32>(0.9, 0.95, 1.0) * glint * (1.2 + treble * 2.0);
    } else if (mat < 2.5) {
      // gingerbread walls
      let bake = vnoise(p.xz * 9.0 + p.y * 7.0) * 0.5 + vnoise(vec2<f32>(p.x + p.z, p.y) * 23.0) * 0.5;
      albedo = vec3<f32>(0.45, 0.21, 0.075) * (0.78 + 0.35 * bake);
      let corner = min(w - abs(q.x), dd - abs(q.z));
      albedo *= 0.72 + 0.28 * smoothstep(0.0, 0.08, corner);
      var icing = (1.0 - smoothstep(0.012, 0.028, corner)) * step(q.y, 2.0 * hw);
      let wallGlints = vec2<f32>(p.y * 44.0, (p.x + p.z) * 44.0);
      // window frames, panes and muntins (gable ends and long sides)
      let winY = hw * 1.15;
      let onZ = abs(q.z) > dd - 0.08;
      let onX = abs(q.x) > w - 0.08;
      let wl = select(vec2<f32>(q.z, q.y - winY), vec2<f32>(abs(q.x) - w * 0.5, q.y - winY), onZ);
      let wr = sdBox2(wl, vec2<f32>(0.11, 0.13));
      if (onZ || onX) {
        let wave = 0.004 * sin((wl.x + wl.y) * 90.0);
        icing = max(icing, (1.0 - smoothstep(0.022, 0.03, abs(wr - 0.012 + wave))) * step(-0.02, wr));
        let recessed = select(abs(q.x) < w - 0.015, abs(q.z) < dd - 0.015, onZ);
        if (wr < 0.0 && recessed) {
          let muntin = 1.0 - smoothstep(0.008, 0.014, min(abs(wl.x), abs(wl.y)));
          let flick = 0.8 + 0.2 * hash12(lot.cell * 3.1 + sign(wl) + floor(time * 0.6 + lot.h.y * 4.0));
          // Idea 2: frost creeps in from the frame (fern-ragged), and a candle
          // stands low in the pane; the frost scatters its glow wider.
          let fern = vnoise(wl * 70.0 + lot.cell * 9.0) * 0.6 + vnoise(wl * 160.0 + 3.0) * 0.4;
          let frost = smoothstep(0.045, 0.0, -wr - 0.04 * fern);
          let cp = (wl - vec2<f32>(0.0, -0.06)) * vec2<f32>(1.7, 1.0);
          let sig = 0.03 + 0.045 * frost;
          let candleFl = 0.86 + 0.14 * sin(time * 8.7 + lot.h.x * 20.0) * sin(time * 5.3 + lot.h.y * 11.0);
          let candle = exp(-dot(cp, cp) / (sig * sig)) * candleFl;
          let pane = warm * 2.4 * glowAmt * flick * (0.75 + 0.25 * smoothstep(-0.13, 0.13, wl.y)) * (1.0 - 0.5 * frost);
          let frostGlow = vec3<f32>(1.0, 0.84, 0.66) * frost * glowAmt * (0.7 + 1.4 * candle);
          emit += (pane + frostGlow + vec3<f32>(1.0, 0.72, 0.34) * candle * 3.2 * glowAmt) * (1.0 - muntin) * ringPulse;
          albedo = mix(vec3<f32>(0.2, 0.06, 0.02), vec3<f32>(0.95), muntin);
          icing = max(icing, muntin);
        }
      }
      // chocolate door with an icing frame
      let dl = vec2<f32>(q.x, q.y - 0.24);
      let dr = sdBox2(dl, vec2<f32>(0.12, 0.24));
      if (q.z > dd - 0.08) {
        icing = max(icing, (1.0 - smoothstep(0.016, 0.026, abs(dr - 0.01))) * step(-0.02, dr));
        if (dr < 0.0 && q.z < dd - 0.015) {
          albedo = vec3<f32>(0.13, 0.055, 0.025) * (0.8 + 0.4 * step(0.5, fract(dl.y * 9.0)));
          gloss = 0.5;
          icing = 0.0;
        }
      }
      albedo = mix(albedo, vec3<f32>(0.96, 0.94, 0.9), icing);
      gloss = max(gloss, icing * 0.35);
      let wg = hash42(floor(wallGlints) + lot.cell * 13.0);
      let wgd = length(fract(wallGlints) - 0.5 - (wg.yz - 0.5) * 0.6);
      let wtw = 0.5 + 0.5 * sin(time * (2.0 + 3.0 * wg.w) + wg.w * TAU);
      glintMask = icing * step(0.9, wg.x) * smoothstep(0.2, 0.0, wgd) * wtw * wtw;
    } else if (mat < 3.5) {
      // roof: icing frosting with a dripping edge and sprinkles over gingerbread shingles
      let apexY = 2.0 * hw + lot.roofH;
      let down = apexY - q.y;
      let drip = lot.roofH * 0.55 + 0.045 * sin(q.z * 27.0 + lot.h.x * 9.0) + 0.03 * sin(q.z * 61.0 + lot.h.y * 5.0)
               + 0.05 * smoothstep(0.85, 1.0, sin(q.z * 13.0 + lot.h.z * 7.0));
      let frost = 1.0 - smoothstep(drip - 0.012, drip + 0.012, down);
      let row = down * 13.0;
      let rowOdd = floor(row) - 2.0 * floor(row * 0.5);
      let shingle = smoothstep(0.72, 0.95, fract(q.z * 6.0 + 0.5 * rowOdd)) + smoothstep(0.85, 0.98, fract(row));
      let roofCol = vec3<f32>(0.36, 0.16, 0.055) * (1.0 - 0.3 * min(shingle, 1.0)) * (0.85 + 0.3 * vnoise(q.xz * 19.0));
      let sc = vec2<f32>(q.z * 11.0, down * 11.0);
      let sh = hash42(floor(sc) + lot.cell * 7.0);
      let sprinkle = step(0.8, sh.x) * smoothstep(0.16, 0.08, length(fract(sc) - 0.5 - (sh.yz - 0.5) * 0.5));
      let spCol = select(select(vec3<f32>(0.1, 0.55, 0.2), vec3<f32>(0.85, 0.1, 0.12), sh.w > 0.33),
                         vec3<f32>(0.95, 0.75, 0.15), sh.w > 0.66);
      let frostCol = mix(vec3<f32>(0.96, 0.95, 0.92), spCol, sprinkle);
      albedo = mix(roofCol, frostCol, frost);
      gloss = frost * 0.45;
      let gc = vec2<f32>(q.z * 38.0, down * 38.0);
      let gh = hash42(floor(gc) + lot.cell * 13.0 + 5.0);
      let gd = length(fract(gc) - 0.5 - (gh.yz - 0.5) * 0.6);
      let tw = 0.5 + 0.5 * sin(time * (2.0 + 3.0 * gh.w) + gh.w * TAU);
      glintMask = frost * (1.0 - sprinkle) * step(0.9, gh.x) * smoothstep(0.2, 0.0, gd) * tw * tw;
    } else if (mat < 4.5) {
      // gumdrops: sugared, a little translucent
      let gh = hash12(lot.cell * 5.7 + sign(q.x));
      albedo = select(select(vec3<f32>(0.1, 0.6, 0.18), vec3<f32>(0.85, 0.08, 0.1), gh > 0.33),
                      select(vec3<f32>(0.95, 0.45, 0.05), vec3<f32>(0.5, 0.12, 0.6), gh > 0.83), gh > 0.66);
      let sugar = step(0.75, hash12(floor(p.xz * 140.0 + p.y * 90.0)));
      albedo = mix(albedo, vec3<f32>(1.0), sugar * 0.35);
      emit += albedo * 0.12 * (0.6 + 0.4 * glowAmt);
      gloss = 0.3;
    } else if (mat < 5.5) {
      // tree: dark needles, snow on the upper surfaces, a spiral of bulbs
      let needle = vnoise(vec2<f32>(atan2(q.z, q.x) * 6.0, q.y * 18.0));
      albedo = vec3<f32>(0.03, 0.17, 0.08) * (0.7 + 0.6 * needle);
      let snowCap = smoothstep(0.55, 0.85, n.y + 0.25 * (vnoise(q.xz * 9.0) - 0.5));
      albedo = mix(albedo, vec3<f32>(0.85, 0.9, 1.0), snowCap);
      let a01 = atan2(q.z, q.x) / TAU;
      let H = q.y * 1.3 + a01;
      let wireD = abs(fract(H + 0.5) - 0.5);
      let T = a01 * 12.0;                     // 12 bulbs a turn: integer, so no seam
      let bulbD = length(vec2<f32>((fract(T + 0.5) - 0.5) * 0.55, wireD * 1.6));
      let bid = floor(T + 0.5) + 12.0 * round(H);
      let bh = hash12(vec2<f32>(bid, 7.0));
      let bulbCol = select(select(vec3<f32>(1.0, 0.12, 0.08), vec3<f32>(1.0, 0.72, 0.2), bh > 0.3),
                           select(vec3<f32>(0.15, 0.9, 0.3), vec3<f32>(0.25, 0.45, 1.0), bh > 0.8), bh > 0.6);
      let twinkle = 0.65 + 0.35 * sin(time * (1.1 + bh) + bh * TAU) + mids * 0.6;
      let bulb = smoothstep(0.09, 0.02, bulbD);
      emit += bulbCol * (bulb * 3.0 + smoothstep(0.3, 0.0, bulbD) * 0.35) * max(twinkle, 0.15);
      emit += vec3<f32>(0.35, 0.3, 0.2) * smoothstep(0.02, 0.0, wireD) * 0.1;
    } else if (mat < 6.5) {
      albedo = vec3<f32>(1.0, 0.8, 0.35);
      emit += vec3<f32>(1.0, 0.82, 0.4) * (2.6 + 0.4 * sin(time * 1.3) + bass * 1.2);
      gloss = 1.0;
    } else if (mat < 7.5) {
      albedo = vec3<f32>(0.2, 0.1, 0.05);
    } else {
      // candy cane: red and white diagonal stripes
      let stripe = step(0.5, fract((p.y + (p.x + p.z) * 0.6) * 8.0));
      albedo = mix(vec3<f32>(0.95, 0.95, 0.92), vec3<f32>(0.8, 0.04, 0.06), stripe);
      gloss = 0.7;
    }

    // ── lighting ──
    let sha = softShadow(p + n * 0.01, moonDir);
    let ao = calcAO(p, n);
    let dif = max(dot(n, moonDir), 0.0) * sha;
    let hv = normalize(moonDir + v);
    let spe = pow(max(dot(n, hv), 0.0), mix(8.0, 90.0, gloss)) * sha * gloss;
    let amb = mix(vec3<f32>(0.05, 0.06, 0.12), vec3<f32>(0.12, 0.14, 0.26), n.y * 0.5 + 0.5);
    col = albedo * (moonCol * dif + amb * ao) + moonCol * spe * 0.6;

    // Warm window light spilling onto whatever stands near a lit cottage,
    // and the tree's coloured glow around the square.
    if (lot.built) {
      let boxD = sdBox(q - vec3<f32>(0.0, hw, 0.0), lot.size);
      let facing = 0.5 + 0.5 * max(n.y, 0.0);
      col += albedo * warm * exp(-max(boxD, 0.0) * 2.6) * glowAmt * 0.45 * facing * ao * ringPulse;
    }
    // Idea 4: icing glints catch the moon; treble sets how hard they flash
    // (the twinkle rate is constant).
    let glintSpec = 0.35 + 0.65 * pow(max(dot(reflect(rd, n), moonDir), 0.0), 3.0);
    emit += vec3<f32>(1.0, 0.97, 0.92) * glintMask * glintSpec * (0.5 + 3.0 * treble) * sha;
    if (lot.isTree) {
      let tr = length(q.xz);
      col += albedo * vec3<f32>(0.8, 0.5, 0.4) * exp(-max(tr - 0.6, 0.0) * 1.8) * 0.18 * (0.8 + mids * 0.5) * ao;
    }
    col += emit;

    // distance haze toward the horizon colour
    col = mix(col, horizon, 1.0 - exp(-t * 0.035));
    alpha = 1.0;
    depth = clamp(1.0 - t / MAX_T, 0.0, 1.0);
  }

  let sceneT = select(1e4, t, hit);

  // ── Idea 1: chimney smoke. Each built cottage's chimney breathes a plume that
  // leans downwind and curls as it rises; puffs travel up it. The ray's closest
  // approach to the plume's axis gives the density; the scene occludes it. ──
  let smokeAmt = clamp(windowGlow, 0.0, 1.5);
  if (smokeAmt > 0.001) {
    let wind = normalize(vec3<f32>(0.8, 0.0, 0.35));
    let axis = normalize(vec3<f32>(0.0, 1.0, 0.0) + wind * 0.5);
    let PLUME_H = 1.7;
    for (var lz = -2; lz <= 2; lz++) {
      for (var lx = -2; lx <= 2; lx++) {
        let ch = chimneyTop(vec2<f32>(f32(lx), f32(lz)));
        if (ch.w < 0.5) { continue; }
        let w0 = ro - ch.xyz;
        let b = dot(rd, axis);
        let den = max(1.0 - b * b, 1e-4);
        let sAlong = (dot(axis, w0) - b * dot(rd, w0)) / den;
        if (sAlong < 0.0 || sAlong > PLUME_H) { continue; }
        let seed = f32(lx * 7 + lz * 13);
        let curl = vec3<f32>(sin(sAlong * 3.1 - time * 1.3 + seed), 0.0, cos(sAlong * 2.6 - time * 1.1 + seed * 1.7))
                 * 0.13 * sAlong;
        let pc = ch.xyz + axis * sAlong + curl;
        let tc = dot(pc - ro, rd);
        if (tc < 0.0 || tc > sceneT) { continue; }
        let dist = length(cross(pc - ro, rd));
        let rad = 0.06 + 0.24 * sAlong / PLUME_H;
        let puff = 0.5 + 0.5 * vnoise(vec2<f32>(sAlong * 3.6 - time * 0.9, seed * 3.7));
        let wisp = 0.7 + 0.3 * vnoise(vec2<f32>(dist * 30.0, sAlong * 6.0 - time * 0.7 + seed));
        let dens = exp(-dist * dist / (rad * rad)) * smoothstep(0.0, 0.08, sAlong)
                 * (1.0 - sAlong / PLUME_H) * (1.0 - sAlong / PLUME_H) * puff * wisp;
        let a = clamp(0.8 * dens * smokeAmt, 0.0, 0.85);
        var smokeCol = vec3<f32>(0.3, 0.33, 0.42) * (0.8 + 0.4 * puff)
                     + warm * 0.35 * glowAmt * exp(-sAlong * 3.0);
        smokeCol = mix(smokeCol, horizon, 1.0 - exp(-tc * 0.035));
        col = mix(col, smokeCol, a);
        alpha = max(alpha, a);
      }
    }
  }

  // ── falling snow: six depth planes, hidden behind nearer cottages. Idea 3:
  // each plane slides against the camera orbit by its depth D (screen shift
  // 1.6·az·(1 − R/D) for a nominal orbit radius R = 9), so near flakes cross
  // the frame and far ones drift with the sky. ──
  for (var i = 0; i < 6; i++) {
    let fi = f32(i);
    let layerDepth = 2.5 + fi * 4.0;
    if (sceneT < layerDepth) { continue; }
    let scale = 6.0 + fi * 5.0;
    let sway = 0.35 * sin(time * 0.4 + fi * 1.7 + uv.y * 2.0);
    let parallax = 1.6 * az * (1.0 - 9.0 / layerDepth);
    let sp = (uv - vec2<f32>(parallax, 0.0)) * scale + vec2<f32>(sway, time * (1.1 + 0.45 * fi));
    let cell = floor(sp);
    let r = hash42(cell + vec2<f32>(fi * 31.7, fi * 11.3));
    let density = snowfall * (0.6 - fi * 0.08);
    if (r.x < density) {
      let fpos = fract(sp) - 0.5 - (r.yz - 0.5) * 0.6;
      let rad = (0.05 + 0.07 * r.w) * (1.0 - fi * 0.12);
      let flake = smoothstep(rad, rad * 0.25, length(fpos));
      let a = flake * (0.9 - fi * 0.15);
      col = mix(col, vec3<f32>(0.9, 0.94, 1.0), a);
      alpha = max(alpha, a);
    }
  }

  col = min(col, vec3<f32>(12.0));   // emissive clamp before ACES
  textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
  let display = aces(col * 1.15);
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
