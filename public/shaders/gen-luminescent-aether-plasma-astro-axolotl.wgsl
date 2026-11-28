// ═══════════════════════════════════════════════════════════════════
//  Luminescent Aether-Plasma Astro-Axolotl
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-19, 2026-11-28
//  Ideas: gill regeneration wave through fractal branch generations (bass-kicked);
//         root-to-tip capillary plasma flow along gill filaments (mids);
//         leucistic gold iridophore speckle on body skin (treble glint);
//         lateral-line neuromast dots with a head-to-tail pulse (air-band FFT);
//         feathered gill fimbriae that breathe with Gill Expansion;
//         thin-film guanine iridophore sheen (§12.2F thin-film phase);
//         lidless eyes with a Fresnel–Schlick cornea (§12.2F); regeneration scar; current memory
//  A packing: ACES display RGBA; alpha 0.86+ on nebula misses, 0.9+ on the creature
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Gill Expansion, y=Current Warp, z=Nebula Density, w=Bioluminescence

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const MAX_DIST: f32 = 10.0;

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Skin speckle drifts slowly with the swim so flecks read as attached to tissue.
fn swim_phase_skin(time: f32) -> f32 {
    return sin(time * 0.5) * 0.3;
}

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn rotY(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotX(a: f32) -> mat3x3<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}

fn hash(p: vec3<f32>) -> f32 {
    let q = fract(p * vec3<f32>(17.1, 31.7, 47.9));
    return fract(sin(dot(q, vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
}

fn noise(x: vec3<f32>) -> f32 {
    let p = floor(x);
    let f = fract(x);
    let f_pow = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash(p + vec3<f32>(0.0, 0.0, 0.0)), hash(p + vec3<f32>(1.0, 0.0, 0.0)), f_pow.x),
                   mix(hash(p + vec3<f32>(0.0, 1.0, 0.0)), hash(p + vec3<f32>(1.0, 1.0, 0.0)), f_pow.x), f_pow.y),
               mix(mix(hash(p + vec3<f32>(0.0, 0.0, 1.0)), hash(p + vec3<f32>(1.0, 0.0, 1.0)), f_pow.x),
                   mix(hash(p + vec3<f32>(0.0, 1.0, 1.0)), hash(p + vec3<f32>(1.0, 1.0, 1.0)), f_pow.x), f_pow.y), f_pow.z);
}

// Engine FFT bins live at extraBuffer[5..132] (bin 0 at [5]) — read-only.
fn fftBin(i: u32) -> f32 {
    let idx = clamp(5u + i, 5u, 132u);
    if (idx < arrayLength(&extraBuffer)) {
        return extraBuffer[idx];
    }
    return 0.0;
}

// Click-ripple deformation field (0-1 uv space, y=0 top — matches engine ripples).
fn rippleField(uv01: vec2<f32>, time: f32) -> f32 {
    var acc = 0.0;
    let n = min(u32(u.config.y), 50u);
    for (var i = 0u; i < n; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age > 0.0 && age < 4.0) {
            let d = distance(uv01, rp.xy);
            let wave = d - age * 0.4;
            acc += exp(-wave * wave * 80.0) * exp(-age * 1.3);
        }
    }
    return min(acc, 1.5);
}

// Regeneration front position in gill-generation units (sweeps 0 -> 4.5, root to tip).
fn regenFront(time: f32) -> f32 {
    return fract(time * 0.18) * 5.5 - 0.5;
}

// 2D kaleidoscopic symmetry fold for the aether-caustic tessellation layer.
fn kaleido(uv: vec2<f32>, folds: f32) -> vec2<f32> {
    let ang = atan2(uv.y, uv.x);
    let rad = length(uv);
    let fa = abs(fract(ang / TAU * folds + 0.5) - 0.5) / folds * TAU;
    return vec2<f32>(cos(fa), sin(fa)) * rad;
}

