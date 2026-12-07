// ═══════════════════════════════════════════════════════════════════
//  Spatio-Temporal 3D Convolution
//  Category: post-processing
//  Features: temporal, history-ring, advanced-convolution, audio-reactive,
//             spatio-temporal, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-21, 2026-11-22, 2026-11-29, 2026-12-07
//  Ideas: motion-adaptive temporal weights (NR mode); variance-driven NR strength; linear-light shutter integration (motion-blur mode); noise-gated temporal coring (sharpen mode); overdrive limiter, a temporal anti-halo envelope (sharpen mode, §12.2A); light painting — moving highlights keep their streak (motion-blur mode); neighbourhood-clamped recursive history (C read, TAA-style clamp to the live 3×3 envelope, denoise mode, §12.9 I); range-weighted (cross-bilateral) live taps (denoise mode)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = -34.25 history tag (C.a in (-34.5,-34] = ours; writeTexture keeps the real alpha). The ring (copied from writeTexture) holds this shader's own display outputs, decoded with the exact inverse curve on read; C (last A) is read exact, in display space.
//  ACES note (2026-11-29): the display output now takes the catalog ACES fit, on request. This reverses the
//  2026-11-22 passthrough decision and regrades the picture (1.0→0.80, 0.5→0.62, 0.05→0.044). All temporal
//  maths still runs in the pre-tonemap space, so the curve is applied once and never compounds.
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a hardcoded 8
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//  Created: 2026-05-23
//  By: Copilot
//
//  Implements 3×3×T spatio-temporal convolution as requested in the
//  Next-Gen Convolutions feature spec.  A 3×3 spatial kernel is
//  evaluated at each of T history frames, and the contributions are
//  blended according to a temporal weighting profile.
//
//  Three modes controlled by Param 3 (mode slider):
//    0.0 – 0.33 : TEMPORAL NOISE REDUCTION
//          Averages nearby frames (weighted by temporal distance).
//          Reduces flickering and sensor noise while preserving motion
//          better than a pure spatial blur.
//    0.33 – 0.67: MOTION BLUR
//          Exponentially accumulates past frames producing a smooth,
//          directional blur effect on fast-moving objects.
//    0.67 – 1.0 : TEMPORAL SHARPENING
//          Computes the temporal mean and subtracts it from the current
//          frame, then boosts the residual.  Emphasises transient
//          flashes, pops, and rapid changes while suppressing static
//          background.
//
//  zoom_params layout:
//    x = spatial kernel sigma (0→sharp 1px, 1→wide 3px, default 0.4)
//    y = temporal depth  (0→2 frames, 1→7 frames, default 0.5)
//    z = mode (0=denoise, 0.5=motion-blur, 1=sharpen, default 0.0)
//    w = effect strength (0→off, 1→full, default 0.7)
//
//  extraBuffer layout:
//    [0]=bass  [1]=mid  [2]=treble  [3]=reserved  [4]=historyHead
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=spatialSigma, y=tempDepth, z=mode, w=strength
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

// ── Display transform ────────────────────────────────────────────────────────
// Catalog ACES fit, applied to the display output only. The history ring holds that
// display output, so every history tap goes through the exact inverse first: the
// temporal maths below runs in the space it always did and the curve never compounds.
fn aces_tonemap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Positive root of (2.43y − 2.51)x² + (0.59y − 0.03)x + 0.14y = 0, multiplied out
// because it runs on every history tap. The clamp is the guard: on [0,1] the square
// root's argument stays ≥ 0.0009 and the divisor ≥ 0.16.
fn aces_inverse(y: vec3<f32>) -> vec3<f32> {
  let v = clamp(y, vec3<f32>(0.0), vec3<f32>(1.0));
  return (0.59 * v - 0.03 + sqrt(v * (1.3702 - 1.0127 * v) + 0.0009)) / (5.02 - 4.86 * v);
}

// ── 3×3 Gaussian spatial weights from sigma ──────────────────────────────────
fn gaussWeight(dx: f32, dy: f32, sigma: f32) -> f32 {
  let sig2 = sigma * sigma * 2.0 + 0.0001;
  return exp(-(dx * dx + dy * dy) / sig2);
}

