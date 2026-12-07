// ═══════════════════════════════════════════════════════════════════
//  Velvet Scatter Bloom
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium-High
//  Upgraded: 2026-09-08, 2026-10-31, 2026-12-07
//  Ideas: anisotropic nap sheen; held-pointer nap crush; spectral subsurface (§12.2F Beer-Lambert); nap trough; brushed-pile shading mark; pile fibre-tip glints
//  A packing: state — r held brush (0..1), g frame clock (time mod 8 s), b 0, a tag -152.5 (C read next frame);
//             writeTexture keeps ACES display RGBA + semantic alpha
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Scatter, y=Bloom, z=Subsurface, w=LightAngle

// ═══ CHUNK: hash21 + valueNoise (from _hash_library.wgsl) ═══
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
    var v = 0.0;
    var a = 0.5;
    var freq = 1.0;
    for (var i = 0; i < oct; i = i + 1) {
        v += a * valueNoise(p * freq);
        freq *= 2.0;
        a *= 0.5;
    }
    return v;
}

// Soft subsurface scatter approximation (cheap multiple scattering)
fn velvetScatter(col: vec3<f32>, uv: vec2<f32>, radius: f32, depth: f32) -> vec3<f32> {
    let texel = 1.0 / u.config.zw;
    var scatter = vec3<f32>(0.0);
    var wSum = vec3<f32>(0.0);
    let samples = 5;
    for (var i = -samples; i <= samples; i = i + 2) {
        for (var j = -samples; j <= samples; j = j + 2) {
            let off = vec2<f32>(f32(i), f32(j)) * texel * radius * (0.6 + depth * 0.8);
            let s = textureSampleLevel(readTexture, u_sampler, clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
            // ── Idea 1: spectral subsurface (§12.2F Beer–Lambert) ────
            // Red leaves the pile farther than blue. Same taps, different weights.
            let rad = length(vec2<f32>(f32(i), f32(j)));
            let wR = exp(-rad * 0.16);
            let wG = exp(-rad * 0.25);
            let wB = exp(-rad * 0.42);
            scatter += vec3<f32>(s.r * wR, s.g * wG, s.b * wB);
            wSum += vec3<f32>(wR, wG, wB);
        }
    }
    return scatter / max(wSum, vec3<f32>(1e-4));
}

fn acesTonemap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / res;
    let time = u.config.x;

    // Audio climate
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Parameters (sliders)
    let scatterAmt = u.zoom_params.x * (1.0 + bass * 0.6);      // 0..2
    let bloomAmt = u.zoom_params.y * (0.8 + treble * 0.7);      // 0..1.5
    let subsurface = u.zoom_params.z;                           // 0..1
    let lightAngle = u.zoom_params.w * 6.28318;                 // 0..2π

    // Mouse as living key light
    let mouse = u.zoom_config.yz;
    let mouseDir = normalize(mouse - uv + vec2<f32>(0.0001));
    let mouseDist = length(mouse - uv);
    let mouseLight = smoothstep(0.55, 0.08, mouseDist) * (0.6 + bass * 0.5);

    // Input
    let input = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let luma = dot(input.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let edge = length(vec2<f32>(
        luma - dot(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0015, 0.0), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114)),
        luma - dot(textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, 0.0015), 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114))
    ));

    // Velvet scatter — stronger in darker, less detailed regions (classic velvet look)
    let darkMask = smoothstep(0.65, 0.15, luma);
    let held = step(0.5, u.zoom_config.w);
    let crush = held * smoothstep(0.22, 0.0, mouseDist);
    let scatterRadius = scatterAmt * (0.8 + darkMask * 1.4) * (1.0 + mids * 0.3) * (1.0 - crush * 0.7);
    let scattered = velvetScatter(input.rgb, uv, scatterRadius, depth);

    // ── Idea 3: brushed-pile shading mark (previous frame, C) ───────
    // A finger drawn across velvet flattens the pile; the brushed track
    // reads darker and recovers as the fibres spring back. Held in A as
    // state: max(brushed now, last frame decayed in real time).
    let brushNow = smoothstep(0.10, 0.0, mouseDist) * (0.5 + 0.5 * held);
    let clockNow = fract(time / 8.0) * 8.0;
    let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let dtC = fract((clockNow - prevC.g) / 8.0) * 8.0;
    let ownC = prevC.a <= -152.0 && prevC.a > -153.0 && dtC <= 0.5;
    let brushPrev = select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.9), ownC);
    let brushHeld = max(brushNow, brushPrev);
    let brushMark = brushHeld - brushNow;

    // Subsurface color shift (warmth in shadows, cool on edges)
    let subColor = mix(vec3<f32>(0.85, 0.6, 0.45), vec3<f32>(0.4, 0.65, 0.95), 0.5 + 0.5 * sin(lightAngle + uv.y * 3.0));
    var velvet = mix(input.rgb, scattered, darkMask * subsurface * 0.85);
    velvet = mix(velvet, input.rgb, crush * 0.45);
    let napDir = vec2<f32>(-sin(lightAngle), cos(lightAngle));
    let napDot = max(dot(mouseDir, napDir), 0.0);
    let napSheen = pow(napDot, 6.0) * (1.0 - darkMask * 0.3) * (1.0 - crush);
    // ── Idea 2: nap trough ──────────────────────────────────────────
    // Velvet goes dark just off the sheen peak. Same nap direction.
    let napTrough = smoothstep(0.2, 0.45, napDot) * (1.0 - smoothstep(0.55, 0.85, napDot));
    velvet *= 1.0 - napTrough * 0.28 * (1.0 - crush);
    velvet += vec3<f32>(0.95, 0.90, 0.85) * napSheen * 0.22;

    // ── Idea 4: pile fibre-tip glints ───────────────────────────────
    // Fibre tips lean along the nap: fine streaks stretched along napDir
    // catch the key light, strongest where the sheen is.
    let pxc = uv * res;
    let fibre = valueNoise(vec2<f32>(dot(pxc, vec2<f32>(-napDir.y, napDir.x)) * 0.9, dot(pxc, napDir) * 0.12));
    velvet *= 1.0 + (fibre - 0.5) * 0.2 * (0.35 + napSheen * 1.5) * (1.0 - crush);

    // Add living subsurface glow
    let subGlow = fbm(uv * 7.0 + time * 0.04, 3) * darkMask * subsurface * 0.6;
    velvet = mix(velvet, subColor, subGlow * 0.7);

    // Edge bloom (audio reactive)
    let bloomMask = pow(smoothstep(0.03, 0.22, edge), 1.8) * bloomAmt;
    let bloomColor = mix(vec3<f32>(0.95, 0.9, 0.82), vec3<f32>(0.6, 0.75, 1.0), mids * 0.6);
    let bloom = bloomColor * bloomMask * (1.0 + treble * 0.8);

    // Mouse light interaction — "touching" the velvet reveals hidden color
    let lightTint = subColor * mouseLight * 0.9;
    velvet = velvet + lightTint * (0.6 + bass * 0.4);

    // Final composite
    var col = velvet + bloom;

    // Atmospheric haze on far depth
    let haze = (1.0 - depth) * 0.08 * (0.5 + bass * 0.3);
    col = mix(col, vec3<f32>(0.08, 0.06, 0.11), haze);

    // Film-like gentle contrast curve
    col = pow(col, vec3<f32>(0.92));

    // Semantic alpha — higher on glowing bloom and mouse-lit areas (beautiful for stacking)
    let glowEnergy = bloomMask + subGlow * 0.6 + mouseLight * 0.5;
    let semantic_alpha = clamp(0.72 + glowEnergy * 0.38, 0.55, 1.0);

    // Subtle grain that breathes with treble
    let grain = (hash21(uv * 920.0 + time * 19.0) - 0.5) * 0.018 * (0.3 + treble * 0.6);
    col += grain;

    col = acesTonemap(clamp(col, vec3<f32>(0.0), vec3<f32>(4.0)));

    // Idea 3 draw (display space): the flattened track is darker and a
    // little warmer, fading as the pile recovers.
    col = col * (1.0 - brushMark * vec3<f32>(0.30, 0.34, 0.36));

    let display = vec4<f32>(col, semantic_alpha);
    textureStore(writeTexture, global_id.xy, display);

    // Depth encodes glow energy for downstream effects
    let glowDepth = clamp(0.15 + glowEnergy * 0.55 + (1.0 - depth) * 0.1, 0.0, 0.98);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(glowDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(brushHeld, clockNow, 0.0, -152.5));
}
