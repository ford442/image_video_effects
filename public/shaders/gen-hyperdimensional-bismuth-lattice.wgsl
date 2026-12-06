// ═══════════════════════════════════════════════════════════════════
//  Hyperdimensional Bismuth Lattice
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-11-19, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: fold-generation hopper terraces; alternating-parity twin-boundary seams; basal cleavage sheen from fold faces; treble micro-serration on later folds; ledge-cast step shadows down the hopper stairs; fresh-cleave silver fronts that strip and regrow the oxide film; recess-thickened oxide that shifts sheltered hopper steps to a higher interference order; molten bismuth bath the crystal is pulled from; square screw-dislocation growth spirals stepping the oxide film across each face; incandescent melt-light on the downward faces, flickering with the bath's convection; decant drops that gather under the rim on a thinning neck, part, fall as liquid-metal beads and ring the bath; oxide dross rafts torn open over the hot foot and carried outward, glowing melt in the seams; heat shimmer over the melt (last frame seen through the rising hot-air column); seed pull-rod the crystal hangs from
//  A packing: ACES display RGBA
//  Fix (2026-11-28): the scene was upside down in Generative mode (the molten bath
//       hung above the crystal); camera up and pointer y now match the present.
//  Rescue (2026-11-30): Iridescence 0 and 1 rendered identically (phase period 1);
//       remapped, unchanged at the 0.5 default.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Complexity, .y = Iridescence, .z = Twist, .w = Speed

const PI: f32 = 3.14159265359;
const MAX_STEPS: i32 = 100;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 50.0;

// Rotation matrix
fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Box SDF
fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

struct MapResult {
    d: f32,
    terrace: f32,
    twin: f32,
    cleavage: f32,
    serration: f32,
};

// Fractal folding space
fn map(p: vec3<f32>) -> MapResult {
    var pos = p;
    // Mouse twist
    let twist = clamp(u.zoom_params.z, 0.0, 1.0);

    // Canonical three-band audio; no reserved extraBuffer pseudo-audio.
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let audioMod = 1.0 + bass * 0.32 + mids * 0.12;

    if (twist > 0.0) {
        let mouse = u.zoom_config.yz;
        let aspect = u.config.z / max(u.config.w, 1.0);
        // Pointer y is 0 at the screen top; world y is up.
        let mouseWorld = (mouse - 0.5) * vec2<f32>(aspect, -1.0) * 2.0;
        let r = length(pos.xy - mouseWorld);
        let a = twist * audioMod * exp(-r * 0.5);
        let rt = rot(a);
        let xy = vec2<f32>(pos.x * rt[0][0] + pos.y * rt[1][0], pos.x * rt[0][1] + pos.y * rt[1][1]);
        pos.x = xy.x;
        pos.y = xy.y;
    }

    // Audio reactivity for scale
    let pulse = 1.0 + (bass * 0.1);

    // Fractal iterations
    let complexity = clamp(u.zoom_params.x, 0.0, 1.0);
    let iterCount = 4 + i32(round(complexity * 4.0));
    var scale = 1.0;
    var terraceDistance = MAX_DIST;
    var twinSignal = 0.0;
    var cleavageSignal = 0.0;
    var serrationSignal = 0.0;

    // Bismuth-like folding
    for (var i = 0; i < 8; i++) {
        if (i >= iterCount) { break; }

        // Idea 2 — the absolute fold planes are crystallographic twin
        // boundaries. Alternating generations reverse the stronger domain.
        let foldPlane = min(abs(pos.x), min(abs(pos.y), abs(pos.z))) / scale;
        let parity = select(0.68, 1.0, (i % 2) == 0);
        let domain = select(0.72, 1.0, pos.x * pos.y * pos.z >= 0.0);
        twinSignal = max(
            twinSignal,
            (1.0 - smoothstep(0.004, 0.035, foldPlane)) * parity * domain
        );

        pos = abs(pos) - vec3<f32>(0.5 * pulse);

        let ry = rot(PI / 4.0);
        let xz = vec2<f32>(pos.x * ry[0][0] + pos.z * ry[1][0], pos.x * ry[0][1] + pos.z * ry[1][1]);
        pos.x = xz.x;
        pos.z = xz.y;

        let rz = rot(PI / 4.0);
        let xy2 = vec2<f32>(pos.x * rz[0][0] + pos.y * rz[1][0], pos.x * rz[0][1] + pos.y * rz[1][1]);
        pos.x = xy2.x;
        pos.y = xy2.y;

        // Idea 1 — a thin box shell at every fold generation becomes a
        // hopper terrace. Early/older generations retain broader ledges.
        let generation = f32(i) / 7.0;
        let ledgeWidth = mix(0.105, 0.026, generation);
        let outer = sdBox(pos, vec3<f32>(0.5 + ledgeWidth));
        let inner = sdBox(pos, vec3<f32>(max(0.08, 0.5 - ledgeWidth * 0.62)));
        let faceAbs = abs(pos);
        let faceMax = max(faceAbs.x, max(faceAbs.y, faceAbs.z));
        let faceMin = min(faceAbs.x, min(faceAbs.y, faceAbs.z));
        let faceMid = faceAbs.x + faceAbs.y + faceAbs.z - faceMax - faceMin;

        // Idea 4 — later fold generations grow tiny saw teeth along their
        // edges. Early generations skip the work; a triangle wave avoids
        // another transcendental in this hot map.
        var lateFold = 0.0;
        var edgeBand = 0.0;
        var tooth = 0.0;
        var serratedShell = max(outer, -inner);
        if (i >= 4) {
            lateFold = smoothstep(0.42, 1.0, generation);
            edgeBand = smoothstep(0.27, 0.48, faceMid);
            tooth = 1.0 - abs(fract(dot(pos, vec3<f32>(1.0, 1.0, -1.0)) * 23.0
                                    + f32(i) * 0.37) * 2.0 - 1.0);
            let toothDepth = mix(0.010, 0.032, clamp(treble, 0.0, 1.0));
            serratedShell -= toothDepth * lateFold * edgeBand * tooth;
        }
        let ledge = serratedShell / scale;
        terraceDistance = min(terraceDistance, ledge);

        // Idea 3 geometry — broad fold-face interiors identify basal cleavage
        // planes; the view/light-dependent sheen itself is applied in shading.
        let faceInterior = smoothstep(0.045, 0.22, faceMax - faceMid);
        let onLedge = 1.0 - smoothstep(0.002, 0.024, abs(ledge));
        cleavageSignal = max(cleavageSignal, faceInterior * onLedge);
        serrationSignal = max(
            serrationSignal,
            lateFold * edgeBand * tooth * onLedge * (0.35 + 0.65 * clamp(treble, 0.0, 1.0))
        );

        pos = pos * 2.0;
        scale = scale * 2.0;
    }

    let coreDistance = sdBox(pos, vec3<f32>(0.5)) / scale;
    let distance = min(coreDistance, terraceDistance);
    let terraceSignal = 1.0 - smoothstep(0.002, 0.022, abs(terraceDistance));
    return MapResult(distance, terraceSignal, twinSignal, cleavageSignal, serrationSignal);
}

