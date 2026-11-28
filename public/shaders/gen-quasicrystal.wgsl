// ═══════════════════════════════════════════════════════════════════
//  Quasicrystal
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-27, 2026-11-01
//  Ideas: phason strain field (pointer-pushed tile flips); Ammann bars (Fibonacci line grids); lattice-node pinpoints at the constructive-interference maxima; phason-strain energy glow
//  A packing: rgb = display trail, a = bass envelope (B = pre-trail colour + bloom)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
// Calibrated on SwiftShader (128 px, default sliders): qc percentiles 2/50/90/98/99.9 = -0.32/0/0.21/0.33/0.49
// (the three-layer sum never nears 1), strain Jacobian 2/50/90/98 = 0.6/1.7/2.7/3.1.
const NODE_LO: f32 = 0.30;    // top ~2 % of qc: the constructive-interference peaks
const NODE_HI: f32 = 0.45;
const STRAIN_LO: f32 = 2.4;   // top ~15 % of the strain variation
const STRAIN_HI: f32 = 3.1;

// ── Core helpers ──────────────────────────────────────────────────
fn luma(rgb: vec3<f32>) -> f32 { return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722)); }
fn rot2(a: f32) -> mat2x2<f32> { let c = cos(a); let s = sin(a); return mat2x2<f32>(c, -s, s, c); }
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn neonGlow(color: vec3<f32>, intensity: f32) -> vec3<f32> {
    let safeColor = max(color, vec3<f32>(0.0));
    let lum = luma(safeColor);
    let glowMask = smoothstep(0.22, 1.0, lum);
    let chroma = normalize(safeColor + vec3<f32>(0.001)) * max(lum, 0.18);
    return safeColor + (safeColor * safeColor + chroma) * glowMask * max(intensity, 0.0);
}
fn genChromaticShift(color: vec3<f32>, uv: vec2<f32>, strength: f32) -> vec3<f32> {
    let angle = atan2(uv.y - 0.5, uv.x - 0.5);
    let shift = vec2<f32>(cos(angle), sin(angle)) * strength;
    return vec3<f32>(color.r * (1.0 + shift.x * 0.8), color.g, color.b * (1.0 - shift.y * 0.5));
}

