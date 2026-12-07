// ═══════════════════════════════════════════════════════════════════
//  Polka Wave
//  Category: image
//  Features: mouse-driven, audio-reactive, cmyk-halftone, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-08, 2026-11-02, 2026-12-07
//  Ideas: offset-print dot gain; screen grid rides the wave; crest squash; rosette eye; wet ink set-off
//  A packing: state — rgb = held per-channel ink absorption (0..1), a = -237 - 0.99*fract(t/8) (band tag + clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGB + ink-coverage alpha.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn bass_env(bass: f32, mids: f32) -> f32 {
  return 1.0 + bass * 0.4 + mids * 0.15;
}

fn aa_step(threshold: f32, value: f32, aa: f32) -> f32 {
  return smoothstep(threshold - aa, threshold + aa, value);
}

fn rot2D(a: f32) -> mat2x2<f32> {
  let c = cos(a);
  let s = sin(a);
  return mat2x2<f32>(c, -s, s, c);
}

fn acesTonemap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let mouse = u.zoom_config.yz;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let density = mix(20.0, 150.0, u.zoom_params.x);
  let amp = u.zoom_params.y * bass_env(bass, mids);
  let freq = mix(5.0, 50.0, u.zoom_params.z);
  let speed = mix(0.5, 5.0, u.zoom_params.w);
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);

  let mouse_aspect = vec2<f32>(mouse.x * aspect, mouse.y);
  let distMouse = distance(uv * vec2<f32>(aspect, 1.0), mouse_aspect);
  var clickFront = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let event = u.ripples[ri];
    let age = max(time - event.z, 0.0);
    clickFront += exp(-age * 1.8) * exp(-abs(length((uv - event.xy) * vec2<f32>(aspect, 1.0)) - age * 0.4) * 62.0);
  }
  let ripple = sin(distMouse * freq - time * speed) * amp * (1.0 + held) + clickFront;
  let invertRipple = smoothstep(0.0, 0.3, ripple * 0.5 + 0.5);

  let texColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let brightness = dot(texColor.rgb, vec3<f32>(0.299, 0.587, 0.114));

  let cmykC = 1.0 - texColor.r;
  let cmykM = 1.0 - texColor.g;
  let cmykY = 1.0 - texColor.b;
  let cmykK = 1.0 - max(max(texColor.r, texColor.g), texColor.b);

  let angles = vec4<f32>(0.2618, 0.7854, 1.3090, 1.5708);
  let channels = vec4<f32>(cmykC, cmykM, cmykY, cmykK);

  var dotAccum = vec3<f32>(0.0);
  var maskAccum = 0.0;
  var eye = 1.0;

  for (var i: i32 = 0; i < 4; i = i + 1) {
    let angle = angles[i];
    let chVal = channels[i];
    let rotGrid = rot2D(angle) * ((uv * vec2<f32>(aspect, 1.0) + vec2<f32>(0.0, invertRipple * 0.12 / density)) * density);
    let cellId = floor(rotGrid);
    let cellUv = fract(rotGrid) - 0.5;

    let centerPos = (cellId + 0.5) / density;
    let sampleUv = vec2<f32>(centerPos.x / aspect, centerPos.y);
    let sampleCol = textureSampleLevel(readTexture, u_sampler, sampleUv, 0.0);
    let sampleBright = dot(sampleCol.rgb, vec3<f32>(0.299, 0.587, 0.114));

    // ── Idea 1: crest squash — dots oval along the wave the grid is already riding
    let crest = clamp(ripple * 0.5 + 0.5, 0.0, 1.0);
    let squash = 1.0 + crest * 0.55 * amp;
    let distCell = length(vec2<f32>(cellUv.x, cellUv.y / max(squash, 1.0)));
    let gain = 1.0 + (1.0 - sampleBright) * 0.38;
    let dotRadius = sampleBright * 0.45 * bass_env(bass, mids) * gain;
    let noiseAmt = (treble * 0.05) * sin(time * 10.0 + cellId.x * 3.0 + cellId.y * 7.0);
    let rFinal = clamp(dotRadius + ripple * 0.15 * amp + noiseAmt, 0.03, 0.5);

    let aa = 0.7 / density;
    let mask = 1.0 - aa_step(rFinal, distCell, aa);
    let invertMask = mix(mask, 1.0 - mask, invertRipple);

    let inkCol = select(vec3<f32>(0.0, 1.0, 1.0), select(vec3<f32>(1.0, 0.0, 1.0), select(vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(0.0, 0.0, 0.0), i == 2), i == 1), i == 0);
    dotAccum = dotAccum + inkCol * invertMask * chVal;
    maskAccum = maskAccum + invertMask * chVal;
    eye = eye * invertMask;
  }

  let paperWhite = vec3<f32>(0.96, 0.96, 0.94);
  let rosette = sin((uv.x + uv.y) * density * 0.4 - time * speed) * sin((uv.x - uv.y) * density * 0.35 + time * speed * 0.7);
  let spectral = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + rosette * 3.0 + time);
  var halftoneRGB = paperWhite - dotAccum + spectral * (abs(rosette) * 0.07 + clickFront * 0.18);
  // ── Idea 2: rosette eye — where all four plates land, the center is paper
  let eyeHole = smoothstep(0.2, 0.62, eye);
  halftoneRGB = mix(halftoneRGB, paperWhite, eyeHole * 0.75);
  let mapped = acesTonemap(clamp(halftoneRGB, vec3<f32>(0.0), vec3<f32>(4.0)));
  let halftoneAlpha = clamp(maskAccum + brightness * 0.3 + mids * 0.1, 0.0, 1.0);

  // ── Idea 5: wet ink set-off — where the passing crest lifts a plate off a cell, its ink was still wet: the paper keeps a
  // tint of the departed ink for a moment and it lifts in real time (tau 0.15 s). A holds per-channel ink as state; only the
  // deficit (held - now) is drawn, after ACES, so a still photo stays sharp.
  let inkNow = clamp(dotAccum * (1.0 - eyeHole * 0.75), vec3<f32>(0.0), vec3<f32>(1.0));
  let prevS = textureLoad(dataTextureC, coord, 0);
  let phase = fract(time / 8.0);
  let inBand = prevS.a <= -237.0 && prevS.a > -238.0;
  let prevPhase = clamp(-237.0 - prevS.a, 0.0, 0.99) / 0.99;
  let dtS = fract(phase - prevPhase) * 8.0;
  let validS = inBand && dtS > 0.0 && dtS <= 0.5;
  let decayed = select(vec3<f32>(0.0), clamp(prevS.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * exp(-dtS / 0.15), validS);
  let heldInk = max(inkNow, decayed);
  let wet = heldInk - inkNow;
  let finalColor = vec4<f32>(mapped * (vec3<f32>(1.0) - wet * 0.35), halftoneAlpha);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(heldInk, -237.0 - 0.99 * phase));
}
