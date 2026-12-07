// ═══════════════════════════════════════════════════════════════════
//  Sentient Plasma-Silk Nebula Forge
//  Category: generative
//  Upgraded: 2026-10-10, 2026-11-21, 2026-12-06, 2026-12-07
//  Ideas: magnetized silk braid knots; forge-shell ion bloom fronts; fold-count ply (§12.2E); SDF curvature sheen (§12.2E); shuttle glint; filament striae; glow-discharge afterglow (C read: where the forge's core glow just dimmed, the ionised gas keeps glowing and recombines in real time); embedded protostars
//  A packing: A = state, not colour: (held glow emission G, frame clock = time mod 8 s, 0, tag -101.5); C reads it back.
//             writeTexture = ACES display RGBA (alpha = hit/glow/front coverage), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// Helper: 2D Rotation
fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Helper: Palette
fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    return a + b * cos(TAU * (c * t + d + u.zoom_params.w));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// SDF
fn map(p: vec3<f32>) -> vec2<f32> {
    var q = p;
    let time = u.config.x * u.zoom_params.y;

    if (u.zoom_config.w > 0.0) {
        let mouse_pos = vec2<f32>(u.zoom_config.y - 0.5, (1.0 - u.zoom_config.z) - 0.5) * 5.0;
        let dist = length(q.xy - mouse_pos);
        let pull = exp(-dist * 2.0);
        let qxy = q.xy - mouse_pos * pull;
        q = vec3<f32>(qxy, q.z);
    }

    let rot = rot2D(time * 0.3 + length(q) * 0.4);
    let qxz = q.xz * rot;
    q = vec3<f32>(qxz.x, q.y, qxz.y);

    var d = 100.0;
    var folds = 0.0;
    let density = u.zoom_params.x * 2.0 + 1.0;

    for (var i = 0; i < 4; i++) {
        let fi = f32(i);
        // ── Idea 1: fold-count ply (§12.2E) ──────────────────────────
        // The abs() below is already the silk fold. Count it; .y carries
        // the ply and .x stays the distance.
        let fx = select(0.0, 1.0, q.x < 0.0);
        let fy = select(0.0, 1.0, q.y < 0.0);
        let fz = select(0.0, 1.0, q.z < 0.0);
        folds = folds + fx + fy + fz;
        q = abs(q) - vec3<f32>(0.5) * density;
        let qr = q.xy * rot2D(time * 0.15 + fi);
        q = vec3<f32>(qr, q.z);
        let cyl = length(q.xy) - 0.06 * (fi + 1.0);
        d = min(d, cyl);
    }

    // Idea 1: braid-knot compressions where magnetized plasma filaments twist.
    let braidPhase = atan2(q.y, q.x) * 6.0 + q.z * 9.0 - time * 2.4;
    let braid = pow(max(sin(braidPhase), 0.0), 2.0);
    d -= braid * 0.022 * (0.45 + density * 0.35);

    let sphere = length(p) - 0.9;

    let k = 0.5;
    let h = clamp(0.5 + 0.5 * (sphere - d) / k, 0.0, 1.0);
    let d_res = mix(sphere, d, h) - k * h * (1.0 - h);
    return vec2<f32>(d_res, folds / 12.0);
}

// ── Idea 2: SDF curvature sheen (§12.2E) ────────────────────────────
// Mean curvature of the distance the march already uses. Threads bend
// harder than the forge shell, so the rim prefers the silk.
fn curvatureAt(p: vec3<f32>, d0: f32) -> f32 {
    let e = 0.012;
    let s = map(p + vec3<f32>(e, 0.0, 0.0)).x + map(p - vec3<f32>(e, 0.0, 0.0)).x
          + map(p + vec3<f32>(0.0, e, 0.0)).x + map(p - vec3<f32>(0.0, e, 0.0)).x
          + map(p + vec3<f32>(0.0, 0.0, e)).x + map(p - vec3<f32>(0.0, 0.0, e)).x;
    return (s - 6.0 * d0) / max(e * e, 1e-5);
}

