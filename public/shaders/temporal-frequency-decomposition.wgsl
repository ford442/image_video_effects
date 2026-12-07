// ═══════════════════════════════════════════════════════════════════
//  Temporal Frequency Decomposition
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, temporal, history-ring, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-08-02 (Algorithmist — swarm b26), 2026-09-21, 2026-11-22, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: Hann-windowed DFT; DFT phase -> glow hue; DC-detrended DFT; Parseval spectral-purity gate;
//         per-channel spectrum tint; second-harmonic coefficient; zero-crossing tick; analyser peak-hold (tone level
//         held in A.a, falling ×0.92/frame); isochrone contours (lines of equal DFT phase)
//  A packing: A.rgb = writeTexture rgb (display). A.a = −(held tone level) − 1e-4 (≤ 0; C.a < 0 marks this shader's own
//             history). writeTexture alpha keeps HEAD's coverage recipe clamp(E·2.5 + BaseBlend·0.3 + bass·0.2), E now
//             including the held level. The ring holds this shader's OUTPUTS (writeTexture), so the analysis sees its own glow.
//  Rescue (2026-11-22): static pixels leaked into the response (DC is inside the Hann mainlobe at the default frequency, so a still
//    bright background glowed and the lens lit it into a blob) — fixed by Idea 3; per-region FFT voices read plasmaBuffer[1..8], which the
//    engine never writes — now read from the real FFT bins extraBuffer[5..132]; the lens's pow(e, 1 − 0.25·lens) made a self-sustaining
//    glow ghost through the output-ring feedback — now a dead-zone sharpen; glow tone-mapped (ACES on the emitted term only).
//  Rescue (2026-11-29): loud audio at high Glow still self-lit the frame after the scene froze — glow drive now has a ceiling
//    (3.0, falling to 1.8 near Nyquist).
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a hardcoded 8
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//  Created: 2026-05-23
//  By: Copilot
//
//  Discrete temporal Fourier analysis across the 8-frame history ring.
//  Each pixel accumulates a weighted sum where weights follow
//  sin/cos at the target temporal frequency. Static pixels cancel to
//  zero; pixels flickering or oscillating near the target frequency
//  produce large magnitude responses and glow brightly.
//  The result is overlaid on the current frame.
//
//  Interaction (the 'mouse-driven' tag is now honestly wired):
//    - Analysis lens: the cursor is the target of a critically-damped
//      spring whose state lives in extraBuffer[133..137]; the engine zeroes
//      that range every frame, so in practice the lens tracks the cursor
//      1:1. Inside the lens the frequency response is boosted ×1.8 and
//      dead-zone sharpened and the glow widened — a Fourier microscope
//      that follows the pointer.
//    - Click tuning-fork pings: each click injects a decaying
//      oscillation at the target frequency into the DFT accumulators,
//      so clicks light up even in perfectly static scenes.
//    - Per-region FFT voices: 8 vertical bands each ride their own
//      slice of the engine FFT (extraBuffer[5..132]), so the glow
//      shimmers spatially with audio.
//
//  zoom_params layout:
//    x = target frequency (0→0.05 cycles/frame, 1→0.5, default 0.25→~0.18)
//    y = glow brightness  (0→dim, 1→blazing, default 0.6)
//    z = glow color hue   (0→red/orange, 0.5→cyan, 1→red again, default 0.17→yellow)
//    w = base blend       (0→glow only, 1→base+glow, default 0.8)
//
//  extraBuffer layout (engine contract — do NOT reinterpret):
//    [0..4]    reserved by engine — [4] = historyHead (READ-ONLY here)
//    [5..132]  engine FFT bins (NOT shader state)
//    [133..255] persistent shader state ONLY:
//      [133]=lensPosX  [134]=lensPosY  [135]=lensVelX  [136]=lensVelY
//      [137]=springInitialized
//  NOTE: audio = plasmaBuffer[0].xyz (bass/mid/treble); per-band voices
//  read the FFT bins extraBuffer[5..132] (read-only). plasmaBuffer[1..8]
//  is never written by the engine.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=freq, y=glowBright, z=glowHue, w=baseBlend
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

