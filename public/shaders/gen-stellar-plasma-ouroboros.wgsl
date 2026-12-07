// ----------------------------------------------------------------
// Stellar Plasma-Ouroboros
// Category: generative
// Features: raymarched, OkLab-color-mixing, blackbody-palette,
//           Fresnel-rim-lighting, audio-reactive, depth-aware,
//           upgraded-rgba, mouse-driven
// Upgraded: 2026-06-28 — Visualist Batch (OkLab + blackbody + Fresnel)
// Upgraded: 2026-10-19, 2026-11-28, 2026-12-07
// Ideas: peristaltic plasma bolus hinging the scale plates outward;
//        seam light leaking through the hex gaps, gated by the bolus phase;
//        scale-edge sputter aurora; magnetotail streamer ribbons;
//        glass scales transmit the plasma river (§12.2F Fresnel–Schlick + Beer–Lambert chord);
//        plasma corona in-scatter around the coil (§12.2F soft inverse-square, HG phase);
//        scale circuli (growth rings in the hex frame); counter-propagating Alfvén ripple on the magnetotail;
//        annealing-glass afterglow (per-channel lag of the glass through C); coronal loops over the bolus
// A packing: display RGBA (ACES); alpha = shell/glow/corona coverage, 0.85 void; C read back as display colour (afterglow)
// ----------------------------------------------------------------

#include "_prelude.wgsl"
// zoom_params: x=Scale Density, y=Plasma Intensity, z=Anomaly Gravity, w=Time Warp

// --- UTILS ---
fn rotate2D(angle: f32) -> mat2x2<f32> {
    let c = cos(angle);
    let s = sin(angle);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yxx) * q.zyx);
}

fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,0.0)), f - vec3<f32>(0.0,0.0,0.0)),
                dot(hash3(i + vec3<f32>(1.0,0.0,0.0)), f - vec3<f32>(1.0,0.0,0.0)), u.x),
            mix(dot(hash3(i + vec3<f32>(0.0,1.0,0.0)), f - vec3<f32>(0.0,1.0,0.0)),
                dot(hash3(i + vec3<f32>(1.0,1.0,0.0)), f - vec3<f32>(1.0,1.0,0.0)), u.x), u.y),
        mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,1.0)), f - vec3<f32>(0.0,0.0,1.0)),
                dot(hash3(i + vec3<f32>(1.0,0.0,1.0)), f - vec3<f32>(1.0,0.0,1.0)), u.x),
            mix(dot(hash3(i + vec3<f32>(0.0,1.0,1.0)), f - vec3<f32>(0.0,1.0,1.0)),
                dot(hash3(i + vec3<f32>(1.0,1.0,1.0)), f - vec3<f32>(1.0,1.0,1.0)), u.x), u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var bp = p;
    var amp = 0.5;
    for(var i=0; i<4; i++) {
        f += amp * noise(bp);
        bp *= 2.0;
        amp *= 0.5;
    }
    return f;
}

fn sdHexPrism(p: vec3<f32>, h: vec2<f32>) -> f32 {
    let k = vec3<f32>(-0.8660254, 0.5, 0.57735);
    var p_abs = abs(p);
    p_abs.x -= 2.0 * min(dot(k.xy, p_abs.xy), 0.0) * k.x;
    p_abs.y -= 2.0 * min(dot(k.xy, p_abs.xy), 0.0) * k.y;
    let d1 = length(p_abs.xy - vec2<f32>(clamp(p_abs.x, -k.z * h.x, k.z * h.x), h.x)) * sign(p_abs.y - h.x);
    let d2 = p_abs.z - h.y;
    return min(max(d1, d2), 0.0) + length(max(vec2<f32>(d1, d2), vec2<f32>(0.0)));
}

fn sdCylinder(p: vec3<f32>, c: vec2<f32>) -> f32 {
    // Tube along z (the coil axis); HEAD used p.xz, which drew a vertical pillar.
    return length(p.xy) - c.x;
}

fn pModPolar(p: vec2<f32>, repetitions: f32) -> vec2<f32> {
    let angle = 6.2831853 / repetitions;
    let a = atan2(p.y, p.x) + angle / 2.0;
    let r = length(p);
    let c = floor(a / angle);
    let a_mod = (a % angle + angle) % angle - angle / 2.0;
    return vec2<f32>(cos(a_mod) * r, sin(a_mod) * r);
}

