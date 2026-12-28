// ═══════════════════════════════════════════════════════════════════
//  FitzHugh-Nagumo Excitable Media
//  Category: generative
//  Features: upgraded-rgba, aces-tone-map, depth-aware, audio-reactive, mouse-driven, temporal, hue-preserve-clamp, ign-dither
//  Complexity: High
//  Scientific: Dual-mode excitable media with FitzHugh-Nagumo action waves and Gray-Scott fallback kinetics
//  Upgraded: 2026-09-27, 2026-10-26, 2026-12-20, 2026-12-27
//  Ideas: refractory trough; gradient-stretched feed; refractory stimulus gate; curvature slowing
//  Ideas (2026-12-20): ripple-ring seeding; mids-driven feed/kill drift; front-tangent anisotropic diffusion
//  Ideas (2026-12-27): hyperpolarised wake behind the trough (bass); held wave break (half the stimulus disc refractory while held)
//
//  IDEA CARD (2026-12-20, written before the WGSL edit)
//  SHADER: gen-reaction-diffusion
//  IDENTITY: dual Gray-Scott / FitzHugh-Nagumo excitable medium with warm
//    action fronts, dark refractory trough and bass-paced pulses.
//  KEEP VERBATIM: 9-tap Laplacian, both kinetics, slider roles x/y/z/w,
//    reseed-on-black init, refractory gate, curvature slowing, A packing.
//  ADD:
//    1. Ripple-ring seeding — each click ripple (u.ripples[]) launches an
//       expanding annulus of stimulus that excites the medium as it travels,
//       so a click births a ring wave instead of only a held-mouse blob.
//    2. Mids-driven feed/kill drift — plasmaBuffer mids walk the Gray-Scott
//       (feed, kill) point along the spot↔stripe ridge and lower the FHN
//       threshold, so music morphs pattern regime, not just pulse brightness.
//    3. Front-tangent anisotropic diffusion — the Laplacian gains a
//       directional term from the local gradient (diffuse along fronts,
//       less across), driven by treble, so fronts smear into fibrous
//       stripes on bright passages.
//  All three are zero when silent and no clicks have occurred: saved looks
//  are unchanged. No free slider exists (x/y/z/w all owned), so no param added.
//  FORBID: IQ palettes, extraBuffer springs, replacing the solver.
//  A PACKING: raw sim state (u/v or a/b, waveFront, fitzMode) — unchanged.
//  A packing: raw sim fields in A (and B slot-chain). ACES on writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

