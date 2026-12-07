// ═══════════════════════════════════════════════════════════════════
//  Cyber Halftone Scanner
//  Category: image
//  Features: rotated screens, scanline, audio-reactive, plasma-tint,
//            mouse-driven, click-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-02, 2026-12-07
//  Ideas: AM circular cells on 15/75/0/45 screens; scanline hard-dot; interlaced field shear (§12.2B); lamp dropout (§12.2B); latent drum charge; dot gain
//  A packing: STATE (held beam excitation, clock = time mod 8 s, 0, tag -140.5); display RGBA in writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=DotScale, y=ScanSpeed, z=Separation, w=Brightness

const PI:  f32 = 3.14159265358979323846;
const TAU: f32 = 6.28318530717958647692;
// (PHI removed — was unused)

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 1: AM circular cells under the existing rotated screens (keep angles).
fn amCell(uv: vec2<f32>, angle: f32, scale: f32) -> f32 {
    let s = sin(angle);
    let c = cos(angle);
    let rot = mat2x2<f32>(c, -s, s, c);
    let st = (rot * uv) * scale;
    let cell = fract(st) - 0.5;
    return length(cell) * 1.41421356;
}

// ── Idea 6: dot gain — ink spreads into the paper, so mid-tone dots print larger than their
// nominal area (Murray–Davies spread): zero at paper and at solid, largest at a 50 % dot.
fn dotGain(t: f32) -> f32 {
    let c = clamp(t, 0.0, 1.0);
    return t + 0.06 * c * (1.0 - c);
}

