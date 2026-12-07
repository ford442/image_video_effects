// ═══════════════════════════════════════════════════════════════════
//  Pixel Tornado
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-05, 2026-11-21, 2026-12-06, 2026-12-07
//  Ideas: tangential motion blur along the swirl arc; debris wall at the funnel radius; calm eye; hook echo; updraft shear; suction vortices orbiting the eye wall (Turbulence slider); translation asymmetry (fast side right of a meandering heading). REPAIR: texel-centre uv (the whole pass-through picture was a 2x2 blur); debris / hook spin rates no longer multiply absolute time by the Strength slider; debris dust pall (C read: dust the debris wall flings stays aloft and settles in real time, drawn as the held-minus-now deficit); funnel translation lag (C read: the eye eases to the pointer, 0.25 s)
//  A packing: A = state, not colour: (held debris dust D, eye.x, eye.y, -86 - 0.99*fract(t/8) = band tag + frame clock);
//             C reads it back (D per texel, eye from texel (0,0)). writeTexture = ACES display RGBA, unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════
//  A pixel-level tornado vortex. Each pixel is displaced by a
//  combined translational + rotational field whose eye tracks the
//  mouse. Bass energy widens the funnel; treble adds turbulent
//  jitter to individual pixels. Click ripples send shockwaves.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Strength, y=FunnelWidth, z=TurbulenceScale, w=InwardPull

const TAU: f32 = 6.28318530717958647;

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn noise2(p: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(
        fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453),
        fract(sin(dot(p, vec2<f32>(269.5, 183.3))) * 17843.1234)
    ) * 2.0 - 1.0;
}

