// ═══════════════════════════════════════════════════════════════════
//  WoF Pizza Box Thermal Aura
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: convection plumes that lift only off horizontal edges (a box
//         lid, a shoulder, a cap brim) and are carried up by a curling
//         draught in A; an amber cooling curve, gold at the lid and red
//         as it thins; heat shimmer that bends the picture by the heat
//         actually there; cyan lasers kept behind the subject, with a
//         cold rim where they pass its outline.
//         Second pass: cheese steam that hooks as it rises, an advected
//         field of its own; hot air that bends the lasers; a draught the
//         pointer stirs into two curls; a thermal surge on the drop that
//         parts round the face guard
//  A packing: r = heat, g = freshness (cools faster than r, so g / r is
//             the temperature colour), b = cyan laser afterglow, all raw
//             and capped at 4, a = 1 + steam (exactly 1 with none); texel
//             (0,0) = (pointer x, pointer y, hold, 1 + latch); texel (1,0) =
//             (eased mean luma, eased mids, steam timer, 1 + eased bass)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Thermal Aura   strength and height of the plumes
//    p2 Heat Shimmer   how far the hot air bends the picture
//    p3 Laser Slice    brightness of the cyan lasers behind the subject
//    p4 Face Radius    face guard from _wof.wgsl, default 0 = off
//  Pointer: warms a local updraft; hold turns it into a chimney. A quick
//  sweep drags the warm air along with it.
//  Click: a heat-shimmer ring that widens as it rises, and the thermal
//  surge, the drop. A softer bloom comes at 0.7 of every 10 s segment, as
//  if the lid had opened; the surge joins it with music.
//  Audio: bass swells the aura and bends the lasers, treble pulses the
//  lasers, mids lean them and raise the steam. The second-pass ideas are
//  all zero in silence with the pointer at rest.
//  Subject: depth where a depth map is bound, else what is brighter than
//  the clip's average. No picture bound: a courier at a door, unmoved.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const BOX_CYAN = vec3<f32>(0.05, 0.82, 1.0);
const HIST_CAP = 4.0;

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

// The courier: x = distance to the figure, y = distance to the pizza box.
fn courier(p: vec2<f32>, cx: f32, t: f32) -> vec2<f32> {
  let q = p - vec2<f32>(cx, 0.003 * sin(t * 1.1));
  // Head, cap and brim.
  var d = (length((q - vec2<f32>(0.0, 0.3)) / vec2<f32>(0.056, 0.07)) - 1.0) * 0.056;
  d = min(d, max(length(q - vec2<f32>(0.0, 0.272)) - 0.064, q.y - 0.268));
  d = min(d, sdBox(q - vec2<f32>(0.0, 0.27), vec2<f32>(0.082, 0.006)));
  // Neck, shoulders, body.
  d = min(d, sdBox(q - vec2<f32>(0.0, 0.38), vec2<f32>(0.022, 0.03)));
  d = min(d, sdBox(q - vec2<f32>(0.0, 0.73), vec2<f32>(0.1, 0.28)) - 0.04);
  // Forearms under the box.
  d = min(d, sdCapsule(q, vec2<f32>(-0.14, 0.5), vec2<f32>(-0.12, 0.64), 0.03));
  d = min(d, sdCapsule(q, vec2<f32>(0.14, 0.5), vec2<f32>(0.12, 0.64), 0.03));
  return vec2<f32>(d, sdBox(q - vec2<f32>(0.0, 0.6), vec2<f32>(0.2, 0.028)));
}

// Steam, kept in A's alpha above 1. The state texels hold none.
fn steamAt(c: vec2<i32>, dims: vec2<i32>) -> f32 {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < 2) {
    return 0.0;
  }
  return clamp(textureLoad(dataTextureC, q, 0).a - 1.0, 0.0, 1.0);
}

