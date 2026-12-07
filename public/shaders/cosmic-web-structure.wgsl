// ═══════════════════════════════════════════════════════════════════
//  cosmic-web-structure
//  Category: advanced-hybrid
//  Features: voronoi-filaments, structure-tensor, lic-flow,
//            mouse-driven, depth-aware, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-11-19, 2026-11-29, 2026-12-07
//  Ideas: cluster knots where three Voronoi cells meet (F3−F1); LIC follows the true filament tangent (perp of ∇border);
//         void redshift — deep cell interiors cool toward dim red, filaments blue-shift;
//         morphology-density galaxies — blue exponential disks in filaments, redder concentrated ellipticals crowding
//         the knots (§12.2C blackbody); accretion infall — brightness fronts drain along each filament into its knot;
//         shock-heated wake (C read: walls the fronts swept keep a cooling glow); intracluster-medium X-ray halo
//  Rescued 2026-11-19: "filament direction" was the mouse direction; ripple age compared speed-scaled time to absolute start
//  Rescued 2026-11-29: coherency was gated only by an epsilon (quantisation noise read as fully coherent, flat areas as
//         zero → hard blocks and bands); signed flow angle of an axis flipped the hue; normalize(0) NaN directions
//  A packing: ACES display RGBA (alpha = web coverage); C read back as display colour for the shock wake
//  Chunks From: cosmic-web.wgsl, conv-structure-tensor-flow.wgsl
//  Created: 2026-04-18
//  By: Agent CB-16 — Generative & Cosmic Enhancer
// ═══════════════════════════════════════════════════════════════════
//  Cosmic dark-matter filaments rendered through structure-tensor
//  analysis. The filament directions guide Line Integral Convolution
//  flow, creating oriented streaks along the web. Mouse gravity
//  well distorts both the Voronoi field and the tensor eigenvectors.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}

fn voronoi3(p: vec3<f32>) -> vec2<f32> {
    let n = floor(p);
    let f = fract(p);
    var f1 = 1.0;
    var f2 = 1.0;
    for (var k = -1; k <= 1; k++) {
        for (var j = -1; j <= 1; j++) {
            for (var i = -1; i <= 1; i++) {
                let g = vec3<f32>(f32(i), f32(j), f32(k));
                let o = hash3(n + g);
                let r = g + o - f;
                let d = dot(r, r);
                if (d < f1) { f2 = f1; f1 = d; }
                else if (d < f2) { f2 = d; }
            }
        }
    }
    return vec2<f32>(sqrt(f1), sqrt(f2));
}

// Same lattice as voronoi3, also keeping F3: a small F3−F1 means three cells meet (a cluster node).
fn voronoi3n(p: vec3<f32>) -> vec3<f32> {
    let n = floor(p);
    let f = fract(p);
    var f1 = 1.0;
    var f2 = 1.0;
    var f3 = 1.0;
    for (var k = -1; k <= 1; k++) {
        for (var j = -1; j <= 1; j++) {
            for (var i = -1; i <= 1; i++) {
                let g = vec3<f32>(f32(i), f32(j), f32(k));
                let r = g + hash3(n + g) - f;
                let d = dot(r, r);
                if (d < f1) { f3 = f2; f2 = f1; f1 = d; }
                else if (d < f2) { f3 = f2; f2 = d; }
                else if (d < f3) { f3 = d; }
            }
        }
    }
    return sqrt(vec3<f32>(f1, f2, f3));
}

fn fbm(p: vec3<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var shift = vec3<f32>(100.0);
    var p_loop = p;
    for (var i = 0; i < 5; i++) {
        let v_dist = voronoi3(p_loop).x;
        v += a * v_dist;
        p_loop = p_loop * 2.0 + shift;
        a *= 0.5;
    }
    return v;
}

