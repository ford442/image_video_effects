// ═══════════════════════════════════════════════════════════════════
//  Sentient Aether-Plasma Nebula-Moth
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: thorax-rooted plasma venation; flap-reversal ion-scale wake;
//         saturniid hindwing eyespots with deimatic flash as the wings pass open; chequered marginal cilia fringe;
//         pectinate rami on the antenna shaft; hemolymph bead along the veins;
//         hyaline forewing windows that show the storm through the wing; clustered cloud-chamber tracks in the storm
//         (Storm Intensity); tergite-banded abdomen with a streaked thoracic pile;
//         imbricated scale rows with tip sheen; shed scale-dust afterglow of the wing stroke (reads C)
//  A packing: ACES display RGBA
//  Rescue 2026-11-30: the moth was upside down in Generative mode (storage row 0 presents at the screen bottom);
//         the antennae hung hidden under the thorax (so the rami never showed), and the rami mask was read after
//         the subsurface probe had overwritten it.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

const MAX_STEPS: i32 = 100;
const SURF_DIST: f32 = 0.005;
const MAX_DIST: f32 = 40.0;

fn rot2d(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sdEllipsoid(p: vec3<f32>, r: vec3<f32>) -> f32 {
    let rr = max(r, vec3<f32>(0.001));
    let k0 = length(p / rr);
    let k1 = max(length(p / (rr * rr)), 0.001);
    return k0 * (k0 - 1.0) / k1;
}

fn sdCappedCone(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, ra: f32, rb: f32) -> f32 {
    let rba = rb - ra;
    let baba = max(dot(b - a, b - a), 1e-6);
    let papa = dot(p - a, p - a);
    let paba = dot(p - a, b - a) / baba;
    let x = sqrt(max(papa - paba * paba * baba, 0.0));
    let cax = max(0.0, x - mix(ra, rb, paba));
    let cay = abs(paba - 0.5) - 0.5;
    let k = rba * rba + baba;
    let f = clamp((rba * (x - ra) + paba * baba) / k, 0.0, 1.0);
    let cbx = x - ra - f * rba;
    let cby = paba - f;
    let s = select(1.0, -1.0, cbx < 0.0 && cay < 0.0);
    if(paba < 0.0 || paba > 1.0) {
        return s * sqrt(min(cax * cax + cay * cay * baba, cbx * cbx + cby * cby * baba));
    }
    return s * sqrt(max(cbx * cbx + cby * cby * baba, 0.0));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Thorax-rooted plasma venation in wing-local space (origin at thorax, +x toward tip)
fn wingVeinDistance(wp: vec3<f32>) -> f32 {
    let local = wp - vec3<f32>(1.2, 0.0, 0.0);
    let span = clamp((local.x + 1.5) / 3.0, 0.0, 1.0);
    let primary = abs(local.z) - 0.02 * span;
    let branchA = abs(local.z - 0.35 * span * span) - 0.012;
    let branchB = abs(local.z + 0.28 * span * span) - 0.010;
    let vein = min(abs(primary), min(abs(branchA), abs(branchB)));
    return vein + abs(local.y) * 0.4;
}

fn hash33(p: vec3<f32>) -> vec3<f32> {
    var p2 = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    p2 = p2 + dot(p2, p2.yxz + 33.33);
    return fract((p2.xxy + p2.yxx) * p2.zyx);
}

fn noise31(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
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

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var amp = 0.5;
    var pp = p;
    for(var i = 0; i < 4; i++) {
        f = f + amp * noise31(pp);
        amp = amp * 0.5;
        pp = pp * 2.0;
    }
    return f;
}

// Rounded triangle (wing-local xz) used by the hyaline window
fn sdTriangle2(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>) -> f32 {
    let e0 = b - a; let e1 = c - b; let e2 = a - c;
    let v0 = p - a; let v1 = p - b; let v2 = p - c;
    let q0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
    let q1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
    let q2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
    let s = sign(e0.x * e2.y - e0.y * e2.x);
    let d = min(min(vec2<f32>(dot(q0, q0), s * (v0.x * e0.y - v0.y * e0.x)),
                    vec2<f32>(dot(q1, q1), s * (v1.x * e1.y - v1.y * e1.x))),
                    vec2<f32>(dot(q2, q2), s * (v2.x * e2.y - v2.y * e2.x)));
    return -sqrt(max(d.x, 0.0)) * sign(d.y);
}

fn segDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let ab = b - a;
    let h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
    return vec2<f32>(length(p - a - ab * h), h);
}

// ── Idea 8: storm decay vertices ──
// A cloud chamber in the particle storm: events crowd into two drifting showers. Each is a short heavy
// alpha stub, a long thin curling beta, or a decay (an incoming track that breaks into two or three
// unequal daughters). Vapour trails are crisp when new, then widen and fade, and taper at their ends.
// One event per grid cell on two turned layers; `density` sets how many cells fire.
fn decayTracks(uv: vec2<f32>, time: f32, density: f32, resY: f32) -> vec3<f32> {
    var acc = vec3<f32>(0.0);
    for (var k = 0; k < 2; k++) {
        let cell = select(0.34, 0.22, k == 1);
        let tilt = select(0.31, -0.57, k == 1);
        let turn = vec2<f32>(cos(tilt), sin(tilt));
        let q = vec2<f32>(uv.x * turn.x - uv.y * turn.y, uv.x * turn.y + uv.y * turn.x) / cell
              + vec2<f32>(7.31, 3.17) * f32(k);
        let id = floor(q);
        let f = q - id;
        let h = hash33(vec3<f32>(id, f32(k) + 0.37));
        let rate = 0.2 + 0.45 * h.y;
        let clock = time * rate + h.z * 7.0;
        let age = fract(clock);
        let gen = floor(clock) % 61.0;
        let g = hash33(vec3<f32>(id + vec2<f32>(17.0, 31.0) * gen, gen + f32(k) * 5.0));
        // Shower centres are read at the event's birth, so an event never pops on or off mid-life
        let born = time - age / rate;
        let local0 = (id + vec2<f32>(0.5) - vec2<f32>(7.31, 3.17) * f32(k)) * cell;
        let centre = vec2<f32>(local0.x * turn.x + local0.y * turn.y, -local0.x * turn.y + local0.y * turn.x);
        let s1 = centre - vec2<f32>(0.62 * sin(born * 0.13 + 1.0), 0.34 * cos(born * 0.17));
        let s2 = centre - vec2<f32>(0.7 * cos(born * 0.09 + 4.0), 0.36 * sin(born * 0.23 + 2.0));
        let shower = max(exp(-dot(s1, s1) * 11.0), exp(-dot(s2, s2) * 11.0));
        if (g.x > density * (0.12 + 2.6 * shower)) { continue; }
        let kind = fract(g.y * 13.7 + g.z * 7.3);
        let isDecay = kind > 0.5;
        let isAlpha = kind < 0.22;
        var arms = 1;
        if (isDecay) { arms = select(3, 4, fract(g.z * 23.0) > 0.7); }
        let ang = g.z * 6.2831853;
        let vtx = vec2<f32>(0.5) + (fract(g.yz * 5.7) - vec2<f32>(0.5)) * 0.2;
        let w = 1.1 / (resY * cell); // ~1 px core in cell units
        let gain = (0.35 + 0.8 * fract(g.y * 29.0)) * select(1.0, 0.6, k == 1) * (1.0 - smoothstep(0.7, 1.0, age))
                 * smoothstep(0.0, 0.08, min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)));
        for (var j = 0; j < arms; j++) {
            let r = hash33(vec3<f32>(g.xy * 19.0 + vec2<f32>(3.1, 1.7) * f32(j), g.z + f32(j)));
            let parent = isDecay && j == 0;
            let child = isDecay && j > 0;
            var heading = ang;
            var len = 0.2 + 0.14 * r.y;             // beta
            var bend = sign(r.z - 0.5) * (0.6 + 0.9 * r.x);
            var wide = 0.75;
            var t0 = 0.0;
            var dur = 0.45;
            if (isAlpha) { len = 0.11 + 0.12 * r.y; bend = (r.z - 0.5) * 0.5; wide = 1.7; dur = 0.1; }
            if (parent) { heading = ang + 3.1415927; len = 0.14 + 0.18 * r.y; bend = (r.z - 0.5) * 0.7; wide = 1.2; dur = 0.34; }
            if (child) {
                let side = select(-1.0, 1.0, j % 2 == 1);
                heading = ang + side * (0.12 + 1.35 * r.x * r.x) + (r.y - 0.5) * 0.3 * f32(j - 1);
                len = 0.07 + 0.28 * r.y * r.y + 0.04;
                bend = (r.z - 0.5) * 3.0;
                wide = 0.6 + 0.9 * r.x;
                t0 = 0.34;
                dur = 0.06 + 0.3 * r.z;
            }
            let dir = vec2<f32>(cos(heading), sin(heading));
            let origin = vtx - dir * len * 0.5 * select(1.0, 0.0, isDecay);
            let grown = clamp((age - t0) / dur, 0.0, 1.0);
            if (grown <= 0.0) { continue; }
            // the parent is laid down from its far end toward the vertex, everything else outward
            let xLo = select(0.0, len * (1.0 - grown), parent);
            let xHi = select(len * grown, len, parent);
            let rel = vec2<f32>(dot(f - origin, dir), dot(f - origin, vec2<f32>(-dir.y, dir.x)));
            let x = clamp(rel.x, xLo, xHi);
            let off = (rel.y - bend * x * x) / sqrt(1.0 + 4.0 * bend * bend * x * x);
            let dd = length(vec2<f32>(rel.x - x, off));
            let along = x / len;
            var taper = smoothstep(0.0, 0.3, along) * (1.0 - smoothstep(0.6, 1.0, along));
            if (isAlpha) { taper = smoothstep(0.0, 0.35, along) * (1.0 - smoothstep(0.55, 1.0, along)); }
            if (parent) { taper = 1.0 - smoothstep(0.35, 1.0, along); }
            if (child) { taper = 1.0 - along * along; }
            let since = max(age - t0 - dur * select(along, 1.0 - along, parent), 0.0);
            let width = w * wide * (1.0 - 0.5 * along * select(0.0, 1.0, child)) * (1.0 + 1.1 * since);
            let line = (exp(-dd * dd / (width * width)) + 0.16 * exp(-dd / (width * 3.0))) * taper * exp(-since * 1.9);
            var tint = vec3<f32>(0.72, 0.88, 1.0); // white-blue vapour
            if (child) { tint = mix(tint, select(vec3<f32>(0.8, 0.45, 1.0), vec3<f32>(1.0, 0.72, 0.35), j % 2 == 1), 0.45); }
            acc += tint * line * gain;
        }
        if (isDecay) {
            let flashT = (age - 0.36) * 14.0;
            let rv = length(f - vtx) / (w * 2.6);
            acc += vec3<f32>(1.0, 0.95, 0.88) * exp(-rv * rv - flashT * flashT) * gain * 1.3;
        }
    }
    return acc;
}

