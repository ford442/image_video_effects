// ═══════════════════════════════════════════════════════════════════
//  Bioluminescent Mycelial Nexus
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-15, 2026-12-06, 2026-12-07, 2026-12-13
//  Ideas: hermite noise on the existing warp; junction bulbs; hypha-axis pulse; three-tap crevice AO (§12.2E); rhizomorph cords (one line in five is a thick melanised cord with a wet rind); foxfire (steady 525 nm self-emission on the fine hyphae, slow per-hypha breathing, scaled by Glow Intensity). REPAIR: held pointer now pulls at the point on the pointer's camera ray (it was a fixed world point at z = 0, dead after a few seconds); z colour ramp is periodic (the sawtooth cut a hard blue/green seam at every plane z = 5k); Subsurface Scattering was a dead slider (max change 5/255), now wrap diffuse; luciferin afterglow (C read: a hypha the treble pulse just lit keeps a fading teal glow, reprojected through the real-dt camera move, real-time 0.25 s); drifting spore dust (pale motes in the void, parallax with the camera sway); bidirectional cargo streams (amber carbon and cyan phosphorus beads running opposite ways along every hypha, faster on cords); peristaltic pressure wave with hub valves (a coherent wave swells the glow and flares the junction nodes); nutrient bait (a click drops bait on the pointer's camera ray: a front flushes the hyphae gold and cargo reverses to flow toward it)
//  A packing: A = state, not colour: (held pulse emission E, hit distance t (999 on a miss), frame clock = time mod 8 s,
//             tag -70.5); C reads it back (same texel for the clock, reprojected texel for E). writeTexture = ACES display
//             RGBA (alpha = hit coverage) and depth are unchanged.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// --- IMPLEMENTATION SKELETON ---

// Per-frame scratch written by main() and map(). map() records the three tube-family distances and
// the per-line hashes of its LAST call; main() snapshots them right after the march, before the
// normal and AO taps overwrite them. gMouse* is the held pointer's pull centre (set in main).
var<private> gMouseW: vec3<f32>;
var<private> gMouseOn: f32;
var<private> gLineD: vec3<f32>;
var<private> gLineH: vec3<f32>;
var<private> gNodeD: f32;
var<private> gPosW: vec3<f32>;   // warped lattice position of map()'s last call: tubes are straight lines here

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

fn hashLattice(i: vec3<f32>) -> f32 {
    let n = i.x + i.y * 157.0 + 113.0 * i.z;
    return fract(sin(n) * 43758.5453123);
}

fn noise3D(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    // ── Idea 1: hermite weights this function already built ───────
    let u = f * f * (3.0 - 2.0 * f);
    let n000 = hashLattice(i);
    let n100 = hashLattice(i + vec3<f32>(1.0, 0.0, 0.0));
    let n010 = hashLattice(i + vec3<f32>(0.0, 1.0, 0.0));
    let n110 = hashLattice(i + vec3<f32>(1.0, 1.0, 0.0));
    let n001 = hashLattice(i + vec3<f32>(0.0, 0.0, 1.0));
    let n101 = hashLattice(i + vec3<f32>(1.0, 0.0, 1.0));
    let n011 = hashLattice(i + vec3<f32>(0.0, 1.0, 1.0));
    let n111 = hashLattice(i + vec3<f32>(1.0, 1.0, 1.0));
    let x00 = mix(n000, n100, u.x);
    let x10 = mix(n010, n110, u.x);
    let x01 = mix(n001, n101, u.x);
    let x11 = mix(n011, n111, u.x);
    return mix(mix(x00, x10, u.y), mix(x01, x11, u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var w = 0.5;
    var pp = p;
    for(var i=0; i<4; i++) {
        f += w * noise3D(pp);
        w *= 0.5;
        pp *= 2.0;
    }
    return f;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn map(p: vec3<f32>) -> f32 {
    var pos = p;

    // REPAIR: the pull centre rides the pointer's camera ray (gMouseW, set in main) instead of a fixed
    // world point at z = 0 that the camera leaves behind after a few seconds.
    if (gMouseOn > 0.5) {
        let dist = length(pos - gMouseW);
        let pull = 1.0 / (1.0 + dist * dist);
        pos = mix(pos, gMouseW, pull * 0.2);
    }

    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let thickness = 0.05 + bass * 0.05;

    pos += fbm(pos * u.zoom_params.x + u.config.x * u.zoom_params.z) * 0.5;
    let cell = fract(pos) - 0.5;

    // ── Idea 5: rhizomorph cords ───────────────────────────────────
    // Armillaria colonies are hierarchical: a few thick melanised cords carry the colony and fine
    // hyphae branch from them. A tube line has a constant cell id in warped space, so a hash of that
    // id gives every line (not every cell) its own radius: one line in five is a 2.3x cord.
    let cellId = floor(pos);
    let lineH = vec3<f32>(
        hash33(vec3<f32>(cellId.x, cellId.y, 1.0)).x,   // tube along z
        hash33(vec3<f32>(cellId.y, cellId.z, 2.0)).x,   // tube along x
        hash33(vec3<f32>(cellId.x, cellId.z, 3.0)).x);  // tube along y
    let rad = thickness * (vec3<f32>(1.0) + 1.3 * step(vec3<f32>(0.80), lineH));

    let d1 = length(cell.xy) - rad.x;
    let d2 = length(cell.yz) - rad.y;
    let d3 = length(cell.xz) - rad.z;
    gLineD = vec3<f32>(d1, d2, d3);
    gLineH = lineH;

    // ── Idea 2: junction bulbs ─────────────────────────────────────
    // The three tubes already cross at the cell centre. A sphere there
    // is the node, smin'd with the same lattice.
    let node = length(cell) - thickness * 2.15;
    gNodeD = node;
    gPosW = pos;
    let d = smin(smin(smin(d1, d2, 0.1), d3, 0.1), node, 0.14);
    return d;
}

fn getNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    );
    return n / max(length(n), 1e-4);
}

fn aoThree(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 3; i = i + 1) {
        let h = 0.02 + 0.08 * f32(i) / 3.0;
        occ = occ + (h - map(p + n * h)) * sca;
        sca = sca * 0.55;
    }
    return clamp(1.0 - 2.2 * occ, 0.0, 1.0);
}

