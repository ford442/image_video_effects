// ═══════════════════════════════════════════════════════════════
//  Neon Contour Drag - Warped Edge Detection with Alpha Emission
//  Category: lighting-effects
//  Physics: Emissive edges with UV warp and alpha occlusion
//  Alpha: Core edge = 0.3, Glow = 0.0 (additive)
//  Upgraded: 2026-11-02, 2026-12-07
//  Ideas: edge-tangent glow streaks; bass core pulse; drag shear; glass wall; neon gas afterglow wake
//  A packing: rgb = held tube light (display space, the trace-free ACES colour or its decaying peak),
//             a = -204 - 0.99*fract(t/8) (band (-205,-204] tag + frame clock). C (previous A) read at the same texel.
//             writeTexture = ACES display RGB + emissive alpha.
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Returns (gxLuma, gyLuma, magnitude). Magnitude is exactly the prior scalar
// return value; gxLuma/gyLuma expose the gradient direction for Idea 1.
fn sobel(uv: vec2<f32>, step: vec2<f32>) -> vec3<f32> {
    let t = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, -step.y), 0.0).rgb;
    let b = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, step.y), 0.0).rgb;
    let l = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-step.x, 0.0), 0.0).rgb;
    let r = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(step.x, 0.0), 0.0).rgb;
    let tl = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-step.x, -step.y), 0.0).rgb;
    let tr = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(step.x, -step.y), 0.0).rgb;
    let bl = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-step.x, step.y), 0.0).rgb;
    let br = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(step.x, step.y), 0.0).rgb;
    let gx = -tl + tr - 2.0 * l + 2.0 * r - bl + br;
    let gy = -tl - 2.0 * t - tr + bl + 2.0 * b + br;
    let lumaWeights = vec3<f32>(0.299, 0.587, 0.114);
    return vec3<f32>(dot(gx, lumaWeights), dot(gy, lumaWeights), length(gx) + length(gy));
}

