// ═══════════════════════════════════════════════════════════════════
//  mouse-polarized-light-field
//  Category: interactive-mouse
//  Features: mouse-driven, interference, polarization, audio-reactive, upgraded-rgba
//  Complexity: High
//  Chunks From: chunk-library.md (hash12, hueShift)
//  Created: 2026-04-18
//  By: Agent 2C
//  Upgraded: 2026-09-21, 2026-11-20, 2026-12-07
//  Ideas: chromatic fringe dispersion (per-channel retardation density);
//         treble-driven fringe shimmer; Malus extinction; specimen optical path;
//         liquid-crystal switching lag; Michel-Levy high-order white
//  A packing: STATE (r = held retardation, g = clock = time mod 8 s, b = 0, a = tag -159.5, band (-160,-159]);
//             writeTexture = ACES display RGB, alpha = polarization phase. C (previous A) is read for the LC lag.
// ═══════════════════════════════════════════════════════════════════
//  Mouse controls polarization angle and birefringence across the
//  image. Creates interference patterns, color shifts, and moiré
//  effects as if viewing through polarizing filters. Click ripples
//  spawn transient polarization vortices.
//  Alpha channel stores polarization phase.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash12 (from gen_grid.wgsl) ═══
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// ═══ CHUNK: hueShift (from stellar-plasma.wgsl) ═══
fn hueShift(color: vec3<f32>, hue: f32) -> vec3<f32> {
  let k = vec3<f32>(0.57735, 0.57735, 0.57735);
  let cosAngle = cos(hue);
  return color * cosAngle + cross(k, color) * sin(hue) + k * dot(k, color) * (1.0 - cosAngle);
}

