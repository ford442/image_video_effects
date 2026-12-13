// ═══════════════════════════════════════════════════════════════════
//  Astral Plasma Accretion Forge
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-19, 2026-11-28, 2026-12-07, 2026-12-13
//  Ideas: midplane dust-lane absorption (front-to-back transmittance, Core Temp sublimation radius); Keplerian shear lanes (Omega ∝ r^-1.5 two-phase flow-map); gravitational redshift of disk temperature and intensity; Rossby-vortex eye knots; polar reconnection flare knots; orbital Doppler beaming; Schwarzschild photon ring; Schwarzschild ray bending (lensed far side, true shadow); plunging-region inspiral streams; orbital cooling tails (C history advected along the Keplerian orbit); ISCO hot-spot QPO flare; specific-angular-momentum stress (inner disk brighter where Omega exceeds the centreline); circularization ring where shed angular momentum piles gas
//  A packing: ACES display RGBA (C read back as display colour by the cooling tails)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Core Density, .y = Accretion Spin, .z = Flux Intensity, .w = Core Temp

// --- Noise Functions ---
// Value noise on a hashed lattice: fract(x·y·z·(x+y+z)) of the wrapped corner
// coordinates. Each wrapped coordinate is computed once (6 per cell rather than
// 24, same values as HEAD's per-corner hash) — noise dominates the march.
fn corner(x: f32, y: f32, z: f32) -> f32 {
    return fract(x * y * z * (x + y + z));
}

