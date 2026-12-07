// ═══════════════════════════════════════════════════════════════════
//  Celestial Yggdrasil-Matrix
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-25, 2026-12-06, 2026-12-07
//  Ideas: golden-angle branch buds; counterflowing sap; xylem growth rings; mycorrhizal node halos; bark furrows; dry heartwood; bark lenticels; lichen on dry bark; sap phosphorescence (C read: a vessel the sap pulse just left keeps glowing and fades in real time, cyan behind the rising pulse, amber behind the falling one; same-surface gate); amber resin beads weeping from the bark furrows
//  A packing: A = state, not colour: (held rising sap U, held falling sap D, frame clock = time mod 8 s, -93 - 0.99*hitDist/20);
//             a miss stores (0, 0, clock, -93.999). C reads it back. writeTexture = ACES display RGBA (body alpha), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Branch Complexity, y=Plasma Flow, z=Gravity Warp, w=Glow Intensity

// --- Helper Functions ---
fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Smooth min
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}

// KIFS Fractal
fn map(p: vec3<f32>) -> f32 {
    var q = p;
    // Apply mouse gravity warp
    let mouse_world = (u.zoom_config.yz * 2.0 - vec2<f32>(1.0)) * 3.0;
    let mouse_delta = q.xy - mouse_world;
    let mouse_dist = length(mouse_delta);
    let safe_gravity_dir = select(vec2<f32>(0.0), mouse_delta / max(mouse_dist, 0.001), mouse_dist > 0.001);
    let gravity_xy = q.xy - safe_gravity_dir * exp(-mouse_dist * 0.7) * u.zoom_params.z * 0.55;
    q = vec3<f32>(gravity_xy, q.z);

    let branch_complexity = u.zoom_params.x;
    var d = length(q) - 1.0; // Base sphere

    // KIFS Iteration
    var scale = 1.0;
    let iterations = u32(round(mix(2.0, 7.0, clamp(branch_complexity, 0.0, 1.0))));
    for (var i = 0u; i < iterations; i = i + 1u) {
        q = abs(q) - vec3<f32>(0.5, 1.0, 0.5) * scale;
        let ry = rot(u.config.x * 0.1 + f32(i) * 0.5);
        let rx = rot(u.config.x * 0.15 + f32(i) * 0.3);
        let rz = rot(u.config.x * 0.2 + f32(i) * 0.4);

        let q_yz = ry * q.yz; q.y = q_yz.x; q.z = q_yz.y;
        let q_xz = rx * q.xz; q.x = q_xz.x; q.z = q_xz.y;
        let q_xy = rz * q.xy; q.x = q_xy.x; q.y = q_xy.y;

        scale *= 0.5;
    }

    // Twist trunk
    let angle = q.y * 2.0;
    let r_twist = rot(angle);
    let q_xz_twist = r_twist * q.xz;
    q.x = q_xz_twist.x;
    q.z = q_xz_twist.y;

    let cyl = length(q.xz) - 0.1 * scale;
    d = smin(d, cyl, 0.5 * scale);

    return d;
}

// Raymarching
fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> f32 {
    var dO = 0.0;
    for(var i=0; i<64; i++) {
        let p = ro + rd * dO;
        let dS = map(p);
        dO += dS;
        if(dO > 100.0 || abs(dS) < 0.001) { break; }
    }
    return dO;
}


fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let coords = vec2<i32>(id.xy);
    let res = vec2<f32>(u.config.z, u.config.w);
    if (coords.x >= i32(res.x) || coords.y >= i32(res.y)) { return; }

    let uv = (vec2<f32>(coords) - 0.5 * res) / res.y;

    // Audio reactivity: bass pulses plasma cores, treble animates the leaf swarm
    let audio = plasmaBuffer[0].xyz;
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    var ro = vec3<f32>(0.0, 0.0, -5.0);
    var rd = normalize(vec3<f32>(uv, 1.0));

    // Camera rotation
    let r_cam = rot(u.config.x * 0.1);
    let ro_xz = r_cam * ro.xz; ro.x = ro_xz.x; ro.z = ro_xz.y;
    let rd_xz = r_cam * rd.xz; rd.x = rd_xz.x; rd.z = rd_xz.y;

    let d = raymarch(ro, rd);

    var col = vec3<f32>(0.0);
    let hit = d < 100.0;
    var bodyLum = 0.0;
    var sapUpNow = 0.0;    // Idea 9: this frame's rising / falling sap pulse at the hit
    var sapDownNow = 0.0;

    // Plasma & Glow
    if(hit) {
        let p = ro + rd * d;
        let dist = length(p);

        // Rescue: Plasma Flow multiplied absolute time. At the default 0.5 the
        // rate matches HEAD (time * 1). The slider now offsets phase.
        let flowPhase = u.config.x + (u.zoom_params.y - 0.5) * 2.2;
        let flow = sin(p.y * 5.0 - flowPhase) * 0.5 + 0.5;

        // Audio reactive pulse (bass drives the plasma core glow)
        let audioPulse = bass * 5.0 * exp(-dist * 0.5);

        // Existing plasma flow and glow.
        let baseColor = vec3<f32>(0.2, 0.5, 1.0) * flow;
        let highlight = vec3<f32>(1.0, 0.8, 0.2) * audioPulse;
        col = (baseColor + highlight) * u.zoom_params.w;

        // Idea 1: golden-angle branch buds lock to branch-scale intervals.
        let branch_angle = atan2(p.z, p.x);
        let golden_phase = fract(p.y * 0.61803399 + branch_angle / 6.2831853);
        let bud = pow(1.0 - clamp(abs(golden_phase - 0.5) * 12.0, 0.0, 1.0), 4.0);
        let bud_shell = exp(-abs(length(p.xz) - (0.28 + 0.1 * sin(p.y * 2.4))) * 18.0);
        let bud_light = bud * bud_shell * (0.35 + treble * 0.25);
        col += vec3<f32>(0.9, 0.35, 1.0) * bud_light * u.zoom_params.w;

        // Idea 2: paired sap pulses counterflow through the twisted vascular path.
        let vascular_phase = p.y * 7.0 + branch_angle * 2.0;
        let sapClock = u.config.x + (u.zoom_params.y - 0.5) * 1.5;
        let sap_up = pow(0.5 + 0.5 * sin(vascular_phase - sapClock * 2.7), 10.0);
        let sap_down = pow(0.5 + 0.5 * sin(vascular_phase + sapClock * 2.0 + 2.2), 12.0);
        col += (vec3<f32>(0.05, 0.8, 1.0) * sap_up + vec3<f32>(1.0, 0.55, 0.08) * sap_down) *
            (0.12 + mids * 0.12) * u.zoom_params.w;
        sapUpNow = sap_up;
        sapDownNow = sap_down;

        // Idea 3: anisotropic xylem growth rings riding the trunk twist.
        let ring = 0.5 + 0.5 * sin(length(p.xz) * 28.0 - p.y * 4.0 + branch_angle * 2.0);
        col *= 0.88 + 0.26 * ring;

        // ── Idea: bark furrows — longitudinal cracks cutting the rings ──
        let furrow = pow(abs(sin(branch_angle * 8.0 + p.y * 2.5)), 10.0);
        col *= 1.0 - furrow * 0.34;

        // ── Idea: heartwood — low plasma flow is dry bark, not dim glow ──
        let dry = 1.0 - flow;
        col = mix(col, col * vec3<f32>(0.55, 0.40, 0.26) + vec3<f32>(0.07, 0.04, 0.02) * u.zoom_params.w, dry * 0.42);

        // ── Idea: bark lenticels. Short horizontal pores between the furrows.
        // A collar in the SDF tripled the march, so the swelling lives here as pores instead.
        let poreY = abs(fract(p.y * 5.0) - 0.5);
        let poreA = abs(fract(branch_angle * 3.0) - 0.5);
        let lenticel = (1.0 - smoothstep(0.06, 0.16, poreY)) * (1.0 - smoothstep(0.08, 0.2, poreA)) * (1.0 - furrow);
        col += vec3<f32>(0.85, 0.72, 0.48) * lenticel * (0.35 + dry * 0.5) * u.zoom_params.w;

        // ── Idea: lichen on dry bark. Wet sapwood stays clean; furrows stay bare.
        let lichenN = fract(sin(dot(floor(p * 7.0), vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
        let lichen = step(0.78, lichenN) * dry * (1.0 - furrow);
        col = mix(col, col * 0.45 + vec3<f32>(0.25, 0.42, 0.16) * u.zoom_params.w, lichen * 0.8);

        // ── Idea 10: amber resin beads. Resin weeps out of the bark furrows and beads up: one hashed
        // bead per furrow cell (8 furrows round, 4 per unit height), only inside the furrow, with a
        // small specular spark on its upper side.
        let resinCell = floor(vec2<f32>((branch_angle * 8.0 + p.y * 2.5) / 3.14159265, p.y * 4.0));
        let resinH = fract(sin(dot(resinCell, vec2<f32>(41.7, 289.1))) * 43758.5453);
        let resinC = vec2<f32>(fract(resinH * 7.3) * 0.4 + 0.3, fract(resinH * 13.1) * 0.6 + 0.2);
        let resinF = fract(vec2<f32>((branch_angle * 8.0 + p.y * 2.5) / 3.14159265, p.y * 4.0));
        let resinR = length((resinF - resinC) * vec2<f32>(1.0, 0.6));
        let bead = step(0.7, resinH) * (1.0 - smoothstep(0.12, 0.2, resinR)) * smoothstep(0.3, 0.6, furrow);
        let beadSpark = (1.0 - smoothstep(0.0, 0.05, length(resinF - resinC - vec2<f32>(0.0, 0.07)))) * bead;
        col = mix(col, vec3<f32>(0.95, 0.5, 0.08) * (0.5 + 0.5 * flow) * u.zoom_params.w, bead * 0.75);
        col += vec3<f32>(1.0, 0.9, 0.7) * beadSpark * 0.8 * u.zoom_params.w;

        // Idea 4: mycorrhizal node halos around branch-junction shells.
        let node_shell = exp(-abs(length(p.xz) - (0.22 + 0.06 * cos(p.y * 2.2))) * 20.0);
        let node_phase = pow(max(cos(p.y * 3.2 + branch_angle * 5.0), 0.0), 8.0);
        let node_glow = node_shell * node_phase * (0.22 + bass * 0.2);
        col += vec3<f32>(0.22, 1.0, 0.55) * node_glow * u.zoom_params.w;

        // Simple ambient occlusion / depth darkening
        col *= exp(-d * 0.2);
        bodyLum = clamp(flow * 0.45 + audioPulse + bud_light * 0.35 + (sap_up + sap_down) * 0.12 + node_glow * 0.3, 0.0, 1.0);
    } else {
        // Deep cosmic void background
        let bg = vec3<f32>(0.01, 0.0, 0.05) + vec3<f32>(0.1, 0.0, 0.2) * (uv.y * 0.5 + 0.5);
        col = bg;
    }

    // Orbiting particle leaves swarming with mouse (treble animates the swarm)
    let mouse = (u.zoom_config.yz - vec2<f32>(0.5)) * vec2<f32>(res.x / res.y, 1.0);
    let m_dist = length(uv - mouse);
    let swarm = smoothstep(0.5, 0.0, m_dist) * treble;

    // Add some noise based stars (branchless)
    let hash = fract(sin(dot(uv, vec2<f32>(12.9898, 78.233))) * 43758.5453);
    let starHit = step(0.99, hash);
    col += vec3<f32>(1.0) * swarm * 2.0 * starHit;

    // Alpha: tree body luminance + swarming leaves over the void, never flat 1.0
    let alpha = clamp(select(0.0, 0.3, hit) + bodyLum * 0.6 + swarm * starHit, 0.0, 1.0);
    let out = vec4<f32>(acesToneMap(max(col, vec3<f32>(0.0))), alpha);

    // ── Idea 9: sap phosphorescence (THE READ) ───────────────────────────
    // The sap is luminous plasma: a vessel a pulse has just left keeps glowing and fades. Last frame's
    // held pulses come from C at this texel; they are kept only on the SAME surface (hit distance stored
    // in the A.a band, |d - d_prev| < 3%), so the orbiting camera and the turning branches never drag
    // glow across a silhouette. U = max(up, U_prev x k), D likewise, k = exp(-dt / 0.35 s) from the frame
    // clock in A.b: real time, any frame rate. Only the deficits glow (cyan behind the rising pulse,
    // amber behind the falling one), after ACES, on writeTexture only; A keeps no colour. Zero C, another
    // effect's C (tag outside (-94,-93]), a stale clock or another surface: no glow, no fade-in.
    let prevSap = textureLoad(dataTextureC, coords, 0);
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    let dtSap = fract((u.config.x - prevSap.b) / 8.0) * 8.0;
    let dPrev = clamp((-93.0 - prevSap.a) / 0.99, 0.0, 1.0) * 20.0;
    let sapOk = hit && prevSap.a <= -93.0 && prevSap.a > -94.0 && dtSap <= 0.5 && abs(d - dPrev) < 0.03 * d;
    let kSap = select(0.0, exp(-dtSap / 0.35), sapOk);
    let heldUp = max(sapUpNow, clamp(prevSap.r, 0.0, 1.0) * kSap);
    let heldDown = max(sapDownNow, clamp(prevSap.g, 0.0, 1.0) * kSap);
    let sapGlow = (vec3<f32>(0.1, 0.85, 1.0) * (heldUp - sapUpNow) + vec3<f32>(1.0, 0.6, 0.12) * (heldDown - sapDownNow))
                  * (0.35 + mids * 0.3) * u.zoom_params.w;
    let shown = vec4<f32>(min(out.rgb + sapGlow, vec3<f32>(1.0)), out.a);

    // Depth: raymarch hit distance (near = closer)
    let depth = select(0.0, clamp(1.0 - d / 100.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coords, shown);
    textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
    let aTag = select(-93.999, -93.0 - 0.99 * clamp(d / 20.0, 0.0, 1.0), hit);
    textureStore(dataTextureA, coords, vec4<f32>(select(0.0, heldUp, hit), select(0.0, heldDown, hit), clockNow, aTag));
}
