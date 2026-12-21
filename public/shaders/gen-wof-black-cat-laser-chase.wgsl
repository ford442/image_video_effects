// ═══════════════════════════════════════════════════════════════════
//  Black Cat Laser Chase (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-21
//  Ideas (2026-12-21): pounce rake (whip the steered dot fast and three
//         amber claw lines are raked into the trail field behind it, and
//         the eyeshine flares); a prism halo round each click burst that
//         splits into a cyan and a magenta ring with diffraction spokes;
//         bass bounce light thrown back up from the green lawn hit on the
//         drop, relighting the footage and rimming nearby silhouettes
//  Ideas: a darting laser-pointer dot that leaves persistent red streaks
//         (A → C trail field); neon caustic scatter along the silhouette
//         edges where the laser light grazes them; amber eyeshine that
//         flares when the dot passes; a green backyard laser sweep on the
//         drop envelope; click bursts that scatter the dot into sparks
//  A packing: rgb = laser trail energy (raw, linear, pre-ACES, capped at 6),
//             a = 1; texel (0,0) = (dot x, dot y, pointer steer, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for Episode 3 backyard footage with the black cat. A laser
//  pointer dot darts across the yard in hops, the way a cat-teaser does,
//  and leaves red streaks that persist and fade. Where its light grazes
//  a silhouette edge (Sobel of the footage) the light breaks into a neon
//  caustic scatter, magenta on one edge orientation and cyan on the
//  other. Small bright points inside dark areas (eyes) catch the dot and
//  flare amber, as eyeshine does when a light passes close.
//
//  Over each 10 s segment a green laser sweeps down from the porch at
//  0.7 and burns a streak into the lawn (drop envelope from _wof.wgsl).
//  A click fires a burst: the dot scatters into red and green sparks
//  that fall and leave their own trails.
//
//  Sliders:
//    p1 Laser       trail persistence and dot power
//    p2 Scatter     neon caustic scatter along the silhouette edges
//    p3 Chase       how fast and far the dot darts (and how tightly it
//                   follows the pointer)
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off: inside the
//                   ellipse the output is the source exactly
//  Holding the pointer steers the dot; release it and the dot drifts back
//  to its own darting path.
//
//  With no picture bound (generator stage, storage row 0 shown at the
//  bottom) a stand-in backyard is drawn: night sky, a fence lit by the
//  porch light, a lawn, and a black cat whose head follows the dot and
//  whose pupils widen as it comes close.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const CAT_RED = vec3<f32>(1.0, 0.07, 0.1);
const CAT_GREEN = vec3<f32>(0.18, 1.0, 0.3);
const CAT_AMBER = vec3<f32>(1.0, 0.6, 0.12);
const CAT_NEON_A = vec3<f32>(1.0, 0.16, 0.62);
const CAT_NEON_B = vec3<f32>(0.12, 0.92, 1.0);
const CAT_TAU = 6.2831853;
const CAT_BURST_N = 9u;
const CAT_TRAIL_CAP = 6.0;

struct CatScene {
  col: vec3<f32>,
  sdf: f32,
  eye: f32,
  flare: f32,
};

fn catLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn catAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn catHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn catNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = catHash(i);
  let b = catHash(i + vec2<f32>(1.0, 0.0));
  let c = catHash(i + vec2<f32>(0.0, 1.0));
  let d = catHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn catSdSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(pa - ba * h);
}

fn catSdTri(p: vec2<f32>, p0: vec2<f32>, p1: vec2<f32>, p2: vec2<f32>) -> f32 {
  let e0 = p1 - p0;
  let e1 = p2 - p1;
  let e2 = p0 - p2;
  let v0 = p - p0;
  let v1 = p - p1;
  let v2 = p - p2;
  let q0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
  let q1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
  let q2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
  let s = sign(e0.x * e2.y - e0.y * e2.x);
  let d = min(min(vec2<f32>(dot(q0, q0), s * (v0.x * e0.y - v0.y * e0.x)),
                  vec2<f32>(dot(q1, q1), s * (v1.x * e1.y - v1.y * e1.x))),
                  vec2<f32>(dot(q2, q2), s * (v2.x * e2.y - v2.y * e2.x)));
  return -sqrt(d.x) * sign(d.y);
}

