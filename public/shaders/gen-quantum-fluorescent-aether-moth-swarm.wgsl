// ----------------------------------------------------------------
// Quantum-Fluorescent Aether-Moth Swarm
// Category: generative
// Features: swarm-field, curl-flow, temporal-feedback (textureLoad),
//           hdr-feedback, aces-tone-map, semantic-alpha, generated-depth,
//           audio-reactive, interactive-mouse
// Optimizer pass (Batch 37): 18-tap 3D curlNoise replaced by a 4-tap
//           curl of a scalar potential (~4.5x noise-eval reduction),
//           dead-code removal, named constants, HDR feedback chain,
//           fixed mouse/audio uniform truth, clamped advection fetch.
//  Upgraded: 2026-10-19, 2026-12-14
//  Ideas: wingbeat flutter + cyan/magenta wing sheen; flight-aligned wing smear;
//         lantern orbit around the mouse; idle roost mandala (audio-free);
//         ocellus eyespots in each wing blob; shed wing-scale dust carried by the trail;
//         wisp lantern (a drifting moon-lamp the swarm circles when nobody holds the lantern);
//         click flush (a click startles a ring of moths outward, flinging the trail); heading dichroism (wing colour turns with flight direction)
//  A packing: raw HDR RGB + semantic alpha (C read back as HDR trail; ACES on writeTexture only)
//  Rescue (2026-12-14): the pointer was mirrored in y: uv.y is up on screen (storage row 0 is the screen bottom) but the pointer y is top-down, so the lantern
//       and the scatter sat at the mirror image of the cursor; the lantern is at 1 - 2 y now.
// ----------------------------------------------------------------
#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// ── Named field constants ───────────────────────────────────────
const FIELD_SCALE: f32 = 3.0;      // flow-field domain scale
const FLOW_DRIFT: f32 = 0.5;       // temporal drift of the flow domain
const CURL_EPS: f32 = 0.12;        // finite-difference step for curl
const SPAWN_FREQ: f32 = 20.0;      // moth spawn field frequency
const SPAWN_LO: f32 = 0.7;         // spawn threshold low
const SPAWN_HI: f32 = 0.9;         // spawn threshold high
const TRAIL_DECAY: f32 = 0.92;     // advected trail persistence
const ADVECT_SCALE: f32 = 0.02;    // trail advection step
const MOUSE_FORCE: f32 = 0.05;     // gravity-node strength
const MOUSE_SOFT: f32 = 0.1;       // force softening (1/(d²+soft))
const SCATTER_PUSH: f32 = -2.5;    // repulsion on mouse-down
const MANDALA_RINGS: f32 = 20.0;
const MANDALA_ARMS: f32 = 8.0;
const HDR_CEIL: f32 = 6.0;         // keep HDR feedback bounded
const WING_RATE: f32 = 11.0;       // [idea 1] wingbeat angular rate (rad/s)
const SMEAR_MAX: f32 = 1.6;        // [idea 2] extra streak stretch along heading at full speed
const ORBIT_SWIRL: f32 = 1.6;      // [idea 3] tangential / radial force ratio around the lantern
const LURE_RADIUS: f32 = 4.0;      // [idea 3] lure falloff (1/radius²-ish, uv² units)
const ROOST_RATE: f32 = 0.4;       // [idea 4] idle mandala breathing rate (rad/s, ~16 s period)
const ROOST_SPIN: f32 = 0.12;      // [idea 4] mandala arm rotation (rad/s)
const EYE_FREQ: f32 = 48.0;        // [idea 5] ocellus ring frequency in spawn-noise units
const DUST_RATE: f32 = 0.035;      // [idea 6] wing-scale shedding probability per frame at full spawn
const WISP_FORCE: f32 = 0.03;      // [idea 7] wisp lantern pull (the pointer lantern is MOUSE_FORCE 0.05)
const FLUSH_SPEED: f32 = 1.3;      // [idea 8] click flush ring speed (uv units per second)

