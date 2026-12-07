// ═══════════════════════════════════════════════════════════════════
//  Anamorphic Flare
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, lens-flare, upgraded-rgba
//  Complexity: Medium
//  Chunks From: anamorphic-flare
//  Upgraded: 2026-09-11, 2026-11-09, 2026-11-29, 2026-12-07
//  Ideas: threshold-gated highlight streak; blue-line ghost; oval 2:1 anamorphic ghosts;
//         power-law glare tail (soft inverse-square, §12.2F); per-channel streak extent;
//         front-element dirt lit by the flare; cylinder-element striae; sensor image lag (C read: a moving
//         flare drags a short decaying residual of itself); veiling-glare black lift
//  Rescue (2026-11-29): sample at pixel centres (gid/res softened the photo passthrough)
//  A packing: A.rgb = ACES display RGB without the image-lag residual (writeTexture adds it);
//             A.a = -45 - 0.99*F, F = flare energy 1 - exp(-L(flare)) (band (-46,-45] = this shader's history).
//             writeTexture alpha = HEAD's flare alpha, unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ ADVANCED ALPHA FUNCTIONS ═══

// Mode 6: Luminance Key Alpha
fn luminanceKeyAlpha(color: vec3<f32>, threshold: f32, softness: f32) -> f32 {
    let luma = dot(color, vec3<f32>(0.299, 0.587, 0.114));
    return smoothstep(threshold - softness, threshold + softness, luma);
}

// Mode 5: Effect Intensity Alpha
fn effectIntensityAlpha(intensity: f32, falloff: f32) -> f32 {
    return mix(0.3, 1.0, intensity * falloff);
}

// Combined flare alpha
fn calculateFlareAlpha(
    color: vec3<f32>,
    intensity: f32,
    params: vec4<f32>
) -> f32 {
    let lumaAlpha = luminanceKeyAlpha(color, params.y, params.z * 0.2);
    let effectAlpha = effectIntensityAlpha(intensity, params.x);
    return clamp(lumaAlpha * effectAlpha, 0.0, 1.0);
}

const PI: f32 = 3.14159265359;
const TWO_PI: f32 = 6.28318530718;
const STRIA_PERIOD: f32 = 0.014; // uv height between streak hairlines
const STRIA_SPREAD: f32 = 0.034; // uv half-height of the hairline bundle
const DIRT_CELLS: f32 = 11.0;     // dirt grid cells per frame height

fn hexagonAperture(uv: vec2<f32>, size: f32, soft: f32) -> f32 {
    let r = length(uv);
    let angle = atan2(uv.y, uv.x);
    let sectorAngle = fract(angle / (PI / 3.0)) * (PI / 3.0) - PI / 6.0;
    let dist = r * cos(sectorAngle) / cos(PI / 6.0);
    return smoothstep(size + soft, size - soft, dist);
}

fn spectralDispersion(angle: f32, dispersion: f32) -> vec3<f32> {
    let redOffset = 1.0 - dispersion * 0.3;
    let greenOffset = 1.0;
    let blueOffset = 1.0 + dispersion * 0.5;
    return vec3<f32>(redOffset, greenOffset, blueOffset);
}

fn anamorphicStreak(uv: vec2<f32>, lightPos: vec2<f32>, streakLength: f32, width: f32, dispersion: f32, striae: f32) -> vec3<f32> {
    let toLight = uv - lightPos;
    let distX = abs(toLight.x);
    let distY = abs(toLight.y);
    // ── Idea 3: per-channel streak extent ───────────────────────────────
    // A dispersive element stretches each wavelength to a different length along the
    // streak: all channels agree at the core (blue-white) and the tail runs blue
    // (red shortest, blue longest). HEAD multiplied a blue tint by distance instead;
    // here the colour lives in the extent. A small baseline keeps it visible at Color Shift 0.
    let dd = 0.25 + dispersion;
    let ext = clamp(vec3<f32>(1.0 - 0.45 * dd, 1.0, 1.0 + 0.8 * dd), vec3<f32>(0.3), vec3<f32>(3.0));
    // ── Idea 5: cylinder-element striae ─────────────────────────────────
    // The ground surface of a cylinder element is never perfect: the streak is a bright core
    // flanked by fainter parallel hairlines whose strength wanders along its length. `striae`
    // fades the structure in only when a line period spans enough pixels to be resolved; at
    // striae = 0 the profile is exactly HEAD's single exponential.
    let lineCoord = toLight.y / STRIA_PERIOD;
    let lineIdx = round(lineCoord);
    let comb = cos(PI * (lineCoord - lineIdx));
    let comb2 = comb * comb;
    let comb4 = comb2 * comb2;
    let drift = 0.65 + 0.35 * sin(distX * 17.0 + lineIdx * 2.4);
    // The hairline bundle is compact (gaussian in y), so it stays part of the streak and never
    // reads as scanlines across the frame.
    let bundle = exp(-distY * distY / (STRIA_SPREAD * STRIA_SPREAD));
    let profile = mix(exp(-distY * 50.0 / width),
                      0.6 * exp(-distY * 50.0 / width) + 0.95 * bundle * comb4 * comb4 * select(drift, 1.0, lineIdx == 0.0),
                      striae);
    let hStreak = exp(-distX / (streakLength * ext)) * profile;
    let vStreak = exp(-distY / (streakLength * 0.1)) * exp(-distX * 100.0 / width);
    let streak = hStreak * 0.9 + vec3<f32>(vStreak * 0.1);
    let baseTint = vec3<f32>(0.5, 0.7, 1.0);
    return streak * baseTint;
}

