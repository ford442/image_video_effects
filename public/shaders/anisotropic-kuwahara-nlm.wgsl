// ═══════════════════════════════════════════════════════════════════
//  Anisotropic Kuwahara + Non-Local Means
//  Category: advanced-hybrid
//  Features: advanced-convolution, upgraded-rgba, depth-aware, mouse-driven
//  Complexity: Very High
//  Chunks From: anisotropic-kuwahara.wgsl, conv-non-local-means.wgsl
//  Created: 2026-04-18
//  By: Agent CB-10 — Image Processing & Artistry Enhancer
//  Upgraded: 2026-11-01, 2026-12-07
//  Ideas: NLM search window sheared along the flow; detail keeper restores grain on unique patches; wet-paint stroke relaxation (C read: last frame's stroke field held x0.8, so cursor-swirled strokes relax back like wet paint instead of snapping); canvas tooth through thin paint (linen weave shows where the paint is flat and thin)
//  A packing: raw stroke field (flowUsed.xy, |flow|, -50.5 tag); C read back AS that field (band (-51,-50] = ours)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid Approach:
//    1. Compute structure tensor and anisotropic flow direction
//    2. Apply anisotropic Kuwahara filter for painterly segmentation
//    3. Apply NLM patch-similarity denoising to the Kuwahara result
//    4. NLM importance map (alpha) highlights unique vs repetitive texture
//
//  RGBA32FLOAT EXPLOITATION:
//    RGB: NLM-enhanced painterly color
//    Alpha: Self-similarity importance — low similarity = unique brushwork
//           = high alpha. High similarity = flat region = low alpha.
//
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=WindowSize, y=Anisotropy, z=NLMStrength, w=FlowStrength

const PI: f32 = 3.14159265359;

// ═══ CHUNK: luminance (from anisotropic-kuwahara.wgsl) ═══
fn luminance(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

// ═══ CHUNK: gaussian (from anisotropic-kuwahara.wgsl) ═══
fn gaussian(x: f32, sigma: f32) -> f32 {
  return exp(-x * x / (2.0 * sigma * sigma)) / (2.506628 * sigma);
}

// ═══ CHUNK: computeStructureTensor (from anisotropic-kuwahara.wgsl) ═══
fn computeStructureTensor(uv: vec2<f32>, texelSize: vec2<f32>) -> mat2x2<f32> {
  var gx = 0.0;
  var gy = 0.0;
  let sobelX = array<f32, 9>(-1.0, 0.0, 1.0, -2.0, 0.0, 2.0, -1.0, 0.0, 1.0);
  let sobelY = array<f32, 9>(-1.0, -2.0, -1.0, 0.0, 0.0, 0.0, 1.0, 2.0, 1.0);
  var idx = 0;
  for (var dy = -1; dy <= 1; dy = dy + 1) {
    for (var dx = -1; dx <= 1; dx = dx + 1) {
      var sampleUV = uv + vec2<f32>(f32(dx), f32(dy)) * texelSize;
      var sample = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0);
      let lum = luminance(sample.rgb);
      gx = gx + lum * sobelX[idx];
      gy = gy + lum * sobelY[idx];
      idx = idx + 1;
    }
  }
  return mat2x2<f32>(gx * gx, gx * gy, gx * gy, gy * gy);
}

// ═══ CHUNK: getFlowDirection (from anisotropic-kuwahara.wgsl) ═══
fn getFlowDirection(tensor: mat2x2<f32>) -> vec2<f32> {
  let a = tensor[0][0];
  let b = tensor[0][1];
  let c = tensor[1][0];
  let d = tensor[1][1];
  let trace = a + d;
  let det = a * d - b * c;
  let disc = sqrt(max(trace * trace * 0.25 - det, 0.0));
  let lambda1 = trace * 0.5 + disc;
  let lambda2 = trace * 0.5 - disc;
  var flow: vec2<f32>;
  if (abs(b) > 0.0001) {
    flow = normalize(vec2<f32>(lambda2 - d, b));
  } else if (abs(c) > 0.0001) {
    flow = normalize(vec2<f32>(c, lambda2 - a));
  } else {
    flow = vec2<f32>(1.0, 0.0);
  }
  var anisotropy = (lambda1 - lambda2) / (lambda1 + lambda2 + 0.001);
  return flow * (0.5 + anisotropy * 0.5);
}

