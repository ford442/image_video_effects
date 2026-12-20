// ═══════════════════════════════════════════════════════════════════
//  gen-audio-reactive-aurora-ribbons
//  Category: generative
//  Features: audio-reactive, mouse-driven, depth-aware, aurora-ribbons
//  Complexity: Medium
//  Chunks From: domainWarp, ribbonSDF, hue_preserve_clamp, bass_env, ign
//  Created: 2026-07-17
//  By: weekly swarm Batch 14
//  Upgraded: 2026-11-15, 2026-12-13
//  Ideas: asymmetric curtain profile — razor lower border, long upward fade (native); altitude emission colour — N2+ violet fringe / O 557.7 nm green / O 630 nm red (native); fold limb-brightening along the curtain slope (native); auroral rays — field-aligned striations in the curtain body (native); starlight through the veil, extinguished by curtain density (native); substorm surge — a click launches a travelling brightening front (native)
//  Rescue: trail history read through an exact texel load (HEAD: filtering sampler on rgba32float, pixel/res off the texel centre)
//  Rescue 2026-12-13: Ribbon Intensity scales ribbon brightness (it was a hue knob plus a bass-gated amplitude); exact at the saved default 0.55
//  A packing: raw HDR trail colour (RGB) + bassEnv (A) — what C is read as; ACES only on writeTexture
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var s = 0.0; var a = 0.5; var f = 1.0;
    for (var i = 0; i < oct; i++) {
        s += a * valueNoise(p * f); f *= 2.0; a *= 0.5;
    }
    return s;
}
fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn ign(p: vec2<f32>) -> f32 {
    return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}
