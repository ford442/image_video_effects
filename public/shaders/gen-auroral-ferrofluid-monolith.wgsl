// ═══════════════════════════════════════════════════════════════════
//  Auroral Ferrofluid-Monolith
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Created: 2026-05-23
//  Upgraded: 2026-10-17, 2026-11-28, 2026-11-30, 2026-12-06, 2026-12-13
//  Ideas: aurora sheath; co-wound field aurora; spike-tip corona; cusp-knot whorls; substorm breakup curtains; stable red arc at one magnetic latitude; black-aurora emission lanes; aurora mirrored in the liquid metal; dipole flux-line glyphs combed into the surface; flux-chain droplets (pinched-off prolate beads and satellites riding the pole's dipole loops); capillary ripples where each droplet tears off and splashes back; oxygen-red afterglow (630 nm ember held in last frame's curtain); pulsating-aurora patches; field-line rays (the glyphs' dipole lines continue as thin rays through the curtain); sheath spill (curtain light pooled on the liquid metal, strongest on exposed spike flanks); click-launched onset surge (a folded, expanding front through the curtain)
//  A packing: ACES display RGBA
//  Fix (2026-11-28): the pointer's magnetic pole was mirrored vertically in
//       Generative mode.
//  Rescue (2026-11-30): the substorm breakup bands jumped on every bass change (time * audio rate);
//       the sweep rate is now fixed and bass brightens the bands.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Spike Length, y=Aurora Intensity, z=Magnetic Twist, w=Fluid Metallic

const MARCH_STEPS: i32 = 150;

// Utils
fn rot(a: f32) -> mat2x2<f32> {
    let c = cos(a);
    let s = sin(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash33(p: vec3<f32>) -> vec3<f32> {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yxx) * q.zyx);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

// Simple value noise
fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(mix(dot(hash33(i + vec3<f32>(0.0,0.0,0.0)), f - vec3<f32>(0.0,0.0,0.0)),
                dot(hash33(i + vec3<f32>(1.0,0.0,0.0)), f - vec3<f32>(1.0,0.0,0.0)), u.x),
            mix(dot(hash33(i + vec3<f32>(0.0,1.0,0.0)), f - vec3<f32>(0.0,1.0,0.0)),
                dot(hash33(i + vec3<f32>(1.0,1.0,0.0)), f - vec3<f32>(1.0,1.0,0.0)), u.x), u.y),
        mix(mix(dot(hash33(i + vec3<f32>(0.0,0.0,1.0)), f - vec3<f32>(0.0,0.0,1.0)),
                dot(hash33(i + vec3<f32>(1.0,0.0,1.0)), f - vec3<f32>(1.0,0.0,1.0)), u.x),
            mix(dot(hash33(i + vec3<f32>(0.0,1.0,1.0)), f - vec3<f32>(0.0,1.0,1.0)),
                dot(hash33(i + vec3<f32>(1.0,1.0,1.0)), f - vec3<f32>(1.0,1.0,1.0)), u.x), u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var q = p;
    var a = 0.5;
    for(var i=0; i<4; i++) {
        f += a * noise(q);
        q *= 2.01;
        a *= 0.5;
    }
    return f;
}

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec3<f32>(0.0))) + min(max(d.x, max(d.y, d.z)), 0.0);
}

// Magnetic twist: the monolith's field frame (shared by the spikes and, via Idea 2, the aurora)
fn fieldFrame(p_in: vec3<f32>) -> vec3<f32> {
    var p = p_in;
    let twist = u.zoom_params.z;
    let rot_xz = rot(p.y * twist * 0.5 + u.config.x * 0.2) * p.xz;
    p.x = rot_xz.x;
    p.z = rot_xz.y;
    return p;
}

// Mouse as external rotating magnetic field, orbiting the pillar axis.
// Fix: HEAD added zoom_config.w * 8.0 to the angle, which teleported the pole 8 rad on press/release.
fn magPole() -> vec3<f32> {
    let mx = (u.zoom_config.y - 0.5) * 12.0;
    let my = (0.5 - u.zoom_config.z) * 12.0; // pointer y is 0 at the screen top, world y is up
    let mouseAngle = u.config.x * 1.2;
    let mousePole = vec3<f32>(mx, my, 0.0);
    return vec3<f32>(mousePole.x * cos(mouseAngle) - mousePole.z * sin(mouseAngle), mousePole.y, mousePole.x * sin(mouseAngle) + mousePole.z * cos(mouseAngle));
}

