// ═══════════════════════════════════════════════════════════════════
//  ink-dispersion-guided
//  Category: advanced-hybrid
//  Features: depth-guided-filtering, ink-halftone, mouse-driven, audio-reactive (plasmaBuffer[0]: bass -> wet spread, treble -> wick reach), upgraded-rgba
//  Complexity: High
//  Chunks From: ink_dispersion_alpha (halftone dots, edge ink), conv-guided-filter-depth (guided filter, mouse aperture)
//  Created: 2026-04-18
//  By: Agent CB-6 — Alpha & Post-Process Enhancer
//  Upgraded: 2026-11-01, 2026-11-22, 2026-12-06, 2026-12-07
//  Ideas: edge-tangent halftone screen (45° grid turns to follow contours where the guided image has structure); guide-variance dot feathering (crisp dots at depth/image edges, wet blotted dots in smooth regions); perspective screen pitch (guide depth scales the halftone pitch: near coarse, far fine, strength = depth_influence); depth-silhouette ink contour (guide variance promoted to an ink outline at depth discontinuities); coffee-ring wet dots (blotted dots carry pigment to a dark rim; bass swells the wet spread); capillary wick (ink lines bleed a fibrous grey feather into the paper beside them; treble extends the reach); screen plate off the key line; verso show-through; wet-ink dry-down (C read: ink newly laid where coverage rose over last frame lands dark and glossy and dries lighter in real time, ~0.45 s); dot gain (halftone dots spread into the paper, midtones most)
//  A packing: A = state, not colour: (ink coverage, wetness W 0..1, frame clock = time mod 8 s, tag -61.5); C reads it back.
//             writeTexture = ACES display RGBA (ink colour, ink coverage) unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════
//  Depth-Guided Ink Halftone
//  Applies a depth-guided edge-preserving filter to the input, then
//  renders the result as ink-style halftone dots. The guided filter
//  radius and epsilon are modulated by depth and mouse distance,
//  creating sharper ink near edges and softer diffusion in smooth
//  depth regions.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn getLuma(color: vec3<f32>) -> f32 {
    return dot(color, vec3<f32>(0.299, 0.587, 0.114));
}

