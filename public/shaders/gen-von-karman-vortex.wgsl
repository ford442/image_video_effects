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
//  Upgraded: 2026-10-27, 2026-12-14, 2026-12-27
//  Ideas (2026-12-27): vortex pairing at half the shedding frequency with a
//         filament between merging eddies (mids); pressure lobes round the
//         cylinder (bass); slow wake meander (treble); dye port that sends a
//         packet down the streaklines (click). All four are zero in silence
//         with no click; shedding keeps its frequency.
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
#include "_gen_pointer.wgsl"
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

// Vorticity at q in the units of the tint below (1 = strong core).
fn omegaAt(q: vec2<f32>, dims: vec2<i32>, scale: f32) -> f32 {
    let p = vec2<i32>(floor(q));
    let o = vec2<i32>(2, 0);
    let dv = loadS(p + o, dims).y - loadS(p - o, dims).y;
    let du = loadS(p + o.yx, dims).x - loadS(p - o.yx, dims).x;
    return clamp((dv - du) * 0.25 * scale * 1.5, -1.0, 1.0);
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

    // ── Idea: vortex pairing, the bridge between two eddies ──────
    // The far wake is nudged at half the shedding frequency (advect pass).
    // Where two eddies of one sign close up, the strained fluid between
    // them is drawn as filaments in the colour of their row.
    let diam = 2.0 * ob.z;
    if (mids > 0.0 && pos.x > ob.x + diam * 4.0 && abs(pos.y - ob.y) < diam * 5.0) {
        let scale = ob.z / max(U, 1e-3);
        var ahead = vec2<f32>(0.0);
        var behind = vec2<f32>(0.0);
        for (var k: i32 = 1; k <= 7; k = k + 1) {
            let s = f32(k) * 0.32;
            let near = 0.34 * (1.0 - s * 0.3);
            let a = omegaAt(pos + vec2<f32>(s * diam, 0.0), dims, scale) * near;
            let b = omegaAt(pos - vec2<f32>(s * diam, 0.0), dims, scale) * near;
            ahead += max(vec2<f32>(a, -a), vec2<f32>(0.0));
            behind += max(vec2<f32>(b, -b), vec2<f32>(0.0));
        }
        let bridge = smoothstep(vec2<f32>(0.08), vec2<f32>(0.42), min(ahead, behind)) * (1.0 - core);
        // Filaments follow the labels; where they would be finer than the
        // pixel grid they melt into an even tint.
        let dl = vec2<f32>(loadS(pixel + vec2<i32>(1, 0), dims).w - loadS(pixel - vec2<i32>(1, 0), dims).w,
                           loadS(pixel + vec2<i32>(0, 1), dims).w - loadS(pixel - vec2<i32>(0, 1), dims).w) * 0.5;
        let fine = smoothstep(0.4, 0.16, length(dl) * 48.0);
        let fil = mix(0.25, exp(-abs(fract(label * 48.0) - 0.5) / 0.13), fine);
        let fade = smoothstep(4.0, 6.0, (pos.x - ob.x) / diam) * clamp(mids * 1.5, 0.0, 1.0);
        col += (vec3<f32>(1.0, 0.55, 0.3) * bridge.x + vec3<f32>(0.35, 0.6, 1.0) * bridge.y)
             * (0.1 + fil * 0.8) * fade;
    }

    // ── Idea: dye port ───────────────────────────────────────────
    // A click opens a port upstream at that height for about a second. The
    // packet keeps the label it entered with, so it follows the solved
    // streaklines to the cylinder and is folded into the street.
    let clicks = min(u32(u.config.y), 50u);
    let drift = (0.35 + u.zoom_params.x * 0.9) * (res.y / 256.0) * 60.0;
    for (var r: u32 = 0u; r < clicks; r = r + 1u) {
        let age = time - u.ripples[r].z;
        if (age <= 0.0 || age > 24.0) { continue; }
        let src = genRippleUv(r);
        let across = (label - src.y) / 0.016;
        let portX = clamp(min(src.x * res.x, ob.x - ob.z * 3.0), 0.0, res.x);
        let head = portX + drift * age;
        let tail = portX + drift * max(age - 1.1, 0.0);
        let soft = 13.0 * res.y / 288.0;
        let along = smoothstep(tail - soft, tail + soft, pos.x) * smoothstep(head + soft, head - soft, pos.x);
        let dye = exp(-across * across) * along * obstMask;
        col = mix(col, vec3<f32>(0.35, 0.32, 0.26) + streamline_color(src.y * 0.9 + 0.5, hueShift, 2.0) * 1.1,
                  clamp(dye, 0.0, 1.0) * 0.85);
        // The port itself, while it is open.
        let atPort = (pos - vec2<f32>(portX, src.y * res.y)) * 288.0 / res.y;
        col += vec3<f32>(1.0, 0.9, 0.7) * exp(-dot(atPort, atPort) / 14.0) * smoothstep(1.3, 0.9, age);
    }

    // Boundary-layer skin on the cylinder (HEAD idea).
    let skin = exp(-abs(dOb) * 0.35);
    col += vec3<f32>(0.72, 0.86, 1.0) * skin * (0.35 + u.zoom_params.x * 0.3);

    // ── Idea: pressure lobes ─────────────────────────────────────
    // The solved surface pressure as the textbook polar plot: how far a
    // lobe stands out is |Cp| = |p| / (U^2 / 2). Warm where the stream
    // stops on the nose, cool where the shoulders are sucked outward.
    if (bass > 0.0 && dOb > 0.0 && dOb < ob.z * 2.2) {
        let dir = (pos - ob.xy) / max(length(pos - ob.xy), 1e-3);
        let turn = vec2<f32>(-dir.y, dir.x) * 0.16;
        let rs = ob.z + 2.5;
        let p0 = loadS(vec2<i32>(floor(ob.xy + dir * rs)), dims).z;
        let p1 = loadS(vec2<i32>(floor(ob.xy + (dir + turn) * rs)), dims).z;
        let p2 = loadS(vec2<i32>(floor(ob.xy + (dir - turn) * rs)), dims).z;
        let cp = clamp((p0 * 2.0 + p1 + p2) * 0.25 / max(0.5 * U * U, 1e-4), -1.8, 1.2);
        let reach = abs(cp) * ob.z * 1.05;
        let unit = max(1.0, res.y / 420.0);
        let inside = smoothstep(unit, -unit, dOb - reach);
        let edge = exp(-abs(dOb - reach) / (unit * 0.9)) * smoothstep(0.08, 0.25, abs(cp));
        let spokes = smoothstep(0.75, 1.0, abs(cos(atan2(dir.y, dir.x) * 12.0)));
        let tint = select(vec3<f32>(0.25, 0.62, 1.0), vec3<f32>(1.0, 0.5, 0.22), cp > 0.0);
        let amt = clamp(bass * 1.5, 0.0, 1.0);
        col = col * (1.0 - inside * 0.45 * amt);
        col += tint * (inside * (0.16 + spokes * 0.3) + edge * 0.9) * amt;
    }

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
