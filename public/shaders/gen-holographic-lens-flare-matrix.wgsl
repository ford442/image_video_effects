// ═══════════════════════════════════════════════════════════════════
//  Holographic Lens-Flare Matrix
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-12-14
//  Ideas: conjugate optical reflection ghosts; 6-blade hexagonal iris diffraction; Newton-ring interference fringes; achromatic doublet cemented-interface halo; micro-lenticular sensor-grid satellite dots; cover-glass scratch; dust specks
//  A packing: raw sim state (persistentDensity, persistentStreak, persistentDistance, stateAlpha)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI:  f32 = 3.14159265358979323846;
const TAU: f32 = 6.28318530717958647692;
const PHI: f32 = 1.61803398874989484820;

// ─── Blue noise 2D (fast, decorrelated) ───
fn blueNoise2(p: vec2<f32>) -> f32 {
    let n = fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
    let n2 = fract(sin(dot(p + vec2<f32>(PI, TAU), vec2<f32>(45.234, 91.123))) * 12345.6789);
    return fract(n + n2 * 0.5);
}

// ─── Fast approximate sin (for non-critical paths) ───
fn fastSin(x: f32) -> f32 {
    let y = x * (1.0 / PI);
    let z = y - floor(y * 0.5) * 2.0;
    let w = z - 1.0;
    let q = w * (z - 2.0);
    return q * w * 0.225 * (abs(w) - 2.5) + w;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let coords = vec2<i32>(gid.xy);
    let res = textureDimensions(writeTexture);
    if (coords.x >= i32(res.x) || coords.y >= i32(res.y)) { return; }

    let uv = vec2<f32>(coords) / vec2<f32>(res);
    let aspect = f32(res.x) / max(f32(res.y), 1.0);
    let p = (uv - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0);

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let mouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w > 0.5;
    let mouse_p = (mouse - 0.5) * vec2<f32>(aspect, 1.0);

    let intensityControl = clamp(u.zoom_params.x, 0.0, 1.0);
    let speedControl = clamp(u.zoom_params.y, 0.0, 1.0);
    let scaleControl = clamp(u.zoom_params.z, 0.0, 1.0);
    let mouseInfluence = clamp(u.zoom_params.w, 0.0, 1.0);
    // Default speed 0.5 is mix(0.25, 2.8, 0.5) = 1.525. The slider offsets phase; it does not scale the clock.
    let phaseTime = time * 1.525 + (speedControl - 0.5) * 1.6;

    var mouseOffset = vec2<f32>(0.0);
    let toMouse = p - mouse_p;
    let mouseDistance = length(toMouse);
    let hoverLens = exp(-mouseDistance * mouseDistance * 7.0) * mouseInfluence;
    mouseOffset -= toMouse / max(mouseDistance, 1e-4) * hoverLens * select(0.025, 0.11, mouseDown);

    // Click timestamps launch finite flare-burst fronts. ripple.w is padding.
    let rippleCount = min(u32(u.config.y), 50u);
    var clickBurst = 0.0;
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age < 0.0 || age > 2.6) { continue; }
        let rPos = (ripple.xy - 0.5) * vec2<f32>(aspect, 1.0);
        let toR = p - rPos;
        let d = length(toR);
        let radius = age * mix(0.18, 0.55, speedControl);
        let front = exp(-pow((d - radius) * 34.0, 2.0)) * exp(-age * 1.15);
        clickBurst += front;
        mouseOffset += toR / max(d, 1e-4) * front * 0.055 * mouseInfluence;
    }

    let gridSize = mix(5.0, 16.0, scaleControl) + bass * 1.5;
    let flareSpread = mix(0.08, 0.42, scaleControl);

    let gUv = (p + mouseOffset * 0.1) * gridSize;
    let idc = floor(gUv);
    let fUv = fract(gUv) - vec2<f32>(0.5);

    // Blue noise offset for flare position (decorrelates grid aliasing)
    let bn = blueNoise2(idc + phaseTime * 0.03);
    let offset = (vec2<f32>(bn, fract(bn * PHI)) - vec2<f32>(0.5)) * flareSpread * 2.0;
    let flarePos = fUv - offset;
    let dist = length(flarePos);

    // Fast approximate streak: x^2 instead of exp for performance
    let streak = exp(-flarePos.y * flarePos.y * 80.0) * exp(-abs(flarePos.x) * 4.0);

    let size = mix(0.045, 0.14, scaleControl) + bass * 0.09 + hoverLens * 0.025;
    let spinSpeed = phaseTime + bass * 1.4;
    let angle = atan2(flarePos.y, flarePos.x) + spinSpeed;

    // Core: fast approximation using smoothstep instead of exp for small distances
    let core = exp(-dist * dist / max(size * size, 1e-6));
    let starMod = 0.5 + 0.5 * fastSin(angle * 4.0 + time * 5.0);

    // ─── Native Idea 1: Conjugate optical reflection ghosts ───
    // Flare conjugate ghost forms on the opposite side of cell center along the optical axis
    let ghostPos1 = -flarePos * 0.62;
    let ghostDist1 = length(ghostPos1);
    let ghost1 = exp(-ghostDist1 * ghostDist1 / max(size * size * 2.2, 1e-6)) * 0.38;
    let ghostPos2 = -flarePos * 1.35;
    let ghostDist2 = length(ghostPos2);
    let ghost2 = exp(-ghostDist2 * ghostDist2 / max(size * size * 4.0, 1e-6)) * 0.22;
    let ghostTotal = ghost1 + ghost2;

    // ─── Native Idea 2: 6-blade hexagonal aperture iris diffraction ───
    // Hexagonal iris diffraction rays intersecting the anamorphic streak
    let hexRay1 = exp(-abs(flarePos.y) * 42.0);
    let hexRay2 = exp(-abs(flarePos.y * 0.5 + flarePos.x * 0.866025) * 42.0);
    let hexRay3 = exp(-abs(flarePos.y * 0.5 - flarePos.x * 0.866025) * 42.0);
    let irisDiffraction = (hexRay1 + hexRay2 + hexRay3) * 0.3333 * (0.35 + treble * 0.45);

    // ─── Native Idea 3: Newton-ring thin-film interference fringes ───
    let ringPhase = dist / max(size * 1.4, 0.01) * 36.0 - phaseTime * 2.5;
    let ringIntensity = (cos(ringPhase) * 0.5 + 0.5) * exp(-dist * 10.0) * (0.35 + bass * 0.3);
    let newtonColor = vec3<f32>(
        0.5 + 0.5 * cos(ringPhase),
        0.5 + 0.5 * cos(ringPhase + 2.094),
        0.5 + 0.5 * cos(ringPhase + 4.189)
    ) * ringIntensity;

    // ─── Idea 4: Achromatic doublet cemented-interface halo ───
    // Annular Petzval caustic ring with red-inward / blue-outward chromatic edge splitting
    let haloRadius = size * 2.25;
    let haloR = exp(-pow((dist - haloRadius * 0.94) * 34.0, 2.0));
    let haloG = exp(-pow((dist - haloRadius) * 34.0, 2.0));
    let haloB = exp(-pow((dist - haloRadius * 1.06) * 34.0, 2.0));
    let doubletHalo = vec3<f32>(haloR * 1.15, haloG * 0.95, haloB * 1.25) * (0.24 + mids * 0.25);

    // ─── Idea 5: Micro-lenticular sensor-grid satellite dots ───
    // Periodic CMOS grating diffraction orders flanking the horizontal & vertical sensor axes
    let axisMaskX = exp(-flarePos.y * flarePos.y * 950.0) * exp(-abs(flarePos.x) * 8.5) * smoothstep(size * 0.7, size * 1.5, abs(flarePos.x));
    let axisMaskY = exp(-flarePos.x * flarePos.x * 950.0) * exp(-abs(flarePos.y) * 8.5) * smoothstep(size * 0.7, size * 1.5, abs(flarePos.y));
    let gratingComb = pow(0.5 + 0.5 * cos(max(abs(flarePos.x), abs(flarePos.y)) * 56.0 - phaseTime * 1.2), 10.0);
    let sensorSatellites = (axisMaskX + axisMaskY * 0.65) * gratingComb * (0.42 + treble * 0.55);

    // Cover-glass scratch — one spike per cell, at a stable angle, not another iris blade.
    let scratchAng = (blueNoise2(idc + vec2<f32>(4.0, 1.0)) - 0.5) * 1.2;
    let scratchDir = vec2<f32>(cos(scratchAng), sin(scratchAng));
    let scratchAcross = abs(flarePos.x * -scratchDir.y + flarePos.y * scratchDir.x);
    let scratchAlong = abs(dot(flarePos, scratchDir));
    let scratch = exp(-scratchAcross * 14.0) * exp(-scratchAlong * 1.8) * 0.28;

    // Dust specks — two motes that notch the core. Positions are hashed to the cell, not the clock.
    let dustA = vec2<f32>(blueNoise2(idc + vec2<f32>(2.0, 8.0)), blueNoise2(idc + vec2<f32>(5.0, 3.0))) - 0.5;
    let dustB = vec2<f32>(blueNoise2(idc + vec2<f32>(9.0, 1.0)), blueNoise2(idc + vec2<f32>(1.0, 6.0))) - 0.5;
    let dust = smoothstep(0.09, 0.03, length(flarePos - dustA * 0.55))
             + smoothstep(0.08, 0.025, length(flarePos - dustB * 0.7));
    let satPhase = max(abs(flarePos.x), abs(flarePos.y)) * 28.0;
    let satColor = (0.5 + 0.5 * cos(vec3<f32>(satPhase, satPhase + 2.094, satPhase + 4.189))) * sensorSatellites;

    let dustCut = 1.0 - clamp(dust, 0.0, 1.0) * 0.7;
    var density = (core * starMod + streak * (0.3 + mids * 0.18) + irisDiffraction + ghostTotal + haloG * 0.22 + sensorSatellites * 0.35 + clickBurst * 0.75 + scratch) * dustCut;

    // Chromatic dispersion per flare: RGB stars at different angular offsets
    let chromaOff = 0.04 + treble * 0.22;
    let angleR = angle + chromaOff;
    let angleB = angle - chromaOff;
    let starR = 0.5 + 0.5 * fastSin(angleR * 4.0 + time * 5.0);
    let starB = 0.5 + 0.5 * fastSin(angleB * 4.0 + time * 5.0);
    let densityR = (core * starR + streak * 0.4 + ghost1 * 1.2 + haloR * 0.28) * dustCut;
    let densityG = density;
    let densityB = (core * starB + streak * 0.4 + ghost2 * 1.2 + haloB * 0.28) * dustCut;

    // Per-cell flare hue. plasmaBuffer[1..] is never uploaded, so the core cannot read an FFT bin.
    // Silence keeps the hue; bass, mids, and treble only tint it.
    let cellHue = fract(bn * 3.7 + idc.x * 0.17 + idc.y * 0.13) * 6.28318;
    let flareHue = 0.55 + 0.45 * cos(vec3<f32>(cellHue, cellHue + 2.094, cellHue + 4.189));
    let pColor = flareHue * (0.72 + vec3<f32>(bass, mids, treble) * 0.35);
    let brightness = mix(0.55, 2.4, intensityControl) * (1.0 + bass * 0.45);
    var col = vec3<f32>(pColor.r * densityR, pColor.g * densityG, pColor.b * densityB) * brightness;
    col += (newtonColor * 0.8 + doubletHalo + satColor * 0.9) * brightness;
    col += vec3<f32>(0.85, 0.92, 1.0) * scratch * brightness * 0.45;

    let motion = textureLoad(readTexture, coords, 0).rgb;
    col = motion * (1.0 - density * 0.6) + col;

    // A/C owns raw flare state: density, streak, nearest distance, alpha.
    // Keep it un-tone-mapped and use exact history loads.
    let prev = textureLoad(dataTextureC, coords, 0);
    let persistentDensity = max(density, prev.r * mix(0.86, 0.95, speedControl));
    let persistentStreak = max(streak + clickBurst * 0.35 + irisDiffraction * 0.25, prev.g * 0.91);
    let persistentDistance = mix(dist, prev.b, 0.18);
    density = persistentDensity;

    // Depth-aware compositing: flares behind depth are dimmer
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthDim = 0.6 + depth * 0.4;
    col = col * depthDim;
    col += pColor * persistentDensity * (0.18 + mids * 0.12);

    let lumaOut = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let bloom = max(0.0, lumaOut - 0.7) * 3.0;
    let alpha = clamp(0.08 + density * 0.62 + persistentStreak * 0.22 + bloom * 0.25, 0.02, 0.98);
    let stateAlpha = max(alpha, prev.a * 0.92);
    let display = acesToneMap(col * mix(0.85, 1.35, intensityControl));

    textureStore(writeTexture, coords, vec4<f32>(display, stateAlpha));
    textureStore(writeDepthTexture, coords, vec4<f32>(clamp(depth * (0.7 + persistentDensity * 0.3), 0.0, 1.0), 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, vec4<f32>(persistentDensity, persistentStreak, persistentDistance, stateAlpha));
}
