// ═══════════════════════════════════════════════════════════════════
//  Harmonic Ferrofluid Kinetics
//  Category: generative
//  Features: mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-15, 2026-12-06, 2026-12-07
//  Ideas: Rosensweig tip pinch; crest glint; three-tap crevice AO; labyrinth troughs; tip transmission; viscous mound relaxation; flux-concentrated spikes
//  A packing: ACES display RGBA, except texel (0,0) = mound state (strength, x, z, -143 - 0.99*fract(time/8)); C = last frame's A
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const MAX_STEPS: i32 = 100;
const MAX_DIST: f32 = 50.0;
const SURF_DIST: f32 = 0.001;

// Mound state for this frame (Idea 6), set once in main before any map() call.
var<private> moundStrength: f32 = 0.0;
var<private> moundPos: vec2<f32> = vec2<f32>(0.0, 0.0);

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    let q = vec3<f32>(dot(p, vec3<f32>(127.1, 311.7, 74.7)),
                      dot(p, vec3<f32>(269.5, 183.3, 246.1)),
                      dot(p, vec3<f32>(113.5, 271.9, 124.6)));
    return fract(sin(q) * 43758.5453123);
}

fn voronoi(x: vec3<f32>) -> f32 {
    let p = floor(x);
    let f = fract(x);
    var res = 8.0;
    for (var k = -1; k <= 1; k = k + 1) {
        for (var j = -1; j <= 1; j = j + 1) {
            for (var i = -1; i <= 1; i = i + 1) {
                let b = vec3<f32>(f32(i), f32(j), f32(k));
                let r = vec3<f32>(b) - f + hash3(p + b);
                res = min(res, dot(r, r));
            }
        }
    }
    return sqrt(res);
}

fn map(p: vec3<f32>) -> f32 {
    var pos = p;
    // Flow Speed used to multiply absolute time, so a nudge at long uptime
    // jumped the whole sheet. Default 1.0 keeps the old phase rate. The
    // slider now sets the wavelength (0.5 at that default).
    let flow = u.zoom_params.y;
    let time = u.config.x;
    let freq = 0.35 + 0.15 * flow;

    pos.x += sin(pos.z * freq + time) * 0.5;
    pos.z += cos(pos.x * freq + time * 0.8) * 0.5;

    var h = 0.0;
    let spike_scale = max(u.zoom_params.x * 5.0, 0.05);
    let spikes = voronoi(pos * spike_scale) * (2.0 / spike_scale);
    let spikeField = 1.0 - smoothstep(0.0, 0.5, spikes);
    // ── Idea 1: Rosensweig tip pinch ────────────────────────────────
    // The inverted Voronoi spike stays. A power above 1 drops the
    // shoulders and leaves the crest, which is how a real spike pinches.
    // ── Idea 7: flux-concentrated spikes ────────────────────────────
    // Under the magnet the field is stronger, so the spikes there stand
    // taller and sharper than on the open sheet (scaled by the held mound).
    let moundInfluence = exp(-length(p.xz - moundPos) * 1.2) * moundStrength;
    h += pow(max(spikeField, 0.0), 1.75 + moundInfluence * 0.8) * (1.0 + moundInfluence * 0.7);

    // ── Idea 4: labyrinth troughs ───────────────────────────────────
    // Below the spike regime the same fluid forms a maze in the valleys.
    // Crests stay the pinched Voronoi spikes. Spike Density still sets
    // the pitch, through spike_scale.
    let maze = sin(pos.x * spike_scale * 1.6 + time * 0.4) * sin(pos.z * spike_scale * 1.25 - time * 0.25);
    let trough = 1.0 - smoothstep(0.2, 0.75, spikeField);
    h += maze * 0.18 * trough;

    // The held magnetic mound now comes from the relaxed mound state (Idea 6).
    let dist_to_mouse = length(p.xz - moundPos);
    h += exp(-dist_to_mouse * 2.0) * 1.5 * moundStrength;

    return (p.y - h) * 0.5;
}

fn get_normal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    );
    return normalize(n);
}

