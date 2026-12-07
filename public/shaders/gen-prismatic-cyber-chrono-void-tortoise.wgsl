// ═══════════════════════════════════════════════════════════════════
//  Prismatic Cyber-Chrono Void-Tortoise
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-08, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: scute growth annuli (chrono-drifting concentric keratin rings per hex scute); hawksbill tortoiseshell mottling with backlit amber keratin translucency gating the pocket glow; triradiate osteoderm sutures; magnetotactic plankton lanes; breath-bubble column rising from the nostrils; carapace clock-hand sweep with hour pips on the marginal rim; amber eyes with a nictitating-membrane blink; shear-lit dinoflagellate wake shed by each flipper stroke; keratin beak on the snout; hinged plastron on the belly; dinoflagellate afterglow (sea-only blue persistence read from C); hour chime flaring the seams and struck pip
//  A packing: ACES display RGBA in A (C = last frame's display colour, read in display space)
//  Fix (2026-11-28): swims upright in the app again (a negated uv.y inverted
//       it) and click rings land under the pointer; whole animal framed (flippers
//       were cut off); scute ids snapped to the lattice (static on the shell).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Time, .y = Audio Reactivity, .z = Brightness, .w = Evolution Speed

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const MAX_DIST: f32 = 20.0;
const BASE_STEPS: i32 = 64;
const STEP_RANGE: f32 = 32.0;    // adaptive steps: 64..96 with Evolution Speed
const SMIN_BODY: f32 = 0.3;      // body/shell blend radius
const SMIN_LIMB: f32 = 0.25;     // limb blend radius
const MAT_BODY: f32 = 1.0;
const MAT_SHELL: f32 = 2.0;

// Axis-angle rotation matrix
fn rot3D(axis: vec3<f32>, angle: f32) -> mat3x3<f32> {
    let s = sin(angle);
    let c = cos(angle);
    let oc = 1.0 - c;
    return mat3x3<f32>(
        oc * axis.x * axis.x + c,           oc * axis.x * axis.y - axis.z * s,  oc * axis.z * axis.x + axis.y * s,
        oc * axis.x * axis.y + axis.z * s,  oc * axis.y * axis.y + c,           oc * axis.y * axis.z - axis.x * s,
        oc * axis.z * axis.x - axis.y * s,  oc * axis.y * axis.z + axis.x * s,  oc * axis.z * axis.z + c
    );
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}
fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}
fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
// 2D hex-tessellation: distance to nearest hex-cell border (shell scutes)
fn hexBorder(p: vec2<f32>) -> f32 {
    let r = vec2<f32>(1.0, 1.7320508);
    let h = r * 0.5;
    let a = fract(p / r) * r - h;
    let b = fract((p + h) / r) * r - h;
    let ga = abs(a);
    let gb = abs(b);
    return 0.5 - min(max(dot(ga, vec2<f32>(0.8660254, 0.5)), ga.x),
                     max(dot(gb, vec2<f32>(0.8660254, 0.5)), gb.x));
}
// Hex cell: xy = offset from scute centre, zw = scute cell id (same lattice as hexBorder)
fn hexCell(p: vec2<f32>) -> vec4<f32> {
    let r = vec2<f32>(1.0, 1.7320508);
    let h = r * 0.5;
    let a = p - floor(p / r) * r - h;
    let b = (p + h) - floor((p + h) / r) * r - h;
    let gv = select(b, a, dot(a, a) < dot(b, b));
    // Rescue: snap the centre to its lattice index (x wraps with the shell's 10
    // columns). `p - gv` differed in the last bits from pixel to pixel, and the
    // id feeds a chaotic hash, so whole scutes broke into static.
    let k = round((p - gv) / h);
    let wrapped = k.x - floor(k.x / 20.0) * 20.0;
    return vec4<f32>(gv, vec2<f32>(wrapped, k.y) * h);
}
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}
// Drifting abyssal motes (background particulate layer)
fn moteField(p: vec2<f32>) -> f32 {
    let cell = floor(p);
    let f = fract(p) - 0.5;
    let jitter = vec2<f32>(hash21(cell + 3.0), hash21(cell + 11.0)) - 0.5;
    let mote = 1.0 - smoothstep(0.0, 0.06, length(f - jitter * 0.7));
    return mote * step(0.93, hash21(cell));
}

