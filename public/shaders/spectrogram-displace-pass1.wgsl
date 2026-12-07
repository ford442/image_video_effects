// ═════════════════════════════════════════════════════════════════════════════
//  Spectrogram Displace – Pass 1: Spectrogram Field Generation
//  Category: image
//  Features: multi-pass-1, frequency analysis, magnitude field, color mapping, audio-reactive, mouse-driven
//  Upgraded: 2026-10-18, 2026-11-30, 2026-12-06, 2026-12-07
//  Ideas: Hann sidelobes; peak-hold; live FFT bin ink; zoom-FFT lens on press (warped analysis axis, shared with pass 2); harmonic cursor comb at 2f0..6f0; click = broadband impulse column riding the waterfall; group delay on the low bins; plasma band-to-scale (bass / mids / treble, §12.9K); vowel formants on the log axis; adjacent-bin leakage from last frame's neighbour rows
//  A packing: raw (spectroColor.rgb, magnitude)
// ═════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const NUM_BINS: u32 = 128u;
const MAX_HARMONICS: i32 = 8;

fn hash(n: f32) -> f32 {
  return fract(sin(n) * 43758.5453123);
}

fn hash2(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: f32) -> f32 {
  let fl = floor(p);
  let fc = fract(p);
  return mix(hash(fl), hash(fl + 1.0), fc * fc * (3.0 - 2.0 * fc));
}

fn linearToLogFreq(t: f32) -> f32 {
  let minFreq = 20.0;
  let maxFreq = 20000.0;
  return minFreq * pow(maxFreq / minFreq, t);
}

fn getFrequency(y: f32, freqRange: f32) -> f32 {
  let invY = 1.0 - y;
  return linearToLogFreq(invY * freqRange);
}

fn generateAudioSignal(time: f32, frequency: f32) -> f32 {
  var amplitude: f32 = 0.0;
  let baseFreq1 = 110.0;
  let baseFreq2 = 220.0;
  let baseFreq3 = 440.0;
  let mod1 = sin(time * 0.5) * 0.5 + 0.5;
  let mod2 = sin(time * 0.7 + 1.0) * 0.5 + 0.5;
  let mod3 = sin(time * 0.3 + 2.0) * 0.5 + 0.5;
  let beat = sin(time * 8.0) * 0.5 + 0.5;

  for (var h: i32 = 1; h <= MAX_HARMONICS; h = h + 1) {
    let harmonic = f32(h);
    let harmonicDecay = 1.0 / harmonic;
    if (frequency < 300.0) {
      let ratio = frequency / (baseFreq1 * harmonic);
      let proximity = exp(-ratio * ratio * 100.0);
      amplitude = amplitude + proximity * harmonicDecay * mod1 * (0.3 + 0.7 * beat);
    }
    if (frequency > 200.0 && frequency < 2000.0) {
      let ratio = frequency / (baseFreq2 * harmonic);
      let proximity = exp(-ratio * ratio * 200.0);
      amplitude = amplitude + proximity * harmonicDecay * mod2 * 0.6;
    }
    if (frequency > 1000.0) {
      let ratio = frequency / (baseFreq3 * harmonic);
      let proximity = exp(-ratio * ratio * 400.0);
      amplitude = amplitude + proximity * harmonicDecay * mod3 * 0.4;
    }
  }

  // Rescue: the floor used to step through a new hash cell ~100 times a second,
  // and a per-frame hash popped the whole band. Both drift slowly in frequency.
  let noiseFloor = 0.02 * noise(time * 0.6 + frequency * 0.015);
  let burstCell = floor(frequency * 0.008);
  let burst = smoothstep(0.78, 0.96, hash(burstCell + 2.0)) * (0.5 + 0.5 * sin(time * 0.9 + burstCell));
  return clamp(amplitude + noiseFloor + burst * 0.16, 0.0, 1.0);
}

fn calculateFrequencyBin(binIndex: u32, numBins: u32, time: f32) -> f32 {
  let normalizedBin = f32(binIndex) / f32(numBins);
  let frequency = getFrequency(normalizedBin, 1.0);
  var magnitude = generateAudioSignal(time, frequency);
  // Rescue: pow of a negative (frequency - 4000) is undefined. Square it.
  let df = (frequency - 4000.0) / 2000.0;
  let aWeight = 1.0 + 0.5 * exp(-df * df);
  magnitude = magnitude * aWeight;
  let timeMod = sin(time * 2.0 + normalizedBin * 10.0) * 0.1;
  magnitude = magnitude + timeMod * magnitude;
  return clamp(magnitude, 0.0, 1.0);
}