const TAU: f32 = 6.28318530718;
const MAX_FRAMES: u32 = 8u;  // current + up to 7 history layers
const SPRING_DT: f32 = 0.0166667;  // fixed 60 Hz integration step
const LENS_RADIUS: f32 = 0.35;     // aspect-corrected lens radius
const PING_RADIUS: f32 = 0.2;      // aspect-corrected click ping radius
const LUMA = vec3<f32>(0.2126, 0.7152, 0.0722);
const SPECTRUM_TINT: f32 = 0.85;   // how strongly a clean tone takes on its oscillating channels
const DRIVE_MAX: f32 = 3.0;        // ceiling on glow brightness x audio voice (output-ring loop gain)
const DRIVE_MAX_NYQUIST: f32 = 1.8;

// ACES filmic fit — applied to the EMITTED glow only (never the photo path); input is clamped ≥ 0 by the caller.
fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(0.001)), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Simple hue→RGB conversion
fn hue2rgb(h: f32) -> vec3<f32> {
  let h6 = fract(h) * 6.0;
  let r  = clamp(abs(h6 - 3.0) - 1.0, 0.0, 1.0);
  let g  = clamp(2.0 - abs(h6 - 2.0), 0.0, 1.0);
  let b  = clamp(2.0 - abs(h6 - 4.0), 0.0, 1.0);
  return vec3<f32>(r, g, b);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res   = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv     = (vec2<f32>(global_id.xy) + 0.5) / res;
  let aspect = res.x / res.y;
  let time   = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // Parameters; bass boosts glow brightness, mids rotate hue for spectral color
  let freq       = 0.05 + u.zoom_params.x * 0.45;
  let glowBright = u.zoom_params.y * 2.0 * (1.0 + bass * 0.6);
  let glowHue    = fract(u.zoom_params.z + mids * 0.15);
  let baseBlend  = u.zoom_params.w;

  // ── Sprung analysis lens ─────────────────────────────────────────
  // Critically-damped spring chasing the raw mouse; persistent state
  // lives in extraBuffer[133..136] ONLY ([0..4] reserved, [5..132] FFT).
  let mouseRaw = u.zoom_config.yz;             // normalised 0..1
  var lensPos  = vec2<f32>(extraBuffer[133], extraBuffer[134]);
  var lensVel  = vec2<f32>(extraBuffer[135], extraBuffer[136]);
  let springInitialized = extraBuffer[137] > 0.5;
  if (!springInitialized) {                    // cold start: snap to cursor
    lensPos = mouseRaw;
    lensVel = vec2<f32>(0.0, 0.0);
  }
  let omega = 9.0;                             // spring natural frequency
  let stiff = omega * omega;                   // k
  let damp  = 2.0 * omega;                     // critical damping c = 2·√k
  lensVel += ((mouseRaw - lensPos) * stiff - lensVel * damp) * SPRING_DT;
  lensPos += lensVel * SPRING_DT;
  // One invocation persists the shared state; every invocation computes the
  // same local step so this frame's lens remains spatially coherent.
  if (global_id.x == 0u && global_id.y == 0u) {
    extraBuffer[133] = lensPos.x;
    extraBuffer[134] = lensPos.y;
    extraBuffer[135] = lensVel.x;
    extraBuffer[136] = lensVel.y;
    extraBuffer[137] = 1.0;
  }

  // Aspect-corrected lens mask (~0.35 radius, soft edge)
  let lensVec  = (uv - lensPos) * vec2<f32>(aspect, 1.0);
  let lensMask = 1.0 - smoothstep(0.0, LENS_RADIUS, length(lensVec));

  let historyHead = u32(extraBuffer[4]);
  let current = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  // Floor fix: the ring holds 8, 4 or 1 layers (VRAM probe) and the
  // renderer wraps its head at that count. HEAD assumed 8, so on a 4-layer
  // device half the DFT samples came from the wrong frames.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let frames    = min(histDepth, MAX_FRAMES);
  let fN        = f32(frames);

  // ── Idea 1: Hann-windowed DFT ─────────────────────────────────────
  // An unwindowed 8-sample DFT leaks badly: its sidelobes are only ~13 dB
  // down, so a pixel changing at almost ANY rate — or just sitting bright
  // and still — lights up at the selected frequency, and the selector
  // barely selects. A Hann window pushes the sidelobes to ~31 dB. It is
  // normalised by the window's own sum so a pure tone keeps HEAD's scale.
  // Real part (cosine weights) and imaginary part (sine weights).
  // Idea 3 (DC-detrended) rides the SAME taps: meanAcc = Σw·x, cosAcc = Σw·cos, sinAcc = Σw·sin.
  let w0 = 0.5 - 0.5 * cos(TAU * 0.5 / fN);
  var realAcc = current.rgb * w0;   // cos(0) = 1
  var imagAcc = vec3<f32>(0.0);     // sin(0) = 0
  var realH = current.rgb * w0;     // octave bin, same window, cos(0) = 1
  var imagH = vec3<f32>(0.0);
  var sumW = w0;
  var meanAcc = current.rgb * w0;
  var cosAcc  = w0;
  var sinAcc  = 0.0;
  var cosH = w0;
  var sinH = 0.0;
  let curL    = dot(current.rgb, LUMA);
  var powAcc  = w0 * curL * curL;   // Σw·L² for the windowed variance (Idea 4)

  for (var age: u32 = 1u; age < frames; age = age + 1u) {
    let layer = (historyHead + histDepth - age) % histDepth;
    let hist  = textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
    let t     = f32(age);
    let w     = 0.5 - 0.5 * cos(TAU * (t + 0.5) / fN);
    let cw    = w * cos(TAU * freq * t);
    let sw    = w * sin(TAU * freq * t);
    realAcc += hist.rgb * cw;
    imagAcc += hist.rgb * sw;
    let cwH = w * cos(TAU * freq * 2.0 * t);
    let swH = w * sin(TAU * freq * 2.0 * t);
    realH += hist.rgb * cwH;
    imagH += hist.rgb * swH;
    cosH += cwH;
    sinH += swH;
    meanAcc += hist.rgb * w;
    let histL = dot(hist.rgb, LUMA);
    powAcc  += w * histL * histL;
    cosAcc  += cw;
    sinAcc  += sw;
    sumW += w;
  }

  // ── Idea 3: DC-detrended DFT ──────────────────────────────────────
  // With only 8 samples the DC lobe of a Hann window is ±2 bins wide: a bright
  // STILL pixel leaked 29 % of itself into the response at the default 0.16
  // cycles/frame (90 % at the lowest setting), so a static background glowed
  // and the lens lit it into a blob. On a 1-layer ring the 'DFT' was the picture.
  // A real spectral estimate removes the window-weighted mean first:
  //   X' = Σw·x·e^{-iωt} − μ·Σw·e^{-iωt},  μ = Σw·x / Σw.
  // Static pixels now give exactly 0 at every frequency.
  let meanC = meanAcc / max(sumW, 1e-4);
  realAcc = realAcc - meanC * cosAcc;
  imagAcc = imagAcc - meanC * sinAcc;
  // ── Idea (2026-11-30): second harmonic. Same taps, same detrend, at 2× the tuned frequency.
  realH = realH - meanC * cosH;
  imagH = imagH - meanC * sinH;

  // ── Idea 4: Parseval spectral-purity gate ─────────────────────────
  // One bin says how much energy sits at f, not how much of this pixel's change IS f.
  // The windowed variance is the total AC power, so 2|X|²/variance is ~1 for a clean
  // tone at the target and falls toward ~0.3 for broadband change (a passing edge, noise).
  let invW    = 1.0 / max(sumW, 1e-4);
  let toneRe  = dot(realAcc, LUMA) * invW;
  let toneIm  = dot(imagAcc, LUMA) * invW;
  let meanLum = dot(meanC, LUMA);
  let acPower = max(powAcc * invW - meanLum * meanLum, 0.0);
  let purity  = clamp(2.0 * (toneRe * toneRe + toneIm * toneIm) / max(acPower, 1e-5), 0.0, 1.0);
  let tone    = smoothstep(0.35, 0.85, purity);
  var glowTone = tone;

  // Pings were tuned against a /8 normalisation; keep their brightness.
  let pingScale = sumW / fN;

  // ── Click tuning-fork pings ──────────────────────────────────────
  // Each live ripple injects a decaying oscillation at the target
  // frequency into the DFT accumulators, lighting the click point up
  // at `freq` even when the underlying scene is perfectly static.
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple    = u.ripples[i];
    let rippleAge = time - ripple.z;
    if (rippleAge < 0.0 || rippleAge > 4.0) { continue; }
    let pingVec   = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
    let pingMask  = 1.0 - smoothstep(0.0, PING_RADIUS, length(pingVec));
    let decay     = exp(-rippleAge * 1.5);
    let ageFrames = rippleAge * 60.0;          // seconds → frames
    glowTone = max(glowTone, smoothstep(0.0, 0.05, pingMask * decay));   // a tuning fork is a pure tone
    realAcc += vec3<f32>(cos(TAU * freq * ageFrames)) * pingMask * decay * pingScale;
    imagAcc += vec3<f32>(sin(TAU * freq * ageFrames)) * pingMask * decay * pingScale;
  }

  // Frequency magnitude (normalised by sample count)
  let magnitude = sqrt(realAcc * realAcc + imagAcc * imagAcc) / max(sumW, 1e-4);

  // Scalar energy level for glow brightness
  let energy = (magnitude.r + magnitude.g + magnitude.b) / 3.0;

  // ── Idea 8 (2026-12-07): analyser peak-hold (THE C READ) ──────────
  // A spectrum analyser holds a tone's level after it stops and lets it fall slowly. Only a TONE is
  // held (energy × a strict purity gate, set at the store): broadband change — a scene cut,
  // a slot switch, the ring filling up — is not held, so the HEAD flash on those stays 8 frames long.
  // The held level lives in A.a as a negative number; C.a < 0 is therefore "our own history", and a
  // zero C (a = 0) or any other effect's picture (a ≥ 0) holds nothing. It falls ×0.92 per frame
  // (gain < 1, bounded). Only the LEVEL is held — hue and tint come from this frame — so nothing of
  // the photo in C is ghosted; the held glow re-enters the ring as a monotone fall, which the
  // DC-detrended, purity-gated DFT rejects as a tone (no loop).
  let prevC = textureLoad(dataTextureC, coord, 0);
  let heldE = select(0.0, clamp(-prevC.a - 1e-4, 0.0, 1.0) * 0.92, prevC.a < 0.0);
  let energyHeld = max(energy, heldE);


  // ── Lens focus: sharpen response, widen glow inside the lens ─────
  var energyFocused = energyHeld * (1.0 + lensMask * 0.8);
  // Rescue (2026-11-22): HEAD used pow(e, 1 − 0.25·lens). The ring holds this shader's own
  // OUTPUT, and x^0.75 has unbounded small-signal gain, so a disc that crossed the lens left a
  // self-sustaining glow ghost (a limit cycle) long after it had left the 8-frame window.
  // The lens now sharpens with a dead-zone (weak responses halved, strong ones kept), which
  // can never exceed the ×1.8 lens gain above, so the loop gain stays below 1.
  energyFocused = clamp(energyFocused, 0.0, 4.0);
  energyFocused = energyFocused * mix(1.0, smoothstep(0.04, 0.35, energyFocused), 0.5 * lensMask);

  // ── Per-region FFT voices: 8 vertical bands ride their own bins ──
  let band       = min(u32(uv.x * 8.0), 7u);
  // Rescue: plasmaBuffer[1..8] is never written by the engine (voice was always 0).
  // Each band now rides 4 taps of its own 16-bin slice of the real FFT (extraBuffer[5..132]).
  let binBase    = 5u + band * 16u;
  let voiceBins  = 0.25 * (clamp(extraBuffer[binBase], 0.0, 1.0) + clamp(extraBuffer[binBase + 5u], 0.0, 1.0)
                         + clamp(extraBuffer[binBase + 10u], 0.0, 1.0) + clamp(extraBuffer[binBase + 15u], 0.0, 1.0));
  let voice      = voiceBins * 0.4;
  let voiceBoost = 1.0 + bass * 0.6 + voice;   // band voice + global bass

  // Idea 4 (apply): broadband change glows paler and dimmer. Gain never exceeds 1,
  // so the output-ring loop is no hotter than before.
  energyFocused = energyFocused * mix(0.4, 1.0, glowTone);

  // ── Idea 2: DFT phase -> glow hue ─────────────────────────────────
  // HEAD computed the phase and threw it away. Rotating the glow hue by it
  // (up to a quarter turn either side of the user's hue) makes regions that
  // oscillate in sync share a colour, and a travelling wave shows up as a
  // hue sweep across the frame. Where the magnitude is tiny the phase is
  // noise, so the rotation fades out with energy.
  let phase   = atan2(dot(imagAcc, LUMA), dot(realAcc, LUMA)) / TAU;   // -0.5..0.5
  let phaseHue = fract(glowHue + phase * 0.5 * smoothstep(0.01, 0.06, energy));

  // ── Idea 5: per-channel spectrum tint ─────────────────────────────
  // |X| is computed for R, G and B and HEAD only averaged it. A clean tone now also takes
  // the colour that is actually oscillating: channels carrying less of the rhythm are
  // dimmed. Every factor is <= 1, so nothing new is fed into the output ring.
  let chanPeak = max(magnitude.r, max(magnitude.g, magnitude.b));
  let chanShare = magnitude / max(chanPeak, 1e-4);          // 1 on the strongest channel
  let spectrumTint = mix(vec3<f32>(1.0), chanShare, SPECTRUM_TINT * glowTone);

  // Rescue: the glow is stored in the ring and analysed again. Loud audio at high Glow
  // pushed the drive past 6 and the frame kept lighting itself after the scene froze.
  // The ceiling drops toward Nyquist, where a short ring loops most easily.
  let driveMax = mix(DRIVE_MAX, DRIVE_MAX_NYQUIST, smoothstep(0.3, 0.46, freq));
  let drive = min(glowBright * voiceBoost, driveMax);

  // Emitted-light tone map (P-ACES b): only the glow is compressed, the photo path is untouched.
  let harmL = length(vec2<f32>(dot(realH, LUMA), dot(imagH, LUMA))) * invW;
  let harmShare = harmL / max(harmL + energy, 1e-4);
  let harmLive = harmShare * (1.0 - smoothstep(0.20, 0.46, freq));
  let glowHueRgb = mix(vec3<f32>(0.55), hue2rgb(phaseHue), mix(0.25, 1.0, glowTone));   // Idea 4: saturation = purity
  let glowOctave = mix(glowHueRgb, glowHueRgb * vec3<f32>(0.62, 0.84, 1.0), harmLive * glowTone);
  // ── Idea (2026-11-30): zero-crossing tick. Phase ±1/4 is the axis crossing of the tone.
  let tick = exp(-abs(abs(phase) - 0.25) * 40.0) * smoothstep(0.03, 0.09, energy) * glowTone;
  let glowTicked = mix(glowOctave, vec3<f32>(dot(glowOctave, LUMA)), tick * 0.85);
  // ── Idea 9 (2026-12-07): isochrone contours ──────────────────────
  // Optical mapping of cardiac waves draws isochrones — lines of equal oscillation phase. Thin dark
  // lines where the DFT phase crosses a multiple of 1/8 cycle (the ±1/4 crossings are the white tick
  // above, so they are skipped): a travelling wave shows its wavefronts marching across the glow.
  // Only on clean tones with energy, where the phase is meaningful; a darken-mix, so no loop gain.
  let ph8 = phase * 8.0;
  let isoD = abs(ph8 - round(ph8));
  let isoOdd = abs(round(ph8)) % 2.0;          // 0 at multiples of 1/4 (tick), 1 at odd eighths
  let iso = (1.0 - smoothstep(0.06, 0.16, isoD)) * smoothstep(0.03, 0.09, energy) * glowTone * max(isoOdd, 0.0);
  let glowMarked = glowTicked * (1.0 - 0.6 * iso);
  let tickAdd = vec3<f32>(0.85, 0.92, 1.0) * tick * 0.12 * min(drive, 1.4);
  let glowColor = aces(max(glowMarked * spectrumTint * energyFocused * drive + tickAdd, vec3<f32>(0.0)));

  // Composite: base + glow
  let base   = current.rgb * baseBlend;
  let output = base + glowColor;
  let alpha = clamp(energyHeld * 2.5 + baseBlend * 0.3 + bass * 0.2, 0.0, 1.0);
  let finalOut = vec4<f32>(output, alpha);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, finalOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  // Idea 8 (store): the held tone level for next frame — this frame's clean-tone energy or the falling hold.
  // Strict purity: a real tone scores ~1; a step through the window (scene cut, slot switch, ring
  // filling) scores mid-range and passes glowTone, so it would extend HEAD's 8-frame flash — not held.
  let holdLevel = max(energy * smoothstep(0.7, 0.95, purity), heldE);
  textureStore(dataTextureA, coord, vec4<f32>(output, -holdLevel - 1e-4));
}
