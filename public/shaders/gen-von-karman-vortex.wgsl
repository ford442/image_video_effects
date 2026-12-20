// ═══════════════════════════════════════════════════════════════════
//  Von Kármán Vortex Street — Phase B Audio-Reactive Upgrade
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba, curl-noise,
//            domain-warp, analytic-velocity, temporal-feedback,
//            chromatic-aberration, aces-tone-map, semantic-alpha
//  Complexity: Medium
//  Description: Analytic point-vortex street with divergence-free
//    curl-noise perturbation and fBM domain warping. Velocity is
//    computed analytically from the vortex model rather than by
//    finite differences. Envelope-smoothed bass drives shedding speed
//    and brightness pulses; mids morph separation and color cycling;
//    treble adds high-frequency sparkle. Mouse positions the obstacle.
// ═══════════════════════════════════════════════════════════════════
//  Upgraded: 2026-10-27, 2026-12-14
//  Ideas (2026-12-14, multipass): solved wake — the street now sheds from a
//         real incompressible flow past the cylinder; inflow-label
//         streaklines; Strouhal lock-in heave on bass; signed-vorticity
//         row tint
//  Ideas (earlier): traveling streamline dye packets; obstacle shear-layer ribbons
//  Graph: advect (…-advect) -> pressure (…-pressure, repeat 16) -> this pass
//  A packing: raw (vel.x, vel.y px/frame, pressure, inflow label); ACES on
//             writeTexture only
//  zoom_params: x=flow_speed, y=vortex_separation, z=vortex_spacing, w=hue

#include "_prelude.wgsl"
// zoom_params: x=speed, y=separation, z=spacing, w=hue

const PI: f32      = 3.14159265359;
const TAU: f32     = 6.28318530718;
const INV_TAU: f32 = 0.15915494309;
const N_VTX: i32   = 10;
const CORE_R: f32  = 0.04;

// ── Hash & noise library ──────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var s = 0.0; var a = 0.5; var f = 1.0;
    for (var i = 0; i < oct; i = i + 1) {
        s += a * valueNoise(p * f);
        f *= 2.0;
        a *= 0.5;
    }
    return s;
}

// ── Color utilities ───────────────────────────────────────────────
fn luma(rgb: vec3<f32>) -> f32 {
    return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn streamline_color(t: f32, hueShift: f32, speed: f32) -> vec3<f32> {
    let h = fract(t + hueShift);
    let a = vec3<f32>(0.55, 0.55, 0.55);
    let b = vec3<f32>(0.45, 0.45, 0.45);
    let c = vec3<f32>(1.00, 1.00, 1.00);
    let d = vec3<f32>(0.00, 0.33, 0.67);
    let base = clamp(a + b * cos(TAU * (c * h + d)), vec3<f32>(0.0), vec3<f32>(1.0));
    return base * (0.6 + 0.4 * clamp(speed * 0.5, 0.0, 1.0));
}

fn loadS(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
    return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

fn obstacle(res: vec2<f32>) -> vec3<f32> {
    let m = u.zoom_config.yz;
    let onCanvas = all(m >= vec2<f32>(0.0)) && all(m <= vec2<f32>(1.0));
    let c = select(vec2<f32>(0.22, 0.5), vec2<f32>(m.x, 1.0 - m.y), onCanvas);
    let r = (0.035 + u.zoom_params.y * 0.035) * res.y;
    return vec3<f32>(c * res, r);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let pixel = vec2<i32>(gid.xy);
    let res   = u.config.zw;
    let dims  = vec2<i32>(res);
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

    let pos    = vec2<f32>(gid.xy) + 0.5;
    let uv01   = pos / res;
    let time   = u.config.x;
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let depth  = textureLoad(readDepthTexture, pixel, 0).r;
    let hueShift = fract(u.zoom_params.w + time * 0.02 * mids);
    let U = (0.35 + u.zoom_params.x * 0.9) * (res.y / 256.0) * (1.0 + bass * 0.5);

    // ── Projection ────────────────────────────────────────────────
    let c  = loadS(pixel, dims);
    let pE = loadS(pixel + vec2<i32>(1, 0), dims).z;
    let pW = loadS(pixel - vec2<i32>(1, 0), dims).z;
    let pN = loadS(pixel + vec2<i32>(0, 1), dims).z;
    let pS = loadS(pixel - vec2<i32>(0, 1), dims).z;
    let ob = obstacle(res);
    let dOb = length(pos - ob.xy) - ob.z;
    let vel = select(c.xy - vec2<f32>(pE - pW, pN - pS) * 0.5, c.xy, dOb < 0.0);
    textureStore(dataTextureA, pixel, vec4<f32>(vel, c.z * 0.995, c.w));

    // Vorticity (1/frame) from the advected field.
    let vE = loadS(pixel + vec2<i32>(1, 0), dims).xy;
    let vW = loadS(pixel - vec2<i32>(1, 0), dims).xy;
    let vN = loadS(pixel + vec2<i32>(0, 1), dims).xy;
    let vS = loadS(pixel - vec2<i32>(0, 1), dims).xy;
    let omega = ((vE.y - vW.y) - (vN.x - vS.x)) * 0.5 / max(U / ob.z, 1e-3);
    let spd = length(vel) / max(U, 1e-3);

    // ── Idea: inflow-label streaklines ───────────────────────────
    // Each parcel carries the height it entered at, so these lines are
    // true streaklines: straight upstream, rolled into the street downstream.
    let label = c.w;
    let nLines = 18.0 + treble * 8.0;
    let lineGlow = exp(-abs(fract(label * nLines) - 0.5) / (0.06 + 0.05 * mids));
    let obstMask = smoothstep(-1.0, 2.0, dOb);
    var col = streamline_color(label * 0.9 + spd * 0.05, hueShift, spd * 2.0) * lineGlow * obstMask;

    // ── Idea: signed-vorticity row tint ──────────────────────────
    // Clockwise cores (one row) run warm, counter-clockwise (other row) cool.
    let w = clamp(omega * 1.5, -1.0, 1.0);
    let core = smoothstep(0.15, 0.8, abs(w));
    let rowTint = mix(vec3<f32>(0.35, 0.6, 1.0), vec3<f32>(1.0, 0.55, 0.3), step(0.0, w));
    col = col * (1.0 - core * 0.3) + rowTint * core * (0.35 + bass * 0.4);

    // Boundary-layer skin on the cylinder (HEAD idea).
    let skin = exp(-abs(dOb) * 0.35);
    col += vec3<f32>(0.72, 0.86, 1.0) * skin * (0.35 + u.zoom_params.x * 0.3);

    // Speed halo and treble sparkle along fast streamlines (HEAD).
    let speedHalo = clamp((spd - 1.0) * 0.6, 0.0, 1.0);
    col += vec3<f32>(speedHalo * 0.12 * (1.0 + bass));
    let sparkle = hash21(uv01 * 1000.0 + time * 30.0) * treble * speedHalo * 0.5;
    col += vec3<f32>(sparkle);

    // Rescue: HEAD fed ACES display colour back through A, which piled up
    // to a grey wash. A now holds the raw flow; tone map only for display.
    col = acesToneMap(max(col, vec3<f32>(0.0)) * 1.15);
    let alpha = clamp(luma(col) * 1.4 + speedHalo * 0.2 + bass * 0.06, 0.0, 0.95)
                * (0.75 + depth * 0.25);
    textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