// KIFS fractal for the shell's pocket dimension (iteration count = LOD input)
fn kifs(p: vec3<f32>, time: f32, iters: i32) -> f32 {
    var z = p;
    var scale = 1.0;
    let axis = vec3<f32>(0.57735027, 0.57735027, 0.57735027); // normalize(1,1,1)
    for (var i = 0; i < iters; i++) {
        z = abs(z) - vec3<f32>(0.5, 0.5, 0.5);
        z = z * rot3D(axis, time * 0.1);
        z = z * 2.0;
        scale = scale * 2.0;
    }
    return (length(z) - 1.0) / scale;
}

// Gravitational drag from mouse (branchless; mouse pre-centered, y=0 top kept)
// Rescue: mouse y is screen-down; flip into world-up. The old 2/(d+0.5)
// drag twisted the whole body ~4 rad at the idle (centred) cursor and
// shredded the anatomy; now a gentle Gaussian twist that grows on press.
// Body space is `p * dragTwist(p)`; `dragTwist(q) * q` maps a body point back.
fn dragTwist(p: vec3<f32>) -> mat3x3<f32> {
    let mouse = (u.zoom_config.yz - 0.5) * vec2<f32>(2.0, -2.0);
    let mouse_pos = vec3<f32>(mouse, 0.0);
    let dist_to_mouse = length(p - mouse_pos);
    let twist_angle = 0.35 * exp(-dist_to_mouse * dist_to_mouse * 0.35);
    let dragAxis = normalize(mouse_pos + vec3<f32>(0.0, 0.0, 1.0));
    return rot3D(dragAxis, twist_angle * (1.0 + u.zoom_config.w * 2.0));
}

// ── Idea 7: eyes. One amber iris with a round pupil and a catchlight on each
//    side of the head, and a pale third eyelid (nictitating membrane) that
//    sweeps up every few seconds. Returns colour + coverage in body space.
fn turtleEye(pd: vec3<f32>, time: f32, glow: f32) -> vec4<f32> {
    let headEnd = vec3<f32>(0.0, 0.25 + sin(time * 0.4) * 0.1, 2.1); // matches the head capsule
    let outward = normalize(vec3<f32>(0.68, 0.4, 0.62));
    let q = vec3<f32>(abs(pd.x), pd.y, pd.z) - (headEnd + outward * 0.32);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), outward));
    let e = vec2<f32>(dot(q, right), dot(q, cross(outward, right))) / 0.125;
    let r = length(e);
    let cover = (1.0 - smoothstep(1.18, 1.3, r)) * (1.0 - smoothstep(0.07, 0.1, abs(dot(q, outward))));
    if (cover <= 0.0) { return vec4<f32>(0.0); }
    let fibres = 0.78 + 0.22 * sin(atan2(e.y, e.x) * 17.0);
    let iris = smoothstep(0.36, 0.44, r) * (1.0 - smoothstep(0.76, 0.88, r));
    var c = vec3<f32>(0.006, 0.012, 0.014) + vec3<f32>(1.0, 0.58, 0.08) * iris * fibres * glow;
    c += vec3<f32>(1.3) * (1.0 - smoothstep(0.1, 0.19, length(e - vec2<f32>(0.3, 0.34))));
    // lid: closes quickly, holds a beat, opens
    let ph = fract(u.config.x * 0.21 + 0.12);
    let closed = smoothstep(0.0, 0.035, ph) * (1.0 - smoothstep(0.07, 0.115, ph));
    let edge = -1.15 + 2.35 * closed;
    let membrane = (1.0 - smoothstep(edge - 0.08, edge, e.y)) * step(0.001, closed);
    let lidCol = vec3<f32>(0.1, 0.22, 0.24) + vec3<f32>(0.45, 0.7, 0.72) * exp(-abs(e.y - edge + 0.08) * 9.0);
    c = mix(c, lidCol, membrane * 0.92);
    // scaly socket ridge round the eyeball
    let ridge = smoothstep(0.92, 1.04, r);
    c = mix(c, vec3<f32>(0.05, 0.16, 0.18) * (0.7 + 0.3 * sin(atan2(e.y, e.x) * 11.0)), ridge);
    return vec4<f32>(c, cover);
}