// Idea 11: the pointer ray's point 3 units out, at the camera pose of the click clock (the camera is analytic in time, so
// the bait stays fixed in the world while the camera flies on). Same mapping as the held pointer in main().
fn baitWorld(rx: f32, ry: f32, clk: f32, aspect: f32) -> vec3<f32> {
    let tt = clk * 0.5;
    let roC = vec3<f32>(sin(tt) * 2.0, cos(tt * 0.5) * 2.0, tt * 2.0);
    let cwC = normalize(vec3<f32>(sin(tt * 0.7), cos(tt * 0.3), 1.0));
    let cuC = normalize(cross(cwC, vec3<f32>(0.0, 1.0, 0.0)));
    let cvC = normalize(cross(cuC, cwC));
    let m = vec2<f32>((rx - 0.5) * aspect, 0.5 - ry);
    return roC + normalize(m.x * cuC + m.y * cvC + cwC) * 3.0;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(id.x) >= resolution.x || f32(id.y) >= resolution.y) {
        return;
    }
    let uv = (vec2<f32>(id.xy) - 0.5 * resolution) / resolution.y;

    let time = u.config.x * 0.5;
    let ro = vec3<f32>(sin(time) * 2.0, cos(time*0.5) * 2.0, time * 2.0);
    let ta = ro + vec3<f32>(sin(time*0.7), cos(time*0.3), 1.0);
    let cw = normalize(ta - ro);
    let cu = normalize(cross(cw, vec3<f32>(0.0, 1.0, 0.0)));
    let cv = normalize(cross(cu, cw));
    let rd = normalize(uv.x * cu + uv.y * cv + 1.0 * cw);

    // REPAIR: held pointer -> a point 3 units down the ray through the pointer. Generative input mode
    // presents row 0 at the bottom, so screen-up is 0.5 - mouse.y (same sense as HEAD's (mouse.y-0.5)*-5).
    let mUV = vec2<f32>((u.zoom_config.y - 0.5) * (resolution.x / resolution.y), 0.5 - u.zoom_config.z);
    gMouseW = ro + normalize(mUV.x * cu + mUV.y * cv + cw) * 3.0;
    gMouseOn = select(0.0, 1.0, u.zoom_config.w > 0.5);

    var t = 0.0;
    var d = 0.0;
    var p = ro;
    for(var i=0; i<80; i++) {
        p = ro + rd * t;
        d = map(p);
        if (d < 0.001 || t > 20.0) { break; }
        t += d;
    }

    // hypha identity at the hit (the last map() call was at the hit point)
    let lineD = gLineD;
    let lineH = gLineH;
    let nodeD = gNodeD;
    let posW = gPosW;

    var col = vec3<f32>(0.02, 0.01, 0.05);
    var emitNow = 0.0;   // Idea 7: this pixel's hypha-axis pulse emission (0 on a miss)

    if (d < 0.001) {
        let n = getNormal(p);
        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);

        // REPAIR: Subsurface Scattering was dead (HEAD: smoothstep(0, w, map(p + L*0.1)) * w is ~0.03 at map ~ 0.1; the
        // slider moved the frame by at most 5/255). Wrap diffuse is the cheap subsurface term: light bleeds past the
        // terminator by w, w = 0 is hard Lambert. sss is the bleed, added to diff below as before.
        let sss = max((dot(n, lightDir) + u.zoom_params.w) / (1.0 + u.zoom_params.w), 0.0) - diff;

        let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
        // ── Idea 3: hypha-axis pulse ───────────────────────────────
        // The tube axis is the normal's quiet component. The flash
        // travels along that tube instead of only along z.
        let nAbs = abs(n);
        let useX = nAbs.x <= nAbs.y && nAbs.x <= nAbs.z;
        let useY = nAbs.y < nAbs.x && nAbs.y <= nAbs.z;
        let axisCoord = select(select(p.z, p.y, useY), p.x, useX);
        let emit = pow(max(sin(axisCoord * 10.0 - u.config.x * 5.0), 0.0), 4.0) * treble * u.zoom_params.y;
        emitNow = emit;

        // soft hypha weights: which tube family (and so which cord / fine hypha) owns this surface point
        let wl = exp2(-max(lineD, vec3<f32>(0.0)) * 60.0);
        let wsum = max(wl.x + wl.y + wl.z, 1e-4);
        let cordMix = dot(wl, step(vec3<f32>(0.80), lineH)) / wsum;
        let breath = dot(wl, sin(6.28318 * lineH + u.config.x * 0.5)) / wsum;

        // REPAIR: periodic ramp (0 at z = 5k, 1 at 5k + 2.5, mean 0.5 like the sawtooth it replaces)
        let zRamp = 0.5 - 0.5 * cos(6.28318 * p.z * 0.2);
        var baseCol = mix(vec3<f32>(0.1, 0.4, 0.8), vec3<f32>(0.1, 0.8, 0.4), zRamp);
        // ── Idea 5 (shading): the cord surface is a dark melanised rind with a wet sheen
        baseCol = mix(baseCol, vec3<f32>(0.060, 0.034, 0.026), cordMix * 0.92);
        // ── Idea 4: three-tap crevice AO (§12.2E) ──────────────────
        // Darkens the lit body in the smin joint. The emit stays bright.
        let occ = aoThree(p, n);
        col = baseCol * (diff + sss) * occ + emit * vec3<f32>(0.2, 1.0, 0.8) * 2.0;
        let halfV = normalize(lightDir - rd);
        col += vec3<f32>(0.80, 0.95, 0.85) * pow(max(dot(n, halfV), 0.0), 36.0) * cordMix * 0.55 * occ;

        // ── Idea 6: foxfire ────────────────────────────────────────
        // Steady luciferin-luciferase glow at ~525 nm, on the fine hyphae (cords are dark), each hypha
        // breathing slowly on its own phase, dimmer deep in crevices. Independent of audio, so the Glow
        // slider is live in silence and the shadow side is no longer black. The treble flash stays on top.
        col += vec3<f32>(0.10, 1.0, 0.32) * (0.085 * u.zoom_params.y)
             * (1.0 - 0.9 * cordMix) * (0.72 + 0.28 * breath) * mix(0.45, 1.0, occ) * (1.0 - 0.55 * diff);

        // ── Idea 11: nutrient bait ────────────────────────────────────
        // Each click is bait on the pointer's ray. A front at 2.2 units/s flushes a hypha gold as it passes; within the
        // zone behind it (about 3 s) the cargo (Idea 9) reverses to flow toward the bait (source and sink). Real clock, like ripple.z.
        // The tube family comes from the soft line weights (stable across a tube) and the axis coordinate from the warped
        // position, where tubes are straight: 0 = along z (cell.xy), 1 = along x (cell.yz), 2 = along y (cell.xz).
        let fam = select(select(2.0, 1.0, wl.y >= wl.z), 0.0, wl.x >= wl.y && wl.x >= wl.z);
        let axisW = select(select(posW.y, posW.x, fam < 1.5), posW.z, fam < 0.5);
        let clk = u.config.x;
        var flush = 0.0;   // the gold shell as the front passes
        var zone = 0.0;    // the longer-lived zone where the cargo flows to the bait
        var toBait = 0.0;
        let rippleCount = min(u32(u.config.y), 50u);
        for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
            let rp = u.ripples[ri];
            let rAge = clk - rp.z;
            if (rAge <= 0.0 || rAge > 5.0) { continue; }
            let bw = baitWorld(rp.x, rp.y, rp.z, resolution.x / resolution.y);
            let dB = length(p - bw);
            let a = rAge - dB / 2.2;
            if (a > 0.0) {
                let reach = smoothstep(7.0, 2.0, dB);
                flush = max(flush, smoothstep(0.0, 0.08, a) * exp(-a * 4.0) * reach);
                let z = smoothstep(0.0, 0.1, a) * exp(-a * 0.6) * reach;
                if (z > zone) {
                    zone = z;
                    let off = bw - p;
                    toBait = select(select(off.y, off.x, fam < 1.5), off.z, fam < 0.5);
                }
            }
        }

        // ── Idea 9: bidirectional cargo streams ───────────────────────
        // A mycorrhizal network moves carbon one way and phosphorus the other along the same hypha. Amber carbon and cyan
        // phosphorus beads run opposite ways at constant rates; the direction is per hypha, and the thick cords carry the
        // bulk flow, faster. Independent of audio. Bait (Idea 11) overrides the direction with the way to the bait.
        let hLine = dot(wl, lineH) / wsum;
        let dirH = select(-1.0, 1.0, fract(hLine * 7.31) > 0.5);
        let dirS = select(dirH, select(-1.0, 1.0, toBait >= 0.0), zone > 0.25);
        let flowSpd = mix(0.9, 2.2, cordMix) * 0.5 * u.config.x;
        let fA = fract(axisW * 1.6 - dirS * flowSpd + hLine * 5.0);
        let fB = fract(axisW * 2.4 + dirS * flowSpd * 0.8 + hLine * 3.0);
        let xA = (fA - 0.5) * 9.0;
        let xB = (fB - 0.5) * 9.0;
        // a world-anchored bead is bigger than the whole view when the camera scrapes a tube, so beads fade in with distance
        let beadLod = smoothstep(0.25, 1.0, t);
        let carbon = exp(-xA * xA) * beadLod;
        let phos = exp(-xB * xB) * beadLod;

        // ── Idea 10: peristaltic pressure wave with hub valves ────────
        // A coherent wave (constant rate, fixed world direction) rolls through the lattice, swelling the glow and the cargo;
        // the junction nodes, unlit before, flare as valves when it reaches them.
        let wave = 0.5 + 0.5 * cos(dot(p, vec3<f32>(0.48, 0.24, 0.84)) * 0.8 - u.config.x * 1.2);
        let pressure = wave * wave * wave * wave;
        let hub = exp(-max(nodeD, 0.0) * 14.0);
        let tube = (1.0 - 0.6 * cordMix) * mix(0.5, 1.0, occ);
        col += (vec3<f32>(1.0, 0.62, 0.15) * carbon + vec3<f32>(0.2, 0.8, 1.0) * phos)
             * (0.22 + 0.55 * pressure + 0.8 * flush + 0.5 * zone) * u.zoom_params.y * tube;
        col += vec3<f32>(0.10, 1.0, 0.32) * (0.3 * pressure) * u.zoom_params.y * (1.0 - 0.9 * cordMix) * mix(0.45, 1.0, occ);
        col += vec3<f32>(0.5, 1.0, 0.7) * hub * (0.12 + 0.88 * pressure) * 0.55 * u.zoom_params.y * mix(0.5, 1.0, occ);
        col += vec3<f32>(1.0, 0.78, 0.30) * flush * 0.4 * u.zoom_params.y * (1.0 - 0.5 * cordMix) * mix(0.5, 1.0, occ);
    }

    let fog = 1.0 - exp(-0.05 * t);
    col = mix(col, vec3<f32>(0.02, 0.01, 0.05), fog);
    let hit = d < 0.001;

    // ── Idea 8: drifting spore dust ───────────────────────────────────
    // A fruiting colony sheds spores: faint pale motes hang in the dark void. Two hashed screen layers whose
    // offset follows the camera's own sway (nearer layer moves more), drifting slowly down; each layer hangs at a
    // depth, so a mote shows over the void and over hyphae behind it, never over a nearer hypha.
    var spores = 0.0;
    for (var L = 0; L < 2; L = L + 1) {
        let k = 9.0 + 7.0 * f32(L);
        let sp = uv * k + ro.xy * (0.9 - 0.4 * f32(L)) + vec2<f32>(0.0, u.config.x * 0.04 * (1.0 + f32(L)));
        let cellS = floor(sp);
        let hS = hash33(vec3<f32>(cellS, 5.0 + f32(L)));
        if (hS.z > 0.55) {
            let dS = length(fract(sp) - vec2<f32>(0.5) - (hS.xy - vec2<f32>(0.5)) * 0.6);
            // the layer hangs at depth 0.45 / 0.85 units: a mote shows only in front of whatever the ray hit
            let inFront = select(1.0, smoothstep(0.25 + 0.4 * f32(L), 0.45 + 0.4 * f32(L), t), hit);
            spores = spores + (1.0 - smoothstep(0.03, 0.1, dS)) * (0.6 + 0.4 * sin(u.config.x * 1.3 + 6.28318 * hS.x)) * inFront;
        }
    }
    col = col + vec3<f32>(0.55, 0.85, 0.65) * spores * 0.35;
    let alpha = clamp(select(0.04, 0.62, hit) * (1.0 - fog * 0.45), 0.02, 1.0);
    let mapped = aces(max(col, vec3<f32>(0.0)));
    let outColor = vec4<f32>(mapped, alpha);

    // ── Idea 7: luciferin afterglow (THE READ) ────────────────────────
    // The treble pulse (Idea 3) is a chemical flash: luciferin keeps glowing for a moment after the excitation front
    // has passed. The held emission E lives in A (state, not colour). The camera flies forward, so last frame's value
    // for this hypha point is fetched by REPROJECTING the hit into the previous camera (time - dt, dt from the frame
    // clock that every texel of A carries), with a same-surface gate on the stored hit distance. E = max(E_now,
    // E_prev * exp(-dt / 0.25 s)) in real time; only the deficit E - E_now glows (teal, after the tone map, on
    // writeTexture only). Zero C, another effect's C (tag outside (-71,-70]), a stale clock, a miss or a disoccluded
    // point hold nothing: frame 1 is HEAD. Gain < 1, clamped: bounded.
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    let cSelf = textureLoad(dataTextureC, vec2<i32>(id.xy), 0);
    let dtG = fract((u.config.x - cSelf.z) / 8.0) * 8.0;
    var eHeld = emitNow;
    if (hit && cSelf.w <= -70.0 && cSelf.w > -71.0 && dtG <= 0.5) {
        let tp = (u.config.x - dtG) * 0.5;
        let roP = vec3<f32>(sin(tp) * 2.0, cos(tp * 0.5) * 2.0, tp * 2.0);
        let cwP = normalize(vec3<f32>(sin(tp * 0.7), cos(tp * 0.3), 1.0));
        let cuP = normalize(cross(cwP, vec3<f32>(0.0, 1.0, 0.0)));
        let cvP = normalize(cross(cuP, cwP));
        let q = p - roP;
        let zq = dot(q, cwP);
        if (zq > 0.05) {
            let pixP = vec2<f32>(dot(q, cuP), dot(q, cvP)) / zq * resolution.y + 0.5 * resolution;
            let ip = vec2<i32>(floor(pixP + vec2<f32>(0.5)));
            if (all(ip >= vec2<i32>(0)) && all(vec2<f32>(ip) < resolution)) {
                let cP = textureLoad(dataTextureC, ip, 0);
                let distP = length(q);
                if (cP.w <= -70.0 && cP.w > -71.0 && abs(cP.y - distP) < 0.1 * distP) {
                    eHeld = max(emitNow, clamp(cP.x, 0.0, 4.0) * exp(-dtG / 0.25));
                }
            }
        }
    }
    let glowTrail = clamp(eHeld - emitNow, 0.0, 2.0) * (1.0 - fog);
    let shown = min(mapped + vec3<f32>(0.15, 0.9, 0.7) * glowTrail * 0.6, vec3<f32>(1.0));
    textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(shown, alpha));
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(eHeld, select(999.0, t, hit), clockNow, -70.5));
    let depthOut = select(1.0, clamp(t / 20.0, 0.0, 1.0), hit);
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(depthOut, 0.0, 0.0, 0.0));
}