// ─── OkLab color utilities ───
fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(2.2));
}
fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(1.0 / 2.2));
}
// HEAD wrote these matrices row-by-row into column-major mat3x3 (transposed) and used the
// forward M2 again instead of its inverse on the way back → green-tinted garbage. Rows are
// now wrapped in transpose(), and oklab_to_linear uses M2⁻¹. (M1 is the XYZ→LMS form; the
// pair stays mutually inverse, which is all the mix needs.)
fn linear_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let lms = transpose(mat3x3<f32>(
        0.8189330101, 0.3618667424, -0.1288597137,
        0.0329845436, 0.9293118715,  0.0361456387,
        0.0482003018, 0.2643662691,  0.6338517070
    )) * c;
    let lms_ = sign(lms) * pow(abs(lms), vec3<f32>(1.0 / 3.0));
    return transpose(mat3x3<f32>(
        0.2104542553,  0.7936177850, -0.0040720468,
        1.9779984951, -2.4285922050,  0.4505937099,
        0.0259040371,  0.7827717662, -0.8086757660
    )) * lms_;
}
fn oklab_to_linear(c: vec3<f32>) -> vec3<f32> {
    let lms_ = transpose(mat3x3<f32>(
        1.0,  0.3963377774,  0.2158037573,
        1.0, -0.1055613458, -0.0638541728,
        1.0, -0.0894841775, -1.2914855480
    )) * c;
    let lms = lms_ * lms_ * lms_;
    return max(transpose(mat3x3<f32>(
        1.2270138511, -0.5577992887,  0.2812561490,
       -0.0405801784,  1.1122568696, -0.0716766787,
       -0.0763812845, -0.4214819784,  1.5861632204
    )) * lms, vec3<f32>(0.0));
}
fn oklab_mix(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    let a_ok = linear_to_oklab(srgb_to_linear(a));
    let b_ok = linear_to_oklab(srgb_to_linear(b));
    return linear_to_srgb(oklab_to_linear(mix(a_ok, b_ok, t)));
}

// ─── Blackbody palette ───
fn blackbody(t: f32) -> vec3<f32> {
    let temp = clamp(t, 0.0, 1.0);
    let r = 1.0;
    let g = mix(0.3, 1.0, smoothstep(0.0, 0.5, temp));
    let b = mix(0.0, 0.8, smoothstep(0.3, 1.0, temp));
    return vec3<f32>(r, g, b) * (0.5 + temp * 0.5);
}

// ─── Fresnel rim lighting ───
fn fresnel_rim(n: vec3<f32>, viewDir: vec3<f32>, power: f32) -> f32 {
    return pow(1.0 - max(dot(n, viewDir), 0.0), power);
}

// IDEA 1: peristaltic bolus envelope. Soft pulse, period 16 z-units, travelling +z.
fn bolusAt(z: f32, time: f32) -> f32 {
    let w = fract(z * 0.0625 - time) - 0.5;
    return exp(-w * w * 30.0);
}

// IDEA 5: Schlick reflectance for glass scales (n = 1.5 → F0 = 0.04).
fn schlickF(cosI: f32) -> f32 {
    let m = 1.0 - clamp(cosI, 0.0, 1.0);
    let m2 = m * m;
    return 0.04 + 0.96 * m2 * m2 * m;
}

