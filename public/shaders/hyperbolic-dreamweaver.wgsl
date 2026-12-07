// ═══════════════════════════════════════════════════════════════════
//  Hyperbolic Dreamweaver
//  Category: geometric (distortion)
//  Features: hyperbolic-geometry, depth-aware, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-10, 2026-11-30, 2026-12-07
//  Ideas: angular tiling from tile_count; curved-space chroma + geodesic glow
//         (2026-11-10) woven warp/weft — radial geodesic spokes cross the
//         hyperbolic rings with alternating over/under shading; tile-seam
//         threads — a fine bright thread runs along each mirror seam.
//         (2026-11-30) pointer Möbius drag — z -> (z - a)/(1 - conj(a) z) re-centres
//         the disk on the pointer (a = 0 at the canvas centre, so the default is
//         HEAD); geodesic ripple fronts — clicks spread at constant hyperbolic speed,
//         slow and thin toward the rim and never reach it, buckling the weft.
//         (2026-12-07) luminous thread persistence (C read: a thread that slides away leaves a
//         pale violet afterglow that fades in real time); circle at infinity — the disk's ideal
//         boundary glows as a thin limb just inside the cut.
//  A packing: A = thread-persistence STATE (held thread glow W, frame clock = time mod 8 s, 0, tag -90.5);
//             writeTexture = ACES display RGBA (unchanged packing: advanced alpha, depth as HEAD)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ ADVANCED ALPHA FUNCTIONS ═══

fn effectIntensityAlpha(
    originalUV: vec2<f32>,
    displacedUV: vec2<f32>,
    baseAlpha: f32,
    intensity: f32
) -> f32 {
    let displacement = length(displacedUV - originalUV);
    let displacementAlpha = smoothstep(0.0, 0.2, displacement);
    
    let edgeX = min(originalUV.x, 1.0 - originalUV.x);
    let edgeY = min(originalUV.y, 1.0 - originalUV.y);
    let edgeDist = min(edgeX, edgeY);
    let edgeFade = smoothstep(0.0, 0.06, edgeDist);
    
    return baseAlpha * mix(0.4, 1.0, displacementAlpha * intensity) * edgeFade;
}

fn depthLayeredAlpha(uv: vec2<f32>, depthWeight: f32) -> f32 {
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthAlpha = mix(0.4, 1.0, depth);
    return mix(1.0, depthAlpha, depthWeight);
}

fn calculateAdvancedAlpha(
    originalUV: vec2<f32>,
    displacedUV: vec2<f32>,
    baseAlpha: f32,
    params: vec4<f32>
) -> f32 {
    let effectAlpha = effectIntensityAlpha(originalUV, displacedUV, baseAlpha, params.x);
    let depthAlpha = depthLayeredAlpha(displacedUV, params.z);
    return clamp(effectAlpha * depthAlpha, 0.0, 1.0);
}

// OPTIMIZATION: Cached hyperbolic distance calculation
fn hyperbolicDist(z: vec2<f32>) -> f32 {
    let r2 = dot(z, z);
    // Clamp to avoid log of negative or zero
    let safeR2 = min(r2, 0.99);
    return 0.5 * log((1.0 + safeR2) / (1.0 - safeR2));
}

// OPTIMIZATION: Branchless hyperbolic translation
fn hyperbolicTranslate(z: vec2<f32>, t: vec2<f32>) -> vec2<f32> {
    let tLen2 = dot(t, t);
    let zDotZ = dot(z, z);
    let zt = dot(z, t);
    
    // Branchless computation
    let num = z * (1.0 + tLen2) - t * (1.0 - zDotZ + 2.0 * zt);
    let den = 1.0 + tLen2 - 2.0 * zt;
    
    // Avoid division by zero
    let safeDen = max(den, 0.0001);
    return num / safeDen;
}

// OPTIMIZATION: LOD-aware rotation (simpler at distance)
fn rotatePoint(p: vec2<f32>, angle: f32, lodFactor: f32) -> vec2<f32> {
    // At high LOD, skip rotation
    if (lodFactor > 0.9) {
        return p;
    }
    
    let c = cos(angle);
    let s = sin(angle);
    return vec2<f32>(
        p.x * c - p.y * s,
        p.x * s + p.y * c
    );
}

