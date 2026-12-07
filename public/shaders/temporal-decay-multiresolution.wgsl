// ═══════════════════════════════════════════════════════════════════
//  Temporal Decay Multiresolution
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, temporal, history-ring, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-30 (prev 2026-10-04), 2026-11-22, 2026-11-29, 2026-12-07
//  Ideas: decay-shaped timescale kernels; time-inversion click rings; cross-scale cascade; stationary mute; scale-coupled timescales (slower bands are spatially coarser); temporal band-pass glint (Eulerian-style onset overshoot); temporal loupe under the pointer; Laplacian residual on the fast channel; recursive ultra band (C read: an IIR ultra-slow luma that remembers past the 7-frame ring, held in A.a, real-time rate); retinal afterimage (where the remembered luma exceeds the live one, a complementary tint lingers)
//  A packing: A.rg = display RG; A.b = frame clock (time mod 8 s); A.a = -55.001 - 0.99*U, U = recursive ultra luma 0..1
//             (band (-56,-55] = ours; zero C / other effects seed U from the ring average). Only this shader reads its A.
//             writeTexture = display RGBA, alpha = HEAD's ultra-slow luminance (unchanged).
//  ACES grades the live photo once. History is previous presented output, so the held composite is not graded again.
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a
//         hardcoded 8 — see HISTORY RING DEPTH below
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//  Created: 2026-05-23
//  By: Copilot
//
//  Sibling of sim-decay-system-rgba. Maps the four output channels
//  to four distinct temporal timescales pulled from the history ring
//  (exponentially weighted, overlapping windows — see Idea 1 below):
//    R = fast   (ages 1–3): recent flickers and fast motion
//    G = medium (ages 3–6): medium-speed movement
//    B = slow   (ages 5–7): slow drift and near-static regions
//    A = ultra  (avg of all 7):    scene-level accumulated luminance
//  The ring holds this shader's own previous OUTPUTS (slotDispatch: blitReadTex = writeTex).
//  Per-channel decay constants let each timescale fade independently.
//  Stacks cleanly behind sim-decay-system-rgba in slot 0 → slot 1.
//
//  zoom_params layout:
//    x = fast-decay  rate (0→0.82, 1→0.97, default 0.5→0.895)
//    y = medium-decay rate (0→0.88, 1→0.98, default 0.5→0.93)
//    z = slow-decay   rate (0→0.93, 1→0.99, default 0.5→0.96)
//    w = blend with original (0→full multiRes, 1→original, default 0.3)
//
//  extraBuffer layout:
//    [0]=bass  [1]=mid  [2]=treble  [3]=reserved  [4]=historyHead  [5..132]=FFT bins
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=fastDecay, y=medDecay, z=slowDecay, w=origBlend
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

