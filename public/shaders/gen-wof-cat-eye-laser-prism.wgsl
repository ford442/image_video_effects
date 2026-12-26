// ═══════════════════════════════════════════════════════════════════
//  WoF Cat Eye Laser Prism
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: an odd-eyed cat (one amber, one emerald) whose twin eyeshine
//         beams cross on the pointer; slit pupils that dilate with the
//         bass, and a slow blink that shutters the beams; prism flares
//         that ignite where a beam meets a Sobel edge and travel back
//         toward the eyes with red, green and blue bending apart (A → C);
//         a retro-flash on click that lights every outline at once.
//         Second pass: pupils that snap to slits on their own bright hits;
//         a wet fence rail that throws up a faint third beam; an emerald
//         eye that trails the amber one in a chase; other eyes that shine
//         back out of the dark as the flash ring passes
//  A packing: rgb = prism flare light (raw, linear, pre-ACES, capped at
//             5), a = 1; texel (0,0) = (pointer x, pointer y, hold,
//             1 + latch); texel (1,0) = (gaze lag x, gaze lag y, light
//             reflex, eased bass)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Gaze Power    brightness of the eyes and beams
//    p2 Dilation      resting pupil size, and with it beam width
//    p3 Prism Width   length and colour spread of the flares
//    p4 Face Radius   face guard from _wof.wgsl, default 0 = off
//  Pointer: steers the gaze; hold fixes it and tightens the stare. In a
//  quick sweep the second eye lags and the beams part.
//  Click: a feline retro-flash, the drop, answered by eyes in the dark. A
//  softer one comes at 0.7 of every 10 s segment.
//  Audio: bass dilates and wets the rail, mids and treble feed the flares
//  and their width, and bright flares narrow the pupils. The second-pass
//  ideas are all zero in silence with the pointer at rest.
//  No picture bound: a stand-in alley fence with silhouettes.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const CAT_AMBER = vec3<f32>(1.0, 0.55, 0.07);
const CAT_EMERALD = vec3<f32>(0.08, 1.0, 0.42);
const HIST_CAP = 5.0;

const TAU = 6.2831853;

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Integer hash of a lattice cell; safe for negative cells.
fn hash21(p: vec2<f32>) -> f32 {
  let q = bitcast<vec2<u32>>(vec2<i32>(floor(p)));
  var h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
  h = (h ^ (h >> 15u)) * 2246822519u;
  h = (h ^ (h >> 13u)) * 3266489917u;
  return f32((h ^ (h >> 16u)) >> 8u) / 16777216.0;
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = p - i;
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn sdCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn sdBox(p: vec2<f32>, h: vec2<f32>) -> f32 {
  let q = abs(p) - h;
  return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0);
}

fn sampleSrc(scr: vec2<f32>) -> vec3<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

// Is a picture bound? Mean luma of a 4 x 4 grid of taps (0 with no source).
fn sourceProbe() -> f32 {
  var s = 0.0;
  for (var i = 0; i < 16; i++) {
    s += luma(sampleSrc(vec2<f32>(0.14 + 0.24 * f32(i % 4), 0.14 + 0.24 * f32(i / 4))));
  }
  return s / 16.0;
}

// Exact feedback load. The state texel holds no light.
fn histAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < 2) {
    return vec3<f32>(0.0);
  }
  return clamp(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(0.0), vec3<f32>(HIST_CAP));
}