// Current-warp twist shared by map() and the eye shading (Idea 7 needs the same body frame).
fn currentTwist(p_in: vec3<f32>, snd: vec4<f32>, rip: f32) -> vec3<f32> {
    let current_warp = u.zoom_params.y;
    let twist = (p_in.y * 1.5 + u.config.x * 0.4) * current_warp * (0.4 + snd.w * 0.8) + rip * 2.5;
    let pw_xy = p_in.xy * rot2D(twist * 0.35);
    return vec3<f32>(pw_xy.x, pw_xy.y, p_in.z);
}

// Body frame: swim wiggle (mids) + bass breathing applied to the twisted point.
fn bodyFrame(p: vec3<f32>, snd: vec4<f32>) -> vec3<f32> {
    var p_body = p;
    p_body.x += sin(p_body.y * 2.0 - u.config.x * 0.5 * 3.0) * (0.1 + snd.y * 0.08);
    return p_body / (1.0 + snd.x * 0.08);
}

// snd = (bass, mids, treble, fftGillBand); rip = click-ripple displacement
fn map(p_in: vec3<f32>, snd: vec4<f32>, rip: f32) -> vec2<f32> {
    var p = p_in;

    // Current Warp slider: aether-current domain twist along the body axis.
    // FFT gill band tightens the current; click ripples churn it.
    p = currentTwist(p, snd, rip);

    // Slowly translate Axolotl along the Z axis (swimming forward)
    let swim_time = u.config.x * 0.5;

    // Axolotl Body (Stretched sphere) — mids drive the swim wiggle
    let p_body = bodyFrame(p, snd); // swim wiggle + bass breathing
    let d_body = length(p_body * vec3<f32>(1.0, 0.3, 1.0)) - 0.4;
    var res = vec2<f32>(d_body, 1.0); // ID 1 = Body

    // Idea 7: lidless eyes, dorsolateral on the head (+y end), riding the body's swim wiggle
    let p_eye = vec3<f32>(abs(p_body.x) - 0.24, p_body.y - 0.78, p_body.z + 0.2);
    let d_eye = length(p_eye) - 0.062;

    // Axolotl Tail
    var p_tail = p;
    p_tail.y += 0.5; // Offset tail position
    p_tail.x += sin(p_tail.y * 3.0 - swim_time * 5.0) * 0.15; // Faster wiggle
    let d_tail = length(p_tail * vec3<f32>(2.0, 1.0, 3.0)) - 0.1;

    res.x = smin(res.x, d_tail, 0.2); // Blend tail with body

    // External Gills (Fractal trees)
    var p_gills = p;
    p_gills.y -= 0.3; // Position near head
    p_gills.x = abs(p_gills.x) - 0.4; // Symmetry for left/right gills

    // Audio reaction (bass) for gill expansion and rotation
    let gill_expansion = u.zoom_params.x * (1.0 + snd.x * 0.5);

    var d_gills = 100.0;
    var scale = 1.0;
    var p_f = p_gills;
    var gill_gen = 0.0;
    // Idea 1: regeneration wave — the front swells each branch generation in turn.
    let front = regenFront(u.config.x);

    // Fractal iterations for gills — FFT band folds each branch generation
    for (var i = 0; i < 4; i++) {
        let fi = f32(i);
        let grot_xy = p_f.xy * rot2D(0.5 + sin(swim_time + fi) * 0.2 * gill_expansion + snd.w * (0.3 + fi * 0.15));
        let grot_xz = p_f.xz * rot2D(0.3 * gill_expansion + rip * 1.5);
        p_f = vec3<f32>(grot_xy.x, grot_xy.y, grot_xz.y);
        p_f.y -= 0.15 * scale;

        let gd = fi - front;
        let regrow = exp(-gd * gd * 2.0) * (0.6 + clamp(snd.x, 0.0, 1.5) * 0.6);
        // Idea 5: fimbriae — ridged barbs along each filament, swelling with Gill Expansion, fringe the gill like a feather
        let barb = pow(0.5 + 0.5 * sin(p_f.y * 80.0 / scale + fi * 2.1 + swim_time * 2.0), 2.0) * clamp(gill_expansion, 0.0, 2.0) * 0.3;
        let cylinder = max(length(p_f.xz) - 0.02 * scale * (1.0 + regrow) * (1.0 + barb), abs(p_f.y) - 0.15 * scale * (1.0 + regrow * 0.35));
        gill_gen = select(gill_gen, fi, cylinder < d_gills);
        d_gills = min(d_gills, cylinder);

        // Branching
        p_f = abs(p_f);
        p_f.x -= 0.05 * scale;
        scale *= 0.7;
    }

    // Click ripples ripple through the soft tissue
    res.x -= rip * 0.12;
    d_gills -= rip * 0.18;

    // Combine Gills with Body
    if (d_gills < res.x) {
        res = vec2<f32>(d_gills, 2.0 + gill_gen * 0.1); // ID 2.0..2.3 = Gills (+ generation)
    } else {
        res.x = smin(res.x, d_gills, 0.1);
    }
    if (d_eye < res.x) {
        res = vec2<f32>(d_eye, 3.0); // ID 3 = Eye
    }

    return res;
}

