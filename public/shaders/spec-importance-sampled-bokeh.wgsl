// ═══════════════════════════════════════════════════════════════════
//  spec-importance-sampled-bokeh
//  Category: advanced-hybrid
//  Features: importance-sampling, bokeh, HDR, depth-aware, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-21, 2026-12-06, 2026-12-07
//  Ideas: cat's eye; Airy disc (§12.2F); 7-blade rounded iris; spherical-aberration rim in front of the focal plane (depth-signed). REPAIR: Airy J1 series diverged past x ~ 3.2 (rim weight 0.52 vs true 0.017, A&S 9.4.4 / 9.4.6 now); dead focus spring in extraBuffer[133..138] removed (picture identical); dead plasmaBuffer[region + 1] voice replaced by per-column FFT bands; focus-motor slew (C read: the focus point eases to the pointer and the focal depth slews to the depth under it, in real time); longitudinal-colour bokeh fringing (magenta rims on discs in front of the focal plane, green behind)
//  A packing: A = lens focus state, not colour: (focus point xy, focal depth, tag -82 - 0.99*fract(time/8) = band (-83,-82] + clock);
//             C reads it back (Idea 5). writeTexture = ACES display RGB + importance alpha (unchanged); depth unchanged
//  Chunks From: chunk-library (hash22)
//  Created: 2026-04-18
//  By: Agent 3C — Spectral Computation Pioneer
// ═══════════════════════════════════════════════════════════════════
//  Importance-Sampled Bokeh Blur
//  Bokeh blur where sample distribution is guided by image brightness.
//  Bright pixels act as point light sources creating bokeh highlights.
//  Uses golden angle spiral with importance weighting.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// (2 J1(x) / x)^2. REPAIR: HEAD used the Taylor series of J1 cut after four terms, which is only good below
// x ~ 3.2 and grows again beyond it: at the disc rim (x = 5.2) it returned 0.52 where the true profile is 0.017.
// Abramowitz & Stegun 9.4.4 (x <= 3) and 9.4.6 (x > 3); max error 1.5e-8 on (0, 6.5].
fn airyDisc(x: f32) -> f32 {
    let xs = clamp(abs(x), 0.001, 6.5);
    var v: f32;
    if (xs <= 3.0) {
        let t2 = (xs / 3.0) * (xs / 3.0);
        v = 2.0 * (0.5 + t2 * (-0.56249985 + t2 * (0.21093573 + t2 * (-0.03954289
            + t2 * (0.00443319 + t2 * (-0.00031761 + t2 * 0.00001109))))));
    } else {
        let a = 3.0 / xs;
        let f1 = 0.79788456 + a * (0.00000156 + a * (0.01659667 + a * (0.00017105
            + a * (-0.00249511 + a * (0.00113653 + a * -0.00020033)))));
        let th = xs - 2.35619449 + a * (0.12499612 + a * (0.0000565 + a * (-0.00637879
            + a * (0.00074348 + a * (0.00079824 + a * -0.00029166)))));
        v = 2.0 * f1 * cos(th) / (xs * sqrt(xs));
    }
    return v * v;
}

// FFT accessors, verbatim from _std/_std_audio.wgsl (extraBuffer[5..132] holds the 128 FFT bins).
const FFT_BIN_OFFSET: u32 = 5u;
const FFT_BIN_COUNT: u32 = 128u;
fn fftBin(i: u32) -> f32 {
  let idx = FFT_BIN_OFFSET + min(i, FFT_BIN_COUNT - 1u);
  if (idx >= arrayLength(&extraBuffer)) {
    return 0.0;
  }
  return extraBuffer[idx];
}
fn fftAt(t: f32) -> f32 {
  let x = saturate(t) * f32(FFT_BIN_COUNT - 1u);
  let i = u32(floor(x));
  return mix(fftBin(i), fftBin(i + 1u), fract(x));
}

