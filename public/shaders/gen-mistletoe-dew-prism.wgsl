// ═══════════════════════════════════════════════════════════════════
//  Mistletoe Dew Prism
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas: a forked mistletoe bough that hangs from one nail and swings as a damped
//         pendulum, tips lagging the stem; dewdrops as real little lenses that show the
//         candles and the stars upside down, each colour bent by its own amount; every
//         drop throws two prism fans, a warm one away from the candles and a cold one
//         away from the stars, that light the leaves and pearls they cross; a shaken
//         bough drops its dew and slowly beads up again; each hanging drop also holds the
//         leaf or pearl it hangs from, upside down as a crescent in its base, and a bowed
//         four-pane window on its shoulder; past its focus a drop's light closes into a
//         thin rainbow ring that shows only on the leaves and pearls it lands on; a
//         sweeping pointer sets nearby drops wobbling and the fine dew on the leaves
//         running together; a click also throws a sinking cloud of twinkling mist
//  A packing: raw (caustic afterglow r, g, b in 0..4, cover 0..1) from row 1 up.
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y in 0..1, y up),
//         1 = (eased bass, mids, treble, held), 2 = (bough angle, angular speed, brush
//         energy 0..1, 0).
// ═══════════════════════════════════════════════════════════════════
//  Drawing space is storage space: y up on screen, x in screen heights.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const MD_PI: f32 = 3.14159265359;
const MD_TAU: f32 = 6.28318530718;
const MD_MAGIC: f32 = 0.7265625;
const MD_CLICKS: u32 = 3u;
const MD_REGROW: f32 = 5.0;          // seconds for shaken dew to come back
const MD_LEAVES: i32 = 20;
const MD_BERRIES: i32 = 21;
const MD_DROPS: i32 = 24;
const MD_FALL: i32 = 20;             // droplets a click shakes loose

// The bough, hung from (0, 0), in screen heights. 0..3 forks, 4..9 tips.
var<private> MD_NODE: array<vec2<f32>, 10> = array<vec2<f32>, 10>(
  vec2<f32>(0.004, -0.170), vec2<f32>(-0.165, -0.300), vec2<f32>(0.170, -0.285), vec2<f32>(0.014, -0.385),
  vec2<f32>(-0.325, -0.350), vec2<f32>(-0.205, -0.470), vec2<f32>(0.330, -0.350), vec2<f32>(0.225, -0.455),
  vec2<f32>(-0.070, -0.560), vec2<f32>(0.105, -0.570));

// The fork each node grows from; -1 is the nail.
fn mdFrom(i: i32) -> i32 {
  if (i < 1) { return -1; }
  if (i < 4) { return 0; }
  return i / 2 - 1;
}

fn mdAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mdHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn mdNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = mdHash(i);
  let b = mdHash(i + vec2<f32>(1.0, 0.0));
  let c = mdHash(i + vec2<f32>(0.0, 1.0));
  let d = mdHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn mdRot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// 0 = red, 1 = violet; dark outside.
fn mdRainbow(x: f32) -> vec3<f32> {
  let r = vec3<f32>(x) - vec3<f32>(0.20, 0.48, 0.78);
  let c = exp(-r * r * vec3<f32>(26.0, 30.0, 26.0));
  let violet = exp(-(x - 0.98) * (x - 0.98) * 60.0);
  return c + vec3<f32>(0.35, 0.0, 0.30) * violet;
}

// ── The room: candles low on the left, a winter night on the right.
struct Scene {
  aspect: f32,
  t: f32,
  candle: f32,         // candle brightness
  star: f32,           // star brightness
  bass: f32,
}

fn mdCandleAt(aspect: f32) -> vec2<f32> { return vec2<f32>(0.135 * aspect, 0.215); }
fn mdStarAt(aspect: f32) -> vec2<f32> { return vec2<f32>(0.885 * aspect, 0.870); }

fn mdRoom(p: vec2<f32>, s: Scene) -> vec3<f32> {
  let x = p.x / s.aspect;
  let c0 = mdCandleAt(s.aspect);
  let s1 = mdStarAt(s.aspect);
  let dc = p - c0;
  let ds = p - s1;
  var c = mix(vec3<f32>(0.020, 0.011, 0.012), vec3<f32>(0.004, 0.012, 0.040), smoothstep(0.15, 0.85, x * 0.75 + p.y * 0.35));
  c += vec3<f32>(0.235, 0.080, 0.017) * exp(-dot(dc, dc) * 4.6) * s.candle;
  c += vec3<f32>(0.014, 0.040, 0.108) * exp(-dot(ds, ds) * 3.0) * s.star;
  // Three candle flames, well out of focus.
  for (var i = 0; i < 3; i++) {
    let fi = f32(i);
    let at = c0 + vec2<f32>((fi - 1.0) * 0.115 + 0.02, 0.030 * sin(fi * 2.4 + 0.5));
    let wob = 0.004 * sin(s.t * (1.9 + 0.5 * fi) + fi * 2.0);
    let q = (p - at - vec2<f32>(wob, 0.0)) * vec2<f32>(1.0, 0.74);
    let r = 0.036 - 0.004 * fi;
    let d = length(q);
    let fl = 1.0 + 0.08 * sin(s.t * 6.1 + fi * 2.7) * sin(s.t * 3.3 + fi) + 0.22 * s.bass;
    c += vec3<f32>(1.0, 0.52, 0.16) * smoothstep(r + 0.012, r - 0.012, d) * (0.62 + 0.38 * smoothstep(r * 0.3, r, d) + 0.5 * exp(-d * d * 4200.0)) * 0.50 * s.candle * fl;
    c += vec3<f32>(1.0, 0.42, 0.10) * exp(-d * 15.0) * 0.12 * s.candle * fl;
  }
  // Stars: a few bright with fine spikes, many faint.
  for (var l = 0; l < 2; l++) {
    let fl = f32(l);
    let sc = 6.5 + 9.0 * fl;
    let g = p * sc + fl * 17.0;
    let id = floor(g);
    let h = mdHash(id + vec2<f32>(fl * 7.0, 3.0));
    let h2 = mdHash(id + vec2<f32>(5.0, fl * 11.0));
    let d = (fract(g) - 0.22 - 0.56 * vec2<f32>(h2, mdHash(id + 9.0))) / sc;
    let tw = 0.62 + 0.38 * sin(s.t * (0.7 + 1.6 * h) + h * 50.0);
    let where1 = smoothstep(0.34, 0.80, x * 0.85 + p.y * 0.30) * step(0.62 - 0.17 * fl, h);
    let size = (1.0 - 0.6 * fl) * (0.35 + 0.65 * h2);
    let core = exp(-dot(d, d) * 90000.0 / size);
    let spike = exp(-abs(d.x) * 900.0 - abs(d.y) * 95.0) + exp(-abs(d.y) * 900.0 - abs(d.x) * 95.0);
    c += mix(vec3<f32>(0.62, 0.78, 1.0), vec3<f32>(1.0, 0.92, 0.82), h2 * 0.5) * (core * 1.3 + spike * 0.55 * size + 0.05 * exp(-length(d) * 90.0)) * tw * where1 * s.star;
  }
  // Pale bokeh of frost on a far window.
  for (var i = 0; i < 9; i++) {
    let fi = f32(i);
    let h = mdHash(vec2<f32>(fi, 23.0));
    let h2 = mdHash(vec2<f32>(fi, 37.0));
    let at = vec2<f32>((0.42 + 0.56 * h) * s.aspect, 0.06 + 0.50 * h2);
    let r = 0.018 + 0.026 * mdHash(vec2<f32>(fi, 53.0));
    let d = length(p - at);
    c += mix(vec3<f32>(0.22, 0.42, 0.78), vec3<f32>(0.80, 0.42, 0.15), step(0.72, h)) * smoothstep(r + 0.004, r - 0.004, d) * (0.55 + 0.45 * smoothstep(r * 0.5, r, d)) * 0.075 * s.star;
  }
  return c;
}