// One flashing cell: a round point at a jittered spot, each on its own clock
fn sparkField(p: vec2<f32>, time: f32) -> f32 {
    let cell = floor(p);
    let seed = hash21(cell + 7.0);
    let jitter = vec2<f32>(seed, fract(seed * 57.31)) - 0.5;
    let dotShape = 1.0 - smoothstep(0.04, 0.3, length(fract(p) - 0.5 - jitter * 0.45));
    return dotShape * step(0.4, fract(seed * 13.7)) * (0.55 + 0.45 * sin(time * 9.0 + seed * 40.0));
}

// ── Idea 8: shear-lit wake. Dinoflagellates flash only where water is sheared,
//    so each flipper sheds blue sparks whose brightness is the stroke speed at
//    the moment of shedding; they trail aft, out and up, hidden by the body.
fn flipperWake(ro: vec3<f32>, rd: vec3<f32>, tMax: f32, time: f32) -> f32 {
    let rate = 1.8;                       // puffs shed per chrono second
    let newest = floor(time * rate);
    let sub = fract(time * rate);
    // flipper tips (front pair, then back pair), carried by the drag twist
    let r0 = vec3<f32>(1.62, -0.72, 1.04);
    let r1 = r0 * vec3<f32>(-1.0, 1.0, 1.0);
    let r2 = r0 * vec3<f32>(1.0, 1.0, -1.0);
    let r3 = r0 * vec3<f32>(-1.0, 1.0, -1.0);
    let t0 = dragTwist(r0) * r0;
    let t1 = dragTwist(r1) * r1;
    let t2 = dragTwist(r2) * r2;
    let t3 = dragTwist(r3) * r3;
    // all four flippers at once: one lane each
    let tx = vec4<f32>(t0.x, t1.x, t2.x, t3.x) - ro.x;
    let ty = vec4<f32>(t0.y, t1.y, t2.y, t3.y) - ro.y;
    let tz = vec4<f32>(t0.z, t1.z, t2.z, t3.z) - ro.z;
    let side = vec4<f32>(1.0, -1.0, 1.0, -1.0);
    let beat = vec4<f32>(1.0, -1.0, -1.0, 1.0);   // stroke phase of the capsules
    var glow = 0.0;
    for (var k = 0; k < 4; k++) {
        let age = (f32(k) + sub) / rate;
        let born = (newest - f32(k)) / rate;
        let stroke = born * 0.8;
        let effort = cos(stroke);
        let weight = (0.2 + 0.8 * effort * effort) * smoothstep(0.0, 0.14, age)
                   * max(1.0 - age * rate / 4.0, 0.0);
        let swirl = vec2<f32>(cos(age * 5.0 + born), sin(age * 5.0 + born)) * 0.09 * age;
        let radius = 0.11 + 0.14 * age;
        let cx = tx + side * (0.3 * age) + swirl.x;
        let cy = ty + beat * (sin(stroke) * 0.15) + 0.2 * age + swirl.y;
        let cz = tz - 0.5 * age;
        let s = max(cx * rd.x + cy * rd.y + cz * rd.z, vec4<f32>(0.0));
        let ox = s * rd.x - cx;
        let oy = s * rd.y - cy;
        let oz = s * rd.z - cz;
        // compact gaussian-like falloff, hidden behind whatever the ray hit
        let q = max(1.0 - (ox * ox + oy * oy + oz * oz) / (4.0 * radius * radius), vec4<f32>(0.0));
        let q2 = q * q;
        glow += weight * dot(q2 * q2, saturate((tMax + 0.12 - s) * 5.0));
    }
    return glow;
}

