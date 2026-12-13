// ═══════════════════════════════════════════════════════════════════
//  Bioluminescent Aether-Jellyfish Swarm
//  Category: generative
//  Features: audio-reactive, mouse-driven, temporal, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-12-13
//  Ideas: bell-contraction jet propulsion pulsing per cell; stinger-tip glow
//         at tentacle endpoints; startle flash on strong mouse repulsion;
//         aequorin->GFP margin photocytes (32 green granules on the bell rim
//         re-emitting the blue aequorin light at 509 nm, flaring on each stroke);
//         nerve-net conduction pulse (a light front runs root-to-stinger down
//         every tentacle after each stroke is triggered);
//         gastrovascular canals (8 radial canals + a margin ring canal, nutrient light
//         flowing to the rim); nematocyst batteries (beaded stinging-cell clusters on the
//         tentacles that flare as the nerve front passes); Atolla burglar-alarm pinwheel
//         (spiralling light arms fired by pointer startle and by click waves)
//  Rescue 2026-12-13: pointer y was mirrored (mouse_pos.y = -ndc.y); clicks were never read
//  A packing: display RGBA (temporal color history)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Swarm Density, y=Propulsion Speed, z=Bioluminescence Intensity, w=Tentacle Length

// Math and Hash Functions
const PI: f32 = 3.14159265359;

fn hash1(n: f32) -> f32 {
    return fract(sin(n) * 43758.5453123);
}

fn hash33(p3_in: vec3<f32>) -> vec3<f32> {
    var p3 = fract(p3_in * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

// 3D Simplex Noise (simplified version for organic perturbation)
fn snoise(x: vec3<f32>) -> f32 {
    let p = floor(x);
    let f = fract(x);
    let f_smooth = f * f * (vec3<f32>(3.0) - vec2<f32>(2.0).xxx * f);
    let n = p.x + p.y * 157.0 + p.z * 113.0;

    let v1 = mix(hash1(n + 0.0), hash1(n + 1.0), f_smooth.x);
    let v2 = mix(hash1(n + 157.0), hash1(n + 158.0), f_smooth.x);
    let v3 = mix(hash1(n + 113.0), hash1(n + 114.0), f_smooth.x);
    let v4 = mix(hash1(n + 270.0), hash1(n + 271.0), f_smooth.x);

    let res1 = mix(v1, v2, f_smooth.y);
    let res2 = mix(v3, v4, f_smooth.y);
    return mix(res1, res2, f_smooth.z) * 2.0 - 1.0;
}

// Rotations
fn rotX(angle: f32) -> mat3x3<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return mat3x3<f32>(
        1.0, 0.0, 0.0,
        0.0, c, -s,
        0.0, s, c
    );
}

fn rotY(angle: f32) -> mat3x3<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return mat3x3<f32>(
        c, 0.0, s,
        0.0, 1.0, 0.0,
        -s, 0.0, c
    );
}

fn rotZ(angle: f32) -> mat3x3<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return mat3x3<f32>(
        c, -s, 0.0,
        s, c, 0.0,
        0.0, 0.0, 1.0
    );
}