// IDEA 6: Henyey–Greenstein phase, normalised so g=0 → 1.
fn hgPhase(cosT: f32, g: f32) -> f32 {
    let g2 = g * g;
    return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * g * cosT, 1e-3), 1.5);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(f32(id.x), f32(id.y));
    if (fragCoord.x >= res.x || fragCoord.y >= res.y) { return; }

    // Row 0 = screen top: flip so +Y is up (mouse flipped to match below).
    var uv = (fragCoord * 2.0 - res) / res.y;
    uv.y = -uv.y;

    let scaleDensity = u.zoom_params.x;
    let plasmaIntensity = u.zoom_params.y;
    let anomalyGravity = u.zoom_params.z;
    let timeWarp = u.zoom_params.w;

    let time = u.config.x * timeWarp * 0.2;
    let audioReactivity = plasmaBuffer[0].x; // bass
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    var ro = vec3<f32>(0.0, 0.0, -10.0);
    var rd = normalize(vec3<f32>(uv, 1.0));

    // Mouse Y-flipped: screen-top (zoom_config.z=0) = +Y/up
    let mouseX = (u.zoom_config.y * 2.0 - 1.0) * res.x / res.y;
    let mouseY = (1.0 - u.zoom_config.z * 2.0);
    let mousePos = vec3<f32>(mouseX * 8.0, mouseY * 8.0, 0.0);

    let mouseDist = distance(ro + rd * 10.0, mousePos);
    if (mouseDist > 0.1) {
        rd = normalize(rd + (mousePos - (ro + rd * 10.0)) * (anomalyGravity * 0.1 / mouseDist));
    }

    var col = vec3<f32>(0.0);
    var t = 0.0;
    var d = 0.0;
    var glow = vec3<f32>(0.0);
    var hitPlasma = false;
    var surfaceNormal = vec3<f32>(0.0);
    var hitSurface = false;
    var hitT = 0.0;
    var seamCov = 0.0;
    var corona = vec3<f32>(0.0);
    var coronaCov = 0.0;
    var loops = vec3<f32>(0.0);
    // Slider is a ring count; a fractional count (e.g. the 0.5 default the app sends when no
    // params are saved) tears pModPolar, so snap to whole plates.
    let ringCount = max(floor(scaleDensity + 0.5), 1.0);

    for (var i = 0; i < 100; i++) {
        var p = ro + rd * t;

        let pathDistort = vec3<f32>(sin(p.z * 0.2 + time) * 3.0, cos(p.z * 0.2 + time * 0.8) * 3.0, 0.0);
        p -= pathDistort;

        let rotA = p.z * 0.1 + time * 0.5;
        let rot1 = rotate2D(rotA);
        let temp_p_xy = rot1 * p.xy;
        p.x = temp_p_xy.x;
        p.y = temp_p_xy.y;

        let cylD = sdCylinder(p, vec2<f32>(2.0, 0.0));

        var q = p;
        q.z = fract(q.z * (ringCount / 10.0)) - 0.5;
        let polar_xy = pModPolar(q.xy, ringCount);
        q.x = polar_xy.x;
        q.y = polar_xy.y;

        q.x -= 2.0;

        // IDEA 1: as the bolus passes, each plate hinges about its inner edge
        // (z tilt proportional to radial offset) and swings outward.
        let bolus = bolusAt(p.z, time);
        let hinge = bolus * (0.35 + 0.25 * mids);
        q.z += (q.x + 0.5) * hinge;
        q.x -= hinge * 0.35;

        let hexD = sdHexPrism(q, vec2<f32>(0.5, 0.1));

        d = max(cylD, -hexD);

        let innerPlasma = sdCylinder(p, vec2<f32>(1.8, 0.0));

        // ── Idea 6: plasma corona. The river is a line source on the coil axis; the
        // ionised sheath around the coil scatters it toward the eye. Soft inverse-square
        // in the distance to the axis, HG forward phase between rd and the light direction
        // (world-space direction from the axis to the sample), weighted by step length.
        let rAx = length(p.xy);
        let toAxLocal = -p.xy / max(rAx, 1e-3);
        let toAx = toAxLocal * rot1; // inverse rotation (transpose) back to world xy
        let cosT = dot(rd, -vec3<f32>(toAx, 0.0)); // light travels from axis outward
        let srcI = (0.9 + 1.2 * bolusAt(p.z, time)) * (1.0 + audioReactivity * 0.6);
        let rOut = max(rAx - 1.8, 0.0);
        let coronaL = srcI / (rOut * rOut * 1.5 + 0.5);
        let stepLen = max(d * 0.5, 0.02);
        let coronaD = coronaL * hgPhase(cosT, 0.55) * stepLen * 0.03 * plasmaIntensity;
        // ionised sheath scatters blue-violet against the amber glass
        corona += vec3<f32>(0.35, 0.55, 1.2) * (0.8 + 0.6 * bolusAt(p.z, time)) * coronaD;
        coronaCov += coronaD;

        // ── Idea 10 (2026-12-07): coronal loops over the bolus. A magnetic loop
        // arches out of the seam between two neighbouring rings and lands on the
        // next seam: a half-circle in this plate sector's (radius, z) plane, apex
        // over the plate centre, outside the shell only. Lit while the bolus passes
        // (prominences threading the scales); treble tightens and brightens them.
        let cellLen = 10.0 / ringCount;
        let zl = q.z * cellLen;
        let loopR = 0.5 * cellLen;
        let dLoop = abs(length(vec2<f32>(rAx - 2.0, zl)) - loopR);
        let inSector = exp(-polar_xy.y * polar_xy.y * 30.0);
        let outside = smoothstep(2.0, 2.06, rAx);
        let loopBolus = bolusAt(p.z, time);
        let tube = exp(-dLoop * (14.0 + 10.0 * treble));
        loops += blackbody(0.55 + 0.4 * loopBolus) * tube * inSector * outside
               * loopBolus * stepLen * 2.4 * plasmaIntensity * (0.7 + 0.6 * treble)
               * smoothstep(2.0, 7.0, t); // loops grazing the lens read as streaks

        if (d < 0.01) {
            let n_fbm = fbm(p * 2.0 + vec3<f32>(0.0, 0.0, time * 2.0));
            // OkLab mix between cool and hot tones
            let cool = vec3<f32>(0.1, 0.2, 0.3);
            let hot = blackbody(0.6 + n_fbm * 0.4);
            // n_fbm is signed; an unclamped t extrapolated past `cool` into negative
            // linear light (pale-green NaN-ish wash). Clamp the mix weight.
            col = oklab_mix(cool, hot, clamp(0.5 + n_fbm * 1.4, 0.0, 1.0));
            // Local tube normal (rotated back to world); HEAD used normalize(p) incl. z.
            let nL = normalize(p.xy);
            let nW = normalize(vec3<f32>(nL * rot1, 0.0));
            let refl = reflect(rd, nW);
            col += textureSampleLevel(readTexture, u_sampler, refl.xy, 0.0).rgb * 0.5;

            // ── Idea 5: glass scales. Fresnel–Schlick splits the plate into a reflected part
            // (the surface colour above) and a transmitted part: the plasma river under the
            // plate, seen through the glass with Beer–Lambert absorption over the chord
            // shell-thickness / cos(theta). Grazing plates go mirror-dark, face-on plates glow
            // amber-through with the core's blackbody colour; the bolus heats what shows through.
            // Each scale is a cabochon: thin glass at the seam, thickest mid-plate, so plate
            // edges glow bright and centres sink to deep amber.
            let cosI = abs(dot(rd, nW));
            let F = schlickF(cosI);
            let plateThick = 0.06 + 0.34 * smoothstep(0.0, 0.35, hexD);
            let chord = plateThick / max(cosI, 0.2);
            let sigma = vec3<f32>(1.1, 2.6, 5.5); // amber glass: passes red, eats blue
            let transm = exp(-sigma * chord);
            let n_core = fbm(p * 5.0 - vec3<f32>(0.0, 0.0, time * 5.0 + audioReactivity * 10.0));
            let coreEm = blackbody(0.35 + 0.45 * bolus + 0.35 * n_core) * (1.0 + 2.4 * bolus) * plasmaIntensity * 0.6;
            col = col * (0.18 + F * 1.6) + coreEm * transm * (1.0 - F);

            // IDEA 2: seam light. Plasma leaks through the hex gaps: |hexD| contour,
            // ember between boluses, hot while the bolus passes.
            let seamGate = exp(-abs(hexD) * 14.0);
            let seamAmp = 0.25 + 1.6 * bolus;
            let seamCol = blackbody(0.75 + 0.25 * bolus) * (0.6 + 0.8 * n_fbm);
            col += seamCol * seamGate * seamAmp * (plasmaIntensity * 0.4) * (1.0 + treble * 0.5);
            // ── Idea: scale circuli. Concentric growth rings in the hex plate's
            // own frame. Face-on glass (low Fresnel) shows them; the seam stays.
            let circArg = length(q.xy) * 34.0;
            let circ = pow(0.5 + 0.5 * sin(circArg), 10.0);
            col += vec3<f32>(1.0, 0.72, 0.28) * circ * (0.08 + 0.14 * bolus) * (1.0 - F);
            // IDEA 3: sputter aurora from charged scale edges.
            let edgeSpark = pow(1.0 - smoothstep(0.0, 0.1, abs(hexD)), 2.0);
            let sputter = pow(0.5 + 0.5 * sin(p.z * 18.0 - time * 11.0 + n_fbm * 5.0), 4.0);
            col += vec3<f32>(0.32, 0.9, 1.0) * edgeSpark * sputter * (0.22 + treble * 0.28);
            seamCov = seamGate * clamp(seamAmp, 0.0, 1.0);
            hitSurface = true;
            hitT = t;

            surfaceNormal = nW;
            break;
        }

        if (innerPlasma < 0.1) {
            hitPlasma = true;
            let n_plasma = fbm(p * 5.0 - vec3<f32>(0.0, 0.0, time * 5.0 + audioReactivity * 10.0));
            let plasmaBB = blackbody(0.4 + n_plasma * 0.6);
            glow += plasmaBB * (0.05 * plasmaIntensity) / (abs(innerPlasma - n_plasma) + 0.05);
            // IDEA 4: magnetotail streamers running along the inner plasma river.
            let tail = smoothstep(0.7, 4.0, abs(p.z)) * exp(-abs(length(p.xy) - 1.8) * 8.0);
            let streamer = pow(0.5 + 0.5 * sin(p.z * 6.0 + atan2(p.y, p.x) * 5.0 - time * 5.0), 3.0);
            glow += vec3<f32>(0.25, 0.55, 1.0) * tail * streamer * 0.02 * (1.0 + audioReactivity * 0.8);
            // ── Idea: counter-propagating Alfvén ripple on the same magnetotail.
            let alfven = pow(0.5 + 0.5 * sin(-p.z * 3.2 + atan2(p.y, p.x) * 5.0 - time * 2.1), 8.0);
            glow += vec3<f32>(0.75, 0.4, 1.0) * tail * alfven * 0.015 * (0.6 + mids * 0.7);
        }

        t += d * 0.5;
        if (t > 50.0) { break; }
    }

    if (!hitPlasma && d >= 0.01) {
        // fbm is signed; pow(neg, 10) is NaN on real GPUs and would erase the corona added below.
        let stars = pow(max(fbm(rd * 100.0), 0.0), 10.0);
        col = vec3<f32>(stars);
    }

    col += glow + corona + loops;

    // Fresnel rim on the ouroboros structure
    if (length(surfaceNormal) > 0.01) {
        let viewDir = -rd;
        let rim = fresnel_rim(surfaceNormal, viewDir, 2.0 + audioReactivity * 2.0);
        let rimCol = blackbody(0.5 + audioReactivity * 0.5) * rim * 0.4;
        col += rimCol;
    }

    // ACES display (exposure 0.8 keeps the old clamp look close while HDR glow rolls off)
    let hdrLuma = dot(max(glow, vec3<f32>(0.0)), vec3<f32>(0.299, 0.587, 0.114));
    let glowA = 1.0 - exp(-1.5 * hdrLuma);
    let coronaA = 1.0 - exp(-2.0 * coronaCov);
    let cover = max(max(max(select(0.0, 1.0, hitSurface), glowA), seamCov), coronaA);
    let alpha = mix(0.85, 1.0, clamp(cover, 0.0, 1.0));
    col = acesToneMap(max(col, vec3<f32>(0.0)) * 0.8);

    // ── Idea 9 (2026-12-07): annealing-glass afterglow (THE READ). Amber glass the
    // bolus has just heated stays hot and cools slowly, red last: per-channel lag of
    // the glass's own previous display colour (C = last frame's ACES display RGBA,
    // exact load, static camera → same texel), k = (0.985, 0.95, 0.88) per frame.
    // Only on glass hits and only warm (amber, R > B) history, so the blue corona and
    // the void never smear. History may only run a little ahead of the present
    // (|C − now| ≤ ~0.3): a foreign picture left in C by a slot switch, or a plate
    // that swung away, differs by more and is dropped at once; a real afterglow is
    // capped at that lead and fades as the glass cools. max(now, C·k), k < 1: bounded,
    // a no-op on a zero C, and a still frame is unchanged.
    if (hitSurface) {
        let prevC = clamp(textureLoad(dataTextureC, vec2<i32>(id.xy), 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
        let amber = smoothstep(0.0, 0.08, prevC.r - prevC.b);
        let dPrev = abs(prevC - col);
        let lead = 1.0 - smoothstep(0.12, 0.32, max(dPrev.r, max(dPrev.g, dPrev.b)));
        let held = prevC * vec3<f32>(0.985, 0.95, 0.88) * amber * lead;
        col = max(col, held);
    }

    let outCol = vec4<f32>(col, alpha);
    textureStore(writeTexture, vec2<i32>(id.xy), outCol);
    textureStore(dataTextureA, vec2<i32>(id.xy), outCol);
    // Truthful depth from the march distance (near = 1, miss = 0)
    let depth = select(0.0, clamp(1.0 - hitT / 50.0, 0.0, 1.0), hitSurface);
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