// Idea 5 — short soft-shadow march toward the key light, so each upper
// hopper ledge throws a crisp step shadow onto the terrace below it.
fn ledgeShadow(ro: vec3<f32>, rd: vec3<f32>) -> f32 {
    var res = 1.0;
    var t = 0.02;
    for (var i = 0; i < 10; i++) {
        let h = map(ro + rd * t).d;
        res = min(res, 10.0 * h / t);
        t += clamp(h, 0.015, 0.16);
        if (res < 0.02 || t > 1.6) { break; }
    }
    return clamp(res, 0.0, 1.0);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy).d - map(p - e.xyy).d,
        map(p + e.yxy).d - map(p - e.yxy).d,
        map(p + e.yyx).d - map(p - e.yyx).d
    );
    return normalize(n);
}

// Branchless cosine palette for thin-film interference
fn palette(t: f32, iridescence: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    // Rescue 2026-11-30: the phase period is 1, so Iridescence 0 and 1 matched. The
    // remap is the identity at the 0.5 default and keeps the two ends apart.
    let d = vec3<f32>(0.263, 0.416, 0.557) + vec3<f32>(0.5 + (iridescence - 0.5) * 0.8);
    return a + b * cos(2.0 * PI * (c * t + d));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp(
        (x * (a * x + b)) / (x * (c * x + d) + e),
        vec3<f32>(0.0),
        vec3<f32>(1.0)
    );
}

// ── Idea 11: decant drops — the crystal has been pulled out of its melt, so liquid left
// on the underside gathers into beads, lets go and rings the bath. Three fixed drip sites,
// one third of a cycle apart. Phase 0–0.45 gathers, 0.45–0.65 falls, then the ring runs.
const IDEA_11: f32 = 1.0;
const DRIP_PERIOD: f32 = 2.6;
const DRIP_LAND: f32 = 0.65;
fn dripSite(k: i32) -> vec2<f32> {
    // Under the low points of the crystal's rim, so each shows from part of the orbit.
    if (k == 0) { return vec2<f32>(1.23, 0.09); }
    if (k == 1) { return vec2<f32>(-0.54, -1.24); }
    return vec2<f32>(-0.96, 0.85);
}

