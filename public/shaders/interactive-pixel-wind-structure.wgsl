// ═══════════════════════════════════════════════════════════════════
//  interactive-pixel-wind-structure
//  Category: advanced-hybrid
//  Features: mouse-driven, feedback, structure-tensor, flow, audio-reactive
//  Complexity: High
//  Chunks From: interactive-pixel-wind.wgsl, conv-structure-tensor-flow.wgsl
//  Created: 2026-04-18
//  Upgraded: 2026-11-10, 2026-12-06, 2026-12-07
//  Ideas: coherence-gated wind; real LIC streaks along flow; held-pointer gust; saltation specks; cross-gust braid;
//         (2026-12-07) dashed saltation (specks trail a tail downwind); eddy cascade (second turbulence octave).
//         Audio (plasmaBuffer[0]): bass = gust cells (patches of stronger wind), mid = eddy depth (finer octave),
//         treble = grit lift (more grains leave the ground, longer dashes). All three are 0 at silence.
//  A packing: pre-ACES display RGBA in A (the trail). ACES on writeTexture only.
//  By: Agent CB-25
// ═══════════════════════════════════════════════════════════════════
//  Wind direction is driven by the dominant texture orientation
//  extracted from the structure tensor. Line Integral Convolution
//  guides the wind flow while mouse creates vortices. Includes
//  chromatic aberration and feedback trails.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn sampleLuma(uv: vec2<f32>, pixelSize: vec2<f32>, dx: i32, dy: i32) -> f32 {
    let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
    return dot(textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
}

fn smoothTensor(uv: vec2<f32>, pixelSize: vec2<f32>) -> vec4<f32> {
    var sum = vec4<f32>(0.0);
    for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
            let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
            let p = uv + offset;
            let gx = -1.0 * sampleLuma(p, pixelSize, -1, -1) + -2.0 * sampleLuma(p, pixelSize, -1, 0) + -1.0 * sampleLuma(p, pixelSize, -1, 1)
                   +  1.0 * sampleLuma(p, pixelSize,  1, -1) +  2.0 * sampleLuma(p, pixelSize,  1, 0) +  1.0 * sampleLuma(p, pixelSize,  1, 1);
            let gy = -1.0 * sampleLuma(p, pixelSize, -1, -1) + -2.0 * sampleLuma(p, pixelSize, 0, -1) + -1.0 * sampleLuma(p, pixelSize, 1, -1)
                   +  1.0 * sampleLuma(p, pixelSize, -1,  1) +  2.0 * sampleLuma(p, pixelSize, 0,  1) +  1.0 * sampleLuma(p, pixelSize, 1,  1);
            sum += vec4<f32>(gx * gx, gy * gy, gx * gy, 0.0);
        }
    }
    return sum / 9.0;
}

fn random(st: vec2<f32>) -> f32 {
    return fract(sin(dot(st.xy, vec2<f32>(12.9898, 78.233))) * 43758.5453123);
}

