// ═══════════════════════════════════════════════════════════════════
//  Harmonic Ferrofluid Kinetics
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-15, 2026-12-06, 2026-12-07
//  Ideas: Rosensweig tip pinch; crest glint; three-tap crevice AO; labyrinth troughs; tip transmission;
//         (2026-12-07) studio-strip reflection: the sheet is a black mirror, so it reflects a dim studio with one
//         softbox strip, weighted by a (1 - n.v)^4 reflectance and the AO; magnet lean and growth: under the held
//         pointer the spikes lean toward it and grow with the local field. Audio: bass is the field strength
//         (spike height and pinch), mids vibrate the pool into a hex Faraday pattern in the troughs, treble
//         tightens the gloss. RESCUES: the held mound lands where the pointer's ray meets the sheet (HEAD put it
//         as if the camera looked straight down); texel-centre uv
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const MAX_STEPS: i32 = 100;
const MAX_DIST: f32 = 50.0;
const SURF_DIST: f32 = 0.001;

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

// Set once per pixel in main(), read by map(): audio bands and the magnet (x, held, z in world space).
var<private> g_bass: f32;
var<private> g_mid: f32;
var<private> g_treb: f32;
var<private> g_magnet: vec3<f32>;

// ── Idea 6 (2026-12-07): studio-strip reflection ──────────────────────────────────────────────
// A ferrofluid surface is a black mirror: what you see on the spikes is the studio, not a Blinn spot.
// Dim horizon-to-zenith gradient plus one horizontal softbox strip at the light direction the shader
// already uses (1, 2, -1). The strip runs along the camera-facing flanks the way it does in photographs.
fn studioEnv(r: vec3<f32>) -> vec3<f32> {
    let sky = mix(vec3<f32>(0.020, 0.022, 0.032), vec3<f32>(0.10, 0.115, 0.16), smoothstep(-0.05, 0.7, r.y));
    let l0 = normalize(vec3<f32>(1.0, 2.0, -1.0));
    let tAxis = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), l0));
    let bAxis = cross(l0, tAxis);
    let along = dot(r, tAxis);
    let across = dot(r, bAxis);
    let facing = smoothstep(0.2, 0.8, dot(r, l0));
    let strip = (1.0 - smoothstep(0.08, 0.26, abs(across))) * (1.0 - smoothstep(0.30, 0.70, abs(along))) * facing;
    return sky + vec3<f32>(1.0, 0.97, 0.92) * strip * 2.4;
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

    // ── Idea 7 (2026-12-07): magnet lean and growth ─────────────────────────────────────────────
    // Under the HELD pointer (the magnet) spikes lean into it and grow with the local field. The cross-section
    // at height y is displaced toward the magnet in proportion to y, so the tips tilt while the feet stay put.
    // Hover alone changes nothing (held = 0), so the default picture is HEAD's. Held is uniform, so the
    // branch costs nothing per pixel.
    var fieldGain = 1.0;
    if (g_magnet.y > 0.5) {
        let toMag = g_magnet.xz - p.xz;
        let dMag = max(length(toMag), 1e-3);
        let field = exp(-dMag * dMag / 2.2);
        pos.x -= (toMag.x / dMag) * p.y * field * 0.2;
        pos.z -= (toMag.y / dMag) * p.y * field * 0.2;
        fieldGain = 1.0 + 0.35 * field;
    }

    var h = 0.0;
    let spike_scale = max(u.zoom_params.x * 5.0, 0.05);
    let spikes = voronoi(pos * spike_scale) * (2.0 / spike_scale);
    let spikeField = 1.0 - smoothstep(0.0, 0.5, spikes);
    // ── Idea 1: Rosensweig tip pinch ────────────────────────────────
    // The inverted Voronoi spike stays. A power above 1 drops the
    // shoulders and leaves the crest, which is how a real spike pinches.
    // Audio (bass) is the field strength B: a stronger field raises the spikes and pinches them harder.
    h += pow(max(spikeField, 0.0), 1.75 + 0.5 * g_bass) * (1.0 + 0.4 * g_bass) * fieldGain;

    // ── Idea 4: labyrinth troughs ───────────────────────────────────
    // Below the spike regime the same fluid forms a maze in the valleys.
    // Crests stay the pinched Voronoi spikes. Spike Density still sets
    // the pitch, through spike_scale.
    let maze = sin(pos.x * spike_scale * 1.6 + time * 0.4) * sin(pos.z * spike_scale * 1.25 - time * 0.25);
    let trough = 1.0 - smoothstep(0.2, 0.75, spikeField);
    h += maze * 0.18 * trough;

    // Audio (mids): the pool is vibrated. A Faraday standing pattern, three plane waves at 0 / 60 / 120
    // degrees (hex dimples), in the troughs only; the carrier is a fixed standing wave on absolute time and
    // mids set its amplitude (at most 0.05), so there is no phase jump. Silent = nothing is added.
    if (g_mid > 0.002) {
        let kf = 26.0;
        let fa = cos(kf * p.x);
        let fb = cos(kf * (-0.5 * p.x + 0.866 * p.z));
        let fc = cos(kf * (-0.5 * p.x - 0.866 * p.z));
        h += (fa + fb + fc) * (1.0 / 3.0) * 0.05 * g_mid * cos(time * 6.5) * trough;
    }

    // The held mound. Rescue (2026-12-07): its centre is g_magnet, where the pointer's own camera ray meets
    // the sheet (set in main). HEAD placed it at ((mx - 0.5) * 10, (1 - mz - 0.5) * 10), as if the camera
    // looked straight down: it landed near the horizon and never under the cursor. The pointer's vertical
    // axis is still 1 - zoom_config.z (generative present flips storage row 0 to the bottom).
    let dist_to_mouse = length(p.xz - g_magnet.xz);
    h += exp(-dist_to_mouse * 2.0) * 1.5 * g_magnet.y;

    return (p.y - h) * 0.5;
}

