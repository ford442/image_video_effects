// ═══════════════════════════════════════════════════════════════════
//  Spectral Mesh
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-16, 2026-11-15, 2026-12-07
//  Ideas: junction beads at wire crossings; grating fringe along the wire normal; edge-weighted wire gauge; recessed cell faces; wire phosphor persistence; strain-tuned grating redshift
//  A packing: A stores (held line, triLine, pull, -223 - 0.99*fract(t/8)) — r is the wire emission held with real-time decay,
//             a is the band (-224,-223] tag + frame clock. C (previous A) is read at the same texel as that state, never as color.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let a = vec3<f32>(2.51, 2.51, 2.51);
  let b = vec3<f32>(0.03, 0.03, 0.03);
  let c = vec3<f32>(2.43, 2.43, 2.43);
  let d = vec3<f32>(0.59, 0.59, 0.59);
  let e = vec3<f32>(0.14, 0.14, 0.14);
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn spectralWavelength(t: f32) -> vec3<f32> {
  let wave = 380.0 + t * 400.0;
  var rgb = vec3<f32>(0.0);
  if (wave < 440.0) {
    rgb = vec3<f32>(-(wave - 440.0) / 60.0, 0.0, 1.0);
  } else if (wave < 490.0) {
    rgb = vec3<f32>(0.0, (wave - 440.0) / 50.0, 1.0);
  } else if (wave < 510.0) {
    rgb = vec3<f32>(0.0, 1.0, -(wave - 510.0) / 20.0);
  } else if (wave < 580.0) {
    rgb = vec3<f32>((wave - 510.0) / 70.0, 1.0, 0.0);
  } else if (wave < 645.0) {
    rgb = vec3<f32>(1.0, -(wave - 645.0) / 65.0, 0.0);
  } else {
    rgb = vec3<f32>(1.0, 0.0, 0.0);
  }
  return clamp(rgb, vec3<f32>(0.0), vec3<f32>(1.0));
}