// Main SDF map: returns vec2(distance, materialID)
fn map(p: vec3<f32>, time: f32, audioWobble: f32, kIters: i32) -> vec2<f32> {
    let pd = p * dragTwist(p);

    // Tortoise body base (audio-pulsing breath)
    let breathe = 1.0 + audioWobble * 0.04;
    let body = length(pd * vec3<f32>(1.0, 2.0, 1.0)) - 1.5 * breathe;

    // Limbs + head + tail: smooth-union capsules (slow swimming gait)
    let gait = time * 0.8;
    var limbs = 1000.0;
    limbs = min(limbs, sdCapsule(pd, vec3<f32>( 0.9, -0.4,  0.6), vec3<f32>( 1.5, -0.7 + sin(gait) * 0.15,  1.0), 0.28));
    limbs = min(limbs, sdCapsule(pd, vec3<f32>(-0.9, -0.4,  0.6), vec3<f32>(-1.5, -0.7 - sin(gait) * 0.15,  1.0), 0.28));
    limbs = min(limbs, sdCapsule(pd, vec3<f32>( 0.9, -0.4, -0.6), vec3<f32>( 1.5, -0.7 - sin(gait) * 0.15, -1.0), 0.28));
    limbs = min(limbs, sdCapsule(pd, vec3<f32>(-0.9, -0.4, -0.6), vec3<f32>(-1.5, -0.7 + sin(gait) * 0.15, -1.0), 0.28));
    limbs = min(limbs, sdCapsule(pd, vec3<f32>(0.0, 0.1, 1.2), vec3<f32>(0.0, 0.25 + sin(gait * 0.5) * 0.1, 2.1), 0.32)); // head
    limbs = min(limbs, sdCapsule(pd, vec3<f32>(0.0, -0.3, -1.2), vec3<f32>(0.0, -0.4, -1.8), 0.15));                     // tail

    // Shell: base dome intersected with KIFS pocket dimension (distance-LOD iters)
    let shell_base = length(pd * vec3<f32>(1.0, 1.5, 1.0) - vec3<f32>(0.0, 0.5, 0.0)) - 1.6;
    let shell_fractal = kifs(pd, time, kIters);
    let shell = max(shell_base, shell_fractal * 0.5);

    // Smooth-union the anatomy, branchless material pick
    let flesh = smin(body, limbs, SMIN_LIMB);
    let tortoise = smin(flesh, shell, SMIN_BODY);
    var mat = select(MAT_BODY, MAT_SHELL, shell < flesh);

    // Idea 5: breath-bubble column. Three bubbles leave the nostrils on a
    // looping breath and wobble upward, swelling as they rise; bass puffs
    // them larger. Material 3 shades them as thin glass shells.
    var bubbles = 1000.0;
    for (var bi = 0; bi < 3; bi++) {
        let ph = fract(time * 0.35 + f32(bi) * 0.333);
        let bc = vec3<f32>(sin(ph * 9.0 + f32(bi)) * 0.12, 0.45 + ph * 2.6, 2.2 + ph * 0.3);
        bubbles = min(bubbles, length(pd - bc) - (0.05 + ph * 0.13) * (1.0 + audioWobble * 0.4));
    }
    let withBubbles = min(tortoise, bubbles);
    mat = select(mat, 3.0, bubbles < tortoise);
    return vec2<f32>(withBubbles, mat);
}

