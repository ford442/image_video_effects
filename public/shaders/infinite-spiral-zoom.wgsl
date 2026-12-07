// ═══════════════════════════════════════════════════════════════════════════════
//  Möbius–Droste Infinite Spiral
//  Category: interactive-mouse
//  Features: mouse-driven, click-reactive, audio-reactive, temporal, chromatic, depth-aware
//  Complexity: Very High
//  Upgraded: 2026-10-27, 2026-12-07
//  Ideas: Droste frame on the log wrap; zoom trail loaded upstream along the radius;
//         (2026-12-07) moulded frame bevel lit from the top-left (outer lip catches light on one
//         side of each ring, inner lip on the other); pole star at the vanishing point whose
//         spikes number the symmetry folds, treble lifts it, ACES rolls it off
//  A packing: pre-ACES colour (positive, bounded; HEAD stored a soft-ceiled display colour).
//             writeTexture is the ACES display colour. History is an exact load of the pre-ACES colour.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn cmul(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(a.x*b.x - a.y*b.y, a.x*b.y + a.y*b.x);
}

fn cdiv(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let d = max(dot(b, b), 0.000001);
    return vec2<f32>((a.x*b.x + a.y*b.y)/d, (a.y*b.x - a.x*b.y)/d);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + vec3<f32>(0.03))) / (x * (2.43 * x + vec3<f32>(0.59)) + vec3<f32>(0.14)), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mobius(z: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>, d: vec2<f32>) -> vec2<f32> {
    return cdiv(cmul(a, z) + b, cmul(c, z) + d);
}