fn getLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;

  let treble = plasmaBuffer[0].z;

  let polarizationAngle = mix(0.0, 3.14159, u.zoom_params.x);
  let birefringence = mix(0.0, 2.0, u.zoom_params.y);
  let fringeDensity = mix(5.0, 50.0, u.zoom_params.z);
  let colorMode = u.zoom_params.w;

  // Idea 2: treble-driven fringe shimmer — high frequencies visibly
  // sparkle the fringe spacing instead of leaving it perfectly static.
  let trebleShimmer = treble * 6.0 * sin(dot(vec2<f32>(global_id.xy), vec2<f32>(0.37, 0.41)) + time * 24.0);

  let mousePos = u.zoom_config.yz;
  let mouseDown = u.zoom_config.w;

  // Polarization angle varies with mouse position
  let mousePolar = atan2(mousePos.y - 0.5, mousePos.x - 0.5);
  let baseAngle = polarizationAngle + mousePolar * 0.5;

  // Local polarization varies across screen
  let localAngle = baseAngle + uv.x * 2.0 + uv.y * 1.5;

  // Distance from mouse for localized effect
  let mouseDist = length((uv - mousePos) * vec2<f32>(aspect, 1.0));
  let mouseInfluence = smoothstep(0.5, 0.0, mouseDist);

  // Malus's law: intensity varies with cos²(2θ)
  let malus = cos(localAngle * 2.0) * cos(localAngle * 2.0);

  // ── Idea 4: specimen optical path
  // Retardation of a plate is birefringence times thickness. Darker parts of
  // the photo stand in for a thicker specimen, so the existing isochromes
  // follow the subject instead of a pure radial falloff.
  let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let luma = getLuma(baseColor);
  let specimen = mix(1.18, 0.38, clamp(luma, 0.0, 1.0));
  let retardTarget = birefringence * (1.0 + mouseInfluence * 2.0) * mouseDist * 3.14159 * specimen;

  // ── Idea 5: liquid-crystal switching lag. A polarization modulator cannot switch instantly:
  // the retardation each texel shows relaxes toward the value the pointer asks for with a
  // response time of ~0.18 s, so after a move the fringes flow and settle instead of jumping.
  // A holds the retardation as state; a still pointer converges to the target, and a missing or
  // foreign C (wrong tag, stale clock) snaps straight to it.
  let coord = vec2<i32>(global_id.xy);
  let prevC = textureLoad(dataTextureC, coord, 0);
  let clock = fract(time / 8.0) * 8.0;
  let dtA = fract((clock - prevC.g) / 8.0) * 8.0;
  let validC = prevC.a <= -159.0 && prevC.a > -160.0 && dtA > 0.0 && dtA <= 0.5;
  let retardation = select(retardTarget, mix(retardTarget, prevC.r, exp(-dtA / 0.18)), validC);
  let phase = retardation + time * 0.5;

  // Idea 1: chromatic fringe dispersion — each wavelength (channel) sees a
  // slightly different fringe spacing (not just a hue rotation), the way a
  // real birefringent film splits interference colors into rainbow edges.
  let dispersionAmt = birefringence * 0.18;
  let fringeR = cos(phase * (fringeDensity * (1.0 - dispersionAmt) + trebleShimmer) + mouseDist * 20.0);
  let fringeGc = cos(phase * (fringeDensity + trebleShimmer) + mouseDist * 20.0);
  let fringeB = cos(phase * (fringeDensity * (1.0 + dispersionAmt) + trebleShimmer) + mouseDist * 20.0);
  let dispersedFringe = vec3<f32>(
    fringeR * fringeR * 0.5 + 0.5,
    fringeGc * fringeGc * 0.5 + 0.5,
    fringeB * fringeB * 0.5 + 0.5
  );

  // Polarization-filtered colors: rotate RGB channels by different angles
  let rAngle = localAngle;
  let gAngle = localAngle + retardation * 0.3;
  let bAngle = localAngle + retardation * 0.6;

  let rFilter = cos(rAngle * 2.0) * cos(rAngle * 2.0);
  let gFilter = cos(gAngle * 2.0) * cos(gAngle * 2.0);
  let bFilter = cos(bAngle * 2.0) * cos(bAngle * 2.0);

  var filteredColor = vec3<f32>(
    baseColor.r * rFilter,
    baseColor.g * gFilter,
    baseColor.b * bFilter
  );

  // Interference color shift
  let interferenceHue = phase * 0.5 + mouseDist * 3.0;
  filteredColor = hueShift(filteredColor, interferenceHue * colorMode);

  // Moiré pattern from crossed polarizers
  let moireX = sin(uv.x * resolution.x * 0.1 + localAngle * 2.0);
  let moireY = sin(uv.y * resolution.y * 0.1 + localAngle * 2.0);
  let moire = (moireX * moireY) * 0.5 + 0.5;

  // Mix image with interference
  var finalColor = mix(filteredColor, baseColor * moire, 0.3);
  // ── Idea 6: Michel-Levy high-order white. Past the fourth order the interference colours of a
  // thick plate overlap so much that they wash out to a pale "high-order white": the fringe term
  // loses its colour and contrast as the order (retardation x density / pi) climbs.
  let fringeOrder = retardation * fringeDensity / 3.14159;
  let highOrder = smoothstep(2.0, 9.0, fringeOrder) * 0.85;
  let washedFringe = mix(dispersedFringe, vec3<f32>(0.78), highOrder);
  finalColor = finalColor + washedFringe * vec3<f32>(1.0, 0.85, 0.6) * birefringence * 0.2;

  // ── Idea 3: Malus extinction
  // The cos² term used to be computed and discarded. Crossed polarizers go
  // dark on the isogyre; a small leak keeps the field from crushing to black.
  finalColor = finalColor * mix(0.08, 1.0, malus);

  // Ripple vortices: transient polarization spirals
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let elapsed = time - ripple.z;
    if (elapsed > 0.0 && elapsed < 2.5) {
      let rPos = ripple.xy;
      let rDist = length((uv - rPos) * vec2<f32>(aspect, 1.0));
      let vortexAngle = atan2(uv.y - rPos.y, uv.x - rPos.x) + elapsed * 3.0;
      let vortex = sin(vortexAngle * 3.0 + rDist * 30.0) * exp(-elapsed * 1.0) * smoothstep(0.3, 0.0, rDist);
      finalColor = finalColor + vec3<f32>(0.5, 0.7, 1.0) * vortex * 0.5;
    }
  }

  // Mouse down creates a bright analyzer flash
  let flash = mouseDown * exp(-mouseDist * mouseDist * 100.0) * 0.5;
  finalColor = finalColor + vec3<f32>(0.9, 0.95, 1.0) * flash;

  // Alpha = polarization phase
  let alpha = clamp(fract(phase * 0.159), 0.0, 1.0);

  let display = aces(max(finalColor, vec3<f32>(0.0)));
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(dataTextureA, coord, vec4<f32>(retardation, clock, 0.0, -159.5));

  // Depth passthrough
  let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