fn snoise(x: vec3<f32>) -> f32 {
    let i = floor(x);
    let f = fract(x);
    let u = f * f * (vec3<f32>(3.0) - vec3<f32>(2.0) * f);
    let q0 = fract(i * 0.3183099 + 0.1) * 17.0;
    let q1 = fract((i + vec3<f32>(1.0)) * 0.3183099 + 0.1) * 17.0;
    return mix(mix(mix(corner(q0.x, q0.y, q0.z), corner(q1.x, q0.y, q0.z), u.x),
                   mix(corner(q0.x, q1.y, q0.z), corner(q1.x, q1.y, q0.z), u.x), u.y),
               mix(mix(corner(q0.x, q0.y, q1.z), corner(q1.x, q0.y, q1.z), u.x),
                   mix(corner(q0.x, q1.y, q1.z), corner(q1.x, q1.y, q1.z), u.x), u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0;
    var w = 0.5;
    var pp = p;
    for(var i=0; i<4; i=i+1) {
        f = f + w * snoise(pp);
        pp = pp * 2.0;
        w = w * 0.5;
    }
    return f + w * 0.5; // mean of the dropped 5th octave
}

// Rotations
fn rotX(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}
fn rotY(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}
fn rotZ(a: f32) -> mat3x3<f32> {
    let s = sin(a); let c = cos(a);
    return mat3x3<f32>(c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0);
}

// Idea 2: Keplerian shear lanes — two-phase flow-map ages so the differential
// winding stays bounded: each layer's shear age ramps 0..PERIOD and resets while
// its triangle crossfade weight is zero.
const SHEAR_PERIOD: f32 = 16.0;
fn shear_phase(time: f32) -> vec3<f32> {
    let ph = fract(time / SHEAR_PERIOD);
    return vec3<f32>(ph * SHEAR_PERIOD, fract(ph + 0.5) * SHEAR_PERIOD, 1.0 - abs(2.0 * ph - 1.0));
}

// Orbital frame: HEAD's static 1/(r+0.1) spiral twist + rigid time*spin rotation,
// plus (Idea 2) Keplerian differential rotation Omega ∝ r_xz^-1.5, normalised to 1
// at the torus centreline r_xz = 1.5, so the inner rim laps the outer rim.
// Fix: HEAD rebuilt the frame with the 3D radius as the xz radius.
// The two sheared frames (shear ages `ages.x`, `ages.y`) that map() builds near
// the disk, reused by dust_lanes() for the same sample point (dust only survives
// where map() has just built them).
var<private> frame_a: vec3<f32>;
var<private> frame_b: vec3<f32>;

fn kepler_frames(p: vec3<f32>, time: f32, spin: f32, ages: vec2<f32>) {
    let r = length(p);
    let r_xz = length(p.xz);
    let theta = atan2(p.x, p.z);
    let omega = pow(1.5 / max(r_xz, 0.35), 1.5);
    let twist = vec2<f32>(theta + (1.0 / (r + 0.1)) * spin * 2.0 + time * spin) + spin * (omega - 1.0) * ages;
    let sn = sin(twist) * r_xz;
    let cs = cos(twist) * r_xz;
    frame_a = vec3<f32>(sn.x, p.y, cs.x);
    frame_b = vec3<f32>(sn.y, p.y, cs.y);
}

// Distance estimation and density
fn map(p: vec3<f32>, time: f32, audio: f32, spin: f32, density: f32) -> f32 {
    // Base shape (flattened torus). The orbital frame only turns p about y, so
    // this distance needs no rotation.
    let d_torus = length(vec2<f32>(length(p.xz) - 1.5, p.y * 4.0)) - 0.5;

    // Add noise for fluid/plasma. Beyond d_torus 0.35 d stays > 0.1 whatever the
    // noise (only the step length would differ), so its mean stands in there.
    var n = 0.47;
    if (d_torus < 0.25) {
        // Gravitational distortion: Keplerian-sheared orbital frame, layer A.
        let sp = shear_phase(time);
        kepler_frames(p, time, spin, sp.xy);
        n = fbm(frame_a * 2.0 - vec3<f32>(0.0, time, 0.0));
        // Idea 2: crossfade in shear layer B near the disk.
        n = mix(fbm(frame_b * 2.0 - vec3<f32>(0.0, time, 0.0)), n, sp.z);
    }

    // Combine
    var d = d_torus + n * 0.5;
    d = d * 0.5; // slow march

    // Audio flare logic - expand density along poles
    let flare_y = abs(p.y) - audio * 2.0;
    let flare = max(flare_y, length(p.xz) - 0.2 - audio * 0.5);

    // Smooth min to combine disk and flare
    let h = clamp( 0.5 + 0.5*(flare-d)/0.5, 0.0, 1.0 );
    return mix( flare, d, h ) - 0.5*h*(1.0-h);
}

// Idea 1: dust lanes — cool midplane dust riding the same Keplerian-sheared frame.
// Azimuthally elongated (radial frequency 6 vs azimuthal 1.5) so shear winds it into
// trailing spiral lanes; sublimated inside r_sub, which the Core Temp pushes outward.
fn dust_lanes(p: vec3<f32>, time: f32, core_temp: f32) -> f32 {
    let r_xz = length(p.xz);
    let midplane = 1.0 - smoothstep(0.05, 0.16, abs(p.y));
    let r_sub = 0.9 + 0.5 * core_temp;
    let sublimation = smoothstep(r_sub, r_sub + 0.25, r_xz);
    if (midplane * sublimation <= 0.0) { return 0.0; }
    let sp = shear_phase(time);
    let qa = frame_a;
    let qb = frame_b;
    let base = vec3<f32>(r_xz * 6.0, p.y * 14.0, 0.0);
    let na = snoise(base + qa * 1.5) * 0.65 + snoise(base * 2.0 + qa * 3.0 + vec3<f32>(5.2, 1.3, 8.7)) * 0.35;
    let nb = snoise(base + qb * 1.5) * 0.65 + snoise(base * 2.0 + qb * 3.0 + vec3<f32>(5.2, 1.3, 8.7)) * 0.35;
    let lanes = smoothstep(0.42, 0.60, mix(nb, na, sp.z));
    return lanes * midplane * sublimation;
}

// Idea 3: gravitational redshift g = sqrt(1 - rs/r), taken relative to the disk
// centreline (r = 1.5): g < 1 toward the well (inner rim cools and dims, the
// temperature peak lifts off the rim), g > 1 on the far outer disk. Stylised:
// intensity scales by g (not the bolometric g^4) so the inner rim stays readable.
const REDSHIFT_RS: f32 = 0.55;
fn redshift_g(r: f32) -> f32 {
    return sqrt(max(1.0 - REDSHIFT_RS / max(r, 1e-3), 0.0) / (1.0 - REDSHIFT_RS / 1.5));
}

// Horizon radius (HEAD's black sphere) and the critical impact parameter
// 3·sqrt(3)/2 · rs that the photon ring already marks.
const HORIZON_R: f32 = 0.2;
const B_CRIT: f32 = 0.5196;

// Idea 8 (2026-11-28): gas inside the innermost stable orbit cannot circle — it
// plunges in trailing log-spiral filaments (phi + k·ln r = const), with clumps
// sliding inward along each filament. Evaluated where the ray crosses the midplane.
fn plunge_streams(q: vec3<f32>, time: f32, spin: f32) -> f32 {
    let r = length(q.xz);
    let window = smoothstep(0.52, 0.68, r) * (1.0 - smoothstep(0.98, 1.3, r));
    if (window <= 0.0) { return 0.0; }
    let phi = atan2(q.z, q.x);
    let lr = log(r);
    let wob = snoise(vec3<f32>(q.x * 3.0, q.z * 3.0, 7.3));
    let arm = 0.5 + 0.5 * cos(3.0 * (phi + 2.6 * lr - time * (0.35 + 1.6 * spin)) + wob * 2.4);
    let fall = 0.55 + 0.45 * sin(lr * 17.0 + time * (1.5 + 5.0 * spin) + wob * 4.0);
    let a2 = arm * arm;
    return window * a2 * a2 * fall;
}

// ── Idea 11 (2026-12-07): ISCO hot-spot — a compact flare orbiting just inside
// the stable disk (r ≈ 1.0) at its Keplerian rate, evaluated where the bent ray
// crosses the midplane (so it is lensed like the disk). It breathes on a slow
// quasi-period (~7 s, two incommensurate sines: no strobe).
const HOTSPOT_R: f32 = 1.0;
// Idea: circularization ring. Gas that has given up enough angular momentum
// to settle piles in a thin annulus at the inner edge of the stable disk,
// azimuthally smooth (a ring, not the orbiting hot spot).
fn circ_ring(q: vec3<f32>, spin: f32) -> f32 {
    let dr = length(q.xz) - 1.15;
    return exp(-dr * dr / 0.0036) * (0.35 + 0.9 * spin);
}

fn hot_spot(q: vec3<f32>, time: f32, spin: f32) -> f32 {
    let phi_s = time * (0.35 + 1.2 * spin) + 1.7;
    let s = HOTSPOT_R * vec2<f32>(cos(phi_s), sin(phi_s));
    let dq = q.xz - s;
    let spot = exp(-dot(dq, dq) / 0.014);
    let breathe = 0.55 + 0.45 * sin(time * 0.9 + 1.3 * sin(time * 0.37));
    return spot * breathe;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Color mapping (blackbody)
fn get_color(temp: f32) -> vec3<f32> {
    let t = clamp(temp, 0.0, 1.0);
    let col = vec3<f32>(
        pow(t, 0.5) * 1.5,
        pow(t, 2.0) * 1.2,
        pow(t, 4.0) * 2.0
    );
    return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) {
        return;
    }

    let uv = vec2<f32>(f32(global_id.x), f32(global_id.y)) / resolution;
    let ndc = (uv - 0.5) * 2.0;
    let aspect = resolution.x / resolution.y;
    var ro = vec3<f32>(0.0, 2.0, -4.0);
    // Rescue (2026-11-28): aim the view at the hole — HEAD looked straight along
    // +z, which put the disk centre at 87 % of the frame height at all times.
    let cam_fwd = normalize(-ro);
    let cam_up = vec3<f32>(0.0, cam_fwd.z, -cam_fwd.y);
    var rd = normalize(vec3<f32>(ndc.x * aspect, 0.0, 0.0) + cam_up * (-ndc.y) + cam_fwd * 1.5);

    // Mouse interaction (Gravitational Anomaly)
    var m = u.zoom_config.yz;
    var cam_rot: mat3x3<f32>;
    if (u.zoom_config.w > 0.5) {
        m = (m - 0.5) * 2.0;
        let rot = rotY(m.x * 3.14) * rotX(m.y * 3.14);
        ro = rot * ro;
        rd = rot * rd;
        cam_rot = rot;
    } else {
        let rot = rotY(u.config.x * 0.1) * rotX(-0.3);
        ro = rot * ro;
        rd = rot * rd;
        cam_rot = rot;
    }

    // Parameters
    let core_density = u.zoom_params.x;
    let accretion_spin = u.zoom_params.y;
    let flux_intensity = u.zoom_params.z;
    let core_temp = u.zoom_params.w;

    // Audio Reactivity (plasmaBuffer bass/mids; HEAD sampled its own C history)
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let audio = clamp((bass * 0.7 + mids * 0.3) * 0.5, 0.0, 0.5);

    // ── Idea 8: Schwarzschild ray bending. The photon path obeys
    // dv/ds = -1.5·rs·h²·x/r⁵ with h = |x × v| (conserved = impact parameter), so
    // the march follows the geodesic: the far side of the disk lenses round the
    // hole and every ray inside B_CRIT is captured (the shadow).
    let h_vec = cross(ro, rd);
    let h2 = dot(h_vec, h_vec);

    // Raymarching
    var t = 0.0;
    var d = 0.0;
    var p = ro;
    var vel = rd;             // affine photon velocity (|vel| grows near the hole)
    var dir = rd;

    var color = vec3<f32>(0.0);
    var trans = 1.0;          // Idea 1: front-to-back transmittance
    var hit_horizon = false;
    var t_surface = -1.0;
    var t_hole = -1.0;
    // Core Density also sets emitting mass (1.0 at the 0.5 default).
    let emit_mass = 0.4 + 1.2 * core_density;

    let max_steps = 80;
    let max_dist = 10.0;

    // Raymarch for volumetric density
    for(var i=0; i<max_steps; i=i+1) {
        let r2 = dot(p, p);
        if (r2 < HORIZON_R * HORIZON_R) {
            hit_horizon = true; // captured: nothing behind reaches the eye
            t_hole = t;
            break;
        }
        d = map(p, u.config.x, audio, accretion_spin, core_density);
        // Light that has wound far round the hole forms images thinner than a
        // pixel at this step size: fade it out (1.0 for anything bent < 70°).
        let wound = smoothstep(-0.25, 0.35, dot(dir, rd));

        // Volumetric accumulation
        if (d < 0.1) {
            let dens = (0.1 - d) * 10.0 * (0.075 / max(d, 0.05));

            // Temperature gradient
            let dist_to_core = length(p);
            // Idea 3: gravitational redshift — observed T *= g, intensity *= g
            let g = redshift_g(dist_to_core);
            let local_temp = ((1.0 / (dist_to_core + 0.1)) * core_temp + audio * 0.5) * g;
            // Idea 1: cool dust emits 10% and absorbs 9x (Core Density = extinction)
            let dust = dust_lanes(p, u.config.x, core_temp);
            // Idea 4: Rossby-vortex eye knots embedded in sheared lanes.
            let phi = atan2(p.z, p.x);
            let eyeR = (length(p.xz) - 1.6) * 3.2;
            let rossby = exp(-eyeR * eyeR)
                       * pow(max(0.5 + 0.5 * sin(phi * 7.0 - u.config.x * 1.8 + dust * 4.0), 0.0), 5.0);
            // ── Idea: orbital Doppler beaming — approaching limb of the Keplerian disk, not the polar flare
            let rXz = max(length(p.xz), 1e-3);
            let ePhi = vec3<f32>(-p.z, 0.0, p.x) / rXz;
            let omegaK = min(pow(1.5 / max(rXz, 0.35), 1.5), 6.0);
            let betaLos = clamp(dot(ePhi, dir) * omegaK * accretion_spin * 0.18, -0.4, 0.4);
            let doppler = (1.0 + betaLos) / max(1.0 - betaLos, 0.3);
            let diskW = 1.0 - smoothstep(0.1, 0.55, abs(p.y));
            let beamed = mix(1.0, doppler * doppler, diskW);
            // Idea: specific angular momentum. Keplerian j grows outward, so the
            // inner disk (Omega above the centreline) is the gas that has shed
            // angular momentum and fallen in. The stress is radial, not the
            // left-right Doppler beam.
            let jGrad = clamp(omegaK - 1.0, 0.0, 2.5);
            let torque = 1.0 + 0.18 * jGrad * accretion_spin * diskW;
            let c = (get_color(local_temp) * g * (1.0 - 0.9 * dust) + vec3<f32>(1.0, 0.72, 0.35) * rossby * 0.22) * beamed * torque;
            color = color + trans * c * dens * 0.05 * emit_mass * wound;
            trans = trans * exp(-dens * 0.05 * core_density * (1.0 + 8.0 * dust));
            if (t_surface < 0.0 && trans < 0.9) {
                t_surface = t;
            }
        }

        // Step size min to avoid getting stuck; capped near the hole so the
        // bend is resolved (the cap grows as r², leaving open space unchanged).
        let r = sqrt(r2);
        var ds = min(max(d, 0.075), 0.07 + 0.34 * r2);
        // Rescue: the y-squashed torus distance overstates the gap to the thin
        // disk, so steps over the annulus are limited by the height above it
        // (HEAD's long steps jumped clean over the far side).
        if (r < 2.5) { ds = min(ds, 0.24 + 0.85 * abs(p.y)); }
        // Symplectic Euler: conserves h exactly, so the capture radius stays at
        // B_CRIT even with these coarse steps.
        let speed = max(length(vel), 1e-4);
        let dl = ds / speed;
        vel = vel - p * (1.5 * HORIZON_R * h2 * dl / max(r2 * r2 * r, 1e-5));
        dir = normalize(vel);
        let prev = p;
        p = p + vel * dl;
        // ── Idea 9: plunging streams on the midplane crossing of the bent ray
        if (prev.y * p.y < 0.0) {
            let q = mix(prev, p, prev.y / (prev.y - p.y));
            let stream = plunge_streams(q, u.config.x, accretion_spin);
            if (stream > 0.0) {
                let rq = length(q.xz);
                let gq = redshift_g(rq);
                let hot = get_color((core_temp * (0.35 + 0.45 / rq) + audio * 0.5) * gq);
                color += trans * hot * stream * gq * emit_mass * (0.9 + audio) * wound;
                trans *= 1.0 - 0.35 * stream * gq;
            }
            // ── Idea: circularization ring on the same midplane crossing
            let cr = circ_ring(q, accretion_spin);
            if (cr > 1e-3) {
                color += trans * vec3<f32>(1.05, 0.72, 0.38) * cr * 0.28 * emit_mass * wound;
            }
            // ── Idea 11: ISCO hot-spot on the same midplane crossing
            let hs = hot_spot(q, u.config.x, accretion_spin);
            if (hs > 1e-3) {
                let gs = redshift_g(HOTSPOT_R);
                let spotCol = get_color((core_temp * 0.3 + 0.55 + audio * 0.3) * gs);
                color += trans * spotCol * hs * gs * 6.0 * (1.0 + bass) * emit_mass * wound;
            }
        }
        t = t + ds;
        if (t > max_dist || trans < 0.02) {
            break;
        }
    }

    // Every ray inside the critical impact parameter belongs to the shadow, even
    // if the step budget ran out before it reached the horizon.
    let bImp = sqrt(h2);
    if (bImp < B_CRIT) { hit_horizon = true; }
    let shadow = 1.0 - smoothstep(B_CRIT - 0.05, B_CRIT, bImp);

    // Volumetric Bloom (Fake) — the horizon silhouette hides the part of the core
    // glow behind it (Idea 3's well emits almost nothing near the hole, so this is
    // what keeps the black shadow readable).
    let bloom_factor = (1.0 / (bImp + 0.1));
    let bloom_occlusion = mix(1.0, 0.12, shadow);
    color = color + get_color(core_temp * 0.8) * bloom_factor * 0.1 * flux_intensity * bloom_occlusion;

    // Add audio flare glow
    let flare_glow = audio * 0.5 / (bImp + 0.1) * mix(1.0, 0.2, shadow);
    color = color + vec3<f32>(0.8, 0.4, 1.0) * flare_glow;
    // Idea 5: reconnection knots along polar flare channels.
    let pole = exp(-length(ro.xy + rd.xy * max(t, 1.0)) * 2.4);
    let recon = pow(0.5 + 0.5 * sin((ro.z + rd.z * max(t, 1.0)) * 6.0 - u.config.x * 5.5), 6.0);
    color += vec3<f32>(1.0, 0.9, 0.55) * pole * recon * (0.08 + audio * 0.25);
    // ── Idea: Schwarzschild photon ring — critical impact parameter 2.598 × the horizon radius already used
    let photonRing = exp(-abs(bImp - B_CRIT) * 42.0);
    color += get_color(clamp(core_temp, 0.0, 1.0)) * photonRing * (0.4 + flux_intensity * 0.7);

    // ACES display + semantic alpha (plasma coverage / horizon occluder / glow)
    var display = acesToneMap(color);

    // ── Idea 10 (2026-12-07): orbital cooling tails (THE READ). Gas heated at a
    // knot (Rossby eyes, plunge streams, the hot spot) keeps glowing as it orbits on
    // and cools. Find where the gas under this pixel was one frame ago: intersect the
    // unbent view ray with the disk plane, turn that point BACK along the orbit by a
    // Keplerian angle (Omega ~ r^-1.5, the same law as Idea 2), and project it to
    // the screen. C holds last frame's ACES display colour, so the tail is mixed in
    // display space: max(now, C·cooling) — gain < 1 (bounded, decays ≥ 8 %/frame,
    // redder as it cools), a no-op on a zero C, and a still frame is unchanged.
    // Rays that miss the disk plane (lensed far side, flares) read C in place; the
    // advection angle fades in/out radially, so there is no edge where it starts.
    let resI = vec2<i32>(resolution);
    var cq = vec2<i32>(global_id.xy);
    if (abs(rd.y) > 1e-3 && ro.y * rd.y < 0.0) {
        let tp = -ro.y / rd.y;
        let P = ro + rd * tp;
        let rP = length(P.xz);
        let wP = smoothstep(0.35, 0.6, rP) * (1.0 - smoothstep(2.2, 3.0, rP));
        let omegaP = pow(1.5 / max(rP, 0.35), 1.5);
        let dA = omegaP * (0.004 + 0.012 * accretion_spin) * wP;
        let cA = cos(dA); let sA = sin(dA);
        let Q = vec3<f32>(P.x * cA + P.z * sA, 0.0, -P.x * sA + P.z * cA);
        let v = Q - ro;
        let fw = cam_rot * cam_fwd;
        let upv = cam_rot * cam_up;
        let rt = cam_rot * vec3<f32>(1.0, 0.0, 0.0);
        let zc = dot(v, fw);
        if (zc > 1e-3) {
            let ndcQ = vec2<f32>(dot(v, rt) * 1.5 / (zc * aspect), -dot(v, upv) * 1.5 / zc);
            cq = clamp(vec2<i32>(floor((ndcQ * 0.5 + 0.5) * resolution)), vec2<i32>(0), resI - vec2<i32>(1));
        }
    }
    let prevC = textureLoad(dataTextureC, cq, 0).rgb;
    let lumC = dot(prevC, vec3<f32>(0.2126, 0.7152, 0.0722));
    // Only blackbody-ordered history (R ≥ G ≥ B, the order get_color produces) cools
    // on; a foreign picture left in C by a slot switch (magenta, grey, blue…) fails
    // this and is dropped at once, and a warm foreign pixel fades with the tail.
    // The photon ring and the shadow keep no tail; tails ride on the disk coverage.
    let warm = smoothstep(-0.05, 0.0, min(prevC.r - prevC.g, prevC.g - prevC.b));
    let offRing = smoothstep(B_CRIT + 0.03, B_CRIT + 0.16, bImp);
    let hot = smoothstep(0.03, 0.15, lumC) * warm * offRing * (1.0 - shadow) * smoothstep(0.0, 0.08, 1.0 - trans);
    let held = clamp(prevC, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.92, 0.72, 0.52) * hot;
    display = max(display, held);
    let coverage = max(1.0 - trans, select(0.0, 1.0, hit_horizon));
    let alpha = clamp(max(coverage, dot(display, vec3<f32>(0.2126, 0.7152, 0.0722))), 0.0, 1.0);
    let final_color = vec4<f32>(display, alpha);

    // Depth: first opaque-ish plasma, else the horizon; near = 1, miss = 0
    var hit_t = t_surface;
    if (hit_t < 0.0 && hit_horizon) {
        hit_t = select(length(ro) - HORIZON_R, t_hole, t_hole >= 0.0);
    }
    let depth = select(0.0, 1.0 - clamp(hit_t / max_dist, 0.0, 1.0), hit_t >= 0.0);

    textureStore(writeTexture, global_id.xy, final_color);
    textureStore(dataTextureA, global_id.xy, final_color);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