// ── Idea 4: zoom-FFT lens (shared with pass 2 — keep the two copies identical) ──
// Monotonic Gaussian fisheye of the analysis axis around the cursor row: slope 1 − z at the
// centre (z = 0.75 → 4× magnification), ≤ 1 + 0.45z at the shoulders, identity when z = 0.
fn analysisY(y: f32, cursorY: f32, z: f32) -> f32 {
  let d = y - cursorY;
  let k = d / 0.12;
  return y - z * d * exp(-k * k);
}

fn heatmapColor(t: f32) -> vec3<f32> {
  if (t < 0.16) { return mix(vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 0.5), t / 0.16); }
  else if (t < 0.33) { return mix(vec3<f32>(0.0, 0.0, 0.5), vec3<f32>(0.0, 1.0, 0.0), (t - 0.16) / 0.17); }
  else if (t < 0.5) { return mix(vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 0.0), (t - 0.33) / 0.17); }
  else if (t < 0.66) { return mix(vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), (t - 0.5) / 0.16); }
  else if (t < 0.83) { return mix(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 1.0), (t - 0.66) / 0.17); }
  else { return vec3<f32>(1.0, 1.0, 1.0); }
}

fn neonColor(t: f32) -> vec3<f32> {
  if (t < 0.5) { return mix(vec3<f32>(0.0, 1.0, 1.0), vec3<f32>(1.0, 0.0, 1.0), t * 2.0); }
  else { return mix(vec3<f32>(1.0, 0.0, 1.0), vec3<f32>(0.6, 0.0, 1.0), (t - 0.5) * 2.0); }
}

fn oceanColor(t: f32) -> vec3<f32> {
  if (t < 0.33) { return mix(vec3<f32>(0.0, 0.1, 0.3), vec3<f32>(0.0, 0.4, 0.6), t / 0.33); }
  else if (t < 0.66) { return mix(vec3<f32>(0.0, 0.4, 0.6), vec3<f32>(0.0, 0.8, 0.8), (t - 0.33) / 0.33); }
  else { return mix(vec3<f32>(0.0, 0.8, 0.8), vec3<f32>(0.2, 1.0, 0.8), (t - 0.66) / 0.34); }
}

fn fireColor(t: f32) -> vec3<f32> {
  if (t < 0.16) { return mix(vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.5, 0.0, 0.0), t / 0.16); }
  else if (t < 0.33) { return mix(vec3<f32>(0.5, 0.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), (t - 0.16) / 0.17); }
  else if (t < 0.5) { return mix(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(1.0, 0.5, 0.0), (t - 0.33) / 0.17); }
  else if (t < 0.66) { return mix(vec3<f32>(1.0, 0.5, 0.0), vec3<f32>(1.0, 1.0, 0.0), (t - 0.5) / 0.16); }
  else if (t < 0.83) { return mix(vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 1.0), (t - 0.66) / 0.17); }
  else { return vec3<f32>(1.0, 1.0, 1.0); }
}

