// ═══════════════════════════════════════════════════════════════════
//  Kimi Spotlight
//  Category: interactive-mouse
//  Features: mouse-driven, interactive, spotlight, reveal, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-05-10
//  Upgraded: 2026-06-28 (alpha) / 2026-07-30 (Interactivist pass) / 2026-10-31, 2026-12-07
//  Ideas: spring-damped beam; click light rings; soft inverse-square inside the gate (§12.2F); Airy rings on the hotspot (§12.2F); retinal persistence of the swept beam; Purkinje shift in the dark surround
//  A packing: STATE (heldBeam, 0, 0, tagclock); texel (0,0) = (springPos.xy, 0, tagclock), texel (1,0) = (springVel.xy, 0, tagclock);
//    tagclock = -176 - 0.99*fract(time/8) (band (-177,-176]); writeTexture keeps ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn airy(x: f32) -> f32 {
  let xs = clamp(abs(x), 1e-4, 8.0);
  let j1 = xs * (0.5 - xs * xs * (0.0625 - xs * xs * (0.0026042 - xs * xs * 0.0000543)));
  let v = 2.0 * j1 / xs;
  return select(0.0, v * v, abs(x) <= 8.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }
    let coords = vec2<i32>(global_id.xy);
    let resolution = u.config.zw;
    var uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    // Per-bin treble (high FFT bins) for the beam-rim flicker.
    let trebleBins = (plasmaBuffer[6].x + plasmaBuffer[7].x + plasmaBuffer[8].x) * 0.333333;

    let mouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    let aspect = resolution.x / resolution.y;
    let p = vec2<f32>(uv.x * aspect, uv.y);

    // ── History validity: C is last frame's A (tag band (-177,-176] + 8 s clock) ──
    let tNow8 = fract(time / 8.0);
    let tagclock = -176.0 - 0.99 * tNow8;
    let cSpring0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let cSpring1 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let tagPos = -176.0 - cSpring0.a;
    let tagOk = (tagPos >= 0.0) && (tagPos < 0.995) && (abs(cSpring1.a - cSpring0.a) < 1e-4);
    let stepDt = fract(tNow8 - tagPos / 0.99) * 8.0;
    let springOk = tagOk && (stepDt <= 0.5);

    // ── Critically-damped spring: beam glides toward the cursor ──────
    // RESCUE: HEAD kept this state in extraBuffer[133..138], which the engine zeroes every frame and
    // thread (0,0) rewrote mid-dispatch (torn, run-to-run different beam). The state now lives in
    // C texels (0,0)/(1,0); every thread integrates the same previous-frame value (k = 36, c = 12).
    // Negative mouse sentinel = cursor inactive: glide back to center.
    let springTarget = select(mouse, vec2<f32>(0.5, 0.5), mouse.x < 0.0);
    var sPos = springTarget;
    var sVel = vec2<f32>(0.0, 0.0);
    if (springOk) {
        let dt = clamp(stepDt, 0.0, 0.1);
        sPos = cSpring0.xy;
        sVel = cSpring1.xy;
        // Critical damping: c = 2 * sqrt(k) = 12 for k = 36.
        let accel = (springTarget - sPos) * 36.0 - sVel * 12.0;
        sVel = clamp(sVel + accel * dt, vec2<f32>(-20.0), vec2<f32>(20.0));
        sPos = clamp(sPos + sVel * dt, vec2<f32>(-0.5), vec2<f32>(1.5));
    }
    let spotCenter = sPos;

    let mousePos = vec2<f32>(spotCenter.x * aspect, spotCenter.y);

    let dist = length(p - mousePos);

    let spotSize = mix(0.1, 0.6, clamp(u.zoom_params.x, 0.0, 1.0)) * (1.0 + bass * 0.15 + mids * 0.05);
    let spotSoftness = max(mix(0.001, 0.5, clamp(u.zoom_params.y, 0.0, 1.0)), 0.001);
    let edgeDarkness = mix(0.1, 1.0, clamp(u.zoom_params.z, 0.0, 1.0));
    let saturationBoost = mix(1.0, 3.0, clamp(u.zoom_params.w, 0.0, 1.0));

    var spotlight = 1.0 - smoothstep(spotSize - spotSoftness, spotSize + spotSoftness, dist);

    // ── Idea 1: soft inverse-square inside the gate (§12.2F) ────────
    // The smoothstep radius is still spot size. The axis is brighter.
    let coreR = max(spotSize * 0.55, 0.02);
    let invSq = 1.0 / ((dist * dist) / (coreR * coreR) + 1.0);
    let spotBody = spotlight * mix(0.62, 1.0, invSq);

    // Click pulse stays applied AFTER the spring (hand-tuned, verbatim).
    let clickPulse = mouseDown * sin(time * 10.0) * 0.1;
    spotlight = clamp(min(1.0, spotlight + clickPulse), 0.0, 1.0);

    let original = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

    let gray = dot(original.rgb, vec3<f32>(0.299, 0.587, 0.114));
    // ── Idea 4: Purkinje shift in the dark surround ─────────────────
    // Outside the beam the eye is on rods: reds sink first, blue-greens hold, the dark reads cool.
    let scotopic = dot(original.rgb, vec3<f32>(0.10, 0.50, 0.40));
    let desaturated = vec3<f32>(mix(gray, scotopic, 0.6)) * vec3<f32>(0.90, 0.97, 1.10) * 0.3;

    let luminance = dot(original.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let saturated = mix(vec3<f32>(luminance), original.rgb, saturationBoost);

    // ── Click light rings: expanding luminous reveal from each click ──
    var ringGlow = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age > 0.0 && age < 2.0) {
            let rPos = vec2<f32>(ripple.x * aspect, ripple.y);
            let rDist = length(p - rPos);
            let ringRadius = age * 0.4;
            let ringBand = smoothstep(0.08, 0.0, abs(rDist - ringRadius));
            let ringFade = exp(-age * 2.0);
            ringGlow = ringGlow + ringBand * ringFade;
        }
    }
    ringGlow = clamp(ringGlow, 0.0, 1.0);

    // Rings locally lift the desaturated darkness (flash-reveal), while the
    // desaturate-outside / saturate-inside mix structure stays intact.
    // ── Idea 3: retinal persistence of the swept beam (C read) ──────
    // The eye keeps what the beam just lit: held coverage decays in real time (tau 0.3 s) and
    // only its deficit re-reveals the live photo, so a still beam is unchanged and nothing smears.
    let isState = (global_id.y == 0u) && (global_id.x < 2u);
    let cPrev = textureLoad(dataTextureC, coords, 0);
    let heldPrev = select(0.0, clamp(cPrev.r, 0.0, 1.0), springOk && !isState && (abs(cPrev.a - cSpring0.a) < 1e-4));
    let heldBeam = max(spotBody, heldPrev * exp(-stepDt / 0.3));
    let afterglow = (heldBeam - spotBody) * 0.6;
    let reveal = clamp(spotBody + clickPulse + ringGlow * 0.85 + afterglow, 0.0, 1.0);
    var color = mix(desaturated * edgeDarkness, saturated, reveal);
    color = color + vec3<f32>(0.9, 0.95, 1.0) * ringGlow * 0.15;

    // Beam ring band (hand-tuned core kept verbatim) + per-bin treble flicker.
    let rimFlicker = 1.0 + trebleBins * (0.6 + 0.4 * sin(time * 24.0 + dist * 20.0));
    let beamWidth = max(spotSize * 0.1, 0.001);
    let beamDist = abs(dist - spotSize * 0.8);
    let beam = smoothstep(beamWidth, 0.0, beamDist) * 0.2 * spotlight * rimFlicker;
    color = color + vec3<f32>(0.9, 0.95, 1.0) * beam;

    // Hotspot term (hand-tuned, verbatim) plus Airy rings at the focus.
    let hotspot = smoothstep(spotSize * 0.3, 0.0, dist) * 0.3;
    // ── Idea 2: Airy rings on the hotspot (§12.2F) ──────────────────
    let airyX = dist / max(spotSize * 0.12, 0.004);
    let airyRings = airy(airyX) * spotlight;
    color = color + vec3<f32>(hotspot);
    color = color + vec3<f32>(0.90, 0.95, 1.0) * airyRings * 0.22;

    let noise = fract(sin(dot(uv * max(time, 0.001), vec2<f32>(12.9898, 78.233))) * 43758.5453);
    color = color + (noise - 0.5) * 0.02 * (1.0 - spotlight);

    let alpha = clamp(original.a * (spotlight * 0.7 + hotspot * 0.2 + beam * 0.1 + airyRings * 0.08 + 0.15 + treble * 0.05), 0.0, 1.0);

    let finalRGBA = vec4<f32>(aces(max(color, vec3<f32>(0.0))), alpha);

    // Honest depth: real bump inside the spot instead of pure passthrough.
    let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depth = clamp(depthIn + spotlight * 0.05, 0.0, 1.0);
    textureStore(writeTexture, coords, finalRGBA);
    var stateA = vec4<f32>(heldBeam, 0.0, 0.0, tagclock);
    if (isState) {
        stateA = select(vec4<f32>(sPos, 0.0, tagclock), vec4<f32>(sVel, 0.0, tagclock), global_id.x == 1u);
    }
    textureStore(dataTextureA, global_id.xy, stateA);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