// ═══ CHUNK: anisotropicKuwahara (from anisotropic-kuwahara.wgsl) ═══
fn anisotropicKuwahara(uv: vec2<f32>, texelSize: vec2<f32>, flow: vec2<f32>, windowSize: f32, anisotropy: f32) -> vec3<f32> {
  let numSectors = 8;
  let sectorAngle = PI * 2.0 / f32(numSectors);
  let flowAngle = atan2(flow.y, flow.x);
  var bestColor = vec3<f32>(0.0);
  var minVariance = 1e10;
  for (var sector = 0; sector < numSectors; sector = sector + 1) {
    let sectorStartAngle = flowAngle + f32(sector) * sectorAngle;
    var colorSum = vec3<f32>(0.0);
    var colorSqSum = vec3<f32>(0.0);
    var weightSum = 0.0;
    let samples = i32(windowSize * 4.0);
    for (var i = 0; i < samples; i = i + 1) {
      let t = f32(i) / f32(samples);
      let r = (t * 0.8 + 0.2) * windowSize;
      let angle = sectorStartAngle + (t - 0.5) * sectorAngle * 0.8;
      let stretch = 1.0 + anisotropy;
      let sampleOffset = vec2<f32>(
        cos(angle) * r,
        sin(angle) * r * (1.0 / stretch)
      );
      var sampleUV = uv + sampleOffset * texelSize * 3.0;
      var sample = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
      let weight = gaussian(t, 0.4);
      colorSum = colorSum + sample.rgb * weight;
      colorSqSum = colorSqSum + sample.rgb * sample.rgb * weight;
      weightSum = weightSum + weight;
    }
    if (weightSum > 0.0) {
      let mean = colorSum / weightSum;
      let meanSq = colorSqSum / weightSum;
      let variance = dot(meanSq - mean * mean, vec3<f32>(0.333));
      if (variance < minVariance) {
        minVariance = variance;
        bestColor = mean;
      }
    }
  }
  return bestColor;
}

