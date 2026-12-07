// ═══════════════════════════════════════════════════════════════════
//  Speed Lines Focus
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-05-23, 2026-11-21, 2026-12-07
//  Ideas: spring-damped focus; click speed-line bursts; angular FFT voices; radial ink dashes; stroke taper; whip-pan surge; screentone ground
//  A packing: ACES display RGBA, except two state texels read back through C:
//              A(0,0) = sprung focus (pos.xy uv, vel.xy uv/s); A(1,0) = (clock = time mod 8 s, 0, 0,
//              tag -133.5, band (-134,-133]).
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=BlurStrength, y=LineDensity, z=LineSpeed, w=Contrast

fn hash11(p: f32) -> f32 {
    var p2 = fract(p * .1031);
    p2 *= p2 + 33.33;
    p2 *= p2 + p2;
    return fract(p2);
}

fn noise1(p: f32) -> f32 {
    var i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(hash11(i), hash11(i + 1.0), u);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let coord = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    // Audio reactivity
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let aspect = resolution.x / resolution.y;
    let rawMouse = u.zoom_config.yz;  // raw cursor stays the spring target

    // ── Spring-damped focus point ────────────────────────────────────
    // RESCUE: HEAD kept this spring in extraBuffer[133..137], which the
    // engine rewrites to zero every frame (and other threads raced thread
    // (0,0)'s write), so the spring never ran. The state now lives in A
    // texels (0,0)/(1,0) and comes back through C; every thread integrates
    // the same last-frame state, so there is no race.
    let stPos = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let stClk = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let clock = time - floor(time / 8.0) * 8.0;
    let dtS = fract((clock - stClk.x) / 8.0) * 8.0;
    let springOk = stClk.a > -134.0 && stClk.a <= -133.0 && dtS <= 0.5;
    var sPos = rawMouse;
    var sVel = vec2<f32>(0.0, 0.0);
    if (springOk) {
        // Critically damped spring: stiffness = omega^2, damping = 2*omega.
        // Two semi-implicit substeps, dt capped at 0.1 s.
        let omega = 9.0;
        let h = min(dtS, 0.1) * 0.5;
        sPos = clamp(stPos.xy, vec2<f32>(-0.5), vec2<f32>(1.5));
        sVel = clamp(stPos.zw, vec2<f32>(-20.0), vec2<f32>(20.0));
        for (var k = 0; k < 2; k++) {
            let accel = (rawMouse - sPos) * (omega * omega) - sVel * (2.0 * omega);
            sVel = sVel + accel * h;
            sPos = sPos + sVel * h;
        }
    }
    let mouse = sPos;

    // Params (zoom_params contract: same ids/defaults as the JSON params)
    // ── Idea 6: whip-pan surge ───────────────────────────────────────
    // The sprung focus's own velocity (from C) is the camera whip: while
    // the focus is still catching up, the zoom blur and the speed lines
    // surge, then settle as the spring comes to rest.
    let whip = length(vec2<f32>(sVel.x * resolution.x / resolution.y, sVel.y));
    let surge = 1.0 - exp(-whip * 1.5);
    let blurStrength = u.zoom_params.x * 0.1 * (1.0 + bass * 0.2) * (1.0 + 1.2 * surge);
    let lineDensity = u.zoom_params.y * 50.0 + 10.0;
    let lineSpeed = u.zoom_params.z * 10.0 + 2.0;
    let contrast = (u.zoom_params.w + 0.5) * (1.0 + treble * 0.2) * (1.0 + 0.6 * surge);

    // Center on the SPRUNG mouse so the vortex trails the cursor with
    // momentum; the 16-tap blur then smears naturally on fast moves.
    let uvCenter = uv - mouse;
    let uvCenterAspect = vec2<f32>(uvCenter.x * aspect, uvCenter.y);
    let dist = length(uvCenterAspect);
    let angle = atan2(uvCenterAspect.y, uvCenterAspect.x);

    // 1. Zoom Blur
    var blurColor = vec3<f32>(0.0);
    let samples = 16;
    for (var i = 0; i < samples; i++) {
        let t = f32(i) / f32(samples - 1);
        let scale = 1.0 - t * blurStrength * dist;
        let sampleUV = clamp(mouse + uvCenter * scale, vec2<f32>(0.0), vec2<f32>(1.0));
        blurColor += textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
    }
    blurColor = blurColor / f32(samples);

    // ── Idea 7: screentone ground ────────────────────────────────────
    // Manga screentone under the speed lines: a 45° dot grid whose dots
    // swell where the blurred ground is dark, kept off the clear focus.
    let gp = vec2<f32>(global_id.xy);
    let tq = vec2<f32>(gp.x + gp.y, gp.x - gp.y) * (0.7071 / 5.0);
    let tf = fract(tq) - 0.5;
    let toneL = dot(blurColor, vec3<f32>(0.299, 0.587, 0.114));
    let dotR = sqrt(clamp(1.0 - toneL, 0.0, 1.0)) * 0.42;
    let toneInk = 1.0 - smoothstep(dotR - 0.06, dotR + 0.06, length(tf));
    blurColor = blurColor * (1.0 - 0.12 * toneInk * smoothstep(0.2, 0.5, dist));

    // Angular FFT voices: 8 sectors around the focus, each sector's line
    // intensity rides its own spectrum bin so the speed lines pulse
    // around the spectrum instead of flashing uniformly.
    let sector = u32((angle / 6.28318 + 0.5) * 8.0);
    let sectorVoice = plasmaBuffer[(sector % 8u) + 1u].x;
    let voiceGain = 1.0 + clamp(sectorVoice, 0.0, 1.0) * 1.5;

    // 2. Speed Lines
    let n = noise1(angle * lineDensity + time * lineSpeed);
    let centerMask = smoothstep(0.2, 0.5, dist);
    // ── Idea 1: radial ink dashes ────────────────────────────────────
    // Line Speed already scrolls the angle. The same speed walks a gate
    // along the ray, and Line Density sets how many breaks, so each band
    // becomes a streak flying out of the focus. Gaps keep a faint ray.
    let dashPhase = fract(dist * (6.0 + lineDensity * 0.08) - time * lineSpeed * 0.22);
    let dash = smoothstep(0.08, 0.22, dashPhase) * (1.0 - smoothstep(0.62, 0.86, dashPhase));
    let dashInk = mix(0.18, 1.0, dash);
    // ── Idea 2: stroke taper ─────────────────────────────────────────
    // Thicker beside the burst, hairline once the stroke has left it.
    let taper = 1.0 / (1.0 + dist * 3.2);
    let edge0 = mix(0.84, 0.52, taper);
    let edge1 = mix(0.96, 0.78, taper);
    let stroked = smoothstep(edge0, edge1, n);
    let lineEffectBase = stroked * dashInk * centerMask * contrast;
    var lineEffect = lineEffectBase * voiceGain;

    // ── Click action bursts ──────────────────────────────────────────
    // Each live ripple flashes a radial speed-line burst at its click
    // point: an expanding ring of angular streaks emanating from the
    // click angle with a ~1.0s fade — a manga impact frame per click.
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age < 0.0 || age > 1.0) { continue; }
        let rpCenter = uv - rp.xy;
        let rpAspect = vec2<f32>(rpCenter.x * aspect, rpCenter.y);
        let rpDist = length(rpAspect);
        let rpAngle = atan2(rpAspect.y, rpAspect.x);
        // Expanding burst ring traveling outward from the click point.
        let burstRadius = age * 0.9;
        let burstRing = 1.0 - smoothstep(0.0, 0.25, abs(rpDist - burstRadius));
        // Angular streaks spinning out of the click angle.
        let burstNoise = noise1(rpAngle * (lineDensity * 0.5) - age * 12.0);
        let burstLines = smoothstep(0.45, 0.75, burstNoise);
        let fade = 1.0 - age;  // ~1.0s fade
        lineEffect = lineEffect + burstRing * burstLines * fade * contrast;
    }

    // Composite
    var finalColor = blurColor + vec3<f32>(lineEffect);

    // Optional: Darken edges (Vignette). Clamp so a far focus cannot
    // push the factor negative — this ACES fit turns negatives bright.
    finalColor = finalColor * clamp(1.0 - dist * 0.5, 0.0, 1.0);
    let display = aces(max(finalColor, vec3<f32>(0.0)));

    // Depth pass-through
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

    // Alpha: preserve input transparency, blend to opaque based on effect intensity
    let effectIntensity = clamp(blurStrength * dist * 2.0 + lineEffect, 0.0, 1.0);
    let finalAlpha = mix(baseColor.a, 1.0, effectIntensity);

    let outColor = vec4<f32>(display, finalAlpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    var stateOut = outColor;
    if (global_id.x == 0u && global_id.y == 0u) { stateOut = vec4<f32>(sPos, sVel); }
    if (global_id.x == 1u && global_id.y == 0u) { stateOut = vec4<f32>(clock, 0.0, 0.0, -133.5); }
    textureStore(dataTextureA, coord, stateOut);
}
