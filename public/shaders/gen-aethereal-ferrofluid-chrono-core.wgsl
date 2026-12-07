// ═══════════════════════════════════════════════════════════════════
//  Aethereal Ferrofluid Chrono-Core
//  Category: generative
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-11-28, 2026-11-30, 2026-12-07
//  Ideas: Rosensweig needle sharpening; chrono clock ring; seam-routed bioluminescence; tip bulbs on the needles; equatorial current sheet between the ticks; escapement field hand (needles stand tallest under the lit hour); strike droplet pinch-off from the lit tick; studio softbox reflections in the black fluid; labyrinth ridges along the Voronoi seams; a wetting meniscus where each tick meets the fluid; strike-ember trail (warm C history kept as a cooling amber ember); magnetic remanence (needles under the last hour relax slowly)
//  A packing: ACES display RGBA, a = coverage (hit) / seam halo (background); C read back as display colour (warm history only, for the ember)
//  Fix (2026-11-28): the picture was upside down and the pointer mirrored in
//       Generative mode.
// ═══════════════════════════════════════════════════════════════════
//  A raymarched ferrofluid sphere whose surface is pushed out into
//  Voronoi spikes. Viscosity paces the flow, Spike Density sets the cell
//  frequency, Magnetic Strength sharpens the spikes into needles (and the
//  held-pointer dipole), Bioluminescence lights the cell seams.
#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const FAR: f32 = 20.0;
const CAM_DIST: f32 = 6.0;
const MAX_STEPS: i32 = 128;
const ROOT_RADIUS: f32 = 1.62; // mean radius the spikes are rooted on
const MARCH_K: f32 = 0.35;     // under-step: needles are far steeper than a unit SDF

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash33(p3: vec3<f32>) -> vec3<f32> {
    var p = fract(p3 * vec3<f32>(0.1031, 0.1030, 0.0973));
    p = p + dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yxx) * p.zyx);
}

fn hash31(p: vec3<f32>) -> f32 {
    return hash33(p).x;
}

// Smooth trilinear value noise in [-1, 1]. HEAD used fract(sin(dot)) white
// noise here, which made every normal grainy.
fn valueNoise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let n000 = hash31(i);
    let n100 = hash31(i + vec3<f32>(1.0, 0.0, 0.0));
    let n010 = hash31(i + vec3<f32>(0.0, 1.0, 0.0));
    let n110 = hash31(i + vec3<f32>(1.0, 1.0, 0.0));
    let n001 = hash31(i + vec3<f32>(0.0, 0.0, 1.0));
    let n101 = hash31(i + vec3<f32>(1.0, 0.0, 1.0));
    let n011 = hash31(i + vec3<f32>(0.0, 1.0, 1.0));
    let n111 = hash31(i + vec3<f32>(1.0, 1.0, 1.0));
    let x00 = mix(n000, n100, w.x);
    let x10 = mix(n010, n110, w.x);
    let x01 = mix(n001, n101, w.x);
    let x11 = mix(n011, n111, w.x);
    return mix(mix(x00, x10, w.y), mix(x01, x11, w.y), w.z) * 2.0 - 1.0;
}

