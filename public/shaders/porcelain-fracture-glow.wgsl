// ═══════════════════════════════════════════════════════════════════
//  Porcelain Fracture Glow
//  Category: artistic
//  Features: porcelain, crack, kintsugi, light-vein, audio-pulse, mouse-crack, click-impact, semantic-alpha
//  Complexity: High
//  Chunks From: _hash_library.wgsl (hash21, valueNoise)
//  Created: 2026-06-01
//  By: Grok (new image/video effect — fine porcelain that develops glowing luminous cracks following image structure, audio makes the light sing)
//  Upgraded: 2026-08-02 — click fracture impacts (drop-the-plate crack bursts with slow heal + vein flash),
//            critically-damped sprung crack focus, per-band FFT vein song
//  Upgraded: 2026-09-21
//  Upgraded: 2026-11-01 (sonnet/batch-06 second pass)
//  Ideas: crack memory (held/click cracks persist in C.b and ripen from an open dark gap into a
//         gold kintsugi seam); tea-stained glaze crazing whose spread follows Patina Age
//         + subsurface translucency (last-frame vein leak gathered on a two-radius ring bleeds warm
//          light into the glaze); crack-broken glaze specular (luma-slope normal, hairlines break it)
//  A packing: R totalCrack, G leak, B drawn-crack memory (was a copy of the Light slider), A alpha
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=Crack, y=Glow, z=Light, w=Age

fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let a = hash21(i);
    let b = hash21(i + vec2<f32>(1.0, 0.0));
    let c = hash21(i + vec2<f32>(0.0, 1.0));
    let d = hash21(i + vec2<f32>(1.0, 1.0));
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var v = 0.0; var a = 0.5; var f = 1.0;
    for (var i = 0; i < oct; i = i + 1) { v += a * valueNoise(p * f); f *= 2.0; a *= 0.5; }
    return v;
}

