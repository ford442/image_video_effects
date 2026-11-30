// ═══════════════════════════════════════════════════════════════════
//  gen-celestial-quantum-glass-dragonfly
//  Category: generative
//  Features: dragonfly, quantum, fractal, audio-reactive, mouse-driven, raymarching, crystalline, upgraded-rgba
//  Upgraded: 2026-10-18, 2026-11-30
//  Ideas: Cauchy thin-film wing iridescence, quantum glass caustic core & photon emission,
//         acoustic wing-tip vortex trails; velocity-banked flight roll from the spring's
//         own momentum; vortex-synced wingtip flutter in the wing SDF; hexagonal compound eye lattice; quantum decoherence static;
//         chitinous pterostigma wingtip counterweight & nodus flexion-hinge strut; forewing/hindwing 90-degree counter-stroking phase lag & dorsal ocelli / thoracic flight-muscle striations;
//         reticulate wing venation (longitudinal veins fanning from the root + polygonal cross-vein cells, density from Fractal Density);
//         Fresnel glass membrane (§12.2F Fresnel–Schlick: cells transmit the plasma storm, F0 from Refraction Index, mirror-like at grazing)
//  A packing: display RGBA (RGB=ACES tone-mapped dragonfly scene, A=semantic wing/body alpha), except the .a of
//             texels (0..5, 0), which carry the pointer spring (0: sentinel 7, 1-2: position, 3-4: velocity,
//             5: fract(time)). C is read as colour (.rgb) plus those six alphas.
//  Fixes (2026-11-30): the spring lived in extraBuffer[133..138], which the engine zeroes every frame, so the flight
//         bank never moved; wing phase was time x (1 + 0.5 audio), so late in a session a tiny bass change scrambled
//         the wings (now a bounded phase push); the pointer was vertically mirrored; Fractal Density had no visible
//         effect on the carve (it now sets the vein cell density)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Wing Frequency, y=Fractal Density, z=Refraction Index, w=Glow Intensity

