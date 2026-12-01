// ═══════════════════════════════════════════════════════════════════
//  Analog Film Degrade
//  Category: image
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-06, 2026-11-15, 2026-11-30
//  Ideas: per-channel grain; continuous gate-weave hairlines; C print-through; density-weighted grain (§12.2A); halation (§12.2A); stalled-gate burn-through under the held pointer (melt warp, blister/char ring, white-hot lamp hole growing as sqrt(hold)); 24 fps lamp flicker with a breathing vignette (rides Fade)
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn hash11(p: f32) -> f32 {
  return fract(sin(p * 12.9898) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }

  let coords = vec2<i32>(gid.xy);
  // Rescue: HEAD sampled at the texel corner (gid / res), a half-texel-shifted 2x2 blend.
  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let grainIntensity = u.zoom_params.x * (1.0 + treble * 0.45);
  let fadeAmount = u.zoom_params.y;
  let scratchFreq = u.zoom_params.z;
  let vignetteStrength = u.zoom_params.w;

  // ── Idea 3: stalled-gate burn-through (pointer, held) ────────────────
  // Holding the press stalls the film in the gate and the lamp burns the frame. The burn
  // is pinned where the press began (the newest click's uv; its startTime gives the hold
  // age), grows as sqrt(age), and has a wobbly lamp-heat edge. Without a fresh click
  // (non-interactive mode) it sits under the cursor at a fixed mid-size. Release => the
  // projector runs on and the burn is gone (C print-through leaves a brief ghost).
  let held = u.zoom_config.w > 0.5;
  let aspect = res.x / max(res.y, 1.0);
  var burnCenter = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  var burnAge = 1.2;
  let rippleN = min(u32(u.config.y), 50u);
  if (rippleN > 0u) {
    let newest = u.ripples[rippleN - 1u];
    let age = time - newest.z;
    if (age >= 0.0 && age < 30.0 && length(newest.xy - burnCenter) < 0.5) {
      burnCenter = newest.xy;
      burnAge = age;
    }
  }
  let bVec = (uv - burnCenter) * vec2<f32>(aspect, 1.0);
  let bDist = length(bVec);
  let bAng = atan2(bVec.y, bVec.x);
  let bEdge = 1.0 + 0.16 * sin(bAng * 5.0 + burnCenter.x * 17.0) + 0.08 * sin(bAng * 11.0 - time * 0.7);
  let burnR = min(0.015 + 0.10 * sqrt(burnAge), 0.24) * bEdge;
  let rn = select(99.0, bDist / burnR, held);
  // Emulsion melt: ahead of the front the picture is stretched outward, away from the hole.
  let meltW = smoothstep(1.9, 1.0, rn) * smoothstep(0.45, 0.9, rn);
  let meltDir = bVec / max(bDist, 1e-4);
  let srcUV = clamp(uv - meltDir * vec2<f32>(1.0 / aspect, 1.0) * meltW * burnR * 0.22, vec2<f32>(0.0), vec2<f32>(1.0));

  let src = textureSampleLevel(readTexture, u_sampler, srcUV, 0.0);
  var rgb = src.rgb;

  let grainSeed = uv * vec2<f32>(512.0, 480.0) + vec2<f32>(time * 11.0, time * 7.3);
  let gR = (hash21(grainSeed) - 0.5);
  let gG = (hash21(grainSeed * vec2<f32>(1.17, 0.91) + vec2<f32>(17.1, 9.3)) - 0.5);
  let gB = (hash21(grainSeed * vec2<f32>(0.83, 1.29) + vec2<f32>(3.7, 28.4)) - 0.5);
  // ── Idea 1: density-weighted grain (§12.2A) ─────────────────────
  // The flat hash stays. Midtones take the full grain; clear base and
  // dense black take a quarter. Grain Intensity is still the amplitude.
  let srcLuma = clamp(dot(src.rgb, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
  let density = sqrt(max(srcLuma * (1.0 - srcLuma), 0.0)) * 2.0;
  rgb += vec3<f32>(gR, gG, gB) * grainIntensity * mix(0.25, 1.0, density);

  let weave = sin(uv.y * (res.y * 0.55) + time * 2.4) * 0.0018 * scratchFreq;
  let weaveUV = clamp(uv + vec2<f32>(weave, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
  let weaveSample = textureSampleLevel(readTexture, u_sampler, weaveUV, 0.0).rgb;
  rgb = mix(rgb, weaveSample, 0.12 * scratchFreq * (0.4 + treble * 0.6));

  let lineId = uv.x * 90.0 + sin(time * 0.37) * 4.0;
  let hair = smoothstep(0.992, 1.0, hash11(lineId)) * scratchFreq;
  let hairBright = hash11(uv.y * 200.0 + time * 0.11) * 0.35;
  rgb += vec3<f32>(hair * hairBright);

  let dust = hash21(uv * 280.0 + vec2<f32>(time * 0.05, 2.2));
  rgb += vec3<f32>(select(0.0, dust * 0.25, dust < scratchFreq * 0.006));

  // ── Idea 2: halation (§12.2A) ───────────────────────────────────
  // Light that clears the emulsion bounces off the base into the red
  // layer. The core is bleached toward luma. Amount rides Fade.
  let hr = 3.0 / max(res, vec2<f32>(1.0));
  var hal = 0.0;
  for (var k = 0; k < 4; k = k + 1) {
    let o = vec2<f32>(f32(k & 1) * 2.0 - 1.0, f32(k >> 1) * 2.0 - 1.0) * hr;
    let tuv = clamp(uv + o, vec2<f32>(0.0), vec2<f32>(1.0));
    let tap = textureSampleLevel(readTexture, u_sampler, tuv, 0.0).rgb;
    hal += max(dot(tap, vec3<f32>(0.299, 0.587, 0.114)) - 0.85, 0.0);
  }
  hal *= 0.25 * (0.4 + 0.6 * fadeAmount);
  rgb += hal * vec3<f32>(1.0, 0.35, 0.10);
  rgb = mix(rgb, vec3<f32>(srcLuma), clamp(hal * 0.5, 0.0, 0.5));

  let luma = dot(rgb, vec3<f32>(0.299, 0.587, 0.114));
  let sepia = vec3<f32>(luma * 1.2, luma * 0.9, luma * 0.6);
  rgb = mix(rgb, sepia, fadeAmount * 0.5);
  rgb = mix(rgb, vec3<f32>(luma), fadeAmount * 0.3);
  rgb = mix(rgb, rgb * 0.6, bass * 0.15 * fadeAmount);

  let prev = textureLoad(dataTextureC, coords, 0);
  rgb = mix(rgb, prev.rgb, 0.10 * fadeAmount);

  // Idea 3 (cont.): char ring with blisters, then the white-hot hole showing the lamp.
  var burnMask = 0.0;
  if (held) {
    let cellP = uv * vec2<f32>(aspect, 1.0) / max(burnR * 0.2, 1e-3);
    let cellId = floor(cellP);
    let cellF = fract(cellP) - 0.5;
    let bubR = 0.18 + 0.22 * hash21(cellId + vec2<f32>(7.0, 3.0));
    let bub = smoothstep(bubR, bubR - 0.08, length(cellF)) * smoothstep(1.3, 0.95, rn) * smoothstep(0.7, 0.9, rn);
    let charW = smoothstep(1.08, 0.9, rn);
    let scorch = smoothstep(1.35, 1.0, rn) * 0.6;
    rgb = mix(rgb, rgb * vec3<f32>(1.0, 0.62, 0.28), scorch);                  // amber scorch ahead of the char
    rgb = mix(rgb, vec3<f32>(0.08, 0.035, 0.015), charW * (1.0 - smoothstep(0.6, 0.95, rn)) * 0.85); // black char inside the ring
    rgb = mix(rgb, rgb * vec3<f32>(0.75, 0.45, 0.2), charW * smoothstep(0.6, 0.95, rn) * 0.7);
    rgb += bub * vec3<f32>(0.55, 0.42, 0.22);                                    // blister domes catch the lamp
    let holeOpen = smoothstep(0.15, 0.7, burnAge);
    let hole = smoothstep(0.62, 0.48, rn) * holeOpen;
    rgb = mix(rgb, vec3<f32>(1.55, 1.42, 1.2) * (1.0 + 0.15 * treble), hole);   // lamp through the gate
    burnMask = max(hole, max(charW, bub * 0.6));
  }

  // ── Idea 4: lamp flicker (24 fps projector) ───────────────────────────
  // One exposure value per projected frame plus a breathing light field (the vignette
  // radius moves with it). Amplitude rides Fade Amount: an old print in an old projector.
  let projFrame = floor(time * 24.0);
  let flick = hash11(projFrame * 0.731 + 3.1) - 0.5;
  rgb *= 1.0 + flick * 0.16 * fadeAmount;
  let breathe = flick * 0.05 * fadeAmount;

  let centerDist = length(uv - vec2<f32>(0.5));
  let vignette = smoothstep(0.5 + breathe, 0.5 - vignetteStrength * 0.5 + breathe, centerDist);
  rgb *= vignette;

  let display = acesToneMap(clamp(rgb, vec3<f32>(0.0), vec3<f32>(1.4)));
  let damage = clamp(abs(gR) * density + (1.0 - vignette) + hair + hal * 0.3 + burnMask, 0.0, 1.0);
  let alpha = clamp(src.a * (1.0 - damage * 0.45) + treble * 0.08, 0.0, 1.0);
  let outCol = vec4<f32>(display, alpha);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coords, outCol);
  textureStore(dataTextureA, coords, outCol);
  textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