fn steamLerp(px: vec2<f32>, dims: vec2<i32>) -> f32 {
  let b = px - 0.5;
  let i = vec2<i32>(floor(b));
  let f = b - floor(b);
  return mix(mix(steamAt(i, dims), steamAt(i + vec2<i32>(1, 0), dims), f.x),
             mix(steamAt(i + vec2<i32>(0, 1), dims), steamAt(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// Thermal surge `age` seconds after the drop: a ragged front of hot air
// climbing from the bottom of the frame. x = heat, y = lift behind it.
fn surgeFront(p: vec2<f32>, age: f32, t: f32) -> vec2<f32> {
  if (age < 0.0 || age > 2.6) {
    return vec2<f32>(0.0);
  }
  let tongues = vnoise(vec2<f32>(p.x * 7.0 + 3.0, t * 0.8)) * 0.16 + vnoise(vec2<f32>(p.x * 19.0, t * 1.7 + 8.0)) * 0.07;
  let y = 1.06 - 0.62 * age - tongues;
  let d = (p.y - y) / 0.045;
  let fade = smoothstep(0.0, 0.12, age) * smoothstep(2.6, 1.5, age);
  let patches = 0.25 + 1.3 * smoothstep(0.3, 0.75, vnoise(vec2<f32>(p.x * 11.0 + 31.0, p.y * 3.0 - t * 0.6)));
  return vec2<f32>(exp(-d * d) * patches, smoothstep(-1.0, 1.0, d) * exp(-max(d, 0.0) * 0.12)) * fade;
}

fn courierMask(p: vec2<f32>, cx: f32, t: f32, pxH: f32) -> f32 {
  let d = courier(p, cx, t);
  return 1.0 - smoothstep(-pxH, pxH, min(d.x, d.y));
}

fn doorstep(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  var col = mix(vec3<f32>(0.01, 0.014, 0.042), vec3<f32>(0.03, 0.024, 0.06), smoothstep(0.0, 0.7, scr.y));
  // Street behind: a roofline, one window, the kerb.
  let hx = p.x - cx + 0.42;
  let roof = 0.42 + max(abs(hx) - 0.03, 0.0) * 0.5;
  col = mix(col, vec3<f32>(0.014, 0.013, 0.024), smoothstep(roof - pxH, roof + pxH, scr.y) * (1.0 - smoothstep(0.24, 0.24 + pxH, abs(hx))));
  col = mix(col, vec3<f32>(0.3, 0.17, 0.05), 1.0 - smoothstep(0.0, 0.003, sdBox(vec2<f32>(hx - 0.06, scr.y - 0.6), vec2<f32>(0.03, 0.035))));
  col = mix(col, vec3<f32>(0.014, 0.024, 0.018) * (0.6 + 0.8 * vnoise(p * vec2<f32>(130.0, 30.0))), smoothstep(0.8 - pxH, 0.8 + pxH, scr.y));
  // Courier in warm porch light from the lower front.
  let d = courier(p, cx, t);
  let q = p - vec2<f32>(cx, 0.0);
  let fig = 1.0 - smoothstep(-pxH, pxH, d.x);
  var body = vec3<f32>(0.2, 0.045, 0.03);
  if (q.y < 0.4) {
    body = vec3<f32>(0.3, 0.17, 0.11);
  }
  if (q.y < 0.277) {
    body = vec3<f32>(0.22, 0.04, 0.03);
  }
  // Deadpan: two dots and a ledge mouth.
  let eyeQ = vec2<f32>(abs(q.x) - 0.021, q.y - 0.297);
  body = mix(body, vec3<f32>(0.02), 1.0 - smoothstep(0.004, 0.006, length(eyeQ)));
  body = mix(body, vec3<f32>(0.08, 0.03, 0.025), 1.0 - smoothstep(0.0, 0.002, sdBox(q - vec2<f32>(0.0, 0.336), vec2<f32>(0.016, 0.0014))));
  col = mix(col, body * (0.35 + 0.75 * smoothstep(-0.14, 0.05, -d.x * 1.2 + 0.03)), fig);
  // Box: lid line, side panel, a red stripe.
  let bx = 1.0 - smoothstep(-pxH, pxH, d.y);
  let bq = q - vec2<f32>(0.0, 0.6);
  var card = mix(vec3<f32>(0.62, 0.45, 0.27), vec3<f32>(0.36, 0.23, 0.12), smoothstep(-0.03, 0.03, bq.y));
  card = mix(card, vec3<f32>(0.5, 0.06, 0.04), (1.0 - smoothstep(0.005, 0.006, abs(bq.y - 0.009))) * step(abs(bq.x), 0.17));
  card *= 1.0 - 0.6 * (1.0 - smoothstep(0.0, 0.002, abs(bq.y + 0.014)));
  return mix(col, card, bx);
}

fn srcLuma(scr: vec2<f32>) -> f32 {
  return luma(sampleSrc(scr));
}

// Curl of a rising noise field: sideways wander without piling heat up.
fn draught(p: vec2<f32>, t: f32) -> vec2<f32> {
  let q = p * vec2<f32>(8.0, 5.0) + vec2<f32>(0.0, t * 0.9);
  let e = 0.08;
  let n0 = vnoise(q + vec2<f32>(0.0, e)) - vnoise(q - vec2<f32>(0.0, e));
  let n1 = vnoise(q + vec2<f32>(e, 0.0)) - vnoise(q - vec2<f32>(e, 0.0));
  return vec2<f32>(n0, -n1) / (2.0 * e);
}

// Cooling colour: k = 1 fresh off the lid, 0 nearly gone.
fn ember(k: f32) -> vec3<f32> {
  let a = mix(vec3<f32>(0.75, 0.1, 0.02), vec3<f32>(1.0, 0.42, 0.06), smoothstep(0.0, 0.45, k));
  return mix(a, vec3<f32>(1.0, 0.78, 0.32), smoothstep(0.4, 1.0, k));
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
  let aura = clamp(u.zoom_params.x, 0.0, 1.0);
  let shimmer = clamp(u.zoom_params.y, 0.0, 1.0);
  let slice = clamp(u.zoom_params.z, 0.0, 1.0);
  let st1 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let meanL = mix(select(mean, clamp(st1.x, 0.0, 1.0), inited), mean, 0.05);

  // Eased audio for the second pass, back to exactly zero in silence.
  let pastM = select(0.0, clamp(st1.y, 0.0, 1.5), inited);
  let easedM = mix(pastM, mids, select(0.05, 0.25, mids > pastM));
  let midsE = select(0.0, easedM, easedM > 0.004);
  let pastB = select(0.0, clamp(st1.w - 1.0, 0.0, 1.5), inited);
  let easedB = mix(pastB, bass, select(0.06, 0.35, bass > pastB));
  let bassE = select(0.0, easedB, easedB > 0.004);
  let loud = smoothstep(0.08, 0.5, max(bass, max(mids, treble)));
  let lag = select(vec2<f32>(0.0), ptrRaw - st.xy, inited);
  let stir = lag * asp * smoothstep(0.004, 0.03, length(lag));

  // ── Drop: a click, and once a segment the lid opens a crack.
  let hit = dropFromClicks(t, 0.04, 1.2);
  let lid = segmentDrop(segmentPhase(t, SEGMENT_10S, 0.0), 0.7, SEGMENT_10S, 0.35, 1.8);
  let drop = clamp(max(hit, 0.65 * lid), 0.0, 1.0);
  let faceR = clamp(u.zoom_params.w, 0.0, 1.0) * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));

  // ── Picture, horizontal edges, and what counts as the subject.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var ledge = 0.0;
  var rim = 0.0;
  var subj = 0.0;
  let cx = 0.5 * aspect;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    let o = vec2<f32>(1.6 * pxH / aspect, 1.6 * pxH);
    let tl = srcLuma(scr + vec2<f32>(-o.x, -o.y));
    let tc = srcLuma(scr + vec2<f32>(0.0, -o.y));
    let tr = srcLuma(scr + vec2<f32>(o.x, -o.y));
    let ml = srcLuma(scr + vec2<f32>(-o.x, 0.0));
    let mr = srcLuma(scr + vec2<f32>(o.x, 0.0));
    let bl = srcLuma(scr + vec2<f32>(-o.x, o.y));
    let bc = srcLuma(scr + vec2<f32>(0.0, o.y));
    let br = srcLuma(scr + vec2<f32>(o.x, o.y));
    let gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
    let gy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
    ledge = smoothstep(0.12, 0.6, abs(gy) - 0.9 * abs(gx));
    rim = smoothstep(0.15, 0.7, length(vec2<f32>(gx, gy)));
    // Broad luma, so texture inside the subject does not punch holes.
    var broad = luma(src.rgb) * 2.0;
    for (var i = 0; i < 8; i++) {
      let a = f32(i) * TAU / 8.0;
      broad += srcLuma(scr + vec2<f32>(cos(a), sin(a)) * select(0.011, 0.024, (i & 1) == 1) / asp);
    }
    subj = smoothstep(meanL * 0.85 + 0.01, meanL * 1.3 + 0.05, broad / 10.0);
    // A bound depth map (near is high) separates the subject better.
    var lo = 1.0;
    var hi = 0.0;
    for (var i = 0; i < 9; i++) {
      let g = vec2<f32>(0.2 + 0.3 * f32(i % 3), 0.2 + 0.3 * f32(i / 3));
      let z = textureSampleLevel(readDepthTexture, non_filtering_sampler, g, 0.0).r;
      lo = min(lo, z);
      hi = max(hi, z);
    }
    let z = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
    let byDepth = smoothstep(0.42, 0.58, (z - lo) / max(hi - lo, 1e-3));
    subj = mix(subj, byDepth, smoothstep(0.12, 0.3, hi - lo));
  } else {
    src = vec4<f32>(doorstep(scr, aspect, t, pxH), 1.0);
    subj = courierMask(p, cx, t, pxH);
    let e = 1.6 * pxH;
    let gx = courierMask(p + vec2<f32>(e, 0.0), cx, t, pxH) - courierMask(p - vec2<f32>(e, 0.0), cx, t, pxH);
    let gy = courierMask(p + vec2<f32>(0.0, e), cx, t, pxH) - courierMask(p - vec2<f32>(0.0, e), cx, t, pxH);
    rim = clamp(length(vec2<f32>(gx, gy)), 0.0, 1.0);
    // Upward-facing outline steams; the box lid, in front, steams most.
    let bq = p - vec2<f32>(cx, 0.572 + 0.003 * sin(t * 1.1));
    let top = (1.0 - smoothstep(1.5 * pxH, 4.0 * pxH, abs(bq.y))) * step(abs(bq.x), 0.2);
    ledge = clamp(max(gy, 0.0) - abs(gx), 0.0, 1.0) * 0.5 + top * 1.3;
  }

  // ── Click rings: they widen as they rise.
  var ring = 0.0;
  var push = vec2<f32>(0.0);
  for (var k = 0u; k < 4u; k++) {
    if (k >= clicks) {
      break;
    }
    let idx = clicks - 1u - k;
    let age = t - u.ripples[idx].z;
    if (u.ripples[idx].z <= 0.0 || age < 0.0 || age > 3.2) {
      continue;
    }
    let c = genFlipY(genRippleUv(idx)) * asp - vec2<f32>(0.0, 0.17 * age);
    var d = (p - c) * vec2<f32>(1.0, 1.35);
    d += 0.012 * age * (vec2<f32>(vnoise(p * 17.0 + age), vnoise(p * 17.0 + 40.0 - age)) - 0.5);
    let r = max(length(d), 1e-4);
    let w = 0.012 + 0.014 * age;
    let x = (r - 0.03 - 0.2 * (1.0 - exp(-1.1 * age))) / w;
    let v = exp(-x * x) * dropEnvelope(age, 0.05, 2.2) * smoothstep(3.2, 2.6, age);
    ring += v;
    push += d / r * v * -x;
  }

  // ── Heat in A, carried up. Velocity is in heights per frame.
  let toPtr = p - ptr;
  let warm = exp(-dot(toPtr, toPtr) / mix(0.0016, 0.0035, hold)) * (0.3 + 0.9 * hold);
  let column = exp(-toPtr.x * toPtr.x / 0.006) * smoothstep(0.06, -0.02, toPtr.y) * (0.25 + 0.75 * hold);
  var vel = vec2<f32>(0.0, -0.0046 * (1.0 + 0.9 * column + 0.4 * drop));
  vel += draught(p, t) * 0.0011;
  // A chimney draws its surroundings in.
  vel.x -= toPtr.x * 0.03 * column;

  // Stirred updraft: a sweep drags the air at the pointer along its path and
  // leaves one curl on each side of it.
  if (any(stir != vec2<f32>(0.0))) {
    let near = exp(-dot(toPtr, toPtr) / 0.011);
    let across = (toPtr.x * stir.y - toPtr.y * stir.x) / 0.0055;
    vel += (stir * 0.1 + vec2<f32>(-toPtr.y, toPtr.x) * across * 0.07) * near;
  }

  // Thermal surge: the drop sends a front of heat up the frame. Air parts at
  // the face guard's ellipse and closes above it.
  var surge = vec2<f32>(0.0);
  for (var k = 0u; k < min(clicks, 3u); k++) {
    let start = u.ripples[clicks - 1u - k].z;
    if (start > 0.0) {
      surge = max(surge, surgeFront(p, t - start, t));
    }
  }
  if (loud > 0.0) {
    surge = max(surge, surgeFront(p, (segmentPhase(t, SEGMENT_10S, 0.0) - 0.7) * SEGMENT_10S, t) * 0.7 * loud);
  }
  if (surge.x + surge.y > 0.0) {
    vel.y -= 0.0045 * surge.y;
    if (faceR > 0.0) {
      let fr = vec2<f32>(faceR, faceR * 1.25);
      let fq = (p - vec2<f32>(0.5 * aspect, 0.36)) / fr;
      let fd = length(fq);
      let skin = exp(-max(fd - 1.0, 0.0) * 5.0) * smoothstep(0.0, 0.5, fd);
      // Below the middle the flow is turned aside, above it is drawn back in.
      vel.x += sign(fq.x) * skin * surge.y * 0.0075 * smoothstep(-0.9, 0.6, fq.y);
      vel.x -= sign(fq.x) * skin * surge.y * 0.004 * smoothstep(-0.2, -1.1, fq.y);
    }
  }
  var past = vec3<f32>(0.0);
  var glowPast = 0.0;
  if (inited) {
    let origin = vec2<f32>(coord) + 0.5 - vec2<f32>(vel.x, vel.y * sgn) * dimsF.y;
    past = histLerp(origin, dimsI);
    glowPast = histAt(coord, dimsI).b;
  }
  // Lids do not steam evenly: tongues wander along each edge.
  let tongue = smoothstep(0.32, 0.8, vnoise(vec2<f32>(p.x * 26.0 + 0.6 * sin(t * 0.7), t * 0.85 + scr.y * 9.0)));
  let feed = ledge * (0.25 + 1.2 * tongue) * mix(0.035, 0.115, aura) * step(0.001, aura) * (1.0 + 0.8 * bass + 1.2 * drop)
           + warm * 0.09 + ring * 0.04 + surge.x * guard * (0.03 + 0.05 * aura);
  let keep = mix(0.972, 0.99, aura);
  let heat = min(past.r * keep + feed, HIST_CAP);
  let fresh = min(past.g * (keep - 0.012) + feed, HIST_CAP);

  // ── Cheese steam: lifts off the same ledges, quicker and thinner than the
  // heat, and a tighter curl winds it into hooks. The timer lets the last of
  // it rise after the music stops, then the field is skipped.
  let steamT = select(max(select(0.0, clamp(st1.z, 0.0, 1.0), inited) - 0.005, 0.0), 1.0, midsE > 0.0);
  var steam = 0.0;
  if (steamT > 0.0) {
    let c1 = draught(p * 1.9 + vec2<f32>(3.0, 0.0), t * 0.8);
    let c2 = draught(p * 4.3 + vec2<f32>(0.0, 7.0), t * 0.6);
    let sv = vec2<f32>(0.0, -0.0062) + vec2<f32>(c1.x, c1.y * 0.6) * 0.0038 + c2 * 0.0022 + (vel - vec2<f32>(0.0, -0.0046));
    var old = 0.0;
    if (inited) {
      old = steamLerp(vec2<f32>(coord) + 0.5 - vec2<f32>(sv.x, sv.y * sgn) * dimsF.y, dimsI);
    }
    let vent = smoothstep(0.66, 0.84, vnoise(vec2<f32>(p.x * 46.0 + 11.0, t * 0.7 + scr.y * 13.0)));
    steam = clamp(old * 0.98 - 0.0012 + ledge * vent * smoothstep(0.04, 0.6, midsE) * 0.3, 0.0, 1.0) * smoothstep(0.0, 0.12, steamT);
  }

  // ── Lasers: five cold slices behind the subject, never over it.
  let pulse = (0.75 + 0.9 * treble) * (1.0 + 0.5 * drop);
  // Bent lasers: hot air is thinner, so a slice ripples and lifts through a
  // plume and runs straight again in the cold.
  let refr = clamp(1.1 * smoothstep(0.05, 0.8, bassE) + 0.8 * hold + hit + 0.7 * lid * loud, 0.0, 1.6) * smoothstep(0.0, 0.35, shimmer);
  var lp = p;
  if (refr > 0.0) {
    let thin = 1.0 - exp(-1.5 * heat);
    let wave = vnoise(p * vec2<f32>(21.0, 13.0) + vec2<f32>(0.0, t * 2.1)) - 0.5
             + 0.5 * (vnoise(p * vec2<f32>(47.0, 25.0) + vec2<f32>(9.0, t * 3.3)) - 0.5);
    lp = p + vec2<f32>(0.0, 0.028 * wave + 0.012) * thin * refr;
  }
  var beams = 0.0;
  var wide = 0.0;
  for (var i = 0; i < 5; i++) {
    let k = f32(i);
    let left = (i & 1) == 0;
    let o = vec2<f32>(select(aspect + 0.03, -0.03, left), 0.1 + 0.15 * k);
    let a0 = 0.1 * (2.0 - k) + 0.14 * sin(t * 0.33 + k * 1.9 + 0.5 * mids);
    let a = select(TAU * 0.5 - a0, a0, left);
    let rel = lp - o;
    let side = rel.x * sin(a) - rel.y * cos(a);
    beams += exp(-side * side / 0.0000042);
    wide += exp(-abs(side) / 0.012);
  }
  let behind = 1.0 - subj;
  let cold = beams * behind * slice * pulse;
  let glow = min(max(glowPast * 0.9, cold * 0.5), HIST_CAP);
  let laser = BOX_CYAN * (cold * 1.9 + wide * behind * slice * pulse * 0.13 + max(glow - cold * 0.5, 0.0) * 0.35)
            + vec3<f32>(0.75, 0.95, 1.0) * beams * beams * behind * slice * 0.35
            + BOX_CYAN * rim * wide * slice * pulse * 0.55;
  var stored = vec4<f32>(heat, fresh, glow, 1.0 + steam);
  if (coord.x == 1 && coord.y == 0) {
    stored = vec4<f32>(meanL, midsE, steamT, 1.0 + bassE);
  }

  // ── Shimmer: the picture bends by the heat in front of it.
  let hot = 1.0 - exp(-1.3 * heat);
  let nq = p * vec2<f32>(38.0, 22.0) + vec2<f32>(0.0, t * 3.0);
  let wob = vec2<f32>(vnoise(nq), vnoise(nq + vec2<f32>(37.0, 11.0))) - 0.5;
  let bend = (wob * 0.017 * hot * (1.0 + 0.5 * bass) + clamp(push, vec2<f32>(-1.5), vec2<f32>(1.5)) * 0.012) * shimmer;
  var bent = src.rgb;
  if (hasSource) {
    bent = sampleSrc(scr + bend / asp);
  } else {
    bent = doorstep(scr + bend / asp, aspect, t, pxH);
  }

  // ── Aura: filaments inside the plume, coloured by how far it has cooled.
  let fil = vnoise(p * vec2<f32>(30.0, 7.0) + vec2<f32>(wob.x * 1.4, t * 1.5)) * 0.6
          + vnoise(p * vec2<f32>(66.0, 13.0) + vec2<f32>(5.0, t * 2.3)) * 0.4;
  let temp = clamp(fresh / max(heat, 1e-3), 0.0, 1.0);
  let body = hot * (0.45 + 1.1 * fil * fil) * mix(0.35, 1.1, aura) * (1.0 + 0.7 * bass + 0.6 * drop);
  let warmth = ember(temp * temp) * body;
  let halo = vec3<f32>(1.0, 0.62, 0.22) * ring * (0.35 + 0.5 * fil);

  // Steam is pale and catches the cyan where a slice passes through it.
  let wisp = steam * (0.55 + 0.75 * fil);
  let cheese = (vec3<f32>(0.92, 0.84, 0.66) * 0.62 + BOX_CYAN * wide * slice * 0.35) * wisp;

  let emissive = clamp(warmth + halo + cheese + laser * (1.0 - 0.45 * hot), vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive);
  let base = clamp(bent, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);
  let cover = max(hot * 0.6, 0.5 * steam);

  // ── Face guard, default off: inside the ellipse the source is untouched.
  let shown = luma(light) * guard;
  let outCol = faceGuardApply(src, vec4<f32>(lit, clamp(max(src.a, max(luma(light), cover)), 0.0, 1.0)), guard);
  textureStore(writeTexture, coord, outCol);

  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depthIn, 0.85, shown), 0.0, 1.0), 0.0, 0.0, 0.0));

  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(ptrUv, hold, 1.0 + seen);
  }
  textureStore(dataTextureA, coord, stored);
}