fn getColor(magnitude: f32, scheme: f32) -> vec3<f32> {
  let t = clamp(magnitude, 0.0, 1.0);
  let schemeIndex = u32(scheme * 3.0) % 4u;
  switch(schemeIndex) {
    case 0u: { return heatmapColor(t); }
    case 1u: { return neonColor(t); }
    case 2u: { return oceanColor(t); }
    case 3u: { return fireColor(t); }
    default: { return heatmapColor(t); }
  }
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let coord = vec2<u32>(gid.xy);
  let dim = textureDimensions(readTexture);
  if (coord.x >= dim.x || coord.y >= dim.y) { return; }

  let uv = vec2<f32>(f32(coord.x), f32(coord.y)) / vec2<f32>(f32(dim.x), f32(dim.y));
  let time = u.config.x;
  let freqRange = u.zoom_params.x;
  let timeWindow = u.zoom_params.y;
  let magnification = u.zoom_params.z;
  let colorScheme = u.zoom_params.w;

  let effectiveFreqRange = select(freqRange, 1.0, freqRange < 0.01);
  let effectiveTimeWindow = select(timeWindow, 0.5, timeWindow < 0.01);
  let effectiveMag = select(magnification, 1.0, magnification < 0.01);

  let mousePos = vec2<f32>(u.zoom_config.y, u.zoom_config.z);
  let held = step(0.5, u.zoom_config.w);
  // Idea 4: every frequency lookup below reads the warped analysis row yA, not uv.y.
  let yA = analysisY(uv.y, clamp(mousePos.y, 0.0, 1.0), 0.75 * held);

  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  // 0 at the low row of the selected range, 1 at the top of that range.
  let logPos = clamp((1.0 - yA) * effectiveFreqRange, 0.0, 1.0);
  // Rescue: Time Window multiplied absolute time. Default 0.5 keeps 0.5 uv/s.
  // The slider still offsets phase and still sets the peak-hold below.
  let scrollOffset = time * 0.5 + (effectiveTimeWindow - 0.5) * 0.4;
  // ── Idea 7: group delay. Low bins lag the waterfall; high bins lag less.
  // The click column below stays on screen x — an impulse has no group delay.
  let lag = (1.0 - logPos) * 0.08;
  let scrolledX = fract(uv.x + scrollOffset - lag);
  let frequency = getFrequency(yA, effectiveFreqRange);
  let timeSample = time + scrolledX * 2.0;
  var magnitude = generateAudioSignal(timeSample, frequency);
  let binIndex = u32(yA * f32(NUM_BINS)) % NUM_BINS;
  let binMagnitude = calculateFrequencyBin(binIndex, NUM_BINS, timeSample);
  magnitude = mix(magnitude, binMagnitude, 0.7);
  magnitude = pow(max(magnitude, 0.0), 0.5) * effectiveMag;

  // ── Idea 1: Hann sidelobes ──
  // The first sidelobe of a Hann window sits about one bin off the peak, near −13 dB.
  let binF = (1.0 - yA) * effectiveFreqRange * f32(NUM_BINS);
  let shoulderArg = (fract(binF) - 0.5) * 4.2;
  let shoulder = exp(-shoulderArg * shoulderArg);
  magnitude = magnitude * (1.0 + shoulder * 0.22);

  // ── Idea 3: live bin ink ──
  // Same log row the synth paints. Bin 0 is the low end, matching getFrequency's inverted y.
  let fftBin = u32(clamp((1.0 - yA) * effectiveFreqRange * 127.0, 0.0, 127.0));
  let fft = extraBuffer[5u + fftBin];
  magnitude = magnitude + fft * (0.35 + effectiveMag * 0.35);

  if (mousePos.y > 0.0 && mousePos.y < 1.0) {
    let mouseFreq = getFrequency(mousePos.y, effectiveFreqRange);
    let freqDist = abs(frequency - mouseFreq) / mouseFreq;
    if (freqDist < 0.3) {
      let highlight = 1.0 + (0.3 - freqDist) / 0.3 * 1.5;
      magnitude = magnitude * highlight;
    }

    // ── Idea 5: harmonic cursor comb ──
    // The cursor row is a fundamental f0; thin marker lines sit on 2f0..6f0 (1/k weighted,
    // 0.02-octave wide). The synth is a harmonic stack, so the markers land on real partials.
    // Press-only, so the released default stays HEAD.
    let ratio = frequency / mouseFreq;
    let kH = round(ratio);
    if (held > 0.5 && kH >= 2.0 && kH <= 6.0) {
      let oct = log2(ratio / kH) / 0.02;
      let comb = exp(-oct * oct) * (2.0 / kH);
      magnitude = magnitude * (1.0 + comb);
    }
  }

  for (var i: i32 = 0; i < 50; i = i + 1) {
    let ripple = u.ripples[i];
    if (ripple.z > 0.0) {
      let rippleAge = time - ripple.z;
      if (rippleAge > 0.0 && rippleAge < 3.0) {
        let distToRipple = distance(uv, ripple.xy);
        if (distToRipple < 0.15) {
          let rippleInfluence = (1.0 - rippleAge / 3.0) * (1.0 - distToRipple / 0.15);
          magnitude = magnitude * (1.0 + rippleInfluence * 2.0);
        }
        // ── Idea 6: a click is an impulse → a broadband column ──
        // It rides the waterfall: content at fixed scrolledX moves left at effectiveTimeWindow
        // per second, so the column sits at x0 − age·speed (wrapped). Strongest near the click
        // row, never below 35 % across the band; peak-hold leaves its decay tail behind it.
        let colX = ripple.x - rippleAge * effectiveTimeWindow;
        let dxCol = (fract(uv.x - colX + 0.5) - 0.5) / 0.006;
        let rowFall = mix(1.0, 0.35, smoothstep(0.0, 0.5, abs(uv.y - ripple.y)));
        magnitude = magnitude + exp(-dxCol * dxCol) * (1.0 - rippleAge / 3.0) * rowFall * 0.8;
      }
    }
  }

  // ── Idea 8: plasma band-to-scale (§12.9K). Bass lifts the low rows, mids the
  // middle, treble the high rows. Added, so a silent bus matches the synth.
  // Peak-hold (below) keeps the hit after the band falls.
  let bassW = exp(-logPos * logPos * 12.0);
  let midD = (logPos - 0.45) / 0.2;
  let midW = exp(-midD * midD);
  let trebD = (logPos - 0.86) / 0.16;
  let trebW = exp(-trebD * trebD);
  magnitude = magnitude + audio.x * bassW * 0.62 + audio.y * midW * 0.42 + audio.z * trebW * 0.5;

  // ── Idea 9: vowel formants. Three broad resonances on the log axis, added
  // onto the synth. They breathe slowly so the ridges do not strobe.
  let f1d = (logPos - 0.18) / 0.045;
  let f2d = (logPos - 0.46) / 0.035;
  let f3d = (logPos - 0.72) / 0.028;
  let formantBreath = 0.55 + 0.45 * sin(time * 0.35 + logPos * 2.0);
  magnitude = magnitude + (exp(-f1d * f1d) * 0.16 + exp(-f2d * f2d) * 0.11 + exp(-f3d * f3d) * 0.08) * formantBreath;

  // ── Idea 10: adjacent-bin leakage. Last frame's neighbour rows lend only
  // the excess over this bin, so the skirt cannot climb through peak-hold.
  let fieldMax = vec2<i32>(i32(dim.x) - 1, i32(dim.y) - 1);
  let here = vec2<i32>(i32(coord.x), i32(coord.y));
  let upA = textureLoad(dataTextureC, clamp(here + vec2<i32>(0, -1), vec2<i32>(0), fieldMax), 0).a;
  let dnA = textureLoad(dataTextureC, clamp(here + vec2<i32>(0, 1), vec2<i32>(0), fieldMax), 0).a;
  magnitude = magnitude + max(max(upA, dnA) - magnitude, 0.0) * 0.35;

  // ── Idea 2: peak-hold ──
  // Time Window is the release. Pass 2 does not write A, so C.a stays last frame's magnitude.
  let prevMag = textureLoad(dataTextureC, vec2<i32>(i32(coord.x), i32(coord.y)), 0).a;
  let hold = mix(0.72, 0.975, clamp(timeWindow, 0.0, 1.0));
  magnitude = max(magnitude, prevMag * hold);
  magnitude = clamp(magnitude, 0.0, 1.0);
  let spectroColor = getColor(magnitude, colorScheme);

  let src = textureLoad(readTexture, vec2<i32>(i32(coord.x), i32(coord.y)), 0);
  let freqFactor = 1.0 - uv.y;
  let displacementX = magnitude * (src.r - src.b) * 50.0 * effectiveMag;
  let displacementY = magnitude * (src.g - 0.5) * 30.0 * effectiveMag * freqFactor;
  let waveDisp = sin(uv.y * 20.0 + time * 3.0) * magnitude * 10.0;

  let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  textureStore(writeTexture, vec2<i32>(i32(coord.x), i32(coord.y)), inputColor);
  textureStore(dataTextureA, vec2<i32>(i32(coord.x), i32(coord.y)),
    vec4<f32>(spectroColor, magnitude));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, vec2<i32>(i32(coord.x), i32(coord.y)), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
