// ═══════════════════════════════════════════════════════════════════
//  Neural Raymarcher
//  Category: advanced-hybrid
//  Features: audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-19, 2026-11-22, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: marched in-scatter (the discarded layer-march colour lights the fog);
//         action-potential wavefronts through the march's depth shells;
//         firing-shell portal (the wavefront shows the marched deeper layer);
//         depth-crease occlusion (Step-count AO, §12.2E, along the depth-gradient direction);
//         refractory trough behind the spike; saltatory hop between even depth shells;
//         front-to-back shell occlusion; myelin sheen on the internodes;
//         calcium-indicator afterglow (C read: GCaMP-style green fluorescence each spike loads into its shell, decaying behind the front);
//         synaptic vesicle quanta (bright transmitter pops where the front meets a depth crease)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = -26 - 0.49*F, F = calcium fluorescence 0..2
//             (C.a in (-27, -26] = ours; zero C / any alpha in [0,1] reads F = 0). writeTexture alpha = volumetric alpha, unchanged.
//  Rescue (2026-11-22): audio now comes from plasmaBuffer[0].xyz — HEAD used extraBuffer[0] (engine bass)
//          raw as a UV offset (ghost images the size of the frame) and extraBuffer[10] (FFT bin 5) as a
//          "click"; the edge glow was inverted (a +2*depth fill on every smooth-depth pixel, dark rims at
//          depth steps) and measured against the marched depth instead of the local texel, which washed the
//          whole picture out. It is now a rim from the true local depth gradient.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn ping_pong(a: f32) -> f32 {
    return (1.0 - abs(((fract((a * 0.5)) * 2.0) - 1.0)));
}

fn ping_pong_v2_(v: vec2<f32>) -> vec2<f32> {
    let _e2 = ping_pong(v.x);
    let _e4 = ping_pong(v.y);
    return vec2<f32>(_e2, _e4);
}

fn hash21_(p: vec2<f32>) -> f32 {
    var p3_: vec3<f32>;

    p3_ = fract((vec3<f32>(p.x, p.y, p.x) * 0.1031));
    let _e9 = p3_;
    let _e10 = p3_;
    let _e11 = p3_;
    p3_ = (_e9 + vec3(dot(_e10, (_e11 + vec3(33.33)))));
    let _e19 = p3_.x;
    let _e21 = p3_.y;
    let _e24 = p3_.z;
    return fract(((_e19 + _e21) * _e24));
}

fn noise(p_1: vec2<f32>) -> f32 {
    var i_1: vec2<f32>;

    i_1 = floor(p_1);
    let f = fract(p_1);
    let u2_ = ((f * f) * (vec2(3.0) - (2.0 * f)));
    let _e11 = i_1;
    let _e16 = hash21_((_e11 + vec2<f32>(0.0, 0.0)));
    let _e17 = i_1;
    let _e22 = hash21_((_e17 + vec2<f32>(1.0, 0.0)));
    let _e25 = i_1;
    let _e30 = hash21_((_e25 + vec2<f32>(0.0, 1.0)));
    let _e31 = i_1;
    let _e36 = hash21_((_e31 + vec2<f32>(1.0, 1.0)));
    return mix(mix(_e16, _e22, u2_.x), mix(_e30, _e36, u2_.x), u2_.y);
}

fn hsv2rgb(h: f32, s: f32, v_1: f32) -> vec3<f32> {
    var rgb: vec3<f32> = vec3(0.0);

    let c = (v_1 * s);
    let h6_ = (h * 6.0);
    let x = (c * (1.0 - abs(((fract(h6_) * 2.0) - 1.0))));
    if (h6_ < 1.0) {
        rgb = vec3<f32>(c, x, 0.0);
    } else {
        if (h6_ < 2.0) {
            rgb = vec3<f32>(x, c, 0.0);
        } else {
            if (h6_ < 3.0) {
                rgb = vec3<f32>(0.0, c, x);
            } else {
                if (h6_ < 4.0) {
                    rgb = vec3<f32>(0.0, x, c);
                } else {
                    if (h6_ < 5.0) {
                        rgb = vec3<f32>(x, 0.0, c);
                    } else {
                        rgb = vec3<f32>(c, 0.0, x);
                    }
                }
            }
        }
    }
    let _e40 = rgb;
    return (_e40 + vec3((v_1 - c)));
}