// Iris (Idea 3): a 7-blade polygon with rounded blades. Circumradius is scaled so the polygon has the area of the
// disc it replaces (sqrt(2 pi / (N sin(2 pi / N)))), so Bokeh Radius keeps meaning "disc size".
const IRIS_BLADES: f32 = 7.0;
const IRIS_AREA: f32 = 1.0715;
const IRIS_ROUND: f32 = 0.2;
// Spherical aberration (Idea 4): weight of the bright rim added to the Airy core in front of the focal plane (the rim is a
// Gaussian at 0.92 disc radii, 0.12 wide, in the tap loop).
const SA_RIM: f32 = 0.9;

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }
    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let time = u.config.x;

    let bass = plasmaBuffer[0u].x;
    let mids = plasmaBuffer[0u].y;
    let treble = plasmaBuffer[0u].z;

    let baseRadius = mix(0.01, 0.08, u.zoom_params.x);
    let shapePower = mix(0.5, 4.0, u.zoom_params.y);
    var brightnessBoost = mix(0.5, 3.0, u.zoom_params.z) * (1.0 + bass * 0.2 + mids * 0.1);
    let chromaAmount = mix(0.0, 0.05, u.zoom_params.w) * (1.0 + treble * 0.15);

    // Focus follows the pointer directly. REPAIR: HEAD kept a "critically-damped focus pull" in extraBuffer[133..138],
    // which the engine zeroes every frame, so the spring never ran (focusInitialized was always false and the pull
    // reduced to the raw pointer). Same picture, no dead writes.
    let rawMouse = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;
    let focusTarget = clamp(rawMouse, vec2<f32>(-0.2), vec2<f32>(1.2));

    // ── Idea 5: focus-motor slew (THE READ) ─────────────────────────────
    // A lens focus group is driven by a motor: it cannot jump. The focus point eases to the pointer (τ 0.15 s) and
    // the focal DEPTH slews toward the depth under it (τ 0.25 s), so a pull across a depth edge racks through the
    // scene instead of snapping. C holds last frame's lens state (every texel holds the same state; A is state,
    // never colour, so nothing can smear). A.a = -82 - 0.99*fract(t/8) carries the tag (band (-83,-82]) and the
    // clock, so the slew runs in real time. Zero / foreign / stale C, or a point outside the focus range, starts
    // the lens at its target: frame 1 is HEAD, no fade-in; gain < 1 toward a clamped target cannot run away.
    let lensPrev = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let lensOk = lensPrev.a <= -82.0 && lensPrev.a > -83.0;
    let clockPrev = (-82.0 - lensPrev.a) / 0.99 * 8.0;
    let lensDt = fract((time - clockPrev) / 8.0) * 8.0;
    let lensValid = lensOk && lensDt <= 0.5 && all(lensPrev.xy >= vec2<f32>(-0.2)) && all(lensPrev.xy <= vec2<f32>(1.2))
                  && lensPrev.z >= 0.0 && lensPrev.z <= 1.0;
    let focusPos = select(focusTarget, mix(lensPrev.xy, focusTarget, 1.0 - exp(-lensDt / 0.15)), lensValid);

    let aspect = res.x / max(res.y, 1.0);
    let aspectVec = vec2<f32>(aspect, 1.0);
    let focusDistance = length((uv - focusPos) * aspectVec);
    let focusMask = exp(-focusDistance * focusDistance * 18.0);

    // The sampled scene depth now drives the advertised depth-of-field:
    // pixels matching the cursor's depth stay tighter near the focus pull.
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let focalTarget = textureSampleLevel(
        readDepthTexture, non_filtering_sampler,
        clamp(focusPos, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0
    ).r;
    let focalDepth = select(focalTarget, mix(lensPrev.z, focalTarget, 1.0 - exp(-lensDt / 0.25)), lensValid);
    let depthDefocus = smoothstep(0.015, 0.4, abs(depth - focalDepth));
    let frontness = smoothstep(0.03, 0.30, focalDepth - depth);
    let behindness = smoothstep(0.03, 0.30, depth - focalDepth);
    // Idea 6 tint, per pixel (the taps only scale it by their rim zone).
    let locaTint = frontness * vec3<f32>(0.18, -0.15, 0.21) + behindness * vec3<f32>(-0.14, 0.12, -0.14);
    let focusRadiusScale = mix(1.0, mix(0.4, 1.35, depthDefocus), focusMask);
    let radius = baseRadius * focusRadiusScale;

    // Clicks rack focus through expanding sharp rings and briefly bloom the
    // importance gain without changing the raw bokeh accumulation contract.
    var clickFocus = 0.0;
    var clickBloom = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri += 1u) {
        let ripple = u.ripples[ri];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.6) {
            let clickDistance = length((uv - ripple.xy) * aspectVec);
            let ring = exp(-abs(clickDistance - age * 0.38) * 30.0) * exp(-age * 1.4);
            clickFocus += ring;
            clickBloom += ring * 0.2;
        }
    }

    // REPAIR: HEAD read plasmaBuffer[region + 1], past the 16-byte buffer (only index 0 is uploaded), so no screen
    // column ever had its own band. Each of the 8 columns now follows its own FFT band, log-spaced like pitch.
    let regionX = (floor(clamp(uv.x, 0.0, 0.9999) * 8.0) + 0.5) / 8.0;
    let regionVoice = fftAt((exp2(regionX * 5.0) - 1.0) / 31.0);
    brightnessBoost *= 1.0 + regionVoice * 0.25 + clickBloom;

    // Golden angle spiral sampling with importance weighting
    var accumColor = vec3<f32>(0.0);
    var accumWeight = 0.0;
    let sampleCount = 48;

    for (var i: i32 = 0; i < sampleCount; i = i + 1) {
        let jitter = hash22(vec2<f32>(gid.xy) + vec2<f32>(f32(i) * 17.0, f32(i) * 31.0));
        let angle = f32(i) * 2.39996322973 + (jitter.x - 0.5) * 0.08;
        let r = sqrt(f32(i) / f32(sampleCount)) * radius * mix(0.98, 1.02, jitter.y);
        // ── Idea 3: iris blades. Stretch each tap's radius toward the polygon boundary at its angle: bladeAng is the
        // angle from the nearest blade's mid-edge (0) to a vertex (+-pi/N); R(bladeAng) = cos(pi/N) / cos(bladeAng).
        let bladeAng = (fract(angle * (IRIS_BLADES / 6.28318530718) + 0.5) - 0.5) * (6.28318530718 / IRIS_BLADES);
        let irisScale = mix(IRIS_AREA * cos(3.14159265359 / IRIS_BLADES) / cos(bladeAng), 1.0, IRIS_ROUND);
        let offset = vec2<f32>(cos(angle), sin(angle)) * r * irisScale;
        // ── Idea 1: cat's eye ─────────────────────────────────────────
        // Off-axis the disk is squeezed along the field vector. Centre stays
        // round. A wider Bokeh Radius clips more, as a real iris does.
        let field = uv - vec2<f32>(0.5);
        let fieldLen = length(field);
        let fieldDir = field / max(fieldLen, 0.0001);
        let squeeze = clamp(fieldLen * fieldLen * (1.4 + baseRadius * 12.0), 0.0, 0.7);
        let eyeOffset = offset - fieldDir * dot(offset, fieldDir) * squeeze;

        let sampleUV = uv + eyeOffset;
        // Clamp to avoid wrapping artifacts in bokeh
        let clampedUV = clamp(sampleUV, vec2<f32>(0.0), vec2<f32>(1.0));
        let sample = textureSampleLevel(readTexture, u_sampler, clampedUV, 0.0);
        let luma = dot(sample.rgb, vec3<f32>(0.299, 0.587, 0.114));

        // Importance weight: bright pixels contribute more.
        // ── Idea 2: Airy disc (§12.2F) ────────────────────────────────
        // Bright taps take the diffraction profile of r/radius. Dim taps
        // keep the flat disk. Highlight Shape is still the luma power.
        // ── Idea 4: spherical aberration. In front of the focal plane (depth 0 = near) the bright disc also carries
        // a rim at its edge, the soap-bubble look; behind it the profile stays the plain Airy core.
        // The luma gate is 0 for most taps of a normal photo; skip the profile maths there (identical result).
        let brightGate = smoothstep(0.4, 0.85, luma);
        var profileMix = 1.0;
        if (brightGate > 0.0) {
            let rho = r / max(radius, 0.0001);
            let rimBand = (rho - 0.92) / 0.12;
            let profile = airyDisc(rho * 5.2) + frontness * SA_RIM * exp(-rimBand * rimBand);
            profileMix = mix(1.0, profile, brightGate);
        }
        let importance = pow(max(luma + 0.1, 0.001), shapePower) * profileMix;

        // Chromatic aberration per sample based on radius
        let chromaShift = chromaAmount * r / max(radius, 0.0001);
        var shiftedColor = sample.rgb;
        let rSample = textureSampleLevel(readTexture, u_sampler, clamp(clampedUV + vec2<f32>(chromaShift, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
        let bSample = textureSampleLevel(readTexture, u_sampler, clamp(clampedUV - vec2<f32>(chromaShift, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
        shiftedColor = vec3<f32>(rSample, shiftedColor.g, bSample);
        // ── Idea 6: longitudinal-colour bokeh fringing. Axial chromatic aberration focuses green and magenta at
        // different depths, so the outer zone of a disc in FRONT of the focal plane rims magenta and one BEHIND
        // it rims green (the classic "bokeh fringing"). Depth-signed, weighted to the disc's outer taps.
        let rimZone = smoothstep(0.55, 1.0, r / max(radius, 0.0001));
        shiftedColor *= vec3<f32>(1.0) + rimZone * locaTint;

        accumColor += shiftedColor * importance * brightnessBoost;
        accumWeight += importance;
    }

    let result = accumColor / max(accumWeight, 0.001);

    // Preserve some sharpness from center
    let centerSample = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let heldFocus = select(0.3, 0.45, isMouseDown);
    let sharpBlend = clamp(focusMask * heldFocus + clickFocus * 0.5, 0.0, 0.85);
    let finalColor = mix(result, centerSample, sharpBlend);

    // Tone map
    let display = toneMapACES(finalColor);

    // Alpha stores average importance
    let importanceAlpha = clamp(accumWeight / f32(sampleCount), 0.0, 1.0);
    textureStore(writeTexture, gid.xy, vec4<f32>(display, importanceAlpha));
    // A carries the lens focus state (Idea 5), not colour: nothing but this shader reads it.
    textureStore(dataTextureA, gid.xy, vec4<f32>(focusPos, focalDepth, -82.0 - 0.99 * fract(time / 8.0)));
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
