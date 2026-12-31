// ═══════════════════════════════════════════════════════════════════
//  Long Exposure Light Painting
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, temporal, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-30, 2026-12-30
//  Ideas: reciprocity-law fade; highlight-only plate mix; light-trail tangent; reciprocity color
//  Ideas (2026-12-30): torch; flash prints the scene; aperture stars
//  A packing: raw HDR exposure RGB (C is previous accumulation); A.a = exposure density
// ═══════════════════════════════════════════════════════════════════
//  zoom_params: x=accumulation_speed, y=decay_rate, z=glow_radius, w=threshold
//  KEEP: positional eraser, ripple flashes, 4-tap C glow, FFT band decay

#include "_prelude.wgsl"

fn luminance(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// The plate holds at most this much exposure.
const PLATE_MAX: f32 = 1.5;

// Film shoulder: new light adds less the fuller the plate already is, so hot
// areas keep their colour instead of clipping to one white.
fn expose(plate: vec3<f32>, light: vec3<f32>) -> vec3<f32> {
    let room = clamp(1.0 - plate / PLATE_MAX, vec3<f32>(0.0), vec3<f32>(1.0));
    return plate + (vec3<f32>(PLATE_MAX) - plate) * (1.0 - exp(-light * room / PLATE_MAX));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res   = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let uv    = (vec2<f32>(gid.xy) + 0.5) / res;

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let time   = u.config.x;
    let aspect = res.x / max(res.y, 1.0);

    let current  = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let curRGB   = current.rgb * (1.0 + bass * 0.4);

    let prevAccum = textureLoad(dataTextureC, coord, 0);
    let prevRGB   = prevAccum.rgb;

    let threshold  = 0.05 + u.zoom_params.w * 0.35;
    let luma       = luminance(curRGB);
    let aboveThresh = clamp((luma - threshold) / max(1.0 - threshold, 0.001), 0.0, 1.0);

    let accumSpeed = 0.04 + u.zoom_params.x * 0.20;
    let contribution = curRGB * aboveThresh * accumSpeed * (1.0 + treble * 0.25);

    // The depth map is 0 = near, 1 = far. The torch and the flash both stand at
    // the camera, so near things catch more of their light.
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let nearness = clamp(1.0 - depth, 0.0, 1.0);

    let bandIdx   = clamp(u32(uv.y * 8.0), 0u, 7u) + 1u;
    let bandDrift = extraBuffer[4u + bandIdx * 12u] * 0.002;
    let decayRate = 0.97 + u.zoom_params.y * 0.029 + bandDrift;
    // Idea 1 — reciprocity-law fade: dim trails die faster than hot ones.
    let prevLuma = luminance(prevRGB);
    let recip = mix(0.92, 1.0, smoothstep(0.05, 0.85, prevLuma));
    // ── Idea 2: reciprocity color ───────────────────────────────────
    // Dim latent image shifts cool; the hot core keeps its color.
    // Amount rides the existing decay slider.
    let cool = vec3<f32>(0.82, 0.92, 1.08);
    let coolMix = (1.0 - smoothstep(0.05, 0.7, prevLuma)) * u.zoom_params.y * 0.35;
    let decayed   = prevRGB * clamp(decayRate * recip, 0.90, 0.999) * mix(vec3<f32>(1.0), cool, coolMix);

    let mouseDown  = u.zoom_config.w;
    let mUV        = u.zoom_config.yz;
    let brushDist  = length(vec2<f32>((uv.x - mUV.x) * aspect, uv.y - mUV.y));
    let brush      = 1.0 - smoothstep(0.0, 0.25, brushDist);

    // Clicks. The press that fires a flash also holds the eraser down, so the
    // eraser waits a third of a second where a flash has just gone off.
    var popLight = vec3<f32>(0.0);
    var freshFlash = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple  = u.ripples[i];
        let elapsed = time - ripple.z;
        let live = f32(elapsed > 0.0 && elapsed < 1.5);
        let rDist = length(vec2<f32>((uv.x - ripple.x) * aspect, uv.y - ripple.y));
        let blob  = smoothstep(0.25, 0.0, rDist) * exp(-max(elapsed, 0.0) * 2.0) * live;
        let warm  = vec3<f32>(1.0, 0.9, 0.75);
        popLight += warm * blob * 0.12;
        // ── Idea (2026-12-30): flash prints the scene ───────────────
        // The pop lasts a tenth of a second and freezes the photo onto the
        // plate. It falls off with distance: near things burn in, the
        // background hardly shows.
        let reach = exp(-rDist * rDist * 5.0) * (0.12 + 0.88 * nearness * nearness);
        let pop = smoothstep(0.12, 0.0, elapsed) * live;
        popLight += current.rgb * reach * pop * 0.55;
        freshFlash = max(freshFlash, smoothstep(0.4, 0.25, elapsed) * smoothstep(0.45, 0.3, rDist) * live);
    }

    let resetMix   = clamp(mouseDown * (0.015 + brush * 0.985), 0.0, 1.0) * (1.0 - freshFlash);
    let afterReset = mix(decayed, vec3<f32>(0.0), resetMix);

    var accumulated = expose(afterReset, contribution);
    accumulated = expose(accumulated, popLight);

    // ── Idea (2026-12-30): torch ────────────────────────────────────
    // Light painting proper: with the shutter open, the photographer walks a
    // torch over the dark foreground. The hovering pointer is a soft beam, and
    // what lies under it exposes even below the threshold. Holding the button
    // still erases.
    let beam = exp(-brushDist * brushDist * 38.0) * (1.0 - mouseDown);
    let unlit = (1.0 - aboveThresh) * (1.0 - aboveThresh);
    let torchLight = curRGB * vec3<f32>(5.0, 4.4, 3.4) * beam * accumSpeed * (0.4 + 0.6 * nearness);
    accumulated = expose(accumulated, torchLight * unlit * unlit);

    let glowR  = max(0.002, u.zoom_params.z * 0.008) * res.x;
    let gStep  = clamp(i32(glowR), 1, 64);
    let gMax   = vec2<i32>(res) - vec2<i32>(1);
    var glow   = accumulated;
    glow += textureLoad(dataTextureC, clamp(coord + vec2<i32>(gStep, 0), vec2<i32>(0), gMax), 0).rgb;
    glow += textureLoad(dataTextureC, clamp(coord + vec2<i32>(-gStep, 0), vec2<i32>(0), gMax), 0).rgb;
    glow += textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, gStep), vec2<i32>(0), gMax), 0).rgb;
    glow += textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, -gStep), vec2<i32>(0), gMax), 0).rgb;
    let glowAmt  = (0.1 + mids * 0.3) * u.zoom_params.z;
    // The glow spreads light, it does not make any: a gain above 1 here fed
    // itself and grew every lamp into a square.
    accumulated   = mix(accumulated, glow * (1.0 / 5.0), clamp(glowAmt, 0.0, 0.5));

    // ── Idea 1: light-trail tangent ─────────────────────────────────
    // The plate's own luminance gradient points along the stroke. One
    // extra exact load continues the streak in that direction.
    let trailStep = max(gStep / 2, 1);
    let lumXp = luminance(textureLoad(dataTextureC, clamp(coord + vec2<i32>(trailStep, 0), vec2<i32>(0), gMax), 0).rgb);
    let lumXm = luminance(textureLoad(dataTextureC, clamp(coord - vec2<i32>(trailStep, 0), vec2<i32>(0), gMax), 0).rgb);
    let lumYp = luminance(textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, trailStep), vec2<i32>(0), gMax), 0).rgb);
    let lumYm = luminance(textureLoad(dataTextureC, clamp(coord - vec2<i32>(0, trailStep), vec2<i32>(0), gMax), 0).rgb);
    let grad = vec2<f32>(lumXp - lumXm, lumYp - lumYm);
    let gradLen = length(grad);
    let trailDir = grad / max(gradLen, 0.001);
    let trailCoord = clamp(
        coord + vec2<i32>(i32(round(trailDir.x * f32(trailStep))), i32(round(trailDir.y * f32(trailStep)))),
        vec2<i32>(0), gMax);
    let trailCol = textureLoad(dataTextureC, trailCoord, 0).rgb;
    let trailAmt = smoothstep(0.02, 0.2, gradLen) * u.zoom_params.z * aboveThresh;
    accumulated = mix(accumulated, max(accumulated, trailCol * 0.97), trailAmt * 0.35);

    let sparkleMask = smoothstep(0.9, 1.4, luminance(accumulated));
    let shimmer     = 0.5 + 0.5 * sin(time * 9.0 + uv.x * 61.0 + uv.y * 47.0);
    accumulated     = clamp(accumulated + accumulated * sparkleMask * shimmer * treble * 0.15, vec3<f32>(0.0), vec3<f32>(PLATE_MAX));

    // Idea 2 — highlight-only plate: live frame prints through the hottest traces.
    let plateMix = aboveThresh * 0.22;
    var plateRGB = mix(accumulated, max(accumulated, curRGB), plateMix);

    // ── Idea (2026-12-30): aperture stars ───────────────────────────
    // A stopped-down iris has straight blades, and light bends around them:
    // six thin rays on every small hot point. A tap counts only when it is hot
    // and the plate on both sides of the ray is not, so broad bright areas stay clean.
    var star = vec3<f32>(0.0);
    let unit = res.y / 528.0;
    // Few taps, each pixel starting at its own fixed offset: fine still grain instead of beads.
    let start = fract(52.9829189 * fract(dot(vec2<f32>(coord), vec2<f32>(0.06711056, 0.00583715))));
    for (var blade = 0; blade < 6; blade = blade + 1) {
        let ang = 0.2618 + f32(blade) * 1.0471976;
        let ray = vec2<f32>(cos(ang), sin(ang));
        let beside = vec2<f32>(-ray.y, ray.x) * 11.0 * unit;
        for (var i = 0; i < 5; i = i + 1) {
            let along = f32(i) + start;
            let at = vec2<f32>(coord) + ray * (2.0 + along * 8.5) * unit;
            let hot = textureLoad(dataTextureC, clamp(vec2<i32>(round(at)), vec2<i32>(0), gMax), 0);
            let heat = smoothstep(0.74, 0.92, luminance(hot.rgb));
            if (heat <= 0.0) { continue; }
            let sideA = textureLoad(dataTextureC, clamp(vec2<i32>(round(at + beside)), vec2<i32>(0), gMax), 0).a;
            let sideB = textureLoad(dataTextureC, clamp(vec2<i32>(round(at - beside)), vec2<i32>(0), gMax), 0).a;
            let fade = 1.0 - along / 5.0;
            star += hot.rgb * heat * smoothstep(0.3, 0.08, max(sideA, sideB)) * fade * fade;
        }
    }
    plateRGB += star * 0.42 * (0.4 + 1.6 * u.zoom_params.z);

    let mapped = plateRGB / (plateRGB + vec3<f32>(1.0));
    let finalRGB = aces(mapped);
    let accumLuma = luminance(finalRGB);
    let alpha     = clamp(accumLuma * 1.4 + bass * 0.08 + aboveThresh * 0.15, 0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(finalRGB, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(accumulated, clamp(luminance(accumulated), 0.0, 1.0)));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