// ── Idea 4: front-element dirt lit by the flare ───────────────────────
// Dust and smears on the front element are far inside the focus distance, so they only show
// where flare light rakes across them, as soft defocused discs in the lens's tall anamorphic
// bokeh shape. A static jittered grid (one speck per cell at most, kept inside its cell so
// nothing is clipped, no frame term): the dirt never moves, only the light on it does.
fn lensDirt(uvA: vec2<f32>) -> f32 {
    let g = uvA * DIRT_CELLS;
    let cell = floor(g);
    let h = fract(sin(vec3<f32>(dot(cell, vec2<f32>(127.1, 311.7)),
                                dot(cell, vec2<f32>(269.5, 183.3)),
                                dot(cell, vec2<f32>(113.5, 271.9)))) * 43758.5453);
    let h2 = fract(h.z * 17.31 + h.x * 5.77);
    // sizes vary widely (mostly small motes, a few large smudges) and positions use all the
    // room the cell leaves them, so the grid never reads as a grid
    let radius = 0.07 + 0.27 * h2 * h2;
    let room = vec2<f32>(radius / 1.35, radius / 0.8) + vec2<f32>(0.02);
    let centre = mix(room, vec2<f32>(1.0) - room, h.xy);
    let d = length((g - cell - centre) * vec2<f32>(1.35, 0.8)) / radius;
    // faint soft body with a barely brighter rim, as a defocused particle images
    let disc = 1.0 - smoothstep(0.45, 1.0, d);
    let rim = smoothstep(0.35, 0.75, d);
    let weight = fract(h2 * 9.7 + h.y * 3.1);
    return disc * (0.75 + 0.25 * rim) * step(h.z, 0.46) * (0.3 + 0.7 * weight * weight);
}

// ── Idea 1: anamorphic ghosts are 2:1 ovals ───────────────────────────
// An anamorphic lens squeezes the image 2:1 horizontally, so its iris images (ghosts,
// bokeh) are hexagons stretched ×2 along x. HEAD drew round hexagons (spherical iris).
const ANAMORPHIC_SQUEEZE: f32 = 2.0;

fn ghostElement(uv: vec2<f32>, lightPos: vec2<f32>, offset: vec2<f32>, size: f32, intensity: f32, aspectVec: vec2<f32>) -> vec3<f32> {
    let center = vec2<f32>(0.5, 0.5);
    let ghostPos = center + (center - lightPos) * offset * 2.0 + offset;
    // aspect-corrected, then squeezed: the ghost is a circle-of-the-lens drawn as a 2:1 oval
    let dv = (uv - ghostPos) * aspectVec * vec2<f32>(1.0 / ANAMORPHIC_SQUEEZE, 1.0);
    let dist = length(dv);
    // soft rim: a ghost is an out-of-focus iris image, not a cut-out
    let hex = hexagonAperture(dv / size, 0.8, 0.12);
    let falloff = exp(-dist * dist * 8.0 / size);
    let ghostTint = vec3<f32>(1.0, 0.95, 0.9);
    return hex * falloff * intensity * ghostTint;
}

fn volumetricRays(uv: vec2<f32>, lightPos: vec2<f32>, intensity: f32) -> f32 {
    let toLight = lightPos - uv;
    let angle = atan2(toLight.y, toLight.x);
    let dist = length(toLight);
    // ── Rescue R3: pow(sin(..), 4.0) has a possibly NEGATIVE base (undefined → NaN on real GPUs);
    // sin⁴ written as a product is identical for every valid input.
    let rs = sin(angle * 12.0 + dist * 20.0);
    let rs2 = rs * rs;
    let rayPattern = rs2 * rs2;
    let radialFalloff = 1.0 / (1.0 + dist * 3.0);
    return rayPattern * radialFalloff * intensity * 0.3;
}

