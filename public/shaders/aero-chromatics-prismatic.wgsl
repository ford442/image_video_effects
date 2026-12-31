// ═══════════════════════════════════════════════════════════════════
//  Aero Chromatics Prismatic
//  Category: advanced-hybrid
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-06, 2026-11-20, 2026-12-28
//  Ideas: aerodynamic vortex shedding plumes; Schlieren velocity gradient refraction; wavelength-differential feedback trails; Kármán street in the wake; Bernoulli thinning
//  Ideas (2026-12-28): bow shock (Billig stand-off, Wind Force sets the Mach number); aerodynamic iridescence in the
//    condensing wake; wool tufts that show the local wind
//  Rescued (2026-12-28): history is un-mapped before it is advected (ACES used to compound every frame until each channel
//    was 0 or 0.7); Wind Force no longer multiplies absolute time; the vortex street turns over gradually across the wake's centreline
//  A packing: ACES display RGBA of the smoke. The shock, bands and tufts are drawn on the output only, so they never smear
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Exact inverse of acesToneMap: C holds display colour, the smoke is advected as light.
fn acesInverse(y0: vec3<f32>) -> vec3<f32> {
  let y = clamp(y0, vec3<f32>(0.0), vec3<f32>(0.98));
  let qa = 2.51 - 2.43 * y;
  let qb = 0.03 - 0.59 * y;
  return (sqrt(max(qb * qb + 0.56 * qa * y, vec3<f32>(0.0))) - qb) / (2.0 * qa);
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// ── Idea (2026-12-28): bow shock ──
// Billig (1967): stand-off and nose curvature of the shock ahead of a round body of radius R at Mach M. The front is a
// hyperbola that leans back to the Mach angle. `s` runs upstream, `l` across; returns (distance to the front, slope).
fn bowShock(s: f32, l: f32, R: f32, M: f32) -> vec2<f32> {
  let standOff = R * 0.143 * exp(3.24 / (M * M));
  let Rc = R * min(1.143 * exp(0.54 / pow(M - 1.0, 1.2)), 12.0);
  let tan2 = 1.0 / (M * M - 1.0);
  let root = sqrt(1.0 + l * l * tan2 / (Rc * Rc));
  let front = R + standOff - Rc / tan2 * (root - 1.0);
  let slope = -l / (Rc * root);
  return vec2<f32>((s - front) / sqrt(1.0 + slope * slope), slope);
}

// ═══ Cauchy IOR ═══
fn cauchyIOR(wavelengthNm: f32, A: f32, B: f32) -> f32 {
    let lambdaUm = wavelengthNm * 0.001;
    return A + B / (lambdaUm * lambdaUm);
}

fn wavelengthToRGB(lambda: f32) -> vec3<f32> {
    let t = clamp((lambda - 440.0) / (680.0 - 440.0), 0.0, 1.0);
    let r = smoothstep(0.5, 0.8, t) + smoothstep(0.0, 0.15, t) * 0.3;
    let g = 1.0 - abs(t - 0.4) * 3.0;
    let b = 1.0 - smoothstep(0.0, 0.4, t);
    return max(vec3<f32>(r, g, b), vec3<f32>(0.0));
}

fn refractThroughSurface(uv: vec2<f32>, center: vec2<f32>, ior: f32, curvature: f32) -> vec2<f32> {
    let toCenter = uv - center;
    let dist = length(toCenter);
    let lensStrength = curvature * 0.4;
    let offset = toCenter * (1.0 - 1.0 / ior) * lensStrength * (1.0 + dist * 2.0);
    return uv + offset;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let pixel = vec2<i32>(gid.xy);

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let aspect = res.x / max(res.y, 1.0);
    let time = u.config.x;
    let mouse = u.zoom_config.yz;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Parameters
    let windStrength = mix(0.5, 5.0, u.zoom_params.x);
    let decay = mix(0.8, 0.995, u.zoom_params.y);
    let chromaSplit = u.zoom_params.z * 0.03;
    let sourceMix = mix(0.01, 0.2, u.zoom_params.w);

    // Glass curvature from wind strength
    let glassCurvature = mix(0.1, 0.8, u.zoom_params.x) * (1.0 + bass * 0.25);
    let cauchyB = mix(0.01, 0.06, u.zoom_params.z) * (1.0 + treble * 0.2);
    let spectralSat = mix(0.3, 1.2, u.zoom_params.w) * (1.0 + mids * 0.2);

    let currentFrame = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let luma = dot(currentFrame.rgb, vec3<f32>(0.299, 0.587, 0.114));

    // Wind vector
    let dVec = uv - mouse;
    let dist = length(vec2<f32>(dVec.x * aspect, dVec.y));
    let mouseInfluence = smoothstep(0.5, 0.0, dist);
    let baseWind = vec2<f32>(0.0, -0.001);
    let mouseWind = normalize(dVec + vec2<f32>(1e-4, 0.0)) * 0.01 * mouseInfluence * windStrength;

    // ─── Native Idea 1: Aerodynamic Vortex Shedding ───
    // Curl-noise rotational eddies in the wind slipstream
    // ── Idea 4: Kármán street
    // Shedding lives downstream of the mouse (freestream is -y), with the
    // opposite sense on each side of the centerline. Wind Force still scales the wind.
    let downwind = mouse.y - uv.y;
    let lateral = (uv.x - mouse.x) * aspect;
    let wake = smoothstep(0.0, 0.05, downwind) * exp(-(lateral * lateral) / max(0.02 + windStrength * 0.008, 0.001));
    let vortexPhase = time * 2.875 + (windStrength - 2.75) * 0.5;
    let curlX = sin(uv.y * 16.0 + vortexPhase) - cos(uv.x * 14.0);
    let curlY = cos(uv.x * 16.0 - vortexPhase) + sin(uv.y * 14.0);
    let vortexShedding = vec2<f32>(curlX, curlY) * (0.0025 + bass * 0.004) * wake;
    // (2026-12-28) the sense turns over across a core instead of at one pixel column.
    let sense = clamp(lateral / 0.10, -1.0, 1.0);
    let gyre = vec2<f32>(-sense * downwind, lateral);
    let street = gyre / max(length(gyre), 0.02) * wake * (0.002 + bass * 0.0025);

    let velocity = (baseWind + mouseWind + vortexShedding + street) * (luma * 2.0);

    // ─── Native Idea 3: Wavelength-Differential Feedback Decay ───
    // Chromatic advection pixel coordinates
    let offsetR = velocity * (1.0 + chromaSplit);
    let offsetG = velocity;
    let offsetB = velocity * (1.0 - chromaSplit);

    let resI = vec2<i32>(res);
    let coordR = clamp(vec2<i32>(floor((uv - offsetR) * res)), vec2<i32>(0), resI - 1);
    let coordG = clamp(vec2<i32>(floor((uv - offsetG) * res)), vec2<i32>(0), resI - 1);
    let coordB = clamp(vec2<i32>(floor((uv - offsetB) * res)), vec2<i32>(0), resI - 1);

    let prevDisplay = vec3<f32>(textureLoad(dataTextureC, coordR, 0).r,
                                textureLoad(dataTextureC, coordG, 0).g,
                                textureLoad(dataTextureC, coordB, 0).b);
    let prev = acesInverse(prevDisplay);

    // Differential decay: red lingers slightly longer than violet in aerodynamic wake
    let decayR = clamp(decay * (1.0 + chromaSplit * 0.4), 0.0, 0.998);
    let decayG = decay;
    let decayB = clamp(decay * (1.0 - chromaSplit * 0.4), 0.0, 0.998);

    let historyColor = prev * vec3<f32>(decayR, decayG, decayB);
    let injectAmount = sourceMix * luma;
    // The feed is lifted by part of what decay takes away in the steady state, so presets keep about the exposure they had
    // when the compounding tone map was propping them up. It fades out with Source Intensity, which still goes to black at 0.
    let midFeed = sourceMix * 0.5;
    let holdGain = min(mix(1.0, (1.0 - (1.0 - midFeed) * decay) / midFeed, 0.55 * smoothstep(0.0, 0.5, u.zoom_params.w)), 6.0);
    var advectedColor = mix(historyColor, currentFrame.rgb * holdGain, injectAmount);
    advectedColor = max(vec3<f32>(0.0), advectedColor);

    // ═══ Prismatic Dispersion ═══
    let lensCenter = mouse;
    let WAVELENGTHS = array<f32, 4>(450.0, 520.0, 600.0, 680.0);
    var prismaticColor = vec3<f32>(0.0);

    for (var i: i32 = 0; i < 4; i = i + 1) {
        let ior = cauchyIOR(WAVELENGTHS[i], 1.5, cauchyB);
        let refractedUV = refractThroughSurface(uv, lensCenter, ior, glassCurvature);
        let wrappedUV = clamp(refractedUV, vec2<f32>(0.001), vec2<f32>(0.999));
        let sample = textureSampleLevel(readTexture, u_sampler, wrappedUV, 0.0);
        let absorption = exp(-glassCurvature * (4.0 - f32(i)) * 0.15);
        let bandIntensity = dot(sample.rgb, wavelengthToRGB(WAVELENGTHS[i])) * absorption;
        prismaticColor += wavelengthToRGB(WAVELENGTHS[i]) * bandIntensity * spectralSat;
    }

    // ─── Native Idea 2: Schlieren Velocity Gradient Refraction ───
    // Physical optical bending caused by air density / speed gradients
    let speedMag = length(velocity);
    let schlierenDir = normalize(velocity + vec2<f32>(1e-4, 0.0));
    let schlierenOffset = schlierenDir * speedMag * 6.0;
    let schlierenSample = textureSampleLevel(readTexture, u_sampler, clamp(uv + schlierenOffset, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
    let schlierenMix = smoothstep(0.002, 0.02, speedMag) * 0.45;
    advectedColor = mix(advectedColor, schlierenSample, schlierenMix);

    // ── Idea 5: Bernoulli thinning
    // Faster air holds less smoke. The slipstream clears toward the photo;
    // the slow wake keeps the trail.
    let thin = smoothstep(0.002, 0.02, speedMag);
    advectedColor = mix(advectedColor, currentFrame.rgb, thin * 0.5);

    // Blend advected smoke with prismatic tint
    let lumaFinal = dot(advectedColor, vec3<f32>(0.299, 0.587, 0.114));
    let prismaticBlend = smoothstep(0.1, 0.5, lumaFinal) * mouseInfluence;
    var finalColor = mix(advectedColor, prismaticColor, prismaticBlend * 0.6);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let alpha = clamp(mix(0.65, 0.98, lumaFinal) + length(prismaticColor) * 0.2, 0.1, 1.0);
    let finalAlpha = mix(alpha * 0.8, alpha, depth);

    // Everything below is optics in front of the smoke. It goes to the output, not into the history.
    var shown = finalColor;
    let px = 1.0 / res.y;
    let wind = clamp(u.zoom_params.x, 0.0, 1.0);
    let chroma = clamp(u.zoom_params.z, 0.0, 1.0);

    // ── Idea (2026-12-28): aerodynamic iridescence ──
    // Air expanding behind the pointer condenses. Droplets are born at one size and grow downstream, so at a fixed view
    // angle the diffraction phase runs through its orders, sooner for blue than for red. High orders overlap to white.
    let coneHalf = 0.035 + 0.42 * max(downwind, 0.0);
    let edge = lateral / coneHalf;
    let ripple = 0.10 * sin(downwind * 34.0 - time * 1.7) + 0.05 * sin(lateral * 47.0 + time * 1.1);
    let sheet = smoothstep(0.02, 0.09, downwind) * (1.0 - smoothstep(0.24, 0.50, downwind)) * exp(-edge * edge * 1.6);
    let growth = max(downwind * 9.0 - edge * edge * 0.9 + ripple + bass * 0.15, 0.0);
    let order = growth * vec3<f32>(550.0 / 650.0, 1.0, 550.0 / 450.0);
    let bands = 0.5 - 0.5 * cos(6.2831853 * order) * exp(-0.16 * order);
    let vapour = sheet * (0.35 + 0.40 * wind) * (0.55 + 0.45 * luma);
    shown = mix(shown, mix(vec3<f32>(0.62, 0.66, 0.72), bands * vec3<f32>(1.0, 0.92, 1.05), 0.35 + 0.65 * chroma), vapour);

    // ── Idea (2026-12-28): bow shock ──
    let mach = mix(0.6, 3.0, wind);
    let shockOn = smoothstep(1.05, 1.35, mach);
    if (shockOn > 0.0) {
        let shock = bowShock(-downwind, lateral, 0.055, max(mach, 1.05));
        let reach = shockOn * exp(-dist * 2.6);
        let behind = select(0.0, exp(shock.x / 0.035), shock.x < 0.0) * reach;
        if (behind > 0.01) {
            // Denser air just behind the front bends the view along the front's normal, blue a little more than red.
            let nrm = normalize(vec2<f32>(-shock.y, 1.0));
            let bend = vec2<f32>(nrm.x / aspect, nrm.y) * 0.030 * behind;
            let spread = 0.12 + 0.5 * chroma;
            let bent = vec3<f32>(
                textureSampleLevel(readTexture, u_sampler, clamp(uv + bend * (1.0 - spread), vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).r,
                textureSampleLevel(readTexture, u_sampler, clamp(uv + bend, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).g,
                textureSampleLevel(readTexture, u_sampler, clamp(uv + bend * (1.0 + spread), vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).b);
            shown = mix(shown, bent, min(behind * 1.2, 0.85));
        }
        // Shadowgraph of a density jump: a bright line with a dark one just upstream of it.
        let thick = max(1.4 * px, 0.0022);
        let litAt = shock.x / thick;
        let darkAt = (shock.x - 2.4 * thick) / (1.3 * thick);
        let lit = exp(-litAt * litAt);
        let dark = exp(-darkAt * darkAt);
        shown = shown * (1.0 - 0.55 * dark * reach) + vec3<f32>(0.85, 0.93, 1.0) * lit * reach * (0.55 + bass * 0.3);
    }

    // ── Idea (2026-12-28): tufts ──
    // One thread per cell, glued at the cell centre, short enough to stay inside its cell.
    let pitch = 0.062;
    let grid = vec2<f32>(uv.x * aspect, uv.y) / pitch;
    let cell = floor(grid);
    let glue = (cell + 0.5) * pitch;
    let fromMouse = glue - vec2<f32>(mouse.x * aspect, mouse.y);
    let glueDist = length(fromMouse);
    let pull = (1.0 - smoothstep(0.12, 0.46, glueDist)) * smoothstep(0.05, 0.10, glueDist) * (0.25 + 0.75 * wind);
    if (pull > 0.01) {
        let seed = hash12(cell);
        let inWake = smoothstep(0.0, 0.08, -fromMouse.y) * exp(-fromMouse.x * fromMouse.x / 0.03);
        let flutter = 0.10 + 0.55 * inWake + treble * 0.2;
        let stream = fromMouse / max(glueDist, 1e-3) * 0.9 + vec2<f32>(0.0, -0.35);
        let turn = sin(time * 6.3 + seed * 6.2831853) * flutter;
        let c = cos(turn);
        let s = sin(turn);
        let along0 = normalize(stream);
        let along = vec2<f32>(along0.x * c - along0.y * s, along0.x * s + along0.y * c);
        let q = (grid - cell - 0.5) * pitch;
        let len = pitch * (0.24 + 0.22 * pull);
        let t = clamp(dot(q, along) / len, 0.0, 1.0);
        let whip = sin(t * 5.0 - time * 8.0 + seed * 6.2831853) * 0.10 * pitch * t * flutter;
        let off = length(q - along * t * len - vec2<f32>(-along.y, along.x) * whip);
        let halfWidth = max(px * 0.8, 0.0014) * (1.0 - 0.6 * t);
        let thread = 1.0 - smoothstep(halfWidth, halfWidth + 1.2 * px, off);
        let shade = 1.0 - smoothstep(halfWidth, halfWidth + 3.5 * px, length(q - along * t * len - vec2<f32>(px * 1.5, px * 1.5)));
        shown = mix(shown, shown * 0.55, shade * pull * 0.6);
        shown = mix(shown, vec3<f32>(0.95, 0.93, 0.86), thread * pull * 0.85);
    }

    textureStore(dataTextureA, pixel, vec4<f32>(acesToneMap(finalColor), finalAlpha));
    textureStore(writeTexture, pixel, vec4<f32>(acesToneMap(max(shown, vec3<f32>(0.0))), clamp(finalAlpha + vapour * 0.15, 0.1, 1.0)));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