fn reconstruct_normal(uv_1: vec2<f32>, depth: f32) -> vec3<f32> {
    var resolution_1: vec2<f32>;

    let _e5 = u.config.z;
    let _e9 = u.config.w;
    resolution_1 = vec2<f32>(_e5, _e9);
    let _e14 = resolution_1.x;
    let _e18 = resolution_1.y;
    let offset = vec2<f32>((1.0 / _e14), (1.0 / _e18));
    let _e28 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 + vec2<f32>(offset.x, 0.0)), 0.0);
    let _e37 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 - vec2<f32>(offset.x, 0.0)), 0.0);
    let dx = (_e28.x - _e37.x);
    let _e47 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 + vec2<f32>(0.0, offset.y)), 0.0);
    let _e56 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (uv_1 - vec2<f32>(0.0, offset.y)), 0.0);
    let dy = (_e47.x - _e56.x);
    let n = vec3<f32>(-(dx), -(dy), 1.0);
    return normalize(n);
}

fn aces_tonemap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn schlickFresnel(cosTheta: f32, F0_: f32) -> f32 {
    return (F0_ + ((1.0 - F0_) * pow((1.0 - cosTheta), 5.0)));
}

fn calculateVolumetricAlpha(layerDepth: f32, fogDensity: f32, viewDotNormal: f32, accumulatedWeight: f32) -> f32 {
    let _e7 = schlickFresnel(max(0.0, viewDotNormal), 0.03);
    let fogAmount = exp(((-(layerDepth) * fogDensity) * 3.0));
    let depthAlpha = mix(0.95, 0.4, fogAmount);
    let weightAlpha = mix(0.5, 0.9, smoothstep(0.0, 1.0, accumulatedWeight));
    let alpha = ((depthAlpha * weightAlpha) * (1.0 - (_e7 * 0.2)));
    return clamp(alpha, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1) 
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    var resolution: vec2<f32>;
    var uv: vec2<f32>;
    var mousePos: vec2<f32>;
    var clickIntensity: f32;
    var accumulatedColor: vec3<f32> = vec3(0.0);
    var accumulatedDepth: f32 = 0.0;
    var totalWeight: f32 = 0.0;
    var i: i32 = 0;
    var chroma: f32;
    var transmit: f32 = 1.0;

    let _e4 = u.config.z;
    let _e8 = u.config.w;
    resolution = vec2<f32>(_e4, _e8);
    if (f32(gid.x) >= _e4 || f32(gid.y) >= _e8) {
        return;
    }
    let _e13 = resolution;
    uv = (vec2<f32>(gid.xy) / _e13);
    let time = u.config.x;
    let zoom_time = u.zoom_config.x;
    let _e26 = u.zoom_config;
    let zoom_center = _e26.yz;
    let _e31 = u.zoom_config.y;
    let _e33 = resolution.x;
    let _e38 = u.zoom_config.z;
    let _e40 = resolution.y;
    mousePos = vec2<f32>((_e31 / _e33), (_e38 / _e40));
    // Rescue R1: audio = plasmaBuffer[0].xyz (bass/mids/treble). Mids stand in for the FFT-bin
    // value HEAD fed to the vortex; silence = HEAD's silent picture (vortex 0, chroma 0).
    let audio = plasmaBuffer[0].xyz;
    clickIntensity = clamp(audio.y, 0.0, 1.0);
    loop {
        let _e64 = i;
        if (_e64 < 5) {
        } else {
            break;
        }
        {
            let _e66 = i;
            let layerDepth_1 = (f32(_e66) / f32((5 - 1)));
            let _e75 = u.zoom_params.x;
            let _e79 = u.zoom_params.y;
            let layerSpeed = mix(_e75, _e79, layerDepth_1);
            let layerZoom = (1.0 + (fract((zoom_time * layerSpeed)) * 4.0));
            let _e87 = uv;
            let toCenter = (_e87 - zoom_center);
            let angle = atan2(toCenter.y, toCenter.x);
            let dist = length(toCenter);
            let _e93 = clickIntensity;
            let vortexStrength = ((_e93 * 0.3) / (dist + 0.1));
            let spinAngle = ((vortexStrength * layerDepth_1) * (1.0 - layerDepth_1));
            let rotatedUV = (vec2<f32>(((cos(spinAngle) * toCenter.x) - (sin(spinAngle) * toCenter.y)), ((sin(spinAngle) * toCenter.x) + (cos(spinAngle) * toCenter.y))) + zoom_center);
            let _e126 = noise(((rotatedUV * 6.0) + vec2<f32>((time * 0.15), 0.0)));
            let _e132 = noise(((rotatedUV * 6.0) + vec2<f32>(0.0, (time * 0.15))));
            let flowUV = (rotatedUV + ((vec2<f32>(_e126, _e132) * 0.015) * layerDepth_1));
            let transformed = (((flowUV - zoom_center) / vec2(layerZoom)) + zoom_center);
            let _e142 = ping_pong_v2_(transformed);
            let _e146 = textureSampleLevel(readTexture, u_sampler, _e142, 0.0);
            let sampleColor = _e146.xyz;
            let _e151 = textureSampleLevel(readDepthTexture, non_filtering_sampler, _e142, 0.0);
            let sampleDepth = _e151.x;
            let density = exp((-(layerDepth_1) * 1.5));
            let weight = (density * (1.0 + (sampleDepth * 0.5)));
            // ── Idea (2026-11-30): front-to-back shell occlusion. A nearer shell
            // spends transmittance, so the deeper shells contribute less.
            let cover = clamp(weight * 0.22, 0.0, 0.72);
            let _e162 = accumulatedColor;
            accumulatedColor = (_e162 + (sampleColor * weight * transmit));
            let _e165 = accumulatedDepth;
            accumulatedDepth = (_e165 + (sampleDepth * weight * transmit));
            let _e168 = totalWeight;
            totalWeight = (_e168 + (weight * transmit));
            transmit = transmit * (1.0 - cover);
        }
        continuing {
            let _e170 = i;
            i = (_e170 + 1);
        }
    }
    let _e173 = accumulatedColor;
    let _e174 = totalWeight;
    let baseColor = (_e173 / vec3(max(_e174, 0.0001)));
    let _e179 = accumulatedDepth;
    let _e180 = totalWeight;
    let baseDepth = (_e179 / max(_e180, 0.0001));
    // Rescue R1: bass splits R/B by at most 0.02*depth of the frame (HEAD used the raw 0..1 bass).
    chroma = 0.02 * clamp(audio.x, 0.0, 1.0);
    let _e196 = uv;
    let _e197 = chroma;
    let _e203 = textureSampleLevel(readTexture, u_sampler, (_e196 + vec2<f32>((_e197 * baseDepth), 0.0)), 0.0);
    let r = _e203.x;
    let _e207 = uv;
    let _e209 = textureSampleLevel(readTexture, u_sampler, _e207, 0.0);
    let g = _e209.y;
    let _e213 = uv;
    let _e214 = chroma;
    let _e220 = textureSampleLevel(readTexture, u_sampler, (_e213 - vec2<f32>((_e214 * baseDepth), 0.0)), 0.0);
    let b = _e220.z;
    let chromaticColor = vec3<f32>(r, g, b);
    let _e225 = resolution.x;
    let _e229 = resolution.y;
    let ps = vec2<f32>((1.0 / _e225), (1.0 / _e229));
    let glowAmt = u.zoom_params.z;
    // Rescue R2: the local depth gradient comes from the central differences reconstruct_normal
    // already takes: n = normalize(-dx, -dy, 1)  =>  |(dx,dy)| = |n.xy| / n.z. (HEAD compared a
    // neighbour against the *marched average* depth, so it was large almost everywhere.)
    let nrm = reconstruct_normal(uv, baseDepth);
    let depthGrad = length(nrm.xy) / max(nrm.z, 0.001);
    // HEAD: exp(-grad*30)*depth*2 = a fill on smooth depth and dark rims at steps. Now a rim; the
    // Glow slider scales it too (default 0.5 -> HEAD's x1 amplitude, never fully off).
    let rim = smoothstep(0.01, 0.1, depthGrad);
    let edgeGlow = rim * baseDepth * 2.0 * (0.5 + glowAmt);
    // ── Idea 2: action-potential wavefronts. Spikes travel through the march's
    // depth shells: sharp leading edge, exponential refractory tail, strongest
    // where the depth steps. The mids-driven vortex value pushes the front forward
    // as a bounded phase offset (scaling `time` by it would jump the phase).
    let firePhase = fract(baseDepth * 6.0 - time * 0.35 - clamp(clickIntensity, 0.0, 1.0) * 0.4);
    let spike = exp(-firePhase * 14.0) * smoothstep(1.0, 0.96, firePhase);
    let membrane = smoothstep(0.002, 0.03, depthGrad);
    // ── Idea: saltatory hop. Even depth shells (the myelin nodes) fire fully;
    // odd shells keep a dim axon so the front jumps instead of burning evenly.
    let shellN = floor(baseDepth * 6.0);
    let node = 1.0 - smoothstep(0.0, 0.49, fract(shellN * 0.5));
    let hop = mix(0.22, 1.0, node);
    let actionPotential = spike * (0.2 + 0.8 * membrane) * hop * glowAmt * 1.2;
    // ── Idea: refractory trough. Just behind the spike the shell darkens.
    let refractory = smoothstep(0.05, 0.12, firePhase) * exp(-firePhase * 4.0);
    // ── Idea 3: firing-shell portal. Inside the action-potential front the picture is mixed toward
    // baseColor, the colour the 5-shell march accumulated (the zoomed, deeper layer): each wavefront is
    // a band that shows the layer it is firing through. Same firePhase/membrane as Idea 2 with a longer
    // tail (exp(-5*phase)) so the band is wide enough to read.
    let shellTail = exp(-firePhase * 5.0) * smoothstep(1.0, 0.96, firePhase);
    let portal = clamp(shellTail * (0.2 + 0.8 * membrane) * glowAmt * 1.6, 0.0, 0.85);
    let shellColor = mix(chromaticColor, baseColor, portal) * (1.0 - 0.42 * refractory * (0.25 + 0.75 * membrane));
    // ── Idea 4: depth-crease occlusion (Step-count AO, §12.2E). Depth here is the catalog's DPT
    // convention (1 = near), so occluders are the *higher* texels. 3 taps at doubling radii
    // (2.5 / 5 / 10 px) along the up-gradient direction, which is -n.xy; weights 1, 1/2, 1/4. The far
    // side of a depth step darkens under the nearer surface; flat depth gives dir*r->0 gradient -> 0.
    let dCentre = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).x;
    let occDir = -nrm.xy / max(length(nrm.xy), 0.0001);
    var occ = 0.0;
    for (var k: i32 = 0; k < 3; k = k + 1) {
        let rk = 2.5 * exp2(f32(k));
        let dk = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + occDir * (rk * ps), 0.0).x;
        occ = occ + clamp(dk - dCentre, 0.0, 0.3) / exp2(f32(k));
    }
    let ao = 1.0 - clamp(occ * 2.0, 0.0, 1.0) * 0.6;
    let finalColor = (shellColor * ao + vec3<f32>(edgeGlow, (edgeGlow * 0.8), (edgeGlow * 0.6)))
        + vec3<f32>(1.0, 0.8, 0.6) * actionPotential;
    // ── Idea (2026-11-30): myelin sheen. Internodes, the shells that are not
    // nodes, take a cool grazing sheen from the normal the rim already uses.
    let myelin = (1.0 - node) * pow(max(1.0 - abs(nrm.z), 0.0), 3.0) * 0.32 * (0.4 + glowAmt);
    let myelinated = finalColor + vec3<f32>(0.70, 0.78, 0.86) * myelin;
    let fogDensity_1 = u.zoom_params.w;
    let viewDir = vec3<f32>(0.0, 0.0, 1.0);
    let viewDotNormal_1 = dot(viewDir, nrm);
    let _e281 = totalWeight;
    let normalizedWeight = (_e281 / f32(5));
    let _e284 = calculateVolumetricAlpha(0.5, fogDensity_1, viewDotNormal_1, normalizedWeight);
    let fog = exp(((-(baseDepth) * fogDensity_1) * 3.0));
    // ── Idea 1: marched in-scatter. The fog no longer only absorbs toward a
    // constant navy: it is lit by the colour the 5-layer march accumulated
    // (baseColor, discarded at HEAD), so deep fog glows with the tunnel.
    let inScatter = baseColor * (0.15 + 0.55 * glowAmt) * (1.0 - fog);
    let fogColor = vec3<f32>(0.02, 0.05, 0.1) + inScatter;
    let outColor = mix(myelinated, fogColor, (1.0 - fog));
    let displayColor = aces_tonemap(clamp(outColor, vec3<f32>(0.0), vec3<f32>(4.0)));
    // ── Idea 9: calcium-indicator afterglow (THE READ). Calcium imaging (GCaMP) is how neural
    // activity is actually watched: each spike loads the cell with Ca2+ and the indicator glows green,
    // rising while the spike passes and decaying over a few hundred ms after it. F integrates this
    // pixel's action potential with a leak (x0.93 per frame, gain 0.3, clamped to 2): bounded, and a
    // scalar on the emissive layer only, so the photo itself is never carried into the next frame.
    // F lives in A.a (-26 - 0.49 F); a zero C or another effect's alpha (>= 0) reads as F = 0.
    let prevC = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let fPrev = select(0.0, (-26.0 - prevC.a) / 0.49, prevC.a <= -26.0 && prevC.a > -27.0);
    let calcium = clamp(fPrev * 0.93 + 0.30 * actionPotential, 0.0, 2.0);
    let fluor = vec3<f32>(0.25, 1.0, 0.42) * (calcium * (0.16 + 0.22 * glowAmt)) * fog;
    // ── Idea 10: synaptic vesicle quanta. Where the firing front meets a depth crease, transmitter
    // is released in quanta: sparse 3-px cells pop as tiny white-gold points inside the spike only
    // (brightest at the crease, dimmer on smooth shells).
    let qcell = floor(vec2<f32>(gid.xy) / 3.0);
    let qh = hash21_(qcell + vec2<f32>(floor(time * 12.0) * 7.0, 11.0));
    let quanta = step(0.9, qh) * spike * (0.3 + 0.7 * membrane) * glowAmt * 2.2 * fog;
    let shown = min(displayColor + fluor + vec3<f32>(1.0, 0.92, 0.7) * quanta, vec3<f32>(1.0));
    textureStore(writeTexture, vec2<u32>(gid.xy), vec4<f32>(shown, _e284));
    textureStore(writeDepthTexture, vec2<u32>(gid.xy), vec4<f32>(baseDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(shown, -26.0 - 0.49 * calcium));
    return;
}