// SDF Functions
fn sdSphere(p: vec3<f32>, s: f32) -> f32 {
    return length(p) - s;
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// ═══ ACES Tone Mapping ═══
// Narkowicz ACES fit. The Hable-shaped curve this file used had no exposure
// gain (1.0 -> 0.24, 0 -> 0.063), so without the old double gamma the swarm
// sat in a dim grey wash.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ Bioluminescent Glow ═══
// Aequorin quantum yield η≈0.28, peak λ≈469nm
fn bioluminescentGlow(intensity: f32) -> vec3<f32> {
    let aequorin = vec3<f32>(0.0, 0.7, 1.0);
    let highInt = vec3<f32>(0.5, 1.0, 0.3);
    return mix(aequorin, highInt, clamp(intensity - 0.5, 0.0, 1.0)) * intensity;
}

// Swim cycle phase at which the margin pacemakers fire: just before the power stroke
// (bellRadius starts shrinking at swimPhase angle PI/2).
const PACEMAKER_PHASE: f32 = 1.3208;

// Wrapped age of the current swim cycle since the last pacemaker fire, in [0,1).
fn pacemakerAge(phi: f32) -> f32 {
    return fract((phi - PACEMAKER_PHASE) / (2.0 * PI));
}

struct SceneSample {
    d: f32,
    mat: f32,
    tip: f32,       // distance to nearest stinger tip
    repulse: f32,   // mouse repulsion magnitude
    bellR: f32,     // current bell radius
    phi: f32,       // swim-cycle phase angle of this cell
    lp: vec3<f32>,  // jelly-local position (y = 0 at the tentacle roots)
    tentLen: f32,   // in-cell tentacle length
    cc: vec3<f32>,  // cell centre in the swirled frame (same frame as the pointer / click positions)
};

// Jellyfish Body Modeling
// Returns (distance, distance-to-nearest-tentacle-tip, bell radius, swim phase
// angle) so shading can pick up stinger-tip proximity and the bell margin
// without re-deriving the geometry.
fn mapJellyfish(p_in: vec3<f32>, cell_id: vec3<f32>, t: f32, audio_propulsion: f32, tentacle_length: f32) -> vec4<f32> {
    var p = p_in;

    // Perturb points slightly to simulate organic breathing/pulse
    let noise_val = snoise(p * 2.0 + t * 0.5) * 0.05 * audio_propulsion;
    p += noise_val;

    // Bell-contraction jet propulsion: the bell pulses between a contracted
    // and relaxed radius per cell (thrust/coast swim cycle), instead of a
    // fixed sphere, so the swarm visibly swims by contraction.
    let phi = t * 1.6 + cell_id.x * 6.283 + cell_id.y * 3.14159;
    let swimPhase = sin(phi);
    let contraction = 0.5 + 0.5 * swimPhase;
    let bellRadius = mix(0.32, 0.42, contraction) + audio_propulsion * 0.03;

    // Bell (main body)
    let bell_sphere = sdSphere(p - vec3<f32>(0.0, 0.2, 0.0), bellRadius);

    // Create the hollow underneath of the bell using a subtracted sphere
    let hollow_sphere = sdSphere(p - vec3<f32>(0.0, -0.1, 0.0), bellRadius * 0.875);
    let bell = max(bell_sphere, -hollow_sphere);

    // Central bioluminescent core
    let core = sdSphere(p - vec3<f32>(0.0, 0.2, 0.0), 0.15);

    // Combine bells and core softly
    var d = smin(bell, core, 0.1);

    // Simple tentacles using capsules and smin (length passed in, clamped to the cell)

    // Use noise to animate tentacles
    let wave = sin(p.y * 3.0 - t * 2.0 + cell_id.x * 10.0) * 0.1;
    let wave2 = cos(p.y * 2.5 - t * 1.5 + cell_id.y * 10.0) * 0.1;

    let tip1 = vec3<f32>(0.1 + wave, -tentacle_length, wave2);
    let tip2 = vec3<f32>(-0.1 + wave2, -tentacle_length, wave);
    let tip3 = vec3<f32>(wave, -tentacle_length, -wave2);
    let tip4 = vec3<f32>(-wave2, -tentacle_length, -wave);

    let t1 = sdCapsule(p, vec3<f32>(0.1, 0.0, 0.0), tip1, 0.02);
    let t2 = sdCapsule(p, vec3<f32>(-0.1, 0.0, 0.0), tip2, 0.02);
    let t3 = sdCapsule(p, vec3<f32>(0.0, 0.0, 0.1), tip3, 0.02);
    let t4 = sdCapsule(p, vec3<f32>(0.0, 0.0, -0.1), tip4, 0.02);

    let tentacles = min(min(t1, t2), min(t3, t4));

    d = smin(d, tentacles, 0.05);

    // Stinger-tip glow support: distance from this sample point to the
    // nearest tentacle endpoint, used later by bioluminescentGlow() in shading.
    let tipDist = min(min(length(p - tip1), length(p - tip2)), min(length(p - tip3), length(p - tip4)));

    return vec4<f32>(d, tipDist, bellRadius, phi);
}

// Global scene mapping (Swarm domain repetition)
// Returns (distance, materialId, tipProximity, repulseMagnitude).
fn mapScene(pos: vec3<f32>, t: f32, mids: f32, bass: f32) -> SceneSample {
    // Determine grid size based on Swarm Density parameter
    let density = u.zoom_params.x;
    let spacing = mix(5.0, 1.5, density / 30.0); // Larger density -> smaller spacing

    // Apply a slow overarching swirl to the space
    let g_rot = rotY(t * 0.05);
    let p_space = pos * g_rot;

    // Domain repetition for swarm
    let cell_center = floor(p_space / spacing + vec3<f32>(0.5)) * spacing;
    var local_p = p_space - cell_center;

    // Unique properties per cell
    let cell_id = cell_center;
    let hash = hash33(cell_id);

    // Mouse Interaction
    let mouse = vec2<f32>(u.zoom_config.y, u.zoom_config.z) * 2.0 - 1.0;
    // rd = (uv.x, -uv.y, -1) with generative row 0 at the screen bottom: world -y is the screen top,
    // and the pointer's y runs from the screen top, so world y = +ndc.y (HEAD had -ndc.y: mirrored).
    let mouse_pos = vec3<f32>(mouse.x * 5.0, mouse.y * 5.0, 0.0);

    let dist_to_mouse = length(cell_center - mouse_pos);
    let repulse = normalize(cell_center - mouse_pos + vec3<f32>(0.001)) * (1.0 / (1.0 + dist_to_mouse * 1.5));
    let repulseMag = length(repulse);

    // Add movement and drift
    // Mids widen the wander instead of scaling absolute time (t * (1 + mids)
    // jumps the phase of every jelly whenever the mids level changes).
    let propulsion_speed = u.zoom_params.y;
    let wander = 0.5 * (1.0 + mids * 0.5);
    let audio_val = bass * 0.5 + 0.5; // Audio influences pulsing

    let drift_x = sin(t * propulsion_speed + hash.x * 10.0) * wander;
    let drift_y = cos(t * propulsion_speed * 0.8 + hash.y * 10.0) * wander + fract(t * propulsion_speed * 0.2 + hash.y) * spacing;
    let drift_z = sin(t * propulsion_speed * 1.1 + hash.z * 10.0) * wander;

    let drift_offset = vec3<f32>(drift_x, drift_y, drift_z) + repulse * 2.0;

    // Wrap around vertical axis to keep swarm continuous
    local_p = local_p - drift_offset;
    local_p = local_p - floor(local_p / spacing + vec3<f32>(0.5)) * spacing;

    // Rotate jelly slightly to face movement direction
    let dir = normalize(vec3<f32>(drift_x, 1.0, drift_z));

    // Evaluate geometry for this cell
    // Domain repetition cuts anything past the cell wall, so tentacles longer
    // than the cell were chopped and their stinger tips never rendered.
    let tentLen = min(u.zoom_params.w, spacing * 0.5 - 0.08);
    let jelly = mapJellyfish(local_p, hash, t, audio_val, tentLen);

    // Material ID: 1.0 for jelly
    var s: SceneSample;
    s.d = jelly.x;
    s.mat = 1.0;
    s.tip = jelly.y;
    s.repulse = repulseMag;
    s.bellR = jelly.z;
    s.phi = jelly.w;
    s.lp = local_p;
    s.tentLen = tentLen;
    s.cc = cell_center;
    return s;
}

// Raymarching
fn raymarch(ro: vec3<f32>, rd: vec3<f32>, t: f32, mids: f32, bass: f32) -> vec2<f32> {
    var dO = 0.0;
    var mat_id = 0.0;
    for(var i=0; i<80; i++) {
        let p = ro + rd * dO;
        let dS = mapScene(p, t, mids, bass);
        dO += dS.d;
        mat_id = dS.mat;
        if(dO > 50.0 || abs(dS.d) < 0.01) { break; }
    }
    if (dO > 50.0) { return vec2<f32>(-1.0, 0.0); }
    return vec2<f32>(dO, mat_id);
}

// Normals
fn getNormal(p: vec3<f32>, t: f32, mids: f32, bass: f32) -> vec3<f32> {
    let e = vec2<f32>(0.01, 0.0);
    let n = vec3<f32>(
        mapScene(p + e.xyy, t, mids, bass).d - mapScene(p - e.xyy, t, mids, bass).d,
        mapScene(p + e.yxy, t, mids, bass).d - mapScene(p - e.yxy, t, mids, bass).d,
        mapScene(p + e.yyx, t, mids, bass).d - mapScene(p - e.yyx, t, mids, bass).d
    );
    return normalize(n);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    let tex_coords = vec2<i32>(id.xy);

    if (tex_coords.x >= i32(dims.x) || tex_coords.y >= i32(dims.y)) { return; }

    let res = vec2<f32>(f32(dims.x), f32(dims.y));
    let uv = (vec2<f32>(tex_coords) - 0.5 * res) / res.y;
    let uv_01 = vec2<f32>(tex_coords) / res;

    let time = u.config.x;

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Camera setup
    let ro = vec3<f32>(0.0, 0.0, 8.0);
    // Pixel rows grow downward; flip y so bells are up and tentacles trail below.
    let rd = normalize(vec3<f32>(uv.x, -uv.y, -1.0));

    let rm = raymarch(ro, rd, time, mids, bass);
    let dist = rm.x;
    let mat = rm.y;

    // Background - Deep liquid abyss
    let bg_color = vec3<f32>(0.01, 0.02, 0.05) + length(uv) * 0.02;
    var final_color = bg_color;

    if (dist > 0.0) {
        let p = ro + rd * dist;
        let n = getNormal(p, time, mids, bass);

        let light_pos = vec3<f32>(0.0, 10.0, 10.0);
        let l = normalize(light_pos - p);
        let view_dir = normalize(ro - p);

        // Lighting
        let dif = max(dot(n, l), 0.0);

        // Subsurface scattering effect (Bioluminescence)
        let sss = pow(1.0 - max(dot(n, view_dir), 0.0), 3.0);

        let bio_intensity = u.zoom_params.z;
        let audio_pulse = bass * 0.5 + 0.5;

        // Dynamic bioluminescent colors with aequorin-like glow
        let base_col = mix(vec3<f32>(0.0, 0.8, 1.0), vec3<f32>(0.8, 0.0, 1.0), sin(p.y + time) * 0.5 + 0.5);
        let bio_glow = base_col * sss * bio_intensity * (0.8 + 0.6 * audio_pulse);
        let aequorin_glow = bioluminescentGlow(sss * bio_intensity * audio_pulse);
        final_color = mix(bg_color, bio_glow + aequorin_glow + vec3<f32>(dif * 0.1), sss * 0.8 + 0.2);
        // Translucent mesoglea body: the face-on bell was only ~2% lit (sss
        // vanishes there), so at silence the swarm read as rim outlines on a
        // flat wash. Give the bell interior its own key-lit glow.
        let bodyLum = (0.35 + 0.65 * dif) * (0.6 + 0.4 * audio_pulse);
        final_color += base_col * bio_intensity * 0.3 * bodyLum;

        // Re-evaluate the scene once at the hit point to pick up stinger-tip
        // proximity and repulsion strength for the two ideas below.
        let sceneAtHit = mapScene(p, time, mids, bass);
        let tipProximity = sceneAtHit.tip;
        let repulseMag = sceneAtHit.repulse;

        // Stinger-tip glow: brighten tentacle endpoints with the same
        // aequorin glow function used on the bell.
        let stingerGlow = exp(-tipProximity * 45.0);
        final_color += bioluminescentGlow(stingerGlow * bio_intensity * 0.8) * 1.2;

        // Startle flash: a jellyfish pushed hard by the mouse repulsion
        // flashes its bell instead of only being shoved aside.
        let startle = smoothstep(0.35, 0.85, repulseMag);
        final_color += bioluminescentGlow(startle * bio_intensity) * 1.1;

        // Aequorin -> GFP: photocyte granules ring the bell margin (the circle
        // where the outer and hollow spheres meet, solved analytically) and
        // re-emit the bell's blue aequorin light as 509 nm green, flaring as
        // the pacemakers fire each stroke.
        let lp = sceneAtHit.lp;
        let bellR = sceneAtHit.bellR;
        let hollowR = bellR * 0.875;
        let rimY = (0.03 - (bellR * bellR - hollowR * hollowR)) / 0.6;
        let rimRho = sqrt(max(hollowR * hollowR - (rimY + 0.1) * (rimY + 0.1), 0.0));
        let sector = 2.0 * PI / 32.0;
        let az = atan2(lp.z, lp.x);
        let aLocal = (fract(az / sector + 0.5) - 0.5) * sector;
        let rhoP = length(lp.xz);
        let gq = vec3<f32>(rhoP * cos(aLocal) - rimRho, lp.y - rimY, rhoP * sin(aLocal));
        let granule = exp(-dot(gq, gq) * 2500.0);
        let age = pacemakerAge(sceneAtHit.phi);
        let fire = exp(-age * 12.0) + exp(-(1.0 - age) * 40.0) * 0.5;
        let aequorinIn = bio_intensity * audio_pulse * (0.35 + sss);
        final_color += vec3<f32>(0.25, 1.0, 0.35) * granule * aequorinIn * (0.25 + fire * (1.2 + bass));

        // Nerve-net conduction: each fire launches a light front from the
        // tentacle roots that reaches the stingers about 0.6 of a cycle later.
        let along = clamp(-lp.y / max(sceneAtHit.tentLen, 0.1), 0.0, 1.0);
        let onTentacle = smoothstep(-0.04, -0.12, lp.y);
        let front = age * 1.7;
        let pulse = exp(-(along - front) * (along - front) * 160.0) * (1.0 - smoothstep(0.85, 1.0, age));
        final_color += bioluminescentGlow(pulse * onTentacle * bio_intensity * (0.5 + 0.4 * audio_pulse)) * 1.3;

        let cc = sceneAtHit.cc;
        let cellH = hash1(dot(cc, vec3<f32>(12.9898, 78.233, 37.719)));
        let onBell = smoothstep(rimY - 0.04, rimY + 0.02, lp.y);
        let polar = atan2(rhoP, lp.y - 0.2);
        let polN = clamp(polar / max(atan2(rimRho, rimY - 0.2), 0.3), 0.0, 1.2);

        // IDEA 6: gastrovascular canals. 8 radial canals from the apex to a ring canal on the margin; nutrient
        // light flows apex-to-margin at a constant rate, and the ring flares with each stroke's fire.
        let canalSector = 2.0 * PI / 8.0;
        let aC = (fract(az / canalSector + 0.5) - 0.5) * canalSector;
        let canalD = abs(aC) * max(rhoP, 0.02);
        let canal = exp(-canalD * canalD * 6900.0) * onBell * smoothstep(0.12, 0.35, polN);
        let flow = pow(0.5 + 0.5 * cos((polN * 2.5 - time * 0.4 + cellH) * 2.0 * PI), 3.0);
        let dRim = length(vec2<f32>(rhoP - rimRho, lp.y - rimY));
        let ringCanal = exp(-dRim * dRim * 1600.0);
        final_color += vec3<f32>(0.3, 0.85, 1.0) * (canal * (0.5 + 1.2 * flow) + ringCanal * (0.4 + 1.0 * fire)) * aequorinIn * 2.0;

        // IDEA 7: nematocyst batteries. Bead-like stinging-cell clusters on the tentacles, dim at rest,
        // flaring bead by bead as the nerve-net front passes.
        let bead = pow(0.5 + 0.5 * cos(lp.y * 48.0 + cellH * 6.2832), 8.0);
        final_color += bioluminescentGlow(bead * onTentacle * bio_intensity * (0.4 + 2.2 * pulse)) * 1.6;

        // IDEA 8: Atolla burglar-alarm pinwheel. The pointer startle (above) and click waves fire five light arms
        // spiralling around the bell at a constant rate. A click is an arrival-gated wave: 9 units/s plus a per-jelly lag.
        var alarm = startle;
        let rippleCount = min(u32(u.config.y), 50u);
        for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
            let rp = u.ripples[ri];
            let rAge = time - rp.z;
            if (rAge <= 0.0 || rAge > 5.0) { continue; }
            let cw = vec3<f32>((rp.x * 2.0 - 1.0) * 5.0, (rp.y * 2.0 - 1.0) * 5.0, 0.0);
            let wd = length(cc - cw);
            let a = rAge - (wd / 9.0 + cellH * 0.3);
            if (a > 0.0) {
                alarm += smoothstep(0.0, 0.12, a) * exp(-a * 0.9) * exp(-wd * 0.06);
            }
        }
        alarm = min(alarm, 1.5);
        let arms = pow(0.5 + 0.5 * cos(az * 5.0 - rhoP * 16.0 + time * 5.0), 3.0);
        final_color += vec3<f32>(0.6, 0.85, 1.0) * (arms * onBell + ringCanal * 0.8) * alarm * bio_intensity * 3.0;

        // Fog/Depth fade
        final_color = mix(final_color, bg_color, clamp(dist / 45.0, 0.0, 1.0));
    } else {
        // Volumetric pass in empty space using noise to represent aether
        var v_col = vec3<f32>(0.0);
        for(var i=0; i<10; i++) {
            let p = ro + rd * f32(i) * 2.0;
            let val = snoise(p * 0.5 + time * 0.2);
            v_col += vec3<f32>(0.0, 0.5, 1.0) * max(0.0, val) * 0.01;
        }
        v_col += vec3<f32>(treble * 0.3, treble * 0.2, treble * 0.5) * snoise(ro * 0.8 + rd * 5.0 + time * 0.5) * 0.05;
        final_color += v_col;
    }

    // Chromatic aberration
    let caStr = 0.003 * (1.0 + bass) + dist * 0.001;
    final_color = vec3<f32>(final_color.r + caStr, final_color.g, final_color.b - caStr * 0.5);

    // ACES tone mapping (the presenter already gamma-encodes, so no pow(1/2.2)
    // here; clamp first so the blue shift can't feed ACES a negative)
    final_color = acesToneMap(max(final_color, vec3<f32>(0.0)));

    // Temporal feedback — exact previous-frame state, no filtering
    let prev = textureLoad(dataTextureC, tex_coords, 0);
    let decay = 0.96;
    let temporal = mix(prev.rgb * decay, final_color, 0.25);

    // Semantic alpha: jelly coverage. length(temporal)*1.2 never cleared its
    // 0.2 floor in this dark scene, so the whole swarm composited at 20%.
    let cover = select(0.0, 0.92, dist > 0.0);
    let alpha = clamp(max(cover, length(temporal) * 2.5), 0.25, 0.95);

    // Real hit depth (0 = camera-near, 1 = background/no hit)
    let depthVal = select(1.0, clamp(dist / 30.0, 0.0, 0.995), dist > 0.0);

    textureStore(dataTextureA, tex_coords, vec4<f32>(temporal, alpha));
    textureStore(writeTexture, tex_coords, vec4<f32>(temporal, alpha));
    textureStore(writeDepthTexture, id.xy, vec4<f32>(depthVal, 0.0, 0.0, 0.0));
}