fn fbmVel(p: vec2<f32>) -> vec2<f32> {
    var v = vec2<f32>(0.0);
    var amp = 0.5;
    var freq = 1.0;
    for (var i = 0; i < 4; i++) {
        v += noise2(p * freq) * amp;
        freq *= 2.1;
        amp  *= 0.5;
    }
    return v;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn rot2(v: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims  = u.config.zw;
    if (f32(gid.x) >= dims.x || f32(gid.y) >= dims.y) { return; }

    let uv    = (vec2<f32>(gid.xy) + 0.5) / dims;
    let coord = vec2<i32>(gid.xy);
    let time  = u.config.x;
    let aspectV = vec2<f32>(dims.x / dims.y, 1.0);

    // Audio (canonical source; HEAD read the same values from extraBuffer[0]/[2])
    let bass    = plasmaBuffer[0].x;
    let treble  = plasmaBuffer[0].z;

    // Params
    let strength     = mix(0.0, 0.25, u.zoom_params.x);
    let funnelWidth  = mix(0.05, 0.6, u.zoom_params.y) * (1.0 + bass * 0.8);
    let turbScale    = mix(1.0, 6.0,  u.zoom_params.z);
    let inwardPull   = mix(0.0, 1.0,  u.zoom_params.w);

    // ── Idea 9: funnel translation lag (C read of texel (0,0)) ───────
    // A real funnel has mass and ground friction: it cannot jump to the pointer. Every
    // texel stores the eye it used (A.gb) and a frame clock in A.a (band (-87,-86]); all
    // texels read texel (0,0), so the eye is one shared state. It eases toward the
    // pointer with τ 0.25 s in REAL time (dt from the clock). Zero / foreign / stale C
    // starts the eye at the pointer: no glide on the first frame.
    let clockF = fract(time / 8.0);
    let tagNow = -86.0 - 0.99 * clockF;
    let st0    = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let ok0    = st0.a <= -86.0 && st0.a > -87.0;
    let dt0    = fract(clockF - (-86.0 - st0.a) / 0.99) * 8.0;
    let eyeTarget = u.zoom_config.yz;
    let eyeOk  = ok0 && dt0 <= 0.5 && all(st0.gb >= vec2<f32>(0.0)) && all(st0.gb <= vec2<f32>(1.0));
    // Eye position tracks mouse; distances are aspect-correct (round funnel)
    let eye = select(eyeTarget, mix(st0.gb, eyeTarget, 1.0 - exp(-dt0 / 0.25)), eyeOk);
    let delta = (uv - eye) * aspectV;
    let dist  = length(delta);
    let angle = atan2(delta.y, delta.x);

    // Tornado profile: spiral inward more strongly near centre
    let profile  = exp(-dist * dist / (funnelWidth * funnelWidth));
    let twist    = strength * profile / (dist + 0.02);

    // ── Idea 7: translation asymmetry ────────────────────────────────
    // A tornado travels, so the wind is the spin plus the storm motion: strongest
    // where the swirl's tangent points along the heading (the right-hand side of the
    // track), weakest opposite. Heading meanders slowly; the factor averages ~1, so
    // the Strength slider keeps its meaning. UV y points down, and the picture spins
    // counter-clockwise on screen, whose tangent at screen angle a is a - pi/2.
    let heading  = -0.6 + 0.35 * sin(time * 0.13);
    let fastSide = 0.5 + 0.5 * cos(angle - (heading + 1.5707963));
    let twistA   = twist * mix(0.62, 1.38, fastSide);

    // Idea 3: calm eye — a clear, still disc inside the core.
    let eyeR = max(funnelWidth * 0.18, 0.02);
    let calm = 1.0 - smoothstep(eyeR * 0.55, eyeR, dist);

    // Rotational displacement. HEAD used twist * (1 + 0.5 * time), which winds
    // without bound and shreds into noise within a minute; the gusting phase
    // below stays between 1x and 2.5x twist forever.
    let gust     = 1.75 + 0.75 * sin(time * 0.45);
    let rotAngle = twistA * gust * (1.0 - calm);

    // Inward displacement
    let inward   = delta / max(dist, 1e-4) * (-inwardPull * profile * strength * 0.5) * (1.0 - calm);

    // Turbulent micro-jitter driven by treble
    let turbUV = uv * turbScale + vec2<f32>(fract(time * 0.1) * 17.0, fract(time * 0.07) * 13.0);
    let turb   = fbmVel(turbUV) * treble * 0.015 * (1.0 - calm);

    // Click ripple shockwaves
    var rippleOff = vec2<f32>(0.0);
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i++) {
        let rip  = u.ripples[i];
        let age  = time - rip.z;
        if (age >= 0.0 && age < 1.5) {
            let rVec  = (uv - rip.xy) * aspectV;
            let rDist = length(rVec);
            let wave  = sin((rDist - age * 0.4) * 40.0) * exp(-age * 3.0) * exp(-rDist * 8.0);
            let dir   = rVec / max(rDist, 1e-4);
            rippleOff += dir / aspectV * wave * 0.02;
        }
    }

    // Idea 1: tangential motion blur — taps trail back along the swirl arc,
    // longer where the funnel spins faster, so rotation reads as speed.
    // ── Idea: updraft shear ──────────────────────────────────────────
    // Inward Pull is the intake. Its vertical part lifts the picture;
    // the calm eye stays still. UV y grows downward, so up is negative.
    let lift = vec2<f32>(0.0, -profile * inwardPull * strength * 0.55) * (1.0 - calm);
    let blurArc = clamp(twistA * 0.15, 0.0, 0.4) * (1.0 - calm);

    // ── Idea 6: suction vortices ─────────────────────────────────────
    // Strong tornadoes are multiple-vortex: the shear layer at the eye wall rolls up into
    // a few small, intense suction vortices that orbit the core in the funnel's own sense.
    // Each is a Gaussian-cored extra spin of the sampling vector, applied before the main
    // rotation, and each lifts a little dust (the same pale, desaturated look as the debris
    // wall) because that is how they show up. Strength comes from the Turbulence slider (it
    // only moved the treble jitter, which is zero in silence) scaled by Strength.
    let satAmp = u.zoom_params.z * (0.5 + u.zoom_params.x) * 4.0;
    let satRs  = max(funnelWidth * 0.20, 0.012);
    var dS = delta;
    var satDust = 0.0;
    for (var j = 0; j < 3; j++) {
        let fj    = f32(j);
        let orbR  = max(eyeR * 1.8, funnelWidth * 0.42) * (1.0 + 0.16 * sin(fj * 2.1 + 0.8));
        let ph    = fj * 2.0943951 + 0.6 * sin(fj * 1.7) - time * (0.55 + 0.13 * fj);
        let cj    = orbR * vec2<f32>(cos(ph), sin(ph));
        let dj    = delta - cj;
        let gj    = exp(-dot(dj, dj) / (satRs * satRs)) * (1.0 - 0.8 * calm);
        dS += rot2(dj, satAmp * gj) - dj;
        satDust += gj * gj;
    }

    var acc = vec4<f32>(0.0);
    var sampleUV = uv;
    for (var k = 0; k < 5; k++) {
        let a = rotAngle - blurArc * f32(k) * 0.25;
        let tapUV = clamp(eye + (rot2(dS, a) + inward) / aspectV + turb + rippleOff + lift, vec2<f32>(0.0), vec2<f32>(1.0));
        if (k == 0) { sampleUV = tapUV; }
        acc += textureSampleLevel(readTexture, u_sampler, tapUV, 0.0) * (1.0 - 0.12 * f32(k));
    }
    let col = acc / (5.0 - 0.12 * 10.0);

    // Tint toward cyan/magenta near eye based on rotation direction
    // (smooth in angle — HEAD's fract() put a rotating seam through the funnel).
    let tintAngle = 0.5 + 0.5 * sin(angle + time * 0.3);
    let tint = mix(
        vec3<f32>(0.8, 1.0, 1.1),
        vec3<f32>(1.1, 0.85, 1.0),
        tintAngle
    );
    let tintStr = profile * 0.25 * (1.0 + bass) * (1.0 - calm);
    var finalRGB = mix(col.rgb, col.rgb * tint, tintStr);

    // Idea 2: debris wall — brightened, desaturated chunks of image pulled in
    // from further out, piled in an annulus at the funnel radius and spinning.
    let funnelR = funnelWidth * 0.75;
    let wallW   = max(funnelWidth * 0.2, 0.01);
    let wd      = (dist - funnelR) / wallW;
    let wall    = exp(-wd * wd) * u.zoom_params.x;
    let spin    = fract(angle / TAU + time * 0.125);
    let chunk   = hash(vec2<f32>(floor(spin * 64.0), floor(dist / wallW * 3.0)));
    let chunkMask = smoothstep(0.4, 0.6, chunk);
    // ── Idea: hook echo ──────────────────────────────────────────────
    // One log-spiral arm on the annulus the debris already occupies.
    let hookArg = angle / TAU - log(max(dist, 0.02)) * 0.45 + time * 0.165;
    let hookPhase = fract(hookArg);
    let hook = smoothstep(0.02, 0.08, hookPhase) * (1.0 - smoothstep(0.16, 0.28, hookPhase));
    let debrisMask = clamp(chunkMask * 0.65 + hook * 0.9, 0.0, 1.0);
    let debrisUV = clamp(eye + rot2(delta * 1.3, rotAngle * 1.2 + 0.4) / aspectV, vec2<f32>(0.0), vec2<f32>(1.0));
    let debrisSrc = textureSampleLevel(readTexture, u_sampler, debrisUV, 0.0).rgb;
    let dLum = dot(debrisSrc, vec3<f32>(0.299, 0.587, 0.114));
    let debris = mix(vec3<f32>(dLum), debrisSrc, 0.35) * 1.3 + vec3<f32>(0.06);
    finalRGB = mix(finalRGB, debris, clamp(wall * debrisMask, 0.0, 1.0));
    // Idea 6 (cont.): dust lifted in each suction vortex core, taken from the spun sample.
    let satLum = dot(finalRGB, vec3<f32>(0.299, 0.587, 0.114));
    let satCol = mix(vec3<f32>(satLum), finalRGB, 0.45) * 1.22 + vec3<f32>(0.04);
    finalRGB = mix(finalRGB, satCol, clamp(satDust * 0.9 * min(satAmp, 1.0), 0.0, 0.7));

    let display = aces(max(finalRGB, vec3<f32>(0.0)));

    // ── Idea 8: debris dust pall (THE READ) ──────────────────────────
    // The debris the wall flings stays aloft as dust after the chunk (or the whole funnel)
    // has moved on, and settles over about half a second. D = held debris coverage, per
    // texel, in A.r: D = max(now, D_prev·exp(-dt/0.5 s)) in real time. Only the deficit
    // (D − now) draws: a pale brown dust veil in display space, after ACES — the spinning
    // chunks and the hook drag short dust tails, a moving funnel leaves a settling damage
    // path. A resting wall adds nothing; zero / foreign C (tag outside (-87,-86]) or a
    // stale clock reads as no dust: frame 1 is HEAD. Gain < 1: bounded.
    let dustNow = clamp(wall * debrisMask, 0.0, 1.0);
    let stP     = textureLoad(dataTextureC, coord, 0);
    let okP     = stP.a <= -86.0 && stP.a > -87.0;
    let dtP     = fract(clockF - (-86.0 - stP.a) / 0.99) * 8.0;
    let dustPrev = select(0.0, clamp(stP.r, 0.0, 1.0) * exp(-dtP / 0.5), okP && dtP <= 0.5);
    let dustHeld = max(dustNow, dustPrev);
    let dustK    = smoothstep(0.02, 0.45, dustHeld - dustNow);
    let dLumD    = dot(display, vec3<f32>(0.299, 0.587, 0.114));
    let dustCol  = vec3<f32>(0.62, 0.53, 0.42) * (0.6 + 0.5 * dLumD);
    let shown    = mix(display, dustCol, dustK * 0.65);

    // Semantic alpha: source coverage plus funnel and debris density
    let alpha = clamp(col.a + profile * 0.2 + wall * debrisMask * 0.15, 0.0, 1.0);

    // Depth: scene depth carried along the swirl, debris lifted slightly forward
    let sceneDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, sampleUV, 0.0).r;
    let depth = clamp(sceneDepth + wall * debrisMask * 0.1, 0.0, 1.0);

    let outColor = vec4<f32>(shown, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 1.0));
    // A carries the dust + eye state (Ideas 8, 9), not colour: nothing but this shader reads it.
    textureStore(dataTextureA, coord, vec4<f32>(dustHeld, eye, tagNow));
}