fn rot3x(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn rot3y(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rot3z(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

fn noise3(x: vec3<f32>) -> f32 {
    let p = floor(x);
    let f = fract(x);
    let f_pow = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(
            mix(dot(hash3(p + vec3<f32>(0.0,0.0,0.0)), f - vec3<f32>(0.0,0.0,0.0)),
                dot(hash3(p + vec3<f32>(1.0,0.0,0.0)), f - vec3<f32>(1.0,0.0,0.0)), f_pow.x),
            mix(dot(hash3(p + vec3<f32>(0.0,1.0,0.0)), f - vec3<f32>(0.0,1.0,0.0)),
                dot(hash3(p + vec3<f32>(1.0,1.0,0.0)), f - vec3<f32>(1.0,1.0,0.0)), f_pow.x), f_pow.y),
        mix(
            mix(dot(hash3(p + vec3<f32>(0.0,0.0,1.0)), f - vec3<f32>(0.0,0.0,1.0)),
                dot(hash3(p + vec3<f32>(1.0,0.0,1.0)), f - vec3<f32>(1.0,0.0,1.0)), f_pow.x),
            mix(dot(hash3(p + vec3<f32>(0.0,1.0,1.0)), f - vec3<f32>(0.0,1.0,1.0)),
                dot(hash3(p + vec3<f32>(1.0,1.0,1.0)), f - vec3<f32>(1.0,1.0,1.0)), f_pow.x), f_pow.y), f_pow.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var w = 0.5;
    var x = p;
    for (var i = 0; i < 4; i = i + 1) {
        f = f + w * noise3(x);
        x = x * 2.01;
        w = w * 0.5;
    }
    return f;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sdCappedCylinder(p: vec3<f32>, h: f32, r: f32) -> f32 {
    let d = abs(vec2<f32>(length(p.xz), p.y)) - vec2<f32>(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

fn sdSphere(p: vec3<f32>, s: f32) -> f32 {
    return length(p) - s;
}

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec3<f32>(0.0))) + min(max(d.x, max(d.y, d.z)), 0.0);
}

// Side channels for shading: flapping-wing coordinates (x = span, z = chord)
var<private> g_wingLocal: vec3<f32>;  // written by the last mapWings call
var<private> g_wingHit: vec3<f32>;    // the nearer wing's coordinates, written by mapScene
var<private> g_wingId: f32;           // 0 forewing, 1 hindwing

fn mapWings(p: vec3<f32>, audio_mod: f32, treble: f32, wingPhaseLag: f32) -> f32 {
    var p_w = p;
    let wing_freq = u.zoom_params.x;
    // Audio pushes the stroke phase by a bounded amount. (Scaling absolute time by audio made
    // the phase jump by many radians on small level changes once time had grown.)
    let beat = u.config.x * wing_freq + wingPhaseLag;
    let time = beat + audio_mod * 1.2;

    p_w.y -= sin(time + abs(p_w.x) * 1.5) * 0.4 * abs(p_w.x);
    p_w.z += cos(time + abs(p_w.x) * 1.5) * 0.2 * abs(p_w.x);

    // Idea 6: Mid-wing nodus flexion-hinge torsion beyond |x| = 1.05
    let beyondNodus = smoothstep(0.95, 1.25, abs(p_w.x));
    let nodusTwist = sin(time) * 0.14 * beyondNodus;
    p_w.y += (p_w.z - 0.15) * nodusTwist;

    let fractal_density = u.zoom_params.y;
    var p_f = p_w;
    var scale = 1.0;
    for (var i = 0; i < 4; i = i + 1) {
        p_f = abs(p_f) - vec3<f32>(0.5, 0.1, 0.2) / scale;
        let r_mat = rot3y(0.5 * audio_mod) * rot3z(0.3);
        p_f = r_mat * p_f;
        p_f *= 1.8;
        scale *= 1.8;
    }

    // Idea 6: Chitinous pterostigma wingtip counterweight & leading-edge costa rib
    let spanX = abs(p_w.x);
    let pterostigmaBulge = smoothstep(1.62, 1.72, spanX) * (1.0 - smoothstep(2.08, 2.18, spanX))
                         * smoothstep(0.28, 0.40, p_w.z) * 0.012;
    let nodusPinch = exp(-pow((spanX - 1.05) * 16.0, 2.0)) * smoothstep(0.35, 0.58, p_w.z) * 0.08;
    let base_wing = sdBox(p_w, vec3<f32>(2.5, 0.02 + pterostigmaBulge, 0.6 - nodusPinch));
    let venation = sdBox(p_f, vec3<f32>(1.5, 0.1, 1.0)) / scale;

    // IDEA 5 — vortex-synced wingtip flutter: the same distance/time-driven wave
    // shape that drives the background wingtip vortex (fog loop below) is echoed
    // here at the wing's trailing edge, so the physical wing surface visibly
    // flutters in sync with the vortex it emits into the fog.
    let vortexPhase = sin(length(p_w.xz) * 4.0 - beat * 8.0);
    let trailingEdge = smoothstep(0.8, 2.5, spanX);
    let vortexFlutter = pow(max(vortexPhase, 0.0), 6.0) * (0.015 + treble * 0.05) * trailingEdge;

    g_wingLocal = p_w;
    return max(base_wing, -venation * fractal_density * 0.5) - vortexFlutter;
}

// ── Idea 8: reticulate venation in the wing's own coordinates. Longitudinal veins (costa,
// radius, radial sector, media, cubitus, anal) leave the root and fan toward the tip and the
// trailing edge; between them a polygonal mesh of cross veins divides the membrane into cells.
// `pix` is the world size of one pixel on the surface, used to fade what would alias.
fn wingVeins(w: vec3<f32>, wingId: f32, cellFreq: f32, pix: f32) -> f32 {
    let u_s = clamp((abs(w.x) - 0.2) / 2.3, 0.0, 1.0);
    let z = w.z;
    let costa = abs(z - 0.55);
    var long_d = abs(z - (0.43 - 0.05 * u_s));
    long_d = min(long_d, abs(z - (0.35 - 0.36 * u_s * u_s)));
    long_d = min(long_d, abs(z - (0.23 - 0.72 * pow(u_s, 1.4))));
    long_d = min(long_d, abs(z - (0.11 - 1.05 * u_s)));
    long_d = min(long_d, abs(z - (-0.06 - 1.45 * u_s)));
    long_d = min(long_d, abs(z + 0.575));
    let aa = max(pix, 0.004);
    let longitudinal = max(1.0 - smoothstep(0.022, 0.022 + aa, costa),
                           1.0 - smoothstep(0.009, 0.009 + aa, long_d));

    let q = vec2<f32>(abs(w.x), z * 1.25) * cellFreq;
    let base = floor(q);
    var f1 = 9.0;
    var f2 = 9.0;
    let side = step(0.0, w.x);
    for (var j = -1; j <= 1; j = j + 1) {
        for (var i = -1; i <= 1; i = i + 1) {
            let c = base + vec2<f32>(f32(i), f32(j));
            let jitter = hash3(vec3<f32>(c, wingId * 17.0 + side * 31.0)).xy;
            let d = length(c + 0.15 + 0.7 * jitter - q);
            if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
        }
    }
    let edge = (f2 - f1) * 0.5 / cellFreq;
    let lod = smoothstep(1.3, 3.2, (1.0 / cellFreq) / max(pix, 1e-4));
    let cross = (1.0 - smoothstep(0.004, 0.004 + aa * 0.7, edge)) * lod;
    return max(longitudinal, cross * 0.85);
}

fn mapBody(p: vec3<f32>, audio_mod: f32) -> f32 {
    var p_thorax = p;
    p_thorax.y += sin(p.z * 1.5) * 0.1;
    let thorax = sdCappedCylinder(p_thorax.xzy, 0.8, 0.3);

    let head = sdSphere(p - vec3<f32>(0.0, 0.1, 1.0), 0.35);

    var p_tail = p;
    p_tail.z -= -1.0;
    p_tail.y += sin(p_tail.z * 2.0 + u.config.x * 2.0) * 0.2;
    let tail_base = sdCappedCylinder(p_tail.xzy, 1.5, 0.15 - p_tail.z * 0.05);
    let tail_segments = cos(p_tail.z * 15.0) * 0.05;
    let tail = tail_base + tail_segments;

    var body = smin(thorax, head, 0.2);
    body = smin(body, tail, 0.3);
    return body;
}

fn mapScene(p: vec3<f32>, mouse_pos: vec3<f32>, audio: f32, bank: f32, treble: f32) -> vec2<f32> {
    var p_mod = p;
    let time = u.config.x;

    let dist_mouse = length(p_mod - mouse_pos);
    let vortex_strength = 2.0;
    if (dist_mouse > 0.001) {
        p_mod -= normalize(p_mod - mouse_pos) * exp(-dist_mouse * 2.0) * vortex_strength;
    }

    // IDEA 4 — velocity-banked flight roll: the spring already computes the
    // cursor's own momentum (mouseVel) every frame; feed it into a small extra
    // roll so the dragonfly visibly banks into turns instead of just following.
    p_mod = rot3z(bank) * rot3x(-0.3 + sin(time * 0.5) * 0.1) * rot3y(sin(time * 0.2) * 0.2) * p_mod;

    let body = mapBody(p_mod, audio);

    var p_wings1 = p_mod;
    p_wings1.z -= 0.2;
    var p_wings2 = p_mod;
    p_wings2.z += 0.4;

    // Idea 7: Forewing/hindwing biomechanical 90-degree counter-stroking phase lag
    let wings1 = mapWings(p_wings1, audio, treble, 0.0);
    let local1 = g_wingLocal;
    let wings2 = mapWings(p_wings2, audio * 0.8, treble, 1.5707963);
    let wings = min(wings1, wings2);
    g_wingHit = select(g_wingLocal, local1, wings1 < wings2);
    g_wingId = select(1.0, 0.0, wings1 < wings2);

    let isWing = select(0.0, 1.0, wings < body);
    return vec2<f32>(min(body, wings), isWing);
}

fn getNormal(p: vec3<f32>, mouse_pos: vec3<f32>, audio: f32, bank: f32, treble: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        mapScene(p + e.xyy, mouse_pos, audio, bank, treble).x - mapScene(p - e.xyy, mouse_pos, audio, bank, treble).x,
        mapScene(p + e.yxy, mouse_pos, audio, bank, treble).x - mapScene(p - e.yxy, mouse_pos, audio, bank, treble).x,
        mapScene(p + e.yyx, mouse_pos, audio, bank, treble).x - mapScene(p - e.yyx, mouse_pos, audio, bank, treble).x
    ));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    let coord = vec2<i32>(id.xy);
    if (f32(coord.x) >= res.x || f32(coord.y) >= res.y) { return; }

    let uv = (vec2<f32>(coord) - 0.5 * res) / res.y;
    let time = u.config.x;
    
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let audio  = bass * 1.2 + mids * 0.6;

    // Spring-damper cursor for dragonfly agility. Its state rides in the .a of six texels of
    // row 0 of A/C (the engine zeroes extraBuffer[133..255] every frame). A sentinel guards
    // against another shader's history: anything else restarts the spring on the pointer.
    let rawMouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    var sprungMouse = vec2<f32>(textureLoad(dataTextureC, vec2<i32>(1, 0), 0).a,
                                textureLoad(dataTextureC, vec2<i32>(2, 0), 0).a);
    var mouseVel = vec2<f32>(textureLoad(dataTextureC, vec2<i32>(3, 0), 0).a,
                             textureLoad(dataTextureC, vec2<i32>(4, 0), 0).a);
    let lastClock = textureLoad(dataTextureC, vec2<i32>(5, 0), 0).a;
    let springLive = abs(textureLoad(dataTextureC, vec2<i32>(0, 0), 0).a - 7.0) < 0.01
        && all(abs(sprungMouse - vec2<f32>(0.5)) < vec2<f32>(1.5)) && all(abs(mouseVel) < vec2<f32>(20.0));
    if (!springLive) {
        sprungMouse = rawMouse;
        mouseVel = vec2<f32>(0.0);
    }
    let dt = select(0.016, clamp(fract(fract(time) - lastClock), 0.001, 0.05), springLive);
    let omega = 8.5;
    mouseVel += ((rawMouse - sprungMouse) * (omega * omega) - mouseVel * (2.0 * omega)) * dt;
    sprungMouse += mouseVel * dt;
    var springState = array<f32, 6>(7.0, sprungMouse.x, sprungMouse.y, mouseVel.x, mouseVel.y, fract(time));

    let mx = (sprungMouse.x - 0.5) * 6.0;
    // Generative mode presents storage row 0 at the screen BOTTOM (world +y is screen up),
    // while the pointer's y is top-down.
    let my = (0.5 - sprungMouse.y) * 4.0;
    let mouse_pos = vec3<f32>(mx, my, 0.0);

    // IDEA 4 — velocity-banked flight roll: derive a bounded bank angle from the
    // spring's own momentum (mouseVel), computed once above, consumed here.
    let bank = clamp(mouseVel.x * 0.35, -0.5, 0.5);

    // Camera setup
    var ro = vec3<f32>(0.0, 0.0, -5.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    // Volumetric Plasma Storm (Background) + IDEA 3: Acoustic wing-tip vortex trails
    var fog_col = vec3<f32>(0.0);
    var t_fog = 0.0;
    let fog_steps = 28;
    for (var i = 0; i < fog_steps; i = i + 1) {
        let p_fog = ro + rd * t_fog;
        let d = fbm(p_fog * 0.5 + vec3<f32>(time * 0.2, 0.0, time * 0.1)) * 0.5 + 0.5;
        let fog_density = smoothstep(0.4, 0.8, d) * 0.05;

        // Wingtip vortex swirls in the plasma
        let vortexWave = sin(length(p_fog.xy - mouse_pos.xy) * 4.0 - time * 8.0 * u.zoom_params.x);
        let vortexEmission = pow(max(vortexWave, 0.0), 6.0) * (0.4 + treble * 1.5);

        let pollen = pow(abs(sin(p_fog.x * 5.0 + time) * cos(p_fog.y * 5.0) * sin(p_fog.z * 5.0 - time)), 20.0);
        let glow = vec3<f32>(0.1, 0.5, 0.8) * fog_density
                 + vec3<f32>(0.8, 0.2, 0.9) * pollen * audio
                 + vec3<f32>(0.2, 0.9, 1.4) * vortexEmission * 0.08;

        fog_col += glow * exp(-t_fog * 0.1);
        t_fog += 0.55;
    }

    // Raymarching Object
    var t = 0.0;
    let max_steps = 80;
    var hit = false;
    var hitMat = 0.0;
    var p = ro;

    for (var i = 0; i < max_steps; i = i + 1) {
        p = ro + rd * t;
        let res = mapScene(p, mouse_pos, audio, bank, treble);
        let d = res.x;
        if (d < 0.001) { hit = true; hitMat = res.y; break; }
        if (t > 15.0) { break; }
        t += d * 0.8;
    }

    var col = fog_col;
    var semanticAlpha = 0.0;

    if (hit) {
        let n = getNormal(p, mouse_pos, audio, bank, treble);
        let v = -rd;

        let l1 = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let l2 = normalize(vec3<f32>(-1.0, -0.5, -0.5));

        let dif1 = max(dot(n, l1), 0.0);
        let dif2 = max(dot(n, l2), 0.0);
        let ndotv = max(dot(n, v), 0.0);
        let fre = pow(1.0 - ndotv, 3.0);

        // IDEA 1: Cauchy thin-film dragonfly wing iridescence
        let refr_idx = u.zoom_params.z;
        let etaR = refr_idx;
        let etaG = refr_idx * 1.08;
        let etaB = refr_idx * 1.16;

        let refr_dir_r = refract(rd, n, 1.0 / etaR);
        let refr_dir_g = refract(rd, n, 1.0 / etaG);
        let refr_dir_b = refract(rd, n, 1.0 / etaB);

        let refr_col = vec3<f32>(
            fbm(p + refr_dir_r * 0.5 + vec3<f32>(time, 0.0, 0.0)),
            fbm(p + refr_dir_g * 0.6 + vec3<f32>(0.0, time, 0.0)),
            fbm(p + refr_dir_b * 0.7 + vec3<f32>(0.0, 0.0, time))
        );

        let wingThinFilm = 0.5 + 0.5 * cos(ndotv * 16.0 + vec3<f32>(0.0, 2.094, 4.188));

        var mat_col = mix(vec3<f32>(0.05, 0.1, 0.2), vec3<f32>(0.2, 0.8, 0.9), fre);
        mat_col += refr_col * 0.5;
        let filmCol = wingThinFilm * 0.8 * hitMat * (0.8 + treble * 0.4);

        // ── Idea 8 shading: vein mask on wing hits, in the flapping wing's coordinates
        var vein = 0.0;
        if (hitMat > 0.5) {
            _ = mapScene(p, mouse_pos, audio, bank, treble); // refresh g_wingHit at the hit point
            let pix = t / res.y / max(ndotv, 0.35);
            vein = wingVeins(g_wingHit, g_wingId, 2.0 + 1.7 * u.zoom_params.y, pix);
        }

        // ── Idea 9: glass membrane. Fresnel-Schlick reflectance with F0 from the refraction
        // index; what is not reflected passes through the cells and shows the storm behind.
        // Veins are opaque chitin; the thin film is a reflection and stays on top (a little
        // weaker where the membrane is clearest).
        let f0 = pow((refr_idx - 1.0) / (refr_idx + 1.0), 2.0);
        let schlick = f0 + (1.0 - f0) * pow(1.0 - ndotv, 5.0);
        let transmit = hitMat * (1.0 - schlick) * 0.92 * (1.0 - vein);

        let h1 = normalize(l1 + v);
        let spec = pow(max(dot(n, h1), 0.0), 64.0) * 2.0;

        // IDEA 2: Quantum glass caustic core & bioluminescent photon emission
        let glow_int = u.zoom_params.w;
        let pulse = sin(p.z * 6.0 - time * 12.0 * u.zoom_params.x) * 0.5 + 0.5;
        let lum = vec3<f32>(0.1, 0.85, 1.1) * pulse * audio * glow_int * smoothstep(0.3, 1.0, abs(p.z));
        let eyeGlow = vec3<f32>(1.2, 0.3, 0.9) * smoothstep(0.8, 1.1, p.z) * glow_int;
        
        // Idea 1: Hexagonal compound eye lattice (hex pattern over the head)
        let hexUv = vec2<f32>(p.x, p.y) * 20.0;
        let hexGrid = abs(sin(hexUv.x) + sin(hexUv.x * 0.5 + hexUv.y * 0.866) + sin(hexUv.x * 0.5 - hexUv.y * 0.866));
        let hexPattern = smoothstep(2.0, 2.5, hexGrid) * smoothstep(0.7, 1.1, p.z);
        let compoundEye = vec3<f32>(0.5, 1.0, 0.2) * hexPattern * (1.0 + treble);

        // Idea 2: Quantum decoherence static (noise on the tail)
        let tailMask = smoothstep(0.5, -1.0, p.z);
        let staticNoise = hash3(p * 50.0 + time).x;
        let decoherence = vec3<f32>(0.1, 0.8, 1.0) * staticNoise * tailMask * bass * 0.5;

        // Idea 6: Chitinous pterostigma wingtip counterweight & nodus flexion-hinge strut
        let spanX = abs(p.x);
        let pterostigmaMask = hitMat * smoothstep(1.62, 1.72, spanX) * (1.0 - smoothstep(2.08, 2.18, spanX));
        let nodusCrease = hitMat * exp(-pow((spanX - 1.05) * 18.0, 2.0));
        let pterostigmaGlow = vec3<f32>(1.15, 0.72, 0.18) * pterostigmaMask * (0.45 + fre * 0.8)
                            + vec3<f32>(0.25, 0.95, 1.0) * nodusCrease * (0.35 + treble * 0.5);

        // Idea 7: Dorsal simple ocelli triad on head vertex & thoracic flight-muscle myofibril striations
        let bodyMask = 1.0 - hitMat;
        let ocellusCenter = exp(-length(p.xz - vec2<f32>(0.0, 1.05)) * 28.0);
        let ocellusLateral = exp(-length(vec2<f32>(abs(p.x) - 0.11, p.z - 0.98)) * 28.0);
        let ocelliTriad = vec3<f32>(1.0, 0.92, 0.35) * (ocellusCenter + ocellusLateral) * smoothstep(0.15, 0.32, p.y) * bodyMask * (0.7 + glow_int * 0.4);
        let thoraxMask = bodyMask * smoothstep(0.75, 0.25, abs(p.z));
        let myofibrilWave = 0.5 + 0.5 * sin((p.y * 16.0 + p.z * 11.0) - time * 9.0 * u.zoom_params.x);
        let thoraxMuscleFibers = vec3<f32>(0.15, 0.95, 0.78) * pow(myofibrilWave, 4.0) * thoraxMask * (0.35 + mids * 0.65);

        let lighting = dif1 * vec3<f32>(1.0) + dif2 * vec3<f32>(0.2, 0.3, 0.5);
        col = mix(mat_col * lighting, fog_col * vec3<f32>(0.9, 1.0, 1.08), transmit)
            + filmCol * lighting * (1.0 - 0.4 * transmit)
            + vec3<f32>(0.45, 0.7, 1.0) * schlick * hitMat * (1.0 - vein) * 0.55;
        col = mix(col, vec3<f32>(0.012, 0.05, 0.085) + filmCol * 0.12, vein * 0.88);
        col += spec + lum + eyeGlow + compoundEye + decoherence + pterostigmaGlow + ocelliTriad + thoraxMuscleFibers;
        col = mix(col, fog_col, smoothstep(6.0, 15.0, t));

        // Body is solid 0.95; wing is glass (clearer in the cells, denser at veins, pterostigma and grazing angles)
        let wingAlpha = 0.65 + pterostigmaMask * 0.22 + vein * 0.25 - transmit * 0.18 + schlick * 0.2;
        semanticAlpha = mix(0.95, clamp(wingAlpha, 0.0, 0.95), hitMat);
    } else {
        semanticAlpha = clamp(length(fog_col) * 0.3, 0.0, 0.4);
    }

    // Exact-integer textureLoad from dataTextureC previous frame feedback
    let prev = textureLoad(dataTextureC, coord, 0).rgb;
    let blended = mix(col, prev, 0.06);

    let displayRGB = acesFilm(max(blended, vec3<f32>(0.0)));
    let normDepth = select(1.0, clamp(t / 15.0, 0.0, 0.99), hit);

    textureStore(writeTexture, coord, vec4<f32>(displayRGB, semanticAlpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(normDepth, 0.0, 0.0, 0.0));
    var stored = vec4<f32>(displayRGB, semanticAlpha);
    if (coord.y == 0 && coord.x < 6) { stored.a = springState[coord.x]; }
    textureStore(dataTextureA, coord, stored);
}