fn catSmin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

// Approximate distance to an ellipse (good enough for a silhouette).
fn catSdEll(p: vec2<f32>, r: vec2<f32>) -> f32 {
  let k0 = length(p / r);
  let k1 = length(p / (r * r));
  return k0 * (k0 - 1.0) / max(k1, 1e-5);
}

// The darting path the dot follows on its own: it hops between random
// spots on the lawn (a quick dart, then a hover with a small wiggle).
fn catAutoDot(t: f32, chase: f32) -> vec2<f32> {
  let period = mix(2.2, 1.1, chase);
  let ph = t / period;
  let k = floor(ph);
  let f = fract(ph);
  let spread = mix(0.25, 0.42, chase);
  let a = vec2<f32>(0.5 + spread * (catHash(vec2<f32>(k, 3.1)) * 2.0 - 1.0), 0.62 + 0.3 * catHash(vec2<f32>(k, 7.7)));
  let b = vec2<f32>(0.5 + spread * (catHash(vec2<f32>(k + 1.0, 3.1)) * 2.0 - 1.0), 0.62 + 0.3 * catHash(vec2<f32>(k + 1.0, 7.7)));
  let dart = smoothstep(0.0, 0.22, f);
  let wiggle = vec2<f32>(sin(t * 4.3) + 0.5 * sin(t * 7.1), cos(t * 3.7)) * 0.008;
  return mix(a, b, dart) + wiggle;
}

// Cat silhouette distance; p in aspect units relative to the cat's feet,
// y down. `look` (−1..1) turns the head toward the dot.
fn catSdf(p: vec2<f32>, look: vec2<f32>, crouch: f32, t: f32) -> f32 {
  let head = vec2<f32>(look.x * 0.02, -0.2 + crouch * 0.025 + look.y * 0.012);
  let body = catSdEll(p - vec2<f32>(0.0, -0.075 + crouch * 0.01), vec2<f32>(0.07, 0.085));
  let haunch = catSdEll(p - vec2<f32>(0.035, -0.035), vec2<f32>(0.075, 0.045));
  var d = catSmin(body, haunch, 0.03);
  let headD = catSdEll(p - head, vec2<f32>(0.052, 0.046));
  d = catSmin(d, headD, 0.025);
  let earL = catSdTri(p, head + vec2<f32>(-0.048, -0.012), head + vec2<f32>(-0.038, -0.078), head + vec2<f32>(-0.008, -0.04));
  let earR = catSdTri(p, head + vec2<f32>(0.048, -0.012), head + vec2<f32>(0.038, -0.078), head + vec2<f32>(0.008, -0.04));
  d = min(d, min(earL, earR) - 0.003);
  // Tail: a curling, swaying stroke along the ground.
  var tail = 1e3;
  var prev = vec2<f32>(0.08, -0.012);
  for (var i = 1; i <= 7; i++) {
    let s = f32(i) / 7.0;
    let sway = 0.025 * sin(t * 2.1 + s * 3.0) * s;
    let cur = vec2<f32>(0.08 + 0.1 * s + sway * 0.3, -0.012 - 0.12 * s * s + sway);
    tail = min(tail, catSdSeg(p, prev, cur) - mix(0.011, 0.007, s));
    prev = cur;
  }
  return catSmin(d, tail, 0.012);
}

