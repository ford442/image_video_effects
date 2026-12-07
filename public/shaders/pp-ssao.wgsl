// ═══════════════════════════════════════════════════════════════════
//  PP SSAO
//  Category: post-processing
//  Features: depth-aware, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-15, 2026-12-07
//  Ideas: cosine-weighted hemisphere; bent-normal color bleed; depth bias; horizon mix; temporal kernel accumulation
//  A packing: state (accumulated raw AO, centre depth, 0, -235 - 0.99*fract(t/8) band tag + clock); C (previous A) read at the same texel
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn random(uv: vec2<f32>) -> f32 {
    return fract(sin(dot(uv, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn getNormalFromDepth(uv: vec2<f32>, invRes: vec2<f32>) -> vec3<f32> {
    let center = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let left = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(invRes.x, 0.0), 0.0).r;
    let right = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(invRes.x, 0.0), 0.0).r;
    let top = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(0.0, invRes.y), 0.0).r;
    let bottom = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(0.0, invRes.y), 0.0).r;
    return normalize(vec3<f32>(left - right, top - bottom, 0.01));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    let coord = vec2<i32>(global_id.xy);
    if (f32(coord.x) >= resolution.x || f32(coord.y) >= resolution.y) {
        return;
    }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let invRes = 1.0 / resolution;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let held = step(0.5, u.zoom_config.w);
    let mouseDelta = (uv - u.zoom_config.yz) * vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
    let pointerField = exp(-dot(mouseDelta, mouseDelta) * 18.0) * held;

    var clickFront = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var rippleIndex: u32 = 0u; rippleIndex < rippleCount; rippleIndex = rippleIndex + 1u) {
        let ripple = u.ripples[rippleIndex];
        let rippleAge = max(time - ripple.z, 0.0);
        let front = abs(distance(uv, ripple.xy) - rippleAge * (0.20 + bass * 0.10));
        clickFront += exp(-front * 120.0) * exp(-rippleAge * 1.6);
    }

    let scanPacket = pow(max(0.0, sin((uv.y + uv.x * 0.27) * 58.0 - time * (14.0 + mids * 7.0))), 16.0);
    let kernelPulse = 0.5 + 0.5 * sin(uv.x * 31.0 + uv.y * 19.0 - time * (9.0 + treble * 6.0));
    let radius = (0.01 + u.zoom_params.x * 0.05) * (1.0 + pointerField * 0.45 + bass * 0.18);
    let intensity = u.zoom_params.y * (1.0 + clickFront * 0.35 + mids * 0.20);
    let quality = u.zoom_params.z;
    let colorBleed = u.zoom_params.w;

    var sampleCount: i32 = 4;
    sampleCount = select(sampleCount, 8, quality >= 0.33);
    sampleCount = select(sampleCount, 16, quality >= 0.66);

    let centerDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let centerNormal = getNormalFromDepth(uv, invRes);
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

    var occlusion = 0.0;
    var colorInfluence = vec3<f32>(0.0);
    var bent = vec2<f32>(0.0);
    var weightSum = 0.0;
    var horizon = 0.0;
    // ── Idea 1: depth bias ─────────────────────────────────────────
    // Flat walls stop self-occluding. Radius still sets the scale.
    let depthBias = 0.0015 + radius * 0.06;

    for (var i: i32 = 0; i < sampleCount; i = i + 1) {
        let angle = f32(i) / f32(sampleCount) * 6.28318 + random(uv + f32(i)) * 0.5 + time * (0.75 + treble * 0.35);
        let dist = radius * (0.5 + random(uv * 2.0 + f32(i)) * 0.5);
        let offset = vec2<f32>(cos(angle), sin(angle)) * dist;
        let sampleUV = clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0));
        let inBounds = f32(uv.x + offset.x >= 0.0 && uv.x + offset.x <= 1.0 && uv.y + offset.y >= 0.0 && uv.y + offset.y <= 1.0);

        let sampleDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, sampleUV, 0.0).r;
        let sampleColor = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
        let depthDiff = sampleDepth - centerDepth;
        let offsetDir = vec3<f32>(offset.x, offset.y, 0.002);
        let cosine = max(dot(centerNormal, normalize(offsetDir)), 0.0);
        let occluding = f32(depthDiff < -depthBias && depthDiff > -radius * 2.0) * inBounds;
        let falloff = (1.0 - smoothstep(0.0, radius, -depthDiff)) * cosine;
        let occW = falloff * occluding;
        occlusion += occW;
        colorInfluence += sampleColor * occW;
        weightSum += occW;
        bent += offset * (1.0 - occluding) * inBounds * cosine;
        // ── Idea 2: horizon angle from the same tap ────────────────
        let rise = max(-depthDiff - depthBias, 0.0);
        let elev = atan2(rise, max(dist, 0.0005));
        horizon = max(horizon, elev * inBounds);
    }

    let countAO = clamp(occlusion / max(f32(sampleCount), 1.0), 0.0, 1.0);
    let horizonAO = clamp(sin(horizon), 0.0, 1.0);
    let rawAO = mix(countAO, max(countAO, horizonAO * 0.85), 0.55);
    // ── Idea 3: temporal kernel accumulation — the sample kernel rotates every frame, so one frame's estimate is noisy;
    // accumulate the raw AO over real time (tau 0.3 s) and reject history where the depth moved (disocclusion).
    let prevS = textureLoad(dataTextureC, coord, 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -235.0 && prevS.a > -236.0;
    let prevClock = clamp(-235.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5 && abs(prevS.g - centerDepth) < 0.02;
    let blendW = select(1.0, 1.0 - exp(-dtS / 0.3), validS);
    let accumAO = mix(clamp(prevS.r, 0.0, 1.0), rawAO, blendW);
    occlusion = accumAO * intensity;
    let ao = 1.0 - occlusion;
    var finalColor = src.rgb * (0.5 + 0.5 * ao);

    let bleedSrc = colorInfluence / max(weightSum, 0.001);
    let bentDir = bent / max(length(bent), 0.0001);
    let bentUV = clamp(uv + bentDir * radius * 0.65, vec2<f32>(0.0), vec2<f32>(1.0));
    let bentColor = textureSampleLevel(readTexture, u_sampler, bentUV, 0.0).rgb;
    let bleedColor = mix(bleedSrc, bentColor, 0.45);
    finalColor = mix(finalColor, finalColor * bleedColor * 1.5, occlusion * colorBleed);

    finalColor += vec3<f32>(0.10, 0.24, 0.48) * scanPacket * (0.05 + colorBleed * 0.16 + mids * 0.12);
    finalColor += vec3<f32>(0.65, 0.32, 0.12) * clickFront * (0.04 + colorBleed * 0.12);
    finalColor *= 1.0 - kernelPulse * occlusion * (0.04 + treble * 0.08);
    finalColor = aces(max(finalColor, vec3<f32>(0.0)));

    let alpha = clamp(src.a * 0.35 + occlusion * 0.55 + pointerField * 0.15 + clickFront * 0.12, 0.0, 1.0);
    let outColor = vec4<f32>(finalColor, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(centerDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(accumAO, centerDepth, 0.0, -235.0 - 0.99 * (clock / 8.0)));
}
