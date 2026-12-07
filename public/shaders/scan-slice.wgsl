// ═══════════════════════════════════════════════════════════════════
//  Scan Slice
//  Category: interactive-mouse
//  Features: multi-slice, hyperbolic-decay, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-05-23
//  Upgraded: 2026-05-23, 2026-11-09, 2026-12-07
//  Ideas: slit-scan stretch (content pulled toward the winning slice's centre column); per-channel slit aperture (R/B slice masks shifted by Aberration → coloured edge fringe); scan-lamp wake (C read: held lamp line, real-time decay); line-sensor fixed-pattern streaks
//  A packing: state — r = held lamp line (pow(maxBand, 8)), g = frame clock (time mod 8 s), b = 0, a = tag -130.5 (band (-131,-130]);
//             C = previous frame's A (read per texel). writeTexture keeps ACES display + HEAD's alpha.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=Width, y=OffsetScale, z=Aberration, w=BgDimming

const PI:  f32 = 3.14159265358979323846;
const PHI: f32 = 1.61803398874989484820;

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }

    let resolution = u.config.zw;
    let coord = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let sliceWidthBase = u.zoom_params.x * 0.2 + 0.01;
    let offsetParam    = u.zoom_params.y;
    let aberration     = u.zoom_params.z * 0.03;
    let dimming        = clamp(u.zoom_params.w, 0.0, 1.0);

    let rawMouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    // Weighted scanner head motion in persistent-safe state slots.
    let hasSpringState = arrayLength(&extraBuffer) > 138u;
    var mouse = rawMouse;
    if (hasSpringState && extraBuffer[138] > 0.5) {
        mouse = vec2<f32>(extraBuffer[133], extraBuffer[134]);
    }
    if (global_id.x == 0u && global_id.y == 0u && hasSpringState) {
        var springPos = mouse;
        var springVel = vec2<f32>(extraBuffer[135], extraBuffer[136]);
        if (extraBuffer[138] <= 0.5) {
            springPos = rawMouse;
            springVel = vec2<f32>(0.0);
        } else {
            let dt = clamp(time - extraBuffer[137], 0.001, 0.05);
            let omega = 9.0;
            let accel = (rawMouse - springPos) * (omega * omega) - springVel * (2.0 * omega);
            springVel += accel * dt;
            springPos += springVel * dt;
        }
        extraBuffer[133] = springPos.x;
        extraBuffer[134] = springPos.y;
        extraBuffer[135] = springVel.x;
        extraBuffer[136] = springVel.y;
        extraBuffer[137] = time;
        extraBuffer[138] = 1.0;
    }

    let sliceCount = i32(clamp(2.0 + bass * 5.0 + mouseDown * 3.0, 1.0, 7.0));
    var maxBand = 0.0;
    var bestOffset = 0.0;
    var bestIndex = 0.0;
    var bestCenter = mouse.x;          // centre + half-width (uv.x) of the winning slice —
    var bestHalfW = sliceWidthBase;    // the intermediates the competition used to throw away
    var bestLive = 0.0;                // 1 when the winner is an active slice / a live click

    for (var i = 0; i < 7; i++) {
        let sliceIndex = f32(i) - 0.5 * f32(sliceCount - 1);
        let phase = sliceIndex * 0.07 * PHI;
        let center = mouse.x + phase * sin(time * 0.6 + sliceIndex);
        let width = sliceWidthBase * (1.0 - 0.08 * abs(sliceIndex));
        let dx = abs(uv.x - center);
        let band = max(0.0, 1.0 - dx / max(width, 1e-4));
        let bandSmooth = smoothstep(0.0, 1.0, band);

        let activeMask = select(0.0, 1.0, i < sliceCount);
        let effectiveBand = bandSmooth * activeMask;
        let isBetter = step(maxBand, effectiveBand);

        let candidateOffset = (mouse.y - 0.5) * (offsetParam * 2.0)
                            + sin(time * (1.0 + sliceIndex * 0.3)) * 0.05 * sliceIndex;

        maxBand = mix(maxBand, effectiveBand, isBetter);
        bestOffset = mix(bestOffset, candidateOffset, isBetter);
        bestIndex = mix(bestIndex, sliceIndex, isBetter);
        bestCenter = mix(bestCenter, center, isBetter);
        bestHalfW = mix(bestHalfW, max(width, 1e-4), isBetter);
        bestLive = mix(bestLive, activeMask, isBetter);
    }

    // Clicks stamp short-lived independent scan slices at normalized ripple
    // positions. The strongest click band competes with the sprung slice bank.
    let aspect = resolution.x / max(resolution.y, 0.001);
    var clickGlow = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri++) {
        let rp = u.ripples[ri];
        let age = time - rp.z;
        let safeAge = max(age, 0.0);
        let live = step(0.0, age) * (1.0 - step(1.5, age));
        let clickWidth = sliceWidthBase * (0.8 + safeAge * 0.5);
        let clickBand = smoothstep(0.0, 1.0, max(0.0, 1.0 - abs(uv.x - rp.x) * aspect / max(clickWidth, 0.001))) * exp(-safeAge * 1.8) * live;
        let clickIsBetter = step(maxBand, clickBand);
        let clickOffset = (rp.y - 0.5) * (offsetParam * 2.0) + sin(safeAge * 16.0 + rp.x * 11.0) * 0.04;
        maxBand = mix(maxBand, clickBand, clickIsBetter);
        bestOffset = mix(bestOffset, clickOffset, clickIsBetter);
        bestIndex = mix(bestIndex, f32(ri % 7u) - 3.0, clickIsBetter);
        bestCenter = mix(bestCenter, rp.x, clickIsBetter);
        bestHalfW = mix(bestHalfW, max(clickWidth / max(aspect, 0.001), 1e-4), clickIsBetter);
        bestLive = mix(bestLive, live, clickIsBetter);
        clickGlow = max(clickGlow, clickBand);
    }

    // ── Idea 1: slit-scan stretch ──
    // The device is a slit camera: the slit records one column, repeatedly, so
    // content inside it smears sideways toward the slit's centre column. x is
    // pulled toward the winning slice's centre by 1 − 0.45·band² (no change at
    // the slice edge or outside, bounded to a 1.8× stretch at the centre).
    let slitK = 1.0 - 0.45 * maxBand * maxBand;
    let slitX = bestCenter + (uv.x - bestCenter) * slitK;
    let sampleUV = clamp(vec2<f32>(slitX, uv.y + bestOffset), vec2<f32>(0.0), vec2<f32>(1.0));
    let abAmt = aberration * (0.4 + maxBand * 0.6);
    let rUV = clamp(sampleUV + vec2<f32>(abAmt, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let bUV = clamp(sampleUV - vec2<f32>(abAmt, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let r = textureSampleLevel(readTexture, u_sampler, rUV, 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, bUV, 0.0).b;

    let sliceBin = (u32(abs(bestIndex)) % 8u) + 1u;
    let sliceVoice = plasmaBuffer[sliceBin].x;
    let palettePhase = fract(bestIndex * 0.15 + 0.5 + time * 0.05);
    let palette = 0.55 + 0.45 * cos(2.0 * PI * (palettePhase + vec3<f32>(0.0, 0.33, 0.67)));
    var sliceCol = vec3<f32>(r, g, b);

    // ── Idea 4: line-sensor fixed-pattern streaks ──
    // A slit camera records each row with the SAME sensor pixel for the whole
    // exposure, so that pixel's gain mismatch (PRNU) is drawn out into a
    // horizontal streak across the recorded slice. Fixed pattern per row, only
    // inside the slice (the background is the live picture, not a recording).
    let rowHash = fract(sin(f32(global_id.y) * 91.3458 + 47.123) * 43758.5453);
    sliceCol = sliceCol * (1.0 + 0.07 * (rowHash - 0.5) * 2.0 * smoothstep(0.0, 0.3, maxBand));
    sliceCol = mix(sliceCol, sliceCol * (0.6 + palette * (0.7 + sliceVoice * 0.2)), maxBand * 0.3);
    let edge = pow(maxBand, 8.0);
    sliceCol = sliceCol + vec3<f32>(0.4, 0.7, 1.0) * edge * (0.6 + mids * 0.12 + treble * 0.18 + clickGlow * 0.2);

    let bgCol = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let gray = dot(bgCol, vec3<f32>(0.299, 0.587, 0.114));
    let desat = mix(bgCol, vec3<f32>(gray), dimming);
    let bgFinal = desat * (1.0 - dimming * 0.6);

    // ── Idea 2: per-channel slit aperture ──
    // A three-line CCD has a sensor line per colour, so the R/G/B slit
    // apertures are not coincident. R and B test the winning slice's aperture
    // at x shifted by the Aberration offset (capped to a third of the slit),
    // leaving a coloured fringe that straddles the slice boundary instead of
    // only living inside it. G keeps HEAD's mask.
    let isSlice = step(0.001, maxBand);
    let fringe = min(abAmt * 0.8, 0.35 * bestHalfW);
    let apertureR = step(0.001, max(0.0, 1.0 - abs(uv.x - fringe - bestCenter) / bestHalfW)) * bestLive;
    let apertureB = step(0.001, max(0.0, 1.0 - abs(uv.x + fringe - bestCenter) / bestHalfW)) * bestLive;
    let sliceMask = vec3<f32>(apertureR, isSlice, apertureB);
    var finalColor = mix(bgFinal, sliceCol, sliceMask);
    let peak = max(max(finalColor.r, finalColor.g), finalColor.b);
    finalColor = max(finalColor, vec3<f32>(0.0)) * min(1.0, 1.8 / max(peak, 0.001));

    let luma = dot(finalColor, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(0.5 + maxBand * 0.4 + luma * 0.2, 0.0, 1.0);

    // ── Idea 3: scan-lamp wake (dataTextureC) ──
    // The slit is lit by a cold-cathode lamp whose phosphor does not go dark the
    // instant the bar moves on. A holds the lamp line (HEAD's `edge`, the
    // bright line at each slit's centre) with a real-time decay; where the line
    // has just left, the deficit (held − now) glows as the lamp's cyan, after
    // ACES, on the display only. History counts
    // only if C carries this shader's tag and is ≤ 0.5 s old: a zero C or
    // another effect's picture is ignored (no fade-in, no latch).
    let prevC = textureLoad(dataTextureC, coord, 0);
    let clock = time - 8.0 * floor(time / 8.0);
    let dtC = fract((clock - prevC.g) / 8.0) * 8.0;
    let ownC = prevC.a <= -130.0 && prevC.a > -131.0 && dtC <= 0.5;
    let decay = exp(-dtC / 0.4);
    let held = select(edge, max(edge, clamp(prevC.r, 0.0, 1.0) * decay), ownC);
    let lampWake = max(held - edge, 0.0);
    var display = acesToneMap(finalColor);
    display = display + vec3<f32>(0.4, 0.7, 1.0) * lampWake * (0.36 + treble * 0.08);
    display = clamp(display, vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, coord, vec4<f32>(display, alpha));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(held, clock, 0.0, -130.5));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, sampleUV, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