// ── 3D simplex noise (canonical Ashima form) ────────────────────
fn mod289(x: vec3<f32>) -> vec3<f32> {
    return x - floor(x * (1.0 / 289.0)) * 289.0;
}
fn mod289_4(x: vec4<f32>) -> vec4<f32> {
    return x - floor(x * (1.0 / 289.0)) * 289.0;
}
fn permute(x: vec4<f32>) -> vec4<f32> {
    return mod289_4(((x * 34.0) + 1.0) * x);
}
fn taylorInvSqrt(r: vec4<f32>) -> vec4<f32> {
    return 1.79284291400159 - 0.85373472095314 * r;
}

fn snoise(v: vec3<f32>) -> f32 {
    let C = vec2<f32>(1.0/6.0, 1.0/3.0);
    let D = vec4<f32>(0.0, 0.5, 1.0, 2.0);

    var i = floor(v + dot(v, vec3<f32>(C.y)));
    var x0 = v - i + dot(i, vec3<f32>(C.x));

    var g = step(x0.yzx, x0.xyz);
    var l = 1.0 - g;
    var i1 = min(g.xyz, l.zxy);
    var i2 = max(g.xyz, l.zxy);

    var x1 = x0 - i1 + vec3<f32>(C.x);
    var x2 = x0 - i2 + vec3<f32>(C.y);
    var x3 = x0 - 0.5;

    i = mod289(i);
    var p = permute(permute(permute(
                i.z + vec4<f32>(0.0, i1.z, i2.z, 1.0))
            + i.y + vec4<f32>(0.0, i1.y, i2.y, 1.0))
        + i.x + vec4<f32>(0.0, i1.x, i2.x, 1.0));

    var n_ = 0.142857142857;
    var ns = n_ * D.wyz - D.xzx;

    var j = p - 49.0 * floor(p * ns.z * ns.z);

    var x_ = floor(j * ns.z);
    var y_ = floor(j - 7.0 * x_);

    var x = x_ * ns.x + ns.yyyy;
    var y = y_ * ns.x + ns.yyyy;
    var h = 1.0 - abs(x) - abs(y);

    var b0 = vec4<f32>(x.xy, y.xy);
    var b1 = vec4<f32>(x.zw, y.zw);

    var s0 = floor(b0) * 2.0 + 1.0;
    var s1 = floor(b1) * 2.0 + 1.0;
    var sh = -step(h, vec4<f32>(0.0));

    var a0 = b0.xzyw + s0.xzyw * sh.xxyy;
    var a1 = b1.xzyw + s1.xzyw * sh.zzww;

    var p0 = vec3<f32>(a0.xy, h.x);
    var p1 = vec3<f32>(a0.zw, h.y);
    var p2 = vec3<f32>(a1.xy, h.z);
    var p3 = vec3<f32>(a1.zw, h.w);

    var norm = taylorInvSqrt(vec4<f32>(dot(p0, p0), dot(p1, p1), dot(p2, p2), dot(p3, p3)));
    p0 = p0 * norm.x;
    p1 = p1 * norm.y;
    p2 = p2 * norm.z;
    p3 = p3 * norm.w;

    var m = max(0.6 - vec4<f32>(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), vec4<f32>(0.0));
    m = m * m;
    return 42.0 * dot(m * m, vec4<f32>(dot(p0, x0), dot(p1, x1), dot(p2, x2), dot(p3, x3)));
}