// ── Apply spatial 3×3 convolution on a single history layer ──────────────────
// kern holds the weight by |dx|+|dy|: worked out once per pixel, not once per tap.
fn spatialConv3x3(uv: vec2<f32>, pixSz: vec2<f32>, layer: i32, kern: vec3<f32>) -> vec4<f32> {
  var acc   = vec4<f32>(0.0);
  var totalW = 0.0;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      let off = vec2<f32>(f32(dx), f32(dy)) * pixSz;
      // Half-texel clamp: u_sampler repeats, so uv 0 / 1 would blend the opposite edge.
      let p   = clamp(uv + off, 0.5 * pixSz, 1.0 - 0.5 * pixSz);
      let w   = kern[abs(dx) + abs(dy)];
      // The ring stores display values: decode each tap before any averaging.
      let tap = textureSampleLevel(historyTexture, u_sampler, p, layer, 0.0);
      acc    += vec4<f32>(aces_inverse(tap.rgb), tap.a) * w;
      totalW += w;
    }
  }
  return acc / max(totalW, 0.001);
}

// ── Same for the current frame (readTexture) ─────────────────────────────────
// Also keeps the taps' min/max envelope (idea 5).
struct LiveTaps {
  mean: vec4<f32>,
  lo: vec3<f32>,
  hi: vec3<f32>,
}

// ── Idea 8: range-weighted (cross-bilateral) live taps (denoise mode) ──────────
// The spatial half of a spatio-temporal denoiser must not blur across edges. In denoise mode
// (rangeK > 0) each tap's Gaussian weight is also multiplied by a Lorentzian range weight
// 1 / (1 + |tap - centre|^2 * rangeK) (cheaper than exp, same edge-stopping),
// so flat areas still average while the photo's edges survive the 3x3. rangeK = 0 is HEAD's kernel
// (motion blur and sharpen keep it, so their live and ring kernels still match).
fn spatialConv3x3Current(uv: vec2<f32>, pixSz: vec2<f32>, kern: vec3<f32>, rangeK: f32) -> LiveTaps {
  var acc    = vec4<f32>(0.0);
  var totalW = 0.0;
  var lo     = vec3<f32>(1e4);
  var hi     = vec3<f32>(-1e4);
  let centre = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      let off = vec2<f32>(f32(dx), f32(dy)) * pixSz;
      let p   = clamp(uv + off, 0.5 * pixSz, 1.0 - 0.5 * pixSz);
      let tap = textureSampleLevel(readTexture, u_sampler, p, 0.0);
      let dc  = tap.rgb - centre;
      let w   = kern[abs(dx) + abs(dy)] / (1.0 + dot(dc, dc) * rangeK);
      acc    += tap * w;
      totalW += w;
      lo      = min(lo, tap.rgb);
      hi      = max(hi, tap.rgb);
    }
  }
  return LiveTaps(acc / max(totalW, 0.001), lo, hi);
}

// ── Idea 5: overdrive limiter (sharpen mode, §12.2A anti-halo) ───────────────
// Temporal sharpening is what an LCD calls overdrive, and its fault is inverse
// ghosting: boosts that undershoot to black and overshoot into coronas. Inside the
// live 3×3 envelope the boost passes untouched; beyond it, it rolls off smoothly
// (slope 1 at the knee) toward half-way to black below and to white above.
fn overdriveLimit(x: vec3<f32>, lo: vec3<f32>, hi: vec3<f32>) -> vec3<f32> {
  let lo01 = clamp(lo, vec3<f32>(0.0), vec3<f32>(1.0));
  let hi01 = clamp(hi, vec3<f32>(0.0), vec3<f32>(1.0));
  let roomDown = max(lo01 * 0.5, vec3<f32>(1e-4));
  let roomUp   = max((1.0 - hi01) * 0.5, vec3<f32>(1e-4));
  let under = max(lo01 - x, vec3<f32>(0.0));
  let over  = max(x - hi01, vec3<f32>(0.0));
  return clamp(x, lo01, hi01)
       + roomUp * (1.0 - exp(-over / roomUp))
       - roomDown * (1.0 - exp(-under / roomDown));
}