// Stand-in backyard when nothing is bound.
fn catBackyard(scr: vec2<f32>, aspect: f32, t: f32, dotP: vec2<f32>, pxH: f32) -> CatScene {
  var out: CatScene;
  let asp = vec2<f32>(aspect, 1.0);
  // Night sky and porch glow.
  var col = mix(vec3<f32>(0.012, 0.016, 0.045), vec3<f32>(0.035, 0.03, 0.07), smoothstep(0.0, 0.4, scr.y));
  let porch = vec2<f32>(0.05, 0.27);
  let porchD = length((scr - porch) * asp);
  let porchGlow = CAT_AMBER * 0.35 * exp(-porchD * 3.5);
  // Fence.
  let fx = scr.x * aspect / 0.07;
  let slat = abs(fract(fx) - 0.5);
  let topY = 0.33 + 0.018 * (1.0 - 2.0 * slat);
  let fenceMask = smoothstep(topY - pxH, topY + pxH, scr.y) * (1.0 - smoothstep(0.66 - pxH, 0.66 + pxH, scr.y));
  let wood = vec3<f32>(0.075, 0.05, 0.035) * (0.75 + 0.5 * catNoise(vec2<f32>(fx * 3.0, scr.y * 60.0)));
  let gap = smoothstep(0.43, 0.47, slat);
  col = mix(col, mix(wood, vec3<f32>(0.008, 0.008, 0.012), gap), fenceMask);
  // Lawn.
  let lawnMask = smoothstep(0.66 - pxH, 0.66 + pxH, scr.y);
  let blades = catNoise(vec2<f32>(scr.x * aspect * 160.0, scr.y * 18.0));
  let lawn = vec3<f32>(0.018, 0.045, 0.02) * (0.6 + 0.7 * blades) * (0.7 + 0.5 * (scr.y - 0.66));
  col = mix(col, lawn, lawnMask);
  col += porchGlow * (0.4 + 0.6 * fenceMask + 0.5 * lawnMask);

  // The cat: sits on the lawn, head follows the dot.
  let feet = vec2<f32>(0.64 * aspect, 0.86);
  let p = scr * asp - feet;
  let headW = feet + vec2<f32>(0.0, -0.2);
  let toDot = dotP * asp - headW;
  let dist = length(toDot);
  let look = clamp(toDot * 3.0, vec2<f32>(-1.0), vec2<f32>(1.0));
  let excite = clamp(1.0 - dist * 2.2, 0.0, 1.0);
  let crouch = excite;
  let d = catSdf(p, look, crouch, t);
  let catMask = 1.0 - smoothstep(-pxH, pxH, d);
  // Amber rim from the porch on the left edge.
  let e = 0.0015;
  let gx = catSdf(p + vec2<f32>(e, 0.0), look, crouch, t) - catSdf(p - vec2<f32>(e, 0.0), look, crouch, t);
  let rim = (1.0 - smoothstep(0.0, 0.006, -d)) * clamp(-gx / (2.0 * e), 0.0, 1.0);
  let fur = vec3<f32>(0.012, 0.01, 0.014) + CAT_AMBER * 0.12 * rim;
  col = mix(col, fur, catMask);

  // Eyes, with a slit pupil that widens as the dot comes near.
  let head = vec2<f32>(look.x * 0.02, -0.2 + crouch * 0.025 + look.y * 0.012);
  var eye = 0.0;
  var flare = 0.0;
  for (var s = -1; s <= 1; s += 2) {
    let c = head + vec2<f32>(f32(s) * 0.021 + look.x * 0.006, -0.002 + look.y * 0.004);
    let q = p - c;
    let iris = 1.0 - smoothstep(0.85, 1.0, length(q / vec2<f32>(0.012, 0.0085)));
    let pupilW = mix(0.0022, 0.0075, excite);
    let pupil = 1.0 - smoothstep(0.8, 1.0, length((q - vec2<f32>(look.x * 0.003, 0.0)) / vec2<f32>(pupilW, 0.0078)));
    eye = max(eye, iris * (1.0 - pupil));
    flare = max(flare, exp(-abs(q.y) / 0.0018) * exp(-abs(q.x) / 0.035) + exp(-length(q) / 0.006));
  }
  col = mix(col, vec3<f32>(0.25, 0.17, 0.02), eye);
  out.col = col;
  out.sdf = d;
  out.eye = eye;
  out.flare = flare;
  return out;
}

fn catSampleLuma(uv: vec2<f32>) -> f32 {
  return catLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
}

// Trail energy from last frame; texel (0,0) holds the dot state, not trail.
fn catTrailAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.x == 0 && q.y == 0) {
    return vec3<f32>(0.0);
  }
  return min(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(CAT_TRAIL_CAP));
}

