// ═══════════════════════════════════════════════════════════════════
//  Chroma Vortex
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, audio-driven,
//            spiral-sdf, multi-vortex, spectral-ramp, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-06-28, 2026-11-09, 2026-12-06, 2026-12-07
//  Ideas: counter-rotating third vortex (a dipole with the orbiter); rotation-phase hue (ramp follows iso-rotation contours); five-angle spectral fan (each channel integrates a band, hard RGB rims become a continuous spectrum); Kelvin-wave core wobble (m = 3 / 2, calmer with Center Stability). REPAIR: negative Twist (JSON -1..1) was clamped to 0; uv sampled at texel corners (whole pass-through picture was a 2x2 blur); vortex core dye streaks (C read: each core's tight coverage is held per texel and fades in real time, so a moving core leaves a dye streak along its path); low-pressure eye (each core darkens in a small eye)
//  A packing: A = state, not colour: (held core dye Q, frame clock = time mod 8 s, 0, tag -88.5 in (-89,-88]); C reads it back.
//             writeTexture = ACES display RGBA (alpha = vortex intensity) unchanged except the dye streak; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Twist, y=Spread, z=Radius, w=CenterBias

const TAU: f32 = 6.28318530717958647692;

fn rotate(v: vec2<f32>, angle: f32) -> vec2<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