fn clampCoord(p: vec2<i32>, size: vec2<i32>) -> vec2<i32> {
  return clamp(p, vec2<i32>(0, 0), size - vec2<i32>(1, 1));
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn loadState(coord: vec2<i32>, size: vec2<i32>) -> vec2<f32> {
  return textureLoad(dataTextureC, clampCoord(coord, size), 0).rg;
}

fn laplacian(coord: vec2<i32>, size: vec2<i32>) -> vec2<f32> {
  let c = loadState(coord, size);
  let n = loadState(coord + vec2<i32>(0, -1), size);
  let s = loadState(coord + vec2<i32>(0, 1), size);
  let e = loadState(coord + vec2<i32>(1, 0), size);
  let w = loadState(coord + vec2<i32>(-1, 0), size);
  let ne = loadState(coord + vec2<i32>(1, -1), size);
  let nw = loadState(coord + vec2<i32>(-1, -1), size);
  let se = loadState(coord + vec2<i32>(1, 1), size);
  let sw = loadState(coord + vec2<i32>(-1, 1), size);
  return (n + s + e + w) * 0.2 + (ne + nw + se + sw) * 0.05 - c;
}

fn saturate(x: f32) -> f32 {
  return clamp(x, 0.0, 1.0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hue-preserve-clamp (from AGENTS.md) ═══
fn huePreserveClamp(c: vec3<f32>, maxLum: f32) -> vec3<f32> {
  let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return c * min(1.0, maxLum / max(l, 1e-4));
}

// ═══ CHUNK: ign-dither (from AGENTS.md) ═══
fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }

  let coord = vec2<i32>(global_id.xy);
  let size = vec2<i32>(i32(resolution.x), i32(resolution.y));
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let time = u.config.x;

  let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // ── Slider semantics (saved-preset contract: ids/names/defaults unchanged) ──
  //   x = Excitability → GS feed rate, pulse strength, FHN threshold aParam
  //   y = Recovery     → GS kill rate, FHN recovery rate epsilon
  //   z = Stimulus     → pure diffusion/timestep control (diffA, diffB, fitzDt)
  //   w = Model Blend  → Gray-Scott ↔ FitzHugh-Nagumo morph
  let excite = u.zoom_params.x;
  let recover = u.zoom_params.y;
  let stim = u.zoom_params.z;
  let fitzMode = smoothstep(0.45, 0.55, u.zoom_params.w);
  // Pulse strength follows Excitability, NOT Stimulus: Stimulus (z) is now a
  // pure excitability/diffusion control with no hidden amplitude side-effects.
  let pulseStrength = mix(0.25, 1.3, excite);
  let mouseRadius = mix(0.035, 0.13, excite);

  // ── State load + fragile reseed-on-dead-black init detection (preserve!) ──
  let prev = textureLoad(dataTextureC, coord, 0);
  let seed = hash21(floor(uv * 32.0) + vec2<f32>(13.0, 17.0));
  let initSpot = smoothstep(0.88, 0.985, hash21(floor(uv * 24.0) + vec2<f32>(3.0, 11.0)));
  let grayInit = vec2<f32>(1.0 - initSpot * 0.55, initSpot * 0.95);
  let fitzInit = vec2<f32>(-1.05 + seed * 0.06, -0.62 + seed * 0.04);
  let initState = mix(grayInit, fitzInit, fitzMode);
  let initMix = select(0.0, 1.0, abs(prev.r) + abs(prev.g) < 0.0001);
  let state = mix(prev.rg, initState, initMix);
  let lapIso = laplacian(coord, size);

  // ── Idea 3: front-tangent anisotropic diffusion ───────────────────
  // Directional second derivatives of the state along the front tangent
  // (perpendicular to the activator gradient). Adding (Dtt - Dnn) biases
  // diffusion along fronts. Strength is treble-driven: 0 when silent.
  let sE = loadState(coord + vec2<i32>(1, 0), size);
  let sW = loadState(coord + vec2<i32>(-1, 0), size);
  let sN = loadState(coord + vec2<i32>(0, -1), size);
  let sS = loadState(coord + vec2<i32>(0, 1), size);
  let sNE = loadState(coord + vec2<i32>(1, -1), size);
  let sNW = loadState(coord + vec2<i32>(-1, -1), size);
  let sSE = loadState(coord + vec2<i32>(1, 1), size);
  let sSW = loadState(coord + vec2<i32>(-1, 1), size);
  let dxx = sE + sW - 2.0 * state;
  let dyy = sN + sS - 2.0 * state;
  let dxy = (sSE + sNW - sNE - sSW) * 0.25;
  let gradVec = vec2<f32>(sE.x - sW.x, sS.x - sN.x);
  let gradLen = length(gradVec);
  let tangent = select(vec2<f32>(1.0, 0.0), vec2<f32>(-gradVec.y, gradVec.x) / max(gradLen, 1e-5), gradLen > 1e-4);
  let dtt = tangent.x * tangent.x * dxx + 2.0 * tangent.x * tangent.y * dxy + tangent.y * tangent.y * dyy;
  let dnn = dxx + dyy - dtt;
  let anisoAmt = smoothstep(0.08, 0.7, treble) * 0.22 * smoothstep(0.002, 0.04, gradLen);
  let lap = lapIso + (dtt - dnn) * anisoAmt;

  // Pointer in storage uv, so the stimulus lands under the cursor on screen.
  let mouse = genPointerUv();
  let mouseStim = (1.0 - smoothstep(0.0, mouseRadius, distance(uv, mouse))) * u.zoom_config.w * (0.6 + pulseStrength * 0.8);

  // ── Treble micro-stimulus ──
  // Sparse high-frequency hash speckle field scaled by treble (plasmaBuffer[0].z):
  // hats/cymbals seed tiny wavelets across the whole substrate. The speckle
  // lattice is quantized to a 24 Hz tick so it flickers in step with the beat
  // instead of smearing into a DC offset.
  let speckleTick = floor(time * 24.0);
  let speckleCell = floor(uv * 96.0);
  let speckleHash = hash21(speckleCell + vec2<f32>(speckleTick * 7.31, speckleTick * 3.17));
  let speckleGate = step(0.965, speckleHash) * smoothstep(0.04, 0.55, treble);
  let speckleAmp = 0.3 + 0.7 * hash21(speckleCell + vec2<f32>(0.5, 9.5));
  let trebleStim = speckleGate * treble * speckleAmp;

  // ── Click spiral seeds ──
  // u.config.y = MouseClickCount (documented, previously unused). Every click
  // drops a paired rotating stimulus at the cursor: click parity flips the
  // chirality, and a golden-angle phase step re-winds the two-arm pattern, so
  // successive clicks twist the excitable medium into spiral waves.
  let clickCount = u.config.y;
  let clickActive = step(0.5, clickCount);
  let clickOdd = (i32(clickCount) % 2) == 1;
  let chirality = select(1.0, -1.0, clickOdd);
  let spiralPhase = chirality * time * 2.4 + clickCount * 2.3999632;
  let toMouse = uv - mouse;
  let mouseDist = length(toMouse);
  let mouseAngle = atan2(toMouse.y, toMouse.x);
  let spiralMask = clickActive * exp(-mouseDist * mouseDist * 900.0);
  let spiralArms = cos(2.0 * mouseAngle - spiralPhase + mouseDist * 34.0);
  let spiralSeed = spiralMask * smoothstep(0.25, 0.95, spiralArms) * (0.35 + 0.65 * pulseStrength);

  // ── Idea (12-27): held wave break ─────────────────────────────────
  // While the pointer is held, one half of the stimulus disc is made refractory
  // instead of excited. The wave leaves one-sided and its free end curls into a
  // spiral. Click parity picks the half. Zero when nothing is held.
  let breakSide = toMouse.x * chirality / max(mouseRadius, 1e-4);
  let waveBreak = saturate(u.zoom_config.w) * (1.0 - smoothstep(0.0, mouseRadius * 1.2, mouseDist))
    * smoothstep(-0.05, 0.3, breakSide);
  let mouseStimB = mouseStim * (1.0 - waveBreak);

  // ── Idea 1: ripple-ring seeding ───────────────────────────────────
  // Each click ripple sends an expanding annulus of stimulus across the
  // medium for ~1.6 s; the excitable kinetics take it from there.
  let aspect = resolution.x / max(resolution.y, 1.0);
  let rippleCount = min(u32(u.config.y), 50u);
  var ringSeed = 0.0;
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age < 0.0 || age > 1.6) { continue; }
    let rd = length((uv - genRippleUv(ri)) * vec2<f32>(aspect, 1.0));
    let radius = age * (0.18 + 0.12 * excite);
    let band = 1.0 - smoothstep(0.0, 0.012 + 0.01 * stim, abs(rd - radius));
    ringSeed = ringSeed + band * (1.0 - age / 1.6);
  }
  ringSeed = min(ringSeed, 1.0) * (0.4 + 0.6 * pulseStrength);

  // ── Bass-paced wandering pulse (existing audio voice, unchanged) ──
  let pacing = mix(0.35, 2.25, 0.15 + bass * 0.85);
  let pulseIndex = floor(time * pacing);
  let pulseCenter = vec2<f32>(
    hash21(vec2<f32>(pulseIndex + 11.0, pulseIndex * 0.73 + 5.1)),
    hash21(vec2<f32>(pulseIndex * 0.61 + 17.0, pulseIndex + 23.0))
  );
  let pulsePhase = fract(time * pacing);
  let pulseEnvelope = exp(-pulsePhase * (14.0 - bass * 8.0)) * smoothstep(0.08, 0.95, bass + 0.15 * mids);
  let audioStim = pulseEnvelope * (1.0 - smoothstep(0.0, 0.18 + pulseStrength * 0.08, distance(uv, pulseCenter))) * (0.2 + bass * 1.9);

  // ═══ Gray-Scott morphogenesis branch ═══
  let a = saturate(state.x);
  let b = saturate(state.y);
  // ── Idea 2: mids-driven feed/kill drift ───────────────────────────
  // Mids walk (feed, kill) along the spot↔stripe ridge (both up together),
  // morphing the pattern regime with the music. Zero when silent.
  let midsDrift = smoothstep(0.05, 0.8, mids) * sin(time * 0.37 + mids * 3.0);
  let feed = clamp(mix(0.026, 0.074, excite) + midsDrift * 0.008, 0.01, 0.09);
  let kill = clamp(mix(0.046, 0.071, recover) + midsDrift * 0.004, 0.04, 0.075);
  // Stimulus (z) owns diffusion only — disentangled from pulse strength.
  let diffA = mix(0.15, 0.28, stim);
  let diffB = mix(0.07, 0.14, stim);
  let reaction = a * b * b;
  // Gradient-stretched feed: elongate Gray-Scott feed along the concentration gradient.
  let gx = loadState(coord + vec2<i32>(1, 0), size).x - loadState(coord + vec2<i32>(-1, 0), size).x;
  let gy = loadState(coord + vec2<i32>(0, 1), size).x - loadState(coord + vec2<i32>(0, -1), size).x;
  let gmag = length(vec2<f32>(gx, gy));
  let alongGrad = saturate(gmag * (2.0 + excite * 6.0));
  let feedAniso = feed * (1.0 + alongGrad * excite * 0.35);
  let grayA = saturate(a + (diffA * lap.x - reaction + feedAniso * (1.0 - a)) * 0.55 - mouseStim * 0.05);
  let grayB = saturate(b + (diffB * lap.y + reaction - (kill + feed) * b) * 0.55
    + mouseStimB * 0.85 + audioStim * 0.6 + trebleStim * 0.5 + spiralSeed * 0.9 * (1.0 - waveBreak) + ringSeed * 0.7
    - waveBreak * 0.12);

  // ═══ FitzHugh-Nagumo action-potential branch ═══
  let uState = clamp(state.x, -2.4, 2.4);
  let vState = clamp(state.y, -1.8, 1.8);
  // Excitability (x) lowers the firing threshold; Recovery (y) sets the slow
  // recovery-variable rate epsilon.
  let aParam = mix(0.9, 0.5, excite) - smoothstep(0.05, 0.8, mids) * 0.08;
  let bParam = 0.8;
  let epsilon = mix(0.05, 0.13, recover);
  // ── Idea 1: refractory stimulus gate ───────────────────────────────
  // The display trough already uses these thresholds. On the FHN branch a
  // cell in that trough cannot accept another stimulus. Gray-Scott stays open.
  let preAct = saturate(uState * 0.38 + 0.5);
  let preInh = saturate(vState * 0.42 + 0.42);
  let troughW = 0.18 + recover * 0.45;
  let preRef = smoothstep(0.12, troughW, preInh) * (1.0 - smoothstep(0.15, 0.62, preAct));
  let fhnOpen = 1.0 - preRef;
  let du = 0.45 * lap.x + uState - (uState * uState * uState) / 3.0 - vState
    + (mouseStimB * 1.65 + audioStim * 1.55 + trebleStim * 0.8 + spiralSeed * 1.5 * (1.0 - waveBreak) + ringSeed * 1.4) * fhnOpen;
  let dv = epsilon * (uState + aParam - bParam * vState) + waveBreak * 0.9;
  // Stimulus (z) also owns the integration timestep (diffusion-adjacent pace).
  // ── Idea 2: curvature slowing ──────────────────────────────────────
  // Tight bends (large Laplacian against the gradient) take a shorter step.
  let curv = saturate(abs(lap.x) / (gmag + 0.2));
  let fitzDt = (0.055 + stim * 0.04) * (1.0 - 0.4 * curv * (0.35 + excite));
  let fitzU = clamp(uState + du * fitzDt, -2.4, 2.4);
  let fitzV = clamp(vState + dv * fitzDt, -1.8, 1.8);

  let newState = mix(vec2<f32>(grayA, grayB), vec2<f32>(fitzU, fitzV), fitzMode);

  let gsActivity = abs(grayB - b) + reaction * 3.0;
  let fitzActivity = abs(fitzU - uState) + abs(fitzV - vState) + abs(lap.x) * 0.4;
  let activity = mix(gsActivity, fitzActivity, fitzMode);
  let waveFront = smoothstep(0.05, 0.45, activity + audioStim * 0.2 + spiralSeed * 0.15);

  let gsColor = mix(vec3<f32>(1.0, 0.34, 0.12), vec3<f32>(0.08, 0.64, 1.0), grayB)
    + vec3<f32>(1.0, 0.82, 0.48) * reaction * 5.5;

  let activator = saturate(fitzU * 0.38 + 0.5);
  let inhibitor = saturate(fitzV * 0.42 + 0.42);
  var warm = mix(vec3<f32>(0.82, 0.26, 0.05), vec3<f32>(1.0, 0.82, 0.15), activator);
  warm = mix(warm, vec3<f32>(1.0, 1.0, 0.96), smoothstep(0.58, 1.0, activator));
  let cool = mix(vec3<f32>(0.03, 0.05, 0.18), vec3<f32>(0.22, 0.88, 1.0), inhibitor);
  var fitzColor = mix(cool, warm, smoothstep(0.14, 0.72, activator));
  fitzColor += vec3<f32>(1.0, 0.58, 0.18) * waveFront * (0.7 + bass * 2.0);
  fitzColor += vec3<f32>(0.30, 0.48, 0.96) * inhibitor * 0.22;
  // Treble speckle shimmer + faint spiral-seed glow so the new voices read on screen.
  fitzColor += vec3<f32>(0.85, 0.95, 1.0) * trebleStim * 0.35;
  fitzColor += vec3<f32>(0.55, 0.85, 1.0) * spiralSeed * 0.25;
  fitzColor += vec3<f32>(1.0, 0.9, 0.7) * ringSeed * 0.18;
  // Refractory trough: dark band behind the wave where recovery is high and the activator has fallen.
  let troughWidth = 0.18 + recover * 0.45;
  let refractory = smoothstep(0.12, troughWidth, inhibitor) * (1.0 - smoothstep(0.15, 0.62, activator));
  fitzColor *= 1.0 - refractory * (0.32 + recover * 0.4);
  fitzColor += vec3<f32>(1.0, 0.92, 0.75) * curv * waveFront * 0.22;

  // ── Idea (12-27): hyperpolarised wake ─────────────────────────────
  // Behind the trough the activator is still below its rest value. Rest is the
  // root of u - u^3/3 - (u + a)/b, three Newton steps from the left branch.
  let wakeGate = bass / (bass + 0.3);
  var uRest = -1.2;
  for (var n = 0; n < 3; n = n + 1) {
    let g = uRest - uRest * uRest * uRest / 3.0 - (uRest + aParam) / bParam;
    uRest = uRest - g / min(1.0 - uRest * uRest - 1.0 / bParam, -0.2);
  }
  let undershoot = smoothstep(0.04, 0.45, uRest - fitzU) * (1.0 - refractory);
  fitzColor += vec3<f32>(0.2, 0.62, 0.7) * undershoot * wakeGate * 0.3;

  let generatedColor = mix(gsColor, fitzColor, fitzMode);
  let opacity = 0.9;
  let finalColor = mix(inputColor.rgb, generatedColor, opacity);
  let finalAlpha = max(inputColor.a, 0.82 + 0.18 * waveFront);
  let depthSignal = mix(grayB, activator, fitzMode);
  let finalDepth = mix(inputDepth, clamp(0.22 + depthSignal * 0.65 + waveFront * 0.2, 0.0, 1.0), 0.9);

  var outCol = acesToneMap(huePreserveClamp(finalColor * 1.1, 2.0));
  outCol += (ign(vec2<f32>(coord)) - 0.5) / 255.0;
  textureStore(writeTexture, coord, vec4<f32>(outCol, finalAlpha));
  // dataTextureA = SIM STATE: raw rgba32float, may hold NEGATIVE FHN values.
  // NEVER clamp/saturate/tonemap this write.
  textureStore(dataTextureA, coord, vec4<f32>(newState, waveFront, fitzMode));
  // dataTextureB write preserved for slot chaining.
  textureStore(dataTextureB, coord, vec4<f32>(generatedColor, saturate(activity)));
  textureStore(writeDepthTexture, coord, vec4<f32>(finalDepth, 0.0, 0.0, 0.0));
}
