// ═══════════════════════════════════════════════════════════════════
//  Neon Edge Reveal
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba, flashlight-reveal,
//            neon-tube, burn-in-persistence
//  Ideas: photo reveal; tube core and gas orientation; burn-in; flashlight hotspot; gas afterimage
//  A packing: soft-knee display RGBA (C is that burn, exact load)
//  Complexity: Medium
//  Upgraded: 2026-05-23, 2026-11-02
//  Swarm upgrade: 2026-07-31 (Batch 20, Algorithmist)
//   - Slider roles rewired (ids/names/defaults unchanged — preset contract):
//       x Intensity -> emission/glow intensity (x * 2.0, default = x1.0)
//       y Speed     -> neon hue-cycle speed (mix(0.0, 4.0, y), default = 2.0)
//       z Scale     -> reveal radius scale (0.2 + z * 0.3, default = 0.35)
//       w Detail    -> Sobel smoothstep window (default = 0.06/0.325)
//   - HDR emission (~19.8x peak) tamed by a hue-preserving soft-knee that
//     compresses the per-channel max above 1.5 and asymptotes near 2.0.
//   - Click ripples ignite the reveal at their click point (~1.2s fade).
//   - 2026-10-04: the extraBuffer[133..137] spring was removed. It raced (only
//     (0,0) wrote, every pixel read) and the buffer is zeroed each upload,
//     so the beam was effectively the raw cursor anyway.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=Intensity, y=Speed, z=Scale, w=Detail

fn getLuminance(color: vec3<f32>) -> f32 {
    return dot(color, vec3<f32>(0.299, 0.587, 0.114));
}