fn dripPhase(k: i32, t: f32) -> f32 {
    return fract(t / DRIP_PERIOD + f32(k) * 0.3333 + 0.07 * f32(k * k));
}

// Height of the lowest crystal surface above a drip site (upward march from the bath);
// a value above 0 means there is nothing overhead to hang from.
fn undersideY(site: vec2<f32>, meltY: f32) -> f32 {
    var y = meltY;
    for (var i = 0; i < 20; i++) {
        let d = map(vec3<f32>(site.x, y, site.y)).d;
        if (d < 0.004) { return y; }
        y += min(d, 0.2);
        if (y > -0.5) { break; }
    }
    return 1.0;
}

// Molten bead plus the neck that joins it to the rim, as one smooth body. `bead` is
// (centre y, radius, vertical stretch); `neck` is (bottom y, top y, bottom r, top r);
// `waist` pinches the middle of the neck until it parts. Parts thinner than a pixel (fp)
// are pushed away so a closed waist leaves no hairline.
fn dripSdf(q: vec3<f32>, bead: vec3<f32>, neck: vec4<f32>, waist: f32, fp: f32) -> f32 {
    let radii = vec3<f32>(bead.y, bead.y * bead.z, bead.y);
    let b = vec3<f32>(q.x, q.y - bead.x, q.z);
    let k0 = length(b / radii);
    let k1 = length(b / (radii * radii));
    let drop = k0 * (k0 - 1.0) / max(k1, 1e-4);
    let h = clamp((q.y - neck.x) / max(neck.y - neck.x, 1e-4), 0.0, 1.0);
    let rad = mix(neck.z, neck.w, h) * (1.0 - waist * 4.0 * h * (1.0 - h));
    let stem = length(vec3<f32>(q.x, q.y - clamp(q.y, neck.x, neck.y), q.z))
        - rad + max(fp - rad, 0.0);
    let k = 0.035;
    let m = clamp(0.5 + 0.5 * (stem - drop) / k, 0.0, 1.0);
    return mix(stem, drop, m) - k * m * (1.0 - m);
}

// Damped capillary rings from the three landing points: returns signed slope shading.
fn dripRings(xz: vec2<f32>, t: f32, footprint: f32) -> f32 {
    var ring = 0.0;
    for (var k = 0; k < 3; k++) {
        let age = fract(dripPhase(k, t) - DRIP_LAND) * DRIP_PERIOD;
        let r = length(xz - dripSite(k));
        let front = 0.12 + 0.75 * age;
        let behind = front - r;                       // > 0 inside the leading edge
        if (behind < -0.08) { continue; }
        let window = smoothstep(-0.08, 0.04, behind) * exp(-max(behind, 0.0) * 2.2);
        // Faded in at the splash and out before the next drop of this site lands.
        let life = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.7, 0.98, age / DRIP_PERIOD));
        ring += cos(behind * 30.0) * window * exp(-age * 0.8) * life;
    }
    return ring * (1.0 - smoothstep(0.04, 0.09, footprint));
}