// Map function for the monolith. .x = SDF, .y = spike crest factor 0..1 (Idea 3),
// .z = distance to the un-spiked box (lower-bounds the march outside the spikes)
fn map(p_in: vec3<f32>) -> vec3<f32> {
    // Magnetic twist
    let p = fieldFrame(p_in);

    // Mouse pole (held = stronger distortion, as HEAD)
    let rotatedPole = magPole();
    let dPole = length(p - rotatedPole);
    let poleDistort = exp(-dPole * 0.45) * (0.6 + u.zoom_config.w * 0.8);

    // Monolith base shape
    let size = vec3<f32>(1.0 - p.y*0.05, 4.0, 1.0 - p.y*0.05);
    var d1 = sdBox(p, size);

    // Audio state
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Ferrofluid spikes — strong bass forms readable magnetic glyphs, treble collapses them into chaos
    let glyphForm = smoothstep(0.4, 0.85, bass) * (1.0 - treble * 0.8);
    let chaos = treble * 1.8 + mids * 0.3;
    // Fix: treble could drive this negative (spikes inverted into pits)
    let spikeLength = max(u.zoom_params.x * (0.7 + bass * 2.2 * glyphForm) + poleDistort - chaos * 0.4, 0.0);

    let sp = p * 4.0;
    let n = abs(noise(sp + vec3<f32>(0.0, -u.config.x * 2.0, 0.0)));
    // Fix: clamp the pow base (negative base is NaN in WGSL)
    let crest = pow(max(1.0 - n, 0.0), 8.0);
    let spikes = crest * spikeLength;

    let boxD = d1;
    d1 -= spikes;

    // Idea 3: hand the crest factor to the shading pass (HEAD returned a constant material ID)
    return vec3<f32>(d1, crest, boxD);
}

// Longest spike anywhere this frame (map()'s spikeLength with the pole term at its peak)
fn spikeReach() -> f32 {
    let bass = plasmaBuffer[0].x;
    let treble = plasmaBuffer[0].z;
    let glyphForm = smoothstep(0.4, 0.85, bass) * (1.0 - treble * 0.8);
    let chaos = treble * 1.8 + plasmaBuffer[0].y * 0.3;
    return max(u.zoom_params.x * (0.7 + bass * 2.2 * glyphForm) + 0.6 + u.zoom_config.w * 0.8 - chaos * 0.4, 0.0);
}