// ── Hash / Noise ──
fn h2(p: vec2<f32>) -> f32 {
    var q = fract(p * vec2<f32>(127.1, 311.7));
    q += dot(q, q + 19.19);
    return fract(q.x * q.y);
}
fn vnoise2(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i+vec2<f32>(1,0)), u.x),
               mix(h2(i+vec2<f32>(0,1)), h2(i+vec2<f32>(1,1)), u.x), u.y);
}
fn fbm_dw(p: vec2<f32>, t: f32) -> f32 {
    var v = 0.0; var a = 0.5; var pp = p;
    for (var i = 0; i < 5; i++) {
        v += a * vnoise2(pp);
        let warp = v * 0.3;
        pp = pp * 2.1 + vec2<f32>(1.7 + warp, 9.2 - warp) + vec2<f32>(t * 0.01, -t * 0.007);
        a *= 0.5;
    }
    return v;
}
// ── Voronoi / Worley Noise ──
fn voronoi(p: vec2<f32>) -> vec2<f32> {
    let i = floor(p); let f = fract(p);
    var minDist = 999.0; var secondDist = 999.0;
    for (var y: i32 = -1; y <= 1; y++) {
        for (var x: i32 = -1; x <= 1; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            let point = neighbor + vec2<f32>(h2(i + neighbor), h2(i + neighbor + 7.31));
            let d = dot(neighbor + point - f, neighbor + point - f);
            if (d < minDist) { secondDist = minDist; minDist = d; }
            else if (d < secondDist) { secondDist = d; }
        }
    }
    return vec2<f32>(sqrt(minDist), sqrt(secondDist));
}
// ── Fresnel-Schlick for gem surfaces ──
fn fresnelSchlick(cosTheta: f32, f0: vec3<f32>) -> vec3<f32> {
    return f0 + (vec3<f32>(1.0) - f0) * pow(1.0 - cosTheta, 5.0);
}
// ── Audio envelope smoothing (attack/decay) ──
fn bass_env(prev: f32, bass: f32) -> f32 {
    let k = select(0.15, 0.8, bass > prev);
    return mix(prev, bass, k);
}
// ── Enhanced Quasicrystal with n-fold symmetry ──
// Phason: each plane wave i gets an extra phase from the perpendicular-space
// displacement `ph`, projected on the perp star direction (angle doubled).
// Smooth `ph` = strain; where it varies, tiles locally flip.
fn quasicrystal(uv: vec2<f32>, n: i32, t: f32, angle: f32, warp: f32, ph: vec2<f32>) -> f32 {
    var value = 0.0;
    let invN = 1.0 / f32(n);
    for (var i: i32 = 0; i < n; i = i + 1) {
        let theta = angle + TAU * f32(i) * invN;
        let freq = 10.0 + warp * sin(t * 0.1 + f32(i) * 0.5);
        let phason = dot(ph, vec2<f32>(cos(theta * 2.0), sin(theta * 2.0)));
        value += cos(dot(uv, vec2<f32>(cos(theta), sin(theta))) * freq + t * (1.0 + f32(i) * 0.1) + phason);
    }
    return value * invN;
}
fn quasicrystal2(uv: vec2<f32>, n: i32, t: f32, angle: f32, ph: vec2<f32>) -> f32 {
    let q1 = quasicrystal(uv, n, t, angle, 1.0, ph);
    let q2 = quasicrystal(uv * 1.618, n, t * 0.7, angle + PI * 0.1, 0.5, ph * 1.618);
    let q3 = quasicrystal(uv * 0.618, n, t * 1.3, angle - PI * 0.05, 0.3, ph * 0.618);
    return q1 * 0.6 + q2 * 0.3 + q3 * 0.1;
}
// Ammann bars: along each of the n directions, lines at the Fibonacci-chain
// positions x_k = k + floor(k/φ + α)/φ (long/short spacings in golden order).
// α is the same perp-space offset as the phason, so bars jump when tiles flip.
fn ammannBars(p: vec2<f32>, n: i32, angle: f32, ph: vec2<f32>) -> f32 {
    let invPhi = 0.61803398875;
    var bars = 0.0;
    let invN = 1.0 / f32(n);
    for (var i: i32 = 0; i < n; i = i + 1) {
        let theta = angle + TAU * f32(i) * invN;
        let s = dot(p, vec2<f32>(cos(theta), sin(theta))) * 0.8;
        let alpha = fract(dot(ph, vec2<f32>(cos(theta * 2.0), sin(theta * 2.0))) * 0.16 + f32(i) * invPhi);
        let k0 = floor(s / 1.381966);
        var best = 9.0;
        for (var j: i32 = -1; j <= 2; j = j + 1) {
            let k = k0 + f32(j);
            let xk = k + floor(k * invPhi + alpha) * invPhi;
            best = min(best, abs(s - xk));
        }
        bars = max(bars, smoothstep(0.03, 0.0, best));
    }
    return bars;
}
// Branchless tri-color metallic cycle with audio reactivity
fn metallicColor(pattern: f32, t: f32, bass: f32) -> vec3<f32> {
    let gold = vec3<f32>(1.0, 0.84, 0.0);
    let silver = vec3<f32>(0.75, 0.75, 0.75);
    let bronze = vec3<f32>(0.8, 0.5, 0.2);
    let m = fract(pattern + t * 0.05 + bass * 0.3) * 3.0;
    let s1 = step(1.0, m); let s2 = step(2.0, m);
    let c0 = mix(gold, silver, m);
    let c1 = mix(silver, bronze, m - 1.0);
    let c2 = mix(bronze, gold, m - 2.0);
    return mix(mix(c0, c1, s1), c2, s2);
}
// Gem-like Fresnel surface color
fn gemColor(normal: vec3<f32>, viewDir: vec3<f32>, baseColor: vec3<f32>, t: f32) -> vec3<f32> {
    let cosTheta = max(dot(normal, viewDir), 0.0);
    let f0 = vec3<f32>(0.17, 0.35, 0.45);
    let fresnel = fresnelSchlick(cosTheta, f0);
    let dispersion = vec3<f32>(1.0 + 0.1 * sin(t * 0.3), 1.0 + 0.05 * sin(t * 0.3 + 1.0), 1.0 + 0.15 * sin(t * 0.3 + 2.0));
    return baseColor * (1.0 - fresnel) + fresnel * dispersion;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let res = vec2<f32>(u.config.zw);
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

    let uv01 = vec2<f32>(pixel) / res;
    let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);
    let time = u.config.x;
    let depthIn = textureLoad(readDepthTexture, pixel, 0).r;
    let prev = textureLoad(dataTextureC, pixel, 0);

    // Audio decomposition + envelope smoothing
    let rawBass = plasmaBuffer[0].x; let mids = plasmaBuffer[0].y; let treble = plasmaBuffer[0].z;
    let bass = bass_env(prev.a, rawBass);
    let beatPulse = 1.0 + bass * 0.5;

    // Mouse Y-flip: screen-top = +Y/up
    let mouseY = u.zoom_config.z;
    let mousePos = vec2<f32>(u.zoom_config.y, mouseY);

    let symmetry = i32(mix(5.0, 13.0, u.zoom_params.x));
    let density = mix(3.0, 15.0, u.zoom_params.y);
    let colorCycle = u.zoom_params.z;
    let projAngle = mix(0.0, TAU, u.zoom_params.w);

    // Anti-moiré: scale pattern coordinate at extreme densities
    let densityScale = mix(1.0, 0.65, smoothstep(8.0, 14.0, density));
    let shimmerFreq = mix(10.0, 6.0, smoothstep(8.0, 14.0, density));

    var p = uv * density * densityScale;
    let mouseWarp = (mousePos - 0.5) * 2.0;
    // Bass pulse scales the field; mids drive rotation speed
    p = rot2(time * 0.05 * (1.0 + mids * 0.5) + projAngle + bass * 0.15) * p;
    p += mouseWarp * 0.1 * sin(time * 0.3);

    // Domain-warped background
    let bgWarp = fbm_dw(p * 2.0 + time * 0.02, time);
    p += bgWarp * 0.05;

    // Idea 1: phason strain field — slow noise strain plus a pointer-pushed
    // bump (stronger while held, bass-kicked) in perpendicular space.
    let aspectVec = res / min(res.x, res.y);
    let mUV = (mousePos - 0.5) * aspectVec;
    let toM = uv - mUV;
    let mFall = exp(-dot(toM, toM) / 0.03);
    let held = select(0.35, 1.0, u.zoom_config.w > 0.5);
    let phason = (vec2<f32>(vnoise2(uv * 2.2 + time * 0.05), vnoise2(uv * 2.2 + vec2<f32>(5.2, 1.3) - time * 0.04)) - 0.5) * 2.5
               + toM / max(length(toM), 0.001) * mFall * 3.0 * held * (1.0 + bass * 0.6);

    // 2026-11 Idea 2 (needs the strain noise's own Jacobian): finite differences of the slow strain noise,
    // sampled at +dx / +dy (eps 0.01). Its magnitude is how fast the strain varies, i.e. how fast tiles flip.
    let strainA = vec2<f32>(vnoise2(uv * 2.2 + time * 0.05), vnoise2(uv * 2.2 + vec2<f32>(5.2, 1.3) - time * 0.04));
    let strainX = vec2<f32>(vnoise2((uv + vec2<f32>(0.01, 0.0)) * 2.2 + time * 0.05), vnoise2((uv + vec2<f32>(0.01, 0.0)) * 2.2 + vec2<f32>(5.2, 1.3) - time * 0.04));
    let strainY = vec2<f32>(vnoise2((uv + vec2<f32>(0.0, 0.01)) * 2.2 + time * 0.05), vnoise2((uv + vec2<f32>(0.0, 0.01)) * 2.2 + vec2<f32>(5.2, 1.3) - time * 0.04));
    let strainJac = length(vec4<f32>(strainX - strainA, strainY - strainA)) / 0.01;
    let strainGlow = smoothstep(STRAIN_LO, STRAIN_HI, strainJac);

    // Primary + secondary quasicrystal layers
    let qc = quasicrystal2(p * beatPulse, symmetry, time * 0.2, projAngle, phason);
    let pattern = smoothstep(-0.2, 0.2, qc);
    let qc2 = quasicrystal2(p * 1.5 + 0.5, symmetry, time * 0.15, projAngle + 0.1, phason * 0.5);
    let pattern2 = smoothstep(-0.1, 0.1, qc2);

    // Metallic base with audio reactivity and gem-like Fresnel
    let metallicBase = metallicColor(qc + qc2, time * colorCycle, bass);
    let viewDir = normalize(vec3<f32>(uv, 1.0));
    let crystalNormal = normalize(vec3<f32>(qc, qc2, 1.0));
    var col = gemColor(crystalNormal, viewDir, metallicBase, time) * (1.0 + bass * 0.3 + treble * 0.1);

    // Gem accents with Voronoi texture
    let gemVoro = voronoi(p * 8.0 + time * 0.05);
    let gemLocations = fract(qc * 5.0 + qc2 * 3.0 + gemVoro.x);
    let gemMask = smoothstep(0.48, 0.5, gemLocations) * smoothstep(0.52, 0.5, gemLocations);
    let gemIdx = i32(fract(qc * 10.0 + gemVoro.x) * 5.0);
    let gemPal = array<vec3<f32>, 5>(
        vec3<f32>(0.9, 0.1, 0.2), vec3<f32>(0.1, 0.6, 0.9),
        vec3<f32>(0.1, 0.8, 0.3), vec3<f32>(0.9, 0.5, 0.1), vec3<f32>(0.7, 0.2, 0.8));
    let gemFresnel = fresnelSchlick(max(dot(crystalNormal, viewDir), 0.0), vec3<f32>(0.1, 0.2, 0.3));
    col = mix(col, gemPal[gemIdx] * (1.0 + gemFresnel), gemMask * 0.6);

    // Edge highlights with Voronoi crackle
    let edgeMask = smoothstep(0.05, 0.0, abs(qc));
    let crackle = smoothstep(0.02, 0.0, gemVoro.y - gemVoro.x);
    col += vec3<f32>(1.0, 0.95, 0.8) * edgeMask * 0.4 * (1.0 + crackle);

    // Subtle shimmer with domain-warped FBM
    let shimmer = sin(p.x * shimmerFreq * 2.0 + time) * sin(p.y * shimmerFreq * 2.0 + time * 1.3);
    let shimmerDetail = fbm_dw(p * 4.0 + time * 0.1, time);
    col += vec3<f32>(0.02, 0.015, 0.025) * shimmer * (1.0 + shimmerDetail);

    // 2026-11 Idea 1: lattice-node pinpoints. The maxima of the plane-wave sum are the points where every
    // wave is in phase: the vertices of the quasi-lattice, never drawn in HEAD.
    let latticeNode = smoothstep(NODE_LO, NODE_HI, qc);
    col += vec3<f32>(1.0, 0.97, 0.85) * latticeNode * (0.3 + treble * 0.5);
    // 2026-11 Idea 2: warm glow where the phason strain varies fastest (tiles flipping).
    col += vec3<f32>(1.0, 0.55, 0.2) * strainGlow * 0.22 * (1.0 + bass * 0.5);

    // Treble sparkle: high-frequency glints on crystal edges
    let sparkleMask = smoothstep(0.08, 0.0, abs(qc) + abs(qc2) * 0.5);
    col += vec3<f32>(0.6, 0.75, 1.0) * h2(uv * 200.0 + time * 5.0) * sparkleMask * treble * 0.8;

    // Voronoi-based surface texture
    let voroSurface = voronoi(p * 3.0 + time * 0.02);
    col += smoothstep(0.05, 0.0, voroSurface.x) * 0.1 * vec3<f32>(0.9, 0.85, 0.7);

    // Idea 2: Ammann bars — faint gold Fibonacci line grids, one per direction.
    let bars = ammannBars(p * beatPulse, symmetry, projAngle, phason);
    col += vec3<f32>(1.0, 0.82, 0.42) * bars * (0.16 + mids * 0.08);

    // Vignette
    col *= 1.0 - length(uv01 - 0.5) * 0.5;

    // Post-process: neon glow, generative chromatic aberration, ACES
    col = neonGlow(col, 0.35 + mids * 0.25);
    col = genChromaticShift(col, uv01, 0.003 * (1.0 + bass) + depthIn * 0.001);
    col = acesToneMap(col * (0.9 + mids * 0.2));

    // Temporal feedback via dataTextureC
    let trail = mix(prev.rgb * 0.96, col, 0.25 + bass * 0.1);

    // Depth-aware semantic alpha
    let depth = pattern * 0.5 + pattern2 * 0.3 + gemMask * 0.2;
    let bloom = smoothstep(0.5, 1.2, luma(col));
    let alpha = clamp(luma(trail) * 1.2 + depth * 0.2, 0.25, 0.95);

    textureStore(writeTexture, pixel, vec4<f32>(trail, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, pixel, vec4<f32>(trail, bass));
    // B write removed: single-pass, A→C copy wins, B was never read (pass2-stores).
}