// ── The bough ───────────────────────────────────────────────────────
struct Blade {
  root: vec2<f32>,
  dir: vec2<f32>,
  len: f32,
  bow: f32,
}

// Leaf i: a pair at every node, opening round the branch like a forked tongue.
fn mdBlade(i: i32) -> Blade {
  let k = i / 2;
  let side = select(-1.0, 1.0, (i & 1) == 0);
  let node = MD_NODE[k];
  let from1 = mdFrom(k);
  var prev = vec2<f32>(0.0);
  if (from1 >= 0) { prev = MD_NODE[from1]; }
  let along = normalize(node - prev);
  let h = mdHash(vec2<f32>(f32(i), 3.0));
  let tip = k >= 4;
  let open = select(1.45, 0.60, tip) + 0.24 * (h - 0.5);
  let d = mdRot(along, side * open);
  // Leaves are a little heavy: they hang.
  let dir = normalize(d + vec2<f32>(0.0, -0.22));
  return Blade(node, dir, select(0.128, 0.196, tip) + 0.030 * h, side * (0.13 + 0.12 * h));
}

fn mdBladeTip(b: Blade) -> vec2<f32> {
  return b.root + (b.dir + vec2<f32>(-b.dir.y, b.dir.x) * b.bow) * b.len * 0.985;
}

struct Pearl {
  at: vec2<f32>,
  r: f32,
}

fn mdPearl(i: i32) -> Pearl {
  let h = mdHash(vec2<f32>(f32(i), 61.0));
  let r = 0.0265 + 0.0060 * h;
  if (i < 9) {
    let a = f32(i % 3) / 3.0 * MD_TAU + f32(i / 3) * 1.3 + 0.4;
    return Pearl(MD_NODE[1 + i / 3] + vec2<f32>(cos(a), sin(a)) * 0.0305 + vec2<f32>(0.0, -0.010), r);
  }
  let k = i - 9;
  let a = f32(k & 1) * MD_PI + f32(k / 2) * 0.9 + 0.3;
  return Pearl(MD_NODE[4 + k / 2] + vec2<f32>(cos(a), sin(a) * 0.7) * 0.0255 + vec2<f32>(0.0, -0.012), r * 0.94);
}

// Where drop i hangs: the leaf tips first, then under the pearls.
fn mdDrop(i: i32, size: f32) -> Pearl {
  let h = mdHash(vec2<f32>(f32(i), 97.0));
  let r = (0.0125 + 0.0115 * h * h) * size;
  if (i < MD_LEAVES) {
    return Pearl(mdBladeTip(mdBlade(i)) + vec2<f32>(0.0, -r * 1.25), r);
  }
  let b = mdPearl(9 + (i - MD_LEAVES) * 3);
  return Pearl(b.at + vec2<f32>(0.0, -b.r - r * 1.10), r);
}

// The two lights as seen from q: x = unit vector pair, falloff in the last parts.
struct Lit {
  warm: vec3<f32>,
  cold: vec3<f32>,
  near: f32,
}

fn mdLights(p: vec2<f32>, aspect: f32) -> Lit {
  let a = mdCandleAt(aspect) - p;
  let b = mdStarAt(aspect) - p;
  return Lit(normalize(vec3<f32>(a, 0.30)), normalize(vec3<f32>(b, 0.42)), 0.55 / (0.38 + dot(a, a)));
}

