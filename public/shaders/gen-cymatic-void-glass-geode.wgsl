// ----------------------------------------------------------------
// Cymatic Void-Glass Geode
// Category: generative
// Features: audio-reactive, mouse-driven, raymarched, depth-aware
// Upgraded: 2026-11-10, 2026-12-07, 2026-12-13
// Ideas: Chladni nodal sand-lines on the cymatic surface (§12.2E promote the wave); step-count ambient occlusion (§12.2E); resonant ring-down (C read: a struck plate keeps ringing — the bass excitation rises at once and rings down over ~0.7 s in real time, driving the cymatic amplitude and the nodal-line glow); agate growth banding (thin concentric chalcedony bands from the orbit trap); higher plate eigenmodes under the fundamental; amber nodal lines of those harmonics
// A packing: writeTexture = ACES display RGB, alpha 1 (as HEAD). A = state, not colour, uniform over the frame: (ringing excitation E,
//            0, frame clock = time mod 8 s, tag -97.5 in (-98,-97]); C texel (0,0) is read back. Nothing else reads A. Depth unchanged.
// ----------------------------------------------------------------
#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 3: the plate's ringing excitation for this frame (set once in main, read by map()).
var<private> ringE: f32 = 0.0;

const MAX_STEPS = 100;
const SURF_DIST = 0.001;
const MAX_DIST = 10.0;

// Palette function for iridescence
fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(6.28318 * (c * t + d));
}

// 2D Rotation matrix
fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// The cymatic standing wave. .x is the sum `map()` displaces by. .y is the
// fundamental. .z is the weaker higher eigenmodes (2-fold and 6-fold).
fn cymaticModes(p: vec3<f32>, t: f32) -> vec3<f32> {
    let freq = u.zoom_params.y * 10.0;
    let rad = length(p);
    let th = atan2(p.y, p.x);
    let m1 = sin(rad * freq - t) * cos(th * 4.0);
    let m2 = 0.42 * sin(rad * freq * 1.7 - t * 1.35) * cos(th * 2.0 + 0.6);
    let m3 = 0.26 * sin(rad * freq * 2.3 - t * 0.72) * sin(th * 6.0);
    return vec3<f32>(m1 + m2 + m3, m1, m2 + m3);
}

fn cymaticWave(p: vec3<f32>, t: f32) -> f32 {
    return cymaticModes(p, t).x;
}

// SDF with Apollonian fractal and Cymatic displacement
fn map(p: vec3<f32>) -> vec2<f32> { // returns vec2(distance, orbit_trap)
    var q = p;
    let time = u.config.x * u.zoom_params.x; // Speed param

    // Mouse gravity well distortion
    let mouse_uv = u.zoom_config.yz * 2.0 - 1.0;
    let mouse_pos = vec3<f32>(mouse_uv.x, -mouse_uv.y, 0.0);
    if (u.zoom_config.w > 0.5) {
        let dir = mouse_pos - q;
        let dist = length(dir);
        q += normalize(dir) * (0.5 * u.zoom_params.w) / (dist + 0.1); // Gravity param
    }

    var scale = 1.0;
    var orb = 1000.0;

    // Apollonian folding
    for (var i = 0; i < 4; i++) {
        q = -1.0 + 2.0 * fract(0.5 * q + 0.5);
        let r2 = dot(q, q);
        orb = min(orb, r2);
        let k = 1.2 / r2;
        q *= k;
        scale *= k;

        let a = f32(i) * 0.5 + time * 0.1;
        let new_xy = rot(a) * q.xy;
        q.x = new_xy.x;
        q.y = new_xy.y;
    }

    let base_sdf = (length(q) - 0.25) / scale;

    // Audio reactivity. RESCUE: HEAD read dataTextureC(0,0), which nothing in this
    // file ever writes, so the audio claim was dead. Bass is plasmaBuffer[0].x.
    // The factor is kept moderate so a loud bass cannot overstep the march.
    // 2026-12-07: the drive is the plate's RINGING excitation (Idea 3), which follows bass up at
    // once and rings down; equal to bass while it is steady.
    let audio_mod = 1.0 + ringE * 0.8;

    // Cymatic displacement
    let amp = u.zoom_params.z * 0.1 * audio_mod;   // Amplitude param mod with audio
    let disp = cymaticWave(p, time) * amp;

    return vec2<f32>(base_sdf + disp, orb);
}

// Raymarching
fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> vec3<f32> { // returns vec3(distance, steps, orbit_trap)
    var dO = 0.0;
    var min_orb = 1000.0;
    var i = 0;
    for (; i < MAX_STEPS; i++) {
        let p = ro + rd * dO;
        let res = map(p);
        let dS = res.x;
        min_orb = min(min_orb, res.y);
        dO += dS;
        if (dO > MAX_DIST || abs(dS) < SURF_DIST) { break; }
    }
    return vec3<f32>(dO, f32(i), min_orb);
}

// Normal calculation
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