// Warped ridged noise: the bright filaments of a caustic.
fn catCaustic(p: vec2<f32>, t: f32) -> f32 {
  var q = p;
  q += vec2<f32>(sin(q.y * 1.3 + t * 0.7), cos(q.x * 1.1 - t * 0.6)) * 0.6;
  q += vec2<f32>(sin(q.y * 2.1 - t * 0.9), cos(q.x * 1.9 + t * 0.5)) * 0.3;
  let r = 1.0 - abs(catNoise(q) * 2.0 - 1.0);
  let r2 = 1.0 - abs(catNoise(q * 2.3 + vec2<f32>(5.2, 1.3)) * 2.0 - 1.0);
  return pow(r, 5.0) + 0.5 * pow(r2, 7.0);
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
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;

  let laserAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let scatterAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let chaseAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? (The generator stage clears the source to black.)
  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  // Screen space, y = 0 at the top. Storage uv when a picture is bound.
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // ── Dot state (C texel 0,0): eases toward the darting path, or toward
  // the pointer while it is held.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.5 && st.w < 1.5;
  let autoDot = catAutoDot(t, chaseAmt);
  var steer = select(0.0, clamp(st.z, 0.0, 1.0), inited);
  if (down) {
    steer = min(1.0, steer + 0.12);
  } else {
    steer = steer * 0.97;
  }
  let aim = mix(autoDot, mouse, steer);
  let prevDot = select(aim, clamp(st.xy, vec2<f32>(-0.1), vec2<f32>(1.1)), inited);
  let dotP = mix(prevDot, aim, mix(0.18, 0.5, chaseAmt));
  // Hand tremor on the beam, display only.
  let dotShow = dotP + vec2<f32>(sin(t * 23.0) + 0.6 * sin(t * 37.0), cos(t * 29.0)) * 0.0009;

  // ── Source: the footage, or the stand-in backyard.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var edge = 0.0;
  var orient = 0.0;   // cos(2θ) of the edge direction: −1..1, no seam
  var glintMask = 0.0;
  var flare = 0.0;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    let rd = vec2<f32>(textureDimensions(readTexture));
    let o = 1.5 / max(rd, vec2<f32>(1.0));
    let tl = catSampleLuma(suv + vec2<f32>(-o.x, -o.y));
    let tc = catSampleLuma(suv + vec2<f32>(0.0, -o.y));
    let tr = catSampleLuma(suv + vec2<f32>(o.x, -o.y));
    let ml = catSampleLuma(suv + vec2<f32>(-o.x, 0.0));
    let mr = catSampleLuma(suv + vec2<f32>(o.x, 0.0));
    let bl = catSampleLuma(suv + vec2<f32>(-o.x, o.y));
    let bc = catSampleLuma(suv + vec2<f32>(0.0, o.y));
    let br = catSampleLuma(suv + vec2<f32>(o.x, o.y));
    let gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
    let gy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
    let g2 = gx * gx + gy * gy;
    edge = smoothstep(0.06, 0.45, sqrt(g2));
    orient = (gx * gx - gy * gy) / max(g2, 1e-6);
    // Eyeshine candidates: a small bright point in a dark surround.
    let lc = catLuma(src.rgb);
    let ring = (tl + tc + tr + ml + mr + bl + bc + br) / 8.0;
    glintMask = smoothstep(0.06, 0.22, lc - ring) * (1.0 - smoothstep(0.12, 0.4, ring));
  } else {
    let sc = catBackyard(scr, aspect, t, dotP, pxH);
    src = vec4<f32>(sc.col, 1.0);
    let e = 1.5 * pxH;
    edge = 1.0 - smoothstep(0.0, 3.0 * pxH, abs(sc.sdf));
    // Fence top and lawn line count as silhouettes too.
    edge = max(edge, (1.0 - smoothstep(0.0, 2.0 * pxH, abs(scr.y - 0.66))) * 0.6);
    let gyS = catBackyard(scr + vec2<f32>(0.0, e), aspect, t, dotP, pxH).sdf - sc.sdf;
    let gxS = catBackyard(scr + vec2<f32>(e / aspect, 0.0), aspect, t, dotP, pxH).sdf - sc.sdf;
    let g2 = gxS * gxS + gyS * gyS;
    orient = (gxS * gxS - gyS * gyS) / max(g2, 1e-10);
    glintMask = sc.eye;
    flare = sc.flare;
  }

  // ── Deposits into the trail field.
  let segD = catSdSeg(scr * asp, prevDot * asp, dotP * asp);
  let dotPower = (0.45 + 0.55 * laserAmt) * (0.9 + 0.5 * bass);
  var deposit = CAT_RED * 1.6 * dotPower * exp(-segD * segD / 0.00004);

  // Pounce rake: when the steered dot is whipped fast, three claw lines are
  // raked into the trail just behind it. Zero unless the pointer steers.
  let dotVel = (dotP - prevDot) * asp;
  let dotSpeed = length(dotVel);
  let pounce = steer * smoothstep(0.012, 0.045, dotSpeed);
  if (pounce > 0.0) {
    let vdir = dotVel / max(dotSpeed, 1e-5);
    let side = vec2<f32>(-vdir.y, vdir.x);
    let tailA = prevDot * asp - vdir * (0.02 + 1.4 * dotSpeed);
    let tailB = prevDot * asp - vdir * 0.012;
    for (var c = -1; c <= 1; c++) {
      let off = side * (0.013 * f32(c)) - vdir * (0.006 * f32(c * c));
      let cd = catSdSeg(scr * asp, tailA + off, tailB + off);
      deposit += CAT_AMBER * 1.5 * pounce * exp(-cd * cd / 0.000006);
    }
  }

  // Click bursts: the dot scatters into falling red and green sparks.
  let n = min(u32(u.config.y), 50u);
  var burstGlow = vec3<f32>(0.0);
  var prism = vec3<f32>(0.0);
  for (var k = 0u; k < 6u; k++) {
    if (k >= n) {
      break;
    }
    let r = u.ripples[n - 1u - k];
    let age = t - r.z;
    if (r.z <= 0.0 || age < 0.0 || age > 1.6) {
      continue;
    }
    let fade = exp(-age * 2.2);
    // Prism split: the burst's halo breaks into a cyan and a magenta ring
    // at slightly different radii, with diffraction spokes.
    let hv = scr * asp - r.xy * asp;
    let hr = length(hv);
    let ringR = 0.035 + 0.2 * (1.0 - exp(-age * 2.8));
    let spokes = 0.55 + 0.45 * cos(12.0 * atan2(hv.y, hv.x) + 3.0 * catHash(r.xy * 31.0));
    let ringW = 0.00004 + 0.0005 * ringR;
    let cyanD = hr - ringR * 1.07;
    let magD = hr - ringR * 0.93;
    prism += (CAT_NEON_B * exp(-cyanD * cyanD / ringW) + CAT_NEON_A * exp(-magD * magD / ringW))
           * spokes * exp(-age * 2.6) * smoothstep(0.0, 0.06, age) * 1.5;
    for (var j = 0u; j < CAT_BURST_N; j++) {
      let hj = catHash(r.xy * 97.0 + vec2<f32>(f32(j), f32(k) * 3.0));
      let ang = (f32(j) + 0.5 * hj) / f32(CAT_BURST_N) * CAT_TAU;
      let speed = 0.16 + 0.14 * hj;
      let travel = speed * (1.0 - exp(-age * 3.5));
      let pos = r.xy * asp + vec2<f32>(cos(ang), sin(ang)) * travel + vec2<f32>(0.0, 0.13 * age * age);
      let d = length(scr * asp - pos);
      let colJ = select(CAT_RED, CAT_GREEN, (j & 1u) == 1u);
      let e = colJ * 2.2 * fade * exp(-d * d / 0.00003);
      deposit += e * 0.6;
      burstGlow += e;
    }
  }

  // Drop envelope: a green laser sweeps down from the porch at 0.7.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let segHit = segmentDrop(seg, 0.7, SEGMENT_10S, 0.05, 2.2);
  let sweepProg = clamp((seg - 0.7) * SEGMENT_10S / 2.0, 0.0, 1.0);
  let emitter = vec2<f32>(0.04 * aspect, 0.2);
  let ang = mix(0.28, 1.05, smoothstep(0.0, 1.0, sweepProg)) + 0.04 * sin(t * 1.7);
  let dir = vec2<f32>(cos(ang), sin(ang));
  let rel = scr * asp - emitter;
  let along = dot(rel, dir);
  let perp = rel.x * dir.y - rel.y * dir.x;
  let haze = 0.55 + 0.45 * catNoise(scr * vec2<f32>(9.0, 3.0) + vec2<f32>(t * 0.25, 0.0));
  let beamCore = exp(-perp * perp / 0.000012) + 0.35 * exp(-perp * perp / 0.0004);
  let beam = select(0.0, beamCore * haze * segHit * (0.8 + 0.6 * mids), along > 0.0);
  // Where the sweep meets the lawn it burns a green streak.
  let groundY = 0.8;
  let hitPt = emitter + dir * max((groundY - emitter.y) / max(dir.y, 0.05), 0.0);
  let hd = length(scr * asp - hitPt);
  deposit += CAT_GREEN * 1.4 * segHit * exp(-hd * hd / 0.00006);
  // Drop bounce (bass): the lawn hit throws green light back up at the yard.
  let bounce = bass * sqrt(segHit) * exp(-hd * hd / 0.06);

  // ── Trail field: last frame's energy, lightly diffused, decayed.
  var prevTrail = vec3<f32>(0.0);
  if (inited) {
    prevTrail = 0.6 * catTrailAt(coord, dimsI)
              + 0.1 * (catTrailAt(coord + vec2<i32>(1, 0), dimsI) + catTrailAt(coord - vec2<i32>(1, 0), dimsI)
                     + catTrailAt(coord + vec2<i32>(0, 1), dimsI) + catTrailAt(coord - vec2<i32>(0, 1), dimsI));
  }
  let decay = mix(0.9, 0.985, laserAmt);
  let trail = min(prevTrail * decay + deposit, vec3<f32>(CAT_TRAIL_CAP));

  // ── Light reaching this pixel, then the neon scatter on the edges.
  let dDot = length((scr - dotShow) * asp);
  let dotLight = exp(-dDot * dDot / 0.006);
  let trailLum = dot(trail, vec3<f32>(0.333));
  let dotReach = exp(-dDot * dDot / 0.025);
  let lightHere = clamp(dotLight * 1.2 + dotReach * 0.9 + trailLum * 0.6 + beam * 0.8 + catLuma(burstGlow) * 0.5, 0.0, 4.0);
  let cq = scr * asp * 14.0;
  let cA = catCaustic(cq, t);
  let cB = catCaustic(cq * 1.045 + vec2<f32>(0.37, 0.11), t);
  let neonMix = 0.5 + 0.5 * orient;
  let neon = mix(CAT_NEON_A, CAT_NEON_B, neonMix) * cA + mix(CAT_NEON_B, CAT_NEON_A, neonMix) * cB * 0.7;
  let scatter = neon * edge * lightHere * scatterAmt * (2.6 + 1.6 * treble);

  // ── Amber eyeshine: brightest when the dot passes close.
  let eyeLight = dotLight * 2.2 + 0.25 * trailLum + 0.08 + 0.4 * beam + 1.2 * pounce;
  let glint = CAT_AMBER * glintMask * eyeLight * (0.9 + 0.7 * treble);
  let flareCol = CAT_AMBER * flare * clamp(eyeLight, 0.0, 2.0) * 0.45;

  // ── Laser dot: white-hot core and a red halo.
  let core = vec3<f32>(1.0, 0.85, 0.85) * 3.5 * exp(-dDot * dDot / 0.000012)
           + CAT_RED * 1.4 * dotPower * exp(-dDot * dDot / 0.0002);

  var emissive = trail * 0.85 + core + CAT_GREEN * beam * 1.3 + burstGlow * 0.5 + scatter + glint + flareCol
               + prism + CAT_GREEN * bounce * (0.9 * edge + 0.05);
  emissive = min(emissive, vec3<f32>(8.0));
  let light = catAces(emissive);
  // The laser spills a faint red onto what it passes; the footage itself is
  // never tone-mapped.
  let spill = vec3<f32>(1.0) + CAT_RED * dotLight * 0.5 * laserAmt
            + vec3<f32>(0.2, 0.9, 0.3) * bounce;
  let base = clamp(src.rgb * spill, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);

  // Face guard: the source, exactly, inside the ellipse.
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let outRgb = mix(src.rgb, lit, guard);
  let alpha = clamp(max(src.a, catLuma(light) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let srcL = catLuma(src.rgb);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(0.3 + 0.3 * srcL, 0.8, catLuma(light) * guard), 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(trail, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(dotP, steer, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
