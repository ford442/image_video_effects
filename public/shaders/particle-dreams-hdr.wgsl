// ═══════════════════════════════════════════════════════════════════
//  particle-dreams-hdr
//  Category: advanced-hybrid
//  Features: multi-pass-accumulation, hdr-bloom, mouse-driven, depth-aware, upgraded-rgba
//  Complexity: Very High
//  Chunks From: particle_dreams_alpha (layer accumulation, flow noise), alpha-hdr-bloom-chain (HDR bloom, ACES tone map)
//  Created: 2026-04-18
//  Upgraded: 2026-10-25, 2026-12-06, 2026-12-07
//  Ideas: energy-conserving bloom (§12.2F); hollow vortex eye; layer parallax; pupil rim; dream motes; six-blade bloom; warp-streak afterglow; mote twinkle
//  A packing: STATE (r = held tunnel highlight, display luma; g = frame clock, time mod 8 s; b = 0; a = tag -110.5,
//             band (-111,-110]). C (previous A) is read by the warp-streak afterglow.
// ═══════════════════════════════════════════════════════════════════
//  Particle Dreams with HDR Bloom Chain
//  Accumulates 5 depth-layered samples with flow noise and vortex
//  distortion, then applies HDR bloom based on per-layer exposure.
//  Final output is ACES tone mapped with bloom composited.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn ping_pong(a: f32) -> f32 {
    return 1.0 - abs(fract(a * 0.5) * 2.0 - 1.0);
}

fn ping_pong_v2(v: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(ping_pong(v.x), ping_pong(v.y));
}