// Narkowicz ACES. Display ink only; coverage stays in alpha.
fn aces(x_in: vec3<f32>) -> vec3<f32> {
  let x = max(x_in, vec3<f32>(0.0));
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12_(p: vec2<f32>) -> f32 {
    var p3_ = fract(vec3<f32>(p.xyx) * 0.1031);
    p3_ = p3_ + dot(p3_, p3_.yzx + 33.33);
    return fract((p3_.x + p3_.y) * p3_.z);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) {
        return;
    }
    let uv = vec2<f32>(global_id.xy) / resolution;
    let pixelSize = 1.0 / resolution;
    let time = u.config.x;
    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    let dotSize = u.zoom_params.x * 20.0 + 2.0;
    let edgeThresh = max(0.01, (1.0 - u.zoom_params.y) * 0.5);
    let levels = floor(u.zoom_params.z * 10.0) + 2.0;
    let inkDensity = u.zoom_params.w;

    // ═══ CHUNK: Guided filter preprocessing (from conv-guided-filter-depth.wgsl) ═══
    let radiusBase = i32(mix(1.0, 5.0, u.zoom_params.x));
    let epsilonBase = mix(0.0001, 0.05, u.zoom_params.y);
    let depthInfluence = u.zoom_params.z;
    let mouseInfluence = u.zoom_params.w;

    let mouseDist = length(uv - mousePos);
    let mouseFactor = exp(-mouseDist * mouseDist * 6.0) * mouseInfluence;
    let radiusFinal = i32(mix(f32(radiusBase), f32(radiusBase) * 0.4, mouseFactor));
    let epsilon = mix(epsilonBase * 3.0, epsilonBase * 0.1, mouseFactor);

    var rippleDepth = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rElapsed = time - ripple.z;
        if (rElapsed > 0.0 && rElapsed < 2.5) {
            let rDist = length(uv - ripple.xy);
            let wave = exp(-rDist * rDist * 40.0) * (1.0 - rElapsed / 2.5);
            rippleDepth = rippleDepth + wave;
        }
    }

    let maxRadius = min(radiusFinal, 4);
    var sumGuide = 0.0;
    var sumInput = vec3<f32>(0.0);
    var sumGuideInput = vec3<f32>(0.0);
    var sumGuide2 = 0.0;
    var count = 0.0;

    for (var dy = -maxRadius; dy <= maxRadius; dy++) {
        for (var dx = -maxRadius; dx <= maxRadius; dx++) {
            let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
            let guideVal = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + offset, 0.0).r + rippleDepth * 0.1;
            let inputVal = textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).rgb;
            sumGuide += guideVal;
            sumInput += inputVal;
            sumGuideInput += inputVal * guideVal;
            sumGuide2 += guideVal * guideVal;
            count += 1.0;
        }
    }

    let meanGuide = sumGuide / max(count, 1.0);
    let meanInput = sumInput / max(count, 1.0);
    let meanGI = sumGuideInput / max(count, 1.0);
    let meanGuide2 = sumGuide2 / max(count, 1.0);
    let varGuide = meanGuide2 - meanGuide * meanGuide;

    let a = (meanGI - meanGuide * meanInput) / (varGuide + epsilon);
    let b = meanInput - a * meanGuide;
    let guide = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r + rippleDepth * 0.1;
    let filteredColor = a * guide + b;
    let original = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let color = mix(original, filteredColor, depthInfluence);

    // ═══ CHUNK: Ink halftone (from ink_dispersion_alpha.wgsl) ═══
    var gx = vec3<f32>(0.0);
    var gy = vec3<f32>(0.0);
    for (var i: i32 = -1; i <= 1; i = i + 1) {
        for (var j: i32 = -1; j <= 1; j = j + 1) {
            let offset = vec2<f32>(f32(i), f32(j)) * pixelSize;
            let s = textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).xyz;
            let luma = getLuma(s);
            var wx = 0.0;
            var wy = 0.0;
            if (i == -1) { wx = -1.0; }
            if (i == 1) { wx = 1.0; }
            if (j == -1) { wy = -1.0; }
            if (j == 1) { wy = 1.0; }
            if (j == 0) { wx = wx * 2.0; }
            if (i == 0) { wy = wy * 2.0; }
            gx = gx + vec3<f32>(luma * wx);
            gy = gy + vec3<f32>(luma * wy);
        }
    }
    // Sobel magnitude (luma is replicated across channels; the old length(gx+gy) only saw diagonals)
    let gradL = vec2<f32>(gx.x, gy.x);
    let edge = length(gradL);
    let isEdge = select(0.0, 1.0, edge > edgeThresh);

    let luma = getLuma(color);
    // IDEA 1: edge-tangent screen. Classic 45 deg screen angle, folded toward the
    // contour tangent (mod 90 deg, the grid's symmetry) where the image has structure,
    // so dots line up along edges like an engraved halftone.
    let baseAngle = 0.7853982;
    let tangent = atan2(gradL.y, gradL.x) + 1.5707963;
    var dAng = tangent - baseAngle;
    dAng = dAng - 1.5707963 * round(dAng / 1.5707963);
    let structure = smoothstep(edgeThresh * 0.5, edgeThresh * 2.0, edge) * depthInfluence;
    let ang = baseAngle + dAng * structure;
    let cs = cos(ang);
    let sn = sin(ang);
    let pix = vec2<f32>(global_id.xy);
    // ── Idea 3: perspective screen pitch ─────────────────────────────────
    // The guide (depth) already steers the filter; it now also scales the screen pitch, the way
    // a hand-cut halftone/engraving keeps near surfaces coarse and far ones fine (catalog depth:
    // 1 = near). Strength rides the existing depth_influence role. Where depth is flat the pitch
    // is constant; at a depth step the screen shifts phase, which the silhouette contour hides.
    let pitchK = clamp(depthInfluence * 1.6, 0.0, 1.0);
    let pitch = dotSize * mix(1.0, mix(0.7, 1.3, clamp(guide, 0.0, 1.0)), pitchK);
    // ── Idea 7: screen plate off the key ───────────────────────────────
    // The halftone is a separate plate from the contour ink. A fraction of
    // a cell up-left, so the dots no longer sit on the line. Contours,
    // wick, and silhouette are not shifted.
    let gridPos = vec2<f32>(cs * pix.x + sn * pix.y, -sn * pix.x + cs * pix.y) / vec2<f32>(pitch) + vec2<f32>(-0.40, 0.26);
    let gridCenter = floor(gridPos) + vec2<f32>(0.5);
    let dist = length(gridPos - gridCenter);
    let quantColor = floor(color * levels) / vec3<f32>(levels);
    let dotRadius0 = (1.0 - luma) * 0.7;
    // ── Idea 10: dot gain ───────────────────────────────────────────────────
    // Printed dots spread as the ink soaks into the paper fibres: the classic midtone-peaked gain (zero for
    // an empty or a full cell, most at 50% cover); heavier ink spreads more.
    let dotRadius = dotRadius0 + 0.3 * dotRadius0 * (1.0 - dotRadius0 / 0.7) * (0.5 + inkDensity);
    // IDEA 2: feather by guide variance + gradient. Crisp where the guide/image has an
    // edge, soft wet blots in smooth regions (more ink spreads more).
    let sharp = clamp(edge / (edgeThresh * 2.0) + sqrt(max(varGuide, 0.0)) * 8.0, 0.0, 1.0);
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let feather = mix(0.22, 0.03, sharp) * (0.6 + 0.8 * inkDensity) * (1.0 + 0.5 * audio.x * (1.0 - sharp));
    let isDot = 1.0 - smoothstep(dotRadius - feather, dotRadius + feather, dist);

    var finalColor = quantColor;
    var ink_alpha = 0.0;

    if (isEdge > 0.5) {
        let line_density = inkDensity * 0.9 + 0.05;
        ink_alpha = line_density;
        finalColor = mix(finalColor, vec3<f32>(0.02, 0.02, 0.04), isEdge * inkDensity);
    }
    if (isDot > 0.02) {
        let dot_coverage = smoothstep(0.0, 0.7, 1.0 - luma);
        let dot_alpha = dot_coverage * inkDensity * 0.85 * isDot;
        // ── Idea 5: coffee-ring wet dots ─────────────────────────────────────
        // Where Idea 2 leaves a dot wet (low `sharp`), evaporation drags pigment to the
        // contact line: a dark ring just inside the dot edge, a paler core.
        let wet = 1.0 - sharp;
        let ringW = max(feather * 1.5, 0.06);
        let ring = smoothstep(dotRadius - 2.0 * ringW, dotRadius - 0.5 * ringW, dist) * isDot * wet;
        let coreK = mix(0.7, 0.82, wet) - 0.3 * ring * (0.5 + inkDensity);
        finalColor = mix(finalColor, finalColor * coreK, isDot * 0.8);
        ink_alpha = max(ink_alpha, dot_alpha);
    }
    // ── Idea 6: capillary wick ─────────────────────────────────────────────
    // Just under the ink-line threshold the Sobel magnitude marks paper right beside a
    // line; wet ink wicks into it along the fibres: a soft grey feather broken by a static
    // fibre hash (elongated cells). Treble pushes the reach (lower start), bounded.
    let wickLo = edgeThresh * mix(0.25, 0.12, audio.z);
    let fibre = hash12_(floor(pix * vec2<f32>(0.5, 0.17)) + vec2<f32>(11.0, 3.0));
    let wick = smoothstep(wickLo, edgeThresh, edge) * (1.0 - isEdge) * mix(0.45, 1.0, fibre) * inkDensity;
    finalColor = mix(finalColor, vec3<f32>(0.08, 0.08, 0.11), wick * 0.85);
    ink_alpha = max(ink_alpha, wick * 0.5);
    // ── Idea 4: depth-silhouette ink contour ───────────────────────────────
    // varGuide (the guide's local variance, already computed for the filter and the dot
    // feather) is large exactly where the window straddles a depth discontinuity. Promoted to a
    // thin dark outline round near/far silhouettes, drawn over the screen like an engraver's
    // contour. Flat depth -> no contour (same dormancy as the guided filter itself).
    let silhouette = smoothstep(0.04, 0.10, sqrt(max(varGuide, 0.0)));
    let silW = silhouette * (0.45 + 0.5 * inkDensity);
    finalColor = mix(finalColor, vec3<f32>(0.02, 0.02, 0.04), silW);
    ink_alpha = max(ink_alpha, silW * (inkDensity * 0.9 + 0.35));
    // ── Idea 8: verso show-through ─────────────────────────────────────
    // Thin paper. The other side of the sheet is this picture flipped
    // left-right: dark ink there warms the paper here, and heavy ink on
    // this side hides it. Strength rides Ink Density.
    let versoL = getLuma(textureSampleLevel(readTexture, u_sampler, clamp(vec2<f32>(1.0 - uv.x, uv.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    let show = (1.0 - versoL) * (1.0 - ink_alpha) * (0.15 + 0.55 * inkDensity);
    finalColor = mix(finalColor, finalColor * vec3<f32>(0.78, 0.70, 0.58), clamp(show, 0.0, 1.0));
    if (ink_alpha < 0.01) {
        ink_alpha = mix(0.15, 0.45, luma * inkDensity);
    }

    // paper tooth: HEAD hashed (uv * time * 0.001) - smooth blotches at t~1 s, flicker noise by
    // t~200 s. Now a static per-pixel tooth (same +-2.5% amplitude).
    let paper_tex = 0.95 + 0.05 * hash12_(vec2<f32>(global_id.xy) + vec2<f32>(100.0));
    ink_alpha = ink_alpha * paper_tex;

    if (mousePos.x >= 0.0) {
        let dVec = uv - mousePos;
        let d = length(dVec);
        // Rescue 2026-12-06: reversed smoothstep edges are undefined in WGSL; same falloff, defined
        let vignette = 1.0 - smoothstep(0.2, 0.8, d * 0.5);
        finalColor = finalColor * vignette;
        ink_alpha = mix(ink_alpha, min(1.0, ink_alpha * 1.2), vignette * 0.5);
    }

    // Depth-modulated dot size variation
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthBoost = 1.0 + depth * 0.3;
    finalColor = clamp(finalColor * depthBoost, vec3<f32>(0.0), vec3<f32>(1.0));

    let display = aces(finalColor);

    // ── Idea 9: wet-ink dry-down (THE READ) ─────────────────────────────────
    // Fresh ink on paper is darker and a little glossy while wet and dries lighter (printers' dry-down).
    // Wherever the ink coverage rose over last frame's (a dot grows, a line moves in under video, the
    // pointer or a ripple moves the guided filter) the new ink lands wet; wetness W then dries in REAL time
    // (exp(-dt / 0.45 s), dt from the frame clock in A.b). A holds state, not colour: (coverage, W, clock,
    // tag -61.5). A still photo lays no new ink, so it stays exactly HEAD; zero C / another effect's C
    // (tag outside (-62,-61]) / a stale clock read as "nothing laid, dry": frame 1 is HEAD, no fade-in.
    let prevInk = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtInk = fract((time - prevInk.b) / 8.0) * 8.0;
    let inkOk = prevInk.a <= -61.0 && prevInk.a > -62.0 && dtInk <= 0.5;
    let laid = select(0.0, max(ink_alpha - clamp(prevInk.r, 0.0, 1.0), 0.0), inkOk);
    let wetW = max(smoothstep(0.04, 0.25, laid), select(0.0, clamp(prevInk.g, 0.0, 1.0), inkOk) * exp(-dtInk / 0.45));
    // Wet ink: darker and a touch cooler (the pigment film is still saturated), plus a faint gloss on the
    // wet film's lit side. Weighted by how much ink is there.
    let wetK = wetW * clamp(ink_alpha, 0.0, 1.0);
    let shown = clamp(display * (1.0 - 0.3 * wetK) * mix(vec3<f32>(1.0), vec3<f32>(0.92, 0.95, 1.05), wetK)
                      + vec3<f32>(0.05) * wetK * hash12_(pix * 0.5 + vec2<f32>(7.0)), vec3<f32>(0.0), vec3<f32>(1.0));
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(shown, ink_alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(ink_alpha, 0.0, 0.0, ink_alpha));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(ink_alpha, wetW, clockNow, -61.5));
}
