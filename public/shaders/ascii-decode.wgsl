// ═══════════════════════════════════════════════════════════════════
//  ascii-decode
//  Category: stylize
//  Features: mouse-driven, upgraded-rgba, depth-aware, audio-reactive
//  Upgraded: 2026-11-01 (was 2026-03-22), 2026-12-06, 2026-12-07
//  Ideas: falling column head; cell gutter; decode rim; stream tail with in-place glyph mutation; decode scramble halo (cells flip through wrong glyphs before they decode); parity pip on odd glyphs; scan gap on every other pair of rows
//  REPAIR: a head over a highlight no longer turns its block glyph into an empty cell (the shift wrapped 6 -> 0)
//  A packing: ACES display RGBA (C holds a little matrix green)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn get_luminance(color: vec3<f32>) -> f32 {
    return dot(color, vec3<f32>(0.299, 0.587, 0.114));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// pcg3d / u32ToUnit / hashCell31 copied verbatim from _std/_std_hash.wgsl (integer lattice hash, no sin()).
fn pcg3d(v_in: vec3<u32>) -> vec3<u32> {
  var v = v_in * 1664525u + 1013904223u;
  v.x += v.y * v.z;
  v.y += v.z * v.x;
  v.z += v.x * v.y;
  v = v ^ (v >> vec3<u32>(16u));
  v.x += v.y * v.z;
  v.y += v.z * v.x;
  v.z += v.x * v.y;
  return v;
}

fn u32ToUnit(x: u32) -> f32 {
  return f32(x >> 8u) * (1.0 / 16777216.0);
}

fn hashCell31(c: vec3<i32>) -> f32 {
  return u32ToUnit(pcg3d(bitcast<vec3<u32>>(c)).x);
}

