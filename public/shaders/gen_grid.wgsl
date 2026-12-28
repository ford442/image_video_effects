// ═══════════════════════════════════════════════════════════════════
//  Domain-Warped FBM Grid
//  Category: generative
//  Features: upgraded-rgba, depth-aware, audio-reactive, temporal,
//            domain-warping, FBM-noise, mouse-driven
//  Upgraded: 2026-11-08, 2026-12-13, 2026-12-27
//  Ideas: anisotropic H/V lattice; intersection phosphor; cell-field wash; Jacobian crease; overstretch dash fatigue; beam-sweep excitation; warp-slope emboss; solder beads at the nodes; contact echo of the lines
//  Ideas (2026-12-27): displacement moire (fringes = contours of the warp displacement, mids); wash dust carried in the cells (treble); held-pointer dent that relaxes, shading only
//  A packing: pre-ACES linear RGB in A (the history mix); ACES on writeTexture only. A.a = pointer dent depth (0 when nothing was pressed)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let uS = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let a = hash12(i + vec2<f32>(0.0, 0.0));
    let b = hash12(i + vec2<f32>(1.0, 0.0));
    let c = hash12(i + vec2<f32>(0.0, 1.0));
    let d = hash12(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, uS.x), mix(c, d, uS.x), uS.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
    var value = 0.0;
    var amplitude = 0.5;
    var frequency = 1.0;
    for (var i: i32 = 0; i < 6; i = i + 1) {
        if (i >= octaves) { break; }
        value = value + amplitude * valueNoise(p * frequency);
        amplitude = amplitude * 0.5;
        frequency = frequency * 2.0;
    }
    return value;
}

fn domainWarp(uv: vec2<f32>, time: f32, scale: f32, amount: f32, attractor: vec2<f32>, attractorStrength: f32) -> vec2<f32> {
    let q = vec2<f32>(
        fbm(uv * scale + vec2<f32>(0.0, time * 0.1), 4),
        fbm(uv * scale + vec2<f32>(5.2, 1.3 + time * 0.1), 4)
    );
    let r = vec2<f32>(
        fbm(uv * scale + 4.0 * q + vec2<f32>(1.7 - time * 0.15, 9.2), 4),
        fbm(uv * scale + 4.0 * q + vec2<f32>(8.3 - time * 0.15, 2.8), 4)
    );
    // Mouse-driven gravity well: pulls warp toward attractor
    let toMouse = attractor - uv;
    let gravityFalloff = 1.0 / (dot(toMouse, toMouse) * 8.0 + 0.05);
    let gravity = toMouse * gravityFalloff * attractorStrength;
    return uv + amount * r + gravity * amount * 0.5;
}

fn gridLine(warpedUV: vec2<f32>, gridSize: f32, thickness: f32, stretch: vec2<f32>) -> vec2<f32> {
    let gridPos = warpedUV * gridSize;
    let gridFract = fract(gridPos - 0.5) - 0.5;
    let lineDist = abs(gridFract);
    let thickV = thickness * stretch.x * (1.0 + abs(gridFract.y) * 0.5);
    let thickH = thickness * stretch.y * (1.0 + abs(gridFract.x) * 0.5);
    let vLine = 1.0 - smoothstep(0.0, thickV, lineDist.x);
    let hLine = 1.0 - smoothstep(0.0, thickH, lineDist.y);
    let intensity = max(vLine, hLine);
    let glow = 0.3 * max(
        1.0 - smoothstep(0.0, thickV * 3.0, lineDist.x),
        1.0 - smoothstep(0.0, thickH * 3.0, lineDist.y)
    );
    return vec2<f32>(intensity, glow);
}

// Distance to nearest grid intersection (for sparkle and recursive minigrids)
fn intersectionDist(warpedUV: vec2<f32>, gridSize: f32) -> f32 {
    let gridPos = warpedUV * gridSize;
    let gridFract = fract(gridPos - 0.5) - 0.5;
    return length(gridFract);
}

fn colorPalette(t: f32, shift: f32) -> vec3<f32> {
    let cyan = vec3<f32>(0.0, 1.0, 0.9);
    let blue = vec3<f32>(0.1, 0.4, 1.0);
    let magenta = vec3<f32>(1.0, 0.0, 0.8);
    let purple = vec3<f32>(0.6, 0.0, 1.0);
    let gold = vec3<f32>(1.0, 0.7, 0.1);

    let shiftedT = fract(t + shift);
    var color: vec3<f32>;
    if (shiftedT < 0.25) {
        color = mix(cyan, blue, shiftedT * 4.0);
    } else if (shiftedT < 0.5) {
        color = mix(blue, magenta, (shiftedT - 0.25) * 4.0);
    } else if (shiftedT < 0.75) {
        color = mix(magenta, purple, (shiftedT - 0.5) * 4.0);
    } else {
        color = mix(purple, gold, (shiftedT - 0.75) * 4.0);
    }
    return color;
}