fn imageGradient(uv: vec2<f32>, tex: texture_2d<f32>, samp: sampler) -> f32 {
  let eps = 0.002;
  let gx = textureSampleLevel(tex, samp, uv + vec2<f32>(eps, 0.0), 0.0).rgb
         - textureSampleLevel(tex, samp, uv - vec2<f32>(eps, 0.0), 0.0).rgb;
  let gy = textureSampleLevel(tex, samp, uv + vec2<f32>(0.0, eps), 0.0).rgb
         - textureSampleLevel(tex, samp, uv - vec2<f32>(0.0, eps), 0.0).rgb;
  return length(gx) + length(gy);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
    return;
  }

  let uv = vec2<f32>(gid.xy) / dims;
  let mouse = u.zoom_config.yz;
  let time = u.config.x;
  let aspect = dims.x / dims.y;
  let audio = plasmaBuffer[0].xyz;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let densityBase = 6.0 + u.zoom_params.x * 82.0;
  let displacementStrength = u.zoom_params.y * 0.08;
  let mouseRadius = max(0.02, u.zoom_params.z * 0.7);
  let colorShift = u.zoom_params.w;

  let gradMag = imageGradient(uv, readTexture, u_sampler);
  let adaptiveDensity = densityBase * (1.0 + gradMag * 2.5 + audio.x * 0.8);

  let centered = (uv - mouse) * vec2<f32>(aspect, 1.0);
  let dist = length(centered);
  let pull = 1.0 - smoothstep(0.0, mouseRadius, dist);

  let attract = (mouse - uv) * pull * 0.06 * (1.0 + audio.y * 0.6);
  let wobble = vec2<f32>(
    sin(uv.y * adaptiveDensity + time * (0.8 + audio.x * 2.0)),
    cos(uv.x * adaptiveDensity * 1.2 - time * (1.1 + audio.y * 1.6))
  ) * displacementStrength * pull;
  let sampleUV = clamp(uv + wobble + attract, vec2<f32>(0.0), vec2<f32>(1.0));

  let foreshorten = 1.0 - depth * 0.35;
  let gridUV = sampleUV * adaptiveDensity * foreshorten;
  let grid = abs(fract(gridUV) - 0.5);
  // ── Idea 1: edge-weighted wire gauge ───────────────────────────
  // gradMag already drives density. The wire thickens on the same edges.
  let lineWidth = (0.03 + audio.z * 0.015) * (1.0 + clamp(gradMag * 0.65, 0.0, 1.2));
  let line = 1.0 - smoothstep(0.0, lineWidth, min(grid.x, grid.y));
  let diagonal = 1.0 - smoothstep(lineWidth, lineWidth * 2.75, abs(grid.x - grid.y));

  let triA = 1.0 - smoothstep(0.0, lineWidth, abs(grid.x + grid.y - 0.5));
  let triB = 1.0 - smoothstep(0.0, lineWidth, abs(grid.x + grid.y - 1.5));
  let triLine = max(triA, triB);

  let baseColor = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
  // ── Idea 6: strain-tuned grating redshift ──────────────────────
  // Where the pointer pulls and stretches the mesh, the grating period grows and the diffracted
  // colour slides toward longer wavelengths (relative shift, only inside the pull zone).
  let strain = pull * u.zoom_params.y * 0.12;
  let waveParam = colorShift + sampleUV.x * 0.5 + time * 0.04 + audio.y * 0.2 + gradMag + strain;
  let spectral = spectralWavelength(fract(waveParam));

  let glow = line * (0.12 + 0.28 * audio.z) + triLine * (0.06 + 0.14 * audio.x);
  let sss = diagonal * (0.08 + 0.18 * pull);
  var finalColor = mix(baseColor, spectral, line * 0.35 + triLine * 0.18);
  finalColor = finalColor + spectral * (glow + sss);

  let bloom = glow * glow * vec3<f32>(0.45, 0.55, 0.75);
  finalColor = finalColor + bloom;

  // Idea 1 — junction beads where the two wire axes cross.
  let junction = (1.0 - smoothstep(0.0, lineWidth * 1.4, grid.x))
               * (1.0 - smoothstep(0.0, lineWidth * 1.4, grid.y));
  finalColor += spectral * junction * (0.55 + audio.y * 0.35);

  // Idea 2 — grating fringe: R and B leave the wire along its normal.
  let wireNormal = select(vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), grid.x < grid.y);
  let fringePx = (0.0015 + audio.z * 0.002) * line;
  let fringeR = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV + wireNormal * fringePx, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let fringeB = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV - wireNormal * fringePx, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  finalColor = mix(finalColor, vec3<f32>(fringeR, baseColor.g, fringeB), line * 0.45);

  // ── Idea 2: recessed cell faces ────────────────────────────────
  // The interior of the cell sits below the wire. Wires and triangle
  // edges stay at full brightness.
  let face = smoothstep(lineWidth, max(lineWidth + 0.04, 0.28), min(grid.x, grid.y));
  finalColor = finalColor * mix(1.0, 0.78, face * (1.0 - max(line, triLine)));

  finalColor = acesFilm(finalColor * 1.08);

  let meshDensity = clamp((line + triLine + diagonal) * 0.5, 0.0, 1.0);
  let spectralIntensity = clamp(length(spectral), 0.0, 1.0);
  let finalAlpha = clamp(meshDensity * spectralIntensity * depth * 2.2, 0.12, 0.94);

  let depthOut = clamp(mix(depth, 0.20 + line * 0.75 + pull * 0.15, 0.28), 0.0, 1.0);

  // ── Idea 5: wire phosphor persistence ──────────────────────────
  // The wires are the emissive layer. Each texel holds its wire emission and lets it decay in real
  // time (tau 0.12 s); only the deficit (held - now) is drawn, in the wire's own spectral colour,
  // after ACES, so wobbling/pulled wires leave a short afterglow and a still mesh is unchanged.
  let coordC = vec2<i32>(gid.xy);
  let prevS = textureLoad(dataTextureC, coordC, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -223.0 && prevS.a > -224.0;
  let prevClock = clamp(-223.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let decayedLine = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.12), inBand && dtS <= 0.5);
  let heldLine = max(line, decayedLine);
  let wireTrail = clamp(heldLine - line, 0.0, 1.0) * 0.25;
  finalColor = min(finalColor + spectral * wireTrail, vec3<f32>(1.0));

  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depthOut, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(heldLine, triLine, pull, -223.0 - 0.99 * (clock / 8.0)));
}