// ═══ CHUNK: patchDistance (from conv-non-local-means.wgsl) ═══
fn patchDistance(uv1: vec2<f32>, uv2: vec2<f32>, patchRadius: i32, pixelSize: vec2<f32>) -> f32 {
    var dist = 0.0;
    for (var dy = -patchRadius; dy <= patchRadius; dy++) {
        for (var dx = -patchRadius; dx <= patchRadius; dx++) {
            let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
            let p1 = textureSampleLevel(readTexture, u_sampler, uv1 + offset, 0.0).rgb;
            let p2 = textureSampleLevel(readTexture, u_sampler, uv2 + offset, 0.0).rgb;
            let diff = p1 - p2;
            dist += dot(diff, diff);
        }
    }
    return dist;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let size = vec2<u32>(u32(u.config.z), u32(u.config.w));
  let coord = gid.xy;
  if (coord.x >= size.x || coord.y >= size.y) { return; }

  var uv = vec2<f32>(f32(coord.x), f32(coord.y)) / vec2<f32>(f32(size.x), f32(size.y));
  let texelSize = 1.0 / vec2<f32>(f32(size.x), f32(size.y));
  let time = u.config.x;

  // Parameters
  let windowSize = mix(2.0, 8.0, u.zoom_params.x);
  var anisotropy = mix(0.0, 2.0, u.zoom_params.y);
  let nlmStrength = mix(0.0, 1.0, u.zoom_params.z);
  let flowStrength = mix(0.0, 1.0, u.zoom_params.w);

  // Compute structure tensor
  let tensor = computeStructureTensor(uv, texelSize);
  var flow = getFlowDirection(tensor);

  // Mouse interaction - create vortex in flow field
  var mouse = vec2<f32>(u.zoom_config.y, u.zoom_config.z);
  let toMouse = uv - mouse;
  let mouseDist = length(toMouse);
  let mouseInfluence = 0.15;
  if (mouseDist < mouseInfluence && mouseDist > 0.001) {
    let vortexStrength = (1.0 - mouseDist / mouseInfluence) * flowStrength;
    let perpendicular = vec2<f32>(-toMouse.y, toMouse.x) / mouseDist;
    flow = mix(flow, perpendicular, vortexStrength);
  }

  // Ripple disturbance in flow
  for (var i = 0; i < 50; i = i + 1) {
    let ripple = u.ripples[i];
    if (ripple.z > 0.0) {
      let rippleAge = time - ripple.z;
      if (rippleAge > 0.0 && rippleAge < 2.0) {
        let toRipple = uv - ripple.xy;
        let dist = length(toRipple);
        if (dist < 0.1 && dist > 0.001) {
          let rotStrength = (1.0 - rippleAge / 2.0) * (1.0 - dist / 0.1);
          let rotated = vec2<f32>(-toRipple.y, toRipple.x) / dist;
          flow = mix(flow, rotated, rotStrength * 0.5);
        }
      }
    }
  }

  // ── Idea 3: wet-paint stroke relaxation (THE READ) ───────────────
  // Painted video needs coherent strokes. C is last frame's stroke field (A = flowUsed.xy, |flow|,
  // tag -50.5) — read as a FIELD, never as colour. Stroke directions are axes, so the old one is
  // flipped to agree with this frame's, then held x0.8: strokes the cursor vortex or a ripple swirled
  // relax back to the image's own structure over a few frames, like wet paint, instead of snapping.
  // A still photo + still cursor converges to HEAD's field (fixed point), so nothing is carried; a zero
  // C or another effect's C (tag outside (-51,-50]) falls back to this frame's field.
  let cCoord = clamp(vec2<i32>(coord), vec2<i32>(0), vec2<i32>(size) - vec2<i32>(1));
  let prevField = textureLoad(dataTextureC, cCoord, 0);
  if (prevField.w < -50.0 && prevField.w > -51.0) {
    var fPrev = prevField.xy;
    if (dot(fPrev, flow) < 0.0) { fPrev = -fPrev; }
    flow = mix(flow, fPrev, 0.8);
  }

  // Apply anisotropic Kuwahara filter
  let paintedColor = anisotropicKuwahara(uv, texelSize, flow, windowSize, anisotropy);

  // === NLM ENHANCEMENT ===
  // Apply patch-similarity denoising to the painted result
  let patchRadius = i32(mix(1.0, 2.0, nlmStrength));
  let searchRadius = i32(mix(2.0, 5.0, nlmStrength));
  let hParam = mix(0.05, 0.2, nlmStrength * nlmStrength);

  var accumColor = vec3<f32>(0.0);
  var accumWeight = 0.0;
  var similaritySum = 0.0;
  // Idea 1 — stroke-aligned search: neighbours are drawn from an ellipse long along the flow
  let flowLen = max(length(flow), 1e-4);
  let fdir = flow / flowLen;
  let fperp = vec2<f32>(-fdir.y, fdir.x);
  let shear = mix(1.0, 1.7, clamp((flowLen - 0.5) * 2.0, 0.0, 1.0));

  let maxSearch = min(searchRadius, 5);

  for (var dy = -maxSearch; dy <= maxSearch; dy++) {
    for (var dx = -maxSearch; dx <= maxSearch; dx++) {
      if (dx == 0 && dy == 0) { continue; }
      let rawOff = vec2<f32>(f32(dx), f32(dy));
      let offset = (fdir * rawOff.x * shear + fperp * rawOff.y / shear) * texelSize;
      let neighborUV = uv + offset;
      let pd = patchDistance(uv, neighborUV, patchRadius, texelSize);
      let weight = exp(-pd / hParam);
      let neighborColor = textureSampleLevel(readTexture, u_sampler, neighborUV, 0.0).rgb;
      accumColor += neighborColor * weight;
      accumWeight += weight;
      similaritySum += weight;
    }
  }

  // Self-weight
  accumColor += paintedColor;
  accumWeight += 1.0;
  similaritySum += 1.0;

  var nlmResult = paintedColor;
  if (accumWeight > 0.001) {
    nlmResult = accumColor / accumWeight;
  }

  // Blend Kuwahara with NLM based on strength
  var finalColor = mix(paintedColor, nlmResult, nlmStrength);

  // Edge enhancement from original
  let originalColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let edgeEnhance = (originalColor - paintedColor) * 0.5;
  finalColor = finalColor + edgeEnhance * 0.2 * (1.0 - nlmStrength);

  // Idea 2 — detail keeper: patches that match nothing nearby are brushwork, not noise
  let importanceKeep = clamp(1.0 - similaritySum / (f32(maxSearch * maxSearch * 4) + 1.0), 0.0, 1.0);
  finalColor = finalColor + (originalColor - finalColor) * importanceKeep * nlmStrength * 0.35;

  // Brush stroke texture based on flow
  let strokeFreq = 30.0;
  let strokeNoise = sin(dot(uv * strokeFreq, flow * 10.0 + vec2<f32>(time * 0.5)));
  let strokeTexture = strokeNoise * 0.02;
  finalColor = finalColor + vec3<f32>(strokeTexture);

  // Saturation boost for painterly look
  let gray = dot(finalColor, vec3<f32>(0.299, 0.587, 0.114));
  finalColor = mix(vec3<f32>(gray), finalColor, 1.2);

  // Self-similarity importance map
  let totalPatches = f32(maxSearch * maxSearch * 4) + 1.0;
  let avgSimilarity = similaritySum / totalPatches;
  let importance = 1.0 - avgSimilarity;

  // ── Idea 4: canvas tooth through thin paint ──────────────────────
  // A linen plain weave (two crossed, slightly wandering thread sines, ~3.3 px pitch) shows where
  // the paint is thin: flat, self-similar patches (high NLM similarity). Unique brushwork covers it.
  let wp = vec2<f32>(coord);
  let weave = sin(wp.x * 1.9 + 0.7 * sin(wp.y * 0.23)) * sin(wp.y * 1.9 + 0.7 * sin(wp.x * 0.19));
  let thinPaint = smoothstep(0.35, 0.85, avgSimilarity);
  finalColor = finalColor * (1.0 + 0.045 * weave * thinPaint);

  finalColor = clamp(finalColor, vec3<f32>(0.0), vec3<f32>(1.0));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let luma = dot(finalColor, vec3<f32>(0.299, 0.587, 0.114));
  let alpha = mix(0.7, 1.0, luma) * (0.5 + 0.5 * importance);
  let finalAlpha = mix(alpha * 0.8, alpha, depth);

  textureStore(writeTexture, vec2<i32>(coord), vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, vec2<i32>(coord), vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(coord), vec4<f32>(flow, length(flow), -50.5));
}
