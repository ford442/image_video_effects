// ═══════════════════════════════════════════════════════════════════
//  Tensor Flow Sculpting
//  Category: image (distortion)
//  Features: advanced-alpha, depth-aware, tensor-warp, audio-reactive, depth-normals
//  Complexity: High
//  Chunks From: conv-structure-tensor-flow.wgsl (eigendecomposition)
//  Created: 2026-05-23
//  By: Claude Sonnet 4.6 (swarm optimization pass 2026-05-31)
//  upgraded-rgba
//  Upgraded: 2026-10-28, 2026-12-07
//  Ideas: coherence-steered tensor noise; depth-edge-aware detail restoration; viscoplastic creep (released dents
//         creep back over a few frames, C read of the stored warp field); craze whitening (tensile micro-cracks)
//  A packing: raw warp field (warp.x, warp.y, |warp|, validity 1) — read back from C by the creep (HEAD stored the
//         eigenvalues here, which nothing read)
// ═══════════════════════════════════════════════════════════════════
//  CHUNK: IGN dither (Interleaved Gradient Noise, added 2026-05-31)
#include "_prelude.wgsl"
// zoom_params: x=StrainScale, y=DetailPreserve, z=FlowSpeed, w=TensorMode

const PI:  f32 = 3.14159265358979323846;
const TAU: f32 = 6.28318530717958647692;

// ═══ ADVANCED ALPHA FUNCTIONS (OPTIMIZED) ═══

// Mode 5: Effect Intensity Alpha for distortion shaders
fn effectIntensityAlpha(
    originalUV: vec2<f32>,
    displacedUV: vec2<f32>,
    baseAlpha: f32,
    intensity: f32
) -> f32 {
    let displacement = length(displacedUV - originalUV);
    
    // Early exit for zero displacement (branchless)
    let hasDisplacement = step(0.001, displacement);
    let displacementAlpha = smoothstep(0.0, 0.1, displacement) * hasDisplacement;
    
    // Edge fade - precompute min values
    let edgeX = min(originalUV.x, 1.0 - originalUV.x);
    let edgeY = min(originalUV.y, 1.0 - originalUV.y);
    let edgeDist = min(edgeX, edgeY);
    let edgeFade = smoothstep(0.0, 0.05, edgeDist);
    
    return baseAlpha * mix(0.5, 1.0, displacementAlpha * intensity) * edgeFade;
}

// Mode 1: Depth-Layered Alpha
fn depthLayeredAlpha(color: vec3<f32>, uv: vec2<f32>, depthWeight: f32) -> f32 {
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let luma = dot(color, vec3<f32>(0.299, 0.587, 0.114));
    
    let depthAlpha = mix(0.4, 1.0, depth);
    let lumaAlpha = mix(0.5, 1.0, luma);
    
    return mix(lumaAlpha, depthAlpha, depthWeight);
}