// Prism fan thrown by a drop of radius r: d = pixel minus drop, away = unit vector from the light.
fn mdFan(d: vec2<f32>, away: vec2<f32>, r: f32, seed: f32, t: f32, wide: f32) -> vec3<f32> {
  let s = dot(d, away) / r;
  if (s < 0.4 || s > 15.0) { return vec3<f32>(0.0); }
  let m = dot(d, vec2<f32>(-away.y, away.x)) / r;
  let w = 0.42 + s * wide;
  let u1 = m / w;
  if (abs(u1) > 1.15) { return vec3<f32>(0.0); }
  // Folded sheets of light: two bright caustic edges and wandering threads between.
  let edge = exp(-pow((abs(u1) - 0.80) * 7.0, 2.0));
  let wander = u1 * 6.0 + 1.3 * sin(s * 0.75 + seed * 40.0 + t * 0.55) + 0.5 * sin(s * 1.9 - t * 0.4 + seed * 9.0);
  let thread = pow(0.5 + 0.5 * sin(wander), 5.0);
  let focus = exp(-pow((s - 2.6) * 0.42, 2.0)) * 0.9 + smoothstep(0.4, 2.0, s) * exp(-s * 0.24);
  return mdRainbow(0.5 + 0.46 * u1) * (0.22 + 0.75 * edge + 0.85 * thread) * focus * smoothstep(1.15, 0.85, abs(u1));
}

struct Lens {
  col: vec3<f32>,
  a: f32,
}

