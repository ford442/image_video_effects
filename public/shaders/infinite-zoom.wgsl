// ═══════════════════════════════════════════════════════════════
//  Infinite Zoom with Möbius Transformations
//  Category: distortion
//  Features: mathematical, mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-11-08, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: mouse as Möbius pole; log-polar seam wrap; conformal lattice etching (hex lattice lines carried through the Möbius map); pole-proximity chromatic stretch; zoom-level aerial recession; Möbius orbit trap (§12.2E); log branch cut; isometric circle; annulus seam; Möbius flow streaks (C read: the etched lattice and isometric circle leave a fading long-exposure trail along the flow); Möbius fixed points (the map's attracting sink and repelling source marked on screen)
//  A packing: A.rgb = ACES display RGB without the flow streaks (writeTexture adds them); A.a = -22 - 0.49·E, E = held line
//             strength 0..0.99 (C.a in (-22.5, -22] = ours). writeTexture alpha = HEAD's physics alpha, unchanged.
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══════════════════════════════════════════════════════════════
// Complex Number Operations
// ═══════════════════════════════════════════════════════════════

fn complex_mul(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(
        a.x * b.x - a.y * b.y,
        a.x * b.y + a.y * b.x
    );
}

fn complex_div(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let denom = max(b.x * b.x + b.y * b.y, 0.0001);
    return vec2<f32>(
        (a.x * b.x + a.y * b.y) / denom,
        (a.y * b.x - a.x * b.y) / denom
    );
}

fn complex_conj(z: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(z.x, -z.y);
}

fn complex_abs(z: vec2<f32>) -> f32 {
    return length(z);
}

fn complex_exp(z: vec2<f32>) -> vec2<f32> {
    let exp_x = exp(z.x);
    return vec2<f32>(exp_x * cos(z.y), exp_x * sin(z.y));
}

fn complex_log(z: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(log(length(z)), atan2(z.y, z.x));
}

fn complex_pow(z: vec2<f32>, n: f32) -> vec2<f32> {
    let r = length(z);
    let theta = atan2(z.y, z.x);
    let rn = pow(r, n);
    return vec2<f32>(rn * cos(n * theta), rn * sin(n * theta));
}

// ═══════════════════════════════════════════════════════════════
// Möbius Transformation
// ═══════════════════════════════════════════════════════════════

fn mobius_transform(z: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>, d: vec2<f32>) -> vec2<f32> {
    let numerator = complex_mul(a, z) + b;
    let denominator = complex_mul(c, z) + d;
    return complex_div(numerator, denominator);
}

fn hyperbolic_mobius(z: vec2<f32>, t: f32) -> vec2<f32> {
    let ch = cosh(t);
    let sh = sinh(t);
    let a = vec2<f32>(ch, 0.0);
    let b = vec2<f32>(sh, 0.0);
    let c = vec2<f32>(sh, 0.0);
    let d = vec2<f32>(ch, 0.0);
    return mobius_transform(z, a, b, c, d);
}

// ═══════════════════════════════════════════════════════════════
// Modular Form Coloring
// ═══════════════════════════════════════════════════════════════

fn lattice_modular_value(z: vec2<f32>, omega1: vec2<f32>, omega2: vec2<f32>) -> vec2<f32> {
    let det = omega1.x * omega2.y - omega1.y * omega2.x;
    let safe = select(det, 0.0001, abs(det) < 0.0001);
    let m = (z.x * omega2.y - z.y * omega2.x) / safe;
    let n = (omega1.x * z.y - omega1.y * z.x) / safe;
    return vec2<f32>(fract(m), fract(n));
}

fn modular_j_invariant_approx(z: vec2<f32>) -> f32 {
    let x = z.x;
    let y = z.y;
    let r2 = x * x + y * y;
    return 1728.0 * (4.0 * x * x * x - 3.0 * x * r2) / (r2 * r2 * r2 + 0.001);
}

// ═══════════════════════════════════════════════════════════════
// Utility Functions
// ═══════════════════════════════════════════════════════════════

fn complex_sqrt(w: vec2<f32>) -> vec2<f32> {
    let r = length(w);
    let re = sqrt(max(0.5 * (r + w.x), 0.0));
    let im = sqrt(max(0.5 * (r - w.x), 0.0));
    return vec2<f32>(re, select(im, -im, w.y < 0.0));
}