fn character(uv: vec2<f32>, char_index: i32) -> f32 {
    var center = abs(uv - 0.5);
    var dist = length(uv - 0.5);
    var val = 0.0;

    // 0: Empty
    if (char_index == 0) {
        val = 0.0;
    }
    // 1: Dot
    else if (char_index == 1) {
        val = step(dist, 0.1);
    }
    // 2: Plus
    else if (char_index == 2) {
        val = step(max(center.x, center.y), 0.4) * step(min(center.x, center.y), 0.08); // Cross
    }
    // 3: Slash
    else if (char_index == 3) {
        val = step(abs((uv.x - 0.5) - (uv.y - 0.5)), 0.1) * step(abs(uv.x - 0.5), 0.4);
    }
    // 4: X
    else if (char_index == 4) {
        let d1 = abs((uv.x - 0.5) - (uv.y - 0.5));
        let d2 = abs((uv.x - 0.5) + (uv.y - 0.5));
        val = step(min(d1, d2), 0.08) * step(abs(uv.x - 0.5), 0.4);
    }
    // 5: Box
    else if (char_index >= 5) {
        val = step(max(center.x, center.y), 0.35); // Box outline?
        if (char_index > 5) {
             val = step(max(center.x, center.y), 0.4); // Solid block
        }
    }
    return val;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;

    // Params
    let gridSizeParam = 5.0 + u.zoom_params.x * 30.0; // 5 to 35
    let decodeRadius = u.zoom_params.y * 0.5; // 0 to 0.5 screen width
    let matrixSpeed = u.zoom_params.z;
    let globalMix = u.zoom_params.w; // 0 to 1

    let aspect = resolution.x / resolution.y;

    // Calculate Grid
    let gridUV = uv * vec2<f32>(resolution.x / gridSizeParam, resolution.y / gridSizeParam);
    let cellUV = fract(gridUV);
    let cellID = floor(gridUV);

    // Sample texture at center of cell for color/luminance
    let sampleUV = (cellID + 0.5) / vec2<f32>(resolution.x / gridSizeParam, resolution.y / gridSizeParam);
    var texColor = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
    let lum = get_luminance(texColor);

    // Quantize luminance to char index (0-6)
    var charIdx = i32(lum * 6.99);

    // ── Idea 1: falling column head ──────────────────────────────────
    // The column hash still chooses which columns rain. The highlight is a
    // short run of cells falling down that column. Matrix Speed offsets phase.
    // A little of last frame's green holds behind the head.
    // Rescue: Matrix Speed used to multiply absolute time. Default 0.5 keeps config.x * 3.5.
    let time = u.config.x * 3.5 + (matrixSpeed - 0.5) * 22.0;
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let colHash = fract(sin(cellID.x * 12.9898) * 43758.5453);
    let columnOn = step(0.9, colHash);
    let rows = max(resolution.y / gridSizeParam, 1.0);
    let headRow = fract(colHash + time * 0.15) * rows;
    let rowDelta = abs(cellID.y - headRow);
    let rowDist = min(rowDelta, abs(rows - rowDelta));
    // Bass lengthens the head. Silence keeps the old 2.4-cell run.
    let head = smoothstep(2.4 + audio.x * 5.0, 0.0, rowDist);
    if (columnOn > 0.5 && head > 0.35) {
        // REPAIR: HEAD wrapped 6 -> 0 here, so a head over a highlight became an empty cell.
        charIdx = min(charIdx + 1, 6);
        texColor = texColor * (1.0 + head * 0.5);
    }

    // ── Idea 4: stream tail ──────────────────────────────────────────
    // A stream has a head and a tail that fades behind it (up the column); the
    // head above is symmetric. `behind` is 0 at the head and grows upward, so the
    // cells ahead of the head are far "behind" and stay dark. Tail glyphs light
    // even over a dark photo, and re-roll in place at a stepped 2.5 Hz.
    let behind = fract((headRow - cellID.y) / rows) * rows;
    let tailLen = rows * mix(0.3, 0.8, fract(colHash * 37.7));
    let tail = pow(clamp(1.0 - behind / tailLen, 0.0, 1.0), 2.0) * columnOn;
    let cellI = vec2<i32>(i32(cellID.x), i32(cellID.y));
    if (tail > 0.06) {
        let mutStep = i32(floor(u.config.x * 2.5 + u32ToUnit(pcg3d(bitcast<vec3<u32>>(vec3<i32>(cellI, -7))).x) * 8.0));
        charIdx = max(charIdx, 1 + i32(hashCell31(vec3<i32>(cellI, mutStep)) * 4.99));
    }

    // ── Idea 5: decode scramble halo ─────────────────────────────────
    // Decoding is not instant: cells near the decode window flip through wrong glyphs
    // (stepped 4 Hz, per-cell phase and order) before they give way to the photo.
    // The window is measured at the cell centre, so a whole cell flips, not half a glyph.
    let cellDist = length((sampleUV - u.zoom_config.yz) * vec2<f32>(aspect, 1.0));
    // Treble widens the halo. Silence keeps the old probability.
    let scrambleP = 0.6 * (1.0 - smoothstep(0.0, 0.18, max(cellDist - decodeRadius, 0.0))) * (1.0 + audio.z * 0.4);
    var scrambled = 0.0;
    if (scrambleP > 0.0) {
        let order = pcg3d(bitcast<vec3<u32>>(vec3<i32>(cellI, 91)));   // .x = which cells flip first, .y = their phase
        scrambled = step(u32ToUnit(order.x), scrambleP);
        if (scrambled > 0.5) {
            let scrStep = i32(floor(u.config.x * 4.0 + u32ToUnit(order.y) * 8.0));
            charIdx = 1 + i32(hashCell31(vec3<i32>(cellI, scrStep * 3 + 17)) * 5.99);
        }
    }

    let shape = character(cellUV, charIdx);

    // ── Idea 2: cell gutter ──────────────────────────────────────────
    // A margin at the cell edge, so the seven shapes sit in a terminal cell.
    let cellEdge = min(min(cellUV.x, 1.0 - cellUV.x), min(cellUV.y, 1.0 - cellUV.y));
    let gutter = smoothstep(0.0, 0.07, cellEdge);

    let inkLum = max(max(lum, tail * 0.8), scrambled * 0.55);   // Ideas 4 and 5 light cells the photo leaves dark
    var matrixColor = vec3<f32>(0.0, 1.0, 0.2) * shape * inkLum * gutter;
    matrixColor += vec3<f32>(0.55, 1.0, 0.72) * shape * gutter * head * columnOn;
    matrixColor += vec3<f32>(0.55, 1.0, 0.72) * shape * gutter * head * columnOn * audio.x;
    matrixColor += vec3<f32>(0.0, 0.35, 0.08) * shape * gutter * tail * audio.y;
    matrixColor += vec3<f32>(0.55, 1.0, 0.72) * shape * gutter * scrambled * 0.3;
    // ── Idea 6: parity pip. Odd glyph indices carry a corner mark.
    let pip = step(0.5, f32(charIdx & 1)) * step(0.78, cellUV.x) * step(0.78, cellUV.y) * gutter;
    matrixColor += vec3<f32>(0.4, 1.0, 0.55) * pip * inkLum;
    // ── Idea 7: scan gap. Every other pair of cell rows is dimmer. Spatial.
    let scan = 0.72 + 0.28 * step(0.5, fract(cellID.y * 0.25));
    matrixColor *= scan;
    // Mids lift every lit glyph. Silence is a multiply by 1.
    matrixColor *= (1.0 + audio.y * 0.85);

    // Mouse Interaction
    var mousePos = u.zoom_config.yz;
    let distVec = (uv - mousePos) * vec2<f32>(aspect, 1.0);
    var dist = length(distVec);

    // Decode Mask (smoothstep for soft edge)
    // Inside the radius decodeMask -> 0 (photo). Outside -> 1 (matrix).
    let decodeMask = smoothstep(decodeRadius, decodeRadius + 0.1, dist);

    let originalColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;

    // ── Idea 3: decode rim ───────────────────────────────────────────
    // Where the mask is mid-range, glyph ink sits on the photo instead of
    // a linear dissolve. Decode Radius still places that edge.
    let rim = smoothstep(0.02, 0.22, decodeMask) * smoothstep(0.72, 0.28, decodeMask);
    let punched = mix(originalColor, matrixColor, shape * gutter);
    var finalColor = mix(originalColor, matrixColor, decodeMask);
    finalColor = mix(finalColor, punched, rim);
    finalColor = mix(originalColor, finalColor, globalMix);

    let coord = vec2<i32>(global_id.xy);
    let prev = textureLoad(dataTextureC, coord, 0).rgb;
    let matrixGreen = prev.g * (1.0 - prev.r) * decodeMask * globalMix;
    finalColor += vec3<f32>(0.0, 0.22, 0.05) * matrixGreen * (0.25 + head * 0.75);
    finalColor = acesToneMap(max(finalColor, vec3<f32>(0.0)));

    let depth = textureLoad(readDepthTexture, coord, 0).r;
    let luma = dot(finalColor, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(mix(0.55, 1.0, luma) * mix(0.75, 1.0, depth) + shape * decodeMask * globalMix * 0.2, 0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(finalColor, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(finalColor, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