fn sampleLuma(uv: vec2<f32>, pixelSize: vec2<f32>, dx: i32, dy: i32) -> f32 {
    let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
    return dot(textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
}

// 3x3 average of 3x3 Sobel tensors, read from one 5x5 luma window (25 taps; the
// nested form fetched the same positions 108 times).
fn smoothTensor(uv: vec2<f32>, pixelSize: vec2<f32>) -> vec4<f32> {
    var l: array<f32, 25>;
    for (var j = 0; j < 5; j++) {
        for (var i = 0; i < 5; i++) {
            l[j * 5 + i] = sampleLuma(uv, pixelSize, i - 2, j - 2);
        }
    }
    var sum = vec4<f32>(0.0);
    for (var dy = 1; dy <= 3; dy++) {
        for (var dx = 1; dx <= 3; dx++) {
            let c = dy * 5 + dx;
            let gx = (l[c - 4] + 2.0 * l[c + 1] + l[c + 6]) - (l[c - 6] + 2.0 * l[c - 1] + l[c + 4]);
            let gy = (l[c + 4] + 2.0 * l[c + 5] + l[c + 6]) - (l[c - 6] + 2.0 * l[c - 5] + l[c - 4]);
            let Ix2 = gx * gx;
            let Iy2 = gy * gy;
            let Ixy = gx * gy;
            sum += vec4<f32>(Ix2, Iy2, Ixy, 0.0);
        }
    }
    return sum / 9.0;
}

fn lic(uv: vec2<f32>, direction: vec2<f32>, pixelSize: vec2<f32>, steps: i32, stepSize: f32) -> f32 {
    var pos = uv;
    var accum = 0.0;
    var weight = 0.0;
    for (var i = 0; i < steps; i++) {
        let lum = dot(textureSampleLevel(readTexture, u_sampler, pos, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
        let w = 1.0 - f32(i) / f32(steps);
        accum += lum * w;
        weight += w;
        pos += direction * stepSize * pixelSize;
    }
    pos = uv;
    for (var i = 0; i < steps; i++) {
        let lum = dot(textureSampleLevel(readTexture, u_sampler, pos, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
        let w = 1.0 - f32(i) / f32(steps);
        accum += lum * w;
        weight += w;
        pos -= direction * stepSize * pixelSize;
    }
    return accum / max(weight, 0.001);
}

// An orientation is a line, not an arrow: blend axes as double-angle vectors so
// v and -v are the same thing and nothing can cancel to normalize(0).
fn doubleAxis(v: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(v.x * v.x - v.y * v.y, 2.0 * v.x * v.y);
}

// Half-angle of a double-angle vector, returned with x >= 0.
fn axisFromDouble(d: vec2<f32>) -> vec2<f32> {
    let m = length(d);
    if (m < 1e-6) { return vec2<f32>(1.0, 0.0); }
    let c = clamp(d.x / m, -1.0, 1.0);
    return vec2<f32>(sqrt(0.5 + 0.5 * c), sqrt(0.5 - 0.5 * c) * select(1.0, -1.0, d.y < 0.0));
}

// Tanner Helland fit of the Planckian locus (about 1900 K to 12000 K).
fn blackbody(kelvin: f32) -> vec3<f32> {
    let t = kelvin / 100.0;
    let hot = max(t - 60.0, 1.0);
    let r = select(1.2929 * pow(hot, -0.1332), 1.0, t <= 66.0);
    let g = select(1.1299 * pow(hot, -0.0755), 0.3901 * log(t) - 0.6318, t <= 66.0);
    let b = select(0.5432 * log(max(t - 10.0, 1.0)) - 1.1963, 1.0, t >= 66.0);
    return clamp(vec3<f32>(r, g, b), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(6.28318 * (c * t + d));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let uv_screen = vec2<f32>(gid.xy) / res;
    var uv = (uv_screen - 0.5) * vec2<f32>(res.x / res.y, 1.0) + 0.5;
    let time = u.config.x * u.zoom_params.z;
    let pixelSize = 1.0 / res;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Parameters
    let warpStrength = u.zoom_params.x;
    let density = u.zoom_params.y * (1.0 + bass * 0.35);
    let licSteps = i32(mix(8.0, 24.0, u.zoom_params.w));
    let coherencyBoost = mix(0.5, 4.0, u.zoom_params.w);

    // Mouse gravity well
    let mouseRaw = u.zoom_config.yz;
    var mouse = (mouseRaw - 0.5) * vec2<f32>(res.x / res.y, 1.0) + 0.5;
    let toMouse = mouse - uv;
    let distMouse = length(toMouse);
    let dirToMouse = select(vec2<f32>(0.0), normalize(toMouse), distMouse > 0.001);
    let pullStrength = 0.3 * smoothstep(0.8, 0.0, distMouse);
    uv += dirToMouse * pullStrength;

    // ═══ Cosmic Web Voronoi ═══
    var p = vec3<f32>(uv * 3.0, time * 0.1);
    let warp = fbm(p);
    p += vec3<f32>(warp * warpStrength);

    let v3 = voronoi3n(p);
    let v = v3.xy;
    let border = v.y - v.x;
    // Idea 1: cluster knots — galaxies gather where three cells (three filaments) meet.
    let knot = smoothstep(0.22, 0.0, v3.z - v3.x) * (0.8 + mids * 0.6);
    // Idea 2: filament tangent from the border field's gradient (forward differences, 2 extra lookups).
    let eps = 0.02;
    let vx = voronoi3(p + vec3<f32>(eps, 0.0, 0.0));
    let vy = voronoi3(p + vec3<f32>(0.0, eps, 0.0));
    let gradB = vec2<f32>((vx.y - vx.x) - border, (vy.y - vy.x) - border);
    let tangent = select(vec2<f32>(1.0, 0.0), normalize(vec2<f32>(-gradB.y, gradB.x)), length(gradB) > 1e-5);
    let filament = 1.0 / (border * 10.0 + 0.05);
    let webDensity = smoothstep(0.0, 1.0, filament * density);

    // ═══ Structure Tensor ═══
    let tensor = smoothTensor(uv_screen, pixelSize);
    let Jxx = tensor.x;
    let Jyy = tensor.y;
    let Jxy = tensor.z;
    let trace = Jxx + Jyy;
    let det = Jxx * Jyy - Jxy * Jxy;
    let diff = sqrt(max((Jxx - Jyy) * (Jxx - Jyy) + 4.0 * Jxy * Jxy, 0.0));
    let lambda1 = (trace + diff) * 0.5;
    let lambda2 = (trace - diff) * 0.5;

    // Major eigen-axis of the tensor, in double-angle form.
    let tensorAxis = select(vec2<f32>(1.0, 0.0), vec2<f32>(Jxx - Jyy, 2.0 * Jxy) / max(diff, 1e-9), diff > 1e-9);

    let coherency = select(0.0, (lambda1 - lambda2) / (lambda1 + lambda2 + 0.0001), lambda1 + lambda2 > 0.0001);
    // Coherency is a ratio: a one-step quantisation gradient scores as high as a
    // real edge. Fade it in with gradient energy.
    let energy = smoothstep(0.00022, 0.0016, trace);
    let boostedCoherency = pow(clamp(coherency, 0.0, 1.0), 1.0 / coherencyBoost) * energy;

    // Blend filament direction with tensor eigenvector
    let filamentDir = tangent;
    var flowAxis = mix(tensorAxis, doubleAxis(filamentDir), webDensity * 0.5);

    // Ripple turbulence
    var rippleTurb = vec2<f32>(0.0);
    let rippleCount = u32(u.config.y);
    for (var i: u32 = 0u; i < min(rippleCount, 50u); i = i + 1u) {
        let ripple = u.ripples[i];
        let rPos = ripple.xy;
        let rStart = ripple.z;
        let rElapsed = u.config.x - rStart;
        if (rElapsed > 0.0 && rElapsed < 3.0) {
            let rDist = length(uv_screen - rPos);
            let wave = exp(-pow((rDist - rElapsed * 0.3) * 8.0, 2.0));
            let turbAngle = atan2(uv_screen.y - rPos.y, uv_screen.x - rPos.x) + rElapsed * 3.0;
            rippleTurb += vec2<f32>(cos(turbAngle), sin(turbAngle)) * wave * (1.0 - rElapsed / 3.0);
        }
    }
    let turbMag = length(rippleTurb);
    if (turbMag > 1e-5) {
        flowAxis = mix(flowAxis, doubleAxis(rippleTurb / turbMag), 2.0 * turbMag / (1.0 + 2.0 * turbMag));
    }
    let eigenvec = axisFromDouble(flowAxis);

    // LIC along filament-tensor direction
    let licValue = lic(uv_screen, eigenvec, pixelSize, licSteps, 1.5);

    // Color by filament density and flow direction
    let colVoid = vec3<f32>(0.05, 0.0, 0.1);
    var colFilament = vec3<f32>(0.2, 0.6, 1.0);
    let colCore = vec3<f32>(1.0, 1.0, 1.0);

    // Same purple / teal / green range as before, continuous across every axis.
    let flowAngle = 0.5 - 0.25 * flowAxis.x;
    let flowColor = palette(flowAngle, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.0, 0.33, 0.67));

    // Idea 3: void redshift — far from any wall the void reddens and dims; dense walls blue-shift.
    let voidDepth = smoothstep(0.05, 0.6, border);
    let colVoidDeep = vec3<f32>(0.09, 0.012, 0.03);
    var color = mix(mix(colVoid, colVoidDeep, voidDepth), colFilament * vec3<f32>(0.85, 1.0, 1.15), webDensity);
    color = mix(color, colCore, smoothstep(0.8, 1.0, webDensity));
    color = mix(color, flowColor, boostedCoherency * 0.5);
    color = color * (0.3 + 0.7 * boostedCoherency) * (0.5 + 0.5 * licValue);
    // Idea 3 (cont.): the redshift also tints what the flow palette laid over the void.
    color *= mix(vec3<f32>(1.0), vec3<f32>(1.15, 0.5, 0.55), voidDepth * (1.0 - webDensity) * 0.7);
    // Knots glow on top of the LIC-modulated web (not multiplied away in flat image regions).
    color += vec3<f32>(1.0, 0.85, 0.65) * knot * webDensity * (0.6 + treble * 0.3);

    // ── Idea 4: accretion infall ────────────────────────────────
    // F3−F1 is zero at a cluster knot and grows along each filament away from it,
    // so a front of constant phase k·(F3−F1) + ω·t slides toward the knot.
    let toNode = v3.z - v3.x;
    let onWall = smoothstep(0.15, 0.015, border);
    let front = pow(0.5 + 0.5 * sin(toNode * 26.0 + time * 4.0), 5.0);
    let infall = front * onWall * smoothstep(0.03, 0.16, toNode);
    color += vec3<f32>(0.45, 0.72, 1.0) * infall * (0.48 + bass * 0.4);

    // ── Idea 5: morphology-density galaxies ─────────────────────
    // One galaxy per cell of a screen-space lattice, seen only where there is
    // matter. Dense knots hold more of them and they are old: warmer blackbody,
    // concentrated Sersic n≈2 profile. Filaments hold young blue n=1 disks.
    let gScale = 10.0;
    let gp = uv * 3.0 * gScale;
    let gh = hash3(vec3<f32>(floor(gp), 17.0));
    let rel = fract(gp) - 0.25 - 0.5 * gh.xy;
    let cluster = smoothstep(0.42, 0.08, toNode);
    let pxG = gScale * 3.0 / res.y;
    // Disks are inclined (squashed along a random axis); ellipticals stay round.
    let tilt = normalize(hash3(vec3<f32>(floor(gp), 53.0)).xy - 0.5 + vec2<f32>(1e-4, 0.0));
    let incl = vec2<f32>(dot(rel, tilt), dot(rel, vec2<f32>(-tilt.y, tilt.x)) * mix(2.1, 1.15, cluster));
    let rr = length(incl);
    let scaleR = max(0.1, pxG * 0.85);
    let profile = mix(exp(-rr / scaleR), exp(-2.4 * sqrt(rr / (scaleR * 0.8))), cluster);
    let present = step(gh.z, 0.38 + 0.5 * cluster);
    let galaxy = profile * present * smoothstep(0.25, 0.14, length(rel))
               * smoothstep(0.14, 0.02, border) * (0.55 + 0.9 * fract(gh.z * 17.0));
    let starTint = blackbody(mix(12000.0, 3600.0, cluster));
    color += starTint * starTint * galaxy * (2.8 + treble * 1.0);

    // ── Idea 7: intracluster-medium X-ray halo ──────────────────
    // Rich clusters sit in a smooth halo of hot gas: a beta-model profile
    // 1/(1+(r/rc)^2) around each node, with r = F3−F1 (the node distance the
    // web already has). Diffuse soft-X-ray false colour, unlike the sharp knot;
    // weighted by the matter there, bass inflates the core radius.
    let rc = 0.075 * (1.0 + bass * 0.3);
    let rr2 = toNode / rc;
    let halo = 1.0 / (1.0 + rr2 * rr2);
    color += vec3<f32>(0.62, 0.36, 0.85) * halo * (0.12 + 0.3 * webDensity) * (0.8 + mids * 0.4);

    var outRGB = acesToneMap(color * 0.8);

    // ── Idea 6: shock-heated wake (THE READ) ─────────────────────
    // Each accretion front (Idea 4) is a shock: the gas it sweeps over is
    // heated, then cools after it has passed. Last frame's display colour (A
    // holds ACES display RGBA, so C is display space) is held on the walls only,
    // only where it was blue (front/filament light), blue fading first so the
    // wake cools toward violet-amber. max(): a still pixel (C == now) can never
    // brighten, zero C adds nothing; history far brighter than this frame (a
    // foreign picture after a slot switch) is dropped by the lead gate.
    let cMax = vec2<i32>(res) - vec2<i32>(1);
    let prev = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), cMax), 0).rgb;
    let blueHist = smoothstep(0.0, 0.10, prev.b - max(1.1 * prev.r, 0.8 * prev.g));
    let held = prev * vec3<f32>(0.99, 0.97, 0.935);
    let lead = dot(held - outRGB, vec3<f32>(0.2126, 0.7152, 0.0722));
    let sheath = smoothstep(0.26, 0.03, border);   // the wall plus the gas sheath around it
    let wakeW = blueHist * sheath * (1.0 - smoothstep(0.12, 0.25, lead));
    outRGB = max(outRGB, held * wakeW);

    let alpha = clamp(0.25 + 0.75 * max(max(webDensity, knot), galaxy), 0.0, 1.0);
    let outC = vec4<f32>(outRGB, alpha);
    textureStore(writeTexture, coord, outC);
    textureStore(dataTextureA, coord, outC);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv_screen, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
