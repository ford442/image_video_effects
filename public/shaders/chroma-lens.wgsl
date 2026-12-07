// ═══════════════════════════════════════════════════════════════════
//  Chroma Lens
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-04, 2026-11-21, 2026-12-07
//  Ideas: 7-tap spectral dispersion (continuous rainbow fringes); astigmatic sagittal + tangential edge blur; Cauchy spacing (§12.2F); zonal spherical aberration; burning-glass ember; dust on the glass
//  A packing: r = held focal heat (C read back), g = clock (time mod 8 s)/8, b = 0, a = tag -167.5; writeTexture is ACES
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"


// ─────────────────────────────────────────────────────────────────────────────
// ACES Tone Mapping
// ─────────────────────────────────────────────────────────────────────────────
fn aces_tonemap(color: vec3<f32>) -> vec3<f32> {
    let m1 = mat3x3<f32>(
        0.59719, 0.07600, 0.02840,
        0.35458, 0.90834, 0.13383,
        0.04823, 0.01566, 0.83777
    );
    let m2 = mat3x3<f32>(
        1.60475, -0.10208, -0.00327,
        -0.53108,  1.10813, -0.07276,
        -0.07367, -0.00605,  1.07602
    );
    let v = m1 * color;
    let a = v * (v + 0.0245786) - 0.000090537;
    let b = v * (0.983729 * v + 0.4329510) + 0.238081;
    return clamp(m2 * (a / b), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Approximate visible-spectrum colour of a wavelength in nm.
fn wavelengthToRGB(lambda: f32) -> vec3<f32> {
    let r = select(select(1.0, (lambda - 510.0) / 70.0, lambda < 580.0), (440.0 - lambda) / 60.0, lambda < 440.0);
    let g = select(select(select(0.0, (645.0 - lambda) / 65.0, lambda < 645.0), 1.0, lambda < 580.0), (lambda - 440.0) / 50.0, lambda < 490.0);
    let b = select(select(0.0, (510.0 - lambda) / 20.0, lambda < 510.0), 1.0, lambda < 490.0);
    return clamp(vec3<f32>(r, select(g, 0.0, lambda < 440.0), b), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ── Idea 1: Cauchy spacing (§12.2F) ────────────────────────────────────
// n(λ) = 1 + B/λ². Mapped so 650 nm stays -1 and 420 nm stays +1.
fn cauchySpread(lambdaNm: f32) -> f32 {
    let lam = max(lambdaNm, 1.0) * 0.001;
    let n = 1.0 + 0.0035 / max(lam * lam, 1e-5);
    let nR = 1.0 + 0.0035 / (0.650 * 0.650);
    let nV = 1.0 + 0.0035 / (0.420 * 0.420);
    let t = clamp((n - nR) / max(nV - nR, 1e-5), 0.0, 1.0);
    return mix(-1.0, 1.0, t);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;

    // Params — bass breathes the lens, mids widen the chroma split
    let mag = u.zoom_params.x * (1.0 + bass * 0.4);        // Magnification (0-1)
    let aberration = u.zoom_params.y * (1.0 + mids * 0.5); // Chroma Separation (0-1)
    let radius = u.zoom_params.z * (1.0 + bass * 0.3);     // Lens Radius (0-1)
    let blurEdges = u.zoom_params.w;      // Blur Amount (0-1)

    // Mouse
    var mouse = u.zoom_config.yz;
    let heldLens = step(0.5, u.zoom_config.w);
    let aspect = resolution.x / resolution.y;
    let aspectVec = vec2<f32>(aspect, 1.0);

    let dVec = (uv - mouse) * aspectVec;
    let dist = length(dVec);
    let activeRadius = max(0.001, radius * (1.0 + heldLens * 0.18));

    var clickFront = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.8) {
            let delta = (uv - ripple.xy) * aspectVec;
            clickFront += smoothstep(0.022, 0.0, abs(length(delta) - age * 0.44)) * exp(-age * 1.5);
        }
    }

    // Barrel magnification (unchanged curve) and edge-weighted aberration.
    var lensCurve = 1.0;
    var abbStrength = 0.0;
    var ndist = 1.0;
    if (dist < activeRadius) {
        ndist = dist / activeRadius;
        let nd2 = ndist * ndist;
        lensCurve = 1.0 - (1.0 - nd2) * mag;
        // ── Idea 2: zonal spherical aberration ───────────────────────
        // Extra focus in the mid-zone. Zero at the center and at the rim,
        // so the plate still joins. Magnification stays the amplitude.
        lensCurve = max(lensCurve - mag * 0.35 * nd2 * (1.0 - nd2), 0.0);
        abbStrength = aberration * 0.05 * ndist * (1.0 + clickFront);
    }
    let edgeBand = smoothstep(activeRadius * 0.55, activeRadius, dist) * (1.0 - smoothstep(activeRadius, activeRadius + 0.02, dist));
    let tangent = vec2<f32>(-dVec.y, dVec.x) / max(dist, 0.001);
    let blurOffset = tangent * blurEdges * edgeBand * 0.006;
    // Idea 2: astigmatism. Off-axis a real lens focuses radial (sagittal) and
    // tangential detail at different depths, so the edge blur is a cross: the
    // existing tangential smear plus a shorter radial one growing with ndist².
    let radialDir = dVec / max(dist, 0.001);
    let sagittalOffset = vec2<f32>(radialDir.x / aspect, radialDir.y) * blurEdges * edgeBand * 0.0035 * ndist * ndist;

    // Idea 1: spectral dispersion. Seven wavelengths from red to violet each
    // get their own scale factor (red spreads out, violet pulls in, as the old
    // R/B taps did) and are recombined by their spectral colour, so the fringe
    // is a continuous rainbow instead of three offset copies.
    var spectral = vec3<f32>(0.0);
    var weightSum = vec3<f32>(0.0);
    for (var i = 0; i < 7; i = i + 1) {
        let t = f32(i) / 6.0;
        let lambda = mix(650.0, 420.0, t);
        let w = wavelengthToRGB(lambda) + vec3<f32>(0.02);
        let factor = lensCurve + abbStrength * cauchySpread(lambda);
        var tapUV = mouse + (uv - mouse) * factor;
        let phase = i % 3;
        tapUV = tapUV + select(select(-sagittalOffset, blurOffset, phase == 1), vec2<f32>(0.0), phase == 0);
        let tap = textureSampleLevel(readTexture, u_sampler, clamp(tapUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        spectral = spectral + tap * w;
        weightSum = weightSum + w;
    }
    var lensRGB = spectral / max(weightSum, vec3<f32>(0.0001));

    // ── Idea 6: dust on the glass. Sparse soft specks in lens-local
    // coordinates, so they travel with the glass rather than the image.
    if (dist < activeRadius) {
        let dustP = dVec / activeRadius * 5.0;
        let dustCell = floor(dustP);
        let dustH = fract(sin(dot(dustCell, vec2<f32>(127.1, 311.7))) * 43758.5453);
        let dustO = vec2<f32>(fract(dustH * 7.31), fract(dustH * 13.17)) * 0.5 + 0.25;
        let dustD = length(dustP - dustCell - dustO);
        let speck = step(0.86, dustH) * smoothstep(0.3, 0.1, dustD);
        lensRGB *= 1.0 - speck * mix(0.08, 0.14, fract(dustH * 3.7));
    }
    let r = lensRGB.r;
    let g = lensRGB.g;
    let b = lensRGB.b;
    let safeG = clamp(mouse + (uv - mouse) * lensCurve, vec2<f32>(0.0), vec2<f32>(1.0));
    // Source alpha follows the green (undisplaced) channel's sample point
    let srcAlpha = textureSampleLevel(readTexture, u_sampler, safeG, 0.0).a;

    // Add a rim/glass reflection effect at the edge
    var color = vec4<f32>(r, g, b, srcAlpha);

    let rim = smoothstep(activeRadius * 0.88, activeRadius, dist) * (1.0 - smoothstep(activeRadius, activeRadius + 0.012, dist));
    let angle = atan2(dVec.y, dVec.x);
    let rimRunner = pow(max(0.0, sin(angle * 14.0 - time * 15.0)), 12.0) * rim;
    color = mix(color, vec4<f32>(1.0, 0.75 + mids * 0.2, 1.0, 1.0), clamp(rim * blurEdges * 0.3 + rimRunner * 0.35 + clickFront * 0.4, 0.0, 0.8));

    // Antialiased circle edge — glass body reads slightly more solid than the plate
    let mask = 1.0 - smoothstep(activeRadius, activeRadius + 0.01, dist);
    color.a = clamp(color.a + mask * 0.15, 0.0, 1.0);

    // If we are outside the lens, just show original
    // But we computed lens distortion inside.
    // The if(dist < radius) handled the UV modification.
    // Outside that, finalUV is original UV.
    // So this is seamless.

    // ── Idea 5: burning-glass ember. The magnifier's focal spot heats what
    // lies under it; when the glass moves, the spot it left glows and cools.
    // Per-texel held heat in A.r; only the deficit (held − now) is drawn.
    let coord = vec2<i32>(global_id.xy);
    let clock = time - floor(time / 8.0) * 8.0;
    let insideLens = select(0.0, 1.0, dist < activeRadius);
    let focusNow = clamp(u.zoom_params.x, 0.0, 1.0) * exp(-ndist * ndist * 30.0) * insideLens;
    let maxCoord = vec2<i32>(resolution) - vec2<i32>(1);
    let prevState = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), maxCoord), 0);
    let prevDt = fract((clock - prevState.g * 8.0) / 8.0) * 8.0;
    let emberValid = prevState.a > -168.0 && prevState.a <= -167.0 && prevDt > 0.0 && prevDt <= 0.5;
    let prevHeat = select(0.0, clamp(prevState.r, 0.0, 1.0), emberValid);
    let heldHeat = max(focusNow, prevHeat * exp(-prevDt / 0.25));
    let ember = max(heldHeat - focusNow, 0.0) * 0.35;
    let display = clamp(aces_tonemap(color.rgb) + ember * vec3<f32>(1.0, 0.45, 0.12), vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, coord, vec4<f32>(display, color.a));
    textureStore(dataTextureA, coord, vec4<f32>(heldHeat, clock / 8.0, 0.0, -167.5));

    // Passthrough Depth
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
