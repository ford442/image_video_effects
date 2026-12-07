// ═══════════════════════════════════════════════════════════════════
//  Film Cross-Process
//  Category: artistic
//  Features: audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Complexity: Low
//  Upgraded: 2026-09-08, 2026-11-02, 2026-12-07
//  Ideas: per-channel grain; highlight cyan-green XPro crossover; density-weighted grain (§12.2A); shadow teal; dye-layer development lag; edge-fog light piping
//  A packing: rgb = lagged dye-image densities (pre-grain, 0..1); a = tag/clock -150 - 0.99*fract(t/8) (band (-151,-150]); C reads it back
// ═══════════════════════════════════════════════════════════════════
//  zoom_params: x=contrast, y=color_skew, z=grain, w=vignette

#include "_prelude.wgsl"
// zoom_params: x=contrast, y=skew, z=grain, w=vignette

// S-curve via smooth cubic — maps [0,1] to [0,1] with user pivot
fn scurve(t: f32, pivot: f32, slope: f32) -> f32 {
    let p = clamp(pivot, 0.05, 0.95);
    let s = 1.0 + slope * 3.0;
    // Split at pivot: low half is lifted, high half is compressed
    let low  = t / p;
    let high = (t - p) / (1.0 - p);
    let bl   = low * low * (3.0 - 2.0 * low);          // smoothstep low
    let bh   = high * high * (3.0 - 2.0 * high);       // smoothstep high
    let rLow  = mix(t, bl * p, 0.6);
    let rHigh = mix(t, p + bh * (1.0 - p), 0.6);
    return select(rLow, rHigh, t >= p);
}

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res   = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let uv    = vec2<f32>(gid.xy) / res;
    let time  = u.config.x;

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let aspect = res.x / max(res.y, 1.0);
    let aspectVec = vec2<f32>(aspect, 1.0);

    // A weighted enlarger lens follows the normalized cursor, letting the
    // local chemical grade glide rather than teleport between pixels.
    let rawMouse = u.zoom_config.yz;
    var developerPos = vec2<f32>(extraBuffer[133u], extraBuffer[134u]);
    var developerVel = vec2<f32>(extraBuffer[135u], extraBuffer[136u]);
    let developerInitialized = extraBuffer[137u] >= 0.5;
    if (!developerInitialized) {
        developerPos = rawMouse;
        developerVel = vec2<f32>(0.0);
    }
    let springDt = select(0.0, clamp(time - extraBuffer[138u], 0.0005, 0.05), developerInitialized);
    let springOmega = 8.0;
    let developerAccel = springOmega * springOmega * (rawMouse - developerPos)
        - 2.0 * springOmega * developerVel;
    developerVel += developerAccel * springDt;
    developerPos = clamp(developerPos + developerVel * springDt, vec2<f32>(-0.2), vec2<f32>(1.2));
    if (gid.x == 0u && gid.y == 0u) {
        extraBuffer[133u] = developerPos.x;
        extraBuffer[134u] = developerPos.y;
        extraBuffer[135u] = developerVel.x;
        extraBuffer[136u] = developerVel.y;
        extraBuffer[137u] = 1.0;
        extraBuffer[138u] = time;
    }

    let developerDistance = length((uv - developerPos) * aspectVec);
    let developerLens = exp(-developerDistance * developerDistance * 20.0);
    let heldDevelopment = select(0.08, 0.18, u.zoom_config.w > 0.5);

    // Click-seeded chemical rings briefly lift and warm the processed stock.
    var chemicalRing = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri += 1u) {
        let ripple = u.ripples[ri];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.8) {
            let clickDistance = length((uv - ripple.xy) * aspectVec);
            chemicalRing += exp(-abs(clickDistance - age * 0.32) * 28.0) * exp(-age * 1.5);
        }
    }

    let region = min(u32(clamp(uv.y, 0.0, 0.9999) * 8.0), 7u);
    let regionVoice = plasmaBuffer[(region % 8u) + 1u].x;

    let src  = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    // Film response is defined on normalized dye density; clamp HDR input
    // before the cubic S-curves so out-of-range media cannot explode them.
    var r    = clamp(src.r, 0.0, 1.0);
    var g    = clamp(src.g, 0.0, 1.0);
    var b    = clamp(src.b, 0.0, 1.0);

    // Contrast strength driven by param + bass
    let contrast = 0.3 + u.zoom_params.x * 0.7 + bass * 0.2;

    // Per-channel S-curves (cross-process signature):
    //   Red  — lifted shadows, blown highlights (pivot low)
    //   Green — compressed, shifted toward cyan
    //   Blue  — heavy lift in shadows, muted highlights
    r = scurve(r, 0.30, contrast * 0.9);
    g = scurve(g, 0.55, contrast * 0.6);
    b = scurve(b, 0.45, contrast * 1.1);

    // Colour skew: mids shift green→cyan, red→yellow-orange
    let skew = u.zoom_params.y * 0.35 + mids * 0.12;
    r = clamp(r + skew * 0.15 - skew * g * 0.3, 0.0, 1.0);
    g = clamp(g - skew * 0.1 + skew * b * 0.2, 0.0, 1.0);
    b = clamp(b + skew * 0.2 - skew * r * 0.1, 0.0, 1.0);

    // Desaturate shadows (cross-process mutes dark areas)
    let luma = 0.299 * r + 0.587 * g + 0.114 * b;
    let shadowMix = clamp(1.0 - luma * 3.0, 0.0, 1.0) * 0.4;
    r = mix(r, luma, shadowMix);
    g = mix(g, luma, shadowMix);
    b = mix(b, luma, shadowMix);

    // ── Idea 2: shadow teal — C-41 in E-6 lifts the shadows toward teal; highlights stay the existing crossover
    let shadowTeal = shadowMix * skew;
    r = clamp(r - shadowTeal * 0.22, 0.0, 1.0);
    g = clamp(g + shadowTeal * 0.05, 0.0, 1.0);
    b = clamp(b + shadowTeal * 0.28, 0.0, 1.0);

    // ── Idea 3: dye-layer development lag — the three emulsion layers form dye at different rates:
    // the bottom cyan-forming layer (red record) trails moving content most, the magenta layer less, the
    // top yellow layer not at all. Held per texel in C as dye densities (pre-grain, so grain is never
    // smeared); real-time decay, validity tag in A.a, history clamped near the live dye so a cut snaps.
    let prevDye = textureLoad(dataTextureC, coord, 0);
    let tNow8 = fract(time / 8.0) * 8.0;
    let tagPos = -150.0 - prevDye.a;
    var dyeK = vec3<f32>(0.0);
    if (tagPos >= 0.0 && tagPos < 0.995) {
        let dtDye = fract((tNow8 - (tagPos / 0.99) * 8.0) / 8.0) * 8.0;
        if (dtDye <= 0.5) {
            dyeK = exp(-dtDye / vec3<f32>(0.10, 0.05, 0.0001));
        }
    }
    let liveDye = vec3<f32>(r, g, b);
    let heldDye = clamp(prevDye.rgb, liveDye - vec3<f32>(0.3), liveDye + vec3<f32>(0.3));
    let dye = clamp(mix(liveDye, heldDye, dyeK), vec3<f32>(0.0), vec3<f32>(1.0));
    r = dye.r;
    g = dye.g;
    b = dye.b;

    // ── Idea 4: edge-fog light piping — stray light pipes along the film base from the rebate and fogs the
    // long edges of the frame warm orange-magenta, strongest at the border, gone a few percent in.
    let edgeDist = min(uv.x, 1.0 - uv.x);
    let edgeFog = (1.0 - smoothstep(0.0, 0.07, edgeDist)) * (0.7 + 0.3 * sin(uv.y * 9.0 + 1.3));
    r = clamp(r + edgeFog * 0.10, 0.0, 1.0);
    g = clamp(g + edgeFog * 0.035, 0.0, 1.0);
    b = clamp(b + edgeFog * 0.02, 0.0, 1.0);

    // Film grain (denser with treble) — per-channel stock
    let grainAmt  = (u.zoom_params.z * 0.08 + treble * 0.04) * (1.0 + regionVoice * 0.3);
    let grainSeed = uv * 3791.3 + vec2<f32>(fract(time * 0.1), fract(time * 0.17 + 0.3));
    let gR = (hash21(grainSeed) - 0.5);
    let gG = (hash21(grainSeed * vec2<f32>(1.17, 0.91) + vec2<f32>(17.1, 9.3)) - 0.5);
    let gB = (hash21(grainSeed * vec2<f32>(0.83, 1.29) + vec2<f32>(3.7, 28.4)) - 0.5);
    // ── Idea 1: density-weighted grain — midtones carry the stock, clear base and dense black stay clean (§12.2A)
    let printLuma = clamp(0.299 * r + 0.587 * g + 0.114 * b, 0.0, 1.0);
    let densityGrain = sqrt(max(printLuma * (1.0 - printLuma), 0.0)) * 2.0;
    let grainW = mix(0.25, 1.0, densityGrain);
    r = clamp(r + gR * grainAmt * grainW, 0.0, 1.0);
    g = clamp(g + gG * grainAmt * 0.85 * grainW, 0.0, 1.0);
    b = clamp(b + gB * grainAmt * 1.12 * grainW, 0.0, 1.0);

    // Vignette
    let vigStrength = u.zoom_params.w * 1.2;
    let vigDist     = length((uv - 0.5) * aspectVec);
    let vig         = 1.0 - smoothstep(0.4, 0.9, vigDist) * vigStrength;
    var finalRGB    = clamp(vec3<f32>(r, g, b) * vig, vec3<f32>(0.0), vec3<f32>(1.0));

    let hi = smoothstep(0.55, 0.92, luma);
    let xproHi = vec3<f32>(0.92, 1.05, 1.10);
    finalRGB = mix(finalRGB, clamp(finalRGB * xproHi, vec3<f32>(0.0), vec3<f32>(1.0)), hi * (0.35 + skew * 0.8));

    // Local enlarger exposure: hover gives a subtle warm lift, holding the
    // mouse develops harder, and click rings leave short chemical flashes.
    let localExposure = clamp(developerLens * heldDevelopment + chemicalRing * 0.22, 0.0, 0.4);
    let localTint = vec3<f32>(0.08, 0.025, -0.035) * localExposure;
    finalRGB = clamp(finalRGB * (1.0 + localExposure * 0.2) + localTint, vec3<f32>(0.0), vec3<f32>(1.0));

    // Alpha: preserve source, boost at high-contrast cross-processed regions
    let crossLuma = dot(finalRGB, vec3<f32>(0.299, 0.587, 0.114));
    let alpha     = clamp(src.a * 0.7 + crossLuma * 0.4 + bass * 0.08, 0.0, 1.0);

    let packed = vec4<f32>(acesToneMap(finalRGB), alpha);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeTexture, coord, packed);
    textureStore(dataTextureA, coord, vec4<f32>(dye, -150.0 - 0.99 * fract(time / 8.0)));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