// Disk automorphism z -> (z - a) / (1 - conj(a) z), complex numbers as vec2.
// Maps a to the origin and the unit circle to itself. The denominator vanishes only
// at z = 1/conj(a), outside the disk (screen corners), so it is guarded there.
fn mobiusToOrigin(z: vec2<f32>, a: vec2<f32>) -> vec2<f32> {
    let n = z - a;
    let d = vec2<f32>(1.0 - (a.x * z.x + a.y * z.y), -(a.x * z.y - a.y * z.x));
    let d2 = max(dot(d, d), 1e-4);
    return vec2<f32>(n.x * d.x + n.y * d.y, n.y * d.x - n.x * d.y) / d2;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;
    let hasAudio = arrayLength(&plasmaBuffer) > 0u;
    let bass = select(0.0, plasmaBuffer[0].x, hasAudio);
    let audioReactivity = 1.0 + bass * 0.4;

    let tileCount = mix(3.0, 9.0, u.zoom_params.x);
    let curvature = u.zoom_params.y * 2.0 + 0.5;
    let aberration = u.zoom_params.z;
    let glowIntensity = u.zoom_params.w;

    let centered = (uv - 0.5) * 2.0;
    let r = length(centered);
    let lodFactor = smoothstep(0.5, 0.95, r);
    let edgeThreshold = step(r, 0.99);
    // Idea 5 (2026-11-30): pointer Möbius drag. The pointer picks the disk point a and
    // every pixel is first carried by the automorphism that sends a to the centre, so
    // tiles, geodesic rings and weave spokes re-centre on the pointer and crowd toward
    // the rim. |a| is held below 0.85 so the far side keeps visible tiles.
    // Off-canvas the app parks the pointer at (-1, -1): treat that as "no drag" (a = 0, HEAD).
    let onCanvas = all(u.zoom_config.yz >= vec2<f32>(0.0)) && all(u.zoom_config.yz <= vec2<f32>(1.0));
    let mouseDisk = select(vec2<f32>(0.0), (u.zoom_config.yz - 0.5) * 2.0, onCanvas);
    let mouseLen = length(mouseDisk);
    let pointerA = mouseDisk * min(1.0, 0.85 / max(mouseLen, 1e-4));
    let dragged = mobiusToOrigin(centered, pointerA);
    let hyperDist = hyperbolicDist(dragged * curvature);
    let t = vec2<f32>(
        cos(time * 0.2 * audioReactivity) * 0.15,
        sin(time * 0.3 * audioReactivity) * 0.15
    );
    let translated = hyperbolicTranslate(dragged, t);
    let rotAngle = time * 0.1 * audioReactivity;
    let rotated = rotatePoint(translated, rotAngle, lodFactor);

    let ang = atan2(rotated.y, rotated.x);
    let wrapped = fract(ang / 6.28318 * tileCount) / tileCount * 6.28318;
    let tiled = vec2<f32>(cos(wrapped), sin(wrapped)) * length(rotated);
    let warpedUV = clamp(tiled * 0.5 + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));

    let radial = select(vec2<f32>(0.0), centered / max(r, 0.001), r > 0.001);
    let split = radial * aberration * 0.04 * (1.0 + hyperDist);
    let sampleR = textureSampleLevel(readTexture, u_sampler, clamp(warpedUV + split, vec2<f32>(0.0), vec2<f32>(1.0)), lodFactor * 3.0);
    let sampleG = textureSampleLevel(readTexture, u_sampler, warpedUV, lodFactor * 3.0);
    let sampleB = textureSampleLevel(readTexture, u_sampler, clamp(warpedUV - split, vec2<f32>(0.0), vec2<f32>(1.0)), lodFactor * 3.0);
    let chroma = vec3<f32>(sampleR.r, sampleG.g, sampleB.b);

    let geoRing = abs(sin(hyperDist * 8.0 - time * 1.4));
    var glow = vec3<f32>(0.35, 0.65, 1.0) * geoRing * glowIntensity * 0.22 * (1.0 - lodFactor);

    // Woven warp/weft: spokes (warp) x hyperbolic rings (weft), over/under checker.
    let spokeCoord = ang / 6.28318 * tileCount * 2.0;
    // Idea 6 (2026-11-30): geodesic ripple fronts. A click at p sends a front out at
    // constant hyperbolic speed: the band sits where the hyperbolic distance
    // 2·atanh|(z - p)/(1 - conj(p) z)| equals age·speed, an off-centre Euclidean circle
    // that slows and thins toward the rim and never reaches it. It buckles the weft.
    var front = 0.0;
    var buckle = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let e = u.ripples[i];
        let age = time - e.z;
        let p = (e.xy - 0.5) * 2.0;
        if (age >= 0.0 && age < 3.0 && dot(p, p) < 0.96 && r < 0.99) {
            let q = min(length(mobiusToOrigin(centered, p)), 0.999);
            let dh = log((1.0 + q) / (1.0 - q));
            let off = dh - age * 1.8;
            let band = exp(-off * off * 18.0) * exp(-age * 1.1);
            front = front + band;
            buckle = buckle + band * sin(off * 9.0);
        }
    }
    front = min(front, 1.5);
    let ringCoord = hyperDist * 4.0 - time * 0.7 + buckle * 0.6;
    let warpLine = 1.0 - smoothstep(0.0, 0.12, abs(fract(spokeCoord) - 0.5));
    let weftLine = 1.0 - smoothstep(0.0, 0.12, abs(fract(ringCoord) - 0.5));
    let overUnder = select(0.6, 1.0, (i32(floor(spokeCoord)) + i32(floor(ringCoord))) % 2 == 0);
    let weave = max(warpLine * overUnder, weftLine * (1.6 - overUnder));
    glow += vec3<f32>(0.9, 0.75, 1.0) * weave * glowIntensity * 0.12 * (1.0 - lodFactor);

    // Tile-seam threads along each angular mirror edge.
    let seamPhase = fract(ang / 6.28318 * tileCount);
    let seam = 1.0 - smoothstep(0.0, 0.015 + lodFactor * 0.02, min(seamPhase, 1.0 - seamPhase));
    glow += vec3<f32>(1.0, 0.9, 0.7) * seam * (0.15 + glowIntensity * 0.25) * (0.5 + 0.5 * sin(hyperDist * 20.0 - time * 3.0));

    glow += vec3<f32>(0.75, 0.85, 1.0) * front * (0.25 + glowIntensity * 0.45) * (1.0 - lodFactor * 0.5);

    // ── Idea 8 (2026-12-07): circle at infinity. The Poincaré disk's ideal boundary (r = 1) is where every
    // geodesic ends; draw it as a thin soft limb just inside the cut (r ≈ 0.95–0.99), brighter with Glow.
    let limb = smoothstep(0.93, 0.985, r) * (1.0 - smoothstep(0.985, 0.99, r));
    glow += vec3<f32>(0.8, 0.7, 1.0) * limb * (0.12 + glowIntensity * 0.35);

    let peak = max(max(chroma.r, chroma.g), max(chroma.b, 0.001));
    let enhanced = chroma * (1.0 + hyperDist * 0.2 * (1.0 - lodFactor));
    let mapped = aces(enhanced * select(1.0, 1.0 / peak, peak > 1.0) + glow);
    let alpha = calculateAdvancedAlpha(uv, warpedUV, sampleG.a, u.zoom_params);
    let display = mix(vec4<f32>(aces(sampleG.rgb), sampleG.a), vec4<f32>(mapped, alpha), edgeThreshold);

    // ── Idea 7 (2026-12-07): luminous thread persistence (THE READ). The warp/weft and seam threads are
    // glowing filaments that slide (rings drift outward, the disk turns and translates). Last frame's held
    // thread glow W lives in A (band (-91,-90]; a frame clock in A.g makes the fade REAL-time). W = max(now,
    // W_prev·exp(-dt/0.2 s)); only the deficit W − now glows, as a pale violet afterglow added in display
    // space after ACES, to writeTexture only. Zero / foreign C or a stale clock read W_prev = 0: frame 1 = HEAD.
    let threadNow = clamp((weave * 0.6 + seam * 0.8) * (1.0 - lodFactor) * edgeThreshold, 0.0, 1.0);
    // The fetch is skipped where no thread can be (lodFactor = 1: the rim band and outside the disk).
    var prevT = vec4<f32>(0.0);
    if (lodFactor < 1.0 && r < 0.99) { prevT = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0); }
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtT = fract((time - prevT.g) / 8.0) * 8.0;
    let threadOk = prevT.a <= -90.0 && prevT.a > -91.0 && dtT <= 0.5;
    let wPrev = select(0.0, clamp(prevT.r, 0.0, 1.0), threadOk);
    let wHeld = max(threadNow, wPrev * exp(-dtT / 0.2));
    let afterglow = smoothstep(0.05, 0.6, wHeld - threadNow) * (0.25 + glowIntensity * 0.5);
    let shown = vec4<f32>(min(display.rgb + vec3<f32>(0.55, 0.45, 0.85) * afterglow * 0.5, vec3<f32>(1.0)), display.a);

    textureStore(writeTexture, vec2<i32>(global_id.xy), shown);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(wHeld, clockNow, 0.0, -90.5));
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthMod = 1.0 + hyperDist * 0.1 * (1.0 - lodFactor);
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(clamp(depth * depthMod, 0.0, 1.0), 0.0, 0.0, 0.0));
}