fn get_normal_e(p: vec3<f32>, eps: f32) -> vec3<f32> {
    let e = vec2<f32>(eps, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    );
    return normalize(n);
}

fn get_normal(p: vec3<f32>) -> vec3<f32> {
    return get_normal_e(p, 0.001);
}

fn aoTap(p: vec3<f32>, n: vec3<f32>, h: f32) -> f32 {
    return clamp(map(p + n * h) / max(h * 0.5, 1e-4), 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(id.x) >= resolution.x || f32(id.y) >= resolution.y) { return; }
    let coord = vec2<i32>(id.xy);

    // Rescue: texel-centre uv (HEAD used the texel corner).
    var uv = (vec2<f32>(id.xy) + vec2<f32>(0.5)) / resolution;
    uv = uv * 2.0 - 1.0;
    let aspect = resolution.x / max(resolution.y, 1.0);
    uv.x *= aspect;

    let ro = vec3<f32>(0.0, 3.0, -5.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    g_bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    g_mid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    g_treb = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    // The magnet. Rescue: cast the pointer's own camera ray (same projection as the pixels, pointer y is
    // 1 - zoom_config.z for the generative present) onto the sheet at y = 0.35 and put the mound there. The
    // horizontal reach is capped at 12 units, so a pointer above the horizon lands in the far field instead of
    // at infinity. Off-canvas (the app parks it at (-1,-1)) is no pointer.
    let rawPtr = u.zoom_config.yz;
    let hasPtr = all(rawPtr >= vec2<f32>(0.0)) && all(rawPtr <= vec2<f32>(1.0));
    let ptrNdc = vec2<f32>((rawPtr.x * 2.0 - 1.0) * aspect, (1.0 - rawPtr.y) * 2.0 - 1.0);
    let rdPtr = normalize(vec3<f32>(ptrNdc, 1.0));
    let tPtr = min((ro.y - 0.35) / max(-rdPtr.y, 1e-4), 12.0 / max(length(rdPtr.xz), 1e-3));
    let heldNow = select(0.0, 1.0, u.zoom_config.w > 0.5 && hasPtr);
    g_magnet = vec3<f32>(ro.x + rdPtr.x * tPtr, heldNow, ro.z + rdPtr.z * tPtr);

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
        // Audio (treble) tightens the gloss: light only, never geometry.
        let spec_power = (u.zoom_params.z * 100.0 + 10.0) * (1.0 + 0.6 * g_treb);
        let spec = pow(max(dot(n, half_vec), 0.0), spec_power);
        fresnel = 1.0 - max(dot(n, view_dir), 0.0);
        let iridescence = 0.5 + 0.5 * cos(u.config.x + fresnel * 5.0 + vec3<f32>(0.0, 2.0, 4.0));
        let base_color = vec3<f32>(0.1, 0.1, 0.12);
        col = base_color * diff + iridescence * spec;

        // ── Idea 6 (2026-12-07): studio-strip reflection ────────────────────────────────────────
        // The reflected view ray looks the studio up; (1 - n.v)^4 is the mirror's reflectance, so the
        // strip lives on the grazing flanks and the crests that face up stay dark. The AO below darkens it
        // in the crevices because the reflection is added before the AO multiply.
        // The mirror lookup takes a smoother normal (eps 0.012): HEAD's eps equals the march tolerance, so its
        // normal is noisy per pixel and a narrow strip turned that into single-pixel sparkle.
        let refl = reflect(rd, get_normal_e(p, 0.012));
        col += studioEnv(refl) * (0.22 + 0.38 * pow(clamp(fresnel, 0.0, 1.0), 4.0)) * 0.9;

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
        col += vec3<f32>(0.85, 0.92, 1.0) * crest * spec * (0.35 + u.zoom_params.z + 0.4 * g_treb);

        col = mix(col, vec3<f32>(0.05, 0.05, 0.08), 1.0 - exp(-0.02 * d0 * d0));
    }

    let coverage = select(0.0, 1.0, surfaced);
    let alpha = clamp(0.06 + coverage * (0.5 + fresnel * 0.35 + crest * 0.2), 0.0, 1.0);
    let mapped = aces(max(col, vec3<f32>(0.0)));
    let outCol = vec4<f32>(mapped, alpha);
    let depth = select(1.0, clamp(d0 / MAX_DIST, 0.0, 1.0), surfaced);
    textureStore(writeTexture, coord, outCol);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, outCol);
}