fn get_normal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = vec2<f32>(u.config.z, u.config.w);
    let coords = vec2<i32>(id.xy);
    if (f32(coords.x) >= resolution.x || f32(coords.y) >= resolution.y) {
        return;
    }

    let uv = (vec2<f32>(id.xy) - 0.5 * resolution) / resolution.y;
    let time = u.config.x;

    // Audio reactivity
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    let audio_mod = bass * 0.5 + mids * 0.3 + treble * 0.2;

    var ro = vec3<f32>(0.0, 0.0, -3.5);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var t = 0.0;
    var d = 0.0;
    var glow = 0.0;
    var hit = false;
    var steps: i32 = 0;
    var p = vec3<f32>(0.0);
    var hitFolds = 0.0;

    for (var i = 0; i < 80; i++) {
        steps = i;
        p = ro + rd * t;
        let sd = map(p);
        d = sd.x;
        hitFolds = sd.y;

        // Add core glow
        glow += 0.05 / (0.05 + abs(d)) * u.zoom_params.z * (1.0 + audio_mod);

        if (d < 0.001) {
            hit = true;
            break;
        }
        if (t > 10.0) {
            break;
        }
        t += d * 0.8; // conservative stepping
    }

    // Base background
    var col = vec3<f32>(0.02, 0.0, 0.08);
    var out_n = vec3<f32>(0.0);

    if (hit) {
        let n = get_normal(p);
        out_n = n;
        let l = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, l), 0.0);

        // Ambient occlusion based on step count
        let ao = 1.0 - f32(steps) / 80.0;

        let pal_t = length(p) * 0.2 + f32(steps) * 0.01 + time * 0.1;
        let basePal = palette(pal_t);
        let ply = clamp(hitFolds, 0.0, 1.0);
        let objCol = mix(basePal, basePal * vec3<f32>(0.70, 0.86, 1.06), ply * 0.7);

        col = objCol * diff * ao;
        let kappa = curvatureAt(p, d);
        let bend = smoothstep(6.0, 28.0, abs(kappa));
        col = col + objCol * bend * 0.55;
        // ── Idea: shuttle glint ──
        // A bright band crosses the silk that the march already hit.
        let shuttle = exp(-abs(fract(p.y * 0.42 - time * 0.11) - 0.5) * 18.0);
        col = col + vec3<f32>(1.0, 0.96, 0.9) * shuttle * (0.22 + ply * 0.35);
        // ── Idea: filament striae ──
        // Longitudinal threads on the shading normal. No extra map() calls.
        let stria = pow(0.5 + 0.5 * sin(out_n.y * 22.0 + p.z * 10.0), 6.0);
        col = col + objCol * stria * 0.22;
    }

    // ── Idea 8: embedded protostars ─────────────────────────────────────
    // The nebula is a stellar nursery: sparse hashed star points behind the forge (miss pixels only),
    // faintly reddened by the dust and drowned where the core glow is strong. Fixed in screen space
    // (no per-frame salt), so they never twinkle-strobe.
    if (!hit) {
        let sc = floor(vec2<f32>(id.xy) / 3.0);
        let sh = fract(sin(dot(sc, vec2<f32>(127.1, 311.7))) * 43758.5453);
        let sOff = fract(sin(dot(sc, vec2<f32>(269.5, 183.3))) * 43758.5453);
        let inCell = vec2<f32>(id.xy) - sc * 3.0 - vec2<f32>(1.0 + sOff);
        let star = step(0.985, sh) * exp(-dot(inCell, inCell) * 1.2) * (0.6 + 0.4 * sOff);
        col += vec3<f32>(1.0, 0.78, 0.62) * star * 0.55 / (1.0 + glow * 0.6);
    }

    col += vec3<f32>(1.0, 0.4, 0.8) * glow * 0.1; // hot pink glow
    // Idea 2: expanding ion bloom fronts from the forge shell.
    let r = length(p);
    let frontCenter = 0.82 + 0.16 * sin(time * 0.75 + bass * 4.0);
    let ionFront = exp(-pow((r - frontCenter) * 6.0, 2.0));
    col += vec3<f32>(0.3, 0.8, 1.0) * ionFront * (0.16 + treble * 0.24);

    // Smooth bloom/tonemapping
    col = acesToneMap(max(col, vec3<f32>(0.0)) * 1.08);

    let depth = clamp(1.0 - t/10.0, 0.0, 1.0);
    let alpha = clamp(select(0.12, 0.62, hit) + glow * 0.025 + ionFront * 0.18, 0.0, 0.96);

    // ── Idea 7: glow-discharge afterglow (THE READ) ─────────────────────
    // The core glow is a glow discharge in the forge's gas. Where it just dimmed (a silk thread turned
    // away, the braid moved on, a bass swell ended) the ionised gas keeps glowing for a moment while it
    // recombines. The glow is volumetric and smooth across the frame, so a same-pixel hold has no edges
    // to smear. Held emission G lives in A (state, not colour) and decays in REAL time (dt from the frame
    // clock in A.g): G = max(G_now, G_prev * exp(-dt / 0.35 s)). Only the deficit G - G_now is drawn, a
    // cooler violet, after ACES, on writeTexture only. Zero C / another effect's C (tag outside (-102,-101])
    // / a stale clock read as G_prev = 0: frame 1 is HEAD, nothing latches. Gain < 1: bounded.
    let prevG = textureLoad(dataTextureC, coords, 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtG = fract((time - prevG.g) / 8.0) * 8.0;
    let gOk = prevG.a <= -101.0 && prevG.a > -102.0 && dtG > 0.0 && dtG <= 0.5;
    let gNow = 1.0 - exp(-glow * 0.12);
    let gHeld = max(gNow, select(0.0, clamp(prevG.r, 0.0, 1.0), gOk) * exp(-dtG / 0.35));
    let recomb = smoothstep(0.02, 0.25, gHeld - gNow);
    let shown = min(col + vec3<f32>(0.62, 0.38, 1.0) * recomb * 0.3, vec3<f32>(1.0));

    textureStore(writeTexture, coords, vec4<f32>(shown, alpha));
    textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, vec4<f32>(gHeld, clockNow, 0.0, -101.5));
}