fn calcNormal(p: vec3<f32>, time: f32, audioWobble: f32, kIters: i32) -> vec3<f32> {
    let e = vec2<f32>(0.002, 0.0);
    let dx = map(p + e.xyy, time, audioWobble, kIters).x - map(p - e.xyy, time, audioWobble, kIters).x;
    let dy = map(p + e.yxy, time, audioWobble, kIters).x - map(p - e.yxy, time, audioWobble, kIters).x;
    let dz = map(p + e.yyx, time, audioWobble, kIters).x - map(p - e.yyx, time, audioWobble, kIters).x;
    return normalize(vec3<f32>(dx, dy, dz));
}
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let pixel = vec2<i32>(gid.xy);
    let res = u.config.zw;
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

    let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);

    // Sliders — all four live (remapped off the misused config.yzw)
    let timeOffset = u.zoom_params.x;      // "Time" — chrono phase offset
    let audioReact = u.zoom_params.y;      // "Audio Reactivity"
    let brightness = u.zoom_params.z;      // "Brightness" — exposure
    let evoSpeed = u.zoom_params.w;        // "Evolution Speed" — time scale

    let time = u.config.x * evoSpeed * 0.4 + timeOffset * 2.0;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let audioWobble = bass * audioReact;

    // Adaptive march budget scales with Evolution Speed
    let steps = BASE_STEPS + i32(clamp(evoSpeed * 6.0, 0.0, STEP_RANGE));

    // Camera: slow orbit + mouse parallax, rebuilt in-code
    let camA = time * 0.08 + (u.zoom_config.y - 0.5) * 0.9;
    let camR = 6.4 - u.zoom_config.w * 1.2; // mouse-down leans in
    let cr = rot3D(vec3<f32>(0.0, 1.0, 0.0), camA);
    let ro = cr * vec3<f32>(0.0, 1.3 - (u.zoom_config.z - 0.5) * 1.2, camR);
    // Generative output is presented y-up (storage row 0 is the screen bottom),
    // so rows already increase upward. Tilt down far enough to frame all four
    // flippers.
    let rd = cr * normalize(vec3<f32>(uv.x, uv.y - 0.27, -1.5));

    // Raymarch: growing epsilon, KIFS distance-LOD, early exits
    var t = 0.0;
    var hit = false;
    var mat = 0.0;
    for (var i = 0; i < steps; i++) {
        let p = ro + rd * t;
        let kIters = select(4, 3, t > 9.0); // LOD: fewer KIFS folds far away
        let m = map(p, time, audioWobble, kIters);
        let eps = 0.001 * (1.0 + t * 0.4);
        if (m.x < eps) { hit = true; mat = m.y; break; }
        t += m.x * 0.9;
        if (t > MAX_DIST) { break; }
    }

    var col = vec3<f32>(0.0);
    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p, time, audioWobble, 4);
        let lig = normalize(vec3<f32>(0.6, 0.9, 0.5));
        let dif = max(dot(n, lig), 0.0);
        let fre = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        let spec = pow(max(dot(reflect(-lig, n), -rd), 0.0), 24.0);

        // Cheap soft shadow toward the key light (hit pixels only, 8 taps)
        var shadow = 1.0;
        var st = 0.05;
        for (var s = 0; s < 8; s++) {
            let sd = map(p + lig * st, time, audioWobble, 3).x;
            shadow = min(shadow, 8.0 * sd / st);
            st += clamp(sd, 0.05, 0.4);
        }
        shadow = clamp(shadow, 0.2, 1.0);

        // Obsidian-glass flesh with prismatic Fresnel rim
        let fleshCol = vec3<f32>(0.08, 0.13, 0.18) * (0.3 + dif * shadow * 0.9)
                     + vec3<f32>(0.3, 0.9, 1.0) * fre * 0.5
                     + vec3<f32>(1.0) * spec * 0.6;

        // Chrono-glass shell: hex-scute tessellation with emissive seams
        let sp = vec2<f32>(atan2(p.z, p.x) / TAU + 0.5, p.y * 0.25 + 0.5);
        let scute = hexBorder(sp * vec2<f32>(10.0, 6.0));
        let seam = (1.0 - smoothstep(0.0, 0.05, scute)) * (0.6 + treble * audioReact * 0.5);
        let pocketHue = mix(vec3<f32>(0.0, 1.0, 1.0), vec3<f32>(1.0, 0.0, 1.0),
                            0.5 + 0.5 * sin(time + t * 5.0 + mids * audioReact * 2.0));

        // Idea 1 — scute growth annuli: concentric keratin growth rings inside each
        // scute, drifting outward with chrono time (one ring laid per chrono "year").
        let hc = hexCell(sp * vec2<f32>(10.0, 6.0));
        let hexR = max(dot(abs(hc.xy), vec2<f32>(0.8660254, 0.5)), abs(hc.x)); // 0 centre .. 0.5 border
        let scuteSeed = hash21(hc.zw);
        let ringCount = 4.0 + scuteSeed * 3.0;
        let ringPhase = hexR * ringCount - time * 0.15 - scuteSeed * 4.0;
        let ringLine = smoothstep(0.78, 0.98 - min(treble * audioReact, 1.0) * 0.1, abs(fract(ringPhase) - 0.5) * 2.0);
        let annuli = ringLine * smoothstep(0.03, 0.12, hexR);
        // Idea 3: triradiate osteoderm sutures from each scute center.
        let spoke0 = abs(dot(hc.xy, vec2<f32>(1.0, 0.0)));
        let spoke1 = abs(dot(hc.xy, vec2<f32>(-0.5, 0.8660254)));
        let spoke2 = abs(dot(hc.xy, vec2<f32>(-0.5, -0.8660254)));
        let spokeMin = min(spoke0, min(spoke1, spoke2));
        let suture = smoothstep(0.07, 0.014, spokeMin) * smoothstep(0.1, 0.42, hexR);

        // Idea 2 — hawksbill tortoiseshell: per-scute melanin blotches over amber keratin;
        // amber windows transmit the backlit pocket glow, dark patches occlude it.
        let mottleN = valueNoise(hc.xy * 5.0 + hc.zw * 1.7 + scuteSeed * 13.0);
        let melanin = smoothstep(0.42, 0.62, mottleN * 0.8 + scuteSeed * 0.35);
        let backlit = pow(clamp(1.0 - dif, 0.0, 1.0), 2.0) * (0.6 + bass * audioReact * 0.3);
        let amber = vec3<f32>(0.95, 0.52, 0.16);
        let keratinWindow = mix(1.0, 0.25, melanin);
        let keratin = mix(amber, vec3<f32>(0.12, 0.05, 0.02), melanin) * (0.18 + backlit * 0.35);

        let shellCol = vec3<f32>(0.05, 0.1, 0.14) * (0.3 + dif * shadow * 0.8)
                     + keratin * (0.5 + dif * shadow * 0.5)
                     + pocketHue * (0.35 + bass * audioReact * 0.5) * keratinWindow * (1.0 - annuli * 0.45)
                     + amber * annuli * 0.12 * (1.0 - melanin)
                     + vec3<f32>(0.26, 0.85, 1.0) * suture * (0.18 + mids * audioReact * 0.22)
                     + pocketHue.brg * seam * 1.2
                     + vec3<f32>(1.0) * spec * 0.8;

        // Idea 6: carapace clock-hand sweep. A luminous hand rotates about
        // the shell's crown once per chrono minute, leaving a fading arc of
        // re-lit scutes behind it; twelve hour pips sit on the marginal rim.
        let shellAng = atan2(p.z, p.x);
        let lag = fract((shellAng - time * 0.6) / TAU);
        let sweep = exp(-lag * 9.0) * smoothstep(0.0, 0.02, lag) + exp(-(1.0 - lag) * 120.0);
        let pipAng = abs(fract(shellAng / TAU * 12.0) - 0.5);
        let rimBand = exp(-pow((p.y - 0.15) * 7.0, 2.0));
        let pips = smoothstep(0.08, 0.02, pipAng) * rimBand;
        // ── Idea 10: hour chime. Each time the hand crosses one of the twelve
        // pips the seams ring with a flare that decays before the next hour,
        // the pocket glow swells through the amber, and the struck pip burns hottest.
        let hourPh = fract(time * 0.6 / TAU * 12.0);
        let chime = exp(-hourPh * 5.0) * smoothstep(0.0, 0.03, hourPh);
        let struck = pips * exp(-lag * 40.0);
        let shellLit = shellCol + vec3<f32>(1.0, 0.82, 0.45) * (sweep * (0.45 + mids * audioReact * 0.4) * (1.0 - annuli * 0.3) + pips * 0.5)
                     + (pocketHue.brg * seam * 1.6 + pocketHue * keratinWindow * 0.45 + vec3<f32>(1.0, 0.9, 0.6) * struck * 2.5) * chime;

        // Bubble glass: fresnel rim + spec, mostly clear.
        let bubbleCol = vec3<f32>(0.5, 0.95, 1.0) * (0.08 + fre * 1.4) + vec3<f32>(1.0) * spec * 1.2;

        col = select(fleshCol, shellLit, mat > 1.5);
        let pd = p * dragTwist(p);
        let eye = turtleEye(pd, time, 0.75 + bass * audioReact * 0.45);
        col = mix(col, eye.rgb + vec3<f32>(1.0) * spec * 0.4, eye.a * f32(mat < 1.5));
        // ── Idea (2026-11-30): keratin beak. A hooked plate on the snout,
        // ahead of the eyes the head capsule already carries.
        let beakP = pd - vec3<f32>(0.0, 0.1, 2.02);
        let beak = exp(-dot(beakP * vec3<f32>(7.0, 5.5, 4.0), beakP * vec3<f32>(7.0, 5.5, 4.0)));
        let hook = smoothstep(0.12, -0.08, beakP.y);
        let onFlesh = f32(mat < 1.5);
        col = mix(col, vec3<f32>(0.28, 0.16, 0.07) * (0.35 + dif * 0.55), beak * hook * onFlesh * 0.92);
        // ── Idea (2026-11-30): plastron. The belly the dome does not cover
        // is a pale plate, split by one transverse hinge and two seams.
        let belly = smoothstep(0.0, -0.4, pd.y) * smoothstep(1.35, 0.45, length(pd.xz)) * onFlesh;
        let hinge = exp(-abs(pd.z) * 16.0);
        let seamX = exp(-abs(abs(pd.x) - 0.38) * 20.0);
        let seamZ = exp(-abs(abs(pd.z) - 0.45) * 20.0);
        col = mix(col, vec3<f32>(0.78, 0.66, 0.4) * (0.3 + dif * 0.45), belly * 0.82);
        col *= 1.0 - belly * (hinge * 0.5 + seamX * 0.28 + seamZ * 0.28);
        col = select(col, bubbleCol, mat > 2.5);
    }

    // Abyssal quantum sea: depth gradient + drifting motes + plankton glow
    let abyss = mix(vec3<f32>(0.02, 0.05, 0.1), vec3<f32>(0.0, 0.01, 0.03), saturate(uv.y + 0.5));
    let motes = moteField(uv * 8.0 + vec2<f32>(time * 0.1, -time * 0.05)) * (0.3 + mids * audioReact * 0.4);
    // Idea 4: magnetotactic plankton lanes advected by abyssal field lines.
    let laneDir = normalize(vec2<f32>(0.86, 0.5));
    let laneCoord = dot(uv + vec2<f32>(sin(time * 0.2), cos(time * 0.17)) * 0.15, laneDir);
    let planktonLane = pow(0.5 + 0.5 * sin(laneCoord * 30.0 - time * (2.3 + bass * 2.0)), 4.0) * exp(-abs(uv.y + 0.05) * 2.4);
    let planktonGlow = planktonLane * (0.2 + treble * audioReact * 0.35);

    // Engine ripple rings shimmering across the sea (guarded loop, <=50)
    let rippleCount = min(u32(u.config.y), 50u);
    var rippleGlow = 0.0;
    for (var ri = 0u; ri < rippleCount; ri++) {
        let rp = u.ripples[ri];
        let age = u.config.x - rp.z;
        // pointer y is 0 at the screen top, which is the highest storage row
        let ruv = (vec2<f32>(rp.x, 1.0 - rp.y) - 0.5) * res / min(res.x, res.y);
        let ring = abs(length(uv - ruv) - age * 0.6);
        rippleGlow += (1.0 - smoothstep(0.0, 0.03, ring)) * exp(-max(age, 0.0) * 1.5) * step(0.0, age);
    }
    rippleGlow = min(rippleGlow, 1.5);

    col = select(abyss + vec3<f32>(0.4, 0.8, 0.9) * motes + vec3<f32>(0.2, 0.7, 0.9) * rippleGlow + vec3<f32>(0.25, 0.95, 0.7) * planktonGlow, col, hit);
    col += vec3<f32>(0.2, 0.7, 0.9) * rippleGlow * select(0.3, 0.0, hit);

    // Idea 8 composite: discrete plankton flashes inside the shed puffs
    let puffs = flipperWake(ro, rd, select(MAX_DIST, t, hit), time);
    var speck = 0.0;
    if (puffs > 0.002) {
        speck = sparkField(uv * 46.0 + vec2<f32>(time * 1.1, -time * 1.5), time)
              + sparkField(uv * 83.0 - vec2<f32>(time * 1.9, time * 0.9), time + 2.0) * 0.7;
    }
    let wake = puffs * (0.2 + speck * 1.7) * (0.85 + bass * audioReact * 0.5);
    col += mix(vec3<f32>(0.03, 0.3, 1.0), vec3<f32>(0.55, 0.9, 1.0), saturate(speck)) * wake;

    col = acesToneMap(col * (0.6 + brightness * 0.8)); // Brightness = exposure
    // ── Idea 9: dinoflagellate afterglow. Real dinoflagellate flashes fade over
    // a fraction of a second, so in the open sea the last frame's light (C, in
    // display space: no HDR feedback) lingers if it was blue bioluminescence:
    // max() leaves the static abyss untouched and only moving sparks, lanes and
    // motes leave tails. Gain 0.9 < 1; zero C is a no-op; another effect's
    // picture in C persists only where it is blue-dominant and fades in ~25 frames.
    let prevC = textureLoad(dataTextureC, pixel, 0).rgb;
    let bioMask = saturate((prevC.b - prevC.r) * 4.0) * select(1.0, 0.0, hit);
    col = max(col, clamp(prevC, vec3<f32>(0.0), vec3<f32>(1.0)) * (0.9 * bioMask));
    // Semantic alpha: solid anatomy coverage when hit, glow density (motes/rings) in the sea
    let seaDensity = clamp(0.12 + motes * 0.6 + rippleGlow * 0.5 + planktonGlow * 0.45 + wake * 0.4, 0.0, 1.0);
    let bodyCoverage = clamp(0.8 + 0.2 * (1.0 - t / MAX_DIST), 0.0, 1.0);
    // Bubble glass is mostly clear: coverage tracks its fresnel rim.
    let alpha = select(seaDensity, select(bodyCoverage, clamp(0.25 + dot(col, vec3<f32>(0.33)) * 0.6, 0.0, 0.9), mat > 2.5), hit);
    let depth = select(0.0, clamp(1.0 - t / MAX_DIST, 0.0, 1.0), hit);

    textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
}