fn calcNormal(p: vec3<f32>, snd: vec4<f32>, rip: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy, snd, rip).x - map(p - e.xyy, snd, rip).x,
        map(p + e.yxy, snd, rip).x - map(p - e.yxy, snd, rip).x,
        map(p + e.yyx, snd, rip).x - map(p - e.yyx, snd, rip).x
    ));
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>, snd: vec4<f32>, rip: f32) -> vec2<f32> {
    var d0 = 0.0;
    var id_hit = 0.0;
    for (var i = 0; i < 80; i++) {
        let p = ro + rd * d0;
        let dS = map(p, snd, rip);
        d0 += dS.x;
        id_hit = dS.y;
        if (dS.x < 0.001 || d0 > MAX_DIST) { break; }
    }
    return vec2<f32>(d0, id_hit);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) {
        return;
    }

    let coord = vec2<i32>(gid.xy);
    let uv01 = vec2<f32>(gid.xy) / res;
    // Row 0 is the top of the frame: flip so world +y (head, gills) is up on screen.
    let uv = (uv01 - 0.5) * vec2<f32>(res.x / res.y, -1.0);

    let t = u.config.x;

    // Real audio: bands + engine FFT (read-only)
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let fft_gill = (fftBin(10u) + fftBin(18u) + fftBin(26u)) / 3.0;
    let fft_air = (fftBin(84u) + fftBin(100u) + fftBin(116u)) / 3.0;
    let snd = vec4<f32>(bass, mids, treble, fft_gill);

    // Click ripples deform the geometry
    let rip = rippleField(uv01, t);

    // Mouse-orbit camera (mouse uv is 0-1, y=0 top). uv.y is flipped above, so the
    // pitch is flipped too: vertical drag keeps the same sense as the horizontal yaw.
    let yaw = (u.zoom_config.y - 0.5) * PI * 1.4 + t * 0.06;
    let pitch = (0.5 - u.zoom_config.z) * PI * 0.6;
    let cam = rotY(yaw) * rotX(pitch);

    let ro = cam * vec3<f32>(0.0, 0.0, -3.0);
    let rd = cam * normalize(vec3<f32>(uv.x, uv.y, 1.0));

    // Background / Nebula
    var col = vec3<f32>(0.0);
    let nebula_density = u.zoom_params.z;
    var n_val = 0.0;
    var n_pos = ro + rd * 5.0;
    n_pos.z += t * 0.2; // Translate noise slowly
    for (var i = 0.0; i < 4.0; i += 1.0) {
        n_val += noise(n_pos * pow(2.0, i)) * pow(0.5, i);
    }

    let abyssal_blue = vec3<f32>(0.05, 0.1, 0.2);
    let quantum_purple = vec3<f32>(0.2, 0.0, 0.3);
    let bg_color = mix(abyssal_blue, quantum_purple, n_val) * nebula_density;
    col += bg_color;

    // 2D aether-caustic tessellation: kaleidoscopic ring lattice drifting
    // behind the axolotl; fold count follows mids, shimmer follows the air band.
    let folds = 5.0 + floor(mids * 5.0);
    let kuv = kaleido(rd.xy * 1.4 + vec2<f32>(0.0, sin(t * 0.2) * 0.1), folds);
    let ring = length(fract(kuv * 2.5 + t * 0.04) - 0.5);
    let caustic = 1.0 - smoothstep(0.02, 0.1, abs(ring - 0.3));
    col += vec3<f32>(0.05, 0.35, 0.4) * caustic * nebula_density * (0.3 + fft_air * 1.2 + rip * 0.8);

    // Raymarching Axolotl
    let rm = raymarch(ro, rd, snd, rip);
    let d = rm.x;
    let m_id = rm.y;

    var depth = textureLoad(readDepthTexture, coord, 0).r; // passthrough for misses

    if (d < MAX_DIST) {
        let p = ro + rd * d;
        let n = calcNormal(p, snd, rip);

        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

        let base_col = vec3<f32>(0.8, 0.2, 0.6); // Pinkish axolotl base

        if (m_id > 2.9) {
            // Idea 7: eye — black pupil, gold iris ring, cornea reflects the nebula by Fresnel–Schlick
            let pb = bodyFrame(currentTwist(p, snd, rip), snd);
            let side = select(-1.0, 1.0, pb.x > 0.0);
            let gaze = normalize(vec3<f32>(side * 0.24, 0.12, -0.2));
            let cosA = dot(normalize(pb - vec3<f32>(side * 0.24, 0.78, -0.2)), gaze);
            let iris = smoothstep(0.62, 0.7, cosA) * (1.0 - smoothstep(0.84, 0.9, cosA));
            let cosV = max(dot(n, -rd), 0.0);
            let fres = 0.025 + 0.975 * pow(1.0 - cosV, 5.0);
            let refl = reflect(rd, n);
            let catchlight = pow(max(dot(refl, lightDir), 0.0), 80.0);
            let eyeBase = vec3<f32>(0.015, 0.01, 0.02) + vec3<f32>(0.75, 0.5, 0.15) * iris * (0.3 + diff * 0.7);
            col = eyeBase * (1.0 - fres) + (bg_color * 3.0 + vec3<f32>(0.3, 0.2, 0.4)) * fres + vec3<f32>(1.0, 0.95, 0.9) * catchlight * (fres + 0.6);
        } else if (m_id < 1.5) {
            // Body: subsurface scattering and refraction
            let sss = max(0.0, dot(rd, -lightDir));
            col = base_col * diff + vec3<f32>(0.1, 0.5, 0.8) * fresnel + vec3<f32>(0.5, 0.1, 0.4) * sss * 0.5;
            // Idea 3: leucistic gold iridophore flecks — sparse noise cells, treble glints.
            let fleck = smoothstep(0.72, 0.86, noise(p * 34.0 + vec3<f32>(0.0, swim_phase_skin(t), 0.0)));
            let glint = 0.35 + clamp(treble, 0.0, 1.5) * 1.1 * (0.5 + 0.5 * sin(t * 9.0 + p.y * 40.0));
            col += vec3<f32>(1.0, 0.72, 0.28) * fleck * glint * (0.25 + diff * 0.75);
            // Idea 6: iridophore platelet sheen — guanine thin film (n = 1.83, d = 0.12–0.24 µm),
            // R(λ) ∝ sin²(δ/2), δ = 4π·n·d·cosθt/λ; hue walks with the view angle across the flank.
            let skinP = p + vec3<f32>(0.0, swim_phase_skin(t), 0.0);
            let patchMask = smoothstep(0.54, 0.7, noise(skinP * 5.0 + vec3<f32>(3.1, 0.0, 1.7)));
            let filmD = 0.12 + 0.12 * noise(skinP * 11.0);
            let cosI = max(dot(n, -rd), 0.0);
            let cosT = sqrt(1.0 - (1.0 - cosI * cosI) / (1.83 * 1.83));
            let delta = 12.566 * 1.83 * filmD * cosT / vec3<f32>(0.65, 0.55, 0.45);
            let filmR = sin(delta * 0.5) * sin(delta * 0.5);
            col = mix(col, filmR * (0.45 + diff * 0.8) * (0.9 + clamp(treble, 0.0, 1.5) * 0.4), patchMask * 0.55);
            // Idea 4: lateral-line neuromasts — a row of bioluminescent dots along each flank (z≈0 seam of the
            // body, spaced along its y axis); a pulse runs head (+y) to tail (-y), quickened by the air-band FFT.
            let nmCoord = p.y * 14.0;
            let nmId = floor(nmCoord);
            let nmDy = (fract(nmCoord) - 0.5) / 14.0;
            let nmDot = exp(-(nmDy * nmDy + p.z * p.z) * 5200.0) * step(abs(p.y), 0.55) * smoothstep(0.05, 0.25, abs(p.x));
            let nmPulse = pow(0.5 + 0.5 * sin(nmId * 0.55 + t * (3.0 + clamp(fft_air, 0.0, 1.5) * 4.0)), 6.0);
            col += vec3<f32>(0.2, 0.9, 1.0) * nmDot * (0.35 + nmPulse * (0.6 + clamp(fft_air, 0.0, 1.5) * 2.0));
            col = mix(col, bg_color, 0.3); // Pick up ambient nebula light
        } else {
            // Gills: Bioluminescence synced to audio
            let biolum = u.zoom_params.w;
            let glow_color = vec3<f32>(0.0, 1.0, 0.8); // Cyan/Gold
            let emission = glow_color * (1.0 + (bass + fft_gill + treble * 0.5) * biolum);
            // Idea 2: capillary flow — plasma pulses run from gill root to tip (mids set speed),
            // brightest in the generation the regeneration front is currently re-growing.
            let gen = clamp(round((m_id - 2.0) * 10.0), 0.0, 3.0);
            let root = vec3<f32>(sign(p.x) * 0.4, 0.3, 0.0);
            let along = length(p - root);
            let pulse = pow(0.5 + 0.5 * sin(along * 38.0 - t * (4.0 + clamp(mids, 0.0, 1.5) * 3.0)), 6.0);
            let gd = gen - regenFront(t);
            let fresh = exp(-gd * gd * 2.0);
            let capillary = vec3<f32>(1.0, 0.35, 0.55) * pulse * (0.35 + fresh * 1.2) * biolum;
            // ── Idea: regeneration scar — generations the front has passed keep a faint magenta
            let passed = smoothstep(0.15, -0.8, gd);
            let scar = vec3<f32>(0.55, 0.12, 0.45) * passed * (1.0 - fresh) * biolum * 0.3;
            col = base_col * 0.5 + emission * (1.0 + fresh * 0.5) + capillary + scar + vec3<f32>(1.0) * fresnel;
        }

        // Real depth: near = 1, far = 0
        depth = clamp(1.0 - d / MAX_DIST, 0.0, 1.0);
    }

    // ACES on display RGB + gentle gamma
    col = aces(max(col, vec3<f32>(0.0)) * 0.9);
    col = pow(col, vec3<f32>(1.0 / 2.2));

    // ── Idea: current memory — misses sample last frame upstream of Current Warp
    let warp = u.zoom_params.y;
    let flow = vec2<i32>(i32(warp * 5.0 * sin(t * 0.7)), i32(warp * 3.0));
    let src = clamp(coord - flow, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let prev = textureLoad(dataTextureC, src, 0);
    let miss = select(1.0, 0.0, d < MAX_DIST);
    col = mix(col, max(col, prev.rgb * 0.86), miss * nebula_density * 0.45);
    col = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));

    // Semantic alpha: creature coverage is solid, nebula/caustic transmission follows luma
    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let hit_cov = select(0.0, 1.0, d < MAX_DIST);
    let alpha = clamp(mix(0.86 + luma * 0.1, 0.9 + luma * 0.1, hit_cov), 0.0, 1.0);

    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
}