fn hue_preserve_clamp(c: vec3<f32>, max_lum: f32) -> vec3<f32> {
    let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
    let s = min(1.0, max_lum / max(l, 1e-4));
    return c * s;
}
fn auroraPalette(t: f32) -> vec3<f32> {
    let hue = fract(t);
    return mix(
        mix(vec3<f32>(0.1, 0.9, 0.55), vec3<f32>(0.2, 0.55, 1.0), smoothstep(0.0, 0.5, hue)),
        mix(vec3<f32>(0.75, 0.25, 1.0), vec3<f32>(1.0, 0.45, 0.75), smoothstep(0.5, 1.0, hue)),
        step(0.5, hue)
    );
}
// Returns (curtain energy = coverage, signed altitude dy, limb brightening factor — colour only, not coverage).  uv.y is DOWN on screen: dy > 0 is BELOW the curve.
fn ribbonField(uv: vec2<f32>, t: f32, amp: f32, freq: f32, phase: f32) -> vec3<f32> {
    let warp = fbm(uv * 1.5 + vec2<f32>(t * 0.05, 0.0), 3) * 0.35;
    let x = uv.x + warp;
    let arg = x * freq + t * 0.8 + phase;
    let wave = sin(arg) * amp;
    let dy = uv.y - wave;
    let k = 8.0 + amp * 6.0;
    // ── Idea 1: asymmetric curtain profile (native) ───────────────────
    // An auroral curtain is a sheet seen edge-on: its lower border is razor sharp (the
    // precipitating electrons stop abruptly) and it fades slowly upward along the field
    // line. Peak is still 1 at dy = 0, as HEAD; HEAD's exp(-|dy|k) was symmetric.
    let curtain = exp(-max(dy, 0.0) * k * 2.6 - max(-dy, 0.0) * k * 0.55);
    // ── Idea 3: fold limb-brightening (native) ────────────────────────
    // Where the sheet folds toward edge-on the line of sight crosses more emitting depth, so
    // steep stretches of the curve burn brighter than flat ones. Slope = analytic d(wave)/dx
    // of the sinusoid (the fbm warp derivative is ignored).
    let slope = amp * freq * cos(arg);
    let limb = min(1.0 + 7.0 * slope * slope, 2.0) / 1.3;
    let shimmer = pow(valueNoise(uv * vec2<f32>(24.0, 6.0) + vec2<f32>(t * 0.4, phase)), 2.0);
    // ── Idea 4: auroral rays (native) ─────────────────────────────────
    // A rayed band: the curtain body is broken into field-aligned striations. The coordinate along the arc is the
    // warped x; the rays drift slowly along it and flicker at a constant rate. The border (alt = 0) stays solid and the
    // striation grows with altitude (-dy). The multiplier 0.3 + 1.4 * ray has mean 1, so brightness is preserved.
    let alt = max(-dy, 0.0);
    let rx = x * 26.0 + phase * 4.0 + t * 0.12;
    let rn = valueNoise(vec2<f32>(rx, t * 0.55 + phase));
    let rs = 0.5 + 0.5 * sin(rx * 2.9 + t * 1.3 + phase * 2.0);
    let ray = smoothstep(0.22, 0.78, rn * 0.7 + rs * 0.3);
    let rayMod = mix(1.0, 0.3 + 1.4 * ray, smoothstep(0.0, 0.1, alt));
    return vec3<f32>(curtain * (0.55 + shimmer * 0.45) * rayMod, dy, limb);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let res = vec2<f32>(u.config.zw);
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
    let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let depth = textureLoad(readDepthTexture, pixel, 0).r;
    let p1 = clamp(u.zoom_params.x, 0.0, 1.0);
    let p2 = clamp(u.zoom_params.y, 0.0, 1.0);
    let p3 = clamp(u.zoom_params.z, 0.0, 1.0);
    let p4 = clamp(u.zoom_params.w, 0.0, 1.0);

    // plasmaBuffer[0] is already the host-smoothed band; a shared extraBuffer[0] envelope
    // raced across invocations and was re-uploaded each frame.
    let bassEnv = bass;

    let mouse = (u.zoom_config.yz - vec2<f32>(0.5)) * 1.8;
    let sky = vec3<f32>(0.01, 0.015, 0.03) * (1.0 - depth * 0.35);
    var col = sky;
    var density = 0.0;

    // Idea 6: substorm surge. A click launches an expanding front (0.55 uv/s, 0.09 wide) of brightening.
    // ripple.y runs from the screen top; uv.y is up on screen in generative mode, so the click sits at (0.5 - y).
    var surge = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
        let rp = u.ripples[ri];
        let rAge = time - rp.z;
        if (rAge <= 0.0 || rAge > 6.0) { continue; }
        let cuv = vec2<f32>((rp.x - 0.5) * res.x, (0.5 - rp.y) * res.y) / min(res.x, res.y);
        let w = (length(uv - cuv) - rAge * 0.55) / 0.09;
        surge += exp(-w * w) * exp(-rAge * 0.45);
    }
    surge = min(surge, 2.0);
    // R1: Ribbon Intensity scales ribbon brightness (exactly 1.0 at the saved default 0.55).
    let inten = 1.0 + (p1 - 0.55) * 0.9;

    let ribbonCount = i32(mix(3.0, 7.0, p2));
    let baseAmp = 0.08 + bassEnv * (0.18 + p1 * 0.12);
    let baseFreq = 2.0 + mids * 3.0 + p3 * 2.5;

    for (var i = 0; i < ribbonCount; i++) {
        let fi = f32(i);
        let phase = fi * 1.7 + time * 0.15;
        let offset = (fi - f32(ribbonCount) * 0.5) * 0.22 + mouse.y * 0.15;
        let ruv = uv + vec2<f32>(mouse.x * 0.12, offset);
        let rf = ribbonField(ruv, time + fi * 0.3, baseAmp, baseFreq + fi * 0.4, phase);
        let field = rf.x;
        let hue = fi * 0.11 + mids * 0.35 + time * 0.04 + p1 * 0.2;
        // ── Idea 2: altitude emission colour (native, spectral) ───────
        // Emission follows altitude: N2+ violet-blue in a thin fringe under the border, atomic
        // oxygen 557.7 nm green through the body (the hue clock keeps acting there), and
        // oxygen 630.0 nm red high above the border.
        let hiAlt = smoothstep(0.0, 0.25, -rf.y);
        let loFringe = smoothstep(0.0, 0.03, rf.y) * (1.0 - smoothstep(0.03, 0.10, rf.y));
        var ribbonCol = auroraPalette(hue) * (0.7 + treble * 0.5);
        ribbonCol = mix(ribbonCol, vec3<f32>(1.0, 0.22, 0.12) * (0.7 + treble * 0.5), hiAlt * 0.7);
        ribbonCol = mix(ribbonCol, vec3<f32>(0.35, 0.35, 1.0) * (0.7 + treble * 0.5), loFringe * 0.6);
        ribbonCol = mix(ribbonCol, vec3<f32>(0.55, 1.0, 0.75), min(surge, 1.0) * 0.45);
        col += ribbonCol * field * rf.z * (0.85 + bassEnv * 0.35) * inten * (1.0 + 2.2 * surge);
        density += field;
    }

    // Idea 5: starlight through the veil. Sparse twinkling stars (one cell in ten of a 64-cell grid),
    // extinguished by curtain density so they show only in the dark gaps. They are emitters added to the
    // premultiplied output (the alpha floor of 0.1 would dim a star in the dark sky tenfold) and are kept out
    // of the trail history, which stays aurora-only.
    let sg = uv * 64.0;
    let sc = floor(sg);
    let sh = hash21(sc + vec2<f32>(7.0, 3.0));
    let sj = vec2<f32>(hash21(sc + vec2<f32>(1.0, 5.0)), hash21(sc + vec2<f32>(9.0, 2.0))) * 0.6 + 0.2;
    let starD = length(fract(sg) - sj);
    let twinkle = 0.65 + 0.35 * sin(time * (1.5 + sh * 3.0) + sh * 50.0);
    let star = select(0.0, smoothstep(0.22, 0.0, starD) * twinkle * (0.45 + (sh - 0.9) * 6.0), sh > 0.9) * exp(-density * 2.5);

    let spark = hash21(vec2<f32>(pixel) + fract(time * 30.0)) * treble * density * 0.8;
    col += vec3<f32>(0.9, 0.98, 1.0) * spark;

    let prev = textureLoad(dataTextureC, pixel, 0).rgb;   // exact texel load (HEAD: filtering sampler, pixel/res off-centre)
    col = mix(prev * (0.9 - p4 * 0.08), col, 0.28 + p4 * 0.18);
    textureStore(dataTextureA, pixel, vec4<f32>(col, bassEnv));

    col *= mix(1.0, 0.6, depth);
    col = hue_preserve_clamp(col, 1.25);
    col = aces(max(col, vec3<f32>(0.0)) * (0.95 + bassEnv * 0.2));
    col += vec3<f32>((ign(vec2<f32>(pixel)) - 0.5) / 255.0);

    let alpha = clamp(density * (0.55 + bassEnv * 0.35) * (1.0 - depth * 0.3), 0.1, 0.92);
    textureStore(writeTexture, pixel, vec4<f32>(col * alpha + vec3<f32>(0.75, 0.85, 1.0) * star, clamp(alpha + star, 0.0, 1.0)));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