fn aoTap(p: vec3<f32>, n: vec3<f32>, h: f32) -> f32 {
    return clamp(map(p + n * h) / max(h * 0.5, 1e-4), 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(id.x) >= resolution.x || f32(id.y) >= resolution.y) { return; }
    let coord = vec2<i32>(id.xy);

    // ── Idea 6: viscous mound relaxation (reads C) ──────────────────
    // The carrier oil is viscous: pressing raises the mound over ~0.12 s,
    // releasing lets it slump back over ~0.6 s, and a dragged magnet pulls the
    // mound after it with a lag (tau 0.2 s). The state is uniform, so every
    // thread reads the one texel (0,0) and only that thread writes it back.
    // Generative present flips storage row 0 to the bottom, so the
    // pointer's vertical axis is 1 - zoom_config.z.
    let time = u.config.x;
    let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
    let targetPos = (mouse - 0.5) * 10.0;
    let pressed = select(0.0, 1.0, u.zoom_config.w > 0.5);
    var mStrength = pressed;
    var mPos = targetPos;
    let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    if (st.a <= -143.0 && st.a > -144.0) {
        let prevClock = fract((-143.0 - st.a) / 0.99) * 8.0;
        let dt = fract((time - prevClock) / 8.0) * 8.0;
        if (dt <= 0.5) {
            let prevS = clamp(st.r, 0.0, 1.0);
            let tau = select(0.6, 0.12, pressed > prevS);
            mStrength = mix(pressed, prevS, exp(-dt / tau));
            let prevPos = clamp(st.gb, vec2<f32>(-6.0), vec2<f32>(6.0));
            // A fresh press with no mound left starts where the magnet is.
            mPos = select(mix(targetPos, prevPos, exp(-dt / 0.2)), targetPos, prevS < 0.02);
        }
    }
    moundStrength = mStrength;
    moundPos = mPos;

    var uv = vec2<f32>(id.xy) / resolution;
    uv = uv * 2.0 - 1.0;
    uv.x *= resolution.x / max(resolution.y, 1.0);

    let ro = vec3<f32>(0.0, 3.0, -5.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var d0 = 0.0;
    var p = ro;
    var surfaced = false;

    for (var i = 0; i < MAX_STEPS; i = i + 1) {
        p = ro + rd * d0;
        let dS = map(p);
        d0 += dS;
        if (dS < SURF_DIST) {
            surfaced = true;
            break;
        }
        if (d0 > MAX_DIST) { break; }
    }

    var col = vec3<f32>(0.05, 0.05, 0.08);
    var fresnel = 0.0;
    var crest = 0.0;
    if (surfaced) {
        let n = get_normal(p);
        let light_dir = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let view_dir = normalize(ro - p);
        let half_vec = normalize(light_dir + view_dir);
        let diff = max(dot(n, light_dir), 0.0);
        let spec_power = u.zoom_params.z * 100.0 + 10.0;
        let spec = pow(max(dot(n, half_vec), 0.0), spec_power);
        fresnel = 1.0 - max(dot(n, view_dir), 0.0);
        let iridescence = 0.5 + 0.5 * cos(u.config.x + fresnel * 5.0 + vec3<f32>(0.0, 2.0, 4.0));
        let base_color = vec3<f32>(0.1, 0.1, 0.12);
        col = base_color * diff + iridescence * spec;

        // ── Idea 3: three-tap crevice AO (§12.2E) ───────────────────
        let ao = clamp(aoTap(p, n, 0.08) * 0.5 + aoTap(p, n, 0.22) * 0.3 + aoTap(p, n, 0.5) * 0.2, 0.0, 1.0);
        col *= ao;

        let subsurface = vec3<f32>(0.8, 0.3, 0.1) * fresnel * u.zoom_params.w * ao;
        col += subsurface;

        // ── Idea 5: tip transmission ────────────────────────────────
        // The pinched crest is thin. Light comes through it as orange,
        // scaled by Subsurface Intensity, beside the fresnel term above
        // (a tip seen from above is not a grazing angle).
        let tip = smoothstep(0.72, 0.98, p.y) * smoothstep(0.5, 0.92, n.y);
        col += vec3<f32>(0.9, 0.32, 0.06) * tip * u.zoom_params.w * 2.4;

        // ── Idea 2: crest glint ─────────────────────────────────────
        // p.y is the spike height at the hit. An upward normal alone
        // would also light the flat sheet, so the glint asks for both.
        crest = smoothstep(0.62, 0.98, p.y) * smoothstep(0.5, 0.9, n.y);
        col += vec3<f32>(0.85, 0.92, 1.0) * crest * spec * (0.35 + u.zoom_params.z);

        col = mix(col, vec3<f32>(0.05, 0.05, 0.08), 1.0 - exp(-0.02 * d0 * d0));
    }

    let coverage = select(0.0, 1.0, surfaced);
    let alpha = clamp(0.06 + coverage * (0.5 + fresnel * 0.35 + crest * 0.2), 0.0, 1.0);
    let mapped = aces(max(col, vec3<f32>(0.0)));
    let outCol = vec4<f32>(mapped, alpha);
    let depth = select(1.0, clamp(d0 / MAX_DIST, 0.0, 1.0), surfaced);
    textureStore(writeTexture, coord, outCol);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    if (id.x == 0u && id.y == 0u) {
        textureStore(dataTextureA, coord, vec4<f32>(mStrength, mPos, -143.0 - 0.99 * fract(time / 8.0)));
    } else {
        textureStore(dataTextureA, coord, outCol);
    }
}