// ── Cheap divergence-free 2D flow: curl of a scalar potential ───
// 4 snoise taps instead of the old 18-tap 3D curlNoise (6 × snoiseVec3).
fn curl2(p: vec3<f32>) -> vec2<f32> {
    let dx = vec3<f32>(CURL_EPS, 0.0, 0.0);
    let dy = vec3<f32>(0.0, CURL_EPS, 0.0);
    let dndx = (snoise(p + dx) - snoise(p - dx)) / (2.0 * CURL_EPS);
    let dndy = (snoise(p + dy) - snoise(p - dy)) / (2.0 * CURL_EPS);
    return vec2<f32>(dndy, -dndx); // perpendicular gradient = divergence-free
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn luma(rgb: vec3<f32>) -> f32 {
    return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let res   = vec2<f32>(u.config.zw);
    // bounds guard — mandatory
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

    let aspect = vec2<f32>(res.x / res.y, 1.0);
    let uv = (vec2<f32>(pixel) / res) * 2.0 - vec2<f32>(1.0);
    let uv_scaled = uv * aspect;

    let time = u.config.x;

    // Audio — ONLY plasmaBuffer[0].xyz + guarded FFT bins 1–8
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    var fft = 0.0;
    if (arrayLength(&extraBuffer) > 13u) {
        for (var k = 1u; k <= 8u; k = k + 1u) {
            fft += extraBuffer[4u + k];
        }
        fft *= 0.125;
    }

    // Mouse: zoom_config.yz is 0-1 uv with y = 0 at the screen TOP, but uv.y is +1 at the top (storage row 0 is the screen bottom): flip y.
    let mouse01 = u.zoom_config.yz;
    let mouse = vec2<f32>(mouse01.x * 2.0 - 1.0, 1.0 - mouse01.y * 2.0);
    let mouse_scaled = mouse * aspect;
    let mouse_down = u.zoom_config.w > 0.5;

    // Live sliders
    let swarm_density  = u.zoom_params.x;
    let curl_intensity = u.zoom_params.y;
    let glow_strength  = u.zoom_params.z;
    let audio_sens     = u.zoom_params.w;

    // ── Flow field (4-tap curl; 1 extra tap for z-wobble) ───────
    let flow_p = vec3<f32>(uv_scaled * FIELD_SCALE, time * 0.2)
               * max(curl_intensity, 0.05)
               + vec3<f32>(0.0, 0.0, time * FLOW_DRIFT);
    let flow = curl2(flow_p) * (0.6 + curl_intensity * 0.8);
    let wobble = snoise(flow_p * 1.7 + vec3<f32>(11.3, 7.9, 3.1));

    // Attraction to mouse gravity node; scatter (repel) on mouse-down
    let to_mouse = mouse_scaled - uv_scaled;
    let dist_sq = dot(to_mouse, to_mouse) + MOUSE_SOFT;
    let force_dir = to_mouse * inverseSqrt(dist_sq);
    let force_mag = MOUSE_FORCE / dist_sq;
    let scatter = select(1.0, SCATTER_PUSH, mouse_down);

    // [idea 3] Lantern orbit: moths circle the gravity node (tangent = perp of force_dir);
    // the swirl reverses and weakens on mouse-down while scatter keeps repelling.
    let orbit_dir = vec2<f32>(-force_dir.y, force_dir.x);
    let orbit = orbit_dir * force_mag * ORBIT_SWIRL * select(1.0, -0.5, mouse_down);

    // [idea 7] Wisp lantern: a moon-lamp drifts on a slow Lissajous path and the swarm circles it, so the swarm has a centre of gravity with no pointer at all.
    let wisp = vec2<f32>(0.85 * sin(time * 0.21 + 0.6) * aspect.x, 0.6 * sin(time * 0.33 + 2.1));
    let to_wisp = wisp - uv_scaled;
    let wisp_d2 = dot(to_wisp, to_wisp) + MOUSE_SOFT;
    let wisp_dir = to_wisp * inverseSqrt(wisp_d2);
    let wisp_mag = WISP_FORCE / wisp_d2;
    let wisp_pull = wisp_dir * wisp_mag + vec2<f32>(-wisp_dir.y, wisp_dir.x) * wisp_mag * ORBIT_SWIRL;
    let wisp_lure = exp(-dot(to_wisp, to_wisp) * LURE_RADIUS);

    // [idea 8] Click flush: a click startles the moths in a ring that races outward (FLUSH_SPEED uv/s); the ring flings the trail away from the click and
    // raises extra moths in its band. Ripple xy is top-down, so the click is at (2x - 1, 1 - 2y) in uv.
    var flush = 0.0;
    var flush_push = vec2<f32>(0.0);
    let flush_count = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < flush_count; ri = ri + 1u) {
        let rp = u.ripples[ri];
        let r_age = time - rp.z;
        if (r_age < 0.0 || r_age > 2.5) { continue; }
        let r_dv = uv_scaled - vec2<f32>(rp.x * 2.0 - 1.0, 1.0 - rp.y * 2.0) * aspect;
        let r_len = length(r_dv);
        let r_d = r_len - FLUSH_SPEED * r_age;
        let r_band = exp(-r_d * r_d / 0.03) * exp(-r_age * 1.4);
        flush = max(flush, r_band);
        flush_push += r_dv / max(r_len, 1e-3) * r_band * 2.4;
    }

    let vel = vec3<f32>(flow + force_dir * force_mag * scatter + orbit + wisp_pull + flush_push, wobble * 0.25);

    // ── Advected trails (textureLoad feedback, clamped fetch) ───
    let advect_uv = (uv + vel.xy * ADVECT_SCALE) * 0.5 + vec2<f32>(0.5);
    let advect_px = clamp(vec2<i32>(advect_uv * res), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let trail = textureLoad(dataTextureC, advect_px, 0).rgb;

    // ── Moth spawn field (noise threshold, density slider) ──────
    // [idea 2] Flight-aligned wing smear: compress the spawn domain along the local heading
    // so blobs stretch into streaks with the flight direction (identity when speed -> 0;
    // symmetric in +-heading so no seam where the flow reverses).
    let vspeed = length(vel.xy);
    let heading = vel.xy / max(vspeed, 1e-4);
    let stretch = 1.0 + SMEAR_MAX * saturate(vspeed * 0.5);
    let sp = uv_scaled * SPAWN_FREQ * swarm_density;
    let sp_smear = sp + heading * (dot(sp, heading) * (1.0 / stretch - 1.0));

    // [idea 3] Lantern lure: spawn threshold drops near the mouse so moths crowd the lamp
    // (off while held: scatter).
    let lure = exp(-dot(to_mouse, to_mouse) * LURE_RADIUS) * select(1.0, 0.0, mouse_down);

    let particle_noise = snoise(vec3<f32>(sp_smear, time)) + lure * 0.3 + wisp_lure * 0.14 + flush * 0.45;
    var spawn = smoothstep(SPAWN_LO, SPAWN_HI, particle_noise);

    // Audio-driven mandala assembly (branchless gate, bass+mids energy)
    let audio_energy = bass + mids * 0.5;
    let gate_audio = smoothstep(0.15, 0.7, audio_energy) * audio_sens;
    // [idea 4] Idle roost: slow breathing gate assembles the mandala with audio = 0;
    // arms rotate slowly. Audio gate (audio_sens) kept and combined with max().
    let roost = smoothstep(0.55, 0.95, 0.5 + 0.5 * sin(time * ROOST_RATE)) * 0.6;
    let gate = max(gate_audio, roost);
    let mandala = sin(length(uv_scaled) * MANDALA_RINGS - time * 5.0)
                * cos((atan2(uv_scaled.y, uv_scaled.x) + time * ROOST_SPIN) * MANDALA_ARMS);
    spawn += smoothstep(0.8, 1.0, mandala) * gate;

    // ── Fluorescent color mapping ───────────────────────────────
    let col1 = vec3<f32>(0.0, 1.0, 1.0); // Cyan
    let col2 = vec3<f32>(1.0, 0.0, 1.0); // Magenta
    let col3 = vec3<f32>(0.2, 0.0, 0.8); // Indigo

    let speed = length(vel);
    let vel_color = mix(col3, mix(col1, col2, saturate(speed)), saturate(speed * 2.0));
    let shimmer = 1.0 + treble * 0.6 + fft * 0.4; // quantum fluorescence flicker

    // ── HDR compose + bounded feedback ──────────────────────────
    // [idea 1] Wingbeat flutter: per-moth phase from the wobble + spawn-noise fields;
    // wing snaps open (w -> 1) with a cyan -> magenta sheen. Mean gain ~0.85 keeps level.
    let wing_phase = wobble * 6.0 + particle_noise * 9.0;
    let wing_open = 0.5 + 0.5 * sin(time * WING_RATE + wing_phase);
    let flutter = mix(0.4, 1.6, wing_open * wing_open);
    let wing_sheen = mix(col1, col2, wing_open) * (0.3 * wing_open);

    // [idea 5] Ocellus eyespots: iso-rings of the spawn noise inside each blob read as
    // concentric wing eyespots (gold ring, magenta ring, dark pupil at the blob peak).
    let eye_t = max(particle_noise - SPAWN_LO, 0.0);
    let eye_ring = pow(0.5 + 0.5 * cos(eye_t * EYE_FREQ), 4.0) * spawn;
    let eye_tint = mix(vec3<f32>(1.0, 0.78, 0.25), col2, step(0.5, fract(eye_t * EYE_FREQ / TAU)));
    let pupil = smoothstep(0.97, 1.03, particle_noise);
    // [idea 9] Heading dichroism: structural wing colour turns with flight direction, cyan <-> magenta with gold glints at the turning points; strongest on fast moths.
    let head_ang = atan2(heading.y, heading.x);
    let dichro = mix(mix(col1, col2, 0.5 + 0.5 * cos(head_ang)), vec3<f32>(1.0, 0.8, 0.3) * 1.3, pow(0.5 + 0.5 * cos(head_ang * 2.0 + 1.0), 4.0) * 0.6);
    let wing_tint = mix(vel_color + wing_sheen, dichro * 1.25, 0.75 * saturate(vspeed * 1.5));
    let moth_body = wing_tint * (1.0 - pupil * 0.75) + eye_tint * eye_ring * 0.55;

    var hdr = trail * TRAIL_DECAY;
    hdr += moth_body * spawn * flutter * glow_strength * shimmer * (1.0 + flush * 1.6);

    // [idea 6] Shed wing-scale dust: sparse fluorescent glints deposited under flying
    // moths; the advected trail fetch above then carries and fades them as drifting dust.
    let dust_roll = hash12(vec2<f32>(pixel) + vec2<f32>(floor(time * 30.0) * 17.0, 3.0));
    let dust = step(1.0 - DUST_RATE * spawn * (0.5 + vspeed), dust_roll);
    hdr += mix(col1, vec3<f32>(0.85, 1.0, 0.9), dust_roll) * dust * glow_strength * (1.5 + treble);
    // [idea 3] warm lantern halo at the mouse (fades out when held)
    hdr += vec3<f32>(1.0, 0.85, 0.55) * (lure * lure * lure) * 0.35;
    // [idea 7] cool halo on the wisp lantern
    hdr += vec3<f32>(0.6, 0.85, 1.0) * (wisp_lure * wisp_lure * wisp_lure) * 0.3;
    hdr = min(hdr, vec3<f32>(HDR_CEIL));

    // ── Real generated depth: dense moth clusters sit closer ────
    let depth_val = clamp(1.0 - spawn * 0.85 - saturate(luma(hdr)) * 0.15, 0.0, 1.0);
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth_val, 0.0, 0.0, 0.0));

    // ── Semantic alpha: swarm intensity ─────────────────────────
    let alpha = clamp(spawn * 0.7 + luma(hdr) * 0.4, 0.03, 0.95);

    // HDR history for next frame's feedback (A = primary state)
    textureStore(dataTextureA, pixel, vec4<f32>(hdr, alpha));

    // Presentation-only: ACES tone map at the end of the chain
    let ldr = acesToneMap(hdr * (0.9 + mids * 0.2));
    textureStore(writeTexture, pixel, vec4<f32>(ldr, alpha));
}
