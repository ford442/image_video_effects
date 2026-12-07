// ═══════════════════════════════════════════════════════════════════
//  Reactive Glass Grid
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, caustics, chromatic-dispersion, fresnel, upgraded-rgba
//  Complexity: High
//  Chunks From: reactive-glass-grid, bass_env, fresnel
//  Upgraded: 2026-05-31, 2026-11-20, 2026-12-07
//  Ideas: resting pillow lens; grout seams; pane relaxation; residual-stress photoelastic fringes
//  A packing: state — texel (0,0) = spring (pos.xy, vel.xy); every other texel = (held pane influence,
//             clock = time mod 8 s, 0, -186.5 band tag). C (previous A) is read for both. writeTexture = ACES display RGBA.
//  Spring center, click shockwaves, and per-tile FFT voices stay.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn bass_env(bass: f32, mids: f32) -> f32 {
  return 1.0 + bass * 0.4 + mids * 0.15;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  let h = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(h) * 43758.5453123);
}

// Spring state lives in dataTextureC texel (0,0) (pos.xy, vel.xy); texel (1,0) carries the clock + band tag.

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;
    let rawMouse = u.zoom_config.yz;
    let aspect = resolution.x / resolution.y;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // ── Priority 1: critically-damped spring on the influence center ──
    // RESCUE: HEAD kept this spring in extraBuffer[133..137], which the engine zeroes every frame while thread (0,0)
    // rewrote it mid-dispatch, so workgroups saw either 0 or the new centre (two identical runs differed on 21% px).
    // The previous frame's spring now comes from dataTextureC texel (0,0); every thread integrates the same value.
    let springGoal = clamp(rawMouse, vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 1.0));
    let clock = time - floor(time / 8.0) * 8.0;
    let stateTag = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let stateDt = fract((clock - stateTag.g) / 8.0) * 8.0;
    let stateValid = stateTag.a <= -186.0 && stateTag.a > -187.0 && stateDt > 0.0 && stateDt <= 0.5;
    var mousePos = springGoal;
    var springVelNew = vec2<f32>(0.0);
    if (stateValid) {
        let springPrev = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
        let omega = 12.0; // spring frequency: heavy, glassy trailing feel
        // Exact critically-damped step (HEAD's explicit Euler diverged at a 0.1 s step: omega*dt = 1.2).
        let x0 = springPrev.xy - springGoal;
        let v0 = springPrev.zw;
        let e = exp(-omega * stateDt);
        let k = v0 + omega * x0;
        springVelNew = clamp((v0 - omega * k * stateDt) * e, vec2<f32>(-20.0), vec2<f32>(20.0));
        mousePos = clamp(springGoal + (x0 + k * stateDt) * e, vec2<f32>(-0.5), vec2<f32>(1.5));
    }

    // Slider wiring (saved-preset contract: ids/defaults unchanged)
    let cellDensity = mix(4.0, 40.0, u.zoom_params.x) * bass_env(bass, mids);
    let refractionAmount = u.zoom_params.y * (1.0 + mids * 0.3);
    let glowIntensity = u.zoom_params.z * bass_env(bass, mids);
    let edgeSmooth = mix(0.12, 0.48, u.zoom_params.w);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let ior = mix(1.1, 1.5, depth);

    let gridUV = uv * cellDensity;
    let tileId = floor(gridUV);
    let localUV = fract(gridUV) - 0.5;
    let mouseDist = length((mousePos - uv) * vec2<f32>(aspect, 1.0));
    var influence = smoothstep(0.45, 0.0, mouseDist) * (0.5 + glowIntensity * 0.5);

    // ── Priority 2: click glass shockwaves ──
    // Each live ripple adds an expanding, decaying radial influence ring.
    var shockSparkle = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age > 0.0 && age < 1.5) {
            let rDist = length((uv - ripple.xy) * vec2<f32>(aspect, 1.0));
            let fade = 1.0 - age / 1.5;
            let ringRadius = age * 0.55;
            let ring = smoothstep(0.10, 0.0, abs(rDist - ringRadius));
            influence = influence + ring * fade * fade * 0.9;
            shockSparkle = shockSparkle + ring * fade;
        }
    }
    influence = clamp(influence, 0.0, 1.6);

    // ── Idea 3: pane relaxation ───────────────────────────────────
    // A pane pushed by the pointer or a shock ring relaxes back over ~0.3 s instead of snapping flat.
    // Held influence (real-time decay) shapes only the bump, so the photo is re-refracted, never re-used.
    let pix = vec2<i32>(global_id.xy);
    var heldInfluence = influence;
    if (stateValid && !(pix.x == 0 && pix.y == 0)) {
        let prevHeld = clamp(textureLoad(dataTextureC, pix, 0).r, 0.0, 1.6);
        // First-order release: a pane springs up at once but sinks back with tau 0.3 s (any frame rate).
        heldInfluence = max(influence, influence + (prevHeld - influence) * exp(-stateDt / 0.3));
    }
    let relaxStress = heldInfluence - influence;

    let wave = sin(time * (2.0 + bass * 2.0) * (1.0 + mids * 0.35) - mouseDist * 24.0) * 0.5 + 0.5;
    // ── Idea 1: resting pillow ────────────────────────────────────
    // A shallow lens remains when the pointer is far. The bulge still
    // owns the tile up close. Refraction scales the resting lens.
    let pillow = localUV * (0.12 + refractionAmount * 0.35);
    let bump = localUV * heldInfluence * (0.5 + wave * 0.5) + pillow * (1.0 - clamp(heldInfluence, 0.0, 1.0) * 0.65);
    let normal = normalize(vec3<f32>(-bump.x * 8.0, -bump.y * 8.0, 1.0));

    let refract = normal.xy * 0.06 * refractionAmount * (1.0 + treble * 0.25) / ior;
    let finalUV = clamp(uv + refract, vec2<f32>(0.001, 0.001), vec2<f32>(0.999, 0.999));

    // ── Priority 3: per-tile FFT voices ──
    // Each tile listens to its own FFT bin instead of the global treble.
    let tileBin = u32(hash21(tileId) * 8.0) % 8u + 1u;
    let tileVoice = plasmaBuffer[tileBin].x;

    // Caustic sparkle: global treble shimmer + per-tile voice + shockwave flash
    let caustic = hash21(tileId + time * 0.5) * influence * (treble * 0.8 + tileVoice * 1.4 + shockSparkle * 1.2) * 2.0;

    // Chromatic dispersion scaled by depth
    let aberration = refractionAmount * 0.012 * (1.0 + treble * 0.3) * (ior - 1.0);
    let rUV = clamp(finalUV + vec2<f32>(aberration, 0.0), vec2<f32>(0.001, 0.001), vec2<f32>(0.999, 0.999));
    let gUV = finalUV;
    let bUV = clamp(finalUV - vec2<f32>(aberration, 0.0), vec2<f32>(0.001, 0.001), vec2<f32>(0.999, 0.999));

    let gColor = textureSampleLevel(readTexture, u_sampler, gUV, 0.0);
    let edge = 1.0 - smoothstep(edgeSmooth, 0.5, length(localUV));
    let gridGlow = vec3<f32>(0.1 + caustic, 0.25 + tileVoice * 0.08 + caustic * 0.5, 0.35 + caustic * 0.3) * edge * influence * glowIntensity * 1.5;
    // ── Idea 2: grout ─────────────────────────────────────────────
    // Seams between panes, under the existing edge glow.
    let grout = smoothstep(0.36, 0.50, length(localUV));
    var finalColor = vec3<f32>(
        textureSampleLevel(readTexture, u_sampler, rUV, 0.0).r,
        gColor.g,
        textureSampleLevel(readTexture, u_sampler, bUV, 0.0).b
    ) * (1.0 - grout * 0.62) + gridGlow;

    // Shockwave ring flash: cool glass highlight riding each click wavefront
    finalColor = finalColor + vec3<f32>(0.45, 0.6, 0.8) * shockSparkle * edge * 0.6;

    // Fresnel rim on tile edges
    let fresnel = pow(1.0 - abs(dot(normal, vec3<f32>(0.0, 0.0, 1.0))), 2.0);
    finalColor = finalColor + vec3<f32>(0.3, 0.5, 0.7) * fresnel * edge * influence;

    finalColor = aces(max(finalColor, vec3<f32>(0.0)));

    // ── Idea 4: residual-stress photoelastic fringes ──────────────
    // While a pane relaxes, its stressed glass shows faint isochromatic colour bands (display space, after ACES).
    if (relaxStress > 0.002) {
        let order = relaxStress * 6.0 + length(localUV) * 3.0;
        let fringe = 0.5 + 0.5 * cos(6.2831853 * (vec3<f32>(order) + vec3<f32>(0.0, 0.33, 0.67)));
        finalColor = clamp(finalColor + (fringe - 0.5) * min(relaxStress, 1.0) * 0.3 * edge, vec3<f32>(0.0), vec3<f32>(1.0));
    }
    let alpha = clamp(gColor.a * 0.45 + edge * 0.18 + influence * 0.25 + grout * 0.12 + bass * 0.05 + fresnel * 0.1, 0.08, 1.0);
    let depthOut = clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler, finalUV, 0.0).r + influence * 0.05, 0.0, 1.0);
    let finalPixel = vec4<f32>(finalColor, alpha);

    textureStore(writeTexture, vec2<i32>(global_id.xy), finalPixel);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
    var stateOut = vec4<f32>(heldInfluence, clock, 0.0, -186.5);
    if (pix.x == 0 && pix.y == 0) { stateOut = vec4<f32>(mousePos, springVelNew); }
    textureStore(dataTextureA, pix, stateOut);
}