// A dewdrop: the room upside down, split by colour, with a dark rim and two hot spots.
// host = the lit colour of what the drop hangs from; host.a = 0 for a drop in the air.
fn mdLens(d: vec2<f32>, at: vec2<f32>, r: f32, hang: f32, s: Scene, li: Lit, split: f32, px: f32, host: vec4<f32>) -> Lens {
  // Tapered toward the top where it clings.
  var e = d / r;
  if (e.y > 0.0) {
    e = vec2<f32>(e.x / max(1.0 - 0.42 * hang * min(e.y, 1.7) / 1.45, 0.2), e.y / (1.0 + 0.45 * hang));
  }
  let k = length(e);
  let soft = px / r;
  if (k > 1.0 + soft * 1.5) { return Lens(vec3<f32>(0.0), 0.0); }
  let z = sqrt(max(1.0 - k * k, 0.0));
  let bend = 0.34 + 0.62 * k * k;
  let spread1 = split * (0.05 + 0.34 * k * k);
  let room = vec2<f32>(0.5 * s.aspect, 0.5);
  let mid = mix(at, room, 0.75);
  let span = vec2<f32>(s.aspect, 1.0) * 0.95;
  let cr = mdRoom(clamp(mid - e * span * bend * (1.0 - spread1), vec2<f32>(0.0), vec2<f32>(s.aspect, 1.0)), s);
  let cg = mdRoom(clamp(mid - e * span * bend, vec2<f32>(0.0), vec2<f32>(s.aspect, 1.0)), s);
  let cb = mdRoom(clamp(mid - e * span * bend * (1.0 + spread1), vec2<f32>(0.0), vec2<f32>(s.aspect, 1.0)), s);
  var c = vec3<f32>(cr.r, cg.g, cb.b) * 1.9 + vec3<f32>(0.010, 0.014, 0.020);
  // What the drop touches is too near to focus: it shows upside down, a soft crescent
  // of the host's colour lying in the base of the drop.
  let brim = -0.40 + 0.55 * e.x * e.x;
  let cres = smoothstep(brim + 0.12, brim - 0.10, e.y) * host.a;
  c = mix(c, host.rgb * (0.60 + 0.55 * clamp(-e.y, 0.0, 1.0)) * (0.85 + 0.3 * mdNoise(e * 5.0 + at * 40.0)), cres * 0.78);
  // The lit room behind the viewer: a four-pane window, bowed by the drop's shoulder.
  let wq0 = e - vec2<f32>(-0.34, 0.40);
  let wq = vec2<f32>(wq0.x + 0.55 * wq0.y * wq0.y, wq0.y - 0.45 * wq0.x * wq0.x);
  let pane = smoothstep(0.19, 0.15, abs(wq.x)) * smoothstep(0.22, 0.18, abs(wq.y)) * smoothstep(0.012, 0.040, abs(wq.x)) * smoothstep(0.012, 0.040, abs(wq.y));
  c += vec3<f32>(1.0, 0.80, 0.52) * pane * (0.30 + 0.35 * s.candle) * smoothstep(0.004, 0.010, r);
  c *= mix(1.0, 0.16, smoothstep(0.62, 1.0, k));
  // Light gathers on the side away from each lamp.
  let n = vec3<f32>(e, z);
  let ga = pow(clamp(dot(n, normalize(vec3<f32>(-li.warm.xy, 0.35))), 0.0, 1.0), 7.0);
  let gb = pow(clamp(dot(n, normalize(vec3<f32>(-li.cold.xy, 0.35))), 0.0, 1.0), 9.0);
  c += vec3<f32>(1.0, 0.56, 0.20) * ga * 1.10 * s.candle * li.near + vec3<f32>(0.42, 0.66, 1.0) * gb * 0.75 * s.star;
  // A thread of rainbow just inside the rim.
  let arc = exp(-pow((k - 0.84) * 9.0, 2.0)) * clamp(dot(e, -li.warm.xy) + 0.15, 0.0, 1.0);
  c += mdRainbow(0.5 + 0.5 * sin(dot(e, vec2<f32>(-li.warm.y, li.warm.x)) * 2.2)) * arc * split * 1.0;
  let ha = e - li.warm.xy * 0.52;
  let hb = e - li.cold.xy * 0.52;
  c += vec3<f32>(1.0, 0.82, 0.56) * exp(-dot(ha, ha) * 42.0) * 2.4 * s.candle + vec3<f32>(0.82, 0.92, 1.0) * exp(-dot(hb, hb) * 60.0) * 2.6 * s.star;
  return Lens(c, smoothstep(1.0 + soft, 1.0 - soft, k));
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
  let p = (vec2<f32>(coord) + 0.5) * px;
  let t = u.config.x;

  let dewP = clamp(u.zoom_params.x, 0.0, 1.0);
  let prismP = clamp(u.zoom_params.y, 0.0, 1.0);
  let frostP = clamp(u.zoom_params.z, 0.0, 1.0);
  let warmP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - MD_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.05), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 5.0), vec3<f32>(10.0, 10.0, 22.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 6.0)), 0.0, 1.0);
  let ptrNow = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrE = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0)), ptrNow, 1.0 - exp(-dt * 8.0)), live);
  let ptr = ptrE * vec2<f32>(aspect, 1.0);
  let n = min(u32(u.config.y), 50u);

  // The bough is a pendulum: the pointer leans on it, a click knocks it.
  let s2 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(2, 0), 0), vec4<f32>(-6.0), vec4<f32>(6.0)), live);
  let goal = (ptrE.x - 0.5) * mix(0.42, 0.85, held);
  var push = 15.0 * (goal - s2.x) - 1.15 * s2.y + 0.35 * env.x * sin(t * 1.9);
  for (var i = 0u; i < min(n, MD_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 0.16) { continue; }
    push += select(-1.0, 1.0, genRippleUv(ri).x < 0.5) * 15.0;
  }
  let speed = clamp(s2.y + push * dt, -3.0, 3.0);
  // How hard the pointer has just been swept: rises at once, dies away in about a second.
  let sweep = length((ptrE - clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0))) * vec2<f32>(aspect, 1.0)) / max(dt, 0.004) * select(0.0, 1.0, live && dt > 0.0);
  let brush = clamp(max(clamp(s2.z, 0.0, 1.0) * exp(-dt * 1.6), min(sweep * 1.1, 1.0)), 0.0, 1.0);
  let angle = clamp(s2.x + speed * dt, -0.60, 0.60);

  let sc = Scene(aspect, t, mix(0.45, 1.35, warmP) * (1.0 + 0.12 * env.x), mix(1.45, 0.60, warmP), env.x);
  let li = mdLights(p, aspect);
  let warmC = vec3<f32>(1.0, 0.60, 0.27) * sc.candle * li.near;
  let coldC = vec3<f32>(0.40, 0.60, 1.0) * sc.star;
  var col = mdRoom(p, sc);

  // ── Into the bough's own space: undo the swing, more of it the further from the nail.
  let size = min(1.16, aspect * 1.05);
  let nail = vec2<f32>(0.5 * aspect, 1.035);
  let g0 = (p - nail) / size;
  let reach = length(g0);
  let breeze = 0.020 * sin(t * 0.62) + 0.012 * sin(t * 1.07 + 1.0);
  let twist = (angle + breeze) * (0.55 + 0.75 * reach) + 0.010 * sin(t * 1.4 + reach * 6.0);
  let g = mdRot(g0, -twist);
  let pxg = px / size;
  // Light directions, seen from inside that space.
  let lg = Lit(vec3<f32>(mdRot(li.warm.xy, -twist), li.warm.z), vec3<f32>(mdRot(li.cold.xy, -twist), li.cold.z), li.near);
  let awayW = normalize(-lg.warm.xy);
  let awayC = normalize(-lg.cold.xy);

  // Clicks in bough space, for the dew they have knocked off.
  var hits = array<vec3<f32>, 3>(vec3<f32>(9.0), vec3<f32>(9.0), vec3<f32>(9.0));
  for (var i = 0u; i < min(n, MD_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > MD_REGROW) { continue; }
    hits[i] = vec3<f32>(mdRot((genRippleUv(ri) * vec2<f32>(aspect, 1.0) - nail) / size, -twist), age);
  }

  // ── Dew first: its fans must be known before the leaves are lit.
  var fans = vec3<f32>(0.0);
  var dropAt = vec2<f32>(0.0);
  var dropD = vec2<f32>(9.0);
  var dropR = 0.0;
  var glint = vec3<f32>(0.0);
  var rings = vec3<f32>(0.0);
  var dropI = 0;
  let dewSize = mix(0.55, 1.45, dewP);
  let wide = mix(0.16, 0.42, prismP);
  let ptrG = mdRot(ptr - nail, -twist) / size;
  let stir = held * 0.9 + clamp(abs(speed) * 0.8, 0.0, 0.8);
  if (g.y > -0.95 && dewP > 0.001) {
    for (var i = 0; i < MD_DROPS; i++) {
      let fi = f32(i);
      let h = mdHash(vec2<f32>(fi, 13.0));
      if (h > 0.35 + 1.3 * dewP) { continue; }
      var b = mdDrop(i, dewSize);
      let d0 = g - b.at;
      let span1 = b.r * 15.5;
      if (dot(d0, d0) > span1 * span1) { continue; }
      var keep = 1.0;
      for (var j = 0; j < 3; j++) {
        if (hits[j].z > MD_REGROW) { continue; }
        let dh = b.at - hits[j].xy;
        let hold = 0.08 + 0.10 * h;
        keep = min(keep, 1.0 - exp(-dot(dh, dh) * 9.0) * smoothstep(hold, hold + 0.08, hits[j].z) * (1.0 - smoothstep(1.2 + h, MD_REGROW, hits[j].z)));
      }
      let r = b.r * keep * (1.0 + 0.05 * sin(t * 2.1 + fi * 1.7));
      if (r < 0.0018) { continue; }
      let dp = b.at - ptrG;
      // A brushed drop shivers on its stalk and rings in its two-lobe mode.
      let shake = exp(-dot(dp, dp) * 22.0) * brush;
      let lobe = 0.24 * shake * sin(t * 21.0 + fi * 3.0);
      let d1 = g - (b.at + vec2<f32>(r * 0.40 * shake * sin(t * 15.0 + fi * 5.0), b.r * (1.0 - keep)));
      let d = d1 * vec2<f32>(1.0 + lobe, 1.0 - lobe);
      let mine = exp(-dot(dp, dp) * 26.0) * (0.45 + 0.9 * held);
      let tw = 0.62 + 0.38 * sin(t * (0.9 + 1.7 * h) + fi * 2.9);
      let gain = tw * (0.75 + 1.5 * env.z + 0.9 * mine + 0.5 * stir + 0.9 * shake) * keep;
      // Past the focus the warm light closes into a ring: red outside, violet inside.
      let rc = length(d - awayW * r * 3.4) / r;
      let rx = (rc - (2.1 + 0.22 * sin(t * 1.3 + fi * 2.2) + 0.45 * env.z)) / 0.40;
      if (abs(rx) < 1.2) {
        rings += mdRainbow(0.52 - 0.46 * rx) * smoothstep(1.2, 0.8, abs(rx)) * sc.candle * lg.near * gain * (0.75 + 0.5 * mdNoise(vec2<f32>(rc * 3.0, fi * 9.0 + t * 0.4)));
      }
      fans += mdFan(d, awayW, r, h, t, wide) * vec3<f32>(1.25, 0.92, 0.62) * sc.candle * lg.near * gain * 1.25;
      fans += mdFan(d, awayC, r, h + 0.37, t, wide * 0.72) * vec3<f32>(0.62, 0.90, 1.35) * sc.star * gain * 0.50;
      if (abs(d.x) < r * 1.05 + pxg && d.y > -r - pxg && d.y < r * 1.5 + pxg) {
        dropAt = b.at;
        dropD = d;
        dropR = r;
        dropI = i;
      }
      // A starry glint on the hot spot.
      let q = d - lg.cold.xy * r * 0.5;
      let ray = exp(-abs(q.x) * 1100.0 - abs(q.y) * 62.0) + exp(-abs(q.y) * 1100.0 - abs(q.x) * 62.0);
      let fire = pow(0.5 + 0.5 * sin(t * (0.8 + 1.3 * h) + fi * 4.1), 6.0);
      glint += vec3<f32>(0.90, 0.95, 1.0) * ray * (0.35 * fire + 0.9 * env.z * fire + 0.55 * mine) * keep;
    }
  }
  fans *= mix(0.12, 1.25, prismP);
  rings *= mix(0.10, 1.10, prismP);

  // ── Dew shaken loose: small lenses that fall, flash and leave rainbow threads.
  var fall = vec3<f32>(0.0);
  var fallAt = vec2<f32>(0.0);
  var fallD = vec2<f32>(9.0);
  var fallR = 0.0;
  var mistB = vec3<f32>(0.0);
  for (var i = 0u; i < min(n, MD_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.6) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let dc = p - c;
    if (abs(dc.x) > 0.42) { continue; }
    // Mist: the finest of the shaken dew hangs as a cloud that spreads, sinks and twinkles.
    let mr = 0.09 + 0.23 * (1.0 - exp(-age * 2.2));
    let mc = dc + vec2<f32>(0.0, 0.045 * age * age);
    let dens = exp(-dot(mc, mc) / (mr * mr) * 1.5) * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(1.3, 2.6, age));
    if (dens > 0.004) {
      let mseed = fract(start * 0.731) * 50.0;
      mistB += (warmC * 0.9 + coldC * 0.55) * dens * 0.060 * (0.6 + 0.8 * mdNoise(mc / mr * 3.0 + vec2<f32>(mseed, age * 0.3)));
      for (var l = 0; l < 2; l++) {
        let fl = f32(l);
        let mg = mc / mr * (8.0 + 7.0 * fl) + vec2<f32>(mseed, fl * 13.0);
        let id = floor(mg);
        let h = mdHash(id + vec2<f32>(3.0, fl * 5.0));
        let h2 = mdHash(id + vec2<f32>(11.0, 7.0));
        let dd = fract(mg) - 0.25 - 0.5 * vec2<f32>(h2, mdHash(id + 19.0));
        let tw = pow(0.5 + 0.5 * sin(age * (7.0 + 9.0 * h) + h * 50.0), 6.0);
        let ray = exp(-dot(dd, dd) * 140.0) + 0.5 * (exp(-abs(dd.x) * 60.0 - abs(dd.y) * 9.0) + exp(-abs(dd.y) * 60.0 - abs(dd.x) * 9.0));
        mistB += mix(vec3<f32>(1.0), mdRainbow(h2), 0.75) * ray * tw * step(0.42, h) * dens * (1.0 + 1.5 * env.z) * mix(0.9, 1.5, prismP);
      }
    }
    let ring = exp(-pow((length(dc) - age * 0.42) * 26.0, 2.0)) * exp(-age * 3.2);
    fall += mdRainbow(fract(length(dc) * 6.0 - age * 2.0)) * ring * 0.16;
    let seed = fract(start * 0.377) * 64.0;
    for (var j = 0; j < MD_FALL; j++) {
      let fj = f32(j);
      let h = mdHash(vec2<f32>(fj, seed));
      let h2 = mdHash(vec2<f32>(fj + 0.5, seed + 3.0));
      let h3 = mdHash(vec2<f32>(fj + 0.25, seed + 9.0));
      let age2 = age - 0.40 * h3;
      if (age2 < 0.0) { continue; }
      let a = h * MD_TAU;
      let from1 = c + vec2<f32>(cos(a), 0.55 * sin(a)) * 0.20 * sqrt(h2);
      let at = from1 + vec2<f32>((h - 0.5) * 0.22 * age2 + 0.006 * sin(age2 * 7.0 + h * 30.0), 0.06 * age2 - 0.46 * age2 * age2);
      let d = p - at;
      let v = 0.92 * age2;
      let r = (0.0062 + 0.0100 * h3) * mix(0.75, 1.25, dewP);
      if (abs(d.x) > 0.10 || d.y < -0.10 || d.y > 0.16) { continue; }
      let spin = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(age2 * (9.0 + 9.0 * h) + h2 * 30.0), 3.0);
      // The thread of light left hanging above the drop.
      let up = d.y / max(0.10 * v, 0.004);
      if (up > 0.0 && up < 1.0) {
        let x = d.x / (r * (0.35 + 0.9 * prismP));
        fall += mdRainbow(0.5 + 0.42 * x) * exp(-x * x * 1.2) * (1.0 - up) * (1.0 - up) * 0.55 * spin * mix(0.35, 1.2, prismP);
      }
      let ray = exp(-abs(d.x) * 800.0 - abs(d.y) * 62.0) + exp(-abs(d.y) * 800.0 - abs(d.x) * 62.0);
      fall += mix(vec3<f32>(1.0, 0.80, 0.52), vec3<f32>(0.72, 0.88, 1.0), h2) * ray * spin * 0.85;
      if (abs(d.x) < r + px && d.y > -r - px && d.y < r * 1.2 + px) {
        fallAt = at;
        fallD = d;
        fallR = r;
      }
    }
  }

  // ── What the prisms threw a moment ago still glows, violet longest.
  let was = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1)), 0), vec4<f32>(0.0), vec4<f32>(4.0)), live);
  let light = clamp(fans + fall, vec3<f32>(0.0), vec3<f32>(4.0));
  let after = max(light, was.rgb * exp(-dt * vec3<f32>(3.6, 3.1, 2.4)));
  let prism = light + (after - light) * 0.75;

  // Mist picks the fans out of the air.
  let mist = 0.55 + 0.9 * mdNoise(p * 4.0 + vec2<f32>(t * 0.05, -t * 0.03)) * mdNoise(p * 9.0 - t * 0.04);
  col += prism * 0.26 * mist;
  col += rings * 0.035 * mist;

  // ── Stems, leaves, pearls.
  var cover = 0.0;
  var high = 0.0;
  if (reach < 0.98) {
    // String to the nail, then the forked wood.
    for (var i = 0; i < 10; i++) {
      let b = MD_NODE[i];
      let from1 = mdFrom(i);
      var a = vec2<f32>(0.0, 0.0);
      if (from1 >= 0) { a = MD_NODE[from1]; }
      let ba = b - a;
      let k = clamp(dot(g - a, ba) / dot(ba, ba), 0.0, 1.0);
      let w = select(0.0062, 0.0082, i < 4) * (1.0 + 0.45 * smoothstep(0.10, 0.0, min(k, 1.0 - k)));
      let bowed = a + ba * k + normalize(vec2<f32>(-ba.y, ba.x)) * 0.012 * sin(k * MD_PI) * select(-1.0, 1.0, (i & 1) == 0);
      let d = g - bowed;
      let dl = length(d);
      let m = smoothstep(w + pxg, w - pxg, dl);
      if (m <= 0.0) { continue; }
      let nn = vec3<f32>(d / w, sqrt(max(1.0 - dl * dl / (w * w), 0.0)));
      let bark = vec3<f32>(0.120, 0.135, 0.060) * (0.65 + 0.6 * mdNoise(vec2<f32>(k * 40.0, f32(i) * 7.0)));
      let frostS = smoothstep(0.25, 0.9, nn.y + 0.5 * mdNoise(g * 160.0)) * frostP;
      var c = bark * (warmC * clamp(dot(nn, lg.warm), 0.0, 1.0) * 1.7 + coldC * clamp(dot(nn, lg.cold), 0.0, 1.0) * 0.75 + 0.05);
      c = mix(c, vec3<f32>(0.50, 0.62, 0.80) * (coldC * 0.35 + warmC * 0.25), frostS * 0.8);
      col = mix(col, c + prism * bark * 2.0, m);
      cover = max(cover, m);
      high = max(high, 0.40 * m);
    }
    var leafM = 0.0;
    var leafI = 0;
    var leafDir = vec2<f32>(1.0, 0.0);
    var leafQ = vec4<f32>(0.0);        // along, across, half width, distance
    var under = 1.0;
    for (var i = 0; i < MD_LEAVES; i++) {
      // Inner pairs lie behind the tips.
      let b = mdBlade(i);
      let d = g - b.root;
      if (dot(d, d) > 0.050) { continue; }
      let h = mdHash(vec2<f32>(f32(i), 29.0));
      let fl = 0.035 * sin(t * (0.9 + 0.6 * h) + h * 30.0) * (1.0 + 2.0 * env.x + stir);
      let dir = mdRot(b.dir, fl);
      let side = vec2<f32>(-dir.y, dir.x);
      let x = dot(d, dir) / b.len;
      if (x < -0.02 || x > 1.04) { continue; }
      let y = dot(d, side) / b.len - b.bow * x * x;
      // A paddle: slim at the stalk, round at the end.
      let grow = smoothstep(-0.05, 0.62, x);
      let cap = sqrt(max(1.0 - pow(max((x - 0.62) / 0.38, 0.0), 2.0), 0.0));
      let w = 0.182 * (0.10 + 0.90 * grow * grow * (3.0 - 2.0 * grow)) * cap;
      let dd = (abs(y) - w) * b.len;
      let sh = smoothstep(0.016, -0.004, dd);
      under *= 1.0 - 0.38 * sh * step(0.0, dd);
      let m = smoothstep(pxg, -pxg, dd);
      // Over the room an edge is blended; over another leaf the nearer one simply wins.
      if (m <= 0.0 || (leafM > 0.99 && m < 0.5)) { continue; }
      leafM = max(leafM, m);
      leafI = i;
      leafDir = dir;
      leafQ = vec4<f32>(x, y, w, dd);
      under = 1.0;
    }
    if (leafM <= 0.0) {
      col *= under;
    } else {
      let i = leafI;
      let m = leafM;
      let dir = leafDir;
      let side = vec2<f32>(-dir.y, dir.x);
      let x = leafQ.x;
      let y = leafQ.y;
      let w = leafQ.z;
      let dd = leafQ.w;
      let h = mdHash(vec2<f32>(f32(i), 29.0));
      let v = clamp(y / max(w, 0.004), -1.0, 1.0);
      // Leathery: a shallow trough, a rolled edge and three veins that run its length.
      let vein = exp(-abs(v) * 16.0) + 0.55 * exp(-abs(abs(v) - 0.50) * 20.0) * smoothstep(0.08, 0.3, x);
      let ny = 0.55 * v * abs(v) * 1.6 - 0.35 * v + 0.10 * sin(v * 9.0);
      let nx = 0.35 * (x - 0.5) + 0.16 * (mdNoise(vec2<f32>(x * 9.0, v * 3.0 + h * 9.0)) - 0.5);
      let nn = normalize(vec3<f32>(dir * nx + side * ny + vec2<f32>(h - 0.5, 0.18) * 0.45, 1.0));
      var sage = mix(vec3<f32>(0.150, 0.225, 0.095), vec3<f32>(0.270, 0.340, 0.175), h);
      sage = mix(sage, vec3<f32>(0.400, 0.440, 0.230), vein * 0.45);
      sage *= 0.82 + 0.35 * mdNoise(vec2<f32>(x * 34.0, v * 7.0 + h * 20.0));
      let dw = clamp(dot(nn, lg.warm), 0.0, 1.0);
      let dk = clamp(dot(nn, lg.cold), 0.0, 1.0);
      var c = sage * (warmC * dw * 1.45 + coldC * dk * 0.62 + vec3<f32>(0.030, 0.036, 0.050));
      // Candlelight through the blade, veins dark against it.
      c += sage * vec3<f32>(1.0, 0.92, 0.35) * warmC * pow(clamp(dot(normalize(vec3<f32>(-lg.warm.xy, 0.6)), vec3<f32>(nn.xy * 1.5, 0.6)), 0.0, 1.0), 2.0) * (1.0 - 0.5 * vein) * 0.75;
      let hw = pow(clamp(dot(nn, normalize(lg.warm + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 38.0);
      let hc = pow(clamp(dot(nn, normalize(lg.cold + vec3<f32>(0.0, 0.0, 1.0))), 0.0, 1.0), 52.0);
      c += warmC * hw * 0.26 + coldC * hc * 0.20;
      // Frost: furred along the edge, dusted over the face.
      let fur = exp(dd * mix(260.0, 95.0, frostP));
      let grain = 0.6 * mdNoise(g * 230.0) + 0.4 * mdNoise(g * 480.0);
      let ice = clamp((fur * 1.2 + 0.34 * smoothstep(0.35, 0.8, mdNoise(g * 26.0 + h * 9.0)) + 0.25 * nn.y) * (0.35 + 1.1 * grain) * frostP * 1.25, 0.0, 1.0);
      c = mix(c, (vec3<f32>(0.60, 0.72, 0.88) * (coldC * (0.20 + 0.65 * dk) + warmC * dw * 0.60) + 0.012) * (0.55 + 0.8 * grain), smoothstep(0.12, 0.85, ice) * 0.88);
      let gi = floor(g * 260.0);
      let gh = mdHash(gi + 3.0);
      let wink = pow(0.5 + 0.5 * sin(t * (0.8 + 2.0 * gh) + gh * 90.0 + twist * 30.0), 14.0) * step(0.86, gh);
      c += vec3<f32>(0.85, 0.93, 1.0) * wink * ice * (0.7 + 2.4 * env.z);
      // Prism light lands on the blade in full colour.
      c += prism * (sage * 1.6 + 0.14 + 0.22 * ice);
      c += rings * (sage * 2.6 + 0.10 + 0.25 * ice);
      // Brushed dew: fine beads swell, run together into fat ones and a wet line down
      // the midrib, shimmering while the leaf still shakes.
      let wetD = g - ptrG;
      let wet = exp(-dot(wetD, wetD) * 20.0) * brush;
      if (wet > 0.01) {
        let lq = vec2<f32>(x, y);
        let run = smoothstep(0.30, 0.90, wet);
        var beads = 0.0;
        for (var l = 0; l < 2; l++) {
          let fl = f32(l);
          let bg = lq * mix(36.0, 15.0, fl) + h * 40.0;
          let id = floor(bg);
          let bh = mdHash(id + vec2<f32>(fl * 9.0, 41.0));
          let bd = fract(bg) - 0.5 - 0.3 * (vec2<f32>(bh, mdHash(id + 27.0)) - 0.5) - vec2<f32>(dot(lg.cold.xy, dir), dot(lg.cold.xy, side)) * 0.12;
          let shim = 0.55 + 0.45 * sin(t * (7.0 + 8.0 * bh) + bh * 40.0);
          beads += exp(-dot(bd, bd) * mix(70.0, 34.0, fl)) * step(0.35, bh) * shim * mix(1.0 - run, run * 1.7, fl);
        }
        c += (coldC * 0.9 + warmC * 0.8 + 0.03) * beads * smoothstep(0.0, 0.25, wet) * 1.3;
        c += (coldC * hc + warmC * hw + 0.02) * exp(-abs(v) * 7.0) * run * 0.9;
      }
      let layer = 0.72 + 0.28 * f32(i) / f32(MD_LEAVES);
      col = mix(col, c * layer * under, m);
      cover = max(cover, m);
      high = max(high, (0.45 + 0.10 * layer) * m);
    }
    var pearlM = 0.0;
    var pearlI = 0;
    var pearlE = vec2<f32>(0.0);
    var shade = 1.0;
    for (var i = 0; i < MD_BERRIES; i++) {
      let b = mdPearl(i);
      let d = g - b.at;
      let k = length(d) / b.r;
      if (k > 2.2) { continue; }
      let m = smoothstep(1.0 + pxg / b.r, 1.0 - pxg / b.r, k);
      if (m <= 0.0 || (pearlM > 0.99 && m < 0.5)) {
        shade *= 1.0 - 0.45 * smoothstep(1.45, 0.75, length(d - awayW * 0.010) / b.r);
        continue;
      }
      pearlM = max(pearlM, m);
      pearlI = i;
      pearlE = d / b.r;
      shade = 1.0;
    }
    if (pearlM <= 0.0) {
      col *= shade;
    } else {
      let i = pearlI;
      let m = pearlM;
      let e = pearlE;
      let k = length(e);
      let fi = f32(i);
      let h = mdHash(vec2<f32>(fi, 7.0));
      let z = sqrt(max(1.0 - k * k, 0.0));
      let nn = vec3<f32>(e, z);
      // Milky skin: light wraps far round and comes out softly on the far side.
      let ww = clamp((dot(nn, lg.warm) + 0.65) / 1.65, 0.0, 1.0);
      let wc = clamp((dot(nn, lg.cold) + 0.55) / 1.55, 0.0, 1.0);
      let out = pow(clamp(dot(nn, normalize(vec3<f32>(-lg.warm.xy, 0.45))), 0.0, 1.0), 2.5);
      let pulp = 0.90 + 0.16 * mdNoise(e * 3.0 + fi * 5.0);
      var c = vec3<f32>(0.80, 0.80, 0.70) * pulp * (warmC * ww * ww * 0.80 + coldC * wc * wc * 0.52 + vec3<f32>(0.028, 0.032, 0.044));
      c += vec3<f32>(1.0, 0.72, 0.36) * warmC * out * 0.34 * (1.0 + 0.5 * env.y);
      // The seed inside, a soft shade, and the four-scarred eye.
      let sd = e - vec2<f32>(0.10, 0.06);
      c *= 1.0 - 0.17 * exp(-dot(sd, sd) * 7.0);
      let ea = h * MD_TAU;
      let eq = e - vec2<f32>(0.34 * cos(ea), -0.44 + 0.18 * sin(ea));
      let eye = smoothstep(0.085, 0.045, length(eq)) + 0.6 * smoothstep(0.03, 0.01, abs(length(eq) - 0.125)) * step(0.2, abs(eq.x * eq.y) * 300.0);
      c = mix(c, vec3<f32>(0.055, 0.038, 0.022), clamp(eye, 0.0, 1.0) * 0.78);
      // Nacre: pale colours that slide with the angle.
      let fres = pow(1.0 - z, 2.2);
      let nacre = 0.5 + 0.5 * cos(MD_TAU * (vec3<f32>(0.0, 0.33, 0.67) + 1.15 * z + 0.35 * e.x + 0.6 * twist + 0.1 * h));
      c += nacre * (0.030 + 0.16 * fres) * (warmC * 0.75 + coldC * 0.80) * (1.0 + 0.8 * env.y);
      let hw = e - lg.warm.xy * 0.50;
      let hc = e - lg.cold.xy * 0.50;
      c += vec3<f32>(1.0, 0.82, 0.56) * exp(-dot(hw, hw) * 34.0) * 1.15 * sc.candle + vec3<f32>(0.80, 0.90, 1.0) * exp(-dot(hc, hc) * 52.0) * 1.25 * sc.star;
      let rime = smoothstep(0.55, 1.0, k + 0.45 * nn.y - 0.20 + 0.35 * (mdNoise(e * 9.0 + fi) - 0.5)) * frostP;
      c = mix(c, vec3<f32>(0.72, 0.84, 1.0) * (coldC * 0.50 + warmC * 0.25) * (0.6 + 0.7 * mdNoise(e * 24.0 + fi)), rime * 0.55);
      c += prism * (0.42 + 0.35 * fres);
      c += rings * (0.55 + 0.30 * fres);
      col = mix(col, c * mix(1.0, shade, 0.6), m);
      cover = max(cover, m);
      high = max(high, (0.62 + 0.20 * z) * m);
    }
  }

  // Hanging dew over everything it hangs from, then the falling dew.
  // One lens per pixel is enough: a falling drop passes in front of a hanging one.
  var dewA = 0.0;
  let falling = fallR > 0.0 && dot(fallD, fallD) < fallR * fallR * 1.5;
  if (falling || dropR > 0.0) {
    let ls = mdLens(select(dropD, fallD, falling), select(dropAt * size + nail, fallAt, falling), select(dropR, fallR, falling),
                    select(1.0, 0.35, falling), sc, li, mix(0.10, 1.0, prismP), px,
                    vec4<f32>(select(vec3<f32>(0.80, 0.80, 0.70) * (warmC * 0.75 + coldC * 0.50 + 0.035), vec3<f32>(0.21, 0.285, 0.135) * (warmC * 1.5 + coldC * 0.8 + 0.05), dropI < MD_LEAVES), select(1.0, 0.0, falling)));
    col = mix(col, ls.col * select(1.0, 1.25, falling) + prism * 0.15, ls.a);
    dewA = ls.a;
  }
  col += min(glint, vec3<f32>(3.0));
  col += fall * 0.42;
  col += min(mistB, vec3<f32>(3.0));
  cover = max(cover, dewA);
  high = max(high, 0.92 * dewA);

  // Fine frost adrift in the air, lit warm on one side and cold on the other.
  for (var l = 0; l < 2; l++) {
    let fl = f32(l);
    let q = (p + vec2<f32>(0.03 * sin(t * 0.3 + p.y * 3.0 + fl), t * (0.012 + 0.010 * fl))) * (17.0 - 6.0 * fl);
    let id = floor(q);
    let h = mdHash(id + vec2<f32>(fl * 31.0, 5.0));
    let d = fract(q) - 0.25 - 0.5 * vec2<f32>(mdHash(id + 2.0), mdHash(id + vec2<f32>(7.0, fl)));
    let tw = pow(0.5 + 0.5 * sin(t * (0.6 + 1.5 * h) + h * 60.0), 4.0);
    col += (warmC * 0.8 + coldC * 0.55) * exp(-dot(d, d) * mix(700.0, 260.0, fl)) * step(1.0 - 0.55 * frostP, h) * (0.10 + 0.9 * tw) * (0.40 + 1.2 * env.z);
  }

  // ── Display.
  let v = (p - vec2<f32>(0.5 * aspect, 0.55)) / vec2<f32>(aspect * 0.5, 0.5);
  col *= 1.0 - 0.32 * smoothstep(0.55, 1.9, dot(v, v));
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = mdAces(hdr);
  // The bough is solid; the room behind it is as solid as it is bright.
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(mix(0.52 + 1.1 * lum, 1.0, cover), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.08 + 0.90 * high, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(after, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), MD_MAGIC, ptrE);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      stored = vec4<f32>(angle, speed, brush, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