fn rotateCS(v: vec2<f32>, c: f32, s: f32) -> vec2<f32> {
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

// One tap of the swirled picture: aspect-corrected offset v about `center`.
fn tapRGB(center: vec2<f32>, v: vec2<f32>, aspect: f32) -> vec3<f32> {
    let p = clamp(center + vec2<f32>(v.x / aspect, v.y), vec2<f32>(0.0), vec2<f32>(1.0));
    return textureSampleLevel(readTexture, u_sampler, p, 0.0).rgb;
}

fn hsv2rgb(hsv: vec3<f32>) -> vec3<f32> {
    let c = hsv.z * hsv.y;
    let h = hsv.x * 6.0;
    let x = c * (1.0 - abs(fract(h) * 2.0 - 1.0));
    var rgb = vec3<f32>(0.0);
    if (h < 1.0)      { rgb = vec3<f32>(c, x, 0.0); }
    else if (h < 2.0) { rgb = vec3<f32>(x, c, 0.0); }
    else if (h < 3.0) { rgb = vec3<f32>(0.0, c, x); }
    else if (h < 4.0) { rgb = vec3<f32>(0.0, x, c); }
    else if (h < 5.0) { rgb = vec3<f32>(x, 0.0, c); }
    else              { rgb = vec3<f32>(c, 0.0, x); }
    return rgb + vec3<f32>(hsv.z - c);
}

// ── Spiral SDF mask for vortex feathering ────────────────────────
fn sdSpiral(p: vec2<f32>, arms: f32, tightness: f32) -> f32 {
    let r = length(p);
    let a = atan2(p.y, p.x);
    let spiralTarget = arms * r * tightness;
    let seg = abs(fract((a + spiralTarget) / TAU) - 0.5) * TAU;
    return seg;
}

// ── Spectral color ramp for vortex tinting ───────────────────────
fn spectralRamp(t: f32) -> vec3<f32> {
    return hsv2rgb(vec3<f32>(fract(t), 0.85, 1.0));
}

// ─────────────────────────────────────────────────────────────────────────────
// ACES Tone Mapping
// ─────────────────────────────────────────────────────────────────────────────
fn aces_tonemap(color: vec3<f32>) -> vec3<f32> {
    let m1 = mat3x3<f32>(
        0.59719, 0.07600, 0.02840,
        0.35458, 0.90834, 0.13383,
        0.04823, 0.01566, 0.83777
    );
    let m2 = mat3x3<f32>(
        1.60475, -0.10208, -0.00327,
        -0.53108,  1.10813, -0.07276,
        -0.07367, -0.00605,  1.07602
    );
    let v = m1 * color;
    let a = v * (v + 0.0245786) - 0.000090537;
    let b = v * (0.983729 * v + 0.4329510) + 0.238081;
    return clamp(m2 * (a / b), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let coord = vec2<i32>(global_id.xy);
    let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
    let time = u.config.x;
    let mousePos = u.zoom_config.yz;
    let aspect = resolution.x / resolution.y;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Twist is -1..1 in the JSON: clamping it to 0..1 (HEAD) made the negative half a dead zone.
    let nParams = vec4<f32>(clamp(u.zoom_params.x, -1.0, 1.0),
                            clamp(u.zoom_params.y, 0.0, 1.0),
                            clamp(u.zoom_params.z, 0.0, 1.0),
                            clamp(u.zoom_params.w, 0.0, 1.0));
    let twist = nParams.x * TAU * 2.0 * (1.0 + bass * 0.2 + mids * 0.1);
    let spread = nParams.y * 0.1 * (1.0 + treble * 0.1);
    let radius = max(nParams.z, 0.01);
    let centerBias = nParams.w;
    // Idea 4: Kelvin-wave wobble amplitude. A stable core (Center Stability up) wobbles less; mids shake it.
    let wobAmp = mix(0.15, 0.035, centerBias) * (1.0 + mids * 0.8);

    // Base color for alpha preservation
    let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // Multi-vortex centers: mouse + an orbiting secondary center
    let c1 = mousePos;
    let c2 = vec2<f32>(0.5) + 0.35 * vec2<f32>(cos(time * 0.4 + bass * 2.0),
                                                 sin(time * 0.3 + mids * 2.0));
    // ── Idea 1: counter-rotating third vortex ──
    // Vortices come in dipoles: the orbiter gets an opposite-circulation
    // partner on the far side of the frame centre (point reflection of c2).
    let c3 = vec2<f32>(1.0) - c2;
    let centers = array<vec2<f32>, 3>(c1, c2, c3);
    let weights = array<f32, 3>(1.0, 0.6, 0.45);
    let circulation = array<f32, 3>(1.0, 1.0, -1.0);

    var accColor = vec3<f32>(0.0);
    var accWeight = 0.0;
    var totalFactor = 0.0;
    var accAngle = 0.0;
    var coreNow = 0.0;   // Idea 5: tight core coverage of the three vortices
    var eyeDark = 1.0;   // Idea 6: low-pressure eye

    for (var i = 0; i < 3; i = i + 1) {
        let center = centers[i];
        let diff = uv - center;
        let diffA = vec2<f32>(diff.x * aspect, diff.y);
        let circ = circulation[i];

        // ── Idea 4: Kelvin-wave core wobble ──
        // A vortex core is never a perfect circle: Kelvin waves (the Widnall instability) give
        // it an azimuthal m = 2, 3 wobble that travels with the circulation. The footprint
        // radius is scaled by it, so the swirl rim and the channel fringes ripple. Integer m,
        // so the atan2 cut leaves no seam; the rate is constant (no audio on time).
        let wobMode = select(2.0, 3.0, i == 0);
        let wob = 1.0 + wobAmp * sin(wobMode * atan2(diffA.y, diffA.x) + circ * time * 0.6 + f32(i) * 2.1);
        let dist = length(diffA) / wob;

        var factor = smoothstep(radius, 0.0, dist);
        let power = centerBias * 4.8 + 0.2;
        factor = pow(factor, power);

        let angleG = circ * factor * twist;
        let split = spread * factor * 10.0;   // HEAD's per-channel angle offset (R at -circ*split, B at +circ*split)
        let rotG = rotate(diffA, angleG);

        var col = vec3<f32>(0.0);
        if (split < 0.0006) {
            col = tapRGB(center, rotG, aspect);
        } else {
            // ── Idea 3: spectral fan ──
            // Three discrete taps are a digital stand-in for a prism. A dispersive element
            // spreads a continuum: R, G and B each integrate a band of angles. Five taps span
            // R..B; each channel takes its own triangular band (R: taps 0-1, G: 1-3, B: 3-4).
            // The half-span is 1.2x the HEAD offset, which puts every channel's centroid exactly
            // where HEAD's single tap sat, and at Split = 0 it collapses to HEAD. Taps are chained
            // by angle addition (one sin/cos pair for the step).
            let hs = circ * split * 0.6;
            let cs = cos(hs);
            let sn = sin(hs);
            let v2 = rotG;
            let v3 = rotateCS(v2, cs, sn);
            let v4 = rotateCS(v3, cs, sn);
            let v1 = rotateCS(v2, cs, -sn);
            let v0 = rotateCS(v1, cs, -sn);
            let t0 = tapRGB(center, v0, aspect);
            let t1 = tapRGB(center, v1, aspect);
            let t2 = tapRGB(center, v2, aspect);
            let t3 = tapRGB(center, v3, aspect);
            let t4 = tapRGB(center, v4, aspect);
            col = vec3<f32>(
                (t0.r + 0.5 * t1.r) / 1.5,
                (0.5 * t1.g + t2.g + 0.5 * t3.g) / 2.0,
                (0.5 * t3.b + t4.b) / 1.5
            );
        }

        let w = weights[i] * (0.3 + factor);
        accColor = accColor + col * w;
        accWeight = accWeight + w;
        accAngle = accAngle + angleG * w;   // Idea 2: the rotation actually applied here
        totalFactor = totalFactor + factor * weights[i];
        // Idea 5 / 6: core coverage (a quarter of the footprint) and the pressure-minimum eye.
        let core = smoothstep(radius * 0.25, 0.0, dist);
        coreNow = max(coreNow, core * weights[i]);
        eyeDark = eyeDark * (1.0 - 0.22 * weights[i] * exp(-dist * dist / (radius * radius * 0.006)));
    }

    // ── Idea 6: low-pressure eye ──
    // A vortex core is a pressure minimum: the free surface dimples and the eye reads darker.
    var color = accColor / max(accWeight, 1e-4) * eyeDark;

    // Spiral SDF mask overlaid across the frame
    let spiralCenter = (uv - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0);
    let spiralDist = sdSpiral(spiralCenter, 3.0 + centerBias * 5.0,
                              8.0 + twist * 0.5);
    let spiralMask = smoothstep(0.15, 0.0, spiralDist);

    // ── Idea 2: rotation-phase hue ──
    // The ramp that colours the swirl was keyed to depth (flat on most photos)
    // and intensity. Add the weighted rotation angle each pixel was actually
    // turned by, so the rainbow bands run along iso-rotation contours of the
    // swirl (and reverse hue direction inside the counter-rotating vortex).
    let rotPhase = accAngle / max(accWeight, 1e-4) / TAU;
    let ramp = spectralRamp(depth + totalFactor * 0.5 + time * 0.02 + rotPhase * 0.35);
    color = mix(color, color * ramp + ramp * 0.2, clamp(spiralMask * 0.5 + totalFactor * 0.3, 0.0, 1.0));

    // Alpha: preserve input transparency while blending vortex intensity
    let finalAlpha = mix(baseColor.a, 1.0, clamp(totalFactor * 0.7, 0.0, 1.0));

    // ── Idea 5: vortex core dye streaks (THE READ) ──
    // Flow visualisation injects dye at the vortex cores; a core that moves on leaves a streak of
    // dye along its path that slowly diffuses away. Each texel holds the core coverage it last saw
    // (A = state, not colour: Q, frame clock, 0, tag -88.5) and lets it fade in REAL time
    // (exp(-dt / 0.8 s), dt from the clock). Only the deficit Q - core (where a core has just
    // been) is drawn, as a spectral dye tint in display space after ACES; A never holds colour, so
    // a still frame cannot smear. Zero C / another effect's C (tag outside (-89,-88]) / a stale
    // clock read as "no dye": frame 1 is HEAD, no fade-in. Gain < 1: bounded.
    let prevQ = textureLoad(dataTextureC, coord, 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtQ = fract((time - prevQ.g) / 8.0) * 8.0;
    let qOk = prevQ.a <= -88.0 && prevQ.a > -89.0 && dtQ <= 0.5;
    let qHeld = max(coreNow, select(0.0, clamp(prevQ.r, 0.0, 1.0), qOk) * exp(-dtQ / 0.8));
    let dye = smoothstep(0.03, 0.4, qHeld - coreNow);
    let dyeCol = spectralRamp(time * 0.05 + qHeld * 0.6);
    let shown = mix(aces_tonemap(color), dyeCol * 0.9 + vec3<f32>(0.08), dye * 0.7);

    textureStore(writeTexture, coord, vec4<f32>(shown, finalAlpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0, 0, 1));
    textureStore(dataTextureA, coord, vec4<f32>(qHeld, clockNow, 0.0, -88.5));
}