// 3D Voronoi for spike placement: (F1, F2, cell id)
fn voronoi(x: vec3<f32>) -> vec3<f32> {
    let p = floor(x);
    let f = fract(x);

    var res = vec3<f32>(8.0);

    for (var k = -1; k <= 1; k++) {
        for (var j = -1; j <= 1; j++) {
            for (var i = -1; i <= 1; i++) {
                let b = vec3<f32>(f32(i), f32(j), f32(k));
                let h = hash33(p + b);
                let r = b - f + h;
                let d = dot(r, r);

                if (d < res.x) {
                    res.y = res.x;
                    res.x = d;
                    res.z = h.x;
                } else if (d < res.y) {
                    res.y = d;
                }
            }
        }
    }
    return vec3<f32>(sqrt(res.x), sqrt(res.y), res.z);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn hue2rgb(hue: f32) -> vec3<f32> {
    let R = abs(hue * 6.0 - 3.0) - 1.0;
    let G = 2.0 - abs(hue * 6.0 - 2.0);
    let B = 2.0 - abs(hue * 6.0 - 4.0);
    return saturate(vec3<f32>(R, G, B));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

struct Audio {
    bass: f32,
    mids: f32,
    treble: f32,
};

struct MapHit {
    d: f32,
    spike: f32,     // 1 at a spike tip, 0 far from the cell centre
    seam: f32,      // Voronoi edge distance F2 - F1 (0 on a seam)
    tick: f32,      // clock-ring membership (1 on a tick spike)
    litTick: f32,   // 1 on the currently lit tick
    drop: f32,      // 1 on the droplet the strike pinched off
    hand: f32,      // 1 at the centre of the field hand's lobe
};

// Idea 2: chrono clock ring — which of the 12 ticks is lit, and how hard.
// z = progress through the current hour.
fn clockState(time: f32) -> vec3<f32> {
    let rate = 0.6 + u.zoom_params.x * 0.8;
    let phase = time * rate;
    let idx = floor(phase) - floor(phase / 12.0) * 12.0;
    let strike = exp(-fract(phase) * 3.0);
    return vec3<f32>(idx, strike, fract(phase));
}

// Everything about the hour that does not depend on the sample point, so the
// SDF pays no per-step trigonometry for it.
struct Clock {
    idx: f32,           // lit tick 0..11
    strike: f32,        // 1 at the strike, decaying through the hour
    hand: vec3<f32>,    // Idea 1: direction of the strongest field
    dropPos: vec3<f32>, // Idea 2: pinched-off bead
    dropRad: f32,
    prevHand: vec3<f32>, // Idea 12: where the hand pointed before the last snap
    remanence: f32,      // Idea 12: how much of that lobe is left
};

fn makeClock(time: f32) -> Clock {
    let st = clockState(time);
    let mag = u.zoom_params.z;
    // Idea 1: the hand dwells under the lit hour, then snaps to the next one
    let handAngle = (st.x + smoothstep(0.72, 1.0, st.z)) * TAU / 12.0;
    // Idea 2: launched from the lit tick's tip, furthest out mid-hour
    let hourAngle = st.x * TAU / 12.0;
    let flight = sin(PI * st.z);
    let dropR = mix(2.25, 1.85, st.z) + flight * (0.35 + mag * 0.4);

    var ck: Clock;
    ck.idx = st.x;
    ck.strike = st.y;
    ck.hand = vec3<f32>(cos(handAngle), 0.45, sin(handAngle)) / 1.0966;
    ck.dropPos = vec3<f32>(cos(hourAngle), 0.0, sin(hourAngle)) * dropR;
    ck.dropRad = (0.06 + mag * 0.07) * (0.5 + 0.5 * flight);
    // ── Idea 12 (2026-12-07): magnetic remanence ────────────────────────
    // After the snap the old hour's needles relax back over the hour instead
    // of dropping at once (viscous relaxation of the magnetised fluid).
    // The relaxation starts when the hand leaves an hour (snap at 0.72) and
    // runs on into the next hour, so it is continuous across the boundary.
    let leaving = st.z >= 0.72;
    let age = select(st.z + 0.28, st.z - 0.72, leaving);
    let prevAngle = select(st.x - 1.0, st.x, leaving) * TAU / 12.0;
    ck.prevHand = vec3<f32>(cos(prevAngle), 0.45, sin(prevAngle)) / 1.0966;
    ck.remanence = exp(-age * 3.0) * (0.55 + mag * 0.45)
        * select(1.0 - smoothstep(0.55, 0.72, st.z), 1.0, leaving);
    return ck;
}

fn map(p: vec3<f32>, time: f32, au: Audio, ck: Clock) -> MapHit {
    var d = length(p) - 1.5; // Base sphere

    // Viscosity (zoom_params.x) controls temporal speed and noise amplitude
    let viscosity = u.zoom_params.x;
    // Spike Density (zoom_params.y) controls voronoi frequency
    let density = u.zoom_params.y * 5.0 + 1.0;
    let magnetic_strength = u.zoom_params.z;

    // Audio affects temporal flow
    let t = time * viscosity * (1.0 + au.bass * 0.5);

    // Apply Voronoi for spikes. Rescue: the cells are sampled on the free
    // surface (radial projection), so spike height is a field on the sphere.
    // HEAD sampled them at p, and every feature point hovering off the sphere
    // grew its own detached bead (confetti round the silhouette).
    let radius = max(length(p), 1e-4);
    let root = p * (ROOT_RADIUS / radius);
    let v = voronoi(root * density + vec3<f32>(0.0, t * 0.2, 0.0));

    // Smooth out the voronoi cells to make spikes
    let spike_shape = clamp(1.0 - v.x, 0.0, 1.0);

    // ── Idea 1 (2026-11-28): escapement field hand ──────────────────────
    // The magnet is the clock's hand. Needles inside its lobe stand taller
    // and sharper, so the fluid itself keeps time.
    let facing = max(dot(p / radius, ck.hand), 0.0);
    let facingPrev = max(dot(p / radius, ck.prevHand), 0.0);
    let fp2 = facingPrev * facingPrev;
    let lobe = max(facing * facing * facing * facing, fp2 * fp2 * ck.remanence);

    // Idea 1: Rosensweig needles — the field sharpens the rounded cell domes
    // into needles. Exponent and height grow with magnetic strength × (1 + bass).
    let field = magnetic_strength * (0.6 + au.bass * 1.4);
    let needle = pow(spike_shape, 1.0 + field * 3.0 + lobe * 0.6) * (1.0 + field * 0.7)
        * (1.0 + lobe * (0.5 + magnetic_strength * 0.8) / (1.0 + field * 0.5));

    // Smooth value-noise flow
    let flow = valueNoise3(p * 2.0 + vec3<f32>(sin(t), cos(t), t * 0.5));

    let spike_displacement = (needle * 0.5 + flow * 0.2) * (1.0 - viscosity * 0.5);

    d = d - spike_displacement;

    // Idea — tip bulbs: the sharpened needles end in a small droplet.
    let bulb = smoothstep(0.78, 0.98, spike_shape) * 0.065 * (0.65 + magnetic_strength);
    d = d - bulb;

    // ── Idea (2026-11-30): labyrinth ridges. The Voronoi edges the seams
    // already glow along stand up between the needles — the pattern the
    // fluid makes before the field is strong enough to spike.
    let maze = exp(-max(v.y - v.x, 0.0) * 9.0) * (1.0 - spike_shape);
    d = d - maze * 0.12 * (0.35 + magnetic_strength) * (1.0 - lobe * 0.85);

    // Idea 2: chrono clock ring — 12 tapered tick spikes on the equator.
    // Fold the azimuth into the nearest tick sector and measure a tapered
    // round cone along the sector axis.
    let az = atan2(p.z, p.x);
    let sector = floor(az / TAU * 12.0 + 0.5);
    let sectorAngle = sector * TAU / 12.0;
    let qxz = rot2D(sectorAngle) * p.xz; // rotate tick axis onto +x
    let q = vec3<f32>(qxz.x, p.y, qxz.y);
    let sectorIdx = sector - floor(sector / 12.0) * 12.0;
    let isActive = 1.0 - step(0.5, abs(sectorIdx - ck.idx));
    let tickLen = 0.35 + isActive * ck.strike * (0.4 + au.bass * 0.3);
    let r0 = 1.3;
    let h = clamp((q.x - r0) / (tickLen + 0.2), 0.0, 1.0);
    let tickD = length(q - vec3<f32>(r0 + h * (tickLen + 0.2), 0.0, 0.0)) - mix(0.11, 0.015, h);
    var dRing = smin(d, tickD, 0.12);
    let tickMask = 1.0 - smoothstep(0.0, 0.12, tickD - d);

    // ── Idea 2 (2026-11-28): strike droplet pinch-off ───────────────────
    // Each strike pulls one bead off the lit tick's tip (Plateau–Rayleigh):
    // it necks, flies free, and is drawn back before the next hour.
    let dropD = length(p - ck.dropPos) - ck.dropRad;
    let dropMask = 1.0 - smoothstep(0.0, 0.08, dropD - dRing);
    dRing = smin(dRing, dropD, 0.13);

    // Mouse Interaction: Magnetic Dipole (held pointer)
    var d_final = dRing;
    if (u.zoom_config.w > 0.5) {
        let mouse_uv = u.zoom_config.yz; // 0 to 1, y=0 top
        let mouse_world = vec3<f32>((mouse_uv.x - 0.5) * 10.0, (0.5 - mouse_uv.y) * 10.0, 0.0);
        let dist_to_mouse = length(p - mouse_world);
        let pull = exp(-dist_to_mouse * 0.5) * magnetic_strength * 2.0;
        d_final = smin(d_final, dist_to_mouse - pull, 0.8);
    }

    var hit: MapHit;
    hit.d = d_final;
    hit.spike = spike_shape;
    hit.seam = v.y - v.x; // Idea 3: carried out for the seam glow
    hit.tick = tickMask;
    hit.litTick = tickMask * isActive * ck.strike;
    hit.drop = dropMask;
    hit.hand = lobe;
    return hit;
}

fn get_normal(p: vec3<f32>, time: f32, au: Audio, ck: Clock) -> vec3<f32> {
    let e = vec2<f32>(0.0015, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy, time, au, ck).d - map(p - e.xyy, time, au, ck).d,
        map(p + e.yxy, time, au, ck).d - map(p - e.yxy, time, au, ck).d,
        map(p + e.yyx, time, au, ck).d - map(p - e.yyx, time, au, ck).d
    );
    return normalize(n + vec3<f32>(1e-6));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) {
        return;
    }

    let fragCoord = vec2<f32>(f32(global_id.x), f32(global_id.y)) + 0.5;
    // No y negation: storage row 0 is the screen BOTTOM in Generative mode.
    let uv = (fragCoord - 0.5 * resolution) / resolution.y;

    let time = u.config.x;

    var au: Audio;
    au.bass = plasmaBuffer[0].x;
    au.mids = plasmaBuffer[0].y;
    au.treble = plasmaBuffer[0].z;
    let ck = makeClock(time);

    // Camera — pulled back from HEAD's 4.0 so the spiked silhouette and the
    // equatorial clock ring read against the void instead of filling the frame
    var ro = vec3<f32>(0.0, 0.0, CAM_DIST);
    let target_pt = vec3<f32>(0.0, 0.0, 0.0);

    // Mouse orbit (held pointer)
    if (u.zoom_config.w > 0.5) {
        let mouse_orbit_x = (u.zoom_config.y - 0.5) * PI * 2.0;
        // keep off the poles: cross(ww, up) is zero at ±PI/2
        let mouse_orbit_y = clamp((u.zoom_config.z - 0.5) * PI, -1.4, 1.4);
        let rotX = rot2D(mouse_orbit_y);
        let rotY = rot2D(-mouse_orbit_x);

        var temp_ro = vec3<f32>(0.0, 0.0, CAM_DIST);
        let yz = temp_ro.yz * rotX;
        temp_ro = vec3<f32>(temp_ro.x, yz.x, yz.y);
        let xz = temp_ro.xz * rotY;
        temp_ro = vec3<f32>(xz.x, temp_ro.y, xz.y);
        ro = temp_ro;
    }

    let ww = normalize(target_pt - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // Raymarching (needles break the unit Lipschitz bound, so under-step)
    var t = 0.0;
    var p = ro;
    var hitInfo: MapHit;
    var steps: i32 = MAX_STEPS;
    var hit = false;
    var minSeamGlow = 0.0;

    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * t;
        hitInfo = map(p, time, au, ck);
        let d = hitInfo.d;
        // Idea 3 (halo): near-miss rays pick up the seam glow they graze
        minSeamGlow = max(minSeamGlow, exp(-max(d, 0.0) * 6.0) * exp(-hitInfo.seam * 10.0));

        if (abs(d) < 0.001 * (1.0 + t)) {
            steps = i;
            hit = true;
            break;
        }
        if (t > FAR) {
            steps = i;
            break;
        }
        // short stride only near the fluid: far out the base sphere dominates
        t += d * select(MARCH_K, 0.55, d > 0.5);
    }

    let bioluminescence_intensity = u.zoom_params.w;
    var col = vec3<f32>(0.05, 0.05, 0.08); // Background
    var depth = 0.0; // far
    var alpha = 0.0;

    if (hit) {
        let n = get_normal(p, time, au, ck);

        // Lighting
        let l = normalize(vec3<f32>(1.0, 1.0, 2.0));
        let v = -rd;
        let h = normalize(l + v);

        let diff = max(dot(n, l), 0.0);
        let spec = pow(max(dot(n, h), 0.0), 32.0);
        let fresnel = pow(1.0 - max(dot(n, v), 0.0), 5.0);

        // Iridescent coloring based on fresnel and normal
        let iridescence_hue = fract(dot(n, vec3<f32>(0.5)) * 0.5 + time * 0.1);
        let iridescence = hue2rgb(iridescence_hue) * fresnel;

        // Fake Ambient Occlusion based on steps (rescaled to HEAD's 0.55 march
        // so the shorter stride does not darken the whole core)
        let ao = clamp(1.0 - f32(steps) * (MARCH_K / 0.55) / f32(MAX_STEPS), 0.0, 1.0);

        // Base metallic color
        let mat_col = vec3<f32>(0.1, 0.12, 0.15) * diff + spec * vec3<f32>(1.0) + iridescence * 2.0;

        // Idea 3: seam-routed bioluminescence. The cyan glow lives on the
        // Voronoi seams (F2 − F1 → 0) between spikes, pooled in the valleys,
        // with bands that run outward from each seam, paced by mids.
        let valley = saturate(1.0 - hitInfo.spike * 2.0);
        let seamLine = exp(-hitInfo.seam * 14.0);
        let seamPulse = 0.6 + 0.4 * sin(hitInfo.seam * 30.0 - time * (2.0 + au.mids * 4.0));
        let bio_color = vec3<f32>(0.0, 0.8, 1.0) * (seamLine * seamPulse + valley * 0.35);
        // Idea 1 (field hand): the magnetised lobe also draws light into its seams
        let bio = bio_color * bioluminescence_intensity * (1.0 + au.bass * 2.0) * ao
            * (1.0 + hitInfo.hand * 0.9);

        // Idea 2: clock ring — brushed bezel ticks, the active tick strikes amber
        let tickMetal = vec3<f32>(0.55, 0.5, 0.42) * (diff * 0.6 + spec) * hitInfo.tick;
        let tickGlow = vec3<f32>(1.0, 0.55, 0.15) * hitInfo.litTick * (2.0 + au.treble * 3.0);

        col = mat_col * ao + bio + tickMetal * ao + tickGlow;

        // Idea — equatorial current sheet in the gaps between clock ticks.
        let equator = exp(-p.y * p.y * 90.0) * (1.0 - hitInfo.tick);
        col += vec3<f32>(0.55, 0.9, 1.0) * equator * (0.18 + au.mids * 0.12) * (0.4 + fresnel);

        // Idea 2 (strike droplet): the freed bead carries the hour's amber heat
        col += vec3<f32>(1.0, 0.6, 0.18) * hitInfo.drop * (0.5 + ck.strike * 1.2 + au.treble) * (0.35 + fresnel);

        // ── Idea 3 (2026-11-28): studio softbox reflections ─────────────
        // Ferrofluid is a black liquid mirror: a vertical strip light and an
        // overhead panel slide along every needle flank, stronger at grazing.
        let refl = reflect(rd, n);
        let strip = smoothstep(0.17, 0.05, abs(refl.x - 0.66))
            * smoothstep(-0.55, -0.1, refl.y) * smoothstep(0.8, 0.45, refl.y);
        let panel = smoothstep(0.70, 0.86, refl.y) * smoothstep(0.6, 0.3, abs(refl.x + 0.25));
        let boxes = strip * vec3<f32>(0.75, 0.88, 1.0) + panel * vec3<f32>(1.0, 0.9, 0.76);
        col += boxes * (0.08 + 0.92 * fresnel) * 3.0 * ao * (1.0 - hitInfo.tick);

        // ── Idea (2026-11-30): tick meniscus. The fluid wets each metal tick.
        // The contact line is where the tick mask is half on: a dark fillet
        // and a thin bright climb.
        let contact = smoothstep(0.18, 0.42, hitInfo.tick) * (1.0 - smoothstep(0.55, 0.82, hitInfo.tick));
        col *= 1.0 - contact * 0.45;
        col += vec3<f32>(0.65, 0.82, 1.0) * contact * fresnel * 1.1;

        // Depth: near = 1
        depth = clamp(1.0 - (t - 0.1) / (FAR - 0.1), 0.0, 1.0);
        alpha = clamp(1.0 - 0.25 * fresnel, 0.0, 1.0);
    } else {
        // Background: faint seam halo around the silhouette
        let halo = vec3<f32>(0.0, 0.5, 0.7) * minSeamGlow * bioluminescence_intensity * 0.25;
        col = col + halo;
        alpha = clamp(minSeamGlow * bioluminescence_intensity * 0.3, 0.0, 0.6);
    }

    var display = acesToneMap(max(col, vec3<f32>(0.0)));

    let store_coord = vec2<i32>(global_id.xy);

    // ── Idea 11 (2026-12-07): strike-ember trail ─────────────────────────
    // The pinched-off droplet is a hot bead in flight: where it (or the
    // struck tick) has just been, a cooling amber ember is left behind.
    // A holds ACES display colour, so C is used in display space. Only warm
    // history counts; the ember keeps HOW BRIGHT that pixel was (×0.9 per
    // frame) and shows it in ember amber, and only where it is brighter than
    // this frame — a static pixel can never be lifted (its ember is 0.9× its
    // own luma), a zero C adds nothing, and a foreign C that is not warm is
    // ignored; anything warm decays ×0.9 per frame (bounded).
    let cMax = vec2<i32>(resolution) - vec2<i32>(1);
    let prev = textureLoad(dataTextureC, clamp(store_coord, vec2<i32>(0), cMax), 0);
    let LW = vec3<f32>(0.2126, 0.7152, 0.0722);
    // The ember only lives along this hour's flight line (lit tick → furthest
    // reach of the bead): distance from the view ray to that segment.
    let flightDir = normalize(vec3<f32>(ck.dropPos.x, 0.0, ck.dropPos.z) + vec3<f32>(1e-5, 0.0, 0.0));
    let w0 = ro - flightDir * 1.3;
    let bq = dot(rd, flightDir);
    let dq = dot(rd, w0);
    let eq = dot(flightDir, w0);
    let den = max(1.0 - bq * bq, 1e-4);
    let sSeg = clamp((eq - bq * dq) / den, 0.0, 1.9);
    let tRay = max(bq * sSeg - dq, 0.0);
    let lineDist = length(w0 + rd * tRay - flightDir * sSeg);
    let nearFlight = 1.0 - smoothstep(0.18, 0.45, lineDist);
    let warm = smoothstep(0.10, 0.25, prev.r - prev.b) * step(prev.b, prev.g) * step(prev.g, prev.r) * nearFlight;
    let emberL = dot(prev.rgb, LW) * 0.9 * warm;
    let gain = emberL - dot(display, LW);
    if (gain > 0.004) {
        // ember amber, normalised to luma 1, reddening as it cools
        let cooling = saturate(emberL * 1.6);
        let amber = mix(vec3<f32>(1.0, 0.36, 0.08) / 0.4651, vec3<f32>(1.0, 0.62, 0.25) / 0.6823, cooling);
        let ember = min(amber * emberL, vec3<f32>(1.0));
        display = max(display, mix(display, ember, smoothstep(0.004, 0.06, gain)));
        alpha = max(alpha, saturate(emberL * 1.5));
    }

    textureStore(writeTexture, store_coord, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, store_coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, store_coord, vec4<f32>(display, alpha));
}