fn wideLum(uv: vec2<f32>, o: vec2<f32>) -> f32 {
    return getLuminance(textureSampleLevel(readTexture, u_sampler, clamp(uv + o, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
}

// Hue-preserving soft-knee: compresses the per-channel max above the knee
// (peak / (1 + max(peak - knee, 0) * 0.5), asymptote ~2.0 at knee 1.5) and
// rescales the whole color by that ratio, so hue and saturation survive the
// blowout instead of clipping per-channel to white.
fn softKnee(c: vec3<f32>, knee: f32) -> vec3<f32> {
    let peak = max(c.r, max(c.g, c.b));
    let mapped = peak / (1.0 + max(peak - knee, 0.0) * 0.5);
    return c * (mapped / max(peak, 1e-5));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) { return; }

    let coord = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    // Audio reactivity
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let audioReactivity = 1.0 + mids * 0.3;

    // Params (rewired roles — defaults reproduce the pre-upgrade look):
    // x 'Intensity' now drives emission/glow intensity (old glowIntensity role).
    // y 'Speed' now drives the neon hue-cycle speed (was hardcoded time * 2.0).
    // z 'Scale' now drives the reveal radius (old revealRadius role).
    // w 'Detail' now drives the Sobel edge window; old occlusionBalance alpha
    // role rides along on w (its 0.1 * 0.5 = 0.05 default factor is preserved).
    let glowIntensity = u.zoom_params.x * 2.0;
    let hueSpeed = mix(0.0, 4.0, u.zoom_params.y);
    let revealRadius = (0.2 + u.zoom_params.z * 0.3) * (1.0 + bass * 0.4);
    let detail = u.zoom_params.w;
    // Old edgeBoost folds into the emission chain as a constant 1.0 factor;
    // its (1.0 + treble * 0.3) audio term moves onto the emission below.
    let trebleBoost = 1.0 + treble * 0.3;

    let stepX = 1.0 / max(resolution.x, 1.0);
    let stepY = 1.0 / max(resolution.y, 1.0);

    // Sample neighbors as full vec4 (preserve alpha)
    let s_tl = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(-stepX, -stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_tc = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, -stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_tr = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(stepX, -stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_ml = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(-stepX, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_mc = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let s_mr = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(stepX, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_bl = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(-stepX, stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_bc = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let s_br = textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(stepX, stepY), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);

    // Sobel on luminance
    let gx = -getLuminance(s_tl.rgb) - 2.0 * getLuminance(s_ml.rgb) - getLuminance(s_bl.rgb)
           + getLuminance(s_tr.rgb) + 2.0 * getLuminance(s_mr.rgb) + getLuminance(s_br.rgb);
    let gy = -getLuminance(s_tl.rgb) - 2.0 * getLuminance(s_tc.rgb) - getLuminance(s_tr.rgb)
           + getLuminance(s_bl.rgb) + 2.0 * getLuminance(s_bc.rgb) + getLuminance(s_br.rgb);
    let edgeStrength = sqrt(gx * gx + gy * gy);

    // Mouse flashlight at the raw cursor.
    let beamPos = vec2<f32>(u.zoom_config.y, u.zoom_config.z);

    let aspect = resolution.x / resolution.y;
    let distToMouse = distance(vec2<f32>(uv.x * aspect, uv.y), vec2<f32>(beamPos.x * aspect, beamPos.y));
    // ── Idea 1: flashlight hotspot ──
    // Scale still sets the outer beam. The inner disc is the bulb; the skirt is penumbra.
    let beamOuter = 1.0 - smoothstep(0.0, max(revealRadius, 0.0001), distToMouse);
    let beamHot = 1.0 - smoothstep(0.0, max(revealRadius * 0.38, 0.0001), distToMouse);
    let revealFalloff = max(beamOuter * 0.62, beamHot);

    // Click flare bursts: each live ripple temporarily ignites the reveal at
    // its click point (~1.2s fade), so nearby edges flash awake on click.
    var clickFlare = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rDist = distance(vec2<f32>(uv.x * aspect, uv.y), vec2<f32>(ripple.x * aspect, ripple.y));
        let age = time - ripple.z;
        let fade = clamp(1.0 - age / 1.2, 0.0, 1.0);
        let flash = (1.0 - smoothstep(0.0, max(revealRadius, 0.0001), rDist)) * fade;
        clickFlare = max(clickFlare, flash);
    }
    let reveal = clamp(revealFalloff + clickFlare, 0.0, 1.0);

    // Neon color cycling (mids drives hue speed)
    let neonColor1 = vec3<f32>(1.0, 0.0, 0.8);
    let neonColor2 = vec3<f32>(0.0, 1.0, 1.0);
    let mixFactor = 0.5 + 0.5 * sin(time * hueSpeed * audioReactivity + uv.x * 3.0);
    let cycleColor = mix(neonColor1, neonColor2, mixFactor);

    // Idea 2a: gas colour by orientation. Horizontal strokes lean toward neon
    // red-orange and vertical strokes toward argon blue, like a sign bent from
    // different tubes. The hue cycle stays dominant.
    let orient = abs(gx) / max(abs(gx) + abs(gy), 1e-4);
    let gasColor = mix(vec3<f32>(1.0, 0.28, 0.12), vec3<f32>(0.3, 0.45, 1.0), orient);
    let neonColor = mix(cycleColor, gasColor, 0.3);

    // Emission (branchless)
    let edge = smoothstep(mix(0.08, 0.02, detail), mix(0.5, 0.10, detail), edgeStrength);
    let glow = 0.3 + (2.0 + bass * 1.5) * reveal;
    // Idea 2b: hot core and halo. The strongest edges burn toward white at the
    // tube's core, and a 3 px Sobel adds a soft coloured halo around them.
    let core = smoothstep(0.55, 1.0, edge) * smoothstep(0.3, 0.8, edgeStrength);
    let tubeColor = mix(neonColor, vec3<f32>(1.0, 0.97, 0.95), core * 0.55);
    let w3 = vec2<f32>(stepX, stepY) * 3.0;
    let hgx = wideLum(uv, vec2<f32>(w3.x, 0.0)) - wideLum(uv, vec2<f32>(-w3.x, 0.0));
    let hgy = wideLum(uv, vec2<f32>(0.0, w3.y)) - wideLum(uv, vec2<f32>(0.0, -w3.y));
    let halo = smoothstep(0.05, 0.4, length(vec2<f32>(hgx, hgy))) * (1.0 - edge);
    let emissionRaw = (tubeColor * edge + neonColor * halo * 0.3) * glow * glowIntensity * trebleBoost;

    // Tame the HDR: hue-preserving soft-knee caps the neon gracefully
    // (knee 1.5, asymptotic peak ~2.0) instead of clipping to white.
    var emission = softKnee(emissionRaw, 1.5);

    // Idea 1: real reveal. Under the beam (and at click flares) the photo
    // itself shows through, slightly cool like a torch, beneath the neon.
    let revealed = s_mc.rgb * vec3<f32>(0.9, 0.95, 1.05) * reveal * 0.85;
    emission = emission + revealed * (1.0 - edge * 0.5);

    // Idea 3: burn-in persistence. C holds last frame's output; lit edges and
    // the revealed patch fade out over about half a second after the beam leaves.
    let prev = textureLoad(dataTextureC, coord, 0).rgb;
    // ── Idea 2: gas afterimage ──
    // The white core dies first. Neon red fades next; argon blue lingers.
    let persisted = prev * vec3<f32>(0.78, 0.86, 0.93) * (0.86 + bass * 0.04);
    emission = max(emission, persisted);

    let glowStrength = length(emission);

    // Meaningful alpha: edge strength + reveal + source alpha + audio sparkle
    let baseAlpha = s_mc.a;
    let alpha = clamp(edge * 0.5 + reveal * 0.45 + halo * 0.15 + baseAlpha * 0.2 + glowStrength * 0.1 * detail + treble * 0.1, 0.0, 1.0);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    textureStore(writeTexture, coord, vec4<f32>(acesToneMap(emission), alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(emission, alpha));
}
