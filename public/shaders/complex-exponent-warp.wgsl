// ═══════════════════════════════════════════════════════════════════
//  Complex Exponent Warp
//  Category: distortion
//  Features: mouse-driven, audio-reactive, upgraded-rgba,
//            complex-math, domain-warp, depth-aware, aces-tone-map,
//            julia-orbit-trap, sdf-cardioid, newton-fractal
//  Upgraded: 2026-10-19, 2026-11-29, 2026-12-07
//  Ideas: 1) Riemann-sheet crossfade at the atan2 cut 2) conformal magnification shading (|dz^w/dz| blur + brightness) 3) mirrored-repeat tiling
//         4) conformal grid (iso-arg / iso-log|z^w| contours) 5) exponent dispersion (red sampled through w·(1+δ))
//         6) enhanced phase-portrait relief (modulus/argument sawtooth per grid tile) 7) mirror-joint bevel along the repeat folds
//         8) iterated-map echo (C read back at the mapped coordinate: a faint z^(w²) second iterate that lags the moving map)
//         9) domain-colouring phase hue around the branch point
//  A packing: ACES display RGBA (C = last frame's display colour, read back at the mapped uv by Idea 8)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);  // floor: was `let u`, shadowing the uniform block
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), s.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), s.x), s.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var s = 0.0;
    var a = 0.5;
    var f = 1.0;
    for (var i = 0; i < oct; i = i + 1) {
        s += a * valueNoise(p * f);
        f *= 2.0;
        a *= 0.5;
    }
    return s;
}
fn fbmWarp(p: vec2<f32>, t: f32) -> vec2<f32> {
    var q = vec2<f32>(fbm(p + vec2<f32>(0.0, 0.0), 3),
                      fbm(p + vec2<f32>(5.2, 1.3), 3));
    q += t * 0.1;
    var r = vec2<f32>(fbm(p + 3.0 * q + vec2<f32>(1.7, 9.2), 3),
                      fbm(p + 3.0 * q + vec2<f32>(8.3, 2.8), 3));
    return r;
}
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn cmul(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}
fn cdiv(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let d = max(b.x * b.x + b.y * b.y, 0.0001);
    return vec2<f32>((a.x * b.x + a.y * b.y) / d, (a.y * b.x - a.x * b.y) / d);
}
// z^w on an explicit sheet: angle may be atan2(z) (principal) or atan2(z) ± 2π.
fn complex_pow(r_in: f32, angle: f32, w: vec2<f32>) -> vec2<f32> {
    let r = max(r_in, 0.0001);
    let ln_z = vec2<f32>(log(r), angle);
    let exponent = cmul(w, ln_z);
    let mag = exp(clamp(exponent.x, -16.0, 16.0));  // floor: overflow → inf/NaN at large |w|
    return vec2<f32>(mag * cos(exponent.y), mag * sin(exponent.y));
}

// Idea 3: mirrored-repeat (triangle-wave) fold instead of fract → seamless lattice.
fn mirrorRepeat(x: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(1.0) - abs(vec2<f32>(1.0) - fract(x * 0.5) * 2.0);
}