fn centralGlow(uv: vec2<f32>, lightPos: vec2<f32>, size: f32) -> vec3<f32> {
    let dist = length(uv - lightPos);
    let core = exp(-dist * 15.0 / size);
    let corona = exp(-dist * 5.0 / size) * 0.3;
    let glowTint = vec3<f32>(0.8, 0.9, 1.0);
    return (core + corona) * glowTint;
}

// ── Idea 2: power-law glare tail (soft inverse-square, §12.2F) ──────────
// Real veiling glare falls off as ~1/(r²+r0²), not exponentially; HEAD's glow is two
// exponentials that end abruptly. The long exp() factor only bounds the tail to the frame.
// uvA / lightA are aspect-corrected so the veil is round on any canvas.
fn glareTail(uvA: vec2<f32>, lightA: vec2<f32>, r0: f32) -> vec3<f32> {
    let d = uvA - lightA;
    let d2 = dot(d, d);
    let inv = (r0 * r0) / (d2 + r0 * r0);
    return inv * exp(-sqrt(d2) * 2.0) * vec3<f32>(0.8, 0.9, 1.0);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    // Rescue: sample at pixel centres (HEAD's gid/res softened the photo by a half texel).
    let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
    let lightPos = u.zoom_config.yz;
    let time = u.config.x;
    // ── Rescue R1: aspect-correct the radial terms ────────────────────────
    // HEAD measured glow / rays / starburst / halo / ghost shapes in raw uv, so on 16:9 they
    // were ellipses. The streak and blue line stay in uv (their length is a fraction of the
    // frame width by design). Identical at aspect 1.
    let aspectVec = vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
    let uvA = uv * aspectVec;
    let lightA = lightPos * aspectVec;
    let hasAudio = arrayLength(&plasmaBuffer) > 0u;
    let bass = select(0.0, plasmaBuffer[0].x, hasAudio);
    let treble = select(0.0, plasmaBuffer[0].z, hasAudio);

    // JSON: width, intensity, color, threshold
    let streakLength = u.zoom_params.x * 0.8 + 0.05;
    let flareIntensity = u.zoom_params.y * 3.0;
    let dispersion = u.zoom_params.z * 2.0;
    let threshold = u.zoom_params.w;

    let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let lightSrc = textureSampleLevel(readTexture, u_sampler, clamp(lightPos, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
    let lightLuma = dot(lightSrc.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let highlightGate = smoothstep(threshold, threshold + 0.18, lightLuma);

    var flareColor = vec3<f32>(0.0);
    let striae = smoothstep(2.2, 4.0, STRIA_PERIOD * resolution.y);
    let streak = anamorphicStreak(uv, lightPos, streakLength, 2.0, dispersion, striae);
    flareColor += streak * flareIntensity * highlightGate;

    let blueLine = anamorphicStreak(uv, lightPos + vec2<f32>(0.0, 0.018), streakLength * 0.85, 1.4, dispersion * 0.4, 0.0);
    flareColor += blueLine * vec3<f32>(0.25, 0.55, 1.0) * flareIntensity * 0.55 * highlightGate;

    let ghostCount = i32(clamp(1.0 + highlightGate * 4.0, 1.0, 5.0));
    for (var i: i32 = 0; i < ghostCount; i++) {
        let fi = f32(i);
        let ghostOffset = vec2<f32>(
            sin(fi * 1.3 + time * 0.1) * 0.15 + fi * 0.08,
            cos(fi * 0.7) * 0.1 + fi * 0.05
        );
        let ghostSize = 0.08 - fi * 0.01;
        // ghosts are now whole oval discs (R2) instead of slivers, so they carry ~half HEAD's per-ghost gain
        let ghostIntensity = (0.4 - fi * 0.06) * 0.55 * flareIntensity * highlightGate;
        let ghost = ghostElement(uv, lightPos, ghostOffset, ghostSize, ghostIntensity, aspectVec);
        // ── Rescue R2: the outer aperture was centred WITHOUT the `+ ghostOffset` that
        // ghostElement uses, so the product of the two hexes was a clipped sliver /
        // parallelogram, not a ghost. Both apertures now share the ghost centre; the outer one
        // (1.5·size vs the disc's 0.8·size) only bounds the disc. Same aspect + 2:1 squeeze (Idea 1).
        let ghostCentre = vec2<f32>(0.5) + (vec2<f32>(0.5) - lightPos) * ghostOffset * 2.0 + ghostOffset;
        let toGhost = (uv - ghostCentre) * aspectVec * vec2<f32>(1.0 / ANAMORPHIC_SQUEEZE, 1.0);
        let hexPattern = hexagonAperture(toGhost / max(ghostSize * 3.0, 0.001), 0.5, 0.01);
        let ghostDist = length(toGhost);
        let ghostDispersion = spectralDispersion(ghostDist * 10.0, dispersion * 0.5);
        flareColor += ghost * hexPattern * ghostDispersion;
    }

    let glow = centralGlow(uvA, lightA, 0.15);
    flareColor += glow * flareIntensity * 0.8 * highlightGate;
    // ── Idea 2: power-law glare tail (soft inverse-square) ──────────────
    flareColor += glareTail(uvA, lightA, 0.06) * flareIntensity * 0.5 * highlightGate;
    let rays = volumetricRays(uvA, lightA, flareIntensity);
    flareColor += vec3<f32>(rays * 0.5, rays * 0.6, rays * 0.8) * highlightGate;
    let toLight = uvA - lightA;
    let angle = atan2(toLight.y, toLight.x);
    let dist = length(toLight);
    let starburst = pow(abs(sin(angle * 6.0)), 20.0) * exp(-dist * 3.0);
    flareColor += vec3<f32>(starburst * 0.3 * flareIntensity) * highlightGate;
    let haloDist = abs(dist - 0.25);
    let haloIntensity = exp(-haloDist * 100.0) * dispersion * 0.5;
    let rainbowPhase = angle * 3.0;
    let rainbow = vec3<f32>(
        (sin(rainbowPhase) + 1.0) * 0.5,
        (sin(rainbowPhase + TWO_PI / 3.0) + 1.0) * 0.5,
        (sin(rainbowPhase + 2.0 * TWO_PI / 3.0) + 1.0) * 0.5
    );
    flareColor += rainbow * haloIntensity * flareIntensity * 0.2 * highlightGate;
    // ── Idea 4: dirt lit by the light that reaches it: the veil around the source plus the
    // streak line sweeping across the element. Same intensity and Threshold gate as the rest.
    // Both falloffs are tight: dirt spread across the whole frame reads as rain on the glass.
    let dirtLight = exp(-dist * 6.0) + 0.8 * exp(-abs(uv.y - lightPos.y) * 18.0) * exp(-abs(uv.x - lightPos.x) * 1.6 / max(streakLength * 2.0, 0.1));
    flareColor += lensDirt(uvA) * dirtLight * flareIntensity * 0.36 * highlightGate * vec3<f32>(0.75, 0.88, 1.0);
    flareColor *= 1.0 + bass * 0.2 + treble * 0.1;

    // ── Idea 7: veiling-glare black lift ─────────────────────────────────
    // The flare's total power also scatters inside the barrel and lifts the whole frame's shadows
    // (the lens's veiling glare index): a flat, slightly blue floor that grows with Intensity and
    // only exists while the source is bright enough to flare (same Threshold gate). Being additive
    // and flat it is invisible on mid-tones and only shows as lifted, desaturated blacks.
    let baseLuma = dot(baseColor.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let veil = vec3<f32>(0.80, 0.88, 1.0) * flareIntensity * highlightGate * 0.03
             * (1.0 - smoothstep(0.02, 0.3, baseLuma));

    let mapped = aces(baseColor.rgb + flareColor + veil);
    let alpha = calculateFlareAlpha(flareColor, flareIntensity, u.zoom_params) * baseColor.a;
    let display = vec4<f32>(mapped, max(baseColor.a, alpha));

    // ── Idea 6: sensor image lag (THE READ) ──────────────────────────────
    // A cinema sensor (and a tube camera far more) keeps a decaying residual charge where a very
    // bright highlight just was, so a moving flare drags a short blue-white ghost of itself. The
    // flare energy F lives in A.a (-45 - 0.99 F, band (-46, -45]); C is read at the same pixel.
    // Only the deficit 0.6 F_prev - F shows: a flare that holds still leaves nothing, a still photo
    // is untouched, a zero C or another effect's C (outside the band) adds nothing. The residual is
    // drawn after ACES into writeTexture only (A keeps the lag-free colour), so it cannot feed itself.
    let pix = vec2<i32>(global_id.xy);
    let flareE = 1.0 - exp(-dot(flareColor, vec3<f32>(0.2126, 0.7152, 0.0722)));
    let prevA = textureLoad(dataTextureC, clamp(pix, vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1)), 0).a;
    let prevE = select(0.0, (-45.0 - prevA) / 0.99, prevA <= -45.0 && prevA > -46.0);
    let lag = max(prevE * 0.6 - flareE, 0.0);
    let shown = vec4<f32>(min(mapped + vec3<f32>(0.62, 0.78, 1.0) * lag * 0.9, vec3<f32>(1.0)), display.a);

    textureStore(writeTexture, pix, shown);
    textureStore(dataTextureA, pix, vec4<f32>(mapped, -45.0 - 0.99 * flareE));
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