fn calcNormal(p: vec3<f32>, eps: f32) -> vec3<f32> {
    let e = vec2<f32>(eps, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

// Aurora colour: HEAD's green→magenta height gradient (shared by the volume and the Idea 3 corona)
fn auroraTint(p: vec3<f32>) -> vec3<f32> {
    let c1 = vec3<f32>(0.0, 1.0, 0.5); // Cyan/Green
    let c2 = vec3<f32>(1.0, 0.0, 0.8); // Magenta
    return mix(c1, c2, sin(p.y + u.config.x) * 0.5 + 0.5);
}

// Aurora density function
fn mapAurora(p_in: vec3<f32>) -> f32 {
    let dBox = sdBox(p_in, vec3<f32>(1.5, 4.5, 1.5));
    if (dBox > 2.0) { return 0.0; } // Optimization

    // Idea 2: co-wound field aurora — enter the monolith's own field frame (Magnetic Twist winding + spin),
    // then pinch the domain toward the orbiting mouse pole the spikes also feel.
    var p = fieldFrame(p_in);
    let pole = magPole();
    let dPole = length(p - pole);
    p = p + (pole - p) * (exp(-dPole * 0.5) * 0.35);
    let poleGlow = 1.0 + (0.8 + u.zoom_config.w * 0.6) * exp(-dPole * 0.6);

    // HEAD rotation, verbatim
    let p_xz = rot(p.y * 0.5 - u.config.x * 0.5) * p.xz;
    p.x = p_xz.x;
    p.z = p_xz.y;

    // Fix: HEAD fbm spans only ~±0.15, so f1*f2 never reached the 0.4 threshold and the aurora was
    // identically zero. Remap each octave-sum to 0..1 so HEAD's smoothstep(0.4, 0.8) can fire.
    let f1 = clamp(0.5 + 4.0 * fbm(p * 1.5 + vec3<f32>(0.0, u.config.x, 0.0)), 0.0, 1.0);
    let f2 = clamp(0.5 + 4.0 * fbm(p * 3.0 - vec3<f32>(u.config.x, 0.0, u.config.x)), 0.0, 1.0);

    let density = smoothstep(0.4, 0.8, f1 * f2);
    let falloff = smoothstep(2.0, 0.0, dBox);
    // Idea 4: cusp-knot whorls near magnetic-pole cusp lines.
    let cusp = exp(-abs(length(p.xz) - 1.1) * 3.5) * pow(0.5 + 0.5 * sin(atan2(p.z, p.x) * 9.0 + u.config.x * 2.8), 6.0);

    // Idea 1: aurora sheath — the curtain clings to the spiked surface (x2 at the SDF, ~x0.5 one unit out)
    let dMono = map(p_in).x;
    let sheath = 0.3 + 1.7 * exp(-max(dMono, 0.0) * 2.2);

    return (density + cusp * 0.35) * falloff * sheath * poleGlow * u.zoom_params.y;
}

// Sky mirrored by the liquid metal (2026-11-28 idea): the reflected
// ray meets the height-graded tint, folded into curtains, plus the red arc's latitude.
fn mirrorSky(p: vec3<f32>, refl: vec3<f32>) -> vec3<f32> {
    let skyY = p.y + refl.y * 2.5;
    let azim = atan2(refl.z, refl.x);
    let curtain = pow(0.5 + 0.5 * sin(azim * 5.0 + skyY * 0.4 + 2.0 * sin(skyY * 1.7 - u.config.x * 1.3)), 3.0);
    let arc = exp(-abs(abs(skyY) - 2.35) * 3.0);
    return (auroraTint(vec3<f32>(p.x, skyY, p.z)) * curtain + vec3<f32>(0.85, 0.12, 0.08) * arc)
        * u.zoom_params.y;
}

// ── Idea 10: flux-chain droplets ────────────────────────────────────
// Droplets pinched off the crests ride closed dipole loops r = L sin^2(theta) about the mouse pole
// (held within reach of the pillar), on the same axis (x, twisted field frame) as the flux-line
// glyphs. Each is stretched along the local field tangent and trailed by a small satellite.
// Analytic ellipsoids: nothing is added to the march.
struct Drop {
    t: f32,
    n: vec3<f32>,
    c: vec3<f32>,
    cov: f32, // anti-aliased silhouette coverage (0 = no droplet)
};

const DROP_COUNT: i32 = 7;

// One droplet's loop: size L, azimuth about the dipole axis (kept off the y plane, whose loops stay
// inside the pillar), and how far along it the droplet is (0..1 = theta 0..pi).
struct Loop {
    L: f32,
    radial: vec2<f32>,
    travel: f32,
    speed: f32,
    thOut: f32, // theta at which the loop clears the pillar's half-width
};

var<private> loops: array<Loop, DROP_COUNT>; // filled once per pixel in main

fn dropLoop(i: i32) -> Loop {
    let h = hash33(vec3<f32>(f32(i) * 1.7 + 0.3, f32(i) * 3.1 + 5.0, 11.0));
    let side = select(-1.0, 1.0, (i & 1) == 0);
    let phi = side * (1.5707963 + (h.y - 0.5) * 1.5);
    var o: Loop;
    o.L = 2.3 + 1.5 * h.x;
    o.radial = vec2<f32>(cos(phi), sin(phi));
    o.speed = 0.06 + 0.035 * h.z;
    o.travel = fract(u.config.x * o.speed + f32(i) / f32(DROP_COUNT) + h.y);
    o.thOut = asin(min(pow(1.25 / (o.L * max(abs(o.radial.y), 0.5)), 0.3333), 0.98));
    return o;
}

// The droplets' dipole sits on the pole, but is held within reach of the pillar they came from.
fn dropAnchor() -> vec3<f32> {
    let pole = magPole();
    return pole * min(1.0, 1.4 / max(length(pole), 1e-3));
}

fn loopPoint(o: Loop, theta: f32) -> vec3<f32> {
    let st = sin(theta);
    return vec3<f32>(o.L * st * st * cos(theta), o.L * st * st * st * o.radial);
}

// ── Idea 11: capillary ripples from the droplets ────────────────────
// Each loop leaves the liquid at theta_out (pinch-off) and re-enters at pi - theta_out (splash).
// Both events launch a short wave packet. .wave = signed height-ish, .tilt = field-frame slope.
struct Rings {
    wave: f32,
    tilt: vec3<f32>,
};

fn capillaryRings(q: vec3<f32>) -> Rings {
    var r: Rings;
    let pole = dropAnchor();
    for (var i = 0; i < DROP_COUNT; i++) {
        let o = loops[i];
        for (var k = 0; k < 2; k++) {
            let theta = select(o.thOut, 3.14159265 - o.thOut, k == 1);
            let age = fract(o.travel - theta / 3.14159265) / o.speed; // seconds since the event
            if (age > 5.0) { continue; }
            let off = q - (pole + loopPoint(o, theta));
            let dist = length(off);
            let x = dist - 0.12 - 0.45 * age;
            if (abs(x) > 0.65) { continue; }
            let env = exp(-x * x * 9.0) * (1.0 - age * 0.2) * smoothstep(0.0, 1.1, age)
                * select(0.75, 1.0, k == 1);
            // capillary dispersion: the short waves lead, so the spacing tightens toward the front
            let phase = x * (15.0 + 7.0 * x);
            r.wave += cos(phase) * env;
            r.tilt += off / max(dist, 1e-3) * (sin(phase) * env);
        }
    }
    return r;
}

fn dropletField(ro: vec3<f32>, rd: vec3<f32>, tLimit: f32, focalPx: f32) -> Drop {
    var best: Drop;
    best.t = tLimit;
    let pole = dropAnchor();
    let time = u.config.x;
    let twistRate = u.zoom_params.z * 0.5;
    let sizeGain = 0.7 + 0.6 * u.zoom_params.x; // Spike Length = field strength = bigger pinch-off
    for (var i = 0; i < DROP_COUNT; i++) {
        let o = loops[i];
        var back: mat2x2<f32>; // inverse of fieldFrame, taken at the bead and shared by its satellite
        for (var k = 0; k < 2; k++) {
            let theta = 3.14159265 * fract(o.travel - f32(k) * 0.045);
            let st = sin(theta);
            let ct = cos(theta);
            let q = pole + vec3<f32>(o.L * st * st * ct, o.L * st * st * st * o.radial); // loopPoint
            if (k == 0) { back = rot(-(q.y * twistRate + time * 0.2)); }
            let cxz = back * q.xz;
            let centre = vec3<f32>(cxz.x, q.y, cxz.y);
            // pinches off small, swells at the loop apex, drains back in
            // (shrinks if a loop ever swings up to the lens)
            let radius = (0.1 + 0.15 * st) * sizeGain * select(1.0, 0.45, k == 1)
                * smoothstep(1.0, 3.5, distance(centre, ro));
            // cheap bounding sphere before building the ellipsoid
            let toC = centre - ro;
            let along = dot(toC, rd);
            let bound = 2.0 * radius + 0.06;
            if (dot(toC, toC) - along * along > bound * bound) { continue; }
            // dipole field direction = loop tangent
            let tq = vec3<f32>(2.0 * ct * ct - st * st, 3.0 * st * ct * o.radial);
            let axz = back * tq.xz;
            let axis = normalize(vec3<f32>(axz.x, tq.y, axz.y));
            let squash = 1.0 / (1.35 + 0.65 * (1.0 - st)) - 1.0; // prolate, longest where the field is strongest
            let oc = ro - centre;
            let ocs = oc + axis * (dot(oc, axis) * squash);
            let rds = rd + axis * (dot(rd, axis) * squash);
            let qa = dot(rds, rds);
            let qb = dot(ocs, rds);
            // signed distance from the silhouette against the pixel footprint
            let gap = length(ocs - rds * (qb / qa)) - radius;
            let disc = qb * qb - qa * (dot(ocs, ocs) - radius * radius);
            let tHit = (-qb - sqrt(max(disc, 0.0))) / qa;
            if (tHit <= 0.0 || tHit >= tLimit) { continue; }
            let cov = clamp(0.5 - gap * focalPx / tHit, 0.0, 1.0);
            if (cov <= 0.0) { continue; }
            // nearest solid hit wins; a fringe pixel never punches through a solid bead behind it
            let solid = cov >= 0.5;
            let bestSolid = best.cov >= 0.5;
            let covMax = max(best.cov, cov);
            if ((solid && !bestSolid) || (solid == bestSolid && tHit < best.t)) {
                let ns = ocs + rds * tHit;
                best.t = tHit;
                best.n = normalize(ns + axis * (dot(ns, axis) * squash));
                best.c = centre;
            }
            best.cov = covMax;
        }
    }
    return best;
}

// ── Idea 16: onset surge ────────────────────────────────────────────
// A click launches a substorm-onset surge from the clicked point (placed on the pillar's plane): a folded front that
// slows as it spreads through the curtain, with a short trailing glow. Newest click only, about five seconds.
var<private> gSurgeC: vec3<f32>;
var<private> gSurgeAge: f32; // seconds since that click; negative = none

fn surgeShell(q: vec3<f32>) -> f32 {
    if (gSurgeAge < 0.0) { return 0.0; }
    let off = q - gSurgeC;
    let ang = atan2(off.y, off.x);
    let R = 3.4 * (1.0 - exp(-gSurgeAge * 0.9)) * (1.0 + 0.16 * sin(ang * 3.0 + gSurgeAge * 3.0));
    let d = length(off * vec3<f32>(1.0, 0.8, 1.0));
    let front = exp(-(d - R) * (d - R) * 7.0);
    let wake = 0.35 * exp(-max(R - d, 0.0) * 1.5) * (1.0 - smoothstep(0.0, 0.25, d - R));
    let life = exp(-gSurgeAge * 0.55) * (1.0 - smoothstep(4.0, 5.0, gSurgeAge));
    return (front + wake) * life;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(f32(id.x), f32(id.y));
    if (fragCoord.x >= res.x || fragCoord.y >= res.y) { return; }

    let uv = (fragCoord - 0.5 * res) / res.y;
    let bass = plasmaBuffer[0].x;
    let treble = plasmaBuffer[0].z;

    for (var i = 0; i < DROP_COUNT; i++) { loops[i] = dropLoop(i); } // Ideas 10 and 11

    // Camera
    let ro = vec3<f32>(0.0, 0.0, 8.0);
    let ta = vec3<f32>(0.0, 0.0, 0.0);
    let cw = normalize(ta - ro);
    let cu = normalize(cross(cw, vec3<f32>(0.0, 1.0, 0.0)));
    let cv = normalize(cross(cu, cw));
    let rd = normalize(uv.x * cu + uv.y * cv + 1.2 * cw);

    // Idea 16: the newest click in the last five seconds, on the ray the pointer cast, at the pillar's plane
    gSurgeAge = -1.0;
    let aspect = res.x / res.y;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri++) {
        let rp = u.ripples[ri];
        let clickAge = u.config.x - rp.z;
        if (clickAge > 0.0 && clickAge < 5.0 && (gSurgeAge < 0.0 || clickAge < gSurgeAge)) {
            let cuv = vec2<f32>((rp.x - 0.5) * aspect, 0.5 - rp.y); // pointer y is 0 at the screen top, uv.y is up
            let rdc = normalize(cuv.x * cu + cuv.y * cv + 1.2 * cw);
            gSurgeC = ro + rdc * (-ro.z / rdc.z);
            gSurgeAge = clickAge;
        }
    }

    // Raymarch monolith
    var t = 0.0;
    var tMax = 20.0;
    var hit = false;
    var crest = 0.0;

    // Rescue: HEAD stepped 0.5 * d on a field far steeper than a unit SDF and
    // accepted any d < 0.002, so rays jumped through the thin crests and shaded
    // points inside the body: the surface read as static. Jump safely to the
    // spike shell, creep inside it, and bisect back to the surface on overshoot.
    let reach = spikeReach();
    var tPrev = 0.0;
    for(var i=0; i<MARCH_STEPS; i++) {
        let d = map(ro + rd * t);
        if(d.x < 0.002) {
            hit = true;
            crest = d.y;
            if (d.x < 0.0) {
                var lo = tPrev;
                var hi = t;
                for (var k = 0; k < 5; k++) {
                    let mid = 0.5 * (lo + hi);
                    let m = map(ro + rd * mid);
                    if (m.x < 0.0) { hi = mid; crest = m.y; } else { lo = mid; }
                }
                t = hi;
            }
            break;
        }
        if(t > tMax) { break; }
        tPrev = t;
        t += max(d.z - reach, clamp(d.x * 0.3, 0.008, 0.07));
    }

    var col = vec3<f32>(0.0);
    var ringShade = 1.0; // Idea 11: the ripple's relief, carried through the aurora veil

    // Monolith shading
    if(hit) {
        let p = ro + rd * t;
        // Rescue: sample the normal no finer than a pixel (HEAD's fixed 0.005
        // sparkled wherever the crests are narrower than the pixel footprint)
        var n = calcNormal(p, max(0.005, t / (1.2 * res.y)));
        let v = -rd;

        // ── Idea 11: capillary ripples from the droplets ────────────────
        // Where a droplet tears off and where it splashes back, a short wave packet runs out over
        // the liquid and tilts the surface (so the mirrored aurora bends with it).
        let hq = fieldFrame(p);
        let ring = capillaryRings(hq);
        let backXZ = rot(-(p.y * u.zoom_params.z * 0.5 + u.config.x * 0.2));
        let tiltXZ = backXZ * ring.tilt.xz;
        let tiltW = vec3<f32>(tiltXZ.x, ring.tilt.y, tiltXZ.y);
        let slope = tiltW - n * dot(tiltW, n);
        n = normalize(n + slope * 0.45);

        // Lighting
        let l1 = normalize(vec3<f32>(1.0, 1.0, 1.0));
        let l2 = normalize(vec3<f32>(-1.0, -0.5, 0.5));

        let dif1 = max(dot(n, l1), 0.0);
        let dif2 = max(dot(n, l2), 0.0);

        let h1 = normalize(l1 + v);
        let spe1 = pow(max(dot(n, h1), 0.0), 32.0);

        let f0 = 0.04;
        let fresnel = f0 + (1.0 - f0) * pow(1.0 - max(dot(n, v), 0.0), 5.0);

        let baseCol = vec3<f32>(0.05, 0.05, 0.08); // Dark chrome
        let metal = u.zoom_params.w;

        // ── Idea 1 (2026-11-28): aurora mirrored in the liquid metal ────
        // The reflected ray meets the same sky the volume pass draws: the
        // height-graded tint, folded into curtains, and the red arc's latitude.
        let sky = mirrorSky(p, reflect(rd, n));

        col = baseCol * (dif1 + dif2 * 0.5);
        col += vec3<f32>(1.0) * spe1 * metal;
        col = mix(col, vec3<f32>(0.5, 0.8, 1.0) * 0.4 + sky, fresnel * metal);
        col += sky * metal * 0.22;

        // ── Idea 2 (2026-11-28): dipole flux-line glyphs ────────────────
        // Magnetised ferrofluid combs along the field: grooves and polished
        // ridges follow the field lines rho^2 / r^3 of a dipole lying across the
        // mouse pole (axis x, in the twisted field frame, so the loops wind with
        // the pillar). Readable at rest, cut deepest when bass forms the glyphs.
        let fq = fieldFrame(p) - magPole();
        let r2 = max(dot(fq, fq), 0.05);
        let flux = dot(fq.yz, fq.yz) / (r2 * sqrt(r2));
        let band = abs(fract(log(flux + 0.02) * 3.2 - u.config.x * 0.15) - 0.5) * 2.0;
        let carve = 0.65 + 0.35 * smoothstep(0.35, 0.8, bass) * (1.0 - treble * 0.7);
        col *= 1.0 - (1.0 - smoothstep(0.15, 0.55, band)) * 0.8 * carve;
        col += auroraTint(p) * smoothstep(0.7, 0.95, band) * carve * metal * 0.42;

        // Idea 3: spike-tip corona — crests discharge in the local aurora colour, brighter at grazing angles.
        // Replaces HEAD's tip glow, which read u.config.y (click count) as audio and grew with every click.
        let tip = smoothstep(0.9, 0.99, crest);
        let rim = 1.0 - max(dot(n, v), 0.0);
        let corona = tip * (0.35 + 0.65 * rim) * (0.9 + treble * 1.5) * u.zoom_params.y;
        col += auroraTint(p) * corona;

        // Idea 15: sheath spill. The curtain clinging to the pillar lights the chrome in its own colour (one density sample
        // just off the surface); exposed spike flanks catch it, the valleys between spikes do not.
        let spill = min(mapAurora(p + n * 0.45), 2.0);
        col += auroraTint(p) * spill * (0.35 + 0.65 * smoothstep(0.1, 0.9, crest)) * 0.55;

        // Idea 16 (cont.): the onset surge flashes over the metal as it passes
        col += mix(auroraTint(p), vec3<f32>(1.0), 0.35) * surgeShell(p) * (0.4 + 0.6 * rim) * 0.9 * u.zoom_params.y;

        // Idea 11 (cont.): the ripple reads as relief — crests catch a little more of the surface's
        // own light, troughs fall into shadow, and that shading carries faintly through the veil.
        col *= clamp(1.0 + 0.9 * ring.wave, 0.35, 1.5);
        // weighted toward the trough: a dark furrow with a modest lip, never a white arc
        ringShade = 1.0 + clamp(0.75 * ring.wave, -0.45, 0.22);
    } else {
        t = tMax; // for volumetric pass limit
    }

    // Idea 10: flux-chain droplets in front of whatever the march found. Same dark liquid metal and
    // the same two lights as the pillar; composited by coverage after the aurora volume.
    let drop = dropletField(ro, rd, t, 1.2 * res.y);
    var dropCol = vec3<f32>(0.0);
    if (drop.cov > 0.0) {
        let p = ro + rd * drop.t;
        // the skin trembles like the pillar's: fine noise on the normal, carried with the bead
        let w = (p - drop.c) * 13.0 + vec3<f32>(0.0, -u.config.x * 1.4, 0.0);
        let wobble = vec3<f32>(noise(w), noise(w + 19.1), noise(w + 37.7));
        let v = -rd;
        // (leaned toward the lens so the silhouette never lights up as an outline)
        let n = normalize(drop.n + v * 0.3 + wobble * 1.8);
        let l1 = normalize(vec3<f32>(1.0, 1.0, 1.0));
        let l2 = normalize(vec3<f32>(-1.0, -0.5, 0.5));
        let spe1 = pow(max(dot(n, normalize(l1 + v)), 0.0), 32.0);
        let fresnel = 0.04 + 0.96 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
        let metal = u.zoom_params.w;
        // mirrored sky: the curtains stand left and right of the pillar, the front is dark
        let r = reflect(rd, n);
        let skyY = p.y + r.y * 2.5;
        let env = (auroraTint(vec3<f32>(p.x, skyY, p.z)) * (0.03 + 0.34 * r.x * r.x * smoothstep(-0.9, 0.3, r.y))
            + vec3<f32>(0.85, 0.12, 0.08) * (0.3 * exp(-abs(abs(skyY) - 2.35) * 3.0))) * u.zoom_params.y;
        dropCol = vec3<f32>(0.05, 0.05, 0.08) * (max(dot(n, l1), 0.0) + max(dot(n, l2), 0.0) * 0.5)
            + vec3<f32>(spe1 * metal * 0.8);
        dropCol = mix(dropCol, env, min(fresnel, 0.5) * metal);
        dropCol += env * metal * 0.6;
    }

    // Volumetric Aurora Pass
    var aurCol = vec3<f32>(0.0);
    // Fix: HEAD marched t = 0..6 in 0.1 steps, but the aurora region starts at t = 4.5..5.9 and the pillar
    // surface sits at t = 6.1..9.1, so only the outer falloff shell was ever sampled. March the aurora
    // bounding box (half-extents 3.5/6.5/3.5 contain sdBox(1.5,4.5,1.5) < 2) from entry to min(exit, hit).
    let auroraHalf = vec3<f32>(3.5, 6.5, 3.5);
    let invRd = 1.0 / select(rd, vec3<f32>(1e-6), abs(rd) < vec3<f32>(1e-6));
    let tb0 = (-auroraHalf - ro) * invRd;
    let tb1 = (auroraHalf - ro) * invRd;
    let tNear = max(max(min(tb0.x, tb1.x), min(tb0.y, tb1.y)), min(tb0.z, tb1.z));
    let tFar = min(min(max(tb0.x, tb1.x), max(tb0.y, tb1.y)), max(tb0.z, tb1.z));
    let volStart = max(tNear, 0.0);
    let volEnd = min(tFar, t);
    let volSteps = 56;
    let stepSize = max(volEnd - volStart, 0.0) / f32(volSteps);

    // Offset start for dither
    var tVol = volStart + hash33(vec3<f32>(uv, u.config.x)).x * stepSize;
    var aurDepth = 0.0;
    let volPole = magPole(); // Idea 14: the same pole the surface glyphs use

    for(var i=0; i<volSteps; i++) {
        if(tVol >= volEnd) { break; } // stop at geometry / box exit

        let p = ro + rd * tVol;
        let den = mapAurora(p);

        if(den > 0.01) {
            // Idea: black-aurora lanes. Narrow emission gaps cut through the curtains.
            let lane = pow(0.5 + 0.5 * sin(atan2(p.z, p.x) * 5.0 + p.y * 0.4), 18.0);
            let laneCut = 1.0 - lane * 0.72;
            // Color gradient based on height and density
            // ── Idea 13: pulsating-aurora patches — diffuse patches in the curtains switch on and
            // off on their own slow quasi-periods (6–14 s, smooth: well under 1 Hz, no strobe).
            // Patch cells are hashed on the sheath's height and azimuth; mids lift the "on" level.
            let pcell = floor(vec3<f32>(atan2(p.z, p.x) * 1.6, p.y * 0.9, 0.0));
            let ph = hash33(pcell + vec3<f32>(17.0, 3.0, 0.0));
            let pPhase = u.config.x * (6.2831853 / (6.0 + 8.0 * ph.x)) + ph.y * 6.2831853;
            let pulseOn = smoothstep(-0.2, 0.6, sin(pPhase));
            let pulse = mix(0.55 + 0.25 * clamp(plasmaBuffer[0].y, 0.0, 1.0), 1.45, pulseOn);
            // Idea 14: field-line rays. The glyphs' dipole flux coordinate (rho^2 / r^3 about the pole, in the twisted field frame)
            // cuts thin rays through the curtain, drifting at a constant rate; bass deepens them.
            let rq = fieldFrame(p) - volPole;
            let rq2 = max(dot(rq, rq), 0.05);
            let fluxV = dot(rq.yz, rq.yz) / (rq2 * sqrt(rq2));
            let rayB = abs(fract(log(fluxV + 0.02) * 5.0 - u.config.x * 0.08) - 0.5) * 2.0;
            let rays = 0.72 + (1.5 + 1.0 * clamp(bass, 0.0, 1.0)) * smoothstep(0.7, 0.97, rayB);
            aurCol += auroraTint(p) * den * stepSize * 2.0 * laneCut * pulse * rays;
            // Idea 16: the onset surge lights the curtain where its front passes
            let surge = surgeShell(p);
            aurCol += mix(auroraTint(p), vec3<f32>(1.0), 0.35) * den * stepSize * 4.2 * surge * (1.0 + 0.6 * bass) * laneCut;
            // Idea 5: substorm breakup arc curtains (rapidly brightening bands).
            // Rescue 2026-11-30: HEAD scaled the sweep RATE by bass (time * (6 + 5*bass)), so the
            // bands jumped by many radians on every audio change. Rate fixed; bass brightens.
            let breakup = pow(0.5 + 0.5 * sin(p.y * 7.0 - u.config.x * 6.0), 7.0);
            aurCol += vec3<f32>(0.95, 0.45, 1.0) * breakup * den * stepSize * 0.35 * (1.0 + bass * 1.2) * laneCut;
            aurDepth += den * stepSize * 2.0 * laneCut;
        }
        // Idea: stable auroral red arc. One monochromatic band at a fixed latitude.
        let sar = exp(-abs(abs(p.y) - 2.35) * 7.0) * exp(-max(length(p.xz) - 0.4, 0.0) * 0.8);
        aurCol += vec3<f32>(0.85, 0.12, 0.08) * sar * stepSize * 1.4 * u.zoom_params.y;

        tVol += stepSize;
    }

    col = (col + aurCol) * ringShade;
    // the share of the aurora lying in front of an Idea 10 droplet veils it (squared, because
    // the sheath piles the emission up against the pillar behind)
    let front = clamp((drop.t - volStart) / max(volEnd - volStart, 1e-3), 0.0, 1.0);
    col = mix(col, dropCol + aurCol * (front * front), drop.cov);

    // Background glow
    let bgGlow = max(0.0, 1.0 - length(uv)) * 0.1;
    col += vec3<f32>(0.1, 0.1, 0.2) * bgGlow;

    // Bass forms glyphs → stronger metallic readable structure
    // Treble collapses → softer, more chaotic auroral breakup
    let glyphStrength = smoothstep(0.35, 0.8, bass) * (1.0 - treble * 0.7);
    col = mix(col, col * 1.15 + vec3<f32>(0.2, 0.4, 0.9) * 0.3, glyphStrength * 0.4);

    // Tone mapping: ACES replaces HEAD's Reinhard; HEAD's display gamma kept so the dark chrome is not crushed
    col = acesToneMap(max(col, vec3<f32>(0.0)));
    col = pow(col, vec3<f32>(1.0 / 2.2));

    // Semantic alpha: pillar / droplet coverage, else aurora optical depth, else the background glow
    let coverage = max(select(0.0, 1.0, hit), drop.cov);
    let aurOpacity = 1.0 - exp(-aurDepth * 1.5);

    // ── Idea 12: oxygen-red afterglow (reads C) — the 630 nm [OI] line lives ~110 s, the 557.7 nm
    // green ~0.7 s, so where a breakup band or a patch has just burned, the curtain holds a red
    // ember. Per-channel lag on last frame's display colour: red lingers, green drops fastest.
    // Only inside the aurora (not on pillar or droplets); gain < 1, so bounded; empty C is a no-op.
    let prevAur = textureLoad(dataTextureC, vec2<i32>(id.xy), 0).rgb;
    let ember = clamp(prevAur, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.965, 0.82, 0.88);
    let emberW = smoothstep(0.03, 0.35, aurOpacity) * (1.0 - coverage);
    col = mix(col, max(col, ember), emberW);
    let alpha = clamp(max(coverage, max(aurOpacity, bgGlow * 4.0)), 0.0, 1.0);

    // Depth: near = 1, miss = 0
    let tSolid = select(t, drop.t, drop.cov >= 0.5);
    let depth = select(0.0, clamp(1.0 - tSolid / tMax, 0.0, 1.0), hit || drop.cov >= 0.5);

    let coord = vec2<i32>(id.xy);
    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