// Chromatic-split sample of one sheet, with a software LOD (no mips on readTexture):
// a rotated 4-tap box whose radius grows with the conformal stretch (Idea 2).
// `foot` is the analytic footprint in source texels per screen pixel.
fn sampleSheet(fuv: vec2<f32>, ca: vec2<f32>, foot: f32) -> vec3<f32> {
    let texDims = vec2<f32>(textureDimensions(readTexture));
    let blurTexels = clamp((foot - 2.0) * 0.5, 0.0, 6.0);
    let blurUV = blurTexels / max(texDims, vec2<f32>(1.0));
    let c0 = clamp(fuv, vec2<f32>(0.0), vec2<f32>(1.0));
    let r = textureSampleLevel(readTexture, u_sampler, clamp(c0 + ca, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, c0, 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, clamp(c0 - ca * 0.7, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
    var col = vec3<f32>(r, g, b);
    if (blurTexels > 0.1) {
        var acc = vec3<f32>(0.0);
        let o1 = vec2<f32>(0.5, 1.0) * blurUV;
        let o2 = vec2<f32>(-1.0, 0.5) * blurUV;
        acc += textureSampleLevel(readTexture, u_sampler, clamp(c0 + o1, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        acc += textureSampleLevel(readTexture, u_sampler, clamp(c0 - o1, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        acc += textureSampleLevel(readTexture, u_sampler, clamp(c0 + o2, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        acc += textureSampleLevel(readTexture, u_sampler, clamp(c0 - o2, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        // Eased in over the first texel: no step where the blur starts, and the
        // channel split survives wherever the map is not really compressing.
        col = mix(col, (col + acc) * 0.2, smoothstep(0.1, 1.6, blurTexels));
    }
    // Past the reach of the taps the pull-back converges to a coarse four-tap
    // mean of the picture (standing in for the last mip level) instead of sparkling.
    let tail = smoothstep(14.0, 72.0, foot);
    if (tail > 0.0) {
        var mean = textureSampleLevel(readTexture, u_sampler, vec2<f32>(0.25, 0.25), 0.0).rgb;
        mean += textureSampleLevel(readTexture, u_sampler, vec2<f32>(0.75, 0.25), 0.0).rgb;
        mean += textureSampleLevel(readTexture, u_sampler, vec2<f32>(0.25, 0.75), 0.0).rgb;
        mean += textureSampleLevel(readTexture, u_sampler, vec2<f32>(0.75, 0.75), 0.0).rgb;
        col = mix(col, mean * 0.25, tail);
    }
    return col;
}

// Everything that depends on which Riemann sheet z^w is read from. Idea 1 blends
// all of it with one weight, so no term can jump across the atan2 cut.
struct SheetCtx {
    z: vec2<f32>,
    zr: f32,
    w: vec2<f32>,
    rotation: vec2<f32>,
    dispDelta: f32,
    aspect: f32,
    outScale: f32,
    dzPix: f32,       // z units per screen pixel
    texScale: f32,    // source texels per output uv unit
    bevelPx: f32,     // mirror-joint width in screen pixels
};
struct Sheet {
    uvOut: vec2<f32>,
    disp: vec2<f32>,
    foot: f32,
    bright: f32,
    radius: f32,
    grid: f32,
    relief: f32,
    bevel: f32,
    hue: vec3<f32>,
};

fn evalSheet(c: SheetCtx, angle: f32) -> Sheet {
    var s: Sheet;
    let raw = complex_pow(c.zr, angle, c.w);

    // w·ln z is already known, so neither atan2 nor log of z^w is needed below.
    let lnR = log(max(c.zr, 0.0001));

    // Idea 2: conformal magnification |d(z^w)/dz| = |w|·|z|^{Re w−1}·e^{−Im w·θ},
    // relLogJ taken relative to |z| = 1, θ = 0 (so the default w = 1 is neutral).
    let relLogJ = clamp((c.w.x - 1.0) * lnR - c.w.y * angle, -8.0, 8.0);
    let stretchOct = relLogJ / 0.6931472;
    // Output uv per screen pixel, from the same Jacobian.
    let uvPerPix = length(c.w) * exp(relLogJ) * c.dzPix * c.outScale;
    s.foot = uvPerPix * c.texScale;
    // Idea 2: conformal brightness — compressed regions gather more source
    // light and brighten, stretched regions dim (a softened |J|² law).
    s.bright = exp(clamp(relLogJ * 0.35, -0.45, 0.4));

    // Idea 4: conformal grid. Contours of arg(z^w) (12 per turn) and log|z^w| cross at right
    // angles for any w — the map's own domain-colouring grid.
    let argP = (c.w.x * angle + c.w.y * lnR) / (TAU / 12.0);
    let modP = (c.w.x * lnR - c.w.y * angle) * 1.5;
    let argLine = abs(fract(argP + 0.5) - 0.5);
    let modLine = abs(fract(modP + 0.5) - 0.5);
    let gridLine = 1.0 - smoothstep(0.0, 0.05, min(argLine, modLine));
    // The grid fades where the map compresses (lines would alias into noise).
    s.grid = gridLine * exp(-max(stretchOct, 0.0) * 0.6);

    // ── Idea 6: enhanced phase-portrait relief ──────────────────────────
    // Each tile ramps from one contour to the next and drops back exactly under
    // the grid line. Faded by the tile frequency |d(ln z^w)/dz| = |w|/|z|.
    let phasePerPix = 1.91 * length(c.w) * c.dzPix / max(c.zr, 0.0001);
    let tileFade = 1.0 - smoothstep(0.06, 0.22, phasePerPix);
    // The drop is spread over a couple of pixels so it never stair-steps.
    let drop = clamp(2.0 * phasePerPix, 0.03, 0.3);
    let ramp = fract(vec2<f32>(modP, argP));
    let saw = ramp - smoothstep(vec2<f32>(1.0 - drop), vec2<f32>(1.0), ramp) - 0.5;
    s.relief = (saw.x + 0.7 * saw.y) * tileFade;

    // ── Idea 9: domain-colouring phase hue. arg(z^w) = Re w·θ + Im w·ln|z| on this sheet, turned
    // into the phase-portrait colour wheel (periodic in arg, so it closes on itself).
    let argZW = c.w.x * angle + c.w.y * lnR;
    // Faded out only in the last few pixels round z = 0, where a complex w winds the phase faster than
    // the pixel grid can show (it would alias into confetti).
    s.hue = (0.5 + 0.5 * cos(vec3<f32>(argZW) + vec3<f32>(0.0, 2.0943951, 4.1887902)))
          * (1.0 - smoothstep(0.5, 1.5, phasePerPix));

    var rz = cmul(raw, c.rotation);
    var rzR = cmul(complex_pow(c.zr, angle, c.w * (1.0 + c.dispDelta)), c.rotation);
    rz.x /= c.aspect;
    rzR.x /= c.aspect;
    s.radius = length(rz);
    let q = rz * c.outScale + 0.5;
    s.uvOut = mirrorRepeat(q);   // Idea 3 (was fract)

    // Idea 5: exponent dispersion offset (fold seams can jump, so it is clamped).
    let d = mirrorRepeat(rzR * c.outScale + 0.5) - s.uvOut;
    s.disp = d * min(1.0, 0.04 / max(length(d), 0.00001));

    // ── Idea 7: mirror-joint bevel ──────────────────────────────────────
    // The repeat folds where q crosses an integer. The direction of f' = w·z^w / z
    // (here times |z|², via conj z) is the fold normal on screen, so one fixed key
    // light catches one side of every joint.
    let fp = cmul(cmul(c.w, cmul(raw, vec2<f32>(c.z.x, -c.z.y))), c.rotation);
    let nx = vec2<f32>(fp.x, -fp.y) / max(length(fp), 1e-12);   // ∇ Re f
    let ny = vec2<f32>(fp.y, fp.x) / max(length(fp), 1e-12);    // ∇ Im f
    let rate = max(vec2<f32>(uvPerPix / c.aspect, uvPerPix), vec2<f32>(0.000001));
    let off = q - floor(q + 0.5);
    let px = abs(off) / rate;                                      // pixels to the fold
    // Fade where folds crowd closer than a few bevel widths.
    let room = smoothstep(vec2<f32>(2.0 * c.bevelPx), vec2<f32>(6.0 * c.bevelPx), vec2<f32>(1.0) / rate);
    // Rounded profile: zero on the fold, so the two sides meet without a crack.
    let t = clamp(px / c.bevelPx, vec2<f32>(0.0), vec2<f32>(1.0));
    let edge = 4.0 * t * (vec2<f32>(1.0) - t) * room;
    let key = vec2<f32>(-0.6, -0.8);
    s.bevel = dot(nx * sign(off.x), key) * edge.x + dot(ny * sign(off.y), key) * edge.y;
    return s;
}
fn juliaOrbit(z: vec2<f32>, c: vec2<f32>) -> vec2<f32> {
    var zz = z;
    var trap = 1000.0;
    var iter = 0.0;
    for (var i = 0; i < 24; i = i + 1) {
        zz = cmul(zz, zz) + c;
        let d = length(zz - vec2<f32>(0.5, 0.0));
        trap = min(trap, d);
        if (length(zz) > 2.0) { iter = f32(i); break; }
    }
    return vec2<f32>(trap, iter);
}
fn newtonColor(z: vec2<f32>, t: f32) -> vec3<f32> {
    var zz = z;
    for (var i = 0; i < 8; i = i + 1) {
        let z2 = cmul(zz, zz);
        let z3 = cmul(z2, zz);
        let num = z3 - vec2<f32>(1.0, 0.0);
        let denom = z2 * 3.0;
        zz = zz - cdiv(num, denom);
    }
    let r1 = length(zz - vec2<f32>(1.0, 0.0));
    let r2 = length(zz - vec2<f32>(-0.5, 0.866));
    let r3 = length(zz - vec2<f32>(-0.5, -0.866));
    let minR = min(min(r1, r2), r3);
    var hue = 0.0;
    if (minR == r1) { hue = 0.0; }
    else if (minR == r2) { hue = 0.33; }
    else { hue = 0.66; }
    let sat = 1.0 - smoothstep(0.0, 0.3, minR);
    let v = 0.5 + 0.5 * sin(t + length(z));
    let c = v * sat;
    let h = hue * 6.0;
    let x = c * (1.0 - abs(fract(h / 2.0) * 2.0 - 1.0));
    var rgb = vec3<f32>(0.0);
    if      (h < 1.0) { rgb = vec3<f32>(c, x, 0.0); }
    else if (h < 2.0) { rgb = vec3<f32>(x, c, 0.0); }
    else if (h < 3.0) { rgb = vec3<f32>(0.0, c, x); }
    else if (h < 4.0) { rgb = vec3<f32>(0.0, x, c); }
    else if (h < 5.0) { rgb = vec3<f32>(x, 0.0, c); }
    else              { rgb = vec3<f32>(c, 0.0, x); }
    return rgb + vec3<f32>(v - c);
}
fn sdfCardioid(p: vec2<f32>, t: f32) -> f32 {
    let a = atan2(p.y, p.x);
    let r = length(p);
    let cardioidR = 0.35 * (1.0 - cos(a + t * 0.2));
    return r - cardioidR;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = u.config.zw;
    let coord = vec2<i32>(gid.xy);
    if (coord.x >= i32(resolution.x) || coord.y >= i32(resolution.y)) { return; }

    let uv = vec2<f32>(coord) / resolution;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let p1 = clamp(u.zoom_params.x, 0.0, 1.0);
    let p2 = clamp(u.zoom_params.y, 0.0, 1.0);
    let p3 = clamp(u.zoom_params.z, 0.0, 1.0);
    let p4 = clamp(u.zoom_params.w, 0.0, 1.0);

    let aspect = resolution.x / max(resolution.y, 0.001);

    var z = (uv - 0.5) * 2.0;
    z.x *= aspect;
    z *= mix(1.0, 5.0, p1);

    let warp = fbmWarp(z * 2.0 + time * 0.2, time) * mix(0.05, 0.5, p4);
    z += warp;

    let mouse = u.zoom_config.yz;
    let w_real = (mouse.x - 0.5) * mix(1.0, 10.0, p3) + 1.0;
    let w_imag = (mouse.y - 0.5) * 6.0 + mids * sin(time) * 0.5;
    let w = vec2<f32>(w_real, w_imag);

    // Idea 1: Riemann-sheet crossfade. Evaluate the principal sheet (θ) and the
    // neighbouring sheet across the cut (θ ∓ 2π). Blending them 50/50 at |θ| = π
    // makes both sides of the atan2 seam agree, so the cut becomes a twin-sheet
    // ghost that fades in over the last part of the angle range. For integer real
    // w (default w = 1) the sheets coincide and nothing changes.
    let zr = length(z);
    let theta = atan2(z.y, z.x);
    let thetaB = theta - sign(theta) * TAU;
    let sheetW = 0.5 * smoothstep(0.55, 1.0, abs(theta) / PI);

    // Julia orbit-trap overlay.
    let juliaC = vec2<f32>(0.355 + 0.05 * sin(time * 0.3), 0.355 + 0.05 * cos(time * 0.2));
    let orbit = juliaOrbit(z * 0.5, juliaC);

    let spiral = p2 * PI + bass * 0.3;
    let texDims = vec2<f32>(textureDimensions(readTexture));

    var ctx: SheetCtx;
    ctx.z = z;
    ctx.zr = zr;
    ctx.w = w;
    ctx.rotation = vec2<f32>(cos(spiral), sin(spiral));
    // Idea 5: exponent dispersion. Red is sampled through w·(1+δ), so colour fringes follow
    // the map's own spirals instead of a straight radial split. δ rides UV Warp and treble.
    ctx.dispDelta = 0.012 * p4 * (1.0 + treble);
    ctx.aspect = aspect;
    ctx.outScale = mix(0.1, 1.0, p4);
    ctx.dzPix = 2.0 * mix(1.0, 5.0, p1) / max(resolution.y, 1.0);
    ctx.texScale = sqrt(max(texDims.x * texDims.y, 1.0) / max(aspect, 0.001));
    ctx.bevelPx = max(3.0, resolution.y * 0.024);

    let sA = evalSheet(ctx, theta);
    var sB = sA;
    if (sheetW > 0.001) { sB = evalSheet(ctx, thetaB); }

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // Idea 2: stretched regions (source squeezed into one pixel) get a wider
    // software-LOD footprint (sampleSheet, from sA.foot) instead of sparkling.
    let caA = (sA.uvOut - 0.5) * 0.02 * p4 * (1.0 + treble) + sA.disp;
    var col = sampleSheet(sA.uvOut, caA, sA.foot);
    // Idea 1: twin-sheet ghost near the cut (skipped when the sheets coincide).
    if (sheetW > 0.001 && length(sB.uvOut - sA.uvOut) > 0.0005) {
        let caB = (sB.uvOut - 0.5) * 0.02 * p4 * (1.0 + treble) + sB.disp;
        let colB = sampleSheet(sB.uvOut, caB, sB.foot);
        col = mix(col, colB, sheetW);
    }

    // Idea 2: conformal brightness, crossfaded with the sheets.
    col *= mix(sA.bright, sB.bright, sheetW);

    // Idea 6: tile relief, under the grid lines.
    col *= 1.0 + 0.18 * mix(sA.relief, sB.relief, sheetW);

    // Idea 4: the conformal grid.
    col = mix(col, col * 0.55 + vec3<f32>(0.04, 0.05, 0.08), mix(sA.grid, sB.grid, sheetW) * 0.3);

    // ── Idea 9: the phase wheel tints the picture around the branch point z = 0, where every sheet
    // meets, and fades out with |z|. Luma is kept; only the hue of the phase portrait is laid on.
    let hueW = 0.34 * exp(-zr * zr * 0.9);
    let hueRGB = mix(sA.hue, sB.hue, sheetW);
    let hueOn = max(max(hueRGB.r, hueRGB.g), hueRGB.b);   // 0 where the wheel is faded out
    let lumaIn = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
    col = mix(col, hueRGB * (lumaIn * 1.6 + 0.03), hueW * hueOn);

    // Idea 7: a lit / shaded edge pair along every mirror joint.
    let bevel = clamp(mix(sA.bevel, sB.bevel, sheetW), -1.0, 1.0);
    col *= 1.0 + 0.28 * bevel;
    col += vec3<f32>(0.05, 0.047, 0.042) * max(bevel, 0.0);

    // Newton fractal color overlay.
    let newton = newtonColor(z * mix(0.5, 2.0, p3), time);
    col = mix(col, newton, 0.25 * p4 * (0.6 + 0.4 * bass));

    // SDF cardioid mask adds dark organic silhouette.
    let card = sdfCardioid(uv - 0.5, time);
    let cardMask = 1.0 - smoothstep(0.0, 0.15, card);
    col = mix(col, col * 0.4, cardMask * 0.4 * p2);

    // Fog falls off with |z^w|, which differs per sheet: crossfade it too.
    let fogK = 0.2 * (1.0 - p1);
    let fog = mix(exp(-sA.radius * fogK), exp(-sB.radius * fogK), sheetW) * (0.6 + 0.4 * depth);
    col *= fog;

    // Orbit-trap glow.
    let orbitGlow = exp(-orbit.x * 4.0) * (0.5 + 0.5 * sin(time * 2.0));
    col += vec3<f32>(0.9, 0.7, 0.5) * orbitGlow * 0.2 * p4;

    col = acesToneMap(max(col * (1.1 + mids * 0.2), vec3<f32>(0.0)));

    // ── Idea 8: iterated-map echo. C is last frame's display picture; read back at this pixel's own
    // mapped coordinate it is src(f(f(x))) — the second iterate z^(w²) — one frame behind the map, so
    // it trails the moving exponent / FBM warp. Both sheets are read and crossfaded (cut stays hidden).
    // Display space (C holds ACES output). Gain ≤ 0.36 < 1: a geometric series, bounded; C alpha 0
    // (first frame / cleared) disables it, and a foreign picture in C decays as k^n.
    let lastPx = vec2<i32>(resolution) - vec2<i32>(1);
    let echoA = textureLoad(dataTextureC, clamp(vec2<i32>(sA.uvOut * resolution), vec2<i32>(0), lastPx), 0);
    var echo = echoA;
    if (sheetW > 0.001) {
        let echoB = textureLoad(dataTextureC, clamp(vec2<i32>(sB.uvOut * resolution), vec2<i32>(0), lastPx), 0);
        echo = mix(echoA, echoB, sheetW);
    }
    // C has no LOD: where the map squeezes several C texels into one pixel the point read would
    // sparkle, so the echo is faded out there (same footprint Idea 2 uses for the source).
    let echoFoot = mix(sA.foot, sB.foot, sheetW);
    let echoK = 0.36 * p4 * smoothstep(0.05, 0.3, echo.a) * (1.0 - smoothstep(1.5, 4.0, echoFoot));
    col = mix(col, clamp(echo.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), echoK);

    // Floor: HEAD's 1 − |z|·0.15 hit 0 for |z| > 6.7 (most of the frame at high
    // |w|); a reciprocal falloff with a floor keeps the tiled image covered.
    let cover = mix(1.0 / (1.0 + sA.radius * 0.15), 1.0 / (1.0 + sB.radius * 0.15), sheetW);
    let distAlpha = mix(0.45, 1.0, cover);
    let alpha = clamp(distAlpha * (0.7 + bass * 0.3) + depth * 0.2 + orbit.y * 0.01, 0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
