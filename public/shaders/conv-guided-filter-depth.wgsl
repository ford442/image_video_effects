// ═══════════════════════════════════════════════════════════════════
//  Guided Filter Depth
//  Category: image
//  Features: advanced-convolution, rgba32float-exploiting, depth-aware, mouse-driven
//  Convolution Type: guided-filter
//  Complexity: High
//  Upgraded: 2026-09-08, 2026-11-15, 2026-12-07
//  Ideas: joint luma range on the depth guide; photo-edge hold when depth misses; spatial Gaussian window; variance-scaled epsilon; anti-halo clamp (§12.2A); rack-focus pull with focus breathing; focus peaking
//  A packing: state — every texel = (focus point x, y, 0, -210 - 0.99*fract(t/8)) (band (-211,-210] tag + clock).
//             C is read at texel (0,0) only (uniform state). writeTexture = ACES display RGB + confidence alpha.
// ═══════════════════════════════════════════════════════════════════
//
//  RGBA32FLOAT EXPLOITATION:
//    RGB: Filtered image (HDR, unclamped during accumulation)
//    Alpha: Filtering confidence — the 'a' coefficient from the guided filter
//           linear model. High |a| means strong edge guidance, low |a| means
//           smooth region. This encodes how "reliable" the filtered result is.
//
//  Uses depth texture as guide for edge-aware filtering that respects
//  object boundaries without bleeding.
//
//  MOUSE INTERACTIVITY:
//    Mouse creates a localized "focus aperture" where the guided filter
//    uses a smaller radius (sharper) and lower epsilon (stronger edges).
//    Far from mouse = dreamy depth-of-field blur with larger radius.
//    Ripples create transient depth discontinuities.
//
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) { return; }
    
    let pixelSize = 1.0 / res;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let pointer = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;
    let pixel = vec2<i32>(global_id.xy);

    // ── Idea 4: rack-focus pull with focus breathing — a focus pull is not instant: the plane of focus is racked to
    // the pointer by a servo with an exact first-order lag (tau 0.15 s; uniform state, read from one C texel, accepted
    // only with this file's tag and 0 < dt <= 0.5 s, otherwise it snaps). While the pull travels between depths the
    // lens "breathes": magnification shifts with the depth still to cover, and settles back to 1 as focus lands.
    let prevS = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -210.0 && prevS.a > -211.0;
    let prevClock = clamp(-210.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5;
    let prevFocus = select(pointer, clamp(prevS.xy, vec2<f32>(-0.5), vec2<f32>(1.5)), validS);
    let mousePos = select(pointer, pointer + (prevFocus - pointer) * exp(-dtS / 0.15), validS);
    let depthToGo = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(pointer, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r
        - textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(mousePos, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let breath = clamp(1.0 + depthToGo * 0.15, 0.96, 1.04);
    let uvRaw = (vec2<f32>(global_id.xy) + 0.5) / res;
    let uv = select(uvRaw, vec2<f32>(0.5) + (uvRaw - vec2<f32>(0.5)) / breath, breath != 1.0);
    
    // Parameters
    let radiusBase = i32(mix(2.0, 8.0, u.zoom_params.x) * (1.0 + bass * 0.25));
    let epsilonBase = mix(0.0001, 0.05, u.zoom_params.y);
    let depthInfluence = u.zoom_params.z;  // How much depth guides the filter
    let mouseInfluence = u.zoom_params.w;
    
    // Mouse focus aperture
    let mouseDist = length(uv - mousePos);
    let mouseFactor = exp(-mouseDist * mouseDist * 6.0) * mouseInfluence;
    let radius = i32(mix(f32(radiusBase), f32(radiusBase) * 0.4, mouseFactor));
    let epsilon = mix(epsilonBase * 3.0, epsilonBase * 0.1, mouseFactor);
    
    // Ripple depth discontinuities
    var rippleDepth = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rPos = ripple.xy;
        let rStart = ripple.z;
        let rElapsed = time - rStart;
        if (rElapsed > 0.0 && rElapsed < 2.5) {
            let rDist = length(uv - rPos);
            let wave = exp(-rDist * rDist * 40.0) * (1.0 - rElapsed / 2.5);
            rippleDepth = rippleDepth + wave;
        }
    }
    
    let maxRadius = min(radius, 7);
    
    let original = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let centerLuma = dot(original.rgb, vec3<f32>(0.299, 0.587, 0.114));

    var sumGuide = 0.0;
    var sumInput = vec3<f32>(0.0);
    var sumGuideInput = vec3<f32>(0.0);
    var sumGuide2 = 0.0;
    var count = 0.0;
    var loCol = original.rgb;
    var hiCol = original.rgb;
    let sigma = max(f32(maxRadius), 1.0);
    
    for (var dy = -maxRadius; dy <= maxRadius; dy++) {
        for (var dx = -maxRadius; dx <= maxRadius; dx++) {
            let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
            let p = clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0));
            let guideVal = textureSampleLevel(readDepthTexture, non_filtering_sampler, p, 0.0).r + rippleDepth * 0.1;
            let inputVal = textureSampleLevel(readTexture, u_sampler, p, 0.0).rgb;
            let sampleLuma = dot(inputVal, vec3<f32>(0.299, 0.587, 0.114));
            let lumaDelta = sampleLuma - centerLuma;
            let lumaW = exp(-(lumaDelta * lumaDelta) / 0.025);
            // ── Idea 1: spatial Gaussian on the same window ──────────
            let spatialW = exp(-f32(dx * dx + dy * dy) / (sigma * sigma * 0.5));
            let w = lumaW * spatialW;
            sumGuide += guideVal * w;
            sumInput += inputVal * w;
            sumGuideInput += inputVal * guideVal * w;
            sumGuide2 += guideVal * guideVal * w;
            count += w;
            loCol = min(loCol, inputVal);
            hiCol = max(hiCol, inputVal);
        }
    }
    
    let meanGuide = sumGuide / max(count, 1.0);
    let meanInput = sumInput / max(count, 1.0);
    let meanGI = sumGuideInput / max(count, 1.0);
    let meanGuide2 = sumGuide2 / max(count, 1.0);
    let varGuide = max(meanGuide2 - meanGuide * meanGuide, 0.0);
    
    // ── Idea 2: variance-scaled epsilon ─────────────────────────────
    // Flat depth keeps the slider's epsilon. Noisy depth regularizes harder.
    let epsLocal = epsilon * (0.4 + varGuide * 6.0);
    // Linear model coefficients: output = a * guide + b
    let a = (meanGI - meanGuide * meanInput) / (varGuide + epsLocal);
    let b = meanInput - a * meanGuide;
    
    let guide = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r + rippleDepth * 0.1;
    // ── Idea 3: anti-halo clamp (§12.2A) ────────────────────────────
    let result = clamp(a * guide + b, loCol - vec3<f32>(0.015), hiCol + vec3<f32>(0.015));
    
    // Confidence = how much the guide influences the result
    let confidence = length(a) * depthInfluence;
    let finalResult = mix(original.rgb, result, depthInfluence);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    
    let lumaN = dot(textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, pixelSize.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
    let depthN = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(uv + vec2<f32>(0.0, pixelSize.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let keepPhoto = smoothstep(0.02, 0.14, abs(lumaN - centerLuma) - abs(depthN - guide));
    let mixed = mix(finalResult, original.rgb, keepPhoto * 0.5);
    let mapped = acesToneMap(mixed * (1.0 + mids * 0.2));
    // ── Idea 5: focus peaking — a viewfinder outlines in-focus edges: inside the (racked) aperture the vertical luma step
    // already fetched above lights a faint warm-white edge, after ACES, on writeTexture only.
    let lumaE = dot(textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(pixelSize.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
    let edgeStep = length(vec2<f32>(lumaE - centerLuma, lumaN - centerLuma));
    let peak = smoothstep(0.03, 0.12, edgeStep) * smoothstep(0.12, 0.4, mouseFactor);
    let peaked = mix(mapped, vec3<f32>(1.0, 0.93, 0.82), peak * 0.25);
    let alpha = clamp(confidence + original.a * 0.2, 0.0, 1.0);
    textureStore(writeTexture, pixel, vec4<f32>(peaked, alpha));
    textureStore(dataTextureA, pixel, vec4<f32>(mousePos, 0.0, -210.0 - 0.99 * (clock / 8.0)));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