// Bilinear feedback at a fractional storage pixel, from four exact loads.
fn histLerp(px: vec2<f32>, dims: vec2<i32>) -> vec3<f32> {
  let b = px - 0.5;
  let i = vec2<i32>(floor(b));
  let f = b - floor(b);
  return mix(mix(histAt(i, dims), histAt(i + vec2<i32>(1, 0), dims), f.x),
             mix(histAt(i + vec2<i32>(0, 1), dims), histAt(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// A sitting cat, feet at the origin, about 0.2 tall at scale 1.
fn sdCat(q: vec2<f32>) -> f32 {
  var d = (length((q - vec2<f32>(0.0, -0.055)) / vec2<f32>(0.042, 0.062)) - 1.0) * 0.042;
  d = min(d, length(q - vec2<f32>(0.0, -0.138)) - 0.031);
  let e = vec2<f32>(abs(q.x) - 0.019, q.y + 0.166);
  d = min(d, max(e.y - 0.012, dot(vec2<f32>(abs(e.x), -e.y), vec2<f32>(0.9, 0.436)) - 0.0135));
  return min(d, sdCapsule(q, vec2<f32>(0.03, -0.012), vec2<f32>(0.085, -0.03), 0.009));
}

// Solid shapes of the stand-in alley: 1 inside a silhouette.
fn alleyMask(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> f32 {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  // Fence boards with uneven tops.
  let bi = floor(p.x / 0.062);
  let bf = abs(fract(p.x / 0.062) - 0.5);
  let top = 0.63 + 0.03 * hash21(vec2<f32>(bi, 3.0));
  var m = smoothstep(top - pxH, top + pxH, scr.y) * (1.0 - smoothstep(0.45, 0.47, bf));
  // The wall the near cat sits on.
  m = max(m, smoothstep(0.5 - pxH, 0.5 + pxH, scr.y) * (1.0 - smoothstep(0.33, 0.33 + pxH, p.x)));
  // Two of the cast in front of it.
  var d = 9.0;
  for (var k = 0; k < 2; k++) {
    let q = p - vec2<f32>(cx + mix(0.02, 0.3, f32(k)) + 0.004 * sin(t * 0.9 + 2.0 * f32(k)), 1.02);
    d = min(d, length(q - vec2<f32>(0.0, -0.58)) - 0.056);
    d = min(d, sdCapsule(q, vec2<f32>(0.0, -0.45), vec2<f32>(0.0, -0.22), 0.072));
    d = min(d, sdCapsule(q, vec2<f32>(-0.075, -0.45), vec2<f32>(-0.1, -0.22), 0.022));
    d = min(d, sdCapsule(q, vec2<f32>(0.075, -0.45), vec2<f32>(0.1, -0.22), 0.022));
    d = min(d, sdBox(q - vec2<f32>(0.0, -0.08), vec2<f32>(0.06, 0.16)));
  }
  // A second cat along the fence, watching.
  d = min(d, sdCat(p - vec2<f32>(aspect - 0.13, 0.65)));
  return max(m, 1.0 - smoothstep(-pxH, pxH, d));
}

fn alley(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  var col = mix(vec3<f32>(0.008, 0.012, 0.038), vec3<f32>(0.035, 0.04, 0.085), smoothstep(0.0, 0.7, scr.y));
  let moon = length(p - vec2<f32>(aspect - 0.22, 0.17));
  col += vec3<f32>(0.42, 0.46, 0.52) * (1.0 - smoothstep(0.048, 0.051, moon)) * (0.8 + 0.3 * vnoise(p * 45.0));
  col += vec3<f32>(0.05, 0.06, 0.09) * exp(-moon * 6.0);
  let m = alleyMask(scr, aspect, t, pxH);
  let grain = 0.6 + 0.6 * vnoise(p * vec2<f32>(90.0, 8.0));
  return mix(col, vec3<f32>(0.012, 0.011, 0.019) * grain, m);
}

fn srcLuma(scr: vec2<f32>) -> f32 {
  return luma(sampleSrc(scr));
}

// One eyeshine cone from e through the gaze point. w is its half angle.
fn eyeBeam(p: vec2<f32>, e: vec2<f32>, gaze: vec2<f32>, w: f32) -> f32 {
  let axis = normalize(gaze - e + vec2<f32>(1e-4, 1e-4));
  let rel = p - e;
  let along = dot(rel, axis);
  if (along <= 0.0) {
    return 0.0;
  }
  let side = abs(rel.x * axis.y - rel.y * axis.x);
  let r = 0.004 + along * w;
  let x = side / r;
  let cone = exp(-x * x * 1.6) * 0.55 + exp(-x * x * 26.0) * 0.6;
  return cone * smoothstep(0.0, 0.03, along) / (1.0 + 1.1 * along);
}

// An eye in local units (1 = half width). x = lit iris, y = inside the lids.
fn catEye(q: vec2<f32>, open: f32, dil: f32) -> vec2<f32> {
  let lid = max(1.0 - q.x * q.x, 0.0) * 0.72 * open;
  let inside = (1.0 - smoothstep(-0.06, 0.06, abs(q.y) - lid)) * step(abs(q.x), 1.0) * smoothstep(0.02, 0.15, open);
  let r = length(q);
  // Pupil: a lens-shaped slit that opens to nearly round.
  let pw = mix(0.07, 0.56, dil);
  let ph = 0.7;
  let slit = abs(q.x) - pw * (1.0 - q.y * q.y / (ph * ph));
  let pupil = 1.0 - smoothstep(-0.05, 0.05, slit);
  let fibre = 0.72 + 0.28 * cos(atan2(q.y, q.x) * 26.0) * smoothstep(0.15, 0.6, r);
  let iris = fibre * (0.55 + 0.75 * exp(-r * r * 1.4));
  // The tapetum shines back through the pupil too, only deeper.
  return vec2<f32>(mix(iris, 0.16 + 0.5 * dil * exp(-r * r * 5.0), pupil) * inside, inside);
}

// Is the picture dark at scr? Answering eyes open only in the dark.
fn darkAt(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32, pxH: f32) -> f32 {
  if (hasSource) {
    let o = vec2<f32>(0.018 / aspect, 0.0);
    return 1.0 - smoothstep(0.1, 0.24, max(srcLuma(scr), max(srcLuma(scr - o), srcLuma(scr + o))));
  }
  // The alley is dark all over; keep them off the open sky.
  return max(alleyMask(scr, aspect, t, pxH), smoothstep(0.52, 0.6, scr.y));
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
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);

  // ── State texel (0,0): eased pointer, hold ease, 1 + picture latch. The
  // latch rides out black frames in a clip so the stand-in never flashes in.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.99 && st.w < 2.01;
  let mean = sourceProbe();
  let latch = select(0.0, st.w - 1.0, inited);
  let seen = select(max(latch - 0.011, 0.0), 1.0, mean > 0.006);
  let hasSource = seen > 0.005;

  // scr is screen uv, y = 0 at the top. Storage row 0 is the top with a
  // picture bound and the bottom in the generator stage. The helpers return
  // the generator's storage uv, so one genFlipY brings them to scr.
  let sgn = select(-1.0, 1.0, hasSource);
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * asp;
  let down = u.zoom_config.w > 0.5;
  let ptrRaw = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrUv = mix(select(ptrRaw, st.xy, inited), ptrRaw, 0.16);
  let ptr = ptrUv * asp;
  let hold = mix(select(0.0, clamp(st.z, 0.0, 1.0), inited), select(0.0, 1.0, down), 0.1);
  let clicks = min(u32(u.config.y), 50u);
  let gazeAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let dilAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let prismAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceR = clamp(u.zoom_params.w, 0.0, 1.0) * 0.4;

  // Texel (1,0): how far the gaze trails the pointer, the light reflex and
  // eased bass. All four settle to exactly zero in a still, silent preset.
  let st1 = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(1, 0), 0), inited);
  let lag = select(vec2<f32>(0.0), ptrRaw - st.xy, inited);
  let trailed = clamp(st1.xy * 0.93 + lag * smoothstep(0.004, 0.03, length(lag)) * 0.16, vec2<f32>(-0.6), vec2<f32>(0.6));
  let trail = select(vec2<f32>(0.0), trailed, abs(trailed) > vec2<f32>(0.002));
  let reflex = clamp(st1.z, 0.0, 1.0);
  let easedB = mix(clamp(st1.w, 0.0, 1.5), bass, select(0.05, 0.3, bass > st1.w));
  let wet = select(0.0, easedB, easedB > 0.004);

  // ── Drop: the retro-flash. The segment gives a softer glint.
  let hit = dropFromClicks(t, 0.025, 0.8);
  let glint = segmentDrop(segmentPhase(t, SEGMENT_10S, 0.0), 0.7, SEGMENT_10S, 0.25, 1.4);
  let drop = clamp(max(hit, 0.55 * glint), 0.0, 1.0);

  // ── Eyes, pupils, blink.
  let faceC = vec2<f32>(0.17 * aspect, 0.25);
  let sep = 0.043;
  let eA = faceC + vec2<f32>(-sep, 0.0);
  let eB = faceC + vec2<f32>(sep, 0.0);
  let dil = clamp(0.1 + 0.6 * dilAmt + 0.35 * bass + 0.3 * hold - 0.45 * hit, 0.0, 1.0) * (1.0 - 0.8 * reflex);
  let bp = fract(t / 5.3) * 5.3;
  let blink = 1.0 - exp(-pow((bp - 4.4) / 0.11, 2.0));
  let open = max(blink, max(hold, hit)) * (1.0 - 0.15 * hold);

  // ── Gaze: idle drift around the pointer, gone when it is held.
  let wander = vec2<f32>(0.16 * sin(t * 0.47), 0.1 * sin(t * 0.71 + 1.0)) * (1.0 - hold);
  // Lagging gaze: amber keeps up, emerald arrives late.
  let gaze = ptr + wander;
  let gazeA = gaze - trail * asp * 0.3;
  let gazeB = gaze - trail * asp * 1.25;
  let width = mix(0.016, 0.075, dil) * (1.0 - 0.35 * hold);
  let power = 1.5 * gazeAmt * (0.85 + 0.35 * bass) * (1.0 + 1.6 * drop) * open * (1.0 + 0.6 * reflex);
  let bA = eyeBeam(p, eA, gazeA, width) * power;
  let bB = eyeBeam(p, eB, gazeB, width) * power;
  let beamSum = bA + bB;

  // ── Wet rail: rain on the fence rail mirrors both beams into one faint
  // third beam, rippled, with a gleam and hanging drops where they land.
  let soak = smoothstep(0.06, 0.8, wet);
  var railLight = vec3<f32>(0.0);
  if (soak > 0.0) {
    let railY = 0.685;
    let mid = 0.5 * (gazeA + gazeB) - faceC;
    let down01 = smoothstep(0.03, 0.12, mid.y);
    let slope = mid.x / max(mid.y, 0.03);
    let hitX = faceC.x + slope * (railY - faceC.y);
    // Mirror the pixel in the rail; ripples run along the water.
    let rip = 0.012 * (vnoise(vec2<f32>(p.x * 38.0 - t * 1.3, 2.0)) - 0.5) + 0.006 * (vnoise(vec2<f32>(p.x * 95.0 + t * 2.1, 6.0)) - 0.5);
    let above = railY - p.y;
    let mp = vec2<f32>(p.x + rip * (1.0 + 5.0 * max(above, 0.0)), railY + above);
    if (above > 0.0) {
      let m = CAT_AMBER * eyeBeam(mp, eA, gazeA, width * 0.7 + 0.004) + CAT_EMERALD * eyeBeam(mp, eB, gazeB, width * 0.7 + 0.004);
      railLight += (m * 0.75 + vec3<f32>(0.25, 0.28, 0.3) * luma(m)) * power * exp(-2.6 * above) * 0.5;
    }
    let near = exp(-pow((p.x - hitX) / (0.07 + 0.9 * width), 2.0));
    let film = exp(-pow((p.y - railY - rip * 0.4) / 0.0032, 2.0));
    railLight += mix(CAT_AMBER, CAT_EMERALD, smoothstep(-0.05, 0.05, p.x - hitX)) * film * (near * 1.5 + 0.022) * power;
    // Drops hang under the rail and take the light of whichever eye is near.
    let cell = floor(p.x / 0.021);
    let h = hash21(vec2<f32>(cell, 41.0));
    let dq = vec2<f32>(p.x - (cell + 0.25 + 0.5 * h) * 0.021, p.y - railY - 0.006 - 0.005 * h);
    railLight += vec3<f32>(0.85, 1.0, 0.8) * exp(-dot(dq * vec2<f32>(1.25, 0.8), dq * vec2<f32>(1.25, 0.8)) / 0.0000055) * step(0.35, h) * (near * 1.3 + 0.04) * power;
    railLight *= soak * down01;
  }

  // ── Picture and its Sobel edges.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var g = vec2<f32>(0.0);
  var solid = 0.0;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    let o = vec2<f32>(1.4 * pxH / aspect, 1.4 * pxH);
    let tl = srcLuma(scr + vec2<f32>(-o.x, -o.y));
    let tc = srcLuma(scr + vec2<f32>(0.0, -o.y));
    let tr = srcLuma(scr + vec2<f32>(o.x, -o.y));
    let ml = srcLuma(scr + vec2<f32>(-o.x, 0.0));
    let mr = srcLuma(scr + vec2<f32>(o.x, 0.0));
    let bl = srcLuma(scr + vec2<f32>(-o.x, o.y));
    let bc = srcLuma(scr + vec2<f32>(0.0, o.y));
    let br = srcLuma(scr + vec2<f32>(o.x, o.y));
    g = vec2<f32>((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl), (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr));
    solid = 1.0 - smoothstep(0.03, 0.2, luma(src.rgb));
  } else {
    src = vec4<f32>(alley(scr, aspect, t, pxH), 1.0);
    let e = 1.4 * pxH;
    g = vec2<f32>(alleyMask(scr + vec2<f32>(e / aspect, 0.0), aspect, t, pxH) - alleyMask(scr - vec2<f32>(e / aspect, 0.0), aspect, t, pxH),
                  alleyMask(scr + vec2<f32>(0.0, e), aspect, t, pxH) - alleyMask(scr - vec2<f32>(0.0, e), aspect, t, pxH)) * 0.8;
    solid = alleyMask(scr, aspect, t, pxH);
  }
  let edge = smoothstep(0.1, 0.6, length(g));

  // ── Prism flares. An edge in the beam always glints; the pointer near it
  // or the music makes it fire.
  let toPtr = p - ptr;
  let nearPtr = exp(-dot(toPtr, toPtr) / 0.012) * (0.7 + 0.8 * hold);
  let trig = 0.22 + 1.2 * nearPtr + 0.7 * mids + 0.9 * treble + 1.5 * drop;
  // Facets: neighbouring bits of an outline do not all face the eye.
  let facet = 0.35 + 1.1 * smoothstep(0.35, 0.8, vnoise(p * 34.0 + vec2<f32>(t * 0.5, 0.0)));
  let strike = edge * facet * (min(beamSum, 3.0) * trig + 0.55 * hit * gazeAmt);
  let share = bB / max(beamSum, 1e-4);
  let eyeCol = mix(CAT_AMBER, CAT_EMERALD, share);
  // White light enters the prism, tinted by the eye that sent it.
  let feed = strike * mix(vec3<f32>(1.0), eyeCol, 0.3) * 1.3;
  // Light heads home: each colour steps toward the eyes at its own angle.
  let home = normalize(faceC - p + vec2<f32>(1e-4, 1e-4));
  let wide = prismAmt * (1.0 + 0.7 * treble + 0.5 * mids + 0.6 * drop);
  let stride = (0.0004 + 0.0044 * wide) * dimsF.y;
  let bow = 0.1 + 0.42 * min(wide, 1.6);
  var past = vec3<f32>(0.0);
  if (inited) {
    for (var c = 0; c < 3; c++) {
      let a = (f32(c) - 1.0) * bow;
      let d = vec2<f32>(home.x * cos(a) - home.y * sin(a), home.x * sin(a) + home.y * cos(a));
      let sp = stride * (1.25 - 0.25 * f32(c));
      past[c] = histLerp(vec2<f32>(coord) + 0.5 - vec2<f32>(d.x, d.y * sgn) * sp, dimsI)[c];
    }
  }
  let kept = min(max(past * mix(0.86, 0.962, prismAmt), feed), vec3<f32>(HIST_CAP));
  var stored = vec4<f32>(kept, 1.0);

  // ── Click: a slit-shaped flash with a thin ring, like a camera catching
  // the cat.
  var flash = vec3<f32>(0.0);
  for (var k = 0u; k < 3u; k++) {
    if (k >= clicks) {
      break;
    }
    let idx = clicks - 1u - k;
    let age = t - u.ripples[idx].z;
    if (u.ripples[idx].z <= 0.0 || age < 0.0 || age > 2.0) {
      continue;
    }
    let env = dropEnvelope(age, 0.025, 0.7) * smoothstep(2.0, 1.5, age);
    let q = p - genFlipY(genRippleUv(idx)) * asp;
    let tall = 0.1 + 0.12 * env;
    let lens = max(1.0 - q.y * q.y / (tall * tall), 0.0);
    let slitW = 0.002 + 0.016 * env * lens;
    let slit = exp(-q.x * q.x / (slitW * slitW)) * lens;
    let streak = exp(-q.y * q.y / 0.000006) * exp(-abs(q.x) / (0.05 + 0.2 * env));
    let r = length(q) - 0.02 - 0.42 * age;
    // The ring disperses: green leads, amber follows.
    let ring = CAT_EMERALD * exp(-r * r / 0.00006) + CAT_AMBER * exp(-pow(r + 0.014, 2.0) / 0.00006);
    flash += (mix(CAT_AMBER, CAT_EMERALD, smoothstep(-0.012, 0.012, q.x)) * slit * 3.0 + vec3<f32>(1.0, 0.95, 0.8) * (slit * slit * 1.6 + streak * 1.2) + ring * 0.6) * env;
  }

  // ── The cat: a dark head around two burning eyes.
  let q0 = p - faceC;

  // ── Answering eyes: pairs in the dark shine back as the ring of the
  // last two flashes passes them, then shut one by one.
  var answer = vec3<f32>(0.0);
  for (var k = 0u; k < min(clicks, 2u); k++) {
    let idx = clicks - 1u - k;
    let start = u.ripples[idx].z;
    let since = t - start;
    if (start <= 0.0 || since < 0.0 || since > 4.2) {
      continue;
    }
    let click = genFlipY(genRippleUv(idx)) * asp;
    let grid = vec2<f32>(0.24, 0.15);
    let id = floor(p / grid);
    let seed = id + vec2<f32>(floor(fract(start * 0.731) * 97.0), floor(fract(start * 0.377) * 89.0));
    let h1 = hash21(seed);
    let h2 = hash21(seed + vec2<f32>(53.0, 19.0));
    let c = (id + vec2<f32>(0.3 + 0.4 * h2, 0.32 + 0.36 * fract(h2 * 17.0))) * grid;
    let cs = c / asp;
    let dc = p - c;
    if (h1 > 0.36 && all(cs > vec2<f32>(0.03)) && all(cs < vec2<f32>(0.97)) && abs(dc.y) < 0.06) {
      let size = 0.0105 + 0.0055 * h2;
      // Never inside the face guard, nor across its feather, nor on our cat.
      let room = size * 4.0;
      let clear = faceGuardMask(cs, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(select(0.0, (faceR + room) / aspect, faceR > 0.0), faceR * 1.25 + room), 0.03));
      let own = smoothstep(0.17, 0.2, length((c - faceC - vec2<f32>(0.0, 0.13)) * vec2<f32>(1.0, 0.62)));
      let lit = since - max(length(c - click) - 0.02, 0.0) / 0.42;
      let shut = 1.1 + 1.7 * fract(h1 * 29.0);
      let lids = smoothstep(0.0, 0.12, lit) * smoothstep(shut + 0.16, shut, lit) * smoothstep(4.2, 3.8, since);
      let amt = lids * step(0.999, clear) * own * darkAt(cs, hasSource, aspect, t, pxH) * gazeAmt;
      if (amt > 0.0) {
        let gap = size * 1.75;
        let e = vec2<f32>(abs(dc.x) - gap, dc.y);
        let shine = catEye(e / size, lids, 0.25);
        let tint = mix(CAT_AMBER, CAT_EMERALD, step(0.5, fract(h2 * 7.0)));
        answer += tint * (shine.x * 2.6 + 0.5 * exp(-length(e) / (size * 1.1))) * amt * (0.55 + 0.9 * exp(-1.6 * max(lit, 0.0)));
      }
    }
  }
  var hd = (length((q0 - vec2<f32>(0.0, 0.012)) / vec2<f32>(0.098, 0.08)) - 1.0) * 0.08;
  let ear = vec2<f32>(abs(q0.x) - 0.057, q0.y + 0.075);
  hd = min(hd, max(ear.y - 0.035, dot(vec2<f32>(abs(ear.x), -ear.y), vec2<f32>(0.88, 0.475)) - 0.019));
  let bodyD = (length((q0 - vec2<f32>(0.0, 0.2)) / vec2<f32>(0.115, 0.15)) - 1.0) * 0.115;
  let headM = 1.0 - smoothstep(-pxH, 0.004, hd);
  let bodyM = (1.0 - smoothstep(-pxH, 0.02, bodyD)) * select(1.0, 0.55 * smoothstep(0.31, 0.2, q0.y), hasSource);
  let fur = max(headM, bodyM);
  let furRim = exp(-abs(hd) / 0.0035) * 0.14;
  let look = clamp((gazeA - faceC) * 0.22, vec2<f32>(-0.16), vec2<f32>(0.16));
  let lookB = clamp((gazeB - faceC) * 0.22, vec2<f32>(-0.16), vec2<f32>(0.16));
  let tiltA = vec2<f32>(p - eA);
  let tiltB = vec2<f32>(p - eB);
  let eyeA = catEye((vec2<f32>(tiltA.x, tiltA.y - 0.16 * tiltA.x)) / 0.029 - look * 0.6, open, dil);
  let eyeB = catEye((vec2<f32>(tiltB.x, tiltB.y + 0.16 * tiltB.x)) / 0.029 - lookB * 0.6, open, dil);
  let burn = gazeAmt * (1.5 + 0.8 * bass + 3.0 * drop);
  let halo = open * gazeAmt * (0.16 + 0.12 * dil + 0.5 * drop);
  let eyes = CAT_AMBER * (eyeA.x * burn + halo * exp(-length(tiltA) * 22.0))
           + CAT_EMERALD * (eyeB.x * burn + halo * exp(-length(tiltB) * 22.0));

  // ── Compose. Night haze shows the beams; dark shapes swallow them, all
  // but the outline.
  let haze = 0.55 + 0.6 * vnoise(p * vec2<f32>(5.0, 9.0) + vec2<f32>(-t * 0.16, t * 0.05)) * (0.7 + 0.6 * vnoise(p * 19.0 + vec2<f32>(t * 0.2, 4.0)));
  let air = haze * (1.0 - 0.62 * solid);
  let beams = (CAT_AMBER * bA + CAT_EMERALD * bB) * air * 0.62;
  let graze = eyeCol * edge * min(beamSum, 2.5) * 0.7;
  let outline = mix(CAT_AMBER, CAT_EMERALD, smoothstep(0.25, 0.75, scr.x)) * edge * hit * gazeAmt * 0.9;
  let front = 1.0 - 0.95 * fur;
  let emissive = clamp((beams + graze + outline + kept * mix(0.7, 1.7, prismAmt) + railLight + answer) * front + eyes + eyeCol * furRim * gazeAmt + flash,
                       vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive);
  // Where the beam lands, the picture itself is lit.
  let landed = src.rgb * (1.0 + 0.9 * min(beamSum, 2.0) * eyeCol);
  let base = clamp(mix(landed, vec3<f32>(0.008, 0.007, 0.011), fur * 0.94), vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);
  let cover = fur;

  // ── Face guard, default off: inside the ellipse the source is untouched.
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let shown = luma(light) * guard;
  let outCol = faceGuardApply(src, vec4<f32>(lit, clamp(max(src.a, max(luma(light), cover)), 0.0, 1.0)), guard);
  textureStore(writeTexture, coord, outCol);

  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depthIn, 0.85, shown), 0.0, 1.0), 0.0, 0.0, 0.0));

  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(ptrUv, hold, 1.0 + seen);
  } else if (coord.x == 1 && coord.y == 0) {
    // Light reflex: the brightest flares along the gaze shut the pupils
    // fast; they open again slowly. Idle flares are too faint to count.
    var glare = 0.0;
    let axis = gaze - faceC;
    let side = vec2<f32>(-axis.y, axis.x);
    for (var i = 0; i < 160; i++) {
      let f = 0.3 + 0.075 * f32(i / 8);
      let at = (faceC + axis * f + side * f * (0.045 * f32(i % 8) - 0.16)) / asp;
      if (all(at >= vec2<f32>(0.0)) && all(at <= vec2<f32>(1.0))) {
        let sp = vec2<f32>(at.x, select(1.0 - at.y, at.y, hasSource)) * dimsF;
        glare += min(luma(histAt(vec2<i32>(sp), dimsI)), 2.0);
      }
    }
    // Only what the music, a held stare or a flash lit may shut them.
    let wake = clamp(1.4 * max(mids, treble) + hold + hit, 0.0, 1.0);
    let want = smoothstep(0.003, 0.06, glare / 160.0) * wake;
    let snap = mix(reflex, want, select(0.035, 0.3, want > reflex));
    stored = vec4<f32>(trail, select(0.0, snap, snap > 0.004), wet);
  }
  textureStore(dataTextureA, coord, stored);
}
