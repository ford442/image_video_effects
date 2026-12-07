// ═══════════════════════════════════════════════════════════════════
//  RGB Distance Split
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba, spectral-dispersion,
//            diffraction-orders, ACES
//  Ideas:    1. spectral lateral colour — 7 wavelength taps, each pushed along the split
//               axis in proportion to (λ − 550 nm), so the fringe is a rainbow, not 3 copies
//            2. ±1st-order diffraction ghosts — faint grating copies far from the cursor,
//               where red diffracts further than blue (the opposite of a prism)
//            3. secondary spectrum — the per-wavelength offset is a parabola (k + 0.3·k²),
//               not a line, so the fringe is lopsided: red lands at +1.3 and blue at −0.7
//               (opposite sides of green, red's side longer), not mirror images
//            4. longitudinal CA — red and blue planes are also defocused (perpendicular
//               2-tap line at each channel's centroid, half-width ∝ distance·split, capped at
//               0.03 uv so the two copies stay inside a soft blur); green stays sharp
//            5. Seidel coma — three one-sided taps further along the split, mixed in off axis
//            6. Petzval bowl — the blur slider softens with distance² from the cursor, capped
//            7. optical-axis glide (C read) — the decentred element has mass: the split's axis eases
//               to the pointer in real time (τ 0.12 s) instead of teleporting
//            8. natural (cos⁴) vignetting — off-axis field points dim with cos⁴ of the field angle
//               measured from the (gliding) optical axis
//  Complexity: Medium
//  Upgraded: 2026-05-23, 2026-11-10, 2026-12-06, 2026-12-07
//  A packing: A = optical-axis glide STATE (axis xy, frame clock = time mod 8 s, tag -91.5); every texel reads C at (0,0).
//             writeTexture = ACES display RGBA (alpha = Beer-Lambert transmission), unchanged; depth unchanged
//
//  Distance-based RGB separation with wavelength-dependent Beer-Lambert alpha.
//  Red (650nm): lowest absorption; Blue (450nm): highest absorption.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══════════════════════════════════════════════════════════════
//  SPECTRAL PHYSICS CONSTANTS
// ═══════════════════════════════════════════════════════════════
const WAVELENGTH_RED:    f32 = 650.0;  // nm
const WAVELENGTH_GREEN:  f32 = 550.0;  // nm
const WAVELENGTH_BLUE:   f32 = 450.0;  // nm

// ═══════════════════════════════════════════════════════════════
//  WAVELENGTH-DEPENDENT ALPHA
// ═══════════════════════════════════════════════════════════════
fn calculateChannelAlpha(thickness: f32, wavelength: f32) -> f32 {
    let lambda_norm = (800.0 - wavelength) / 400.0;
    let absorption = mix(0.3, 1.0, lambda_norm);
    return exp(-thickness * absorption);
}

