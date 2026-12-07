// ═══════════════════════════════════════════════════════════════════
//  Gravity Lens
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-05, 2026-11-21, 2026-12-06, 2026-12-07
//  Ideas: inverted counter-image inside the Einstein radius; photon ring at the shadow edge; dark-matter sub-halo microlensing caustics; point-mass magnification; Doppler limb; tangential arcs; inner-disk ring; Shapiro time-delay counter-image (C read: inside the Einstein radius the inverted image shows the source as it was ~0.4 s ago); Kerr D-shaped shadow (the shadow and photon ring flatten on the approaching limb)
//  A packing: A = (lagged source RGB L — real-time delay line of the UNLENSED photo, -87 - 0.99*fract(t/8) = band tag + clock);
//             C reads it back. writeTexture = ACES display RGBA, unchanged; depth unchanged. (HEAD's raw lens fields in A had no reader.)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=LensMass, y=RingWidth, z=Chromatic, w=DarkMatter

const TAU: f32 = 6.28318530717958647;
const SUBHALOS: i32 = 5;

// Planck blackbody temperature (1000K–20000K) → linear RGB approximation
fn blackbody(T: f32) -> vec3<f32> {
    let t = clamp(T, 1000.0, 20000.0);
    var r: f32; var g: f32; var b: f32;
    if (t <= 6600.0) {
        r = 1.0;
        let lT = log(t / 100.0);
        g = clamp((99.47 * lT - 161.12) / 255.0, 0.0, 1.0);
        b = select(0.0, clamp((138.52 * log(max(t / 100.0 - 10.0, 1.0)) - 305.04) / 255.0, 0.0, 1.0), t > 2000.0);
    } else {
        let lt = t / 100.0 - 60.0;   // > 6 on this branch, so pow bases stay positive
        r = clamp(329.70 * pow(lt, -0.1332) / 255.0, 0.0, 1.0);
        g = clamp(288.12 * pow(lt, -0.0755) / 255.0, 0.0, 1.0);
        b = 1.0;
    }
    return vec3<f32>(r, g, b);
}