// Live photo only. The ring copies presented color, so the composite is not graded again.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ── History ring read (#1307) ────────────────────────────────────
// Every ring read goes through here. Ages clamp to the oldest layer the ring
// actually holds; age 0 is the live frame — which is all a 1-layer ring has
// (the host never writes a 1-layer ring, so its layer 0 is stale). On an
// 8-layer ring this is the same layer lookup as before. Mirrors
// temporal-slit-scan.wgsl frameAt.
fn frameAt(uv: vec2<f32>, head: u32, depth: u32, age: u32, current: vec4<f32>) -> vec4<f32> {
  let a = min(age, depth - 1u);
  if (a == 0u) { return current; }
  let layer = (head + depth - a) % depth;
  return textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Make the advertised mouse interaction real: a critically damped temporal
  // lens follows the pointer using only persistent-safe slots [133..138].
  let rawMouse = u.zoom_config.yz;
  let hasSpringState = arrayLength(&extraBuffer) > 138u;
  var mouse = rawMouse;
  if (hasSpringState && extraBuffer[138] > 0.5) {
    mouse = vec2<f32>(extraBuffer[133], extraBuffer[134]);
  }
  if (global_id.x == 0u && global_id.y == 0u && hasSpringState) {
    var springPos = mouse;
    var springVel = vec2<f32>(extraBuffer[135], extraBuffer[136]);
    if (extraBuffer[138] <= 0.5) {
      springPos = rawMouse;
      springVel = vec2<f32>(0.0);
    } else {
      let dt = clamp(time - extraBuffer[137], 0.001, 0.05);
      let omega = 7.0;
      let accel = (rawMouse - springPos) * (omega * omega) - springVel * (2.0 * omega);
      springVel += accel * dt;
      springPos += springVel * dt;
    }
    extraBuffer[133] = springPos.x;
    extraBuffer[134] = springPos.y;
    extraBuffer[135] = springVel.x;
    extraBuffer[136] = springVel.y;
    extraBuffer[137] = time;
    extraBuffer[138] = 1.0;
  }

  let aspect = res.x / max(res.y, 0.001);
  let mouseDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  let mouseLens = 1.0 - smoothstep(0.08, 0.42, mouseDist);

  // Clicks launch temporal echo rings that briefly refract the history lookup.
  var clickEcho = 0.0;
  var clickWarp = vec2<f32>(0.0);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri++) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    let safeAge = max(age, 0.0);
    let live = step(0.0, age) * (1.0 - step(1.8, age));
    let rv = (uv - rp.xy) * vec2<f32>(aspect, 1.0);
    let rd = length(rv);
    let ring = 1.0 - smoothstep(0.012, 0.045, abs(rd - safeAge * 0.34));
    let echo = ring * exp(-safeAge * 1.5) * live;
    let radial = select(vec2<f32>(0.0), rv / max(rd, 0.0001), rd > 0.0001);
    clickWarp += vec2<f32>(radial.x / aspect, radial.y) * echo * 0.018;
    clickEcho = max(clickEcho, echo);
  }
  let historyUV = clamp(mouse + (uv - mouse) * (1.0 - mouseLens * 0.035) + clickWarp, vec2<f32>(0.0), vec2<f32>(1.0));

  // Per-channel decay rates; bass lengthens the fast-decay trail on beats
  let regionBin = (u32(floor(uv.x * 4.0)) + u32(floor(uv.y * 4.0)) * 5u) % 8u + 1u;
  // Rescue (2026-11-22): HEAD read plasmaBuffer[1..8], which the engine never uploads
  // (only plasmaBuffer[0]), so this term was a permanent 0. The per-region band energy
  // now comes from the real FFT bins: region 1..8 → one bin per 16-bin slice.
  let fftBin = 5u + (regionBin - 1u) * 16u + 2u;
  let fftRegion = select(0.0, clamp(extraBuffer[fftBin], 0.0, 1.0), fftBin < arrayLength(&extraBuffer));
  let decayFastBase = clamp(0.82 + u.zoom_params.x * 0.15 + bass * 0.05 + fftRegion * 0.01, 0.0, 0.999);
  // ── Idea 1: temporal loupe ──────────────────────────────────────
  // The pointer already owns a lens. Inside it the fast window collapses
  // onto the newest age. Fast Decay still sets the rate everywhere else.
  let decayFast = mix(decayFastBase, min(decayFastBase, 0.55), mouseLens);
  let decayMedium = clamp(0.88 + u.zoom_params.y * 0.10 + mids * 0.02 + fftRegion * 0.008, 0.0, 0.999);
  let decaySlow   = clamp(0.93 + u.zoom_params.z * 0.06 + treble * 0.006, 0.0, 0.999);
  let origBlend   = u.zoom_params.w;

  let historyHead = u32(extraBuffer[4]);
  let currentLin = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let current = vec4<f32>(acesToneMap(max(currentLin.rgb, vec3<f32>(0.0))), currentLin.a);

  // ── HISTORY RING DEPTH (floor fix, 2026-09-21) ───────────────────────────
  // The ring is at most 8 layers; after the VRAM probe the runtime may
  // allocate 8, 4 or 1, and it wraps its write head at the ALLOCATED count
  // (renderer/webgpu/frame.ts). A hardcoded ring depth of 8 asked for layers
  // that do not exist on a 4- or 1-layer device and WGSL clamped them to the
  // last layer: scrambled frame order, silently. `reach` is the oldest age
  // this ring can actually supply; loops stop there rather than re-reading
  // the oldest layer for every missing age.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let reach = histDepth - 1u;
  let ageCap = min(7u, reach);

  // Sample every ring age the ring actually holds, once.
  var hs: array<vec4<f32>, 8>;
  var ultraSum = vec4<f32>(0.0);
  let ultraCount = max(reach, 1u);
  for (var age: u32 = 1u; age <= ageCap; age = age + 1u) {
    // ── Idea 1: scale-coupled timescales ──────────────────────────
    // A temporal pyramid's slower levels are also spatially coarser. Each ring age is
    // read at a tap offset that grows with age (0 px for ages 1–2, 1.2 for 3–4, 2.4 for
    // 5–7; golden-angle direction per age; scaled by the slow-decay slider so a longer
    // memory is a coarser one). The medium/slow windows average their ages at different
    // offsets, i.e. a 3–4 tap softening of the slow band at zero extra samples.
    let tapR = select(select(0.0, 1.2, age >= 3u), 2.4, age >= 5u) * (0.6 + 0.8 * u.zoom_params.z);
    let tapA = f32(age) * 2.39996323;
    let tapUV = clamp(historyUV + vec2<f32>(cos(tapA), sin(tapA)) * tapR / res, vec2<f32>(0.0), vec2<f32>(1.0));
    hs[age] = frameAt(tapUV, historyHead, histDepth, age, current);
    if (age <= ultraCount) { ultraSum += hs[age]; }
  }
  // 1-layer ring: no history at all, so every timescale is the live frame.
  let ultraAvg = select(ultraSum / f32(ultraCount), current, reach == 0u);
  // A band whose ages the ring cannot reach falls back to the oldest real frame.
  let oldest = select(hs[ageCap], current, reach == 0u);

  // Idea 1 — decay-shaped timescale kernels: each channel reads an exponentially weighted
  // window anchored at its band's defining age (fast/medium: the newest age, slow: the
  // oldest), weight = decay^(distance from anchor). A high decay spreads the window across
  // the band; a low one collapses it onto the anchor frame. HEAD's fixed windows were
  // fast = ages 1–2, medium = 4–5, slow = 7; the bands now overlap as fast 1–3, medium 3–6, slow 5–7.
  var fastK = vec4<f32>(0.0); var fastW = 0.0;
  var medK  = vec4<f32>(0.0); var medW  = 0.0;
  var slowK = vec4<f32>(0.0); var slowW = 0.0;
  // Weights sum only the ages actually read; on a 4-layer ring medium and slow
  // both collapse onto age 3, the oldest frame held.
  for (var age: u32 = 1u; age <= ageCap; age = age + 1u) {
    let a = f32(age);
    if (age <= 3u) { let w = pow(decayFast, a - 1.0); fastK += hs[age] * w; fastW += w; }
    if (age >= 3u && age <= 6u) { let w = pow(decayMedium, a - 3.0); medK += hs[age] * w; medW += w; }
    if (age >= 5u) { let w = pow(decaySlow, 7.0 - a); slowK += hs[age] * w; slowW += w; }
  }
  if (fastW > 0.0) { fastK /= fastW; } else { fastK = oldest; }
  if (medW > 0.0) { medK /= medW; } else { medK = oldest; }
  if (slowW > 0.0) { slowK /= slowW; } else { slowK = oldest; }
  // ── Idea 2: Laplacian residual ──────────────────────────────────
  // Captured before the cascade leak. Positive detail the medium window
  // smoothed out of the fast channel. The max-hold below keeps the floor.
  let fastDetail = max(fastK.r - medK.r, 0.0);

  // ── Idea 2: temporal band-pass glint ───────────────────────────
  // fastK − slowK is the file's own band-pass (stationary mute below uses only its
  // magnitude). Its positive part is what has just risen above the long-run baseline —
  // an onset — and lifts the held colour a little, the way Eulerian video magnification
  // adds an amplified band back. Positive part only, so the max-hold floor (out ≥ live
  // frame) stands; capped at 0.2 and clamped below so the ring feedback stays bounded.
  let bpL = dot(fastK.rgb - slowK.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  // Gate: only where consecutive ring frames really differ. Ages 1 and 2 are read at the
  // same tap offset (Idea 1), so |hs[1] − hs[2]| is purely temporal; without it the slow
  // band's spatial offset would read a static texture gradient as an "onset".
  let act = select(0.0, smoothstep(0.01, 0.08, abs(dot(hs[1].rgb - hs[2].rgb, vec3<f32>(0.2126, 0.7152, 0.0722)))), ageCap >= 2u);
  let glint = clamp(bpL, 0.0, 0.2) * 0.8 * act;

  // ── Idea 2: stationary mute ─────────────────────────────────────
  // Measured before the cascade, so "still" means the timescales already
  // agree. Collapse those windows toward the ultra-slow luma.
  let stillL = (ultraAvg.r + ultraAvg.g + ultraAvg.b) / 3.0;
  // ── Idea 9: recursive ultra band ────────────────────────────────
  // The ring stops at 7 frames (~0.12 s at 60 fps). C carries an IIR of the ring
  // average. It rises fast (0.08 s, so a fresh start or a brightening scene is not
  // held dark) and falls on a real-time constant set by Slow Decay (0.6 s..2.4 s),
  // so the stationary mute keeps what was bright there seconds ago.
  let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(res) - 1), 0);
  let haveU = prevC.a <= -55.0 && prevC.a > -56.0;
  let uPrev = select(stillL, clamp((-55.001 - prevC.a) / 0.99, 0.0, 1.0), haveU);
  let clockNow = time % 8.0;
  let dtPrev = select(0.0, clamp((clockNow - prevC.b + 8.0) % 8.0, 0.0, 0.25), haveU);
  let tauU = select(0.6 + 1.8 * u.zoom_params.z, 0.08, stillL > uPrev);
  let ultraU = clamp(mix(uPrev, stillL, 1.0 - exp(-dtPrev / tauU)), 0.0, 1.0);
  let agree = 1.0 - smoothstep(0.02, 0.18, length(fastK.rgb - slowK.rgb));

  // ── Idea 1: cross-scale cascade ─────────────────────────────────
  // What a fast window forgets leaks into the next slower one, so motion
  // does not vanish between timescales. Leak rides the decay sliders.
  let leakFM = clamp((1.0 - decayFast) * 2.0, 0.0, 0.45);
  let leakMS = clamp((1.0 - decayMedium) * 2.0, 0.0, 0.45);
  medK = mix(medK, fastK, leakFM);
  slowK = mix(slowK, medK, leakMS);

  // Idea 9: the mute now collapses toward the recursive ultra luma instead of the 7-frame average.
  let stillC = vec4<f32>(vec3<f32>(ultraU), fastK.a);
  fastK = mix(fastK, stillC, agree * 0.65);
  medK = mix(medK, vec4<f32>(vec3<f32>(ultraU), medK.a), agree * 0.65);
  slowK = mix(slowK, vec4<f32>(vec3<f32>(ultraU), slowK.a), agree * 0.65);

  // ── Idea 10: retinal afterimage ─────────────────────────────────
  // Where the remembered luma is brighter than the live frame, something bright
  // has left. Its complementary hue (from the slow window) lingers on the spot
  // and fades as U relaxes. Positive add before the max-hold, capped.
  let liveL = (current.r + current.g + current.b) / 3.0;
  let deficit = clamp(ultraU - liveL - 0.03, 0.0, 0.5);
  let slowMax = max(slowK.r, max(slowK.g, slowK.b));
  let afterTint = (vec3<f32>(slowMax) - slowK.rgb) * 0.35 * deficit;

  // Idea 2 — time-inversion echo rings: inside a click's echo front the channels swap
  // timescales (R reads slow, B reads fast), so the ring passes as inverted colour-time.
  let swapT = smoothstep(0.15, 0.7, clickEcho);
  let rSrc = mix(fastK.r, slowK.r, swapT) + afterTint.r;
  let bSrc = mix(slowK.b, fastK.b, swapT) + afterTint.b;

  // ── Per-channel max(current, decayed_history) ─────────────────────────────
  let r = max(current.r, rSrc * decayFast + fastDetail * 0.4 * (0.4 + 0.6 * u.zoom_params.x));
  let g = max(current.g, (medK.g + afterTint.g) * decayMedium);
  let b = max(current.b, bSrc    * decaySlow);
  // Alpha channel encodes ultra-slow luminance (useful for downstream slots)
  let a = stillL;

  let glinted = min(vec3<f32>(r, g, b) + vec3<f32>(glint), max(vec3<f32>(1.0), current.rgb));
  let multiRes = vec4<f32>(glinted, a);
  let localOrigBlend = clamp(origBlend - mouseLens * 0.15 - clickEcho * 0.25, 0.0, 1.0);
  let output   = mix(multiRes, current, localOrigBlend);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, output);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(output.rg, clockNow, -55.001 - 0.99 * ultraU));
}