fn ping_pong(a: f32) -> f32 {
    return 1.0 - abs(fract(a * 0.5) * 2.0 - 1.0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hue_to_rgb(h: f32) -> vec3<f32> {
    let k = vec3<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0);
    let p = abs(fract(h + k) * 6.0 - 3.0);
    return clamp(p - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hsb_to_rgb(h: f32, s: f32, b: f32) -> vec3<f32> {
    let rgb = hue_to_rgb(h);
    return b * mix(vec3<f32>(1.0), rgb, s);
}

// ═══════════════════════════════════════════════════════════════
// Alpha Physics for Möbius Transformations
// ═══════════════════════════════════════════════════════════════

fn calculateIterationAlpha(
    baseAlpha: f32,
    iterationCount: i32,
    maxIterations: i32,
    accumulatedScale: f32
) -> f32 {
    // More iterations = more distortion = scattered light
    let iterationFactor = 1.0 - (f32(iterationCount) / f32(maxIterations)) * 0.3;
    
    // Scale affects perceived opacity (zoomed = less detailed = more transparent)
    let scaleFactor = 1.0 / (1.0 + accumulatedScale * 0.1);
    
    return clamp(baseAlpha * iterationFactor * scaleFactor, 0.4, 1.0);
}

fn calculateModularAlpha(
    baseAlpha: f32,
    latticeCoord: vec2<f32>,
    jInvariant: f32
) -> f32 {
    // Lattice position affects opacity (near lattice points = more opaque)
    let distFromLattice = length(latticeCoord - 0.5);
    let latticeAlpha = 0.7 + 0.3 * (1.0 - distFromLattice);
    
    // j-invariant special values create opacity variations
    let jModulation = 1.0 - abs(fract(jInvariant * 0.001) - 0.5) * 0.2;
    
    return clamp(baseAlpha * latticeAlpha * jModulation, 0.5, 1.0);
}

// ═══════════════════════════════════════════════════════════════
// Infinite Zoom with Möbius Iteration and Alpha
// ═══════════════════════════════════════════════════════════════

fn apply_mobius_zoom_alpha(uv: vec2<f32>, zoom_time: f32) -> vec4<f32> {
    let zoom_speed = u.zoom_params.x;
    let param_a = u.zoom_params.y;
    let rotation = u.zoom_params.z;
    let max_iterations = i32(clamp(u.zoom_params.w * 10.0, 1.0, 20.0));
    
    let z0 = (uv - 0.5) * 4.0;
    
    let t = zoom_time * zoom_speed;
    let cycle = fract(t);
    let iteration = floor(t);
    
    let theta = rotation + t * 0.5;
    let a_param = mix(0.1, 0.9, ping_pong(param_a + cycle));
    
    let a = vec2<f32>(cos(theta), sin(theta));
    let b = vec2<f32>(a_param * cos(t * 0.7), a_param * sin(t * 0.7));
    // Mouse as Möbius pole: pointer owns coefficient c.
    let mouse = u.zoom_config.yz;
    let pole = (mouse - vec2<f32>(0.5)) * 2.0;
    let c = complex_conj(b) * 0.45 + pole * 0.55;
    let d = complex_conj(a);
    
    var z = z0;
    var accumulated_scale = 1.0;
    var totalDistortion = 0.0;
    var minDenom = 1e3;
    var trap = 1e9;
    
    for (var i: i32 = 0; i < max_iterations; i = i + 1) {
        minDenom = min(minDenom, complex_abs(complex_mul(c, z) + d));
        z = mobius_transform(z, a, b, c, d);
        
        let hyper_t = 0.3 * sin(t + f32(i));
        z = hyperbolic_mobius(z, hyper_t);
        // ── Idea: Möbius orbit trap (§12.2E). Closest approach to 0 along this orbit.
        trap = min(trap, complex_abs(z));
        
        accumulated_scale = accumulated_scale * (1.0 + 0.1 * sin(t * 2.0 + f32(i)));
        totalDistortion = totalDistortion + 0.05;
        
        if (complex_abs(z) > 10.0) {
            z = z * 0.1;
            break;
        }
    }
    
    let zoom_scale = 1.0 + cycle * 3.0;
    z = z / zoom_scale;

    // Log-polar seam instead of fract (seamless zoom cycle).
    let zr = max(length(z), 0.001);
    let za = atan2(z.y, z.x);
    let logSpan = log(4.0);
    let logR = log(zr);
    let level = floor(logR / logSpan);
    let wrappedR = exp(logR - level * logSpan);
    z = vec2<f32>(cos(za), sin(za)) * wrappedR;
    var result = clamp(z / 4.0 + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));

    var tex_color = textureSampleLevel(readTexture, u_sampler, result, 0.0);

    // Idea 3 — pole-proximity chromatic stretch: where the orbit passed near
    // the Möbius pole (c·z + d → 0) the map is most violently conformal; split
    // R/B radially there, wider on treble.
    let poleNear = exp(-minDenom * 3.0);
    let split = poleNear * (0.02 + treble_g * 0.03);
    let dirR = normalize(z + vec2<f32>(1e-4, 0.0));
    let rS = clamp((z + dirR * split * 4.0) / 4.0 + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    let bS = clamp((z - dirR * split * 4.0) / 4.0 + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    tex_color = vec4<f32>(textureSampleLevel(readTexture, u_sampler, rS, 0.0).r, tex_color.g,
                          textureSampleLevel(readTexture, u_sampler, bS, 0.0).b, tex_color.a);
    
    // Calculate modular coloring
    let omega1 = vec2<f32>(1.0, 0.0);
    let omega2 = vec2<f32>(0.5, 0.866025);
    let lattice_coord = lattice_modular_value(z, omega1, omega2);
    let j_val = modular_j_invariant_approx(z * 0.5);

    // Idea 1 — conformal lattice etching: thin silver lines on the hex lattice
    // of the pulled-back coordinate, so the Möbius warp is visible as a bent
    // grid that keeps right angles (mids brighten the engraving).
    let ld = min(min(lattice_coord.x, 1.0 - lattice_coord.x), min(lattice_coord.y, 1.0 - lattice_coord.y));
    let etchLine = 1.0 - smoothstep(0.0, 0.035, ld);
    let etch = etchLine * (0.10 + mids_g * 0.25);
    var rgb = tex_color.rgb + vec3<f32>(0.85, 0.9, 1.0) * etch;

    // Idea 2 — zoom-level aerial recession: each log-polar wrap level is a
    // deeper copy of the picture; deeper levels fade toward a cool haze and
    // lose contrast, bass pulls the haze back.
    let depthLv = clamp(-level, 0.0, 6.0);
    let haze = clamp(depthLv * 0.12 * (1.0 - bass_g * 0.5), 0.0, 0.6);
    let lum = dot(rgb, vec3<f32>(0.299, 0.587, 0.114));
    rgb = mix(rgb, mix(vec3<f32>(lum), vec3<f32>(0.55, 0.62, 0.75), 0.5), haze);
    // Dark filament where the orbit passed near 0. Max Iterations lengthens that orbit.
    let vein = exp(-trap * 1.7) * clamp(f32(max_iterations) / 12.0, 0.35, 1.0);
    rgb = mix(rgb, rgb * vec3<f32>(0.12, 0.16, 0.28), clamp(vein, 0.0, 0.8));
    // ── Idea: log branch cut. The wrap's negative-real axis is a photographic tear.
    let cut = exp(-min(abs(za - 3.14159265), abs(za + 3.14159265)) * 48.0);
    rgb = mix(rgb, rgb * vec3<f32>(0.62, 0.66, 0.74), cut * 0.7);
    rgb = rgb + vec3<f32>(0.08, 0.04, 0.0) * cut * step(0.0, za);
    // ── Idea (2026-11-30): isometric circle. |c·z0 + d| = 1 is where this Möbius
    // preserves length. Distortion already builds b and therefore c, so it moves the ring.
    let iso = complex_abs(complex_mul(c, z0) + d);
    let isoRing = exp(-abs(iso - 1.0) * 14.0) * (0.35 + param_a);
    rgb = rgb + vec3<f32>(0.75, 0.86, 1.0) * isoRing * 0.22;
    // Idea 10 (store): line strength of the moving overlay layer, for next frame's flow streaks.
    // Stored with a soft, wider profile than the engraved line, so successive frames' copies
    // overlap into one continuous streak instead of a ladder of thin repeats.
    let lineSoft = 1.0 - smoothstep(0.0, 0.11, ld);
    lineE = clamp(lineSoft * lineSoft + 0.5 * isoRing, 0.0, 0.99);
    // ── Idea (2026-11-30): annulus seam. The circular boundary of the log-polar tile,
    // the partner of the angular branch cut. wrappedR lives in [1, 4).
    let logWrapped = log(max(wrappedR, 1e-4));
    let seamR = min(abs(logWrapped), abs(logWrapped - log(4.0)));
    let annulusSeam = exp(-seamR * 36.0);
    rgb = mix(rgb, rgb * vec3<f32>(0.78, 0.82, 0.9), annulusSeam * 0.55);
    // ── Idea 11 (2026-12-07): Möbius fixed points. Every Möbius map other than the identity
    // holds one or two points still: the roots of c·z² + (d − a)·z − b = 0. At one the
    // multiplier |f'| = |ad − bc| / |c·z + d|² is below 1 (the flow sinks into it, warm), at the
    // other above 1 (the flow springs from it, cool). They ride the pointer pole and the
    // rotation, and the flow streaks (Idea 10) converge on the sink and leave the source.
    let dma = d - a;
    let sq = complex_sqrt(complex_mul(dma, dma) + 4.0 * complex_mul(b, c));
    let det = complex_abs(complex_mul(a, d) - complex_mul(b, c));
    let aspect = u.config.z / max(u.config.w, 1.0);
    for (var k = 0; k < 2; k = k + 1) {
        let fp = complex_div(-dma + sq * (1.0 - 2.0 * f32(k)), 2.0 * c);
        let mult = det / max(dot(complex_mul(c, fp) + d, complex_mul(c, fp) + d), 1e-4);
        let dz = (z0 - fp) * vec2<f32>(aspect, 1.0);
        let r = length(dz);
        let mark = exp(-r * r * 400.0) * 0.9 + exp(-abs(r - 0.17) * 70.0) * 0.5;
        let tint = select(vec3<f32>(0.45, 0.72, 1.0), vec3<f32>(1.0, 0.72, 0.35), mult < 1.0);
        rgb = rgb + tint * mark * (0.8 + 0.6 * treble_g);
    }
    tex_color = vec4<f32>(rgb, tex_color.a);

    // Calculate alpha with physics
    let iterationAlpha = calculateIterationAlpha(tex_color.a, max_iterations, max_iterations, accumulated_scale);
    let finalAlpha = calculateModularAlpha(iterationAlpha, lattice_coord, j_val);
    
    return vec4<f32>(tex_color.rgb, finalAlpha);
}

var<private> cycle: f32;
var<private> bass_g: f32;
var<private> mids_g: f32;
var<private> treble_g: f32;
var<private> lineE: f32;   // Idea 10: overlay line strength at this pixel (set in apply_mobius_zoom_alpha)


// ═══════════════════════════════════════════════════════════════
// Main Shader Entry
// ═══════════════════════════════════════════════════════════════

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let uv = vec2<f32>(global_id.xy) / resolution;
    let zoom_time = u.zoom_config.x;

    cycle = fract(zoom_time * u.zoom_params.x);
    bass_g = plasmaBuffer[0].x;
    mids_g = plasmaBuffer[0].y;
    treble_g = plasmaBuffer[0].z;

    let color = apply_mobius_zoom_alpha(uv, zoom_time);

    let depth_variation = 0.5 + 0.5 * sin(cycle * 6.28318);
    let transformed_uv = clamp((uv - 0.5) / (1.0 + cycle * 3.0) + 0.5, vec2<f32>(0.0), vec2<f32>(1.0));
    let base_depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, transformed_uv, 0.0).r;
    let final_depth = mix(base_depth, depth_variation, 0.2);
    let pixel = vec2<i32>(global_id.xy);
    let clean = acesToneMap(color.rgb);

    // ── Idea 10 (2026-12-07): Möbius flow streaks (THE READ, §12.9 I motion-masked history).
    // The etched lattice and the isometric circle are lines the Möbius flow carries across the
    // picture; a long exposure of a moving grid draws the flow. Last frame's line strength E sits
    // in C.a (band (-22.5, -22]; zero C, another effect's alpha and other bands read E = 0). It is
    // held ×0.75 per frame and only the DEFICIT glows (held − now), so a line at rest adds nothing,
    // a still photo is never blended with history, and the loop is bounded. Display space, after
    // ACES; A keeps the streak-free colour so a streak cannot feed itself.
    let prevC = textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1)), 0);
    let ePrev = select(0.0, (-prevC.a - 22.0) / 0.49, prevC.a <= -22.0 && prevC.a > -22.5);
    let eHeld = max(lineE, min(ePrev, 0.99) * 0.75);
    let streak = (eHeld - lineE) * (0.07 + 0.12 * mids_g);
    let shown = min(clean + vec3<f32>(0.82, 0.88, 1.0) * streak, vec3<f32>(1.0));

    textureStore(writeTexture, pixel, vec4<f32>(shown, color.a));
    textureStore(dataTextureA, pixel, vec4<f32>(clean, -22.0 - 0.49 * eHeld));
    textureStore(writeDepthTexture, pixel, vec4<f32>(final_depth, 0.0, 0.0, 0.0));
}
