// ═══════════════════════════════════════════════════════════════════
//  Quantum Mycelial Neural Web
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-27, 2026-10-31, 2026-11-29, 2026-12-06
//  Ideas: action-potential spikes along fibres; synaptic junction flares; axonal varicosities (radius swells into boutons that the spike lights as it passes); Fresnel-Schlick myelin sheath rim (E.F Fresnel-Schlick); entanglement phase-lock (Entanglement slider also locks the three axons' spike phases together); calcium waves (a slow green front creeps out along each fibre from a fired crossing and fades); growth tips (web hyphae taper and end in a breathing amber apex, the Spitzenkörper); GCaMP afterglow (fired fibres keep fluorescing from last frame's C and fade, green last: §12.9 I per-channel lag); saltatory conduction (central axons' spike leaps node to node between Nodes of Ranvier)
//  A packing: ACES display RGBA (C = last frame's A, read as display colour for the afterglow)
//  Rescue 2026-11-29: no domain repetition existed (three lone fibres) -> bounded colony of meandering hyphae around
//  them; held-pointer attractor was mirrored in generative present; step-exhausted rays were shaded as hits
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Web Density, .y = Pulse Speed, .z = Bioluminescence, .w = Entanglement

// --- CORE UTILITIES ---
// Rotation matrix
fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 3D Noise for organic structures
fn hash33(p3: vec3<f32>) -> vec3<f32> {
    var p = fract(p3 * vec3<f32>(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + vec3<f32>(33.33));
    return fract((p.xxy + p.yxx) * p.zyx);
}

// 3D Perlin noise
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (vec3<f32>(3.0) - 2.0 * f);
    return mix(
        mix(mix(dot(hash33(i + vec3<f32>(0.0, 0.0, 0.0)), f - vec3<f32>(0.0, 0.0, 0.0)),
                dot(hash33(i + vec3<f32>(1.0, 0.0, 0.0)), f - vec3<f32>(1.0, 0.0, 0.0)), u.x),
            mix(dot(hash33(i + vec3<f32>(0.0, 1.0, 0.0)), f - vec3<f32>(0.0, 1.0, 0.0)),
                dot(hash33(i + vec3<f32>(1.0, 1.0, 0.0)), f - vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
        mix(mix(dot(hash33(i + vec3<f32>(0.0, 0.0, 1.0)), f - vec3<f32>(0.0, 0.0, 1.0)),
                dot(hash33(i + vec3<f32>(1.0, 0.0, 1.0)), f - vec3<f32>(1.0, 0.0, 1.0)), u.x),
            mix(dot(hash33(i + vec3<f32>(0.0, 1.0, 1.0)), f - vec3<f32>(0.0, 1.0, 1.0)),
                dot(hash33(i + vec3<f32>(1.0, 1.0, 1.0)), f - vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}

// The same noise for three channels from one set of lattice hashes.
fn grad3(i: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    let h = hash33(i);
    return vec3<f32>(dot(h, d), dot(h.yzx, d), dot(h.zxy, d));
}

fn noise3(p: vec3<f32>) -> vec3<f32> {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (vec3<f32>(3.0) - 2.0 * f);
    let a = mix(grad3(i, f), grad3(i + vec3<f32>(1.0, 0.0, 0.0), f - vec3<f32>(1.0, 0.0, 0.0)), w.x);
    let b = mix(grad3(i + vec3<f32>(0.0, 1.0, 0.0), f - vec3<f32>(0.0, 1.0, 0.0)),
                grad3(i + vec3<f32>(1.0, 1.0, 0.0), f - vec3<f32>(1.0, 1.0, 0.0)), w.x);
    let c = mix(grad3(i + vec3<f32>(0.0, 0.0, 1.0), f - vec3<f32>(0.0, 0.0, 1.0)),
                grad3(i + vec3<f32>(1.0, 0.0, 1.0), f - vec3<f32>(1.0, 0.0, 1.0)), w.x);
    let e = mix(grad3(i + vec3<f32>(0.0, 1.0, 1.0), f - vec3<f32>(0.0, 1.0, 1.0)),
                grad3(i + vec3<f32>(1.0, 1.0, 1.0), f - vec3<f32>(1.0, 1.0, 1.0)), w.x);
    return mix(mix(a, b, w.y), mix(c, e, w.y), w.z);
}

// Parabolic sine: close enough for a meander, and run on every march step.
fn wave(x: vec3<f32>) -> vec3<f32> {
    let s = fract(x * 0.15915494) * 2.0 - vec3<f32>(1.0);
    return -4.0 * s * (vec3<f32>(1.0) - abs(s));
}

// Radius of the ball the surrounding hyphae grow in; the camera orbits outside it.
const WEB_R = 2.1;

struct Web {
    d: f32,        // sdf
    axial: f32,    // coordinate along the nearest fibre
    junction: f32, // 1 where a second fibre crosses
    fibre: f32,    // axis family 0/1/2
    web: f32,      // 1 on a surrounding hypha, 0 on a central axon
    lane: vec2<f32>, // which surrounding hypha
    along: f32,    // meandering coordinate along that hypha
    cell: f32,     // web spacing
    tip: f32,      // growth-tip tint, continuous in space
    apart: f32,    // 0 where two fibres are equally near, 1 well clear of that seam
    axon: f32,     // distance to the nearest central axon (they run past the colony)
}

// Distance estimation for mycelial network
fn map(p: vec3<f32>, time: f32, audio: f32) -> Web {
    let density = u.zoom_params.x; // Web Density
    let entanglement = u.zoom_params.w; // Entanglement

    var pos = p;

    // Add curl noise distortion based on entanglement
    // a dense web has thin spacing, so ease the warp there or it shatters into static
    let ease = 1.0 - 0.6 * clamp((density - 0.5) / 1.5, 0.0, 1.0) * entanglement;
    pos = pos + noise3(pos * 2.0 + vec3<f32>(time * 0.1)) * entanglement * ease;

    // Create fibrous structures using a sine-based domain repetition and noise
    let spacing = max(0.1, 1.0 - density * 0.4);
    var q = pos / spacing;

    // Apply rotations for entanglement
    q = vec3<f32>(rot(q.z * entanglement * 0.5) * q.xy, q.z);
    q = vec3<f32>(q.x, rot(q.x * entanglement * 0.5) * q.yz);

    // Fibers
    // Idea (varicosities): each axon's radius swells into boutons every ~1 unit of
    // its own axis, where a real axon stores vesicles. Boutons are narrower than
    // 35% so the SDF stays close to conservative for the march below.
    let r0 = 0.1 * density;
    let swell = vec3<f32>(1.0) + 0.35 * sin(q * 6.0);
    let axons = vec3<f32>(length(q.yz), length(q.xz), length(q.xy)) - r0 * swell;

    // The surrounding web: the same three families repeated around the central
    // axons, meandering, each hypha running only as far as the round colony
    // reaches. Centres sit half a cell off-axis so no central axon is doubled.
    let cell = mix(1.45, 1.05, clamp((density - 0.5) / 1.5, 0.0, 1.0)) / spacing;
    let shell = length(p);
    // outside the colony only a bound is needed
    var web = vec3<f32>((shell - WEB_R - 0.3) / spacing);
    var m = q;
    var id = vec3<f32>(0.0);
    var endD = vec3<f32>(1.0);
    if (shell < WEB_R + 0.5) {
        m = q + 0.3 * wave(q.yzx * vec3<f32>(1.7, 1.5, 1.9) + q.zxy * vec3<f32>(0.9, 1.1, 0.7));
        id = floor(m / cell);
        let centre = (id + 0.5) * cell;
        let rel = m - centre;
        let rq = WEB_R / spacing;
        // squared off-axis distance of each family's hypha, and its half length
        let perp2 = vec3<f32>(dot(centre, centre)) - centre * centre;
        let halfLen = sqrt(max(vec3<f32>(rq * rq) - perp2, vec3<f32>(0.0)));
        // the warp can carry a hypha past the colony's edge: it must end there too,
        // in its own apex, or the bounding ball would slice it flat
        endD = max(abs(m) - halfLen, vec3<f32>((shell - WEB_R - 0.05) / spacing));
        // ── Idea 2: growth tips. Each hypha thins toward its end and finishes in a
        // swollen apex (the Spitzenkörper, where a real hypha grows).
        let tipZ = (endD + 0.08) / 0.14;
        let bump = max(vec3<f32>(1.0) - tipZ * tipZ, vec3<f32>(0.0));
        let thin = vec3<f32>(1.0) - 0.4 * smoothstep(vec3<f32>(-0.9), vec3<f32>(-0.15), endD);
        let rw = r0 * (0.9 * thin * swell + 0.55 * bump * bump);
        let ar = abs(rel);
        // a rounded end: past endD the apex closes as a cap, not a flat cut
        let past = max(endD, vec3<f32>(0.0));
        var hyphae = sqrt(max(vec3<f32>(dot(rel, rel)) - rel * rel, vec3<f32>(0.0)) + past * past) - rw;
        // hyphae shorter than a cell are dropped
        hyphae = select(hyphae, vec3<f32>(100.0), halfLen < vec3<f32>(0.6 * cell));
        // never step past the neighbouring cell's hypha
        let wall = vec3<f32>(cell * 0.5) - vec3<f32>(max(ar.y, ar.z), max(ar.x, ar.z), max(ar.x, ar.y));
        hyphae = min(hyphae, wall + vec3<f32>(cell * 0.5 - 2.4 * r0));
        web = max(hyphae, web);
    }

    // Nearest and second-nearest of the six candidates (three per set).
    let loA = min(axons.x, min(axons.y, axons.z));
    let hiA = max(axons.x, max(axons.y, axons.z));
    let loW = min(web.x, min(web.y, web.z));
    let hiW = max(web.x, max(web.y, web.z));
    let midA = axons.x + axons.y + axons.z - loA - hiA;
    let midW = web.x + web.y + web.z - loW - hiW;
    let best = min(loA, loW);
    let second = min(max(loA, loW), min(midA, midW));
    let isWeb = loW < loA;

    // Idea support: axial coordinate of the nearest fibre + which axon it is
    // (the per-fibre phase seed is applied in main so Entanglement can lock it).
    var pick = axons;
    if (isWeb) { pick = web; }
    var fam = 0.0;
    var axial = q.x;
    var along = m.x;
    var lane = id.yz;
    if (pick.y <= pick.x && pick.y <= pick.z) {
        fam = 1.0; axial = q.y; along = m.y; lane = id.xz;
    }
    if (pick.z < pick.x && pick.z < pick.y) {
        fam = 2.0; axial = q.z; along = m.z; lane = id.xy;
    }

    // A second fibre almost as close = a crossing.
    let junction = 1.0 - smoothstep(0.0, 0.18, second - best);
    let apart = smoothstep(0.0, 0.12, second - best);

    // The apex tint belongs to a hypha's own surface and fades off it, so it can
    // never switch on a hard edge where another fibre becomes the nearer one.
    let tipBand = vec3<f32>(1.0) - smoothstep(vec3<f32>(0.08), vec3<f32>(0.3), abs(endD + 0.1));
    let own = vec3<f32>(1.0) - smoothstep(vec3<f32>(0.0), vec3<f32>(0.15), web - vec3<f32>(best));
    let tips = tipBand * own;
    let tip = max(tips.x, max(tips.y, tips.z));

    // Add some noise displacement for organic feel (gentler on the thin hyphae so
    // they stay whole). Far from every fibre only a bound is needed: this noise
    // never exceeds 0.47, so 0.05 * (1 + audio) covers the displacement.
    var d = best * spacing;
    let reach = 0.05 * (1.0 + audio);
    if (d < 3.0 * reach) {
        let gentle = mix(1.0, 0.55, smoothstep(-0.04, 0.04, loA - loW));
        d -= noise(q * 4.0) * 0.1 * (1.0 + audio) * gentle;
    } else {
        d -= reach;
    }

    return Web(d, axial, junction, fam, select(0.0, 1.0, isWeb), lane, along, cell, tip, apart, loA * spacing);
}

// Calculate normal
fn getNormal(p: vec3<f32>, time: f32, audio: f32) -> vec3<f32> {
    // four taps on a tetrahedron
    let e = vec2<f32>(1.0, -1.0) * 0.0006;
    return normalize(
        e.xyy * map(p + e.xyy, time, audio).d + e.yyx * map(p + e.yyx, time, audio).d +
        e.yxy * map(p + e.yxy, time, audio).d + e.xxx * map(p + e.xxx, time, audio).d
    );
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = vec2<f32>(u.config.z, u.config.w);
    let uv = vec2<f32>(global_id.xy) / resolution;
    // HEAD fix: y-up (HEAD left uv.y down, so the picture and the mouse mapping disagreed).
    let st = vec2<f32>(uv.x - 0.5, 0.5 - uv.y) * 2.0;
    let aspect = resolution.x / resolution.y;
    let st_aspect = vec2<f32>(st.x * aspect, st.y);

    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let time = u.config.x;

    // Live audio (binding 12): bass drives displacement/glow as the old
    // "audio" term did; mids tint the membrane, treble sharpens spikes.
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let audio = bass;

    // Camera setup
    // HEAD fix: the camera sat at (0,0,-3), exactly inside the z-axis fibre, so every
    // pixel hit at t=0 and the frame was one flat wash. Orbit it off-axis instead.
    let orbit = time * 0.07;
    let camDir = normalize(vec3<f32>(sin(orbit) * 0.8 + 0.35, 0.45 + 0.2 * sin(orbit * 0.7), -cos(orbit) * 0.8 - 0.45));
    let ro = camDir * 3.2;
    let fwd = -camDir;
    let camR = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), fwd));
    let camU = cross(fwd, camR);
    let rd = normalize(camR * st_aspect.x + camU * st_aspect.y + fwd * 1.5);

    // Mouse interaction - acts as an attractor point
    // The attractor sits 2 units in front of the (orbiting) camera, under the cursor.
    // Generative present shows storage row 0 at the screen bottom, so a cursor at
    // screen y sits at row 1 - y, which is st.y = (y - 0.5) * 2.
    let mouse = u.zoom_config.yz;
    let mouse_world = ro + fwd * 2.0
        + camR * ((mouse.x - 0.5) * 2.0 * aspect * 1.3333)
        + camU * ((mouse.y - 0.5) * 2.0 * 1.3333);

    // Raymarching. Nothing lies within one unit of the orbiting lens.
    var t = 1.0;
    let max_d = 10.0;
    var d = 0.0;
    var axonD = 0.0;
    // Twist and noise displacement steepen the field as Entanglement rises and the
    // spacing shrinks. Zero at default settings, which stride a little longer; as it
    // rises, shorter steps and more of them.
    let stress = max(u.zoom_params.w / max(0.1, 1.0 - u.zoom_params.x * 0.4) - 0.3, 0.0);
    let careful = 1.0 / (1.0 + 0.8 * stress);
    let iters = 64 + i32(min(stress, 2.5) * 48.0);
    // step size factor for volumetric feel
    let stride = mix(0.9, 0.82, min(stress * 4.0, 1.0)) - 0.4 * u.zoom_params.w;
    var p = ro;

    var glow = 0.0;
    let pulse_speed = u.zoom_params.y;

    for (var i = 0; i < iters; i = i + 1) {
        p = ro + rd * t;

        // Warping space towards mouse interaction
        let dist_to_mouse = length(p - mouse_world);
        if (u.zoom_config.w > 0.5 && dist_to_mouse < 2.0) {
            let pull = (2.0 - dist_to_mouse) * 0.5;
            p = mix(p, mouse_world, pull * 0.1);
        }

        let prevAxon = axonD;
        let here = map(p, time, audio);
        d = here.d;
        axonD = here.axon;

        // Accumulate glow based on proximity to surfaces and audio
        glow = glow + 0.01 / (0.01 + abs(d)) * (1.0 + audio * 2.0);

        // past the colony only the central axons remain: a ray moving away from
        // them has nothing left to hit (one still closing on a far axon marches on)
        let outbound = dot(p, rd) > 0.0 && dot(p, p) > (WEB_R + 0.35) * (WEB_R + 0.35);
        if (d < max(0.003, t * 0.0022) || t > max_d || (outbound && t > 3.8 && d > 0.2 && axonD > prevAxon)) {
            break;
        }
        // heavy entanglement folds the field more sharply, and the meander stretches
        // the web, so tread shorter there
        t = t + max(d * stride * (1.0 - 0.18 * here.web) * careful, 0.006 * careful);
    }

    var col = vec3<f32>(0.0);
    // step-exhausted rays that never reached a surface are misses, not hits
    let hit = t < max_d && d < 0.03;
    if (!hit && d > 0.2) {
        t = max_d;
    }
    var spike = 0.0;
    var flare = 0.0;
    var calcium = 0.0;
    var tipGlow = 0.0;

    if (hit) {
        let n = getNormal(p, time, audio);
        let hitRes = map(p, time, audio);

        // Simple lighting
        let l = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, l), 0.0);
        let amb = 0.1;

        let bioluminescence = u.zoom_params.z;
        let pulse = sin(time * pulse_speed + length(p) * 2.0) * 0.5 + 0.5;

        // Base color based on depth and position
        let base_col = mix(vec3<f32>(0.1, 0.3, 0.5), vec3<f32>(0.6, 0.1, 0.4),
                           clamp(sin(p.z * 0.5) * 0.5 + 0.5 + mids * 0.15, 0.0, 1.0));

        // Emission color
        let emit_col = vec3<f32>(0.2, 0.8, 1.0) * bioluminescence * pulse * (1.0 + audio * 3.0);

        col = base_col * (diff + amb) + emit_col * 0.5;

        // Idea 1: action-potential spikes travel along each fibre's axis.
        // Idea 4 (entanglement phase-lock): HEAD seeds were 17 / 41 units of axial phase.
        // Same values at the default Entanglement 0.2; at 1.0 the three axons fire in lockstep.
        // central axons keep seed 0 and cross at the origin; every surrounding
        // hypha has its own seed and crosses its neighbours once per cell
        var seed = 0.0;
        var crossDist = abs(hitRes.axial);
        var crossSeed = 0.0;
        var spread = 2.6;
        if (hitRes.web > 0.5) {
            let node = round(hitRes.along / hitRes.cell - 0.5);
            let h = hash33(vec3<f32>(hitRes.lane, hitRes.fibre * 7.0) + vec3<f32>(17.0));
            seed = h.x * 40.0;
            crossDist = abs(hitRes.along - (node + 0.5) * hitRes.cell);
            crossSeed = fract(h.y + node * 0.618);
            spread = 0.9;
        }

        let seedOff = select(select(0.0, 17.0, hitRes.fibre > 0.5), 41.0, hitRes.fibre > 1.5)
            + seed;
        let axialP = hitRes.axial + seedOff * (1.0 - u.zoom_params.w) * 1.25;
        var spikePhase = sin(axialP * 3.0 - time * pulse_speed * 2.5);
        // ── Idea 3: saltatory conduction. The central axons are myelinated: the
        // spike is only regenerated at the Nodes of Ranvier, so it leaps node to node
        // (phase quantised to the node it last reached) and each node rings bright.
        if (hitRes.web < 0.5) {
            let nodeK = 2.4;
            let nodeA = (floor(hitRes.axial * nodeK) + 0.5) / nodeK;
            let nodeP = sin((nodeA + seedOff * (1.0 - u.zoom_params.w) * 1.25) * 3.0 - time * pulse_speed * 2.5);
            let ring = fract(hitRes.axial * nodeK) - 0.5;
            let atNode = exp(-ring * ring * 60.0);
            spikePhase = mix(nodeP, max(nodeP, spikePhase * 0.6), atNode) * (0.75 + 0.25 * atNode);
            col += vec3<f32>(0.75, 0.9, 1.0) * atNode * 0.3 * bioluminescence;
        }
        spike = pow(max(spikePhase, 0.0), 18.0 - treble * 8.0);
        col += vec3<f32>(0.55, 0.95, 1.0) * spike * bioluminescence * (1.6 + bass);

        // Idea 3 (varicosities): the spike lights each bouton it crosses.
        let bouton = pow(0.5 + 0.5 * sin(hitRes.axial * 6.0), 4.0);
        col += vec3<f32>(0.9, 0.75, 1.0) * bouton * (0.12 + 0.9 * spike) * bioluminescence * (0.5 + mids);

        // Idea 2 (Fresnel-Schlick sheath): grazing angles of the myelin membrane reflect the
        // cool sky; F0 ~ lipid/water interface.
        let ndv = clamp(dot(n, -rd), 0.0, 1.0);
        let fres = 0.06 + 0.94 * pow(1.0 - ndv, 5.0);
        col += vec3<f32>(0.35, 0.7, 1.0) * fres * (0.35 + 0.35 * mids) * (1.0 + bass * 0.5);

        // Idea 2: synaptic junction flares where fibres cross — they fire as
        // the spike train passes, tinted warmer by Entanglement.
        let arrival = pow(max(sin(-time * pulse_speed * 2.5 + axialP * 0.35), 0.0), 6.0);
        flare = hitRes.junction * (0.25 + 0.75 * max(arrival, spike));
        let synCol = mix(vec3<f32>(1.0, 0.62, 0.25), vec3<f32>(1.0, 0.3, 0.75), u.zoom_params.w);
        col += synCol * flare * bioluminescence * 1.4;

        // ── Idea 1: calcium waves. Each crossing the spike train fires releases a
        // slower front that creeps outward along both sides of the fibre and fades.
        // Entanglement locks the crossings into one beat, like the spikes.
        let caClock = fract(time * pulse_speed * 0.28 - crossSeed * (1.0 - u.zoom_params.w));
        let front = (crossDist - caClock * spread) / 0.17;
        let wake = (1.0 - smoothstep(0.0, caClock * spread + 0.001, crossDist)) * 0.18;
        // each fibre has its own front, so it dies away at the seam between two
        calcium = (exp(-front * front) + wake) * (1.0 - caClock) * hitRes.apart;
        col = mix(col, col * 0.55, calcium * 0.6);
        col += vec3<f32>(0.18, 1.0, 0.38) * calcium * bioluminescence * (1.15 + mids * 0.8);

        // Idea 2: the growth tips glow and breathe with Pulse Speed.
        let tip = hitRes.tip;
        // the breath varies across space, not per fibre, so it has no seams either
        let breathe = 0.6 + 0.4 * sin(time * pulse_speed * 1.7 + dot(p, vec3<f32>(2.1, 1.7, 2.6)));
        tipGlow = tip * breathe;
        col = mix(col, col * 0.25, tip);
        col += vec3<f32>(1.0, 0.56, 0.1) * tipGlow * bioluminescence * (1.5 + treble * 1.8);
    }

    // Add volumetric glow
    let bioluminescence = u.zoom_params.z;
    let glow_col = vec3<f32>(0.1, 0.5, 0.8) * glow * 0.014 * bioluminescence;
    col = col + glow_col;

    // Attenuation based on distance
    col = mix(col, vec3<f32>(0.0, 0.0, 0.05), clamp(t / max_d, 0.0, 1.0));

    // Semantic alpha: fibre coverage + spike/flare emission, volumetric glow off-surface.
    let glowA = clamp(glow * 0.012 * bioluminescence, 0.0, 0.6);
    let alpha = select(glowA + 0.02,
        clamp(0.55 + spike * 0.25 + flare * 0.2 + calcium * 0.2 + tipGlow * 0.25, 0.0, 1.0), hit);
    var display = vec4<f32>(acesToneMap(max(col, vec3<f32>(0.0))), alpha);

    let coord = vec2<i32>(global_id.xy);
    // ── Idea 4: GCaMP afterglow. A calcium indicator keeps fluorescing after the
    // action potential has moved on. Last frame's display colour (C = A, already
    // ACES) is held on fibre texels and decays per channel, green slowest, so a
    // spike or a saltatory hop leaves a fading green-cyan wake. Peak-hold with
    // k < 1: never brighter than the brighter of now / last frame, C = 0 gives
    // exactly the current frame, and a foreign picture after a slot switch is gone
    // within a few frames (only where it beats the current fibre colour).
    if (hit) {
        let prev = textureLoad(dataTextureC, coord, 0).rgb;
        let held = clamp(prev, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.78, 0.93, 0.86);
        display = vec4<f32>(max(display.rgb, held), display.a);
    }
    let srcDepth = textureLoad(readDepthTexture, coord, 0).r;
    let depth = select(srcDepth, clamp(1.0 - t / max_d, 0.0, 1.0), hit);
    textureStore(writeTexture, coord, display);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, display);
}