fn hsv2rgb(c: vec3<f32>) -> vec3<f32> {
    let K = vec4<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    var p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, vec3<f32>(0.0), vec3<f32>(1.0)), c.y);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn calculateEmissiveAlpha(glowIntensity: f32, occlusionBalance: f32) -> f32 {
    let coreAlpha = 0.3 * glowIntensity;
    return mix(0.0, coreAlpha, clamp(glowIntensity, 0.0, 1.0) * occlusionBalance);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dims = vec2<f32>(u.config.zw);
    if (global_id.x >= u32(dims.x) || global_id.y >= u32(dims.y)) { return; }
    var uv = vec2<f32>(global_id.xy) / dims;
    let aspect = dims.x / dims.y;
    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let held = step(0.5, u.zoom_config.w);

    let edgeStrength = u.zoom_params.x * 5.0 * (1.0 + bass * 0.5);
    let dragRadius = u.zoom_params.y;
    let glowIntensity = u.zoom_params.z * 2.0 * (1.0 + mids * 0.6) * mix(1.0, 1.35, held);
    let colorShift = u.zoom_params.w + treble * 0.2;
    let occlusionBalance = 0.5;

    let mousePos = u.zoom_config.yz;
    let uv_c = vec2<f32>(uv.x * aspect, uv.y);
    let mouse_c = vec2<f32>(mousePos.x * aspect, mousePos.y);
    let dist = distance(uv_c, mouse_c);

    let warpAmount = smoothstep(dragRadius, 0.0, dist) * mix(0.2, 0.38, held);
    var dir = normalize(uv_c - mouse_c);
    let safeDir = select(vec2<f32>(0.0), dir, dist > 0.001);
    let warpUV = uv - safeDir * warpAmount;

    let stepFine = 1.0 / dims;
    let stepCoarse = stepFine * 3.0;
    let sobelFine = sobel(warpUV, stepFine);
    let sobelCoarse = sobel(warpUV, stepCoarse);
    let edgeBlend = mix(sobelCoarse.z, sobelFine.z, u.zoom_params.x);
    let edge = edgeBlend * (1.0 + edgeStrength * 0.15);

    // Idea 1: edge-tangent glow streaks — walk along the gradient's tangent
    // (perpendicular to the edge normal) and re-sample edge strength there;
    // where the contour keeps going in that direction the streak brightens,
    // so the neon light runs along contours instead of glowing isotropically.
    let edgeDir = sobelFine.xy;
    let edgeDirLen = length(edgeDir);
    let edgeTangent = select(vec2<f32>(1.0, 0.0), vec2<f32>(-edgeDir.y, edgeDir.x) / max(edgeDirLen, 0.0001), edgeDirLen > 0.0001);
    let streakForward = sobel(warpUV + edgeTangent * stepFine * 2.0, stepFine).z;
    let streakBack = sobel(warpUV - edgeTangent * stepFine * 2.0, stepFine).z;
    let tangentStreak = (streakForward + streakBack) * 0.5;

    // ── Idea 1: drag shear ──
    // The pull is radial. Inside the warp disc the contour also smears along the pull's tangent.
    let pullTangent = vec2<f32>(-safeDir.y, safeDir.x);
    let shearStep = pullTangent * warpAmount * 0.06;
    let shearA = sobel(clamp(warpUV + shearStep, vec2<f32>(0.0), vec2<f32>(1.0)), stepFine).z;
    let shearB = sobel(clamp(warpUV - shearStep, vec2<f32>(0.0), vec2<f32>(1.0)), stepFine).z;
    let dragShear = (shearA + shearB) * 0.5;
    let edgeLit = mix(edge, dragShear, smoothstep(0.02, 0.25, warpAmount) * 0.45);

    // ── Idea 2: glass wall ──
    // One texel up the gradient is the lit glass; the dark side is the bore.
    let edgeNormal = select(vec2<f32>(0.0, 1.0), edgeDir / max(edgeDirLen, 0.0001), edgeDirLen > 0.0001);
    let lumaW = vec3<f32>(0.299, 0.587, 0.114);
    let centerLuma = dot(textureSampleLevel(readTexture, u_sampler, clamp(warpUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, lumaW);
    let wallLuma = dot(textureSampleLevel(readTexture, u_sampler, clamp(warpUV + edgeNormal * stepFine, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb, lumaW);
    let glassWall = smoothstep(0.0, 0.06, wallLuma - centerLuma);

    let contourRunner = pow(max(0.0, sin(edge * 28.0 - time * (14.0 + bass * 6.0))), 12.0);
    let hueConveyor = pow(max(0.0, sin(dot(warpUV, vec2<f32>(1.2, 0.7)) * 40.0 - time * (18.0 + treble * 8.0))), 14.0);

    var clickFront = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let delta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
            clickFront += smoothstep(0.02, 0.0, abs(length(delta) - age * 0.35)) * exp(-age * 1.5);
        }
    }

    let hue = fract(time * 0.2 + dist * 2.0 + colorShift + hueConveyor * 0.12);
    let neonColor = hsv2rgb(vec3<f32>(hue, 0.8, 1.0));

    let glow = edgeLit * edgeStrength * glowIntensity * smoothstep(1.0, 0.0, dist * 0.5) * (1.0 + tangentStreak * 0.4);
    var emission = neonColor * glow * (1.0 + contourRunner * 0.35 + clickFront * 0.4);
    emission *= mix(1.0, mix(0.66, 1.22, glassWall), smoothstep(0.08, 0.5, edge));

    // Idea 2: bass core pulse — the inverted "pupil" at the cursor visibly
    // grows and shrinks on the beat instead of sitting at a fixed radius.
    let hotCore = smoothstep(0.05 + bass * 0.05, 0.0, dist);
    emission = mix(emission, vec3<f32>(1.0) - emission, hotCore * 0.5);

    let glowStrength = length(emission);
    let finalAlpha = calculateEmissiveAlpha(glowStrength, occlusionBalance);
    let display = aces(clamp(emission, vec3<f32>(0.0), vec3<f32>(12.0)));
    let coord = vec2<i32>(global_id.xy);

    // ── Idea 5: neon gas afterglow wake — ionised gas keeps glowing for a moment after the drive moves on. A holds the
    // tube light per channel (display space); it decays in real time (tau 0.15 s) and only the deficit (held - now) is
    // added, after ACES, on writeTexture only. Runners leave tails and a moving pointer leaves a neon wake; a steady
    // contour has held == now, so nothing is added.
    let prevS = textureLoad(dataTextureC, coord, 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -204.0 && prevS.a > -205.0;
    let prevClock = clamp(-204.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5;
    let decayed = select(vec3<f32>(0.0), clamp(prevS.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * exp(-dtS / 0.15), validS);
    let heldLight = max(display, decayed);
    let wakeRGB = min(display + (heldLight - display) * 0.5, vec3<f32>(1.0));

    textureStore(writeTexture, coord, vec4<f32>(wakeRGB, finalAlpha));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(heldLight, -204.0 - 0.99 * (clock / 8.0)));
}