// ── Idea 2: step-count ambient occlusion (§12.2E) ─────────────────────
// Five taps of the file's own map() along the normal; a crevice between folds
// reports a distance smaller than the step, and the deficit accumulates.
fn aoFive(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 5; i = i + 1) {
        let h = 0.01 + 0.12 * f32(i) / 5.0;
        occ += (h - map(p + n * h).x) * sca;
        sca *= 0.5;
    }
    return clamp(1.0 - 3.0 * occ, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let res = vec2<f32>(u.config.zw);
    let fragCoord = vec2<f32>(id.xy);
    if (fragCoord.x >= res.x || fragCoord.y >= res.y) { return; }

    var uv = (fragCoord - 0.5 * res) / res.y;
    let time = u.config.x;

    // ── Idea 3: resonant ring-down (THE READ) ──────────────────────────
    // A struck plate does not fall silent when the drive stops: it keeps ringing and decays.
    // The bass excitation E rises at once with bass and rings down as exp(-dt / 0.7 s) in REAL
    // time (dt from a frame clock), so a beat keeps the cymatic relief swollen and the nodal
    // sand-lines lit for a moment after it, instead of snapping flat. E is uniform: every texel
    // stores the same state and texel (0,0) of C is read back. Zero C / another effect's C (tag
    // outside (-98,-97]) / a stale clock: E = bass now, exactly HEAD. E <= 1: bounded.
    let prevRing = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtRing = fract((time - prevRing.b) / 8.0) * 8.0;
    let ringOk = prevRing.a <= -97.0 && prevRing.a > -98.0 && dtRing <= 0.5;
    let bassNow = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    ringE = max(bassNow, select(0.0, clamp(prevRing.r, 0.0, 1.0), ringOk) * exp(-dtRing / 0.7));

    // Camera setup
    let ro = vec3<f32>(0.0, 0.0, -2.0 + sin(time*0.2)*0.5); // Slight dolly
    let lookat = vec3<f32>(0.0, 0.0, 0.0);
    let zoom = 1.0;

    let f = normalize(lookat - ro);
    let r = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), f));
    let u_cam = cross(f, r);
    var rd = normalize(uv.x * r + uv.y * u_cam + f * zoom);

    // Raymarch
    let rm = raymarch(ro, rd);
    let d = rm.x;
    let steps = rm.y;
    let orb = rm.z;

    var col = vec3<f32>(0.0);

    if (d < MAX_DIST) {
        let p = ro + rd * d;
        let n = calcNormal(p);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let viewDir = normalize(ro - p);

        // Iridescence (Void-Glass effect)
        let fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 5.0);
        let iri_color = palette(fresnel + orb * 0.1,
                                vec3<f32>(0.5, 0.5, 0.5),
                                vec3<f32>(0.5, 0.5, 0.5),
                                vec3<f32>(1.0, 1.0, 1.0),
                                vec3<f32>(0.0, 0.33, 0.67));

        // Inner Glow (Veins)
        let glow = exp(-orb * 5.0) * vec3<f32>(0.2, 0.8, 1.0);

        // ── Idea 4: agate growth banding ───────────────────────────────
        // Geodes fill from the wall inward in concentric chalcedony bands. The orbit trap is
        // this fractal's distance-to-wall field, so thin bands at fract(orb * 14) tint the glass
        // milky-white; they soften where the trap varies fast (anti-aliasing by fwidth-free width).
        let agate = fract(orb * 14.0);
        let agateBand = smoothstep(0.0, 0.12, agate) * (1.0 - smoothstep(0.12, 0.3, agate));

        let ao = aoFive(p, n);
        col = (diff * 0.2 + mix(iri_color, vec3<f32>(0.85, 0.82, 0.78), agateBand * 0.35) * 0.8) * (1.0 - fresnel * 0.5) * mix(0.35, 1.0, ao)
            + glow * mix(0.6, 1.0, ao);

        // ── Idea 1: Chladni nodal lines ─────────────────────────────────
        // Cymatics is defined by its nodal lines: where the plate does not move,
        // sand collects. That zero set is exactly cymaticWave() == 0 on the surface.
        // Width follows the wave's slope (closed form) so lines stay crisp; they
        // exist only while the plate vibrates (Cymatic Amp / Freq above zero).
        let waveT = time * u.zoom_params.x;
        let modes = cymaticModes(p, waveT);
        let ex = 0.03;
        let dWx = cymaticWave(p + vec3<f32>(ex, 0.0, 0.0), waveT) - cymaticWave(p - vec3<f32>(ex, 0.0, 0.0), waveT);
        let dWy = cymaticWave(p + vec3<f32>(0.0, ex, 0.0), waveT) - cymaticWave(p - vec3<f32>(0.0, ex, 0.0), waveT);
        let waveSlope = max(length(vec2<f32>(dWx, dWy)) / (2.0 * ex), 0.3);
        let w2 = waveSlope * waveSlope * 0.0012;
        let gate = smoothstep(0.0, 0.3, u.zoom_params.z) * smoothstep(0.05, 0.4, u.zoom_params.y);
        let nodal = exp(-(modes.x * modes.x) / max(w2, 1e-5)) * gate;
        let harm = exp(-(modes.z * modes.z) / max(w2 * 1.6, 1e-5)) * gate;
        col += vec3<f32>(0.55, 0.95, 1.0) * nodal * (0.45 + ringE * 0.5);
        col += vec3<f32>(1.0, 0.72, 0.35) * harm * (0.32 + ringE * 0.4);

        // Subsurface scattering approximation based on step count
        col += vec3<f32>(0.1, 0.05, 0.2) * (steps / f32(MAX_STEPS));
    } else {
        // Deep space background
        col = vec3<f32>(0.0, 0.0, 0.02) * (1.0 - length(uv));
    }

    // Gamma correction
    col = pow(max(col, vec3<f32>(0.0)), vec3<f32>(0.4545));

    textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(acesToneMap(col), 1.0));
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(ringE, 0.0, clockNow, -97.5));
    // Truthful relief depth: the nearer the geode surface, the higher the value.
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(select(0.0, 1.0 - clamp(d / MAX_DIST, 0.0, 1.0), d < MAX_DIST), 0.0, 0.0, 0.0));
}