fn safeNorm2(v: vec2<f32>) -> vec2<f32> {
    let len = length(v);
    return select(vec2<f32>(1.0, 0.0), v / max(len, 1e-5), len > 1e-4);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn noise(st: vec2<f32>) -> f32 {
    let i = floor(st);
    let f = fract(st);
    let a = random(i);
    var b = random(i + vec2<f32>(1.0, 0.0));
    let c = random(i + vec2<f32>(0.0, 1.0));
    var d = random(i + vec2<f32>(1.0, 1.0));
    let u = f * f * (3.0 - 2.0 * f);
    return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let uv = vec2<f32>(global_id.xy) / resolution;
    let pixelSize = 1.0 / resolution;
    let time = u.config.x;
    let mousePos = u.zoom_config.yz;

    let strength = u.zoom_params.x * 0.1;
    let turbulence = u.zoom_params.y;
    let trails = u.zoom_params.z;
    let shift = u.zoom_params.w;

    // Audio. Each band drives a different mechanism of the wind, never a global gain.
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    // Compute structure tensor for flow direction
    let tensor = smoothTensor(uv, pixelSize);
    let Jxx = tensor.x;
    let Jyy = tensor.y;
    let Jxy = tensor.z;
    let trace = Jxx + Jyy;
    let det = Jxx * Jyy - Jxy * Jxy;
    let diff = sqrt(max((Jxx - Jyy) * (Jxx - Jyy) + 4.0 * Jxy * Jxy, 0.0));
    let lambda1 = (trace + diff) * 0.5;
    let lambda2 = (trace - diff) * 0.5;
    // Idea 1: coherence gate — textured / edged areas stream, flat areas stay calm
    let coherence = clamp((lambda1 - lambda2) / (lambda1 + lambda2 + 1e-4), 0.0, 1.0);
    let windGate = 0.25 + 0.75 * smoothstep(0.05, 0.6, coherence);
    var eigenvec = vec2<f32>(1.0, 0.0);
    if (abs(Jxy) > 0.0001 || abs(Jxx - lambda1) > 0.0001) {
        eigenvec = safeNorm2(vec2<f32>(lambda1 - Jyy, Jxy));
    }

    // Mouse vortex disturbance
    let mouseDist = length(uv - mousePos);
    // Idea 3: held pointer = gust (wider, stronger vortex)
    let held = step(0.5, u.zoom_config.w);
    let mouseFactor = exp(-mouseDist * mouseDist * mix(8.0, 3.0, held)) * (1.0 + held * 0.6);
    let mouseAngle = atan2(uv.y - mousePos.y, uv.x - mousePos.x);
    let vortex = vec2<f32>(-sin(mouseAngle), cos(mouseAngle)) * mouseFactor;
    eigenvec = safeNorm2(mix(eigenvec, vortex, clamp(mouseFactor, 0.0, 1.0)));

    // Ripple turbulence
    var rippleTurb = vec2<f32>(0.0);
    let rippleCount = u32(u.config.y);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rElapsed = time - ripple.z;
        if (rElapsed > 0.0 && rElapsed < 3.0) {
            let rDist = length(uv - ripple.xy);
            let ring = (rDist - rElapsed * 0.3) * 8.0;
            let wave = exp(-ring * ring);
            let turbAngle = atan2(uv.y - ripple.xy.y, uv.x - ripple.xy.x) + rElapsed * 3.0;
            rippleTurb += vec2<f32>(cos(turbAngle), sin(turbAngle)) * wave * (1.0 - rElapsed / 3.0);
        }
    }
    eigenvec = safeNorm2(eigenvec + rippleTurb * 2.0);

    // ── Idea 4: cross-gust braid ────────────────────────────────────
    // The flow already has a direction. A perpendicular wobble, phased
    // along that direction, braids the streaks. Turbulence still owns
    // the amount, and it still also adds the noise offset below.
    let gustPerp = vec2<f32>(-eigenvec.y, eigenvec.x);
    let braid = sin(time * 0.8 + dot(uv, eigenvec) * 12.0) * turbulence * 0.4;
    eigenvec = safeNorm2(eigenvec + gustPerp * braid);

    // Wind vector follows texture flow
    let n = noise(uv * 10.0 + vec2<f32>(time));
    // ── Idea 7: eddy cascade ────────────────────────────────────────
    // Turbulence was one octave of noise. Real eddies come in a cascade: a second octave at
    // 2.3x the frequency, 1.7x the drift and a modest weight (0.35 of the base octave; the -5/6 slope would be 0.5), two-dimensional
    // so the small eddies have a direction. Turbulence still owns the amount. Mid adds weight to
    // the fine octave (mid-range energy = mid-scale eddies); 0.35 at silence, 0.9 at mid 1.
    let eddyP = uv * 23.0 + vec2<f32>(time * 1.7, -time * 1.1);
    let eddy = vec2<f32>(noise(eddyP), noise(eddyP + vec2<f32>(17.3, 9.1))) - 0.5;
    let turbOffset = ((vec2<f32>(n) - 0.5) + eddy * (0.35 + 0.55 * mid)) * turbulence * 0.05;
    // Audio (bass): gust cells. Wind arrives in patches that sweep across the scene; a slow,
    // low-frequency noise multiplies the wind offset. 1.0 at bass 0, bounded 0.58..1.78 at bass 1.
    let gustCell = noise(uv * 2.2 + vec2<f32>(time * 0.17, time * 0.05));
    let gust = 1.0 + 0.6 * bass * (2.0 * gustCell - 0.7);
    let offset = eigenvec * strength * gust * max(windGate, clamp(mouseFactor, 0.0, 1.0)) + turbOffset;

    // Sample with wind offset
    var color = textureSampleLevel(readTexture, u_sampler, uv - offset, 0.0);

    // Chromatic aberration based on wind
    let redOffset = offset * (1.0 + shift * 5.0);
    let blueOffset = offset * (1.0 - shift * 5.0);
    let r = textureSampleLevel(readTexture, u_sampler, uv - redOffset, 0.0).r;
    let b = textureSampleLevel(readTexture, u_sampler, uv - blueOffset, 0.0).b;
    color = vec4<f32>(r, color.g, b, color.a);

    // Idea 2: line integral convolution — 6 taps upwind along the flow direction
    var lic = vec3<f32>(0.0);
    var licW = 0.0;
    for (var k = 1; k <= 6; k++) {
        let fk = f32(k);
        let w = 1.0 - fk / 7.0;
        lic += textureSampleLevel(readTexture, u_sampler, uv - offset - eigenvec * pixelSize * fk * (2.0 + strength * 40.0), 0.0).rgb * w;
        licW += w;
    }
    lic /= licW;
    let licMix = clamp(turbulence * 0.7 * windGate, 0.0, 0.85);
    color = vec4<f32>(mix(color.rgb, lic, licMix), color.a);

    // ── Idea 5: saltation specks ───────────────────────────────────
    // Grit rides a coherent flow. The hash is spatial and stable; it
    // only pulses slowly, so it does not re-roll every frame. Turbulence
    // scales the amount. The specks are in the colour the trail mixes.
    // ── Idea 6: dashed saltation ────────────────────────────────────
    // A grain in a gale is a dash, not a dot. The same 72x54 speck hash is read at three taps
    // stepped upwind along the flow, the farther taps weaker, so each lit cell trails a comet
    // tail downwind. The step is the file's own wind speed (Strength). Tap 0 is HEAD's speck.
    // Audio (treble): grit lift. A lower threshold lets more grains leave the ground and the
    // dashes lengthen. 0.78 and the base dash at silence.
    let windSpeed = clamp(strength * 10.0, 0.0, 1.0);
    let dashStep = 0.25 + 1.0 * windSpeed + 0.6 * treble;
    let speckCell = uv * vec2<f32>(72.0, 54.0);
    let liftThr = 0.78 - 0.14 * treble;
    var salt = 0.0;
    for (var j = 0; j < 3; j++) {
        let fj = f32(j);
        let speck = random(floor(speckCell - eigenvec * dashStep * fj));
        let twinkle = 0.55 + 0.45 * sin(time * 0.6 + speck * 6.28318);
        salt = max(salt, smoothstep(liftThr, 0.96, speck) * twinkle * (1.0 - 0.32 * fj));
    }
    salt = salt * coherence * turbulence;
    color = vec4<f32>(color.rgb + vec3<f32>(0.9, 0.93, 0.96) * salt * 0.45, color.a);

    // Feedback trail
    let historyUV = uv - offset * 0.5;
    let hc = clamp(vec2<i32>(historyUV * resolution), vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1));
    let history = textureLoad(dataTextureC, hc, 0);
    let trailAmt = clamp(trails + held * clamp(mouseFactor, 0.0, 1.0) * 0.25, 0.0, 0.97);
    var finalColor = mix(color, history, trailAmt);
    // Coherence is the streaming coverage. Calm areas keep more of the source alpha.
    let alpha = clamp(mix(color.a, 0.35 + 0.65 * coherence, 0.75), 0.0, 1.0);
    finalColor = vec4<f32>(finalColor.rgb, alpha);
    // A stays pre-ACES so the next frame's trail does not tone-map twice.
    let display = aces(max(finalColor.rgb, vec3<f32>(0.0)));

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, alpha));
    textureStore(dataTextureA, global_id.xy, finalColor);

    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
