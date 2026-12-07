// ═══════════════════════════════════════════════════════════════════
//  Multi Fractal Compositor
//  Category: advanced-hybrid
//  Features: layered-zoom, depth-aware, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-11-22, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: staggered octave composite (the layer composite finally reaches the picture; Droste-style self-similar zoom, sin^2 birth/death windows); zoom dispersion (R/B taps at zoom*(1 -+ 0.018)); Droste spiral twist (rotation proportional to log2 of each layer's zoom: log-polar self-similarity); expanding annulus windows (each layer's composite weight is a ring that grows with its zoom phase); Droste fold crease; octave depth parallax; plate misregistration; ink bleed past the frame; monitor-feedback zoom trails (C read one zoom step toward the centre, motion-masked); inner-frame drop shadow
//  A packing: ACES display RGBA (alpha = volumetric alpha, always ~0.16..0.86); C read back as the same display colour
//  Note: despite the name and JSON text this is a layered zoom tunnel of the input image, not a
//  Mandelbrot/Julia/Newton blend; the identity is kept and the description now says so.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Idea 3: Droste spiral. Rotation per octave of zoom (radians): a zoom plus a constant roll per scale factor
// is the log-polar self-similarity of the Escher spiral.
const DROSTE_TWIST: f32 = 0.30;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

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
    var ghostDensity: f32 = 0.0;
    var ringAcc: vec3<f32> = vec3(0.0);
    var ringWeight: f32 = 0.0;
    var creaseAcc: f32 = 0.0;
    var bleedAcc: vec3<f32> = vec3<f32>(0.0);
    var bleedW: f32 = 0.0;
    var shadowAcc: f32 = 0.0;

    let _e4 = u.config.z;
    let _e8 = u.config.w;
    resolution = vec2<f32>(_e4, _e8);
    // HEAD had no bounds guard: every dispatched invocation wrote.
    if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) {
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
    if (arrayLength((&extraBuffer)) > 10u) {
        let _e52 = extraBuffer[10];
        clickIntensity = _e52;
    } else {
        clickIntensity = 0.0;
    }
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
            // 2026-11 Idea 1: staggered octave layers. Layer i runs at phase fract(t * speed + i / 5) with an
            // exponential zoom 2^(2.32 * phase) (1..5), so the five layers sit at different scales of the same
            // self-similar zoom (HEAD: all layers shared one phase and a linear 1..5 zoom, snapping on wrap).
            let layerPhase = fract(zoom_time * layerSpeed + f32(_e66) * 0.2);
            let layerZoom = exp2(layerPhase * 2.3219281);
            let layerWindow = sin(3.14159265 * layerPhase) * sin(3.14159265 * layerPhase);
            let _e87 = uv;
            let toCenter = (_e87 - zoom_center);
            let angle = atan2(toCenter.y, toCenter.x);
            let dist = length(toCenter);
            let _e93 = clickIntensity;
            let vortexStrength = ((_e93 * 0.3) / (dist + 0.1));
            // Idea 3: log2(layerZoom) = layerPhase * 2.3219281, so the layer is also rolled by DROSTE_TWIST per octave.
            let spinAngle = ((vortexStrength * layerDepth_1) * (1.0 - layerDepth_1)) + DROSTE_TWIST * 2.3219281 * layerPhase;
            let rotatedUV = (vec2<f32>(((cos(spinAngle) * toCenter.x) - (sin(spinAngle) * toCenter.y)), ((sin(spinAngle) * toCenter.x) + (cos(spinAngle) * toCenter.y))) + zoom_center);
            let _e126 = noise(((rotatedUV * 6.0) + vec2<f32>((time * 0.15), 0.0)));
            let _e132 = noise(((rotatedUV * 6.0) + vec2<f32>(0.0, (time * 0.15))));
            // slider z (saved "Domain Warp") was not referenced anywhere: it now scales the flow-noise warp
            let warpAmp = 0.015 * (1.0 + 6.0 * u.zoom_params.z);
            let flowUV = (rotatedUV + ((vec2<f32>(_e126, _e132) * warpAmp) * layerDepth_1));
            let transformed = (((flowUV - zoom_center) / vec2(layerZoom)) + zoom_center);
            // ── Idea: Droste fold crease. The border of this octave is the preimage of
            // the unit square: a rectangle of half-width 0.5/zoom around the zoom centre.
            // At zoom > 1 the photo's own integer edge falls off-screen, so the frame is
            // measured in screen space and stays nested in the tunnel. layerWindow fades it.
            let halfFrame = 0.5 / max(layerZoom, 0.25);
            let qFrame = abs(flowUV - zoom_center);
            let boxEdge = max(qFrame.x, qFrame.y) - halfFrame;
            let fold = exp(-abs(boxEdge) * 90.0) * layerWindow;
            creaseAcc = creaseAcc + fold;
            // ── Idea 10 (2026-12-07): inner-frame drop shadow. Each nested picture sits inside the frame of
            // the octave around it; lit from the upper left, the frame's top and left edges throw a soft
            // shadow onto the picture inside: inside this box but outside the same box slid down-right.
            let shadowOff = vec2<f32>(0.011, 0.014);
            let qShadow = abs(flowUV - shadowOff - zoom_center);
            let boxEdgeS = max(qShadow.x, qShadow.y) - halfFrame;
            let insideBox = 1.0 - smoothstep(-0.003, 0.003, boxEdge);
            let pastShadow = smoothstep(-0.008, 0.004, boxEdgeS);
            shadowAcc = shadowAcc + insideBox * pastShadow * layerWindow;
            // Depth at the unshifted copy, then a parallax slide of the colour taps.
            let uvFlat = ping_pong_v2_(transformed);
            let sampleDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uvFlat, 0.0).x;
            // ── Idea: octave parallax. Nearer depth in a more-zoomed octave slides farther.
            let par = (sampleDepth - 0.5) * 0.022 * layerPhase;
            let parV = vec2<f32>(par, -par * 0.35);
            // ── Idea (2026-11-30): plate misregistration. The picture slips off its frame.
            // The frame (boxEdge, above) stays on flowUV. Each octave has its own slip.
            let slipAng = f32(_e66) * 2.39996323;
            let slip = vec2<f32>(cos(slipAng), sin(slipAng)) * 0.012 * layerPhase;
            let _e142 = ping_pong_v2_(transformed + parV + slip);
            let _e146 = textureSampleLevel(readTexture, u_sampler, _e142, 0.0);
            let sampleColor = _e146.xyz;
            // ── Idea (2026-11-30): ink bleed. Just outside the frame, the octave's colour soaks out.
            let bleed = exp(-max(boxEdge, 0.0) * 22.0) * smoothstep(0.0, 0.01, boxEdge) * layerWindow;
            bleedAcc = bleedAcc + sampleColor * bleed;
            bleedW = bleedW + bleed;
            // 2026-11 Idea 2: zoom dispersion. Red and blue sample the layer at zoom * (1 -+ 0.018), the
            // chromatic fringe of a zoom lens, growing with the layer's own zoom.
            let uvTapR = ping_pong_v2_(((flowUV - zoom_center) / vec2(layerZoom * 0.982)) + zoom_center + parV + slip);
            let uvTapB = ping_pong_v2_(((flowUV - zoom_center) / vec2(layerZoom * 1.018)) + zoom_center + parV + slip);
            let tapR = textureSampleLevel(readTexture, u_sampler, uvTapR, 0.0).x;
            let tapB = textureSampleLevel(readTexture, u_sampler, uvTapB, 0.0).z;
            let density = exp((-(layerDepth_1) * 1.5));
            let weight = (density * (1.0 + (sampleDepth * 0.5)));
            let _e162 = accumulatedColor;
            accumulatedColor = (_e162 + (sampleColor * weight));
            // Idea 4: expanding annulus window. The layer owns a soft ring (radius 0.06 -> 0.90 in height units,
            // width 0.14, floor 0.05) that grows with its zoom phase, so the five octaves read as nested rings of one
            // tunnel instead of five full-frame cross-fades. The ring weights both which layer's colour wins at a
            // pixel (ringAcc/ringWeight) and how strongly the layered composite replaces the plain photo there.
            let ringR = length(toCenter * vec2<f32>(resolution.x / resolution.y, 1.0));
            let ringQ = (ringR - mix(0.06, 0.9, layerPhase)) / 0.14;
            let ringW = 0.05 + 0.95 * exp(-ringQ * ringQ);
            ringAcc = ringAcc + vec3<f32>(tapR, sampleColor.y, tapB) * density * layerWindow * ringW;
            ringWeight = ringWeight + density * layerWindow * ringW;
            ghostDensity = ghostDensity + density;
            let _e165 = accumulatedDepth;
            accumulatedDepth = (_e165 + (sampleDepth * weight));
            let _e168 = totalWeight;
            totalWeight = (_e168 + weight);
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
    // HEAD read extraBuffer[0] (engine layout: bass, 0..1) and used it raw as a UV offset times depth, so
    // a loud bass moved red and blue by up to a whole screen. Same audio value, scaled to a lens-like split.
    chroma = plasmaBuffer[0].x * 0.05;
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
    let _e234 = uv;
    let _e240 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (_e234 + vec2<f32>(ps.x, 0.0)), 0.0);
    let depthX = _e240.x;
    let _e244 = uv;
    let _e250 = textureSampleLevel(readDepthTexture, non_filtering_sampler, (_e244 + vec2<f32>(0.0, ps.y)), 0.0);
    let depthY = _e250.x;
    let depthGrad = length(vec2<f32>((depthX - baseDepth), (depthY - baseDepth)));
    let edgeGlow = ((exp((-(depthGrad) * 30.0)) * baseDepth) * 2.0);
    // 2026-11 Idea 1: the windowed layer composite (HEAD's baseColor, computed and never used) reaches the
    // picture, up to 55 %; the window average is ~0.5 for evenly staggered layers.
    let ghostColor = ringAcc / max(ringWeight, 0.0001);
    // Idea 4: presence is the ring-weighted window mass. Mean clamp(presence*2) over t=1..6 at defaults: HEAD ~0.94
    // (0.75..1.0, flat across the frame), here ~0.78 (0.63..0.92) with the rings carving the frame (stdL 0.14..0.29).
    let ghostPresence = ringWeight / max(ghostDensity, 0.0001) * 2.2;
    let layered = mix(chromaticColor, ghostColor, 0.55 * clamp(ghostPresence * 2.0, 0.0, 1.0));
    var finalColor = (layered + vec3<f32>(edgeGlow, (edgeGlow * 0.8), (edgeGlow * 0.6)));
    finalColor = finalColor * (1.0 - 0.38 * clamp(shadowAcc, 0.0, 1.0));
    let crease = clamp(creaseAcc * 1.1, 0.0, 1.0);
    finalColor = mix(finalColor, finalColor * vec3<f32>(0.2, 0.15, 0.11), crease * 0.7);
    finalColor = finalColor + vec3<f32>(0.9, 0.82, 0.64) * crease * crease * 0.22;
    let bleedCol = bleedAcc / max(bleedW, 0.0001);
    finalColor = mix(finalColor, bleedCol, clamp(bleedW, 0.0, 1.0) * 0.22);
    let fogDensity_1 = u.zoom_params.w;
    let _e273 = uv;
    let _e274 = reconstruct_normal(_e273, baseDepth);
    let viewDir = vec3<f32>(0.0, 0.0, 1.0);
    let viewDotNormal_1 = dot(viewDir, _e274);
    let _e281 = totalWeight;
    let normalizedWeight = (_e281 / f32(5));
    let _e284 = calculateVolumetricAlpha(0.5, fogDensity_1, viewDotNormal_1, normalizedWeight);
    let fog = exp(((-(baseDepth) * fogDensity_1) * 3.0));
    let fogColor = vec3<f32>(0.02, 0.05, 0.1);
    let outColor = mix(finalColor, fogColor, (1.0 - fog));
    var display = vec4<f32>(acesToneMap(max(outColor, vec3<f32>(0.0))), _e284);

    // ── Idea 9 (2026-12-07): monitor-feedback zoom trails (the C read) ──
    // A Droste tunnel's analogue ancestor is a camera pointed at its own monitor. Everything here flies out
    // of the zoom centre, so last frame's picture is read one zoom step closer to the centre and folded in:
    // each nested frame drags a short radial trail. Motion-masked against last frame at this pixel (with
    // both layer speeds at 0 the frame is static and nothing is fed back); valid history only (this shader's
    // alpha is always ~0.16..0.86, so a zero C and an opaque foreign picture are rejected outright); display
    // space; k = 0.35 → loop gain < 1.
    let pixC = vec2<i32>(gid.xy);
    let maxC = vec2<i32>(resolution) - vec2<i32>(1);
    let prevSame = textureLoad(dataTextureC, pixC, 0);
    let uvC = (vec2<f32>(gid.xy) + 0.5) / resolution;
    let inward = zoom_center + (uvC - zoom_center) / 1.02;
    let prevIn = textureLoad(dataTextureC, clamp(vec2<i32>(floor(inward * resolution)), vec2<i32>(0), maxC), 0);
    let trailValid = step(0.15, prevSame.a) * step(prevSame.a, 0.87) * step(0.15, prevIn.a) * step(prevIn.a, 0.87);
    let dPrev = abs(display.rgb - prevSame.rgb);
    let trailMotion = smoothstep(0.004, 0.04, max(dPrev.r, max(dPrev.g, dPrev.b)));
    display = vec4<f32>(mix(display.rgb, prevIn.rgb, 0.35 * trailMotion * trailValid), display.a);
    textureStore(writeTexture, vec2<u32>(gid.xy), display);
    textureStore(writeDepthTexture, vec2<u32>(gid.xy), vec4<f32>(baseDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, vec2<i32>(gid.xy), display);
    return;
}
