// ═══════════════════════════════════════════════════════════════════
//  Blueprint Reveal
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-04, 2026-10-27, 2026-12-28
//  Ideas: dashed hidden lines on far depth; bold contour vs thin construction pen weights; cyanotype toning as the reveal fades; major grid; registration mark
//  Ideas (2026-12-28): revision cloud round the reveal; section lining on dark masses; fold creases
//  A packing: raw fields (revealMask, 0, 0, alpha) — C.r is read back exactly as the ink mask
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"


fn bass_env(bass: f32, mids: f32) -> f32 {
  return 1.0 + bass * 0.3 + mids * 0.1;
}

fn sample_luma(uv: vec2<f32>) -> f32 {
    let safe_uv = clamp(uv, vec2<f32>(0.001, 0.001), vec2<f32>(0.999, 0.999));
    return dot(textureSampleLevel(readTexture, u_sampler, safe_uv, 0.0).rgb, vec3<f32>(0.33333334));
}

// Returns the Sobel gradient (gx, gy); its length is the edge strength and
// its perpendicular is the direction the pen travels along the edge.
fn sobel(uv: vec2<f32>, res: vec2<f32>) -> vec2<f32> {
    let x = 1.0 / res.x;
    let y = 1.0 / res.y;
    let tl = sample_luma(uv + vec2<f32>(-x, -y));
    let t  = sample_luma(uv + vec2<f32>(0.0, -y));
    let tr = sample_luma(uv + vec2<f32>(x, -y));
    let l  = sample_luma(uv + vec2<f32>(-x, 0.0));
    let r  = sample_luma(uv + vec2<f32>(x, 0.0));
    let bl = sample_luma(uv + vec2<f32>(-x, y));
    let b  = sample_luma(uv + vec2<f32>(0.0, y));
    let br = sample_luma(uv + vec2<f32>(x, y));
    let gx = tl * -1.0 + tr + l * -2.0 + r * 2.0 + bl * -1.0 + br;
    let gy = tl * -1.0 + t * -2.0 + tr * -1.0 + bl + b * 2.0 + br;
    return vec2<f32>(gx, gy);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let resolution = u.config.zw;
    let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
    let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let time = u.config.x;
    let rawMouse = u.zoom_config.yz;
    let aspect = resolution.x / resolution.y;

    // Raw pointer: the old extraBuffer[133..138] spring never persisted (the
    // host re-uploads the whole extraBuffer every frame), so it was a no-op.
    let mousePos = rawMouse;
    let coord = vec2<i32>(global_id.xy);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let edgeStrength = mix(0.5, 5.0, u.zoom_params.x) * (1.0 + bass * 0.25);
    let gridOpacity = u.zoom_params.y * (1.0 + mids * 0.2);
    let radius = mix(0.05, 0.6, u.zoom_params.z) * (1.0 + bass * 0.08);
    let softness = mix(0.01, 0.3, u.zoom_params.w);

    let distVec = (uv - mousePos) * vec2<f32>(aspect, 1.0);
    let dist = length(distVec);
    let revealMask = 1.0 - smoothstep(radius, radius + softness, dist);

    // Click-seeded ink blooms become durable through the existing raw mask
    // feedback. Ripple positions are already normalized canvas UVs.
    var clickInk = 0.0;
    var clickRing = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i++) {
      let rp = u.ripples[i];
      let age = time - rp.z;
      let safeAge = max(age, 0.0);
      let live = step(0.0, age) * (1.0 - step(2.0, age));
      let clickDist = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
      let bloomRadius = 0.025 + safeAge * 0.18;
      let bloom = (1.0 - smoothstep(bloomRadius, bloomRadius + softness * 0.35 + 0.01, clickDist)) * exp(-safeAge * 0.55) * live;
      let ring = (1.0 - smoothstep(0.008, 0.035, abs(clickDist - bloomRadius))) * exp(-safeAge * 1.2) * live;
      clickInk = max(clickInk, bloom);
      clickRing = max(clickRing, ring);
    }

    // Temporal ink dissolve: previous reveal state bleeds outward
    let history = textureLoad(dataTextureC, coord, 0);
    let inkDecay = 0.92 + softness * 0.05;
    let prevReveal = history.r;
    let temporalMask = max(max(revealMask, clickInk), prevReveal * inkDecay);

    // The pen keeps its texel-corner taps: their slight blur holds photo grain off the sheet.
    let grad = sobel(uv - 0.5 / resolution, resolution);
    let edgeVal = clamp(length(grad) * edgeStrength, 0.0, 1.5);
    // Only plasmaBuffer[0] is uploaded; tiles pick one of the three bands.
    let tileBin = (u32(floor(uv.x * 4.0)) + u32(floor(uv.y * 4.0)) * 3u) % 3u;
    let fftInk = select(select(treble, mids, tileBin == 1u), bass, tileBin == 0u);

    // Idea 2: two pen weights. Strong edges are inked as a bold contour, weak
    // ones as a thin, paler construction line, instead of a linear gray ramp.
    let boldPen = smoothstep(0.55, 0.75, edgeVal);
    let thinPen = smoothstep(0.12, 0.28, edgeVal) * (1.0 - boldPen);
    // Idea 1: hidden lines. Edges on far depth are drawn dashed, as in a
    // technical drawing; dashes run along the edge tangent (~12 px period).
    let tangent = select(vec2<f32>(1.0, 0.0), normalize(vec2<f32>(-grad.y, grad.x)), length(grad) > 0.0001);
    let along = dot(uv * resolution, tangent) / 12.0;
    let dash = smoothstep(0.38, 0.46, fract(along)) * (1.0 - smoothstep(0.92, 0.98, fract(along)));
    let hidden = 1.0 - smoothstep(0.22, 0.38, depth);
    let lineInk = (boldPen * 1.0 + thinPen * 0.45) * mix(1.0, dash * 0.8, hidden);
    let penColor = mix(vec3<f32>(0.62, 0.80, 1.0), vec3<f32>(0.80, 0.92, 1.0), boldPen);
    var blueprint = vec3<f32>(0.04, 0.09, 0.34) + penColor * lineInk * 1.25 * (1.0 + treble * 0.20 + fftInk * 0.16);

    // Depth-based hatch density: foreground hatches are finer
    let depthHatch = mix(20.0, 60.0, depth);
    let gridSize = depthHatch * (1.0 + mids * 0.12);
    let gridLineX = smoothstep(0.9, 0.95, sin(uv.x * gridSize * aspect * 3.14159));
    let gridLineY = smoothstep(0.9, 0.95, sin(uv.y * gridSize * 3.14159));
    let grid = max(gridLineX, gridLineY) * gridOpacity * (0.25 + bass * 0.08);
    blueprint += vec3<f32>(grid);
    // ── Idea: major grid — every fifth line of the same grid is heavier.
    let majorX = smoothstep(0.97, 0.995, sin(uv.x * gridSize * aspect * 3.14159 * 0.2));
    let majorY = smoothstep(0.97, 0.995, sin(uv.y * gridSize * 3.14159 * 0.2));
    blueprint += vec3<f32>(max(majorX, majorY) * gridOpacity * (0.55 + bass * 0.06));

    // ── Idea (2026-12-28): section lining. Dark masses are filled with 45-degree lines;
    // neighbouring depth bands slant opposite ways, the rule for telling touching parts apart.
    let massLuma = dot(textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
    let mass = 1.0 - smoothstep(0.24, 0.36, massLuma);
    let slant = select(-1.0, 1.0, (i32(floor(depth * 5.0)) & 1) == 0);
    let sheetPx = vec2<f32>(global_id.xy) + 0.5;
    let hatchPitch = max(resolution.y / 110.0, 5.0);
    let hatchPhase = (sheetPx.x + sheetPx.y * slant) * 0.70710678 / hatchPitch;
    let hatchDist = abs(fract(hatchPhase) - 0.5) * hatchPitch;
    let hatch = (1.0 - smoothstep(0.35, 1.25, hatchDist)) * mass * (1.0 - max(boldPen, thinPen));
    blueprint += vec3<f32>(0.50, 0.68, 0.95) * hatch * gridOpacity * 0.8;

    // ── Idea (2026-12-28): fold creases. The sheet was folded into eighths: the blue is worn
    // pale along the folds, most of all where two folds cross.
    let foldX = abs(fract(uv.x * 4.0 + 0.5) - 0.5) / 4.0 * aspect + (1.0 - step(0.125, uv.x) * step(uv.x, 0.875));
    let foldY = abs(uv.y - 0.5);
    let wearNoise = 0.6 + 0.4 * sin(uv.x * 61.0 + 2.0 * sin(uv.y * 47.0)) * sin(uv.y * 53.0 + 2.0 * sin(uv.x * 39.0));
    let creaseX = exp(-foldX * 240.0) + exp(-foldX * 40.0) * 0.35;
    let creaseY = exp(-foldY * 240.0) + exp(-foldY * 40.0) * 0.35;
    let crossing = exp(-length(vec2<f32>(foldX, foldY)) * 60.0);
    let wear = clamp((max(creaseX, creaseY) * 0.60 + crossing * 0.45) * wearNoise, 0.0, 0.7);
    blueprint = mix(blueprint, vec3<f32>(0.42, 0.52, 0.70), wear);

    // Audio surge: bass creates ink ripples from mouse
    let surgePhase = dist * 20.0 - bass * 3.0;
    let surge = smoothstep(0.8, 1.0, sin(surgePhase)) * bass * 0.15;
    blueprint += vec3<f32>(0.5, 0.7, 1.0) * (surge + clickRing * (0.25 + fftInk * 0.15));

    // Idea 3: cyanotype toning. As the ink mask fades back toward blueprint,
    // the revealed photo first develops into a Prussian-blue print of itself.
    let live = max(revealMask, clickInk);
    // ── Idea: registration mark — circle and cross at the pointer, on the sheet only.
    let markRing = 1.0 - smoothstep(0.0, 0.0032, abs(dist - 0.016));
    let markArm = (1.0 - smoothstep(0.0, 0.002, min(abs(distVec.x), abs(distVec.y))))
                * smoothstep(0.005, 0.014, dist) * (1.0 - smoothstep(0.04, 0.055, dist));
    blueprint += vec3<f32>(0.72, 0.88, 1.0) * (markRing + markArm) * (1.0 - live) * 0.7;
    // ── Idea (2026-12-28): revision cloud. A ring of scallops in red pencil marks the changed
    // area of a drawing; here that area is the reveal, so it rides on the reveal's outer edge.
    // The lobe count depends on sliders only and is whole, so the ring closes without a seam.
    let cloudBase = mix(0.05, 0.6, u.zoom_params.z) + softness * 0.9;
    let cloudR = cloudBase + radius - mix(0.05, 0.6, u.zoom_params.z);
    let lobes = max(round(6.2831853 * cloudBase / 0.085), 8.0);
    let lobeAngle = atan2(distVec.y, distVec.x) / 6.2831853 * lobes;
    let lobePhi = (fract(lobeAngle) - 0.5) * 6.2831853 / lobes;
    let lobeHalf = cloudR * 3.14159265 / lobes;
    // Distance to a circular arc centred on the ring: neighbours meet in inward cusps.
    let lobeP = vec2<f32>(dist * cos(lobePhi) - cloudR, dist * sin(lobePhi));
    let cloudD = abs(length(lobeP) - lobeHalf * 1.06);
    let outward = smoothstep(-0.10, 0.10, lobeP.x / max(lobeHalf, 0.001));
    let pencilW = max(0.0022, 1.1 / resolution.y);
    let pencil = (1.0 - smoothstep(pencilW * 0.5, pencilW * 1.6, cloudD)) * outward * (0.78 + 0.22 * wearNoise);
    blueprint = mix(blueprint, vec3<f32>(0.95, 0.30, 0.24), pencil * (1.0 - live) * 0.9);
    let photoLuma = dot(baseColor.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let cyanotype = mix(vec3<f32>(0.04, 0.11, 0.30), vec3<f32>(0.86, 0.92, 0.95), smoothstep(0.08, 0.92, photoLuma));
    let toneAmt = (1.0 - smoothstep(0.5, 0.92, temporalMask)) * (1.0 - live * 0.6);
    let revealed = mix(baseColor.rgb, cyanotype, toneAmt);
    let finalColor = aces(max(mix(blueprint, revealed, temporalMask), vec3<f32>(0.0)) * 1.4);
    let alpha = clamp(baseColor.a * 0.45 + (1.0 - temporalMask) * 0.32 + lineInk * 0.18 + bass * 0.05, 0.08, 1.0);
    let depthOut = clamp(depth + (1.0 - temporalMask) * 0.04, 0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(finalColor, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(temporalMask, 0.0, 0.0, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
}