fn hash11(n: f32) -> f32 {
    return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Point-lens equation β = θ − θE²/θ, evaluated in aspect space around the lens.
// Outside θE this is the primary image (pulled toward the lens, never off-frame);
// inside θE β flips sign, which is the inverted counter-image.
fn lensSource(lp: vec2<f32>, delta: vec2<f32>, b: f32, thetaE: f32, micro: vec2<f32>) -> vec2<f32> {
    let bSafe = max(b, 1e-4);
    let beta = delta * (1.0 - thetaE * thetaE / (bSafe * bSafe)) - micro;
    return lp + beta;
}

fn toUV(pAspect: vec2<f32>, aspect: f32) -> vec2<f32> {
    return clamp(vec2<f32>(pAspect.x / aspect, pAspect.y), vec2<f32>(0.001), vec2<f32>(0.999));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let uv      = vec2<f32>(global_id.xy) / resolution;
    let time    = u.config.x;
    let aspect  = resolution.x / resolution.y;
    let bass    = plasmaBuffer[0].x;
    let mids    = plasmaBuffer[0].y;

    // Lens positioned at mouse; default to centre
    var lensPos = u.zoom_config.yz;
    if (lensPos.x <= 0.0 && lensPos.y <= 0.0) { lensPos = vec2<f32>(0.5, 0.5); }

    // Parameters
    let lensMass  = mix(0.002, 0.09, u.zoom_params.x) * (1.0 + bass * 0.35);
    let ringWidth = mix(0.002, 0.025, u.zoom_params.y);
    let chromatic = u.zoom_params.z;
    let darkParam = u.zoom_params.w;

    // Aspect-corrected impact parameter
    let p  = vec2<f32>(uv.x * aspect, uv.y);
    let lp = vec2<f32>(lensPos.x * aspect, lensPos.y);
    let delta = p - lp;
    let b     = length(delta);
    let bDir  = select(vec2<f32>(1.0, 0.0), delta / max(b, 1e-4), b > 0.0001);

    // Schwarzschild quantities
    let rs           = lensMass;                  // Schwarzschild radius (normalised screen units)
    let photonSphere = rs * 1.5;                  // Photon orbit
    let einsteinR    = sqrt(rs * 0.5);            // Einstein ring radius θE

    // Idea 3: dark-matter sub-halo microlensing — a few hashed clumps orbit on
    // the halo; each is a tiny point lens (θk²/d) whose own micro Einstein ring
    // is a shimmering caustic.
    let haloR = einsteinR * 2.5;
    var micro = vec2<f32>(0.0);
    var caustic = 0.0;
    for (var k: i32 = 0; k < SUBHALOS; k = k + 1) {
        let fk = f32(k);
        let ang = hash11(fk) * TAU + time * (0.04 + 0.05 * hash11(fk + 7.0)) * select(-1.0, 1.0, k % 2 == 0);
        let rad = haloR * (0.55 + 0.7 * hash11(fk + 13.0));
        let cpos = lp + vec2<f32>(cos(ang), sin(ang)) * rad;
        let thetaK = einsteinR * darkParam * (0.10 + 0.06 * hash11(fk + 29.0)) * (1.0 + 0.25 * sin(time * 1.3 + fk * 2.1));
        let dk = p - cpos;
        let dl = length(dk);
        let dSafe = max(dl, thetaK * 0.3 + 1e-4);
        micro = micro + dk / dSafe * (thetaK * thetaK / dSafe);
        let cw = max(thetaK * 0.25, 1e-4);
        caustic = caustic + exp(-(dl - thetaK) * (dl - thetaK) / (cw * cw));
    }

    // Floor fix: point-lens deflection α = θE²/b (HEAD had an extra 1/b, so most
    // of the frame sampled clamped edges). Chromatic = 0 is neutral RGB.
    let thetaR = einsteinR * (1.0 - chromatic * 0.03);
    let thetaG = einsteinR;
    let thetaB = einsteinR * (1.0 + chromatic * 0.05);
    let deflectMag = einsteinR * einsteinR / max(b, 1e-4);

    let sR = textureSampleLevel(readTexture, u_sampler, toUV(lensSource(lp, delta, b, thetaR, micro), aspect), 0.0);
    let sG = textureSampleLevel(readTexture, u_sampler, toUV(lensSource(lp, delta, b, thetaG, micro), aspect), 0.0);
    let sB = textureSampleLevel(readTexture, u_sampler, toUV(lensSource(lp, delta, b, thetaB, micro), aspect), 0.0);
    var color = vec3<f32>(sR.r, sG.g, sB.b);

    // Idea 1: secondary counter-image — inside θE the lens equation flips β, so
    // this region shows the inverted second image of what sits behind the hole.
    // The counter-image is demagnified, so it carries less flux: dim it gently
    // and the Einstein ring becomes a seam between two copies of the photo.
    // ── Idea 4: point-mass magnification ──────────────────────────────
    // μ = 1/|1−(θE/b)⁴|, clamped. Inside θE the existing counter-image dim wins.
    let inner = 1.0 - smoothstep(einsteinR * 0.92, einsteinR, b);
    let bRatio = einsteinR / max(b, 1e-4);
    let bSq = bRatio * bRatio;
    let mu = 1.0 / max(abs(1.0 - bSq * bSq), 0.12);
    let mag = clamp(mu, 0.35, 3.0);
    let gain = mix(mag, min(mag, 0.72), inner);
    color = color * gain;

    // ── Idea 8: Shapiro time-delay counter-image (THE READ) ──────────
    // The two images of a point lens travel different paths through different depths of the
    // potential, so they arrive at different times: the inverted counter-image inside θE shows
    // the source as it was a moment ago. A holds a delay line of the UNLENSED source per texel,
    // L = mix(L_prev, src, 1 − exp(−dt/0.4 s)) in REAL time (clock in A.a, band (-88,-87]).
    // Inside θE the counter-image adds L(β) − src(β) at its lensed source texel (exact
    // textureLoad of C at an offset coord): exactly zero on a still picture, so a photo never
    // smears and dragging the lens moves nothing; a moving source shows its delayed copy only
    // in the counter-image. Zero / foreign C or a stale clock restarts L at the source.
    // Cost gate: the counter-image only ever looks up β within θE²/r_photon of the lens, so the
    // delay line is kept there; outside it A stores an invalid tag (0) and both loads are skipped.
    // A texel that enters the zone (the lens was dragged) restarts at its source: no fade-in.
    let clockF = fract(time / 8.0);
    let tagNow = -87.0 - 0.99 * clockF;
    let res2   = vec2<i32>(resolution);
    let gid2   = vec2<i32>(global_id.xy);
    let lagZone = b < einsteinR * einsteinR / photonSphere + 0.03;
    var lagNow = vec4<f32>(0.0);
    if (lagZone) {
        let srcNow = textureLoad(readTexture, gid2, 0).rgb;
        let lagP   = textureLoad(dataTextureC, gid2, 0);
        let dtL    = fract(clockF - (-87.0 - lagP.a) / 0.99) * 8.0;
        let lagOk  = lagP.a <= -87.0 && lagP.a > -88.0 && dtL <= 0.5;
        lagNow = vec4<f32>(select(srcNow, mix(lagP.rgb, srcNow, 1.0 - exp(-dtL / 0.4)), lagOk), tagNow);
    }
    if (inner > 0.001) {
        let bUV  = toUV(lensSource(lp, delta, b, thetaG, micro), aspect);
        let bPx  = clamp(vec2<i32>(bUV * resolution), vec2<i32>(0), res2 - vec2<i32>(1));
        let lagB = textureLoad(dataTextureC, bPx, 0);
        let dtB  = fract(clockF - (-87.0 - lagB.a) / 0.99) * 8.0;
        if (lagB.a <= -87.0 && lagB.a > -88.0 && dtB <= 0.5) {
            let srcB = textureLoad(readTexture, bPx, 0).rgb;
            color = max(color + (lagB.rgb - srcB) * gain * inner, vec3<f32>(0.0));
        }
    }

    // ── Idea: tangential arcs ──
    // Outside the glowing ring, where the photo is still the picture. μ's razor
    // peak sits under the ring glow, so the shear lives in the annulus beyond it.
    let tang = vec2<f32>(-bDir.y, bDir.x);
    let outer = smoothstep(einsteinR * 0.98, einsteinR * 1.2, b)
              * (1.0 - smoothstep(einsteinR * 2.1, einsteinR * 3.3, b));
    let smear = tang * outer * 0.05;
    let arcW = outer * 0.7;
    let pR = lensSource(lp, delta, b, thetaR, micro);
    let pG = lensSource(lp, delta, b, thetaG, micro);
    let pB = lensSource(lp, delta, b, thetaB, micro);
    let rArc = textureSampleLevel(readTexture, u_sampler, toUV(pR + smear, aspect), 0.0).r
             + textureSampleLevel(readTexture, u_sampler, toUV(pR - smear, aspect), 0.0).r;
    let gArc = textureSampleLevel(readTexture, u_sampler, toUV(pG + smear, aspect), 0.0).g
             + textureSampleLevel(readTexture, u_sampler, toUV(pG - smear, aspect), 0.0).g;
    let bArc = textureSampleLevel(readTexture, u_sampler, toUV(pB + smear, aspect), 0.0).b
             + textureSampleLevel(readTexture, u_sampler, toUV(pB - smear, aspect), 0.0).b;
    let bowed = vec3<f32>(rArc, gArc, bArc) * 0.5 * gain;
    color = mix(color, (color + bowed) * 0.5, arcW);

    // Gravitational redshift: deeper in potential → warmer colour temperature
    let potential = rs / max(b, rs * 0.1);
    let redshift  = clamp(potential * 2.0, 0.0, 1.0);
    let T_apparent = mix(8500.0, 2400.0, redshift);
    let bbShift    = blackbody(T_apparent);
    color = mix(color, color * bbShift, redshift * 0.65);

    // Einstein ring glow — constructive interference of all lensed light paths
    let ringDist = abs(b - einsteinR);
    let ringGlow = exp(-ringDist * ringDist / (ringWidth * ringWidth)) * (0.9 + mids * 0.6);
    color += blackbody(mix(12000.0, 5500.0, darkParam)) * ringGlow * 2.8;

    // Accretion disk arc: angular variation around ring (delta is already aspect space)
    let phi      = atan2(delta.y, delta.x);
    let diskMod  = 0.5 + 0.5 * cos(phi * 3.0 + time * 0.5 + bass * 2.0);
    // ── Idea 5: Doppler limb ──────────────────────────────────────────
    // The 3-lobe arc stays. One side, the approaching limb, leads.
    let approaching = 0.5 + 0.5 * cos(phi + time * 0.35);
    color += blackbody(16000.0) * ringGlow * diskMod * 0.6 * (0.55 + 0.9 * approaching);

    // Dark-matter / lensing halo beyond Einstein ring
    let halo    = darkParam * exp(-b * b / (haloR * haloR)) * 0.18;
    color += vec3<f32>(0.25, 0.08, 0.5) * halo;
    color += vec3<f32>(0.75, 0.85, 1.0) * min(caustic, 2.0) * darkParam * 0.35;

    // ── Idea 9: Kerr D-shaped shadow ──────────────────────────────────
    // A spinning hole drags its prograde photon orbit inward, so the shadow (and the photon
    // ring hugging it) is flattened on the approaching limb — the "D" of a Kerr shadow. The
    // approaching side is the same one the Doppler limb brightens, so the D turns with it.
    let kerrFlat = 1.0 - 0.22 * pow(max(approaching * 2.0 - 1.0, 0.0), 1.5);
    let shadowR  = photonSphere * kerrFlat;

    // Black-hole shadow: photon sphere swallows light
    let shadow  = smoothstep(shadowR * 0.8, shadowR * 1.2, b);
    color *= shadow;

    // Idea 2: photon ring — light that orbits once before escaping piles into a
    // razor-thin, very bright band hugging the shadow edge.
    let prR    = shadowR * 1.2;
    let prW    = max(ringWidth * 0.3, rs * 0.04 + 0.0008);
    let prD    = b - prR;
    let photon = exp(-prD * prD / (prW * prW));
    let skyLum = dot(sG.rgb, vec3<f32>(0.299, 0.587, 0.114));
    color += blackbody(mix(9000.0, 6000.0, redshift)) * photon * (1.6 + 1.2 * skyLum);

    // ── Idea: inner-disk ring ──
    // The accretion lobe already drawn on the Einstein ring has an inner edge
    // between the photon orbit and that ring. Same lobe, same approaching side.
    // Sits in the dark gap between the photon orbit and the Einstein ring.
    let iscoR = photonSphere * 1.7;
    let iscoW = max(ringWidth * 0.9, 0.006);
    let iscoD = b - iscoR;
    let isco = exp(-iscoD * iscoD / max(iscoW * iscoW, 1e-8));
    color += blackbody(11000.0) * isco * (0.9 + diskMod) * (0.55 + 0.6 * approaching);

    // Depth modulation: nearby objects lens slightly more
    let depth      = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    color = mix(color * 0.6, color, depth * 0.5 + 0.5);

    let display = aces(max(color, vec3<f32>(0.0)));
    // Semantic alpha: opaque shadow (it absorbs), photo alpha elsewhere, glow adds coverage.
    let alpha = clamp(max(sG.a, 1.0 - shadow) + ringGlow * 0.3 + photon * 0.5, 0.0, 1.0);

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, alpha));
    // A carries the source delay line (Idea 8), not lens fields: nothing but this shader reads it.
    textureStore(dataTextureA, vec2<i32>(global_id.xy), lagNow);
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy),
        vec4<f32>(clamp(1.0 - b / max(einsteinR * 2.0, 0.001), 0.0, 1.0), 0.0, 0.0, 0.0));
}