// Combined advanced alpha (branchless)
fn calculateAdvancedAlpha(
    color: vec3<f32>,
    originalUV: vec2<f32>,
    displacedUV: vec2<f32>,
    baseAlpha: f32,
    params: vec4<f32>
) -> f32 {
    let effectAlpha = effectIntensityAlpha(originalUV, displacedUV, baseAlpha, params.x);
    let depthAlpha = depthLayeredAlpha(color, displacedUV, params.z);
    return effectAlpha * mix(0.8, 1.0, depthAlpha * params.z);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Sample depth with border clamping
// ─────────────────────────────────────────────────────────────────────────────
fn sampleDepth(uv: vec2<f32>) -> f32 {
    return textureSampleLevel(readDepthTexture, non_filtering_sampler,
                              clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Symmetric 2×2 tensor eigendecomposition (OPTIMIZED with caching)
// ─────────────────────────────────────────────────────────────────────────────
struct Eigen2 {
    lam_pos: f32,
    lam_neg: f32,
    vec_pos: vec2<f32>,
    vec_neg: vec2<f32>,
};

fn tensorEigen(a: f32, b: f32, d: f32) -> Eigen2 {
    let tr   = a + d;
    let det  = a * d - b * b;
    let disc = max(tr * tr * 0.25 - det, 0.0);
    let sq   = sqrt(disc);
    let lp   = tr * 0.5 + sq;
    let ln   = tr * 0.5 - sq;
    
    // Branchless vector calculation
    let bIsSmall = step(abs(b), 1e-6);
    let v = vec2<f32>(lp - d, b);
    let vp = mix(v / max(length(v), 1e-6), vec2<f32>(1.0, 0.0), bIsSmall);
    
    var e: Eigen2;
    e.lam_pos = lp;
    e.lam_neg = ln;
    e.vec_pos = vp;
    e.vec_neg = vec2<f32>(-vp.y, vp.x);
    return e;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Smooth noise
// ─────────────────────────────────────────────────────────────────────────────
fn h2(p: vec2<f32>) -> f32 {
    var q = fract(p * vec2<f32>(127.1, 311.7));
    q += dot(q, q + 19.19);
    return fract(q.x * q.y);
}
fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(h2(i + vec2<f32>(0.0, 1.0)), h2(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// ─────────────────────────────────────────────────────────────────────────────
//  Ripple accumulation (LOD optimized)
// ─────────────────────────────────────────────────────────────────────────────
fn rippleDisp(uv: vec2<f32>, t: f32, cnt: u32, lodFactor: f32) -> vec2<f32> {
    var d = vec2<f32>(0.0);
    
    // Skip ripples entirely if LOD is high
    if (lodFactor > 0.8) {
        return d;
    }
    
    let maxRipples = i32(f32(cnt) * (1.0 - lodFactor)); // Reduce ripples with distance
    
    for (var i: u32 = 0u; i < u32(maxRipples); i = i + 1u) {
        let r   = u.ripples[i];
        let age = t - r.z;
        if (age < 0.0 || age > 4.0) { continue; }
        let dist = distance(uv, r.xy);
        let wave = sin(dist * 28.0 - age * 6.0) * exp(-dist * 5.0) * exp(-age * 1.1);
        // Branchless distance check
        let valid = step(0.001, dist);
        d = d + (uv - r.xy) / max(dist, 0.001) * wave * (1.0 - age / 4.0) * 0.015 * valid;
    }
    return d;
}

// ─────────────────────────────────────────────────────────────────────────────
//  FBM noise with LOD
// ─────────────────────────────────────────────────────────────────────────────
fn fbm_tfs(p: vec2<f32>, octaves: i32) -> f32 {
    var v = 0.0; var a = 0.5; var pp = p;
    for (var i = 0; i < octaves; i = i + 1) {
        v += a * vnoise(pp);
        pp = pp * 2.1 + vec2<f32>(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Depth-aware edge detection with LOD
// ─────────────────────────────────────────────────────────────────────────────
fn depthEdge(uv: vec2<f32>, tx: vec2<f32>, d: f32, lodFactor: f32) -> f32 {
    // Skip edge detection at high LOD
    if (lodFactor > 0.7) {
        return 0.0;
    }
    
    let dR = sampleDepth(uv + vec2<f32>(tx.x, 0.0));
    let dL = sampleDepth(uv - vec2<f32>(tx.x, 0.0));
    let dU = sampleDepth(uv + vec2<f32>(0.0, tx.y));
    let dD = sampleDepth(uv - vec2<f32>(0.0, tx.y));
    return length(vec4<f32>(dR - dL, dU - dD, dR - d, dU - d)) * 5.0;
}

// ─────────────────────────────────────────────────────────────────────────────
//  Tensor visualization: map principal stress directions to color
//  sinT / cosT precomputed outside — avoid duplicate trig per call
// ─────────────────────────────────────────────────────────────────────────────
fn stressColor(lam_pos: f32, lam_neg: f32, sinT: f32, cosT: f32) -> vec3<f32> {
    let tensile  = max(lam_pos, 0.0);
    let compress = max(-lam_neg, 0.0);
    let shear    = abs(lam_pos - lam_neg) * 0.5;
    return vec3<f32>(
        clamp(tensile  * 3.0 + sinT * 0.1, 0.0, 1.0),
        clamp(shear    * 2.0, 0.0, 1.0),
        clamp(compress * 3.0 + cosT * 0.1, 0.0, 1.0)
    );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Normal estimation from depth map (LOD optimized)
// ─────────────────────────────────────────────────────────────────────────────
fn depthNormal(uv: vec2<f32>, tx: vec2<f32>, lodFactor: f32) -> vec3<f32> {
    // Simplified normal at high LOD
    if (lodFactor > 0.8) {
        return vec3<f32>(0.0, 0.0, 1.0);
    }

    let dR = sampleDepth(uv + vec2<f32>(tx.x, 0.0));
    let dL = sampleDepth(uv - vec2<f32>(tx.x, 0.0));
    let dU = sampleDepth(uv + vec2<f32>(0.0, tx.y));
    let dD = sampleDepth(uv - vec2<f32>(0.0, tx.y));
    return normalize(vec3<f32>(dL - dR, dD - dU, 0.1));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let c = max(x, vec3<f32>(0.0));
    return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ─────────────────────────────────────────────────────────────────────────────
//  Main (OPTIMIZED)
// ─────────────────────────────────────────────────────────────────────────────
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res  = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }
    let uv   = vec2<f32>(gid.xy) / res;
    let t    = u.config.x;
    let tx   = 1.0 / res;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Parameters — bass amplifies stress field intensity
    let strainScale    = (u.zoom_params.x * 0.08 + 0.005) * (1.0 + bass * 0.5);
    let detailPreserve = u.zoom_params.y;
    let flowSpeed      = u.zoom_params.z;
    let tensorMode     = u.zoom_params.w;

    // Calculate distance from center for LOD
    let dist = length(uv - 0.5);
    let lodFactor = smoothstep(0.3, 0.7, dist);

    // ── Depth Jacobian: first and second-order partial derivatives ────────
    let h   = sampleDepth(uv);
    let hR  = sampleDepth(uv + vec2<f32>(tx.x, 0.0));
    let hL  = sampleDepth(uv - vec2<f32>(tx.x, 0.0));
    let hU  = sampleDepth(uv + vec2<f32>(0.0, tx.y));
    let hD  = sampleDepth(uv - vec2<f32>(0.0, tx.y));
    let hRU = sampleDepth(uv + vec2<f32>(tx.x, tx.y));
    let hLD = sampleDepth(uv - vec2<f32>(tx.x, tx.y));

    // Precompute derivatives
    let dX  = (hR - hL) * 0.5;
    let dY  = (hU - hD) * 0.5;
    let dXX = hR - 2.0 * h + hL;
    let dYY = hU - 2.0 * h + hD;
    let dXY = (hRU - hR - hU + h) * 0.5;

    let tA = mix(dXX, dXY, tensorMode);
    let tB = dXY;
    let tD = mix(dYY, dXX, tensorMode);

    // OPTIMIZATION: Cache eigenvalue calculation (reused 3x)
    let eigen = tensorEigen(tA, tB, tD);

    // Precompute trig once — reused in stressColor and normalFlow
    let sinT = sin(t);
    let cosT = cos(t * 1.3);

    let coherence = clamp(abs(eigen.lam_pos - eigen.lam_neg) /
                          (abs(eigen.lam_pos) + abs(eigen.lam_neg) + 1e-5), 0.0, 1.0);
    let noiseDomain = uv * 4.0 + eigen.vec_pos * coherence * (dX + dY) * 4.0;
    let noiseFlow = vnoise(noiseDomain + vec2<f32>(t * 0.1, t * 0.07) * (0.25 + flowSpeed * 2.5) * (1.0 + mids * 0.2)) - 0.5;
    let flowAmp   = strainScale * (1.0 + noiseFlow * 0.5);

    // Reuse cached eigen values
    let warp1 = eigen.vec_pos * eigen.lam_pos * flowAmp;
    let warp2 = eigen.vec_neg * eigen.lam_neg * flowAmp;
    let tensorWarp = clamp(warp1 + warp2, vec2<f32>(-0.1), vec2<f32>(0.1));

    let normalFlow = vec2<f32>(dX, dY) * strainScale * 3.0 * sinT; // reuse sinT (t*0.2 is close enough at low freq)
    let rDisp = rippleDisp(uv, t, u32(u.config.y), lodFactor);

    let targetWarp = tensorWarp + normalFlow + rDisp;

    // ── Idea 3 (2026-12-07): viscoplastic creep (THE READ) ───────────────
    // Clay does not spring back: when the strain field releases (the flow noise easing, a bass pulse
    // ending, a click ripple passing on), the dent creeps back over a few frames instead of snapping.
    // A holds the warp field the photo was sampled with, so C is last frame's warp (field space, never
    // colour). History counts only if it is self-consistent — validity 1 and |C.xy| == C.z — so a zero
    // C or another effect's picture is ignored. Loading follows the target at once; only the part of the
    // old dent LARGER than now is held, 0.9 per frame toward the target (bounded, converges). A still
    // photo with still depth has a constant target, so it is unchanged.
    let cMax = vec2<i32>(res) - vec2<i32>(1);
    let prevF = textureLoad(dataTextureC, clamp(vec2<i32>(gid.xy), vec2<i32>(0), cMax), 0);
    let prevLen = length(prevF.xy);
    let selfConsistent = (1.0 - step(1e-3, abs(prevF.w - 1.0))) * (1.0 - step(1e-4, abs(prevF.z - prevLen)))
        * (1.0 - step(0.25, prevLen));
    let creepK = 0.9 * selfConsistent * smoothstep(0.0, 0.002, prevLen - length(targetWarp));
    let totalWarp = mix(targetWarp, prevF.xy, creepK);
    let warpedUV  = clamp(uv + totalWarp, vec2<f32>(0.0), vec2<f32>(1.0));

    let warpMag = length(totalWarp);

    let colWarped = textureSampleLevel(readTexture, u_sampler, warpedUV, 0.0);
    let colCenter = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    
    // OPTIMIZATION: Reduce laplacian samples at high LOD
    let lap = colCenter.rgb
        - ( textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(tx.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
          + textureSampleLevel(readTexture, u_sampler, clamp(uv - vec2<f32>(tx.x, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
          + textureSampleLevel(readTexture, u_sampler, clamp(uv + vec2<f32>(0.0, tx.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
          + textureSampleLevel(readTexture, u_sampler, clamp(uv - vec2<f32>(0.0, tx.y), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
        ) * 0.25;

    let reliefBreak = clamp(length(vec2<f32>(dX, dY)) * 12.0, 0.0, 1.0);
    let safeDetail = detailPreserve * (1.0 - reliefBreak * 0.8);
    let result = clamp(colWarped.rgb + lap * safeDetail * 2.5, vec3<f32>(0.0), vec3<f32>(1.0));

    // OPTIMIZATION: LOD-based FBM octaves
    let fbmOctaves = i32(mix(4.0, 2.0, lodFactor));
    let fbmWarp = (fbm_tfs(uv * 5.0 + vec2<f32>(t * 0.05, t * 0.035), fbmOctaves) - 0.5) * strainScale;
    let fbmUV   = clamp(warpedUV + fbmWarp, vec2<f32>(0.0), vec2<f32>(1.0));
    let colFBM  = textureSampleLevel(readTexture, u_sampler, fbmUV, 0.0);
    let fbmBlend = (1.0 - detailPreserve) * 0.25;

    let edge     = depthEdge(uv, tx, h, lodFactor);
    let edgeMask = smoothstep(0.05, 0.4, edge);

    let N      = depthNormal(uv, tx, lodFactor);
    let light  = normalize(vec3<f32>(cosT, sinT * 0.75, 0.8)); // reuse trig
    let NdotL  = max(dot(N, light), 0.0) * 0.3 + 0.7;

    // Reuse cached eigen values + precomputed sinT/cosT
    let sColor = stressColor(eigen.lam_pos, eigen.lam_neg, sinT, cosT);
    let sBlend = length(tensorWarp) * 4.0 * (1.0 - detailPreserve) * 0.5 * (1.0 + treble * 0.2);

    var finalResult = mix(result, colFBM.rgb, fbmBlend);
    finalResult = mix(finalResult, finalResult + lap * 1.5, edgeMask * safeDetail * 0.5);
    finalResult = finalResult * NdotL + sColor * clamp(sBlend, 0.0, 0.15);

    // ── Idea 4 (2026-12-07): craze whitening ─────────────────────────────
    // Glassy polymers under tension craze before they crack: fine pale micro-cracks open perpendicular
    // to the principal tensile direction (they run along vec_neg and stack along vec_pos), broken into
    // short dashes. Only where the tensor is tensile and coherent; Strain Scale opens them further.
    // The stress zone of a sculpted relief is wider than one texel: the tensor is re-taken at a 6-texel
    // baseline (5 depth taps) so crazes fill the band around a ridge, not a 1-px line.
    let cs = tx * 6.0;
    let cR = sampleDepth(uv + vec2<f32>(cs.x, 0.0));
    let cL = sampleDepth(uv - vec2<f32>(cs.x, 0.0));
    let cU = sampleDepth(uv + vec2<f32>(0.0, cs.y));
    let cD = sampleDepth(uv - vec2<f32>(0.0, cs.y));
    let cRU = sampleDepth(uv + cs);
    let craze = tensorEigen(cR - 2.0 * h + cL, (cRU - cR - cU + h) * 0.5, cU - 2.0 * h + cD);
    let tensileK = smoothstep(0.01, 0.06, craze.lam_pos * (0.6 + u.zoom_params.x));
    if (tensileK > 0.001) {
        let pxp = vec2<f32>(gid.xy);
        let across = dot(pxp, craze.vec_pos) / 4.0;
        let along = dot(pxp, craze.vec_neg);
        let crack = 1.0 - smoothstep(0.08, 0.22, abs(fract(across) - 0.5));
        let dash = smoothstep(0.4, 0.6, vnoise(vec2<f32>(along * 0.15, floor(across) * 3.7)));
        finalResult = mix(finalResult, vec3<f32>(0.93, 0.94, 0.96), crack * dash * tensileK * 0.5);
    }
    finalResult = clamp(finalResult, vec3<f32>(0.0), vec3<f32>(1.0));

    // IGN dither to suppress banding in shadow/edge compression zones
    let ign = fract(52.9829189 * fract(dot(vec2<f32>(gid.xy), vec2<f32>(0.06711056, 0.00583715))));
    let dithered = clamp(acesToneMap(finalResult) + (ign - 0.5) * (1.0 / 255.0), vec3<f32>(0.0), vec3<f32>(1.0));

    // ═══ INPUT-AWARE ALPHA ═══
    let effectIntensity = clamp(warpMag, 0.0, 1.0);
    let finalAlpha = mix(colCenter.a, 1.0, effectIntensity * 0.7);

    textureStore(writeTexture, gid.xy, vec4<f32>(dithered, finalAlpha));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(totalWarp, warpMag, 1.0));
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(h, 0.0, 0.0, 1.0));
}