// Cellular edge distance for the glaze craquelure: F2 - F1 of a jittered grid.
fn crazeEdge(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    var d1 = 8.0;
    var d2 = 8.0;
    for (var y = -1; y <= 1; y = y + 1) {
        for (var x = -1; x <= 1; x = x + 1) {
            let n = vec2<f32>(f32(x), f32(y));
            let o = vec2<f32>(hash21(i + n), hash21(i + n + 31.7)) * 0.9 + 0.05;
            let d = length(n + o - f);
            if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
        }
    }
    return d2 - d1;
}
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / res;
    let time = u.config.x;
    let aspect = res.x / max(res.y, 1.0);

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let crackAmt = u.zoom_params.x * (0.7 + bass * 0.5);
    let glowAmt = u.zoom_params.y * (0.8 + treble * 0.6);
    let lightTemp = u.zoom_params.z;
    let age = u.zoom_params.w;

    let mouse = u.zoom_config.yz;
    let mousePress = u.zoom_config.w;

    // ── Sprung crack focus (critically-damped spring, extraBuffer[133..137]) ──
    // [133],[134] = sprung position; [135],[136] = velocity; [137] = init flag.
    var springPos = vec2<f32>(extraBuffer[133], extraBuffer[134]);
    var springVel = vec2<f32>(extraBuffer[135], extraBuffer[136]);
    if (extraBuffer[137] < 0.5) {
        springPos = mouse;
        springVel = vec2<f32>(0.0, 0.0);
    }
    let springOmega = 9.0;
    let springDt = 0.016;
    springVel += (-springOmega * springOmega * (springPos - mouse) - 2.0 * springOmega * springVel) * springDt;
    springPos += springVel * springDt;
    if (global_id.x == 0u && global_id.y == 0u) {
        extraBuffer[133] = springPos.x;
        extraBuffer[134] = springPos.y;
        extraBuffer[135] = springVel.x;
        extraBuffer[136] = springVel.y;
        extraBuffer[137] = 1.0;
    }
    let focus = springPos;

    let input = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let luma = dot(input.rgb, vec3<f32>(0.299, 0.587, 0.114));
    // Crack network — follows image edges + organic noise
    let edgeUvX = clamp(uv + vec2<f32>(0.0012, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
    let edgeUvY = clamp(uv + vec2<f32>(0.0, 0.0012), vec2<f32>(0.0), vec2<f32>(1.0));
    let lumaGrad = vec2<f32>(
        luma - dot(textureSampleLevel(readTexture, u_sampler, edgeUvX, 0.0).rgb, vec3<f32>(0.299,0.587,0.114)),
        luma - dot(textureSampleLevel(readTexture, u_sampler, edgeUvY, 0.0).rgb, vec3<f32>(0.299,0.587,0.114))
    );
    let edge = length(lumaGrad) * 2.2;

    let crackNoise = fbm(uv * 18.0 + age * 1.5, 4) * 0.6 + fbm(uv * 41.0 - time * 0.03, 3) * 0.4;
    let crack = smoothstep(0.32, 0.78, edge + crackNoise * 0.55) * crackAmt;

    // Mouse can "draw" new cracks — rides the sprung focus point so it glides
    let mouseCrack = smoothstep(0.04, 0.0, length((uv - focus) * vec2<f32>(aspect, 1.0))) * mousePress * 1.4;

    // ── Click fracture impacts: drop-the-plate crack bursts ──
    // Each live ripple strikes a decaying radial crack star (~2.5s slow heal)
    // plus a brief bright vein flash on impact.
    // ripples[i] = vec4(clickX, clickY, clickTime, unused).
    var impactCrack = 0.0;
    var impactFlash = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rippleAge = time - ripple.z;
        if (rippleAge > 0.0 && rippleAge < 2.5) {
            let toPx = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
            let rDist = length(toPx);
            let ang = atan2(toPx.y, toPx.x);
            let spokes = 0.55 + 0.45 * pow(abs(sin(ang * 4.0 + hash21(ripple.xy) * 6.2831)), 2.0);
            let falloff = smoothstep(0.15, 0.0, rDist) * spokes;
            impactCrack = max(impactCrack, falloff * crackAmt * exp(-rippleAge * 1.2));
            impactFlash = max(impactFlash, smoothstep(0.12, 0.0, rDist) * exp(-rippleAge * 5.0));
        }
    }

    let totalCrack = clamp(crack + mouseCrack * 0.7 + impactCrack, 0.0, 1.0);
    // Idea 1 — crack memory. HEAD's drawn and dropped cracks vanished the moment the button came up
    // or the impact aged out. They now persist in C.b and heal slowly (~20 s), ripening on the way
    // from an open dark gap into a gold kintsugi seam before they fade.
    let prevMemory = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).b;
    let freshCrack = clamp(mouseCrack * 0.7 + impactCrack * 1.4, 0.0, 1.0);
    let crackMemory = max(freshCrack, prevMemory - 0.0008);
    let ripeness = smoothstep(0.92, 0.45, crackMemory);

    // Luminous kintsugi-style veins (impact flash briefly overcharges the gold)
    let vein = pow(totalCrack, 1.4) * glowAmt + impactFlash * 0.6;
    let veinColor = mix(vec3<f32>(1.0, 0.65, 0.25), vec3<f32>(0.4, 0.85, 1.0), lightTemp);

    // Porcelain base (slightly cool, glossy)
    let porcelain = mix(input.rgb, vec3<f32>(0.92, 0.9, 0.88), 0.35);
    var col = mix(porcelain, input.rgb, 0.7 - totalCrack * 0.4);
    // Idea 2 — stained crazing. Old glaze crazes into a fine craquelure and dirt (tea, oil) settles
    // into the lines, taking out blue first so they read brown. Patina Age spreads it across the
    // plate through a low-frequency mask, so a young plate crazes only in patches.
    let crazeP = uv * vec2<f32>(aspect, 1.0) * 34.0 + vec2<f32>(fbm(uv * 6.0, 2), fbm(uv * 6.0 + 4.3, 2)) * 1.2;
    let crazeLine = 1.0 - smoothstep(0.0, 0.06, crazeEdge(crazeP));
    let crazeSpread = smoothstep(0.25, 0.65, age * (0.55 + fbm(uv * 2.5 + 7.0, 3) * 0.9));
    col *= 1.0 - crazeLine * crazeSpread * vec3<f32>(0.16, 0.24, 0.36);
    // Idea 1 (display): fresh memory is an open dark gap; ripened memory is a gold seam.
    let gapMask = smoothstep(0.05, 0.3, crackMemory);
    col = mix(col, col * 0.18, gapMask * (1.0 - ripeness) * 0.8);
    let gold = vec3<f32>(1.0, 0.74, 0.3) * (0.85 + 0.3 * valueNoise(uv * 90.0));
    col = mix(col, gold, gapMask * ripeness * 0.9);

    // ── Per-band FFT vein song: 8 vertical bands each sing their own note ──
    let band = min(u32(floor(uv.x * 8.0)), 7u);
    let bandSong = plasmaBuffer[(band % 8u) + 1u].x * 0.35;

    // Glowing light leaking from cracks
    let leak = vein * (0.6 + bass * 0.5 + sin(time * 3.0 + uv.x * 9.0) * treble * 0.3 + bandSong);
    col += veinColor * leak * 1.3;

    // Subtle rim light on cracks
    col += veinColor * pow(vein, 2.5) * 0.8;

    // Idea 3 — subsurface translucency. Porcelain is translucent: light inside a crack scatters
    // through the thin glaze and warms the body around it. Last frame's leak (C.g) is gathered on
    // a 12-tap ring at two radii, so the glow bleeds out softly past the hairline.
    var bleed = 0.0;
    let pxC = vec2<i32>(global_id.xy);
    let maxC = vec2<i32>(res) - vec2<i32>(1);
    for (var k = 0; k < 12; k = k + 1) {
        let a = f32(k) * 0.5236;
        let r = select(5.0, 11.0, (k & 1) == 1);
        let o = vec2<i32>(vec2<f32>(cos(a), sin(a)) * r);
        bleed += clamp(textureLoad(dataTextureC, clamp(pxC + o, vec2<i32>(0), maxC), 0).g, 0.0, 2.0);
    }
    bleed = bleed / 12.0;
    col += veinColor * bleed * 0.55 * glowAmt * (1.0 - totalCrack * 0.5);

    // Idea 4 — crack-broken glaze specular. The image's own luma slope is the glaze normal; a
    // soft window-light highlight rides it, and every hairline breaks the highlight apart.
    let glazeN = normalize(vec3<f32>(-lumaGrad * 40.0, 1.0));
    let halfV = normalize(vec3<f32>(-0.35, -0.45, 1.0));
    let spec = pow(max(dot(glazeN, halfV), 0.0), 48.0);
    col += vec3<f32>(1.0, 0.98, 0.95) * spec * 0.35 * (1.0 - clamp(totalCrack * 1.3 + crackMemory, 0.0, 1.0));

    // Age patina
    let patina = fbm(uv * 3.0, 2) * age * 0.12;
    col = mix(col, col * vec3<f32>(0.75, 0.82, 0.78), patina);

    // Semantic alpha — cracks glow with light
    let semantic_alpha = clamp(0.62 + leak * 0.7 + vein * 0.35 + gapMask * 0.3, 0.5, 1.0);

    // Hue-preserving HDR ceiling keeps simultaneous crack voices bounded while
    // dataTextureA retains the un-tonemapped diagnostic field values.
    let peak = max(col.r, max(col.g, col.b));
    let displayScale = select(1.0, 2.5 / max(peak, 1e-4), peak > 2.5);
    let displayColor = max(col, vec3<f32>(0.0)) * displayScale;
    textureStore(writeTexture, global_id.xy, vec4<f32>(acesToneMap(displayColor), semantic_alpha));

    let d = clamp(0.22 + vein * 0.6, 0.0, 0.95);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));

    // FIELD data (NOT display color): totalCrack, leak, crack memory, semantic_alpha
    textureStore(dataTextureA, global_id.xy, vec4<f32>(totalCrack, leak, crackMemory, semantic_alpha));
}