// phase = time * zoomRate + bounded audio offset. The slider twist rides the whole log coordinate
// (it is what makes the arms rotate as the zoom runs); the mids twist rides log(r) only, so a
// change in mids bends the arms without re-phasing them by mids * time.
fn logPolarUV(z: vec2<f32>, phase: f32, twist: f32, midsTwist: f32, branches: f32) -> vec2<f32> {
    let r = length(z);
    if (r < 0.0001) { return vec2<f32>(0.5); }
    let logR = log(r);
    var u_c = logR - phase;
    var v_c = atan2(z.y, z.x) / 6.28318;
    v_c += u_c * twist * 0.15 + logR * midsTwist * 0.15;
    return fract(vec2<f32>(u_c, v_c * branches));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let uv     = (vec2<f32>(global_id.xy) + 0.5) / resolution;
    let time   = u.config.x;
    let aspect = resolution.x / resolution.y;
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let depth  = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // The app parks the pointer at (-1,-1) when it leaves the canvas: treat that as "no pointer"
    // (centre), not as the top-left corner. The HEAD spring lived in extraBuffer[133..139], which
    // the engine rewrites with zeros every frame, so it never ran; the pointer is used directly.
    let pointerOn = u.zoom_config.y >= 0.0 && u.zoom_config.z >= 0.0;
    let mouse = select(vec2<f32>(0.5), clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0)), pointerOn);
    let thetaState = time * 0.4 + bass * 0.8;

    let zoomSpeed  = (u.zoom_params.x - 0.5) * 4.0;
    // Constant rate on absolute time plus a bounded bass push (HEAD multiplied time by 1 + bass * 0.2).
    let zoomPhase  = time * zoomSpeed + bass * 0.25 * sign(zoomSpeed);
    let mobStrength= mix(0.0, 0.8, u.zoom_params.y) * (1.0 + mids * 0.15);
    let branches   = floor(u.zoom_params.z * 5.0) + 1.0;
    let chromatic  = u.zoom_params.w * 0.08 + treble * 0.03;

    var p = (uv - mouse) * vec2<f32>(aspect, 1.0);

    var clickTwist = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let delta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
            let radius = length(delta);
            clickTwist += sin(radius * 45.0 - age * 12.0) * exp(-radius * 6.0 - age * 1.5) * 0.45;
        }
    }

    // ── Idea: zoom trail — last frame is read upstream along the radial zoom, not this texel.
    let radial = p / max(length(p), 0.0001);
    let hop = radial * sign(zoomSpeed) * (1.5 + abs(zoomSpeed) * 2.0);
    let histMax = vec2<i32>(resolution) - vec2<i32>(1);
    let histCoord = clamp(vec2<i32>(vec2<f32>(global_id.xy) - hop), vec2<i32>(0), histMax);
    let prev = textureLoad(dataTextureC, histCoord, 0);
    let theta = thetaState + clamp(clickTwist, -0.8, 0.8);

    let bVec  = mobStrength * vec2<f32>(cos(theta), sin(theta));
    let cVec  = mobStrength * vec2<f32>(cos(-theta), sin(-theta));
    p = mobius(p, vec2<f32>(1.0, 0.0), bVec, cVec, vec2<f32>(1.0, 0.0));

    let twist  = -0.45;            // HEAD: (mids - 0.5) * 1.5 + 0.3 at mids = 0; the mids part is midsTwist
    let midsTwist = mids * 1.5;
    let uvBase = logPolarUV(p, zoomPhase, twist, midsTwist, branches);
    // Dead bins: plasmaBuffer[1..] is never uploaded. Treble still ticks the branch seams.
    let fftVoice = clamp(plasmaBuffer[0].z, 0.0, 1.0) * (0.5 + 0.5 * sin(uvBase.y * 18.0));

    // Depth-scaled chromatic aberration
    let depthChroma = chromatic * (1.0 + depth * 0.5);
    let dtheta = depthChroma;
    let bR = (mobStrength + depthChroma * 0.1) * vec2<f32>(cos(theta + dtheta), sin(theta + dtheta));
    let cR = (mobStrength + depthChroma * 0.1) * vec2<f32>(cos(-theta - dtheta), sin(-theta - dtheta));
    var pR = (uv - mouse) * vec2<f32>(aspect, 1.0);
    pR = mobius(pR, vec2<f32>(1.0, 0.0), bR, cR, vec2<f32>(1.0, 0.0));
    let uvR = logPolarUV(pR, zoomPhase, twist, midsTwist, branches);

    let bB = (mobStrength - depthChroma * 0.1) * vec2<f32>(cos(theta - dtheta), sin(theta - dtheta));
    let cB = (mobStrength - depthChroma * 0.1) * vec2<f32>(cos(-theta + dtheta), sin(-theta + dtheta));
    var pB = (uv - mouse) * vec2<f32>(aspect, 1.0);
    pB = mobius(pB, vec2<f32>(1.0, 0.0), bB, cB, vec2<f32>(1.0, 0.0));
    let uvB = logPolarUV(pB, zoomPhase, twist, midsTwist, branches);

    let sR  = textureSampleLevel(readTexture, u_sampler, uvR,   0.0);
    let sG  = textureSampleLevel(readTexture, u_sampler, uvBase, 0.0);
    let sB2 = textureSampleLevel(readTexture, u_sampler, uvB,   0.0);
    var color = vec3<f32>(sR.r, sG.g, sB2.b);

    // Temporal trail persistence
    let prevCol = prev.rgb;
    color = mix(color, prevCol * 0.9, 0.04 + bass * 0.015);
    // ── Idea: Droste frame where the log-radius fractional part wraps.
    let fxw = fract(uvBase.x);
    let frameBand = (1.0 - smoothstep(0.0, 0.045, fxw)) + smoothstep(0.955, 1.0, fxw);
    color = mix(color, color * 0.18, clamp(frameBand, 0.0, 1.0));

    // ── Idea (2026-12-07): moulded frame bevel. The dark band is the frame's recess; a lit lip
    // hugs each side of it. The outer lip (larger radius, fxw just above the band) faces away from
    // the centre, so it catches a top-left key light where the ring's outward normal points at
    // it; the inner lip faces the centre and catches it on the opposite side of the ring.
    let rP = max(length(p), 0.0001);
    let ringN = p / rP;
    let keyLight = normalize(vec2<f32>(-0.55, -0.83));   // uv y is down: this is up and to the left
    let facing = dot(ringN, keyLight);
    let lipOuter = smoothstep(0.045, 0.062, fxw) * (1.0 - smoothstep(0.062, 0.095, fxw));
    let fwi = 1.0 - fxw;   // distance below the wrap line (inner side)
    let lipInner = smoothstep(0.045, 0.062, fwi) * (1.0 - smoothstep(0.062, 0.095, fwi));
    let bevel = lipOuter * max(facing, 0.0) + lipInner * max(-facing, 0.0);
    color = color + vec3<f32>(1.0, 0.93, 0.80) * bevel * 0.45;

    // Tile-seam edge glow
    let fx = fract(uvBase.x * 8.0);
    let fy = fract(uvBase.y * 8.0);
    let edgeGlow = smoothstep(0.48, 0.5, fx) * smoothstep(0.48, 0.5, fy) * 0.3 * (treble + fftVoice * 0.5);

    // ── Idea (2026-12-07): pole star. The log map sends the vanishing point to p = 0; a soft HDR
    // core sits there and its spikes number the symmetry folds (cos(2 * branches * angle) has
    // 2 * branches lobes and no seam because branches is an integer). Treble lifts it.
    let ang = atan2(p.y, p.x);
    let spikes = pow(abs(cos(ang * branches)), 18.0) * exp(-rP * 9.0);
    let core = exp(-rP * 38.0);
    let star = (core * 0.9 + spikes * 0.5) * (0.55 + 0.9 * clamp(treble, 0.0, 1.0));
    let hdr = max(color + vec3<f32>(0.6, 0.3, 1.0) * edgeGlow + vec3<f32>(1.0, 0.9, 0.75) * star, vec3<f32>(0.0));
    let shown = aces(hdr);

    let luma = dot(shown, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(luma * 0.8 + edgeGlow + bass * 0.05, 0.0, 1.0);

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(shown, alpha));
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(hdr, alpha));
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