// Smooth visible-spectrum approximation (400–700 nm).
fn wavelengthRGB(lambda: f32) -> vec3<f32> {
    let x = clamp((lambda - 400.0) / 300.0, 0.0, 1.0);
    let r = smoothstep(0.45, 0.75, x) + smoothstep(0.15, 0.0, x) * 0.1;
    let g = 1.0 - smoothstep(0.0, 0.35, abs(x - 0.5));
    let b = 1.0 - smoothstep(0.1, 0.5, x);
    return vec3<f32>(r, g, b);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(resolution.x) || coord.y >= i32(resolution.y)) { return; }
  var uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // ── Idea 7: optical-axis glide (THE READ) ──
  // The split is centred on the pointer: the optical axis of a decentred lens element. Glass has mass,
  // so the axis eases toward the pointer with a 0.12 s time constant in REAL time (dt from the frame
  // clock) instead of teleporting. The state is uniform, so every texel reads C at texel (0,0)
  // (A = axis.xy, clock, tag -91.5). Zero C / another effect's C (tag outside (-92,-91]) / a stale clock /
  // an axis off the canvas start the axis at the pointer: frame 1 is HEAD, nothing fades in. No colour
  // is reused, so nothing smears; the approach (gain < 1 toward the pointer) cannot run away.
  let axisPrev = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
  let axisDt = fract((u.config.x - axisPrev.z) / 8.0) * 8.0;
  let axisOk = axisPrev.w > -92.0 && axisPrev.w <= -91.0 && axisDt <= 0.5
             && all(axisPrev.xy >= vec2<f32>(0.0)) && all(axisPrev.xy <= vec2<f32>(1.0));
  let pointer = u.zoom_config.yz;
  var mousePos = select(pointer, mix(axisPrev.xy, pointer, 1.0 - exp(-axisDt / 0.12)), axisOk);

  // Bass widens the chromatic split; mids rotate the dispersion angle
  let strength = u.zoom_params.x * 0.1 * (1.0 + bass * 0.5);
  let angleOffset = u.zoom_params.y * 6.28 + mids * 0.5;
  let blur = u.zoom_params.z;
  let deadzone = u.zoom_params.w;

  // Calculate vector from mouse to current pixel
  let aspect = resolution.x / resolution.y;
  let dVec = uv - mousePos;
  let dist = length(vec2<f32>(dVec.x * aspect, dVec.y));

  // Direction, aspect-corrected like the distance and mapped back to uv.
  var dir = vec2<f32>(0.0, 0.0);
  if (dist > 0.001) {
      dir = normalize(vec2<f32>(dVec.x * aspect, dVec.y)) * vec2<f32>(1.0 / aspect, 1.0);
  }

  // Calculate separation amount based on distance
  let effectFactor = smoothstep(deadzone, 1.0, dist);

  let separation = dir * strength * effectFactor;

  // Rotate separation vector by angleOffset
  let c = cos(angleOffset);
  let s = sin(angleOffset);
  let rotSeparation = vec2<f32>(
      separation.x * c - separation.y * s,
      separation.x * s + separation.y * c
  );

  // Idea 1: spectral lateral colour. Seven wavelengths each take their own
  // offset along the split axis, k = (λ − 550)/100: ±1 at 650/450 nm (HEAD's
  // R and B extremes, ±1.5 at 700/400 nm). Each channel is normalised by its spectral weight, so
  // grey stays grey and the fringe spreads into a rainbow. Blur adds a trailing
  // tap per wavelength.
  let bOffset = rotSeparation * blur * 0.5;
  let doBlur = select(0.0, 1.0, blur > 0.0);
  var spec = vec3<f32>(0.0);
  var wsum = vec3<f32>(0.0);
  for (var i = 0; i < 7; i = i + 1) {
      let lambda = 400.0 + f32(i) * 50.0;
      let k = (lambda - 550.0) / 100.0;
      // ── Idea 3: secondary spectrum (§12.2F, Cauchy-family non-linear dispersion) ──
      // HEAD's offset is linear in k; the dispersion
      // of a real lens is non-linear in λ, so add c₂·k² along the same axis
      // (k=0 stays on green; R gets 1.3×, B −0.7×: lopsided, opposite sides of green).
      let kOff = k + 0.3 * k * k;
      let tapUV = clamp(uv + rotSeparation * kOff, vec2<f32>(0.0), vec2<f32>(1.0));
      var tapCol = textureSampleLevel(readTexture, u_sampler, tapUV, 0.0).rgb;
      let cb = textureSampleLevel(readTexture, u_sampler, clamp(tapUV + bOffset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
      tapCol = mix(tapCol, (tapCol + cb) * 0.5, doBlur);
      let w = wavelengthRGB(lambda);
      spec += tapCol * w;
      wsum += w;
  }
  spec = spec / max(wsum, vec3<f32>(1e-3));

  // ── Idea 4: longitudinal CA (native lens physics) ──
  // Red and violet focus off the green plane, so their planes are also defocused
  // across the split axis (green stays sharp): a perpendicular 2-tap disc at each
  // channel's spectral centroid (red ≈ +1.3, blue ≈ −0.7 after the secondary
  // spectrum), half-width ∝ distance·split but capped at 0.03 uv (the unclamped value
  // reached ~0.06 uv ≈ 35 px at 576, where two taps read as ghost copies). 4 extra loads.
  let perpAxis = vec2<f32>(-rotSeparation.y, rotSeparation.x);
  let perpDir = perpAxis / max(length(perpAxis), 1e-6);
  let defR = min(1.2 * effectFactor * strength, 0.03);
  let defMix = clamp(0.9 * effectFactor, 0.0, 0.9);
  let redUV = uv + rotSeparation * 1.3;
  let blueUV = uv - rotSeparation * 0.7;
  let defRed = (textureSampleLevel(readTexture, u_sampler, clamp(redUV + perpDir * defR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r
              + textureSampleLevel(readTexture, u_sampler, clamp(redUV - perpDir * defR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r);
  let defBlue = (textureSampleLevel(readTexture, u_sampler, clamp(blueUV + perpDir * defR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
               + textureSampleLevel(readTexture, u_sampler, clamp(blueUV - perpDir * defR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b);
  spec = vec3<f32>(mix(spec.r, (spec.r + defRed) * (1.0 / 3.0), defMix), spec.g, mix(spec.b, (spec.b + defBlue) * (1.0 / 3.0), defMix));

  // ── Idea: Seidel coma ──
  // One-sided tail along the split that already exists. Off-axis only.
  var coma = vec3<f32>(0.0);
  var comaW = 0.0;
  for (var ci = 1; ci <= 3; ci = ci + 1) {
    let cw = 0.22 / f32(ci);
    let cTap = textureSampleLevel(readTexture, u_sampler, clamp(uv + rotSeparation * f32(ci) * 5.0, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    coma += cTap * cw;
    comaW += cw;
  }
  let comaMix = clamp(effectFactor * 0.8, 0.0, 0.45);
  spec = mix(spec, coma / max(comaW, 1e-3), comaMix);

  // ── Idea: Petzval bowl ──
  // Blur amount, spatially: corners of the cursor distance soften, the axis does not change.
  let pet = min(blur * 0.12, 0.04) * dist;
  let petMix = clamp(blur * 1.7 * smoothstep(0.08, 0.4, dist), 0.0, 0.55);
  let petDir = select(vec2<f32>(0.0, 0.001), dir, dist > 0.001);
  let petA = textureSampleLevel(readTexture, u_sampler, clamp(uv + petDir * pet, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  let petB = textureSampleLevel(readTexture, u_sampler, clamp(uv - petDir * pet, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  spec = mix(spec, (spec + petA + petB) / 3.0, petMix);

  var r = spec.r;
  var g = spec.g;
  var b = spec.b;

  // Idea 2: ±1st-order diffraction ghosts. Far from the cursor, a grating
  // throws faint copies either side along the split axis. Grating angle grows
  // with wavelength, so red lands furthest out and blue nearest, the reverse of
  // the prism fringe above.
  let gratingD = strength * 2.5 * effectFactor;
  let orderAmp = 0.16 * effectFactor * effectFactor;
  var ghost = vec3<f32>(0.0);
  let lam = vec3<f32>(WAVELENGTH_RED, WAVELENGTH_GREEN, WAVELENGTH_BLUE) / 550.0;
  let gdir = normalize(rotSeparation + vec2<f32>(1e-6));
  for (var o = -1; o <= 1; o = o + 2) {
      let sgn = f32(o);
      ghost.r += textureSampleLevel(readTexture, u_sampler, clamp(uv + gdir * gratingD * lam.r * sgn, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
      ghost.g += textureSampleLevel(readTexture, u_sampler, clamp(uv + gdir * gratingD * lam.g * sgn, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g;
      ghost.b += textureSampleLevel(readTexture, u_sampler, clamp(uv + gdir * gratingD * lam.b * sgn, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  }
  r += ghost.r * orderAmp;
  g += ghost.g * orderAmp;
  b += ghost.b * orderAmp;

  // ═══════════════════════════════════════════════════════════════
  //  WAVELENGTH-DEPENDENT ALPHA
  //  Thickness derived from separation distance
  // ═══════════════════════════════════════════════════════════════
  let separationLength = length(rotSeparation);
  let dispersionThickness = separationLength * 20.0 + effectFactor * 2.0;
  
  let alphaR = calculateChannelAlpha(dispersionThickness, WAVELENGTH_RED);
  let alphaG = calculateChannelAlpha(dispersionThickness, WAVELENGTH_GREEN);
  let alphaB = calculateChannelAlpha(dispersionThickness, WAVELENGTH_BLUE);
  
  let luminanceWeights = vec3<f32>(0.299, 0.587, 0.114);
  // Beer-Lambert now sets alpha (transmission) and only a light tint on the
  // colour. HEAD multiplied colour by it, leaving the frame at 10-35%.
  let finalAlpha = mix(1.0, dot(vec3<f32>(alphaR, alphaG, alphaB), luminanceWeights), 0.5);
  let tint = mix(vec3<f32>(1.0), vec3<f32>(alphaR, alphaG, alphaB), 0.15);
  // ── Idea 8: natural (cos⁴) vignetting about the optical axis ──
  // Illuminance falls as cos⁴ of the field angle (projected-aperture × obliquity × inverse-square). The
  // field angle is measured from the gliding axis with a wide-angle focal length (tanθ = 1.1·dist), and the
  // fall-off is faded in with the effect so the deadzone around the axis keeps HEAD's exposure (≤ ~12 %).
  let cosT2 = 1.0 / (1.0 + 1.21 * dist * dist);
  let vignette = mix(1.0, cosT2 * cosT2, 0.35 * effectFactor);
  let finalColor = aces(vec3<f32>(r, g, b) * tint * vignette);

  let finalOut = vec4<f32>(finalColor, clamp(finalAlpha, 0.0, 1.0));
  let depthVal = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, finalOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depthVal, 0.0, 0.0, 0.0));
  // A carries the glide state (Idea 7), not colour: nothing but this shader reads it.
  textureStore(dataTextureA, coord, vec4<f32>(mousePos, clockNow, -91.5));
}