// Global variables for material tracking
var<private> g_glow: f32 = 0.0;
var<private> g_wing_dist: f32 = 0.0;
var<private> g_body_dist: f32 = 0.0;
var<private> g_vein_dist: f32 = 1.0;
var<private> g_wing_p: vec3<f32> = vec3<f32>(0.0);
var<private> g_fringe: f32 = 0.0;
var<private> g_rami: f32 = 0.0;
var<private> g_body_p: vec3<f32> = vec3<f32>(0.0);

// Wing-plane coordinates: x = elliptical radius (1 at the margin), y = angle around the wing centre
fn wingPlane(wp: vec3<f32>) -> vec2<f32> {
    let q = (wp.xz - vec2<f32>(1.2, 0.0)) / vec2<f32>(1.5, 1.0);
    return vec2<f32>(length(q), atan2(q.y, q.x));
}

// Marginal cilia fringe: hair-scales past the wing edge, chequered dark/pale like a real moth fringe
fn ciliaFringe(wp: vec3<f32>) -> f32 {
    let wpl = wingPlane(wp);
    let hairs = pow(abs(sin(wpl.y * 140.0)), 3.0);
    let chequer = select(0.35, 1.0, fract(wpl.y * 7.0 / 3.14159265) < 0.5);
    let band = smoothstep(0.84, 0.93, wpl.x) * (1.0 - smoothstep(1.0, 1.12, wpl.x));
    return band * mix(0.4, 1.0, hairs) * chequer;
}

