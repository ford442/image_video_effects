// ═══════════════════════════════════════════════════════════════════
//  Particle Dreams RGBA
//  Category: artistic
//  Features: rgba, alpha-trails, temporal-feedback, mouse-attraction, audio-reactive
//  Upgraded: 2026-06-28, 2026-11-01, 2026-12-07
//  By: Codex
//  Ideas (2026-11): zoom-layer ghosts reach the picture with a birth/death window (the layered colour was computed and never used); per-layer hue shift (slider z, saved as Color Shift, was multiplied by zero); depth-parallax zoom; dream motes (sparse glowing particles on a log-polar grid drift outward with the tunnel, growing as they fly); warp comet tails (C read: each mote's glow, kept in A.a, is read one 60 fps step back along its own outward flight and held with a warming per-channel lag)
//  A packing: A.rgb = ACES display colour without the comet tails (writeTexture adds them); A.a = -38 - held mote glow (0..1),
//             band (-39,-38] = this shader's history (zero C / other effects read as no glow). writeTexture alpha = volumetric alpha.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: 4 user params mapped 0..1

fn hueRotate(color: vec3<f32>, angle: f32) -> vec3<f32> {
    let k = vec3<f32>(0.57735, 0.57735, 0.57735);
    let cosA = cos(angle);
    let sinA = sin(angle);
    return color * cosA + cross(k, color) * sinA + k * dot(k, color) * (1.0 - cosA);
}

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
    var ghostAcc: vec3<f32> = vec3(0.0);
    var ghostWeight: f32 = 0.0;
    var ghostDensity: f32 = 0.0;
    var i: i32 = 0;
    var chroma: f32;

    let _e4 = u.config.z;
    let _e8 = u.config.w;
    resolution = vec2<f32>(_e4, _e8);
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
            let colorShift = u.zoom_params.z; // Consume dead slider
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
            // 2026-11 Idea 3: depth-parallax zoom. This file's fog grows with depth (larger = farther),
            // so nearer content (smaller depth) zooms up to 25 % faster than far content.
            let parallaxDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, ping_pong_v2_(flowUV), 0.0).x;
            let parallaxZoom = layerZoom * (1.0 + 0.25 * (1.0 - parallaxDepth));
            let transformed = (((flowUV - zoom_center) / vec2(parallaxZoom)) + zoom_center);
            let _e142 = ping_pong_v2_(transformed);
            let _e146 = textureSampleLevel(readTexture, u_sampler, _e142, 0.0);
            let sampleColor = _e146.xyz;
            let _e151 = textureSampleLevel(readDepthTexture, non_filtering_sampler, _e142, 0.0);
            let sampleDepth = _e151.x;
            let density = exp((-(layerDepth_1) * 1.5));
            let weight = (density * (1.0 + (sampleDepth * 0.5)));
            let _e162 = accumulatedColor;
            accumulatedColor = (_e162 + (sampleColor * weight));
            // 2026-11 Idea 2: per-layer hue shift — slider z (saved as Color Shift) rotates each layer's
            // colour by z * layerDepth * pi, so the tunnel's depth reads as a spectrum.
            // 2026-11 Idea 1: birth/death window — each layer fades in and out over its zoom cycle
            // (sin^2 of the cycle phase) instead of snapping back from zoom 5 to 1.
            let layerPhase = fract(zoom_time * layerSpeed);
            let layerWindow = sin(3.14159265 * layerPhase) * sin(3.14159265 * layerPhase);
            let ghostLayer = max(hueRotate(sampleColor, colorShift * layerDepth_1 * 3.14159265), vec3<f32>(0.0));
            ghostAcc = ghostAcc + ghostLayer * density * layerWindow;
            ghostWeight = ghostWeight + density * layerWindow;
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
    // HEAD read extraBuffer[0] (engine layout: bass, 0..1) and used it raw as a UV offset times
    // depth, so a loud bass moved red and blue by up to a whole screen. Same audio value from
    // plasmaBuffer, scaled to a lens-like split.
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
    // 2026-11 Idea 1: the layered zoom colour (baseColor in HEAD) was computed and never used, so the
    // five layers only fed depth. Hue-shifted layer ghosts now reach the picture, at up to 40 %,
    // scaled by how much of the layer stack is inside its birth/death window.
    let ghostColor = ghostAcc / max(ghostWeight, 0.0001);
    let ghostPresence = ghostWeight / max(ghostDensity, 0.0001);
    let layered = mix(chromaticColor, ghostColor, 0.4 * ghostPresence);
    let finalColor = (layered + vec3<f32>(edgeGlow, (edgeGlow * 0.8), (edgeGlow * 0.6)));

    // Evaluate Color Shift parameter
    let color_shift_eval = u.zoom_params.z;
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
    var outColor = mix(finalColor, fogColor, (1.0 - fog));

    // ── Idea 4 (2026-12-07): dream motes ──────────────────────────────────
    // The effect is called Particle Dreams but had no particles. Sparse glowing motes sit on a
    // log-polar grid around the zoom centre (aspect-corrected); the grid's radial coordinate scrolls
    // at the tunnel's pace, so each mote flies outward, speeding up and growing as it goes (equal
    // steps in log r), in front of the fog. One hash + one exp per pixel; hue follows Color Shift.
    let ar = resolution.x / max(resolution.y, 1.0);
    let fromC = (uv - zoom_center) * vec2<f32>(ar, 1.0);
    let rr = max(length(fromC), 1e-4);
    let flight = 0.25 + 0.6 * 0.5 * (u.zoom_params.x + u.zoom_params.y);   // d(log r)/dt
    let lp = vec2<f32>((log(rr) - time * flight) * 7.0, (atan2(fromC.y, fromC.x) / 6.2831853 + 0.5) * 44.0);
    let mc = floor(lp);
    let mh = hash21_(mc + vec2<f32>(7.0, 113.0));
    let mpos = mc + 0.3 + 0.4 * vec2<f32>(fract(mh * 37.1), fract(mh * 91.7));
    let md = lp - mpos;
    let moteGlow = step(0.86, mh) * exp(-dot(md, md) * 22.0) * smoothstep(0.03, 0.12, rr);
    let moteHue = hueRotate(vec3<f32>(1.0, 0.82, 0.55), color_shift_eval * 3.14159265 + mh * 9.0);
    outColor = outColor + max(moteHue, vec3<f32>(0.0)) * moteGlow * 0.9;
    let display = acesToneMap(max(outColor, vec3<f32>(0.0)));

    // ── Idea 5 (2026-12-07): warp comet tails (THE READ, §12.9 I per-channel lag) ──
    // A mote racing out of the tunnel leaves a short comet tail. Last frame's held mote glow is
    // read from A.a where this pixel's mote sat one 60 fps step earlier: one flight step INWARD,
    // c + (uv - c) * exp(-flight / 60) (clamped). It is held x0.88 per frame with max(), and only
    // the deficit (held - now) is drawn, so a mote never brightens itself; the tail warms from
    // white-gold to amber as it fades. Only the mote field has history: the photo and the zoom
    // layers never trail, so a still image stays sharp. Zero C or another effect's C (a outside
    // (-39, -38]) reads as no glow; gain < 1, so the field is bounded.
    let uvPrev = zoom_center + (uv - zoom_center) * exp(-flight / 60.0);
    let pcoord = clamp(vec2<i32>(floor(uvPrev * resolution)), vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1));
    let prevA = textureLoad(dataTextureC, pcoord, 0).a;
    let prevGlow = select(0.0, -prevA - 38.0, prevA <= -38.0 && prevA > -39.0);
    let heldGlow = max(moteGlow, min(prevGlow, 1.0) * 0.88);
    // The tail is drawn only behind a live mote of this pixel's own log-polar cell (inward of it,
    // within its width), so at low frame rates, where a mote jumps further than one 60 fps step,
    // its older positions do not linger as a dotted line across the tunnel.
    let tailMask = step(0.86, mh) * (1.0 - smoothstep(-0.05, 0.05, md.x)) * exp(-md.y * md.y * 22.0);
    let tail = (heldGlow - moteGlow) * tailMask;
    let tailCol = vec3<f32>(1.0, 0.86, 0.62) * mix(vec3<f32>(0.55, 0.45, 0.3), vec3<f32>(1.0), tail);
    let shown = min(display + tailCol * tail * 1.3, vec3<f32>(1.0));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(display, -38.0 - min(heldGlow, 1.0) * 0.999));
    textureStore(writeTexture, vec2<u32>(gid.xy), vec4<f32>(shown, _e284));
    textureStore(writeDepthTexture, vec2<u32>(gid.xy), vec4<f32>(baseDepth, 0.0, 0.0, 0.0));
    return;
}
