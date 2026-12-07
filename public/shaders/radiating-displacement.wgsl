// ═══════════════════════════════════════════════════════════════════
//  Radiating Displacement
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-15, 2026-12-07
//  Ideas: spatial radiate from mouse; phase-split RGB of the same wave; cylindrical spread; saturation-proportional amplitude; viscous ring-down; bow push of a moving source
//  A packing: state — rg = held displacement (uv × 64; texel (0,0) = previous pointer uv), b = clock (time mod 8 s),
//             a = -242.5 tag. C (previous A) is read at the same texel and at (0,0). writeTexture = ACES display RGBA.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
    let K = vec4<f32>(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    var p = mix(vec4<f32>(c.bg, K.wz), vec4<f32>(c.gb, K.xy), step(c.b, c.g));
    let q = mix(vec4<f32>(p.xyw, c.r), vec4<f32>(c.r, p.yzx), step(p.x, c.r));
    var d = q.x - min(q.w, q.y);
    let e = 1.0e-10;
    return vec3<f32>(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn waveDisplacement(uv: vec2<f32>, centre: vec2<f32>, time: f32,
                    speed: f32, strength: f32, radius: f32, phase: f32) -> vec2<f32> {
    let delta = uv - centre;
    let dist = length(delta);
    var wave = sin((dist - time * speed) * 20.0 + phase) * 0.5 + 0.5;
    // ── Idea 1: cylindrical spread ─────────────────────────────────
    // Radius still cuts the disk off. Inside it, amplitude falls as 1/sqrt(r).
    let spread = 1.0 / sqrt(dist * (7.0 / max(radius, 0.02)) + 1.0);
    let mask = smoothstep(radius, 0.0, dist) * smoothstep(0.2, 0.8, wave) * spread;
    let dir = delta / max(dist, 0.0001);
    return dir * mask * strength * 0.02;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = u.config.zw;
    let pixel = vec2<i32>(gid.xy);
    if (pixel.x >= i32(resolution.x) || pixel.y >= i32(resolution.y)) { return; }

    let uv = (vec2<f32>(pixel) + 0.5) / resolution;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;

    let src4 = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let src = src4.rgb;
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let speed = u.zoom_params.x * 0.5 * (1.0 + bass * 0.2);
    let strength = u.zoom_params.y;
    let satThresh = u.zoom_params.z * 0.4 + 0.2;
    let radius = u.zoom_params.w * 0.15 + 0.08;
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));

    let hsv = rgb2hsv(src);
    let isNeutral = (hsv.y < satThresh) || (hsv.z < 0.15) ||
                    ((hsv.x > 0.08) && (hsv.x < 0.15) && (hsv.y < 0.5));

    // ── Idea 2: saturation-proportional amplitude ──────────────────
    // The threshold still gates neutrals. Just above it, the wave is weak.
    let satScale = smoothstep(satThresh, min(satThresh + 0.4, 0.98), hsv.y);
    var displacement = vec2<f32>(0.0);
    // Radial wave from the cursor. Neutrals are dropped again below.
    // ── Idea 3: viscous ring-down ──────────────────────────────────
    // The surface does not snap flat: each spot keeps its last displacement
    // and relaxes in real time (tau 0.25 s). Where the held vector is longer
    // than the live one it is used instead, so crests and the bow push below
    // trail a relaxing wake. Geometry only: the live photo is re-sampled.
    let clock = fract(time / 8.0) * 8.0;
    let ptrS = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let dtP = fract((clock - ptrS.b) / 8.0) * 8.0;
    let validP = ptrS.a > -243.0 && ptrS.a <= -242.0 && dtP > 0.0 && dtP <= 0.5;
    let ptrVel = select(vec2<f32>(0.0), (mouse - clamp(ptrS.rg, vec2<f32>(0.0), vec2<f32>(1.0))) / max(dtP, 0.001), validP);
    var heldWave = vec2<f32>(0.0);
    if (!isNeutral) {
        var wave = waveDisplacement(uv, mouse, time, speed, strength, radius, 0.0) * satScale;
        // ── Idea 4: bow push of a moving source ───────────────────
        // A moving cursor shoves the coloured surface aside like a hull,
        // in proportion to its speed; the ring-down turns that into a wake.
        let toPix = uv - mouse;
        let dP = length(toPix);
        let push = toPix / max(dP, 0.0001) * exp(-dP * dP / 0.006)
                 * min(length(ptrVel) * 1.5, 1.0) * strength * 0.03 * satScale;
        wave += push;
        let prevS = textureLoad(dataTextureC, pixel, 0);
        let dtS = fract((clock - prevS.b) / 8.0) * 8.0;
        let validS = prevS.a > -243.0 && prevS.a <= -242.0 && dtS > 0.0 && dtS <= 0.5
                     && (pixel.x != 0 || pixel.y != 0);
        let decayed = clamp(prevS.rg / 64.0, vec2<f32>(-0.05), vec2<f32>(0.05)) * exp(-dtS / 0.25);
        let useHeld = validS && dot(decayed, decayed) > dot(wave, wave);
        heldWave = select(wave, decayed, useHeld);
        displacement += heldWave;
    }

    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age > 0.0 && age < 3.0) {
            var d = length(uv - ripple.xy);
            if (d > 0.0001) {
                let rippleDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, ripple.xy, 0.0).r;
                let depthFactor = 1.0 - rippleDepth;
                let rippleSpeed = mix(1.0, 2.0, depthFactor);
                let rippleAmp = mix(0.005, 0.015, depthFactor);
                var wave = sin(d * 25.0 - age * rippleSpeed);
                let falloff = 1.0 / (d * 20.0 + 1.0);
                let atten = 1.0 - smoothstep(0.0, 3.0, age);
                displacement += (uv - ripple.xy) / d * wave * rippleAmp * falloff * atten;
            }
        }
    }

    let bgFactor = 1.0 - smoothstep(0.0, 0.1, depth);
    if (bgFactor > 0.0) {
        let ambient = vec2<f32>(
            sin(uv.y * 15.0 + time * 1.2),
            cos(uv.x * 15.0 + time)
        ) * 0.004 * bgFactor;
        displacement += ambient;
    }

    var disp = select(vec2<f32>(0.0), displacement, !isNeutral);
    // Idea 2 — same wave, tiny RGB phase split
    let dispR = disp + waveDisplacement(uv, mouse, time, speed, strength * 0.35, radius, mids * 0.6) * satScale * select(0.0, 1.0, !isNeutral);
    let dispB = disp - waveDisplacement(uv, mouse, time, speed, strength * 0.35, radius, -mids * 0.6) * satScale * select(0.0, 1.0, !isNeutral);

    let uvR = clamp(uv + dispR, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvG = clamp(uv + disp, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvB = clamp(uv + dispB, vec2<f32>(0.0), vec2<f32>(1.0));
    let r = textureSampleLevel(readTexture, u_sampler, uvR, 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, uvG, 0.0).g;
    let ba = textureSampleLevel(readTexture, u_sampler, uvB, 0.0);
    let hdr = vec3<f32>(r, g, ba.b);
    let mapped = aces(hdr);
    let mag = length(disp) * 40.0;
    let alpha = clamp(src4.a * 0.45 + mag * 0.4 + select(0.0, 0.2, !isNeutral), 0.0, 1.0);
    let outCol = vec4<f32>(mapped, alpha);

    let outD = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(uv + disp, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    textureStore(writeTexture, pixel, outCol);
    let isPtr = pixel.x == 0 && pixel.y == 0;
    let stateOut = select(vec4<f32>(heldWave * 64.0, clock, -242.5), vec4<f32>(mouse, clock, -242.5), isPtr);
    textureStore(dataTextureA, pixel, stateOut);
    textureStore(writeDepthTexture, pixel, vec4<f32>(outD, 0.0, 0.0, 0.0));
}