// Saturniid hindwing eyespot: pupil, amber iris, black ring, pale outer ring (wing-local xz)
fn eyespot(wp: vec3<f32>) -> vec4<f32> {
    let r = length(wp.xz - vec2<f32>(1.75, -0.42)) / 0.34;
    let pupil = 1.0 - smoothstep(0.2, 0.27, r);
    let iris = smoothstep(0.2, 0.27, r) * (1.0 - smoothstep(0.6, 0.66, r));
    let black = smoothstep(0.6, 0.66, r) * (1.0 - smoothstep(0.8, 0.86, r));
    let halo = smoothstep(0.8, 0.86, r) * (1.0 - smoothstep(0.96, 1.04, r));
    return vec4<f32>(pupil, iris, black, halo);
}

fn map(p_in: vec3<f32>) -> f32 {
    let time = u.config.x;
    let mouse = u.zoom_config.yz;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;

    // Parameters
    let flutter_freq = u.zoom_params.x;
    let plasma_glow = u.zoom_params.z;
    let rift_dist = u.zoom_params.w;

    var p = p_in;
    // Mouse interaction - slightly offset the world
    p = p - vec3<f32>(mouse.x * 2.0 - 1.0, -(mouse.y * 2.0 - 1.0), 0.0);

    // Base animation
    let t = time * flutter_freq;

    // Time Rift Distortion: warps the space around the moth (HEAD added it to the distance, which
    // tore the 0.02-thick wing into floating shards and shells)
    let rift = sin(p.x * 2.0 + t) * sin(p.y * 2.0 - t) * sin(p.z * 2.0) * rift_dist;
    p.y = p.y + rift;

    // Thorax / Body
    var body = sdEllipsoid(p, vec3<f32>(0.3, 0.2 + bass * 0.1, 1.0));

    // Antennae
    // Rescue: HEAD rotated the sample point, which swung both shafts the opposite way to HEAD's intent so
    // they met under the thorax, out of sight. They now leave the head forward, up and apart; same radii,
    // same sway about the base.
    var ap = p;
    ap.x = abs(ap.x);
    let a0 = vec3<f32>(0.09, 0.1, 0.86);
    let a1 = vec3<f32>(0.78, 0.5, 1.72);
    let sway = rot2d(sin(t) * 0.1) * vec2<f32>(ap.y - a0.y, ap.z - a0.z);
    ap = vec3<f32>(ap.x, a0.y + sway.x, a0.z + sway.y);
    let antenna = sdCappedCone(ap, a0, a1, 0.05, 0.01);
    body = smin(body, antenna, 0.1);
    g_body_p = p;

    // ── Idea: pectinate rami. The shaft above is a bare cone. Saturniid
    // antennae carry a comb: teeth along the shaft, in this same frame.
    let ab = a1 - a0;
    let ah = clamp(dot(ap - a0, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
    let arad = length(ap - (a0 + ab * ah));
    let coneR = mix(0.05, 0.01, ah);
    let tooth = pow(0.5 + 0.5 * sin(ah * 46.0), 12.0);
    g_rami = tooth * exp(-abs(arad - coneR) * 36.0) * smoothstep(0.12, 0.35, ah) * (1.0 - smoothstep(0.82, 1.0, ah));

    // Wings
    var wp = p;
    wp.x = abs(wp.x);
    // Flapping motion
    let flap_angle = sin(t * 15.0) * 0.8 * (1.0 + bass);
    let flap_rot = rot2d(flap_angle);
    var wp_xy = vec2<f32>(wp.x, wp.y);
    let tmp3 = flap_rot * wp_xy;
    wp.x = tmp3.x;
    wp.y = tmp3.y;

    // Plasma wing: fbm billows the membrane along its normal (HEAD added fbm to the distance,
    // which shredded the thin wing into caps)
    let billow = fbm(vec3<f32>(wp.x * 1.5, 0.0, wp.z * 1.5) - vec3<f32>(0.0, 0.0, time * 2.0)) * 0.35 * plasma_glow;
    wp.y = wp.y - billow;

    // Wing shape - a thin ellipsoid membrane
    let wing_base = sdEllipsoid(wp - vec3<f32>(1.2, 0.0, 0.0), vec3<f32>(1.5, 0.02, 1.0));
    var wing = wing_base;

    // Thorax-rooted plasma venation: shallow ridges along the wing surface
    let vein = wingVeinDistance(wp);
    g_vein_dist = vein;
    wing = wing - exp(-vein * 28.0) * 0.018 * plasma_glow;

    let final_body = body;
    let final_wing = wing;

    g_body_dist = final_body;
    g_wing_dist = final_wing;
    g_wing_p = wp;

    // Cilia fringe glow: hair-scales just past the margin, in the wing plane only
    let wpl = wingPlane(wp);
    let past = max(wpl.x - 1.0, 0.0);
    g_fringe = g_fringe + ciliaFringe(wp) * exp(-past * 30.0) * exp(-abs(wp.y) * 40.0) * 0.012;

    // Accumulate glow
    g_glow = g_glow + 0.01 / (0.01 + abs(final_wing)) * plasma_glow;
    g_glow = g_glow + 0.02 / (0.01 + abs(final_body)) * (bass * 2.0);
    g_glow = g_glow + 0.008 / (0.008 + vein) * plasma_glow * (0.6 + mids);

    return min(final_body, final_wing);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    );
    return normalize(n);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    let coord = vec2<i32>(global_id.xy);
    if (global_id.x >= dims.x || global_id.y >= dims.y) {
        return;
    }

    let resolution = vec2<f32>(f32(dims.x), f32(dims.y));
    // Rescue: no y negation. Generative mode presents storage row 0 at the screen BOTTOM, so uv.y grows
    // upward on screen as the camera's up vector expects.
    let uv = (vec2<f32>(coord) - 0.5 * resolution) / resolution.y;
    let time = u.config.x;

    // Camera setup
    var ro = vec3<f32>(0.0, 5.5, -6.0); // above the moth so the open wings read (HEAD: grazing, edge-on)
    // Mouse orbit
    let mouse = u.zoom_config.yz;
    let mx = (mouse.x * 2.0 - 1.0) * 3.14;
    let my = -(mouse.y * 2.0 - 1.0) * 1.5;

    var ro_yz = vec2<f32>(ro.y, ro.z);
    let tmp4 = rot2d(my) * ro_yz;
    ro.y = tmp4.x;
    ro.z = tmp4.y;
    var ro_xz = vec2<f32>(ro.x, ro.z);
    let tmp5 = rot2d(mx) * ro_xz;
    ro.x = tmp5.x;
    ro.z = tmp5.y;

    let ta = vec3<f32>(0.0, 0.0, 0.0);
    let cw = normalize(ta - ro);
    let cp = vec3<f32>(0.0, 1.0, 0.0);
    let cu = normalize(cross(cw, cp));
    let cv = normalize(cross(cu, cw));
    let rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

    // Raymarching
    var t_dist = 0.0;
    var p = ro;
    var hit = false;

    g_glow = 0.0;
    g_vein_dist = 1.0;
    g_fringe = 0.0;

    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * t_dist;
        let d = map(p);
        if (d < SURF_DIST) {
            hit = true;
            break;
        }
        if (t_dist > MAX_DIST) {
            break;
        }
        t_dist = t_dist + d * 0.7; // slight under-relaxation for fbm
    }

    var col = vec3<f32>(0.0);
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Background particle storm
    let storm_intensity = u.zoom_params.y;
    let flutter_freq = u.zoom_params.x;
    var storm = 0.0;
    var wake = 0.0;
    var sp = ro;
    var st = 0.0;
    // Flap-reversal gate: ion-scale filaments at wing-tip extrema
    let flapPhase = time * flutter_freq * 15.0;
    let reversal = pow(clamp(abs(cos(flapPhase)), 0.0, 1.0), 8.0);
    let flapSign = sign(sin(flapPhase) + 1e-4);
    for(var j = 0; j < 15; j++) {
        sp = ro + rd * st;
        let sv = fbm(sp * 2.0 + vec3<f32>(0.0, 0.0, time * 3.0));
        storm = storm + (sv * sv) * 0.05 * storm_intensity;
        // Analytic wing-tip wake filaments (world-space, no extra SDF)
        let tipY = flapSign * 1.1;
        let tipL = vec3<f32>(-2.4, tipY, 0.15);
        let tipR = vec3<f32>( 2.4, tipY, 0.15);
        let trail = vec3<f32>(0.0, -flapSign * 0.4, -0.8);
        let uL = clamp(dot(sp - tipL, trail) / 1.2, 0.0, 1.0);
        let uR = clamp(dot(sp - tipR, trail) / 1.2, 0.0, 1.0);
        let dL = length(sp - (tipL + trail * uL));
        let dR = length(sp - (tipR + trail * uR));
        wake = wake + exp(-min(dL, dR) * 9.0) * reversal * storm_intensity * 0.08;
        st = st + 1.0;
    }
    col = col + vec3<f32>(0.1, 0.2, 0.3) * storm * (1.0 + bass);
    col = col + vec3<f32>(0.35, 0.85, 1.0) * wake * (0.7 + treble);
    // ── Idea 8: decay vertices; Storm Intensity sets how many cells are live and how bright they burn
    var tracks = vec3<f32>(0.0);
    if (storm_intensity > 0.001) {
        let density = clamp(0.1 + storm_intensity * 0.3, 0.0, 0.75);
        tracks = decayTracks(uv, time, density, resolution.y)
               * min(storm_intensity * 1.9, 1.7) * (0.75 + treble * 0.9);
        col = col + tracks;
    }
    let skyCol = col; // what a ray sees past the moth (shown through the hyaline windows)
    var windowMask = 0.0;

    if (hit) {
        let n = calcNormal(p);
        let ao = clamp(map(p + n * 0.1) * 10.0, 0.0, 1.0);
        let hitD = map(p);
        // Read the material masks now: the probes below call map() again and overwrite them.
        let rami = g_rami;
        let bodyP = g_body_p;
        let wingP = g_wing_p;
        let l = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, l), 0.0);

        var matCol = vec3<f32>(0.0);
        if (g_body_dist < g_wing_dist) {
            // Thorax / body
            matCol = vec3<f32>(0.1, 0.8, 0.9); // Bioluminescent cyan
            let sub = max(0.0, map(p + l * 0.2)) * 2.0; // fake subsurface
            matCol = matCol * (diff + 0.2 + sub * bass);
            // ── Idea 9: tergite abdomen and thoracic pile (body only, the antennae stay smooth)
            let onBody = 1.0 - smoothstep(0.03, 0.08, sdEllipsoid(bodyP, vec3<f32>(0.3, 0.2 + bass * 0.1, 1.0)));
            let abdomen = (1.0 - smoothstep(0.02, 0.2, bodyP.z)) * onBody;
            let thorax = smoothstep(0.12, 0.3, bodyP.z) * onBody;
            // Abdomen: overlapping plates, each lighter toward its rear edge, with a lit membrane between
            let seg = fract(-bodyP.z * 4.6 + 0.12 * bodyP.x * bodyP.x * 11.0);
            let groove = 1.0 - smoothstep(0.07, 0.17, min(seg, 1.0 - seg));
            var plate = matCol * (0.45 + 0.75 * seg);
            plate = mix(plate, vec3<f32>(0.01, 0.07, 0.1), groove * 0.85);
            plate += vec3<f32>(0.75, 1.0, 0.55) * (1.0 - smoothstep(0.0, 0.05, min(seg, 1.0 - seg))) * (0.35 + bass * 0.8);
            matCol = mix(matCol, plate, abdomen);
            // Thorax: pile streaked along the body axis, with the pale saturniid collar behind the head
            let fur = clamp(0.5 + noise31(vec3<f32>(bodyP.x * 34.0, bodyP.y * 34.0, bodyP.z * 7.0)) * 1.9, 0.0, 1.0);
            let collar = exp(-pow((bodyP.z - 0.6) * 11.0, 2.0));
            let pile = mix(vec3<f32>(0.02, 0.2, 0.3), vec3<f32>(0.55, 0.85, 0.9), fur * fur) * (diff + 0.4)
                     + vec3<f32>(0.85, 0.72, 0.5) * collar * (0.4 + 0.6 * fur);
            matCol = mix(matCol, pile, thorax);

            // ── Idea: pectinate rami, painted on the shaft frame map() wrote at the hit point.
            matCol += vec3<f32>(0.8, 0.95, 1.0) * rami * (0.9 + treble * 0.6);
        } else {
            // Wings
            matCol = vec3<f32>(0.6, 0.2, 0.9); // Quantum purple
            matCol = matCol * (diff + 0.5); // more emissive
            // ── Idea 10: imbricated scale rows. Overlapping scales tile the membrane: rows along the span,
            // alternate rows offset half a scale, each scale lighter at its distal tip with a view-angle
            // structural sheen; the veins, eyespots and fringe below paint over them.
            let rowF = g_wing_p.x * 26.0;
            let row = floor(rowF);
            let colF = g_wing_p.z * 30.0 + 0.5 * (row - 2.0 * floor(row * 0.5));
            let sc = vec2<f32>(fract(rowF), fract(colF) - 0.5);
            let scaleTip = smoothstep(0.35, 0.95, sc.x) * (1.0 - smoothstep(0.25, 0.5, abs(sc.y)));
            let scaleGap = 1.0 - smoothstep(0.0, 0.12, min(sc.x, 0.5 - abs(sc.y)));
            let iri = 0.5 + 0.5 * cos(6.2831 * (abs(dot(n, rd)) * 1.6 + vec3<f32>(0.0, 0.33, 0.67)));
            matCol = matCol * (1.0 - 0.35 * scaleGap)
                   + mix(vec3<f32>(0.5, 0.3, 0.9), iri, 0.6) * scaleTip * (0.22 + treble * 0.35);
            let veinMask = exp(-g_vein_dist * 22.0);
            matCol += vec3<f32>(0.25, 0.95, 0.85) * veinMask * u.zoom_params.z;
            matCol += vec3<f32>(0.55, 0.2, 0.95) * veinMask * mids * 0.4;
            // ── Idea: hemolymph pulse. One bead runs thorax-to-margin on the
            // veins. Span is the coordinate wingVeinDistance already uses.
            let span = clamp((g_wing_p.x + 0.3) / 3.0, 0.0, 1.0);
            let pulseU = fract(time * flutter_freq * 0.35 + bass * 0.15);
            let dSpan = (span - pulseU) * 7.0;
            matCol += vec3<f32>(1.0, 0.86, 0.45) * veinMask * exp(-dSpan * dSpan) * (0.45 + bass * 0.55);

            // Saturniid eyespot with deimatic flash: the iris flares as the wings pass fully open
            let spread = pow(abs(cos(time * flutter_freq * 15.0)), 4.0);
            let es = eyespot(g_wing_p);
            let startle = 0.6 + spread * (1.2 + bass * 1.5);
            matCol = mix(matCol, vec3<f32>(0.02, 0.0, 0.04), es.x * 0.9 + es.z * 0.85);
            matCol += vec3<f32>(1.0, 0.55, 0.12) * es.y * startle;
            matCol += vec3<f32>(0.85, 0.9, 1.0) * es.w * (0.5 + spread * 0.6);
            let glint = 1.0 - smoothstep(0.0, 0.05, length(g_wing_p.xz - vec2<f32>(1.70, -0.37)));
            matCol += vec3<f32>(1.0) * glint * (0.8 + treble);

            // Chequered cilia fringe along the margin
            matCol = mix(matCol, vec3<f32>(0.85, 0.75, 1.0) * (diff + 0.6), ciliaFringe(g_wing_p) * 0.7);
        }

        col = matCol * ao * (1.0 + clamp(-hitD, 0.0, 0.05) * 0.2);

        // ── Idea 7: hyaline forewing windows ──
        // A scale-less triangular pane per forewing, as on Attacus / Rothschildia: the storm behind shows
        // through the membrane, framed by a dark ring and a pale one, with a glassy sheen on top.
        if (g_body_dist >= g_wing_dist) {
            let wd = sdTriangle2(wingP.xz, vec2<f32>(0.66, 0.30), vec2<f32>(1.38, 0.70), vec2<f32>(1.50, 0.23)) - 0.035;
            let pane = 1.0 - smoothstep(-0.008, 0.008, wd);
            let darkRing = smoothstep(-0.008, 0.008, wd) * (1.0 - smoothstep(0.036, 0.05, wd));
            let paleRing = smoothstep(0.036, 0.05, wd) * (1.0 - smoothstep(0.072, 0.09, wd));
            let graze = pow(1.0 - clamp(abs(dot(n, rd)), 0.0, 1.0), 2.0);
            let streakX = (wingP.x - wingP.z * 1.3 - 0.45 - 0.12 * sin(time * 0.7)) * 11.0;
            let sheen = exp(-streakX * streakX);
            let glass = skyCol * 1.6 + vec3<f32>(0.02, 0.035, 0.08)
                      + vec3<f32>(0.2, 0.34, 0.55) * graze * 0.55
                      + vec3<f32>(0.45, 0.6, 0.8) * sheen * (0.16 + treble * 0.2)
                      + vec3<f32>(0.5, 0.9, 1.0) * exp(wd * 28.0) * 0.12 * pane;
            col = mix(col, glass, pane);
            col = mix(col, vec3<f32>(0.03, 0.008, 0.05), darkRing * 0.9);
            col = mix(col, vec3<f32>(0.95, 0.86, 0.72) * (diff * 0.5 + 0.6), paleRing * 0.85);
            windowMask = pane;
        }
    }

    // Add volumetric glow
    let glowCol = vec3<f32>(0.2, 0.9, 0.7) * (g_glow * 0.02); // Auroral greens
    col = col + glowCol;
    col = col + vec3<f32>(0.75, 0.65, 1.0) * g_fringe * (0.8 + mids * 0.5);

    col = acesToneMap(col * 1.1);
    // ── Idea 11: shed scale-dust afterglow (reads C = last frame's display RGBA). The wing stroke leaves a
    // dust of shed scales in the dark void: last frame decays (gain < 1, Time Rift lets more of it leak) through
    // a fixed per-texel grain, so the afterimage crumbles into specks. Only dark void texels take it, so the
    // storm, body and windows never smear; an all-zero C leaves the frame unchanged.
    {
        let prev = textureLoad(dataTextureC, coord, 0).rgb;
        let grain = fract(sin(dot(vec2<f32>(coord), vec2<f32>(12.9898, 78.233))) * 43758.5453);
        let dust = 0.55 + 0.45 * grain;
        let k = 0.5 + 0.2 * clamp(u.zoom_params.w, 0.0, 1.0);
        let curL = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
        let voidGate = select(1.0, 0.0, hit) * (1.0 - smoothstep(0.12, 0.4, curL));
        let ember = clamp(prev, vec3<f32>(0.0), vec3<f32>(1.0)) * k * dust * vec3<f32>(0.95, 0.85, 1.0);
        col = mix(col, max(col, ember), voidGate);
    }
    // Semantic alpha: open space is the storm-filled void (floor 0.8, denser storm/glow/wake -> opaque),
    // wing/body hits are solid (HEAD's 0.12 miss floor washed the void out on light pages)
    let hitAlpha = select(0.8, 0.97, hit);
    let openAlpha = clamp(hitAlpha + g_glow * 0.01 + storm * 0.1 + wake * 0.2 + g_fringe * 0.2
        + dot(tracks, vec3<f32>(0.1)) * select(1.0, 0.0, hit), 0.8, 1.0);
    // A hyaline pane transmits: its alpha falls back toward the open-storm floor
    let alpha = mix(openAlpha, 0.84, windowMask);
    let depth = select(0.0, clamp(1.0 - t_dist / MAX_DIST, 0.0, 1.0), hit);
    let outCol = vec4<f32>(col, alpha);
    textureStore(writeTexture, coord, outCol);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, outCol);
}