fn hash21(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
    p3 = p3 + dot(p3, p3 + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u2 = f * f * (vec2<f32>(3.0) - 2.0 * f);
    return mix(
        mix(hash21(i + vec2<f32>(0.0, 0.0)), hash21(i + vec2<f32>(1.0, 0.0)), u2.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u2.x),
        u2.y
    );
}

// ═══ CHUNK: ACES tone map (from alpha-hdr-bloom-chain.wgsl) ═══
fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(gid.x) >= resolution.x || f32(gid.y) >= resolution.y) { return; }

    let uv = vec2<f32>(gid.xy) / resolution;
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let time = u.config.x;
    let zoom_time = u.zoom_config.x;
    let zoom_center = u.zoom_config.yz;
    let mousePos = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));

    let bloomRadius = mix(0.01, 0.08, u.zoom_params.x);
    let bloomIntensity = u.zoom_params.y * 2.0;
    let toneMapExp = mix(0.5, 2.0, u.zoom_params.z);
    let fogDensity = u.zoom_params.w;

    // ═══ CHUNK: Layer accumulation (from particle_dreams_alpha.wgsl) ═══
    var accumulatedColor = vec3<f32>(0.0);
    var accumulatedDepth = 0.0;
    var totalWeight = 0.0;

    for (var i: i32 = 0; i < 5; i = i + 1) {
        let layerDepth = f32(i) / f32(5 - 1);
        // RESCUE: layer zoom was fract(time * mix(radius, intensity)), so the bloom
        // sliders scaled absolute time. Default rates stay 0.30 + 0.20*depth.
        let rate = 0.30 + layerDepth * 0.20;
        let phase = (u.zoom_params.x - 0.30) * 1.6 + (u.zoom_params.y - 0.50) * layerDepth * 1.6;
        let layerZoom = 1.0 + fract(zoom_time * rate + phase) * 4.0;
        let toCenter = uv - zoom_center;
        let angle = atan2(toCenter.y, toCenter.x);
        let dist = length(toCenter);
        let vortexStrength = 0.3 / (dist + 0.1);
        let spinAngle = vortexStrength * layerDepth * (1.0 - layerDepth);
        let rotatedUV = vec2<f32>(
            cos(spinAngle) * toCenter.x - sin(spinAngle) * toCenter.y,
            sin(spinAngle) * toCenter.x + cos(spinAngle) * toCenter.y
        ) + zoom_center;
        let flowUV = rotatedUV + vec2<f32>(noise(rotatedUV * 6.0 + vec2<f32>(time * 0.15, 0.0)), noise(rotatedUV * 6.0 + vec2<f32>(0.0, time * 0.15))) * 0.015 * layerDepth;
        let transformed = (flowUV - zoom_center) / vec2<f32>(layerZoom) + zoom_center;
        // ── Idea: layer parallax. Deeper layers step off the shared sample.
        let shifted = transformed + vec2<f32>(0.02, -0.012) * layerDepth;
        let sampleColor = textureSampleLevel(readTexture, u_sampler, ping_pong_v2(shifted), 0.0).xyz;
        let sampleDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, ping_pong_v2(shifted), 0.0).x;
        let density = exp(-layerDepth * 1.5);
        // ── Idea: hollow vortex eye ──
        // dist is already the spin radius. The tunnel keeps a pupil at the center.
        let eye = smoothstep(0.015, 0.16, dist);
        let weight = density * (1.0 + sampleDepth * 0.5) * mix(0.22, 1.0, eye);
        accumulatedColor += sampleColor * weight;
        accumulatedDepth += sampleDepth * weight;
        totalWeight += weight;
    }

    let baseColor = accumulatedColor / vec3<f32>(max(totalWeight, 0.0001));
    let baseDepth = accumulatedDepth / max(totalWeight, 0.0001);

    // ═══ CHUNK: HDR bloom (from alpha-hdr-bloom-chain.wgsl) ═══
    let maxChannel = max(baseColor.r, max(baseColor.g, baseColor.b));
    // RESCUE: max(channel-1, 0) is zero on an LDR photo, so the bloom kernel never fired.
    let exposure = max(0.0, maxChannel - 0.88);

    var bloom = vec3<f32>(0.0);
    var bloomWeight = 0.0;
    let bloomSamples = 16;
    for (var i: i32 = 0; i < bloomSamples; i = i + 1) {
        let angle = f32(i) * 6.283185307 / f32(bloomSamples);
        let radius = bloomRadius * (1.0 + f32(i % 4) * 0.5);
        let offset = vec2<f32>(cos(angle), sin(angle)) * radius;
        let sampleUV = clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0));
        let neighbor = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
        let neighborMax = max(neighbor.r, max(neighbor.g, neighbor.b));
        let neighborExposure = max(0.0, neighborMax - 0.88);
        // ── Idea: six-blade bloom. The disc is the same 16 taps; a six-fold
        // aperture weights them. Radius still sets the reach.
        let blade = 0.72 + 0.28 * cos(angle * 6.0);
        let weight = exp(-f32(i % 4) * 0.5) * blade;
        bloom += neighbor * neighborExposure * weight;
        bloomWeight += neighborExposure * weight;
    }
    if (bloomWeight > 0.001) {
        bloom /= bloomWeight;
    }
    bloom *= bloomIntensity;

    // Depth-based chromatic aberration (from particle_dreams_alpha)
    let chroma = 0.02;
    let r = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(chroma * baseDepth, 0.0), 0.0).x;
    let g = textureSampleLevel(readTexture, u_sampler, uv, 0.0).y;
    let b = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(chroma * baseDepth, 0.0), 0.0).z;
    let chromaticColor = vec3<f32>(r, g, b);

    // ── Idea: energy-conserving bloom (§12.2F) ──
    // The source gives up part of the spread, then the spread is added back.
    let spread = bloom;
    let srcKept = max(chromaticColor - spread * 0.45, vec3<f32>(0.0));
    var hdrColor = srcKept + spread;
    // ── Idea: pupil rim. The hollow eye already darkens the centre; this is the lip.
    let pupilDist = length(uv - zoom_center);
    let iris = smoothstep(0.03, 0.07, pupilDist) * (1.0 - smoothstep(0.07, 0.14, pupilDist));
    hdrColor = hdrColor + chromaticColor * iris * 0.45;
    // ── Idea: dream motes. Specks ride the layer flow clock and stay out of the pupil.
    let moteField = noise(uv * 42.0 + vec2<f32>(time * 0.15, -time * 0.11));
    // ── Idea: mote twinkle. Each mote cell blinks on its own phase, like dust catching light.
    let moteCell = floor(uv * 42.0 + vec2<f32>(time * 0.15, -time * 0.11));
    let twinkle = 0.55 + 0.45 * sin(time * 3.1 + hash21(moteCell) * 6.2831853);
    let mote = smoothstep(0.86, 0.96, moteField) * twinkle;
    let pupilOpen = smoothstep(0.02, 0.09, pupilDist);
    hdrColor = hdrColor + vec3<f32>(1.0, 0.94, 0.82) * mote * bloomIntensity * 0.55 * pupilOpen;

    // Mouse bloom boost
    let mouseDist = length(uv - mousePos);
    let mouseDown = u.zoom_config.w;
    let mouseGlow = smoothstep(0.2, 0.0, mouseDist) * mouseDown * 2.0;
    hdrColor += vec3<f32>(mouseGlow * 0.5, mouseGlow * 0.3, mouseGlow * 0.1);

    // Ripple flash
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rDist = length(uv - ripple.xy);
        let age = time - ripple.z;
        if (age < 0.5 && rDist < 0.1) {
            let flash = smoothstep(0.1, 0.0, rDist) * max(0.0, 1.0 - age * 2.0);
            hdrColor += vec3<f32>(flash * 2.0, flash * 1.5, flash);
        }
    }

    // Edge glow from depth gradient
    let ps = vec2<f32>(1.0 / resolution.x, 1.0 / resolution.y);
    let depthX = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(ps.x, 0.0), 0.0).x;
    let depthY = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(0.0, ps.y), 0.0).x;
    let depthGrad = length(vec2<f32>(depthX - baseDepth, depthY - baseDepth));
    // RESCUE: exp(-|grad|) lit the smooth regions. The rim is the gradient.
    let edgeGlow = (1.0 - exp(-depthGrad * 40.0)) * baseDepth * 1.2;
    let finalColor = hdrColor + vec3<f32>(edgeGlow, edgeGlow * 0.8, edgeGlow * 0.6);

    // Fog
    let fog = exp(-baseDepth * fogDensity * 3.0);
    let fogColor = vec3<f32>(0.02, 0.05, 0.1);
    let outColor = mix(finalColor, fogColor, 1.0 - fog);

    // Tone map
    let ldrColor = toneMapACES(max(outColor, vec3<f32>(0.0)) * toneMapExp);

    let bloomAmt = clamp(length(spread), 0.0, 1.0);
    let cover = clamp(totalWeight / 5.0, 0.0, 1.0);
    let alpha = clamp(0.12 + cover * 0.4 + bloomAmt * 0.32 + (1.0 - fog) * 0.22, 0.0, 1.0);

    // ── Idea: warp-streak afterglow ──
    // The five layers fly outward through the tunnel. The eye keeps the bright layer
    // highlights a moment longer, so they stretch into radial warp streaks behind
    // their own motion. A holds the highlight (display luma), not colour: only the
    // deficit (held - now) is drawn, after ACES, so a still frame adds nothing.
    let hlNow = max(dot(ldrColor, vec3<f32>(0.2126, 0.7152, 0.0722)) - 0.3, 0.0) * 1.4;
    let prevA = textureLoad(dataTextureC, coord, 0);
    let clockNow = time - floor(time / 8.0) * 8.0;
    let dtHold = fract((clockNow - prevA.g) / 8.0) * 8.0;
    let tagOk = prevA.a <= -110.0 && prevA.a > -111.0;
    let holdOk = tagOk && dtHold <= 0.5;
    let heldPrev = select(0.0, clamp(prevA.r, 0.0, 1.0) * exp(-dtHold / 0.18), holdOk);
    let held = max(hlNow, heldPrev);
    let streak = clamp(held - hlNow, 0.0, 1.0);
    let streakCol = vec3<f32>(1.0, 0.9, 0.74) * streak;
    let shown = min(ldrColor + streakCol * (vec3<f32>(1.0) - ldrColor) * 1.6, vec3<f32>(1.0));

    // A = state (held highlight, clock, tag). Display is the tone-mapped frame.
    textureStore(dataTextureA, coord, vec4<f32>(held, clockNow, 0.0, -110.5));
    textureStore(writeTexture, coord, vec4<f32>(shown, alpha));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
