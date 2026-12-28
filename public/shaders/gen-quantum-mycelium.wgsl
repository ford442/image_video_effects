// ═══════════════════════════════════════════════════════════════════
//  Quantum Mycelium
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-19, 2026-11-29, 2026-11-30, 2026-12-13, 2026-12-28
//  Ideas (2026-12-28, each waits for music): guttation beads (clear droplets on the wall of near
//         threads, laid out in axis-angle cells and shaded as water; mids); pore charge (the pulse piles up
//         against the septum ahead, the pore glows, and a spark crosses at the step; bass); and in
//         gen-quantum-mycelium-lens, dust motes on the slide (treble)
//  Ideas (2026-12-13, multipass, in gen-quantum-mycelium-lens): microscope
//         focus pull to the depth under the pointer; depth-aware signal
//         bloom; screen-space occlusion in the crevices between hyphae
//  Ideas (earlier): septate rings along cylinder axis; neighbor-cell fusion bridges; cytoplasmic streaming granules; melanized wound rim;
//         clamp-connection hooks beside each septum; compartment-quantized pulse stepping between septa;
//         apical vesicles at the bridge tip; hyphal sheath on near-miss rays;
//         subapical branch behind the bridge tip; Woronin body on the septum flank
//  Graph: march (this file) -> lens (gen-quantum-mycelium-lens)
//  A packing: G-buffer (HDR rgb pre-ACES, depth t/maxT, 1 = miss); C unused here
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Network Density, y=Growth Chaos, z=Pulse Speed, w=Edge Softness

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash33(p: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

// Rescue: fbm summed raw hash33 (white noise), so the domain warp was a new
// random offset at every march sample and the picture was speckle. It is
// now value noise (trilinear lattice hashes), 2 octaves.
fn vnoise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let n000 = hash33(i).x;
    let n100 = hash33(i + vec3<f32>(1.0, 0.0, 0.0)).x;
    let n010 = hash33(i + vec3<f32>(0.0, 1.0, 0.0)).x;
    let n110 = hash33(i + vec3<f32>(1.0, 1.0, 0.0)).x;
    let n001 = hash33(i + vec3<f32>(0.0, 0.0, 1.0)).x;
    let n101 = hash33(i + vec3<f32>(1.0, 0.0, 1.0)).x;
    let n011 = hash33(i + vec3<f32>(0.0, 1.0, 1.0)).x;
    let n111 = hash33(i + vec3<f32>(1.0, 1.0, 1.0)).x;
    return mix(mix(mix(n000, n100, w.x), mix(n010, n110, w.x), w.y),
               mix(mix(n001, n101, w.x), mix(n011, n111, w.x), w.y), w.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var bp = p;
    var amp = 0.5;
    for (var i = 0; i < 2; i++) {
        f += amp * vnoise3(bp);
        bp *= 2.0;
        amp *= 0.5;
    }
    return f / 0.75;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sdCylinder(p: vec3<f32>, c: vec3<f32>) -> f32 {
    return length(p.xz - c.xy) - c.z;
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

var<private> g_time: f32;
var<private> g_mouse: vec2<f32>;
var<private> g_audio: f32;
var<private> g_mouse3D: vec3<f32>;
var<private> g_ro: vec3<f32>;
var<private> g_granule: f32;
var<private> g_wound: f32;
var<private> g_compartment: f32;
var<private> g_vesicle: f32;
var<private> g_plug: f32;
var<private> g_plugSeal: f32;
var<private> g_sweat: f32;      // set by main: 0 in silence, mids swell the guttation beads
var<private> g_dewP: vec3<f32>; // xy = position inside a guttation bead in bead radii, z = 1 if this cell has one
var<private> g_along: f32;      // 0..1 along the septal compartment, 1 at the septum the pulse meets next

// returns (sdf, septum, threadCenterDist)
fn map(p: vec3<f32>) -> vec3<f32> {
    var bp = p;
    let density = max(u.zoom_params.x, 0.5);
    let chaos = u.zoom_params.y;

    let cell = vec3<f32>(5.0 / density);
    var q = bp;

    let noiseOffset = vec3<f32>(
        fbm(q * 0.5 + vec3<f32>(g_time * 0.2)),
        fbm(q * 0.4 - vec3<f32>(g_time * 0.1)),
        fbm(q * 0.6)
    ) * chaos;
    q += noiseOffset;

    q = q - cell * round(q / cell);

    q = abs(q) - vec3<f32>(1.0 / density);
    let temp_q_xy = rot(0.5) * q.xy;
    q.x = temp_q_xy.x;
    q.y = temp_q_xy.y;

    q = abs(q) - vec3<f32>(0.5 / density);
    let temp_q_xz = rot(0.3) * q.xz;
    q.x = temp_q_xz.x;
    q.z = temp_q_xz.y;

    let radius = 0.15 / density;
    var d = sdCylinder(q, vec3<f32>(0.0, 0.0, radius));
    let threadCenterDist = length(q.xz);

    // Idea 1 — septate rings along the cylinder Y axis (Edge Softness = count/softness)
    let edgeSoft = clamp(u.zoom_params.w, 0.0, 1.0);
    let septFreq = mix(3.0, 10.0, edgeSoft);
    let ring = abs(fract(q.y * septFreq) - 0.5);
    let septum = 1.0 - smoothstep(0.0, mix(0.10, 0.025, edgeSoft), ring);
    d = d - septum * (0.028 / density);

    // Idea 5 — clamp connections: a small hook capsule bypasses each septum on the
    // thread's flank (dikaryotic hyphae), smoothly fused into the wall.
    let septY = (round(q.y * septFreq - 0.5) + 0.5) / septFreq;
    let hookHalf = 0.22 / septFreq;
    let hookX = radius * 1.05;
    let dHook = sdCapsule(q, vec3<f32>(hookX, septY - hookHalf, 0.0), vec3<f32>(hookX, septY + hookHalf, 0.0), radius * 0.32);
    d = smin(d, dHook, radius * 0.35);
    // Idea 6 — septal compartment index (between two septa), salted per repeat cell.
    g_compartment = floor(q.y * septFreq - 0.5) + dot(round(bp / cell), vec3<f32>(5.0, 3.0, 7.0));
    g_along = fract(q.y * septFreq - 0.5);
    // ── Idea (2026-12-28): guttation beads. Living hyphae exude droplets. They are laid out on
    // the wall itself, in (axis, angle) cells: 5 round the thread (so the atan2 cut falls on a cell
    // border and no bead crosses it) by one per septal compartment. g_dewP is the position inside
    // the bead in units of its radius, measured as arc length on the wall so beads are round.
    // In silence g_sweat is 0 and nothing is computed.
    g_dewP = vec3<f32>(9.0, 9.0, 0.0);
    if (g_sweat > 0.0) {
        let ang = (atan2(q.z, q.x) / 6.2831853 + 0.5) * 5.0;
        let ay = q.y * septFreq;
        let dCell = vec2<f32>(floor(ang), floor(ay));
        let dh = hash33(vec3<f32>(dCell.x - 5.0 * floor(dCell.x / 5.0), dCell.y, 17.0) + round(bp / cell) * 3.3);
        let ctr = vec2<f32>(0.4, 0.4) + dh.xy * 0.2;
        let arc = 6.2831853 * max(threadCenterDist, radius) / 5.0;
        let beadR = (0.03 + 0.02 * dh.z) / density * 1.5 * (0.45 + 0.55 * g_sweat);
        let off = (vec2<f32>(fract(ang), fract(ay)) - ctr) * vec2<f32>(arc, 1.0 / septFreq) / beadR;
        g_dewP = vec3<f32>(off, step(0.4, dh.z) * (1.0 - septum));
    }

    // Idea 2 — neighbor fusion: capsule to the nearest domain-repeat face
    let qAbs = abs(q);
    let useX = (qAbs.x >= qAbs.y) && (qAbs.x >= qAbs.z);
    let useY = (qAbs.y >= qAbs.z) && !useX;
    let toFace = select(
        select(vec3<f32>(0.0, 0.0, sign(q.z) * cell.z * 0.5),
               vec3<f32>(0.0, sign(q.y) * cell.y * 0.5, 0.0),
               useY),
        vec3<f32>(sign(q.x) * cell.x * 0.5, 0.0, 0.0),
        useX);
    let dBridge = sdCapsule(q, vec3<f32>(0.0), toFace, radius * 0.55);
    d = smin(d, dBridge, 0.22);
    // ── Idea: apical vesicles. A small cluster at the growing tip of the bridge.
    let tip = toFace * 0.8;
    let dVesA = length(q - tip) - radius * 0.42;
    let dVesB = length(q - tip - vec3<f32>(radius * 0.9, 0.0, 0.0)) - radius * 0.22;
    let dVesC = length(q - tip - vec3<f32>(0.0, 0.0, radius * 0.9)) - radius * 0.22;
    let dVes = min(dVesA, min(dVesB, dVesC));
    d = smin(d, dVes, radius * 0.25);
    g_vesicle = exp(-max(dVes, 0.0) * 22.0);
    // ── Idea (2026-11-30): subapical branch. A hypha branches just behind the
    // growing tip. A short lateral capsule leaves the bridge behind the vesicles.
    let branchBase = toFace * 0.62;
    let side = vec3<f32>(-toFace.y, toFace.x, 0.0);
    let branchDir = side / max(length(side), 1e-4);
    let dBranch = sdCapsule(q, branchBase, branchBase + branchDir * radius * 3.4, radius * 0.36);
    d = smin(d, dBranch, radius * 0.28);

    // Idea 3 — cytoplasmic streaming: organelle beads flow along the thread
    // axis (q.y) at Pulse Speed and pile up against each septum wall.
    let flowY = q.y * septFreq * 3.0 - g_time * u.zoom_params.z * 1.2;
    let beadCell = floor(flowY);
    let beadLocal = fract(flowY) - 0.5;
    let beadOn = step(0.45, fract(sin(beadCell * 91.7 + dot(round(bp / cell), vec3<f32>(3.1, 7.7, 11.3))) * 43758.5));
    let bead = exp(-beadLocal * beadLocal * 60.0) * beadOn;
    let pileUp = smoothstep(0.28, 0.06, ring) * (1.0 - septum);
    g_granule = bead * (1.0 - septum) + pileUp * 0.7;

    // Cursor repulsion sphere, tethered to the flying camera so it stays under
    // the pointer (HEAD pinned it at world z=5, which the camera left behind).
    let mouseDist = length(bp - g_mouse3D);
    let repulsionSphere = mouseDist - 2.5;
    // ── Idea (2026-11-30): Woronin body. A bead on the septum flank. It swells,
    // and the shading seals it dark, when the carve sphere is close.
    let nearWound = exp(-max(repulsionSphere, 0.0) * 1.6);
    let plugR = radius * (0.16 + 0.40 * nearWound);
    let dPlug = length(q - vec3<f32>(radius * 1.2, septY, 0.0)) - plugR;
    d = smin(d, dPlug, radius * 0.16);
    g_plug = exp(-max(dPlug, 0.0) * 18.0);
    g_plugSeal = g_plug * nearWound;
    d = smin(d, repulsionSphere + 2.0, 1.0);
    // Idea 4 — melanized wound: where the sphere cuts a thread (the carve term
    // wins the max), the cut face darkens.
    g_wound = exp(-abs(repulsionSphere) * 7.0) * step(d, -repulsionSphere + 0.002);
    d = max(d, -repulsionSphere);
    // Rescue: keep a clear bubble round the camera. With the warp fixed, the
    // pointer-steered camera could sit inside a thread: one flat colour.
    d = max(d, -(length(bp - g_ro) - 0.45));

    return vec3<f32>(d, septum, threadCenterDist);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(id.xy);

    if (fragCoord.x >= dims.x || fragCoord.y >= dims.y) {
        return;
    }

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    var uv = (fragCoord * 2.0 - dims) / dims.y;

    g_time = u.config.x;
    g_audio = bass;
    // zoom_config.yz is already 0–1 canvas UV
    g_mouse = vec2<f32>(u.zoom_config.y * 2.0 - 1.0, u.zoom_config.z * 2.0 - 1.0);
    g_sweat = smoothstep(0.0, 0.35, mids);

    var ro = vec3<f32>(0.0, 0.0, -g_time * 2.0);
    ro = vec3<f32>(ro.x + g_mouse.x * 2.0, ro.y - g_mouse.y * 2.0, ro.z);

    g_ro = ro;
    let rd = normalize(vec3<f32>(uv, 1.0));
    // Point 5 units ahead along the cursor's own view ray.
    // Rescue: uv.y is up in generative rows, g_mouse.y is down; the carve
    // sphere sat mirrored from the pointer.
    g_mouse3D = ro + vec3<f32>(g_mouse.x * (dims.x / dims.y), -g_mouse.y, 1.0) * 5.0;

    var t = 0.0;
    var d = 0.0;
    let maxT = 30.0;
    var accumDens = 0.0;
    var accumSheath = 0.0;

    for (var i = 0; i < 90; i++) {
        let p = ro + rd * t;
        let res = map(p);
        d = res.x;

        let sporeThick = u.zoom_params.w * 0.5;
        if (d > 0.1) {
            accumDens += sporeThick * 0.02 * (1.0 / (1.0 + d * d));
        }
        // ── Idea: hyphal sheath. A near miss lays down a tan rind; a hit still
        // accumulated the rind on the way in, which reads as the cord's wall.
        if (d > 0.008 && d < 0.22) {
            accumSheath += (0.22 - d) * 0.07;
        }

        if (d < 0.005 || t > maxT) { break; }
        t += d * 0.7;
    }

    var col = vec3<f32>(0.02, 0.01, 0.05);
    var alpha = 0.0;
    var septumLit = 0.0;
    let hit = t < maxT;

    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p);
        let res = map(p);
        let granule = g_granule;
        let vesicle = g_vesicle;
        let plug = g_plug;
        let plugSeal = g_plugSeal;
        let wound = g_wound;
        let compartment = g_compartment;
        let dewP = g_dewP;
        let along = g_along;
        let distToThread = res.z;
        let edgeSoftness = max(u.zoom_params.w * 0.5, 0.001);
        alpha = 1.0 - smoothstep(0.0, edgeSoftness, distToThread);
        alpha = clamp(alpha + plug * 0.15, 0.0, 1.0);
        septumLit = res.y;

        let subsurfaceP = p - n * 0.15;
        let subsurfaceDist = map(subsurfaceP).x;
        let sss = smoothstep(0.0, 0.2, -subsurfaceDist) * 0.8;
        let fleshyCol = vec3<f32>(0.8, 0.3, 0.4);

        let pulseSpeed = u.zoom_params.z;
        let pulseWave = sin(p.z * 5.0 - g_time * pulseSpeed * 3.0 + g_audio * 5.0 + treble * 10.0);
        let pulse = smoothstep(0.8, 1.0, pulseWave);
        let glowCol = vec3<f32>(0.1, 0.9, 0.8) * pulse * 3.0;
        // Idea 6 — compartment-quantized pulse: the signal fills one whole septal
        // compartment at a time and steps to the next, walled in by the septa.
        let stepK = compartment - floor(g_time * (0.6 + pulseSpeed * 2.4) + treble * 2.0);
        let stepM = stepK - 6.0 * floor(stepK / 6.0);
        let compLit = select(0.0, 1.0, stepM < 0.5) * (1.0 - res.y);

        let dif = max(dot(n, vec3<f32>(0.5, 0.8, 0.5)), 0.0);
        let fre = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

        col = fleshyCol * dif * 0.5;
        col += fleshyCol * sss;
        col += glowCol;
        col += vec3<f32>(0.2, 1.0, 0.75) * compLit * (0.35 + sss * 0.9) * (1.0 + bass * 0.5);
        col += fre * vec3<f32>(0.5, 0.7, 1.0) * 0.5;
        // Septum emission — pearly rings, not a pulse clone
        col += vec3<f32>(0.95, 0.85, 0.55) * septumLit * (0.55 + mids * 0.35);
        // Streaming granules glow through the translucent flesh (SSS-weighted).
        col += vec3<f32>(1.0, 0.72, 0.42) * granule * (0.35 + sss * 1.2) * (1.0 + bass * 0.4);
        col += vec3<f32>(0.95, 0.84, 0.42) * vesicle * (0.45 + sss);
        col = mix(col, vec3<f32>(0.62, 0.46, 0.22), plug * 0.5);
        col = mix(col, vec3<f32>(0.10, 0.035, 0.015), plugSeal * 0.85);
        // Melanin: cut faces brown to dark amber with a thin hot rim.
        col = mix(col, vec3<f32>(0.22, 0.10, 0.03) * (0.6 + dif), wound * 0.8);
        col += vec3<f32>(1.0, 0.45, 0.1) * wound * (1.0 - wound) * 1.6;

        // ── Idea (2026-12-28): pore charge. The compartment pulse steps at a fixed rate; between
        // steps the signal now piles up against the septum it will cross. `charge` is how far the
        // wait has run (0 just after a step, 1 just before the next). The lit compartment brightens
        // toward the wall ahead, the pore in that wall glows, and for the first tenth of the next
        // wait a spark sits just past the wall, in the compartment that has now lit.
        let poreGate = smoothstep(0.0, 0.3, bass);
        if (poreGate > 0.0) {
            let charge = fract(g_time * (0.6 + pulseSpeed * 2.4) + treble * 2.0);
            let inLit = select(0.0, 1.0, stepM < 0.5);
            let pile = inLit * (0.3 + 0.7 * charge) * exp(-(1.0 - along) * 4.0) * (1.0 - res.y);
            let pore = inLit * charge * res.y * step(0.5, along) * exp(-distToThread * distToThread * 900.0);
            let spark = inLit * (1.0 - smoothstep(0.0, 0.12, charge)) * exp(-along * 9.0);
            let poreCol = vec3<f32>(0.55, 1.0, 0.8) * pile * (1.0 + sss * 1.5) + vec3<f32>(0.9, 1.0, 0.85) * (pore * 3.0 + spark * 2.0);
            col += min(poreCol * poreGate, vec3<f32>(2.5));
        }
        // Guttation bead shading. Water on a wall: the flesh shows through a little darker in
        // the middle, light gathers in a crescent on the side away from the key light, there is one
        // hard glint on the near side, and a thin contact shadow under the lit edge. Only on
        // threads near the lens (and not on the one the lens is touching).
        if (dewP.z > 0.0) {
            let dr = length(dewP.xy);
            let nearLens = (1.0 - smoothstep(4.0, 11.0, t)) * smoothstep(0.7, 1.6, t);
            let bead = (1.0 - smoothstep(0.86, 1.0, dr)) * dewP.z * nearLens * g_sweat;
            let lightSide = dot(dewP.xy, vec2<f32>(-0.6, 0.8)) / max(dr, 1e-3);
            let glintD = dewP.xy - vec2<f32>(-0.27, 0.36);
            let glint = exp(-dot(glintD, glintD) * 38.0);
            let gather = smoothstep(0.35, 0.95, dr) * smoothstep(0.0, 0.9, -lightSide);
            let wet = col * (0.72 + 0.18 * dr) + (fleshyCol * 0.9 + vec3<f32>(0.25, 0.3, 0.3)) * gather * 0.75
                    + vec3<f32>(1.0, 0.98, 0.94) * glint * 2.4;
            let shadow = smoothstep(1.25, 1.0, dr) * smoothstep(0.86, 1.0, dr) * smoothstep(-0.2, 0.8, lightSide)
                       * dewP.z * nearLens * g_sweat;
            col = mix(col * (1.0 - shadow * 0.4), min(wet, vec3<f32>(3.0)), bead);
        }

        let fog = 1.0 - exp(-t * 0.15);
        col = mix(col, vec3<f32>(0.02, 0.01, 0.05), fog);
    }

    let sporeCol = vec3<f32>(0.4, 0.8, 0.5);
    col += sporeCol * min(accumDens, 1.0);
    col += vec3<f32>(0.42, 0.30, 0.14) * min(accumSheath, 1.2) * 0.55;

    alpha = clamp(alpha + min(accumDens, 1.0) * 0.25 + septumLit * 0.2 + min(accumSheath, 1.0) * 0.15, 0.04, 1.0);

    let display = acesToneMap(col);
    let screenUV = fragCoord / dims;
    let readDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, screenUV, 0.0).r;
    let depth = select(readDepth, clamp(1.0 - t / maxT, 0.0, 1.0), hit);
    let coord = vec2<i32>(id.xy);
    let outColor = vec4<f32>(display, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    // G-buffer for the lens pass: HDR colour (pre-ACES) and normalised depth
    // (1 = miss). writeTexture above stays the single-pass fallback.
    textureStore(dataTextureA, coord, vec4<f32>(max(col, vec3<f32>(0.0)), select(1.0, clamp(t / maxT, 0.0, 1.0), hit)));
}
