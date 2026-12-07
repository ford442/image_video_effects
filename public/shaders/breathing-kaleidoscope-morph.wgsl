// ═══════════════════════════════════════════════════════════════════
//  breathing-kaleidoscope-morph
//  Category: advanced-hybrid
//  Features: kaleidoscope, morphological, erosion-dilation, mouse-driven, audio-reactive
//  Complexity: Very High
//  Upgraded: 2026-11-10, 2026-11-22, 2026-12-07
//  Ideas: mirror-seam bevel along every reflecting edge; white top-hat detail re-injection; reflection loss per mirror bounce (fold-count material, §12.2E); Kramer-Bruckner toggle mapping from the tap luma extremes; mirror-seam glint trail (held seam glint in A, read back from C); bevel prism fringe
//  A packing: writeTexture = ACES display RGB + top-hat luma in alpha. dataTextureA = STATE (held seam glint, clock = time mod 8 s,
//             0, tag -124.5); read back from dataTextureC for the seam glint trail
//  Chunks From: breathing-kaleidoscope, conv-morphological-erosion-dilation
//  Created: 2026-04-18
//  By: Agent CB-15 — Visual Effects & Distortion Enhancer
// ═══════════════════════════════════════════════════════════════════
//  Breathing kaleidoscope mirrors combined with morphological
//  erosion/dilation. Each kaleidoscope segment can show a different
//  morphological operation, creating a living crystalline structure
//  that pulses between erosion and dilation with the breathing cycle.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ping_pong(t: f32) -> f32 {
  return 1.0 - abs(fract(t * 0.5) * 2.0 - 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let pixelSize = 1.0 / resolution;

  let cycleSpeed = u.zoom_params.x;
  // Whole wedge count 3..12 (default 8). HEAD had max(1.0, slider) with the slider in 0..1, so
  // segments was ALWAYS 1: no kaleidoscope, a dead slider. Integer so the fold closes at the atan2 cut.
  let segments = round(mix(3.0, 12.0, u.zoom_params.y));
  let rotationSpeed = u.zoom_params.z;
  let maxRotationPercent = clamp(u.zoom_params.w, 0.0, 1.0);

  let kernelRadius = i32(mix(2.0, 6.0, u.zoom_params.x));
  let gradientBoost = mix(0.5, 3.0, u.zoom_params.z);

  let mousePos = u.zoom_config.yz;
  var center = mousePos;

  // Ripple distortion
  let rippleCount = min(u32(u.config.y), 50u);
  var mouseDisplacement = vec2<f32>(0.0);
  for (var i: u32 = 0u; i < rippleCount; i++) {
    let ripple = u.ripples[i];
    let timeSinceClick = time - ripple.z;
    if (timeSinceClick > 0.0 && timeSinceClick < 2.0) {
      let direction = uv - ripple.xy;
      let dist = length(direction);
      if (dist > 0.001) {
        let wave = sin(dist * 30.0 - timeSinceClick * 5.0);
        let falloff = exp(-timeSinceClick * 2.0) / (dist * 10.0 + 1.0);
        mouseDisplacement += (direction / dist) * wave * falloff * 0.05;
      }
    }
  }

  // Breathing strength. HEAD read zoom_config.x as "audio" but that is TIME, and multiplied it into
  // the phase: phase = speed*t*(1+0.3t), so the breath and the twist accelerated without bound.
  // Audio is plasmaBuffer[0]: bass lifts the breath toward the kaleidoscope on the beat.
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let strength = clamp(ping_pong(time * cycleSpeed) + bass * 0.35, 0.0, 1.0);

  // Kaleidoscope geometry
  let segmentAngle = 6.28318530718 / segments;
  let maxRotation = segmentAngle * maxRotationPercent;
  let rotation = ping_pong(time * rotationSpeed) * maxRotation;

  let delta = (uv + mouseDisplacement) - center;
  let angle = atan2(delta.y, delta.x);
  let radius = length(delta);

  let normalizedAngle = angle / segmentAngle;
  let mirroredAngle = abs(fract(normalizedAngle) * 2.0 - 1.0);
  let kaleidoAngle = (mirroredAngle * segmentAngle) + rotation;
  let kaleidoUV = center + vec2<f32>(cos(kaleidoAngle), sin(kaleidoAngle)) * radius;

  let blend = smoothstep(0.0, 1.0, strength);
  let finalUV = mix(uv, kaleidoUV, blend);
  let clampedUV = clamp(finalUV, vec2<f32>(0.0), vec2<f32>(1.0));

  // ═══ MORPHOLOGICAL OPERATION ON KALEIDO SAMPLE ═══
  // Per-segment erosion/dilation blend based on segment index
  // Cell number taken mod N so both halves of the cell straddling the atan2 cut agree (odd N).
  let segmentRaw = floor(normalizedAngle);
  let segmentIndex = segmentRaw - segments * floor(segmentRaw / segments);
  let erosionDilationBlend = fract(segmentIndex * 0.618034) + strength * 0.3;

  let mouseDist = length(uv - mousePos);
  let mouseAngle = atan2(uv.y - mousePos.y, uv.x - mousePos.x);
  let mouseFactor = exp(-mouseDist * mouseDist * 6.0) * 0.5;

  let maxRadius = min(kernelRadius, 8);
  let centerSample = textureSampleLevel(readTexture, u_sampler, clampedUV, 0.0);
  let centerLuma = dot(centerSample.rgb, vec3<f32>(0.299, 0.587, 0.114));

  var minVal = vec3<f32>(999.0);
  var maxVal = vec3<f32>(-999.0);
  var minLuma = 999.0;
  var maxLuma = -999.0;

  for (var dy = -maxRadius; dy <= maxRadius; dy++) {
    for (var dx = -maxRadius; dx <= maxRadius; dx++) {
      var dxF = f32(dx);
      var dyF = f32(dy);
      if (mouseFactor > 0.01) {
        let cosA = cos(mouseAngle);
        let sinA = sin(mouseAngle);
        let rotX = dxF * cosA - dyF * sinA;
        let rotY = dxF * sinA + dyF * cosA;
        dxF = mix(dxF, rotX * 1.5, mouseFactor);
        dyF = mix(dyF, rotY * 0.6, mouseFactor);
      }
      if (dxF*dxF + dyF*dyF > f32(maxRadius*maxRadius)) { continue; }
      let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
      let sample = textureSampleLevel(readTexture, u_sampler, clampedUV + offset, 0.0).rgb;
      let luma = dot(sample, vec3<f32>(0.299, 0.587, 0.114));
      minVal = min(minVal, sample);
      maxVal = max(maxVal, sample);
      minLuma = min(minLuma, luma);
      maxLuma = max(maxLuma, luma);
    }
  }

  let erosion = minVal;
  let dilation = maxVal;
  let gradient = (dilation - erosion) * gradientBoost;
  let topHat = centerSample.rgb - erosion;

  // Blend based on breathing cycle and segment
  let morphBlend = clamp(erosionDilationBlend, 0.0, 1.0);
  // ── Idea 2: Kramer-Bruckner toggle mapping ──────────────────────────
  // centerLuma / minLuma / maxLuma were accumulated over every tap and never read. A toggle (shock)
  // filter snaps each pixel to whichever extreme, erosion or dilation, is nearer in luma to the
  // centre sample: flat regions keep the per-segment erosion/dilation blend, edges go crisp and
  // faceted, the "living crystal" look. Mixed in at 0.4 so the segment blend stays the base. No new taps.
  let nearerErosion = (centerLuma - minLuma) < (maxLuma - centerLuma);
  let toggle = select(dilation, erosion, nearerErosion);
  let blendRGB = mix(mix(erosion, dilation, morphBlend), toggle, 0.4);
  // ── Idea 2: white top-hat detail re-injection ───────────────────────
  // topHat = centre - erosion is the small bright structure the erosion
  // removed. It was only feeding alpha; here it is added back on the
  // dilation side of the per-segment blend (morphBlend), scaled by the breath,
  // so eroded segments stay eroded and dilated ones keep their fine highlights.
  let detail = clamp(topHat, vec3<f32>(0.0), vec3<f32>(1.0)) * morphBlend * (0.2 + 0.3 * strength);
  var finalRGB = blendRGB + gradient * 0.3 + detail;

  // ── Idea 1: reflection loss per mirror bounce (§12.2E fold count as material) ──
  // A silvered mirror returns ~91-95 % and the glass tints it cool, so a cell seen after k bounces
  // is dimmer and bluer. The cell index mod N gives the fold distance from the primary cell
  // (min(k, N-k): shortest way round the tube). Scaled by the breath, so the plain photo (blend 0)
  // is untouched and the loss arrives with the mirrors.
  let folds = min(segmentIndex, segments - segmentIndex);
  finalRGB = finalRGB * pow(vec3<f32>(0.91, 0.93, 0.955), vec3<f32>(folds * blend));

  // ── Idea 1: mirror-seam bevel ───────────────────────────────────────
  // A mirror tube shows a bright bevelled line wherever two reflecting
  // mirrors meet. mirroredAngle is 1 on a wedge boundary and 0 on the
  // in-wedge mirror, so both seams are min(m, 1 - m) away from 0. Distance is
  // converted to arc length in pixels so the line keeps a constant width at any
  // radius, fades at the apex, and only exists while the kaleidoscope does.
  let seamAngle = min(mirroredAngle, 1.0 - mirroredAngle) * segmentAngle * 0.5;
  let seamPx = seamAngle * radius * resolution.y;
  let seam = exp(-seamPx * 0.7) * smoothstep(0.005, 0.04, radius) * blend;
  finalRGB += (vec3<f32>(0.9, 0.95, 1.0) * 0.5 + centerSample.rgb * 0.5) * seam * 0.45 * (1.0 + treble * 1.2);

  // ── Idea 3: bevel prism fringe ──────────────────────────────────────
  // The bevelled glass edge of each mirror refracts like a thin prism: a blue fringe just inside the
  // seam line and an amber one just outside it. Pixel distances from the seam, so the fringe keeps
  // its width at every radius; it exists only with the mirrors (blend) and fades at the apex.
  let apexFade = smoothstep(0.005, 0.04, radius) * blend;
  let fringeIn = exp(-abs(seamPx - 1.6) * 1.1);
  let fringeOut = exp(-abs(seamPx - 3.4) * 1.1);
  finalRGB += (vec3<f32>(0.05, 0.12, 0.40) * fringeIn + vec3<f32>(0.40, 0.22, 0.02) * fringeOut) * apexFade;

  let topHatLuma = dot(topHat, vec3<f32>(0.299, 0.587, 0.114));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clampedUV, 0.0).r;

  // ── Idea 4: mirror-seam glint trail (reads the previous frame) ───────
  // The seam bevel is a specular glint line. As the tube turns or the pointer drags the apex, the
  // glint sweeps across the eye and leaves a short fading fan behind it. A holds the glint as state
  // (held value, frame clock, tag); it decays in real time (tau 0.3 s) and only counts when C carries
  // this shader's tag and is at most 0.5 s old, so a zero or foreign C adds nothing. Only the deficit
  // (held minus now) is drawn, in display space after ACES, so the live seam is never doubled.
  // The held profile is a wider halo of the seam (eye blur of a glint), so a fast sweep leaves a
  // continuous fan rather than a comb of separate seam copies.
  let glintNow = exp(-seamPx * 0.22) * smoothstep(0.005, 0.04, radius) * blend * (1.0 + treble * 1.2);
  let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let clk = fract(time / 8.0) * 8.0;
  let dtC = fract((clk - prevC.g) / 8.0) * 8.0;
  let tagOk = prevC.a <= -124.0 && prevC.a > -125.0;
  let histOk = tagOk && dtC <= 0.5;
  let heldGlint = select(glintNow, max(glintNow, clamp(prevC.r, 0.0, 2.0) * exp(-dtC / 0.3)), histOk);
  // Gated by the live mirror blend: the trail follows the moving glint, it does not outlive the mirrors.
  let glintTrail = clamp(heldGlint - glintNow, 0.0, 1.0) * blend;

  let outRGBA = vec4<f32>(finalRGB, topHatLuma);
  let display = acesToneMap(outRGBA.rgb) + vec3<f32>(0.80, 0.88, 1.0) * glintTrail * 0.4;
  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(clamp(display, vec3<f32>(0.0), vec3<f32>(1.0)), outRGBA.a));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(heldGlint, clk, 0.0, -124.5));
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