// ── Idea 12: dross rafts — bismuth melt skins over with its own oxide. The hot upwelling
// under the crystal tears the skin open and carries it outward, cracking it into rafts that
// show the film's interference colours, with bare glowing melt in the seams. Log-polar
// cells move outward for ever without a cross-fade.
// Returns (raft cover, seam, tint hash, distance from the raft's nucleus).
const IDEA_12: f32 = 1.0;
fn drossRafts(xz: vec2<f32>, t: f32, footprint: f32) -> vec4<f32> {
    let r = max(length(xz), 0.05);
    let around = 19.0;
    // Nothing to draw once cells near pixel size, or deep inside the torn-open middle.
    let cellWorld = r * 2.0 * PI / around;
    let aa = footprint / cellWorld;                   // pixel size in cell units
    let resolved = 1.0 - smoothstep(0.18, 0.42, aa);
    if (resolved <= 0.0 || r < 0.2) { return vec4<f32>(0.0); }
    let wob = vec2<f32>(sin(xz.y * 3.3 + t * 0.5) + 0.5 * sin(xz.x * 8.7 + xz.y * 5.1),
                        sin(xz.x * 2.9 - t * 0.4) + 0.5 * sin(xz.y * 9.3 - xz.x * 4.3)) * 0.2;
    let q = vec2<f32>(log(r) * around / (2.0 * PI) - t * 0.11,
                      atan2(xz.y, xz.x + 1e-6) * around / (2.0 * PI)) + wob;
    let base = floor(q);
    var f1 = 8.0;
    var f2 = 8.0;
    var tint = 0.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            let cell = base + vec2<f32>(f32(i), f32(j));
            let wrapped = vec2<f32>(cell.x, cell.y - around * floor(cell.y / around));
            var p3 = fract(vec3<f32>(wrapped.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
            p3 += dot(p3, p3.yzx + 33.33);
            let h = fract((p3.xx + p3.yz) * p3.zy);
            let d = length(cell + 0.15 + 0.7 * h - q);
            if (d < f1) { f2 = f1; f1 = d; tint = h.x; } else if (d < f2) { f2 = d; }
        }
    }
    let gap = f2 - f1;
    let seam = 1.0 - smoothstep(0.0, 0.17 + aa, gap);
    // Open over the hot foot. The ragged edge uses a smooth field: a per-cell value would
    // cut hard polygons where the nearest raft changes.
    let torn = smoothstep(0.55, 1.15, r + wob.x * 0.5 - wob.y * 0.3);
    return vec4<f32>(torn * resolved * (1.0 - seam), torn * resolved * seam * seam, tint, f1);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = u.config.zw;
    if (f32(id.x) >= res.x || f32(id.y) >= res.y) {
        return;
    }

    let speed = clamp(u.zoom_params.w, 0.0, 1.0);
    let t = u.config.x * (0.5 + speed * 1.5);

    // Normalized pixel coordinates (from -1 to 1)
    let uv = (vec2<f32>(id.xy) - 0.5 * res) / res.y;

    // ── Rescue 1: the camera flew straight down +z at 1.25 units/s through a finite
    // crystal (ro.z = -3 + t), so after ~3 s every ray missed and the frame stayed black
    // forever; screen-up was also world-down. It now orbits the crystal at Speed's rate,
    // looking at it, with screen-up = world-up. ──
    let orbitA = t * 0.22;
    let ro = vec3<f32>(sin(orbitA) * 5.2, 1.1 + 0.45 * sin(t * 0.13), -cos(orbitA) * 5.2);
    let fwd = normalize(vec3<f32>(0.0, -0.15, 0.0) - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), fwd));
    let upv = cross(fwd, right);
    // Storage row 0 is the screen BOTTOM in Generative mode, so +uv.y is world-up.
    let rd = normalize(uv.x * right + uv.y * upv + 1.3 * fwd);

    // Raymarching
    var d0 = 0.0;
    var p = ro;
    var i = 0;
    for (i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * d0;
        let dS = map(p).d;
        d0 += dS;
        if (dS < SURF_DIST || d0 > MAX_DIST) { break; }
    }

    var col = vec3<f32>(0.0);
    var alpha = 0.0;
    var depth = 0.0;
    var heatH = 0.0; // Idea 13: how deep this pixel sits in the hot air column over the bath

    // ── Idea 8: molten bismuth bath (native) — hopper crystals are pulled from a melt;
    // a dull liquid-metal surface sits under the crystal with a heat-coloured crucible
    // glow at its foot and a slow convection shimmer. Rays that reach it before the
    // crystal shade the melt instead of the black void. ──
    let IDEA_8 = 1.0;
    let meltY = -2.1;
    let tMelt = select(MAX_DIST * 2.0, (meltY - ro.y) / rd.y, rd.y < -0.001);
    let meltHit = IDEA_8 > 0.5 && tMelt < d0 && tMelt < MAX_DIST;

    if (d0 < MAX_DIST && !meltHit) {
        let surface = map(p);
        let n = calcNormal(p);
        let v = -rd; // View direction
        let ndotv = max(dot(n, v), 0.0);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let ndotl = max(dot(n, lightDir), 0.0);
        let h = normalize(lightDir + v);
        let spec = pow(max(dot(n, h), 0.0), 32.0);

        // Idea 6 — fresh-cleave fronts: periodic slabs sweep toward the
        // camera; just behind each front the oxide is stripped to bare
        // silver-pink bismuth, and the film (and its interference order)
        // regrows with age until the next front arrives. Bass widens the cleave.
        let oxideAge = fract(p.z * 0.2 + t * 0.09);
        let filmGrowth = smoothstep(0.0, 0.16, oxideAge);
        let freshEdge = 1.0 - smoothstep(0.0, 0.05 + clamp(plasmaBuffer[0].x, 0.0, 1.0) * 0.03, oxideAge);
        let bareMetal = vec3<f32>(0.86, 0.78, 0.80);

        // Iridescent coloring
        let iridescence = clamp(u.zoom_params.y, 0.0, 1.0);
        // Base color based on normal, view, and depth
        let phase = ndotv * 2.0 + length(p) * 0.1 + oxideAge * 0.18;
        let albedo = mix(bareMetal, palette(phase, iridescence), filmGrowth);
        let terraceFilm = palette(
            phase + surface.terrace * 0.17 + plasmaBuffer[0].y * 0.08,
            iridescence
        );
        let twinFilm = palette(
            phase + 0.34 + plasmaBuffer[0].z * 0.12,
            iridescence
        );

        // Simple Ambient Occlusion
        let aoStep = 0.1;
        let ao = clamp(map(p + n * aoStep).d / aoStep, 0.0, 1.0);

        // ── Idea 7: recess-thickened oxide (native) — sheltered hopper steps oxidise
        // longer and grow a thicker film, so occluded recesses advance one interference
        // order (gold → magenta → blue) while exposed faces keep the thin-film hue. ──
        let IDEA_7 = 1.0;
        let shelter = (1.0 - ao) * filmGrowth * IDEA_7;
        let thickFilm = palette(phase + 0.5 + shelter * 0.35, iridescence);

        // Pointable Idea 5: ledge-cast step shadows on the direct light only.
        var lit = 1.0;
        if (ndotl > 0.0) { lit = ledgeShadow(p + n * 0.004, lightDir); }
        let stepShadow = mix(0.35, 1.0, lit);
        col = albedo * (ndotl * 0.8 * stepShadow + 0.2) * ao + vec3<f32>(spec) * 0.5 * stepShadow;
        // Pointable Idea 1: broad outer-generation hopper ledges catch film.
        col += terraceFilm * surface.terrace * (0.3 + spec * 0.65);
        // Pointable Idea 2: alternating fold domains share spectral seams.
        col += twinFilm * surface.twin * (0.22 + pow(1.0 - ndotv, 3.0));
        // Pointable Idea 3: basal cleavage sheen follows broad fold faces,
        // brightening only where the geometric normal resolves to one face.
        let foldFace = smoothstep(0.68, 0.96, max(abs(n.x), max(abs(n.y), abs(n.z))));
        let cleavageLobe = surface.cleavage * foldFace
            * (0.35 * pow(1.0 - ndotv, 2.0) + 0.65 * pow(max(dot(n, h), 0.0), 12.0));
        col += mix(vec3<f32>(0.72, 0.82, 0.92), terraceFilm, 0.42) * cleavageLobe * 0.62;
        // Pointable Idea 4: treble-cut late-generation teeth catch a fine rim.
        col += twinFilm * surface.serration * (0.08 + 0.22 * plasmaBuffer[0].z);
        // Pointable Idea 6: film terms fade in with oxide age; the cleave
        // edge itself catches a bright bare-metal glint.
        col = mix(albedo * (ndotl * 0.8 * stepShadow + 0.2) * ao + vec3<f32>(spec) * 0.5 * stepShadow,
                  col, filmGrowth);
        col += bareMetal * freshEdge * (0.18 + spec * 0.8) * stepShadow;
        // Idea 7 applied: deep recesses keep a dim but saturated thick-film glow.
        col = mix(col, thickFilm * (0.22 + 0.5 * ndotl * stepShadow), smoothstep(0.05, 0.6, shelter) * 0.8);

        // ── Idea 9: square growth spirals — hopper bismuth grows round screw dislocations, so
        // each face carries square spiral terraces. Every turn is one step higher, the oxide
        // thickness (interference order) steps with it, and the risers flow outward slowly.
        let faceRef = select(vec3<f32>(0.0, 1.0, 0.0), vec3<f32>(1.0, 0.0, 0.0), abs(n.y) > 0.8);
        let faceU = normalize(cross(faceRef, n));
        let faceUV = vec2<f32>(dot(p, faceU), dot(p, cross(n, faceU)));
        let cellUV = fract(faceUV / 0.74 + vec2<f32>(0.5)) - 0.5;
        let square = max(abs(cellUV.x), abs(cellUV.y));
        let turn = atan2(cellUV.y, cellUV.x + 1e-6) / (2.0 * PI);
        let spiral = square * 9.0 - turn - t * 0.16;
        let terraceStep = floor(spiral) + turn;            // continuous except at the riser
        let rise = fract(spiral);
        // Pixel footprint in turns; risers fade out before they can alias.
        let footprint = 9.0 / 0.74 * d0 / (1.3 * res.y * max(ndotv, 0.25));
        let resolved = 1.0 - smoothstep(0.22, 0.5, footprint);
        let faceMask = (1.0 - smoothstep(0.38, 0.5, square)) * (1.0 - 0.7 * surface.twin) * resolved;
        let stepFilm = palette(phase + terraceStep * 0.16, iridescence);
        col = mix(col, stepFilm * (0.24 + 0.72 * ndotl * stepShadow) * ao, faceMask * filmGrowth * 0.5);
        let riser = 1.0 - smoothstep(0.0, max(0.16, footprint), rise);
        let drop = smoothstep(0.72, 1.0, rise);
        col *= 1.0 - drop * faceMask * 0.28;
        col += bareMetal * riser * faceMask * (0.07 + 0.3 * ndotl * stepShadow);

        // ── Idea 10: melt-light — the crystal hangs over its own incandescent melt, so faces
        // turned downward catch the crucible's orange radiation, strongest near the bath and
        // flickering with the same convection cells that shimmer on its surface.
        let overBath = max(p.y + 2.1, 0.0);
        let convect = 0.5 + 0.5 * sin(p.x * 3.1 + sin(p.z * 2.3 + t * 0.7) * 1.6 + t * 0.4);
        let facingBath = clamp(0.25 - n.y, 0.0, 1.0);
        let meltLight = facingBath * exp(-max(overBath - 0.5, 0.0) * 0.6) * (0.55 + 0.9 * convect)
            * (0.75 + 0.7 * plasmaBuffer[0].x);
        col += vec3<f32>(1.0, 0.36, 0.07) * (0.35 + 0.65 * albedo) * meltLight * (0.35 + 0.65 * ao);
        heatH = exp(-max(overBath - 0.2, 0.0) * 1.3);

        // Fog
        col = mix(col, vec3<f32>(0.05, 0.05, 0.1), 1.0 - exp(-0.02 * d0 * d0));
        depth = clamp(1.0 - d0 / MAX_DIST, 0.0, 1.0);
        alpha = clamp(
            0.58 + depth * 0.28 + surface.terrace * 0.08 + surface.twin * 0.06
                + surface.cleavage * 0.025 + surface.serration * 0.025,
            0.0,
            1.0
        );
    }

    if (meltHit) {
        let mp = ro + rd * tMelt;
        let rFoot = length(mp.xz);
        let shimmer = 0.5 + 0.5 * sin(mp.x * 3.1 + sin(mp.z * 2.3 + t * 0.7) * 1.6 + t * 0.4);
        let fres = 0.04 + 0.96 * pow(1.0 - clamp(-rd.y, 0.0, 1.0), 5.0);
        let melt = vec3<f32>(0.20, 0.19, 0.22) * (0.35 + 0.25 * shimmer) + vec3<f32>(0.55, 0.5, 0.6) * fres * 0.5;
        let crucible = vec3<f32>(1.0, 0.38, 0.1) * exp(-rFoot * 0.9) * (0.55 + 0.6 * plasmaBuffer[0].x);
        let footShadow = mix(0.45, 1.0, smoothstep(0.4, 1.6, rFoot));
        col = (melt * footShadow + crucible) * IDEA_8;
        // Pixel footprint on the bath, stretched by the grazing angle.
        let footprint = tMelt / (1.3 * res.y * max(sqrt(max(-rd.y, 0.0)), 0.25));
        // Idea 12 applied: oxide rafts cover the metal; seams stay bare and hot.
        let dross = drossRafts(mp.xz, t, footprint);
        // The film is oldest (thickest) at each raft's nucleus, so its order rings outward.
        let raftFilm = palette(0.15 + dross.z * 0.55 + dross.w * 0.75 + shimmer * 0.08,
                               clamp(u.zoom_params.y, 0.0, 1.0));
        let wrinkle = 0.85 + 0.15 * sin(dross.w * 19.0 + dross.z * 30.0)
            * (1.0 - smoothstep(0.02, 0.05, footprint));
        let raftCol = melt * 0.35 + raftFilm * (0.07 + 0.15 * footShadow) * wrinkle + crucible * 0.5;
        col = mix(col, raftCol, dross.x * 0.8 * IDEA_12);
        col += (vec3<f32>(0.035, 0.032, 0.045) + crucible * 1.25) * dross.y * IDEA_12;
        // Idea 11 applied: capillary rings from the drops that have landed.
        let rings = dripRings(mp.xz, t, footprint) * IDEA_11;
        col *= 1.0 + 0.85 * clamp(rings, -1.0, 1.0);
        col += vec3<f32>(0.70, 0.56, 0.52) * max(rings, 0.0) * 0.65;
        col = mix(col, vec3<f32>(0.05, 0.05, 0.1), 1.0 - exp(-0.02 * tMelt * tMelt));
        depth = clamp(1.0 - tMelt / MAX_DIST, 0.0, 1.0);
        alpha = clamp(0.4 + depth * 0.3, 0.0, 1.0);
        heatH = exp(-rFoot * 0.35);
    }

    // Idea 11 applied: the hanging / falling beads themselves. Only rays that pass close to a
    // drip column pay for the upward march that finds where the bead hangs.
    var tScene = MAX_DIST;
    if (meltHit) { tScene = tMelt; } else if (d0 < MAX_DIST) { tScene = d0; }
    if (IDEA_11 > 0.5) {
        for (var k = 0; k < 3; k++) {
            let phase = dripPhase(k, t);
            if (phase >= DRIP_LAND) { continue; }
            let site = dripSite(k);
            let gather = clamp(phase / 0.45, 0.0, 1.0);
            let fall = clamp((phase - 0.45) / (DRIP_LAND - 0.45), 0.0, 1.0);
            let radius = (0.025 + 0.085 * smoothstep(0.0, 1.0, gather))
                * (1.0 + 0.2 * plasmaBuffer[0].x);
            let tc = -dot(ro.xz - site, rd.xz) / max(dot(rd.xz, rd.xz), 1e-4);
            let near = ro + rd * tc;
            let reach = radius * 1.2;
            let offAxis = length(near.xz - site);
            if (offAxis > reach || near.y < meltY - 0.25 || near.y > -0.6
                || tc - 0.3 > tScene) { continue; }
            let under = undersideY(site, meltY);
            if (under > 0.0) { continue; }
            // Gathering: the bead sinks away from the rim on a neck that thins, then parts.
            // Falling: the bead drops and the stub left on the rim draws back.
            let stretch = 1.0 + 0.35 * smoothstep(0.45, 0.85, gather)
                - 0.22 * smoothstep(0.85, 1.0, gather) - 0.13 * smoothstep(0.0, 0.5, fall);
            let neckLen = 0.2 * smoothstep(0.25, 1.0, gather);
            let top = under + 0.03;
            let hangY = under - radius * stretch * 0.7 - neckLen;
            let bead = vec3<f32>(mix(hangY, meltY, fall * fall), radius, stretch);
            var neck = vec4<f32>(hangY, top, radius * 0.55, radius * 0.7);
            var waist = smoothstep(0.55, 1.0, gather);
            if (fall > 0.0) {
                let draw = smoothstep(0.0, 0.6, fall);
                neck = vec4<f32>(top - 0.6 * (neckLen + 0.06) * (1.0 - draw), top,
                                 0.0, radius * 0.7 * (1.0 - draw));
                waist = 0.0;
            }
            // Short march through the drip's column, keeping the closest approach for the
            // one-pixel anti-aliased edge.
            let fp = 1.2 * tc / (1.3 * res.y);
            let half = sqrt(max(reach * reach - offAxis * offAxis, 0.0))
                / max(length(rd.xz), 0.05);
            let axis = vec3<f32>(site.x, 0.0, site.y);
            var tm = tc - half;
            var closest = 1.0;
            var th = tm;
            for (var j = 0; j < 24; j++) {
                let dd = dripSdf(ro + rd * tm - axis, bead, neck, waist, fp);
                if (dd < closest) { closest = dd; th = tm; }
                if (dd < 0.1 * fp) { break; }
                tm += max(dd * 0.8, 0.35 * fp);
                if (tm > tc + half) { break; }
            }
            let cover = clamp(1.0 - closest / fp, 0.0, 1.0);
            if (cover <= 0.0 || th <= 0.0 || th >= tScene) { continue; }
            let q = ro + rd * th - axis;
            let e = vec2<f32>(0.004, -0.004);
            let dn = normalize(
                e.xyy * dripSdf(q + e.xyy, bead, neck, waist, fp)
                + e.yyx * dripSdf(q + e.yyx, bead, neck, waist, fp)
                + e.yxy * dripSdf(q + e.yxy, bead, neck, waist, fp)
                + e.xxx * dripSdf(q + e.xxx, bead, neck, waist, fp));
            let key = normalize(vec3<f32>(1.0, 1.0, -1.0));
            // Liquid metal is a mirror: one soft gradient from the glowing crucible below to
            // the dim blue room above, with a lamp glint on the view side.
            let refl = reflect(rd, dn);
            let lower = vec3<f32>(0.78, 0.43, 0.25) * (0.75 + 0.5 * plasmaBuffer[0].x);
            let upper = vec3<f32>(0.52, 0.56, 0.70);
            let glint = pow(max(dot(dn, normalize(upv * 0.15 - right * 0.55 - rd)), 0.0), 36.0);
            let dSpec = pow(max(dot(refl, key), 0.0), 24.0);
            var metal = mix(lower, upper, smoothstep(-0.9, 0.7, refl.y))
                + vec3<f32>(0.18, 0.17, 0.18) * max(dot(dn, key), 0.0)
                + vec3<f32>(0.85, 0.80, 0.82) * (glint * 1.15 + dSpec * 0.6);
            metal = mix(metal, vec3<f32>(0.05, 0.05, 0.1), 1.0 - exp(-0.02 * th * th));
            col = mix(col, metal, cover);
            alpha = mix(alpha, 0.92, cover);
            if (cover > 0.5) {
                depth = clamp(1.0 - th / MAX_DIST, 0.0, 1.0);
                tScene = th;
            }
        }
    }

    // ── Idea 14: seed pull-rod — the crystal is drawn out of the melt on a thin steel rod that
    // rises from its top out of frame. Infinite vertical cylinder at the crystal axis, hidden
    // wherever the crystal (or anything nearer) is in front; lit by the key and by the melt below.
    let ROD_R = 0.045;
    let rodA = dot(rd.xz, rd.xz);
    let rodB = dot(ro.xz, rd.xz);
    let rodC = dot(ro.xz, ro.xz) - ROD_R * ROD_R;
    let rodDisc = rodB * rodB - rodA * rodC;
    if (rodDisc > 0.0 && rodA > 1e-5) {
        let sq = sqrt(rodDisc);
        let tr = (-rodB - sq) / rodA;
        let ry = ro.y + rd.y * tr;
        // one-pixel AA across the silhouette from how close the ray passes to the axis
        let fpR = tr / (1.3 * res.y);
        let missAxis = sqrt(max(dot(ro.xz + rd.xz * (-rodB / rodA), ro.xz + rd.xz * (-rodB / rodA)), 0.0));
        let rodCov = clamp((ROD_R - missAxis) / max(fpR, 1e-4) + 0.5, 0.0, 1.0) * smoothstep(0.0, 0.25, ry);
        if (tr > 0.0 && tr < tScene && rodCov > 0.0) {
            let rp = ro + rd * tr;
            let rn = normalize(vec3<f32>(rp.x, 0.0, rp.z));
            let key = normalize(vec3<f32>(1.0, 1.0, -1.0));
            let rh = normalize(key - rd);
            let fromMelt = exp(-max(rp.y + 2.1, 0.0) * 0.45) * (0.75 + 0.6 * plasmaBuffer[0].x);
            var rodCol = vec3<f32>(0.16, 0.16, 0.18) * (0.25 + 0.75 * max(dot(rn, key), 0.0))
                + vec3<f32>(0.9) * pow(max(dot(rn, rh), 0.0), 40.0)
                + vec3<f32>(1.0, 0.4, 0.1) * 0.35 * fromMelt * (0.5 + 0.5 * max(-dot(rn, rd), 0.0));
            rodCol = mix(rodCol, vec3<f32>(0.05, 0.05, 0.1), 1.0 - exp(-0.02 * tr * tr));
            col = mix(col, rodCol, rodCov);
            alpha = mix(alpha, 0.9, rodCov);
            if (rodCov > 0.5) { depth = clamp(1.0 - tr / MAX_DIST, 0.0, 1.0); heatH = 0.0; }
        }
    }

    let coord = vec2<i32>(id.xy);
    var display = acesToneMap(max(col, vec3<f32>(0.0)));
    // ── Idea 13: heat shimmer over the melt (reads C) — the hot air column over the bath bends
    // the view: pixels low over the melt see last frame's picture through a rising wobble.
    // Display-space mix, gain <= 0.35 and weighted by the history's own alpha, so an empty C
    // (first frame) does nothing and a foreign picture after a slot switch fades geometrically.
    if (heatH > 0.02) {
        let hT = u.config.x;
        let fy = f32(id.y);
        let amp = (1.2 + 1.6 * clamp(plasmaBuffer[0].x, 0.0, 1.0)) * heatH * (res.y / 384.0);
        let wob = vec2<f32>(sin(fy * 0.11 - hT * 4.1 + sin(f32(id.x) * 0.05 + hT) * 1.5),
                            0.6 * sin(fy * 0.07 - hT * 2.9 + f32(id.x) * 0.031));
        let hc = clamp(vec2<i32>(vec2<f32>(id.xy) + wob * amp + vec2<f32>(0.5)),
                       vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
        let prev = textureLoad(dataTextureC, hc, 0);
        let hw = 0.35 * heatH * clamp(prev.a * 2.0, 0.0, 1.0);
        display = mix(display, clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), hw);
    }
    textureStore(writeTexture, coord, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 1.0));
    textureStore(dataTextureA, coord, vec4<f32>(display, alpha));
}