// Small 1D value hash -> [0, 1), used to pick burst sweep directions.
fn hash11(p: f32) -> f32 {
    return fract(sin(p * 127.1) * 43758.5453123);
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

    // Params — bass amplifies dot density and scan speed, treble boosts brightness
    let dotScale   = mix(50.0, 400.0, u.zoom_params.x) * (1.0 + bass * 0.2);
    let scanSpeed  = u.zoom_params.y * 2.0 * (1.0 + bass * 0.4);
    let sep        = u.zoom_params.z * 0.05;
    let brightness = u.zoom_params.w * 2.0 * (1.0 + treble * 0.2);

    // Scanline
    let scanY = fract(time * scanSpeed * 0.5);
    let scanDist = abs(uv.y - scanY);
    let scanIntensity = exp(-scanDist * scanDist * 90.0);

    // Cyber glitch skip — every couple of seconds the sweep can stutter-
    // jump to a new row, driven by a hash of the quantized clock and
    // gated by treble so the glitch follows the music's transients.
    let glitchSlot = floor(time * 0.5);
    let glitchGate = step(0.7, hash11(glitchSlot * 7.31)) * step(0.25, treble);
    let glitchY = fract(scanY + hash11(glitchSlot * 3.77) * 0.5) ;
    let scanYGlitch = mix(scanY, glitchY, glitchGate);
    let scanGlitchDist = abs(uv.y - scanYGlitch);
    let scanGlitch = exp(-scanGlitchDist * scanGlitchDist * 90.0) * glitchGate;

    // Modulate the sweep by the live FFT band under its vertical position.
    // scanY in [0,1) -> bins 1-8, always real audio data.
    let scanBand = plasmaBuffer[u32(scanY * 8.0) + 1u].x;
    let scanLive = scanIntensity * (0.6 + scanBand * 0.8);

    // Click scan bursts — each live ripple fires a secondary horizontal
    // scanline that sweeps away from its click row. Same exp(-d^2 * 90)
    // profile as the primary scanline, vertical velocity +-0.5 rows/s with
    // direction chosen by a hash of the click position, ~1.5s fade.
    var burstIntensity = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age <= 0.0 || age > 1.5) { continue; }
        let dir = select(-0.5, 0.5, hash11(rp.x * 57.0 + rp.y * 113.0) >= 0.5);
        let burstY = fract(rp.y + dir * age);
        // Wrap-aware row distance so the sweep slides across the screen
        // edge without a visible pop when fract() wraps around.
        let burstRaw = abs(uv.y - burstY);
        let burstDist = min(burstRaw, 1.0 - burstRaw);
        let fade = 1.0 - age / 1.5;
        burstIntensity = burstIntensity + exp(-burstDist * burstDist * 90.0) * fade * fade;
    }
    burstIntensity = min(burstIntensity, 1.0);

    // Pointer bloom — near the cursor the dots swell like a magnifying
    // lamp: +0.15 threshold boost with a smoothstep falloff of ~0.25 radius.
    let mouse = u.zoom_config.yz;
    let mouseDist = distance(uv, mouse);
    let mouseBloom = (1.0 - smoothstep(0.0, 0.25, mouseDist)) * 0.15;

    // ── Idea 5: latent drum charge — the scan head's photoconductor keeps its charge for a moment
    // after the beam passes. A holds the raw beam excitation and a clock; history decays in real
    // time (τ 0.3 s) and is accepted only with this shader's tag and dt ≤ 0.5 s. Only the deficit
    // (held − now) draws: hard dots linger in the wake and a cyan phosphor glow is added after ACES.
    // The beam excitation depends only on the row, so the state is per row: read column 0 of this row.
    let beamNow = clamp(scanLive + scanGlitch + burstIntensity, 0.0, 1.0);
    let prevC = textureLoad(dataTextureC, vec2<i32>(0, coord.y), 0);
    let clk = time - floor(time / 8.0) * 8.0;
    let dtC = fract((clk - prevC.g) / 8.0) * 8.0;
    let validC = prevC.a > -141.0 && prevC.a <= -140.0 && dtC > 0.0 && dtC <= 0.5;
    let heldPrev = select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.3), validC);
    let beamHeld = max(beamNow, heldPrev);
    let wake = beamHeld - beamNow;

    // Combined excitation feeding the halftone thresholds below.
    let boost = scanLive * 0.4 + scanGlitch * 0.3 + burstIntensity * 0.4 + mouseBloom;

    // Sample texture with chromatic separation
    let texR = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>( sep,  sep), 0.0).r;
    let texG = textureSampleLevel(readTexture, u_sampler, uv, 0.0).g;
    let texB = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>( sep,  sep), 0.0).b;

    // ── Idea 1: interlaced field — odd scanner rows lag half a dot, so the screens shear (§12.2B)
    let scanField = f32((global_id.y + u32(time * 24.0)) & 1u);
    let sheared = uv + vec2<f32>(scanField * 0.5 / max(dotScale, 1.0), 0.0);

    // Canonical CMYK screen angles — AM cells, not sin×sin.
    let patR = amCell(sheared, 15.0  * PI / 180.0, dotScale);
    let patG = amCell(sheared, 75.0  * PI / 180.0, dotScale);
    let patB = amCell(sheared,  0.0,                dotScale);
    let patK = amCell(sheared, 45.0  * PI / 180.0, dotScale * 1.05);

    let thrR0 = dotGain(texR * brightness + boost);
    let thrG0 = dotGain(texG * brightness + boost);
    let thrB0 = dotGain(texB * brightness + boost);
    let thrK0 = dotGain(dot(vec3<f32>(texR, texG, texB), vec3<f32>(0.299, 0.587, 0.114)) * brightness + boost);

    // ── Idea 2: lamp dropout — a missed scanline goes to paper with an exponential tail (§12.2B)
    let drop = step(0.972, hash11(floor(uv.y * 240.0) * 0.17 + floor(time * 5.0))) * exp(-uv.x * 2.4);
    let lampMiss = drop * (0.45 + clamp(scanLive, 0.0, 1.0) * 0.55);
    let openLamp = 1.0 - lampMiss;
    let thrR = thrR0 * openLamp;
    let thrG = thrG0 * openLamp;
    let thrB = thrB0 * openLamp;
    let thrK = thrK0 * openLamp;

    // Idea 2: scan hard-dot — under the scanline the AM threshold goes binary.
    let hardAmt = clamp(scanLive + scanGlitch + burstIntensity * 0.5 + wake * 0.8, 0.0, 1.0);
    let softR = 1.0 - smoothstep(thrR - 0.07, thrR + 0.07, patR);
    let softG = 1.0 - smoothstep(thrG - 0.07, thrG + 0.07, patG);
    let softB = 1.0 - smoothstep(thrB - 0.07, thrB + 0.07, patB);
    let softK = 1.0 - smoothstep(thrK - 0.07, thrK + 0.07, patK);
    let r = mix(softR, step(patR, thrR), hardAmt);
    let g = mix(softG, step(patG, thrG), hardAmt);
    let b = mix(softB, step(patB, thrB), hardAmt);
    let k = mix(softK, step(patK, thrK), hardAmt);

    // Cyber-tinted
    let cyan    = vec3<f32>(0.0, 0.85, 1.0) * r;
    let magenta = vec3<f32>(1.0, 0.0, 0.7)  * g;
    let yellow  = vec3<f32>(1.0, 0.85, 0.0) * b;
    let halftone = (cyan + magenta + yellow) * (1.0 - k * 0.4);

    // Plasma palette tint along scan stripe.
    // GUARDED: wrap the palette index into the live FFT bins 1-8 — the old
    // `palIdx % 256u` read past the real bin count and returned zeros
    // (dead black tint). mids nudges the palette drift for extra life.
    let palIdx = (u32(clamp((scanY + time * 0.05 + mids * 0.1) * 255.0, 0.0, 255.0)) % 8u) + 1u;
    let scanTint = plasmaBuffer[palIdx].rgb;
    let tintAmt = scanLive * 0.4 + scanGlitch * 0.3 + burstIntensity * 0.4;
    let srcA = textureSampleLevel(readTexture, u_sampler, uv, 0.0).a;
    // Semantic alpha
    let coverage = (r + g + b) / 3.0;
    let alpha = clamp(coverage * 0.6 + scanIntensity * 0.3 + burstIntensity * 0.2 + srcA * 0.1, 0.0, 1.0);
    // Idea 5 (display space): cyan phosphor wake on the inked dots behind the sweep.
    let phos = wake * 0.32 * (0.35 + 0.65 * coverage);
    let mapped = clamp(acesToneMap(halftone + scanTint * tintAmt) + vec3<f32>(0.25, 0.9, 1.0) * phos, vec3<f32>(0.0), vec3<f32>(1.0));
    let outCol = vec4<f32>(mapped, alpha);

    // Depth pass-through
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    textureStore(writeTexture, coord, outCol);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(beamHeld, clk, 0.0, -140.5));
}