// ── Main ─────────────────────────────────────────────────────────────────────
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv     = (vec2<f32>(global_id.xy) + 0.5) / res;
  let pixSz  = 1.0 / res;
  let bass   = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;

  let spatSigma = 0.3 + u.zoom_params.x * 2.7;          // 0.3–3.0
  let tempDepth = 2u + u32(u.zoom_params.y * 5.0);       // 2–7
  let mode      = u.zoom_params.z;                        // [0,1]
  let strength  = u.zoom_params.w * (1.0 + bass * 0.25); // audio-reactive

  let historyHead = u32(extraBuffer[4]);
  // Floor fix: the ring holds 8, 4 or 1 layers (VRAM probe) and the renderer
  // wraps its head at that count; HEAD assumed 8 and read clamped layers.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let depthUsed = min(tempDepth, histDepth - 1u);
  let isNR      = mode < 0.33;
  let isMB      = mode >= 0.33 && mode < 0.67;

  // ── Current frame spatial ─────────────────────────────────────────────────
  let kern    = vec3<f32>(gaussWeight(0.0, 0.0, spatSigma),
                          gaussWeight(1.0, 0.0, spatSigma),
                          gaussWeight(1.0, 1.0, spatSigma));
  // Idea 8: range scale 0.12 (half weight at |tap - centre| = 0.12) in denoise mode -> 1 / 0.12^2 = 69.4
  let live    = spatialConv3x3Current(uv, pixSz, kern, select(0.0, 69.4, isNR));
  let current = live.mean;
  let lumaW   = vec3<f32>(0.2126, 0.7152, 0.0722);
  let curLuma = dot(current.rgb, lumaW);

  // ── Accumulate spatio-temporal 3D convolution ─────────────────────────────
  var accumColor = vec4<f32>(0.0);
  var accumW     = 0.0;
  // Similarity-weighted luma moments for the noise estimate (idea 2),
  // seeded with the current frame at full weight.
  var statW  = 1.0;
  var statL  = curLuma;
  var statL2 = curLuma * curLuma;
  var peakLin = vec3<f32>(0.0); // Idea 6: lighten stack of the window (linear in motion blur)

  for (var age: u32 = 1u; age <= depthUsed; age = age + 1u) {
    let layer = i32((historyHead + histDepth - age) % histDepth);

    // Temporal weight depends on mode
    var tw = 0.0;
    if (mode < 0.33) {
      // Noise reduction: uniform average → decaying Gaussian
      tw = exp(-f32(age - 1u) * 0.4 * (1.0 + treble * 0.5));
    } else if (mode < 0.67) {
      // Motion blur: exponential accumulation favouring older frames slightly
      tw = pow(0.85, f32(age - 1u));
    } else {
      // Temporal sharpening: uniform weight for temporal mean computation
      tw = 1.0;
    }

    let spatialLayer = spatialConv3x3(uv, pixSz, layer, kern);

    // ── Idea 1: motion-adaptive temporal weights (NR mode) ──────────────────
    // The defining failure of temporal noise reduction is ghosting: anything
    // that moved gets averaged with where it used to be. Weighting each frame
    // by its photometric similarity to the current one — a bilateral in
    // time — lets static detail average while moving objects keep only their
    // own recent frames. Motion-blur mode keeps its ghosts (they ARE that
    // effect) and sharpen mode keeps its full mean (it emphasises motion).
    let delta      = length(spatialLayer.rgb - current.rgb);
    let similarity = exp(-delta * delta / (2.0 * 0.07 * 0.07));
    let adaptive   = select(1.0, similarity, isNR);

    // ── Idea 3: linear-light shutter integration (motion-blur mode) ──────────
    // A shutter integrates PHOTONS, i.e. linear light, so a bright streak keeps
    // its brightness; averaging gamma-encoded values dims every highlight trail.
    // γ≈2 stand-in for sRGB↔linear (x², sqrt); weights, trail length unchanged,
    // NR and sharpen paths keep their display-space maths.
    let layerRGB = max(spatialLayer.rgb, vec3<f32>(0.0));
    let accRGB   = select(spatialLayer.rgb, layerRGB * layerRGB, isMB);
    accumColor += vec4<f32>(accRGB, spatialLayer.a) * tw * adaptive;
    accumW     += tw * adaptive;
    peakLin     = max(peakLin, accRGB * (tw * 0.9)); // 0.9: held light still fades

    let l = dot(spatialLayer.rgb, lumaW);
    statW  += similarity;
    statL  += l * similarity;
    statL2 += l * l * similarity;
  }
  // HEAD divided only when the weight was non-trivial and otherwise mixed
  // toward black; with similarity weights that can happen on real motion,
  // so fall back to the live frame.
  let curRGBpos = max(current.rgb, vec3<f32>(0.0));
  if (accumW > 0.001) { accumColor = accumColor / accumW; }
  else { accumColor = vec4<f32>(select(current.rgb, curRGBpos * curRGBpos, isMB), current.a); }

  // ── Idea 2: variance-driven NR strength ───────────────────────────────────
  // A real video denoiser estimates the noise before removing it. The
  // similarity-weighted temporal variance of luma (motion already excluded
  // by idea 1's weights) is that estimate; NR strength follows it, so the
  // averaging works hardest where there is actually noise to remove.
  let statMean = statL / statW;
  let noiseSigma = sqrt(max(statL2 / statW - statMean * statMean, 0.0));
  let nrGain = mix(0.35, 1.0, smoothstep(0.004, 0.03, noiseSigma));

  // ── Apply mode-specific operation ─────────────────────────────────────────
  var result: vec4<f32>;
  if (mode < 0.33) {
    // Temporal noise reduction: blend current with temporal mean. Rescue: the mean is
    // normalised, so a total weight of 0.04 used to replace the live frame completely and
    // latch moving detail (a blinker stuck black). Below half a frame's worth of agreeing
    // weight the mean is trusted only in proportion.
    let trust = clamp(accumW * 2.0, 0.0, 1.0);
    result = mix(current, accumColor, clamp(strength * nrGain, 0.0, 1.0) * trust);
  } else if (mode < 0.67) {
    // Motion blur: blend current with accumulated trail — in linear light (Idea 3).
    // HEAD's mix() extrapolated past 1 when bass pushed strength·0.8 over 1 (negative live
    // weight); in linear light that could go negative, so the blend is capped. Capped at
    // 0.95, not 1: the ring holds this shader's OUTPUT, so a trail weight of exactly 1 lets no
    // live frame in and an empty ring stays black forever (zero-C start-up deadlock).
    let mbT = clamp(strength * 0.8, 0.0, 0.95);
    var mbLin = mix(curRGBpos * curRGBpos, accumColor.rgb, mbT);
    // ── Idea 6: light painting (motion-blur mode) ───────────────────────────
    // On a long exposure a lamp writes at nearly full brightness wherever it goes, and the
    // streak survives while dim things average away. Star-trail "lighten" stacking: the
    // brightest exposure in the window (the live one included, so the ring records it) is
    // held over the average where it is a highlight. Static areas already equal their own
    // average, so they barely move.
    let holdLin = max(peakLin, curRGBpos * curRGBpos);
    let paint   = smoothstep(0.60, 0.90, sqrt(dot(holdLin, lumaW))); // lamps, not mid-tones
    mbLin = mix(mbLin, max(mbLin, holdLin), paint * clamp(strength, 0.0, 1.0) * 0.65);
    result = vec4<f32>(sqrt(max(mbLin, vec3<f32>(0.0))), mix(current.a, accumColor.a, mbT));
  } else {
    // Temporal sharpening: enhance residual (current - temporalMean)
    let residual = current - accumColor;
    // ── Idea 4: noise-gated temporal coring (sharpen mode) ────────────────────
    // A temporal unsharp mask boosts whatever the temporal mean cancels — and that
    // is exactly sensor noise. Real temporal sharpeners core the residual below the
    // noise floor. The floor is idea 2's noiseSigma (similar-frame luma spread, so a
    // genuine transient, whose similar-frame set is tiny, keeps floor ≈ 0.004). Tuned on the
    // VM harness: halves the noise a sensor adds to the boosted output (−51 %) while a clean
    // moving scene keeps ~88 % of HEAD's transient boost (slow motion looks a little like noise).
    let resRms  = length(residual.rgb) * 0.57735;
    let nFloor  = noiseSigma + 0.004;
    let coring  = smoothstep(nFloor, 2.0 * nFloor + 0.002, resRms);
    result = current + residual * coring * strength * 2.0;
    // Idea 5 (apply)
    result = vec4<f32>(overdriveLimit(result.rgb, live.lo, live.hi), result.a);
    result = clamp(result, vec4<f32>(0.0), vec4<f32>(1.0));
  }

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  var display = vec4<f32>(aces_tonemap(result.rgb), result.a);

  // ── Idea 7: neighbourhood-clamped recursive history (THE READ, denoise mode, §12.9 I) ──
  // Real-time video denoisers (and TAA) keep ONE recursive history frame and clamp it to the live
  // 3x3 colour envelope before blending: noise smaller than the local spread keeps averaging over
  // many frames (an IIR tail beyond the ring's 2-7-frame FIR, whose taps are also 3x3-blurred), while
  // anything that moved falls outside the envelope and is clamped away instead of ghosting. C is last
  // frame's exact display output at this texel (A = display, so the clamp and blend run in display
  // space: the envelope is the live taps through the same ACES curve). Only C.a = this shader's tag is
  // trusted, so a zero C (first frame, resize) or another effect left in C after a slot switch is a
  // no-op. A still photo sits inside its own envelope, so it does not move; gain 0.5*strength < 1.
  var histTag = display.a;
  if (isNR) {
    let prev = textureLoad(dataTextureC, coord, 0);
    if (prev.a > -34.5 && prev.a < -33.99) {
      let hist = clamp(prev.rgb, aces_tonemap(live.lo), aces_tonemap(live.hi));
      display = vec4<f32>(mix(display.rgb, hist, 0.5 * clamp(strength, 0.0, 1.0)), display.a);
    }
    histTag = -34.25;
  }
  textureStore(writeTexture, coord, display);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(display.rgb, histTag));
}
