// ═══════════════════════════════════════════════════════════════════════════════
//  gen-cyber-terminal.wgsl - Retro Terminal & Digital Rain
//  
//  Category: generative
//  Features: audio-reactive, upgraded-rgba
//  Upgraded: 2026-09-27, 2026-11-01, 2026-12-13 (was 2026-09-21, Batch 42)
//  Ideas: 3x5 segment glyph font; white-hot flickering leader at each drop head; column gaps; bottom restart flash; barrel scanlines; corner misconvergence;
//         shell prompt line with a blinking cursor; CRT glass vignette and window reflection; rolling hum bar with line tear
//  Rescue 2026-12-13: drop phase and glyph re-roll multiplied absolute time by audio (bass, treble)
//  A packing: raw HDR display RGBA history (C read back as the same)
//  Techniques:
//    - Falling digital rain (Matrix-style)
//    - Audio-reactive data stream speed and brightness
//    - CRT emulation (scanlines, phosphor decay, slight curvature)
//    - Temporal accumulation trails via dataTextureC
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn sdSegment(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
    return length(pa - ba * h);
}

// Idea 1 — segment glyph font: a random subset of nine strokes on a 3x5 skeleton
// (7-segment frame + centre stem + one diagonal) so each cell reads as a character.
fn segmentGlyph(cellUV: vec2<f32>, bits: f32, halfWidth: f32) -> f32 {
    let mask = u32(bits * 511.0) | (1u << (u32(bits * 97.0) % 9u));
    let l = -0.26; let r = 0.26; let t = -0.38; let m = 0.0; let b = 0.38;
    var d = 10.0;
    if ((mask & 1u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(l, t), vec2<f32>(r, t))); }
    if ((mask & 2u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(l, m), vec2<f32>(r, m))); }
    if ((mask & 4u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(l, b), vec2<f32>(r, b))); }
    if ((mask & 8u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(l, t), vec2<f32>(l, m))); }
    if ((mask & 16u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(l, m), vec2<f32>(l, b))); }
    if ((mask & 32u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(r, t), vec2<f32>(r, m))); }
    if ((mask & 64u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(r, m), vec2<f32>(r, b))); }
    if ((mask & 128u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(0.0, t), vec2<f32>(0.0, b))); }
    if ((mask & 256u) != 0u) { d = min(d, sdSegment(cellUV, vec2<f32>(r, t), vec2<f32>(l, b))); }
    return 1.0 - smoothstep(halfWidth, halfWidth + 0.035, d);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    let coord = vec2<u32>(global_id.xy);
    if (f32(coord.x) >= resolution.x || f32(coord.y) >= resolution.y) { return; }
    
    let uvFull = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;
    
    let audio = plasmaBuffer[0].xyz;
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    let gridDensity = clamp(u.zoom_params.x, 0.1, 5.0);
    let glyphSharpness = clamp(u.zoom_params.y, 0.0, 1.0);
    let characterBrightness = clamp(u.zoom_params.z, 0.5, 2.0);
    let scanlineBloom = clamp(u.zoom_params.w, 0.0, 2.0);
    
    // CRT Curvature
    var uv = uvFull * 2.0 - 1.0;
    uv = uv * (1.0 + dot(uv, uv) * 0.1);
    uv = uv * 0.5 + 0.5;

    // Idea 9 — hum bar: the 50/60 Hz roll bar drifts up the glass at a constant rate (higher rows = screen up),
    // lifting brightness and tearing the scanlines sideways inside the band.
    let barPos = fract(time * 0.07);
    let barD = fract(uvFull.y - barPos + 0.5) - 0.5;
    let humBar = exp(-(barD * barD) / 0.0049);
    let tear = (hash12(vec2<f32>(floor(uvFull.y * resolution.y / 3.0), floor(time * 24.0))) - 0.5) * 0.012 * humBar;
    uv.x = uv.x + tear;
    
    var col = vec3<f32>(0.0);
    
    if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
        // Digital Rain
        let cols = 32.0 + gridDensity * 38.0;
        let rows = cols * resolution.y / max(resolution.x, 1.0) * 0.9;
        let gridUV = vec2<f32>(floor(uv.x * cols), floor(uv.y * rows));
        let cellUV = fract(uv * vec2<f32>(cols, rows)) - 0.5;
        
        let speed = 2.0 + hash12(vec2<f32>(gridUV.x, 0.0)) * 5.0;
        let columnSeed = hash12(vec2<f32>(gridUV.x, 1.0));
        // Audio is a bounded phase offset, never a multiplier on absolute time (time * bass scrambles every drop late in a session).
        let dropPhase = time * speed + columnSeed + bass * 0.15;
        let dropPos = fract(dropPhase);
        // Head at dropPos, tail trailing up the column (HEAD had the bright end trailing behind the motion).
        let trail = fract(dropPos - uv.y);
        let wrapGen = floor(dropPhase);
        
        // Idea 2 — white-hot leader: the cell at the drop head burns near-white and re-rolls its glyph every frame.
        let leader = 1.0 - smoothstep(0.6 / rows, 1.6 / rows, trail);
        let dataBit = hash12(gridUV + wrapGen * 0.37 + floor(time * 7.0 + treble * 8.0));
        let leaderBit = hash12(gridUV + floor(time * 30.0) * 1.37 + 17.0);
        let bitRain = mix(dataBit, leaderBit, step(0.5, leader));
        // Idea 7 — shell prompt line: one row near the bottom is a prompt: chevron, typed glyphs that grow left to right
        // (a fresh line every ~20 s) and a blinking block cursor. It shares the rain's glyph SDF.
        let promptRow = 2.0;
        let isPrompt = step(abs(gridUV.y - promptRow), 0.5);
        let promptCycle = floor(time * 0.05);
        let typedLen = floor(fract(time * 0.05) * (cols - 6.0) * 0.8);
        let charK = gridUV.x - 3.0;
        let promptBit = hash12(vec2<f32>(gridUV.x, 77.7 + promptCycle * 13.0));
        let bit = mix(bitRain, promptBit, isPrompt);
        let strokeWidth = mix(0.22, 0.055, glyphSharpness);
        // ── Idea 2: corner misconvergence ────────────────────────────
        // The CRT bulge already warps uv. Corners shift the red and blue
        // glyph taps apart; where the taps still agree, the fringe is zero.
        let bulge = dot(uvFull * 2.0 - 1.0, uvFull * 2.0 - 1.0);
        let shift = bulge * 0.045;
        let glyph = segmentGlyph(cellUV, bit, strokeWidth * 0.5);
        let glyphR = segmentGlyph(cellUV + vec2<f32>(shift, 0.0), bit, strokeWidth * 0.5);
        let glyphB = segmentGlyph(cellUV - vec2<f32>(shift, 0.0), bit, strokeWidth * 0.5);
        // Column gaps: seeded blanks so the trail is glyph blocks, not a solid streak.
        let gap = step(0.64, hash12(vec2<f32>(gridUV.x, floor(trail * 7.0) + wrapGen)));
        let intensity = (1.0 - trail) * step(trail, 0.34) * glyph * (1.0 - gap);
        let phosphor = mix(vec3<f32>(0.03, 0.72, 0.16), vec3<f32>(0.12, 1.0, 0.68), mids);
        col = phosphor * intensity * characterBrightness * (1.0 + bass * 2.0 + treble * bit);
        let fringe = smoothstep(0.2, 0.9, bulge);
        let body = characterBrightness * (1.0 + bass * 2.0 + treble * bit) * (1.0 - gap) * step(trail, 0.34);
        col += vec3<f32>(0.5, 0.04, 0.06) * max(glyphR - glyph, 0.0) * body * fringe;
        col += vec3<f32>(0.04, 0.06, 0.45) * max(glyphB - glyph, 0.0) * body * fringe;
        col += vec3<f32>(0.78, 1.0, 0.86) * glyph * leader * (1.0 - gap) * characterBrightness * 1.6;
        // Bottom restart: one cold-green frame where the column wraps, then the new seed.
        let wrapFlash = smoothstep(0.9, 1.0, uv.y) * (1.0 - smoothstep(0.0, 0.04, dropPos));
        col += vec3<f32>(0.16, 0.48, 0.28) * wrapFlash * glyph * characterBrightness * 1.5;
        
        // Idea 7 (cont.): the prompt row replaces the rain on its row.
        let chevD = min(sdSegment(cellUV, vec2<f32>(-0.2, -0.3), vec2<f32>(0.16, 0.0)), sdSegment(cellUV, vec2<f32>(0.16, 0.0), vec2<f32>(-0.2, 0.3)));
        let chevron = (1.0 - smoothstep(strokeWidth * 0.5, strokeWidth * 0.5 + 0.035, chevD)) * step(abs(gridUV.x - 1.0), 0.5);
        let typed = step(0.0, charK) * step(charK, typedLen - 1.0);
        let cursorOn = step(0.5, fract(time * 1.2));
        let cursorBlock = step(abs(charK - typedLen), 0.5) * step(abs(cellUV.x), 0.3) * step(abs(cellUV.y), 0.42) * cursorOn;
        let promptCol = vec3<f32>(0.3, 1.0, 0.6) * (glyph * typed + chevron) * characterBrightness * 1.25
                      + vec3<f32>(0.5, 1.0, 0.75) * cursorBlock * characterBrightness * 1.1
                      + vec3<f32>(0.01, 0.05, 0.025);
        col = col * (1.0 - isPrompt) + promptCol * isPrompt;

        // ── Idea 1: barrel scanlines ────────────────────────────────────
        // The mask follows the curved glass uv, not the flat frame.
        // Scanline Bloom still scales the bloom below.
        let scan = 0.78 + 0.22 * sin(uv.y * resolution.y * 3.14159);
        col *= scan;
        col += phosphor * pow(max(scan, 0.0), 10.0) * scanlineBloom * intensity * 0.18;
        // Idea 9 (cont.): the roll bar lifts brightness and the phosphor haze under it.
        col = col * (1.0 + 0.5 * humBar) + phosphor * 0.05 * humBar;
        // Idea 8 — glass: the tube's corner falloff, and a soft window reflection near the upper left corner
        // (visible over the black between glyphs).
        col = col * (1.0 - 0.4 * smoothstep(0.3, 1.5, bulge));
        let glareD = (uvFull - vec2<f32>(0.24, 0.80)) * vec2<f32>(1.0, 1.5);
        col = col + vec3<f32>(0.55, 0.7, 0.85) * exp(-dot(glareD, glareD) / 0.035) * 0.11;
    }
    
    let inputColor = textureSampleLevel(readTexture, u_sampler, uvFull, 0.0);
    var finalRGB = mix(inputColor.rgb, col, 0.8);
    
    // Temporal Phosphor Trails
    let prevColor = textureLoad(dataTextureC, vec2<i32>(coord), 0).rgb;
    let hdrColor = clamp(mix(finalRGB, prevColor, 0.62 + scanlineBloom * 0.07), vec3<f32>(0.0), vec3<f32>(5.0));
    let mappedColor = acesToneMap(hdrColor * 1.12);
    let phosphorEnergy = dot(mappedColor, vec3<f32>(0.2126, 0.7152, 0.0722));
    let alpha = clamp(phosphorEnergy * 1.35 + length(col) * 0.18, 0.03, 0.98);
    
    textureStore(writeTexture, coord, vec4<f32>(mappedColor, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(hdrColor, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(phosphorEnergy, 0.0, 1.0), 0.0, 0.0, 0.0));
}
