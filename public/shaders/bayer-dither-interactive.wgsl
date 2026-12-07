// ═══════════════════════════════════════════════════════════════════
//  Bayer Dither Interactive
//  Category: retro-glitch
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-09, 2026-11-01, 2026-12-07
//  Ideas: interleaved-gradient-noise assist; channel-rotated Bayer; error coring; tile seam; lens resolution settle
//  A packing: state — r = held lens influence, g = clock (time mod 8 s), b = 0, a = -201.5 (band (-202,-201] tag).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA (alpha unchanged in meaning).
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash2(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn bayer8(pos: vec2<u32>) -> f32 {
    let x = pos.x & 7u;
    let y = pos.y & 7u;
    let idx = y * 8u + x;
    let table = array<f32, 64>(
        0.0, 32.0, 8.0, 40.0, 2.0, 34.0, 10.0, 42.0,
        48.0, 16.0, 56.0, 24.0, 50.0, 18.0, 58.0, 26.0,
        12.0, 44.0, 4.0, 36.0, 14.0, 46.0, 6.0, 38.0,
        60.0, 28.0, 52.0, 20.0, 62.0, 30.0, 54.0, 22.0,
        3.0, 35.0, 11.0, 43.0, 1.0, 33.0, 9.0, 41.0,
        51.0, 19.0, 59.0, 27.0, 49.0, 17.0, 57.0, 25.0,
        15.0, 47.0, 7.0, 39.0, 13.0, 45.0, 5.0, 37.0,
        63.0, 31.0, 55.0, 23.0, 61.0, 29.0, 53.0, 21.0
    );
    return table[idx] / 64.0;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let aspect = resolution.x / resolution.y;
    let bitDepthParam = u.zoom_params.x;
    let contrast = mix(0.5, 2.5, u.zoom_params.y);
    let spread = u.zoom_params.z;
    let pixelScaleMax = mix(1.0, 20.0, u.zoom_params.w);
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    let bitModes = array<f32, 3>(1.0, 3.0, 7.0);
    let modeIdx = clamp(i32(bass * 3.0), 0, 2);
    var levels = bitModes[modeIdx];
    levels = mix(levels, max(2.0, floor(bitDepthParam * 15.0) + 1.0), 0.5);

    let mouseDist = distance((uv - mouse) * vec2<f32>(aspect, 1.0), vec2<f32>(0.0));
    let influenceNow = smoothstep(0.5, 0.0, mouseDist);
    // ── Idea 3: lens resolution settle — the coarse-pixel lens does not snap back to fine dither when the
    // pointer leaves: each texel's lens influence is held and relaxes in real time (tau 0.15 s), so the
    // chunky zone re-resolves in a short wake behind the pointer. State only (never colour): a still pointer
    // gives exactly HEAD's picture. History counts only with this file's tag and a frame gap <= 0.5 s.
    let prevS = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clock = fract(u.config.x / 8.0) * 8.0;
    let tagOk = prevS.a <= -201.0 && prevS.a > -202.0;
    let dtS = fract((clock - clamp(prevS.g, 0.0, 8.0)) / 8.0) * 8.0;
    let heldDecay = clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.15);
    // Below 0.05 the zone counts as re-resolved (the dot-mask pitch would otherwise flip on a vanishing tail).
    let heldPrev = select(0.0, heldDecay, tagOk && dtS <= 0.5 && heldDecay > 0.05);
    let influence = max(influenceNow, heldPrev);

    let depth = clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r, 0.0, 1.0);
    let depthScale = mix(1.15, 0.75, depth);

    let pixelScale = mix(1.0, pixelScaleMax * depthScale * (1.0 + bass * 0.2), influence);
    let pixelUV = clamp(
        (floor(uv * resolution / pixelScale) * pixelScale + 0.5 * pixelScale) / resolution,
        vec2<f32>(0.001), vec2<f32>(0.999)
    );
    let baseColor = textureSampleLevel(readTexture, u_sampler, pixelUV, 0.0).rgb;
    let contrasted = clamp((baseColor - 0.5) * contrast + 0.5, vec3<f32>(0.0), vec3<f32>(1.0));

    let blueNoise = hash2(vec2<f32>(global_id.xy) + fract(u.config.x * 1.618) * 100.0) * 0.08 - 0.04;
    // Idea 1: interleaved gradient noise assist mixed into the Bayer threshold.
    let pix = vec2<f32>(global_id.xy);
    let ign = fract(52.9829189 * fract(dot(pix, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
    let bayerR = bayer8(vec2<u32>(global_id.xy)) - 0.5;
    let threshold = (mix(bayerR, ign, 0.32) + blueNoise) * spread * (0.4 + treble * 0.6);

    let texel = vec2<f32>(1.0) / resolution;
    // Idea 2: channel-rotated Bayer — G +4, B +2 (classic color dither).
    let bayerG = bayer8(vec2<u32>(global_id.xy) + vec2<u32>(4u, 0u)) - 0.5;
    let bayerB = bayer8(vec2<u32>(global_id.xy) + vec2<u32>(0u, 2u)) - 0.5;
    let thrG = (mix(bayerG, ign, 0.32) + blueNoise) * spread * (0.4 + treble * 0.6);
    let thrB = (mix(bayerB, ign, 0.32) + blueNoise) * spread * (0.4 + treble * 0.6);
    let qR = floor((contrasted.r + threshold) * levels) / levels;
    let qG = floor((contrasted.g + thrG) * levels) / levels;
    let qB = floor((contrasted.b + thrB) * levels) / levels;
    let errVec = contrasted - vec3<f32>(qR, qG, qB);

    let neighbor = textureSampleLevel(readTexture, u_sampler, clamp(pixelUV + vec2<f32>(texel.x, texel.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let nQ = floor(neighbor * levels) / levels;
    // ── Idea 1: error coring ─────────────────────────────────────────
    // Residuals smaller than a fraction of one level do not diffuse.
    // Influence still gates how much of the rest is applied.
    let errMag = length(errVec);
    let core = smoothstep(0.12 / max(levels, 1.0), 0.4 / max(levels, 1.0), errMag);
    let errDiff = (neighbor - nQ) * 0.25 * influence * core;
    let dithered = vec3<f32>(
        floor((contrasted.r + threshold + errDiff.r) * levels) / levels,
        floor((contrasted.g + thrG + errDiff.g) * levels) / levels,
        floor((contrasted.b + thrB + errDiff.b) * levels) / levels
    );

    let paletteMix = clamp(bass * 2.5, 0.0, 1.0);
    let retro1bit = step(vec3<f32>(0.5), dithered);
    let retro4bit = floor(dithered * 15.0) / 15.0;
    let retro8bit = floor(dithered * 255.0) / 255.0;
    var retroColor = mix(dithered, retro8bit, paletteMix * 0.3);
    retroColor = mix(retroColor, retro4bit, smoothstep(0.3, 0.7, paletteMix) * 0.4);
    retroColor = mix(retroColor, retro1bit, smoothstep(0.7, 1.0, paletteMix) * 0.5);

    let phosphorPos = fract(uv * resolution / pixelScale);
    let dotMask = step(0.15, phosphorPos.x) * step(0.15, phosphorPos.y);
    let phosphor = retroColor * dotMask * (0.92 + mids * 0.12);

    let edge = length(dithered - floor(dithered * levels) / levels) * levels;
    let caAmt = smoothstep(0.02, 0.0, edge) * 0.08 * influence;
    let caColor = vec3<f32>(
        phosphor.r * (1.0 + caAmt),
        phosphor.g,
        phosphor.b * (1.0 - caAmt * 0.5)
    );

    let scanline = smoothstep(0.85, 0.2, abs(fract(uv.y * resolution.y / pixelScale) - 0.5));
    let halo = vec3<f32>(1.0, 0.15 + treble * 0.15, 0.65) * scanline * influence * 0.1;

    // ── Idea 2: tile seam ────────────────────────────────────────────
    // The 8×8 Bayer period darkens on its boundary when Dither Spread is up.
    let onTileEdge = select(0.0, 1.0, (global_id.x & 7u) == 0u || (global_id.y & 7u) == 0u);
    let seam = onTileEdge * clamp(spread, 0.0, 1.0) * 0.22;
    let finalColor = acesToneMap(max((caColor + halo) * (1.0 - seam), vec3<f32>(0.0)));

    let ditherConf = 1.0 - length(errDiff) * 2.0;
    let srcA = textureSampleLevel(readTexture, u_sampler, pixelUV, 0.0).a;
    let alpha = clamp(influence * 0.35 + scanline * 0.15 + ditherConf * 0.2 + bass * 0.06 + srcA * 0.1, 0.1, 0.92);
    let outDepth = clamp(depth + influence * 0.05, 0.0, 1.0);
    let outCol = vec4<f32>(finalColor, alpha);

    textureStore(writeTexture, vec2<i32>(global_id.xy), outCol);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(influence, clock, 0.0, -201.5));
}