// Per-cell band. plasmaBuffer[1..] is never uploaded; bass / mids / treble are [0].xyz.
// Silence is 0, which is what the old dead read returned.
fn cellBin(cell: vec2<f32>) -> f32 {
    let h = hash12(cell * 1.618 + vec2<f32>(7.31, 2.17));
    let bands = plasmaBuffer[0].xyz;
    let i = h * 3.0;
    return select(bands.x, select(bands.y, bands.z, i > 2.0), i > 1.0);
}

fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let time = u.config.x * 5.0; // Fast motion upgrade
    let uv = vec2<f32>(global_id.xy) / resolution;
    let coord = vec2<i32>(global_id.xy);

    // Audio
    let audioBands = plasmaBuffer[0].xyz;
    let bass = audioBands.x;
    let mids = audioBands.y;
    let treble = audioBands.z;

    // Domain-specific params
    let warpParam = u.zoom_params.x;       // Warp Amount
    let densityParam = u.zoom_params.y;    // Grid Density
    let thicknessParam = u.zoom_params.z;  // Line Thickness
    let paletteShift = u.zoom_params.w;    // Palette Shift

    // Bass distorts grid harder; mids shift palette phase
    let warpAmount = clamp(warpParam, 0.0, 1.0) * (1.0 + bass * 0.7);
    let gridDensity = mix(0.6, 2.4, densityParam);
    let thickness = mix(0.005, 0.05, thicknessParam);
    let shift = paletteShift + mids * 0.25 + time * 0.02;

    let opacity = mix(0.6, 1.0, thicknessParam);

    let aspect = resolution.x / max(resolution.y, 1.0);
    var p = uv;
    p.x = p.x * aspect;

    // Mouse attractor (gravity well). The old extraBuffer[133..136] spring
    // never persisted (scratch is re-uploaded each frame), pinning the well
    // near the (0,0) corner — the well now sits on the cursor directly.
    // Pointer in storage uv, so the well sits under the cursor on screen.
    var mouseUV = genPointerUv();
    mouseUV.x = mouseUV.x * aspect;
    let mouseDown = step(0.5, u.zoom_config.w);
    let attractorStrength = mix(0.05, 0.5, mouseDown);
    let attractor = mouseUV;

    // ─── Click ripples: decaying warp pulses radiating through the grid ───
    var rippleWarp = vec2<f32>(0.0, 0.0);
    var rippleGlow = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri: u32 = 0u; ri < rippleCount; ri = ri + 1u) {
        let ripple = u.ripples[ri];
        // ripple.z is a real-seconds timestamp; `time` is x5 (ripples were dead).
        let age = u.config.x - ripple.z;
        if (age > 0.0 && age < 3.0) {
            // Click position in aspect-corrected space.
            let center = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
            let rel = p - center;
            let dist = length(rel);
            let life = 1.0 - age / 3.0;
            // Expanding sine wavefront, decaying with age and distance.
            let wave = sin(dist * 24.0 - age * 9.0) * exp(-dist * 3.0) * life * life;
            rippleWarp = rippleWarp + (rel / max(dist, 1e-4)) * wave * 0.08;
            // Faint luminous ring riding the wavefront.
            let ring = smoothstep(0.02, 0.0, abs(dist - age * 0.35));
            rippleGlow = rippleGlow + ring * life;
        }
    }
    let pulsedP = p + rippleWarp;

    let warpedP = domainWarp(pulsedP, time, gridDensity * 2.0, warpAmount, attractor, attractorStrength);
    let distortionMag = length(warpedP - p);

    // Idea 1 — anisotropic lattice: warp Jacobian stretches H vs V line weight
    let jacEps = 0.004;
    let warpDx = domainWarp(pulsedP + vec2<f32>(jacEps, 0.0), time, gridDensity * 2.0, warpAmount, attractor, attractorStrength);
    let warpDy = domainWarp(pulsedP + vec2<f32>(0.0, jacEps), time, gridDensity * 2.0, warpAmount, attractor, attractorStrength);
    let stretch = vec2<f32>(
        clamp(length(warpDx - warpedP) / jacEps, 0.45, 2.4),
        clamp(length(warpDy - warpedP) / jacEps, 0.45, 2.4)
    );

    let gridSize = 8.0 * gridDensity;
    let gr = gridLine(warpedP, gridSize, thickness, stretch);
    // Idea 5 — overstretch dash fatigue: where the warp stretches a line
    // family past ~2x, that family breaks into dashes like fatigued wire.
    let gpF = warpedP * gridSize;
    let cellF = floor(gpF - 0.5);
    let fatigueV = smoothstep(1.7, 2.3, stretch.y);
    let fatigueH = smoothstep(1.7, 2.3, stretch.x);
    let dashV = mix(1.0, smoothstep(0.25, 0.35, fract(gpF.y * 3.0 + hash12(vec2<f32>(cellF.x, 1.3)))), fatigueV);
    let dashH = mix(1.0, smoothstep(0.25, 0.35, fract(gpF.x * 3.0 + hash12(vec2<f32>(4.7, cellF.y)))), fatigueH);
    let lfV = abs(fract(gpF.x - 0.5) - 0.5);
    let lfH = abs(fract(gpF.y - 0.5) - 0.5);
    let isV = step(lfV, lfH);
    let dashMask = mix(dashH, dashV, isV);
    let lineIntensity = gr.x * dashMask;
    let lineGlow = gr.y;

    // Chromatic dispersion — sample the grid 3 times slightly offset
    let dispersion = thickness * (0.6 + bass * 0.6);
    let warpR = domainWarp(pulsedP + vec2<f32>(dispersion, 0.0), time, gridDensity * 2.0, warpAmount, attractor, attractorStrength);
    let warpB = domainWarp(pulsedP - vec2<f32>(dispersion, 0.0), time, gridDensity * 2.0, warpAmount, attractor, attractorStrength);
    let lineR = gridLine(warpR, gridSize, thickness, stretch).x;
    let lineB = gridLine(warpB, gridSize, thickness, stretch).x;
    let chromaLine = vec3<f32>(lineR, lineIntensity, lineB);

    // ─── Creative: recursive mini-grid (moiré) — per-cell FFT shimmer ───
    // Each grid cell listens to its own FFT band (bins 1..8): the band
    // energy drives both the moiré spin speed and the sub-grid intensity.
    let intDist = intersectionDist(warpedP, gridSize);
    let nearIntersection = smoothstep(0.18, 0.0, intDist);
    let cellId = floor(warpedP * gridSize);
    let binEnergy = cellBin(cellId);
    // Band is a phase, not a rate, so a loud cell does not jump the spin after a long uptime.
    let miniRot = time * 0.4 + binEnergy * 2.0;
    let cR = cos(miniRot);
    let sR = sin(miniRot);
    let miniUV = vec2<f32>(
        warpedP.x * cR - warpedP.y * sR,
        warpedP.x * sR + warpedP.y * cR
    );
    let miniShimmer = 0.35 + binEnergy * 0.9;
    let mini = gridLine(miniUV, gridSize * 4.0, thickness * 0.5, vec2<f32>(1.0)).x * nearIntersection * miniShimmer;

    // Color composition
    let colorT = distortionMag * 2.0 + time * 0.05 + shift;
    let baseColor = colorPalette(colorT, shift);
    let accentT = distortionMag * 3.0 - time * 0.03 + 0.5 + shift;
    let accentColor = colorPalette(accentT, shift + 0.25);
    let mixFactor = smoothstep(0.0, 0.5, distortionMag);
    let lineColor = mix(baseColor, accentColor, mixFactor);

    var generatedColor = vec3<f32>(0.02, 0.02, 0.05);
    generatedColor = generatedColor + lineColor * lineIntensity;
    generatedColor = generatedColor + lineColor * lineGlow * 0.5;
    generatedColor = generatedColor + chromaLine * 0.35;
    generatedColor = generatedColor + accentColor * mini;
    generatedColor = generatedColor + accentColor * distortionMag * 0.15;
    // Click ripple wavefront glow
    generatedColor = generatedColor + lineColor * rippleGlow * 0.6;

    // Treble sparkle on grid intersections. Stable per cell; silence (treble 0) lights nothing.
    let sparkleSeed = hash12(cellId + vec2<f32>(19.0, 4.0));
    let sparkle = step(1.0 - treble * 0.55, sparkleSeed) * nearIntersection;
    generatedColor = generatedColor + vec3<f32>(sparkle);

    // Idea 3 — cell-field wash: each lattice cell keeps a stable interior tint
    let cellWash = hash12(cellId + vec2<f32>(3.1, 9.7));
    let interior = (1.0 - lineIntensity) * (1.0 - nearIntersection * 0.65);
    generatedColor = generatedColor + lineColor * interior * cellWash * 0.09;
    // Idea 4 — Jacobian crease where the warp stretch ratio folds the lattice
    let stretchRatio = max(stretch.x, stretch.y) / max(min(stretch.x, stretch.y), 0.2);
    let crease = smoothstep(1.45, 2.15, stretchRatio);
    generatedColor = generatedColor + accentColor * crease * (0.12 + lineGlow * 0.45);

    // Idea 6 — beam-sweep excitation: a raster beam crosses the screen
    // top→bottom; lattice lines it has just passed glow and decay behind it.
    let beamY = fract(u.config.x * 0.12);
    let behind = beamY - uv.y;
    let wake = select(0.0, exp(-behind * 9.0), behind >= 0.0) + exp(-abs(behind) * 220.0) * 0.6;
    generatedColor = generatedColor + lineColor * (lineIntensity + lineGlow * 0.6) * wake * (0.55 + bass * 0.6);

    // Idea 7 — warp-slope emboss: displacement magnitude treated as a height
    // field, lit from the upper-left; cell interiors read as raised tiles.
    let dispH = length(warpedP - pulsedP);
    let slopeX = (length(warpDx - pulsedP - vec2<f32>(jacEps, 0.0)) - dispH) / jacEps;
    let slopeY = (length(warpDy - pulsedP - vec2<f32>(0.0, jacEps)) - dispH) / jacEps;
    let emboss = clamp(dot(vec2<f32>(slopeX, slopeY), vec2<f32>(-0.7, -0.7)) * 0.6, -1.0, 1.0);
    generatedColor = generatedColor + mix(baseColor, vec3<f32>(1.0), 0.3) * interior * max(emboss, 0.0) * 0.14;
    generatedColor = generatedColor * (1.0 - interior * max(-emboss, 0.0) * 0.35);

    // ── Idea: solder beads. A round joint on each crossing, pin-hole at the centre.
    let bead = exp(-intDist * intDist * 48.0);
    let pin = exp(-intDist * intDist * 420.0);
    generatedColor = generatedColor + vec3<f32>(1.0, 0.93, 0.78) * bead * (0.55 - pin * 0.7) * (0.35 + thicknessParam);

    // ── Idea: contact echo. The lattice repeated a step down-light of the emboss.
    let echoLine = gridLine(warpedP + vec2<f32>(0.018, 0.018), gridSize, thickness * 1.15, stretch).x;
    generatedColor = generatedColor + lineColor * echoLine * 0.22;

    // ── Idea (12-27): displacement moire. The warped lattice over its own unwarped
    // self beats at cos(2*pi*gridSize*displacement): the fringes are the contour
    // lines of the warp displacement, one family per axis. Mids only.
    let moireGate = mids / (mids + 0.3);
    if (moireGate > 0.0) {
        let dispCells = (warpedP - pulsedP) * gridSize;
        let fringe = 0.5 + 0.25 * (cos(dispCells.x * 6.2831853) + cos(dispCells.y * 6.2831853));
        let band = smoothstep(0.4, 0.8, fringe);
        generatedColor = generatedColor * (1.0 - moireGate * interior * (1.0 - band) * 0.6);
        generatedColor = generatedColor + accentColor * interior * band * moireGate * 0.24;
        let contour = exp(-abs(fringe - 0.6) * 26.0);
        generatedColor = generatedColor + lineColor * interior * contour * moireGate * 0.3;
    }

    // ── Idea (12-27): wash dust. Three grains per cell, carried with the lattice
    // and crowded toward the side the warp pushes them; they glint in turn. Treble only.
    let dustGate = treble / (treble + 0.3);
    if (dustGate > 0.0) {
        let cellUv = fract(gpF);
        let pushRaw = warpedP - pulsedP;
        let push = pushRaw / (length(pushRaw) + 0.15) * 0.14;
        var dust = 0.0;
        for (var g = 0; g < 3; g = g + 1) {
            let gs = cellId + vec2<f32>(f32(g) * 17.3 + 1.7, f32(g) * 5.9 + 8.2);
            let home = vec2<f32>(hash12(gs), hash12(gs + vec2<f32>(31.7, 12.9)));
            let gpos = clamp(vec2<f32>(0.2) + home * 0.6 + push, vec2<f32>(0.12), vec2<f32>(0.88));
            let gd = cellUv - gpos;
            let glint = pow(0.5 + 0.5 * sin(u.config.x * 1.3 + hash12(gs + vec2<f32>(4.4, 4.4)) * 6.2831853), 4.0);
            dust = dust + exp(-dot(gd, gd) * 520.0) * (0.25 + 0.75 * glint);
        }
        generatedColor = generatedColor + mix(lineColor, vec3<f32>(1.0, 0.97, 0.9), 0.6) * min(dust, 1.5) * dustGate * 1.1;
    }

    // ── Idea (12-27): pointer dent. A held pointer presses a shallow dent into the
    // sheet. Shading only, in the emboss light; the warp is not rewritten. The
    // depth lives in A.a and relaxes to exactly 0 after release.
    let sizeI = vec2<i32>(resolution) - vec2<i32>(1);
    let dentPrev = clamp(textureLoad(dataTextureC, coord, 0).a, 0.0, 1.0);
    let dToPointer = length(p - mouseUV);
    let press = mouseDown * exp(-dToPointer * dToPointer / 0.012) * 0.9;
    let dentNow = max(max(dentPrev * 0.93 - 0.003, 0.0), min(press, dentPrev + 0.12));
    let dentE = clamp(textureLoad(dataTextureC, clamp(coord + vec2<i32>(2, 0), vec2<i32>(0), sizeI), 0).a, 0.0, 1.0);
    let dentW = clamp(textureLoad(dataTextureC, clamp(coord - vec2<i32>(2, 0), vec2<i32>(0), sizeI), 0).a, 0.0, 1.0);
    let dentN = clamp(textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, 2), vec2<i32>(0), sizeI), 0).a, 0.0, 1.0);
    let dentS = clamp(textureLoad(dataTextureC, clamp(coord - vec2<i32>(0, 2), vec2<i32>(0), sizeI), 0).a, 0.0, 1.0);
    let dentGrad = vec2<f32>(dentE - dentW, dentN - dentS) * resolution.y * 0.25;
    // height is -depth, lit like the emboss (light along (-0.7, -0.7))
    let dentShade = clamp(dot(dentGrad, vec2<f32>(0.7, 0.7)) * 0.13, -1.0, 1.0);
    if (dentNow > 0.0 || dentShade != 0.0) {
        generatedColor = generatedColor * (1.0 - dentNow * 0.3) * (1.0 - max(-dentShade, 0.0) * 0.5);
        generatedColor = generatedColor + mix(baseColor, vec3<f32>(1.0), 0.5) * max(dentShade, 0.0) * (0.2 + lineGlow * 0.5 + lineIntensity * 0.3);
    }

    // Vignette
    let vignetteUV = uv * (1.0 - uv);
    let vignette = vignetteUV.x * vignetteUV.y * 15.0;
    generatedColor = generatedColor * clamp(vignette, 0.0, 1.0);

    // Temporal feedback in linear light. A holds this pre-ACES colour; writeTexture is tone-mapped.
    let prev = textureLoad(dataTextureC, coord, 0);
    let motionBlur = clamp(warpAmount * 0.35, 0.0, 0.55);
    generatedColor = mix(generatedColor, prev.rgb, motionBlur);

    // Idea 2 — intersection phosphor (exact C at lattice joints, no floor(time) strobe)
    let phosphor = nearIntersection * (0.12 + treble * 0.18);
    generatedColor = mix(generatedColor, max(generatedColor, prev.rgb * 1.15), phosphor);

    let linearColor = max(generatedColor, vec3<f32>(0.0));
    generatedColor = acesToneMapping(linearColor);

    // Sample input
    let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let luma = dot(generatedColor, vec3<f32>(0.299, 0.587, 0.114));
    let lineAlpha = mix(0.5, 1.0, lineIntensity + lineGlow);
    let alpha = max(lineAlpha, smoothstep(0.05, 0.4, luma));

    let finalColor = mix(inputColor.rgb, generatedColor, alpha * opacity);
    let finalAlpha = max(inputColor.a, alpha * opacity);

    let generatedDepth = distortionMag;
    let finalDepth = mix(inputDepth, generatedDepth, alpha * opacity);

    textureStore(writeTexture, coord, vec4<f32>(finalColor, finalAlpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(finalDepth, 0.0, 0.0, 0.0));

    // Persist the pre-ACES lattice so the next frame does not tone-map the trail twice.
    // A.a carries the dent depth (main wrote alpha here and never read it back).
    textureStore(dataTextureA, coord, vec4<f32>(linearColor, dentNow));
}
