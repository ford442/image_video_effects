// ═══════════════════════════════════════════════════════════════════
//  Chrono-Kinetic Fractal Engine
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-08, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: torsion-shaft filaments threading the stacked gear volumes; flyball-governor flare spokes pulsing at high kinetic speed; amber-past temporal depth haze; time-dilation lens ring; gear-oil bead at the torus/octahedron neck; ruby pivots on the octahedron vertices; jewel setting cups; hairspring coils; pallet-strike afterglow (struck steel cools red, C read); perlage graining on the plates
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = −(strike heat) − 1e-4 (C.a < 0 marks own history;
//             writeTexture alpha unchanged)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Complexity, .y = Warp Strength, .z = Iridescence, .w = Kinetic Speed

const PI: f32 = 3.14159265;
const MAX_STEPS: i32 = 100;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 100.0;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Rotates in 4D (XY and ZW planes, basically handling a vec4)
fn rot4(p: vec4<f32>, a1: f32, a2: f32) -> vec4<f32> {
    var p2 = p;
    p2 = vec4<f32>(rot(a1) * p2.xy, p2.zw);
    p2 = vec4<f32>(p2.xy, rot(a2) * p2.zw);
    return p2;
}

// Distance Functions
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * h * k * (1.0 / 6.0);
}

fn sdTorus(p: vec3<f32>, t: vec2<f32>) -> f32 {
  let q = vec2<f32>(length(p.xz) - t.x, p.y);
  return length(q) - t.y;
}

fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
  var p2 = abs(p);
  let m = p2.x + p2.y + p2.z - s;
  var q: vec3<f32>;
  if (3.0 * p2.x < m) { q = p2; }
  else if (3.0 * p2.y < m) { q = vec3<f32>(p2.y, p2.z, p2.x); }
  else if (3.0 * p2.z < m) { q = vec3<f32>(p2.z, p2.x, p2.y); }
  else { return m * 0.57735027; }

  let k = clamp(0.5 * (q.z - q.y + s), 0.0, s);
  return length(vec3<f32>(q.x, q.y - s + k, q.z - k));
}

// Set by map() at the surface sample. Captured before calcNormal overwrites them.
var<private> g_oil: f32;
var<private> g_jewel: f32;
var<private> g_cup: f32;
var<private> g_spring: f32;
var<private> g_plate: vec3<f32>; // Idea 10: layer-local position of the last gear layer (perlage)

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn map(p: vec3<f32>) -> vec3<f32> {
    var pos = p;
    let t = u.config.x * u.zoom_params.w;

    let audio = plasmaBuffer[0].xyz;
    let audio_burst = audio.x * 0.18;

    // Mouse Interaction (Gravity Well / Time-dilation)
    // Mouse y flipped to match the upright uv below.
    let mouse = vec2<f32>(u.zoom_config.y * 2.0 - 1.0, 1.0 - u.zoom_config.z * 2.0);
    // Remap mouse to same space as pos
    let aspect = u.config.z / u.config.w;
    let m_pos = vec3<f32>(mouse.x * aspect, mouse.y, 0.0) * 5.0; // Scale to scene

    let dist_to_mouse = length(pos.xy - m_pos.xy);
    let warp_strength = u.zoom_params.y;
    let warp_factor = exp(-dist_to_mouse * 0.5) * warp_strength;

    // Apply Twist based on mouse proximity
    pos = vec3<f32>(rot(warp_factor * 5.0 + t) * pos.xy, pos.z);

    // Fractal space folding
    let spacing = vec3<f32>(4.0);
    pos = pos - spacing * floor(pos / spacing) - spacing * 0.5;

    // 4D Rotation applied to 3D space with an imaginary W dimension
    var p4 = vec4<f32>(pos, 1.0);
    p4 = rot4(p4, t * 0.5, t * 0.3);
    pos = p4.xyz;

    var orbit_trap = 100.0;
    var escapement_trap = 0.0;

    // Rescue: the JSON slider spans 0.1..5 (default 1) but the code assumed
    // 0..1, so the default already hit the 7-layer clamp (flat grey).
    let complexity = i32(round(u.zoom_params.x)) + 2;
    let max_i = clamp(complexity, 2, 7);

    var d = 100.0;
    g_oil = 0.0;
    g_jewel = 0.0;
    g_cup = 0.0;
    g_spring = 0.0;

    // Procedural Temporal Gears
    for(var i = 0; i < max_i; i++) {
        let fi = f32(i);
        pos = abs(pos) - vec3<f32>(0.5 + audio_burst);

        // Idea 2: adjacent gear layers reverse and carry a small elastic backlash lag.
        let gear_direction = select(-1.0, 1.0, (i % 2) == 0);
        let backlash = sin(t * 2.1 + fi * 1.7) * (0.06 + 0.025 * fi) *
            (0.35 + 0.65 * abs(cos(t * 0.5 + fi)));
        let gear_phase = gear_direction * t * (0.18 + fi * 0.035) + fi * 0.5 + backlash;
        pos = vec3<f32>(rot(gear_phase) * pos.xy, pos.z);
        pos = vec3<f32>(pos.x, rot(-gear_phase * 0.72) * pos.yz);

        // Idea 1: angular teeth and a pallet contact articulate each temporal torus.
        let gear_angle = atan2(pos.z, pos.x);
        let tooth_count = 10.0 + fi * 2.0;
        let tooth_phase = abs(fract(gear_angle / (2.0 * PI) * tooth_count) - 0.5);
        let tooth = 1.0 - smoothstep(0.22, 0.46, tooth_phase);
        // Rescue: deeper layers shrink so high Complexity no longer fills the
        // whole repeat cell (camera ended up inside the SDF = flat grey).
        let layer_scale = pow(0.72, fi);
        let t_d = sdTorus(pos, vec2<f32>((1.0 + sin(t + fi) * 0.2) * layer_scale, 0.075 + tooth * 0.035));
        let o_d = sdOctahedron(pos, 0.8 * layer_scale);
        let pallet_phase = abs(sin(gear_angle - gear_phase * 1.6));
        let pallet_contact = (1.0 - smoothstep(0.02, 0.12, pallet_phase)) *
            exp(-abs(t_d) * 35.0);
        escapement_trap = max(escapement_trap, pallet_contact);

        // Complex boolean with smin
        let step_d = smin(t_d, o_d, 0.2);
        d = smin(d, step_d, 0.3);
        // ── Idea: gear oil. The neck where the torus and the octahedron meet.
        // Far layers (large step_d) do not light it.
        g_oil = max(g_oil, exp(-abs(t_d - o_d) * 16.0) * exp(-abs(step_d) * 10.0));
        // ── Idea: jewel pivots. The six vertices of this layer's octahedron.
        let pivot = 0.8 * layer_scale;
        let tipA = length(abs(pos) - vec3<f32>(pivot, 0.0, 0.0));
        let tipB = length(abs(pos) - vec3<f32>(0.0, pivot, 0.0));
        let tipC = length(abs(pos) - vec3<f32>(0.0, 0.0, pivot));
        let tip = min(tipA, min(tipB, tipC));
        g_jewel = max(g_jewel, exp(-tip * tip * 55.0));
        // ── Idea (2026-11-30): jewel setting. A dark cup just outside the ruby.
        g_cup = max(g_cup, exp(-abs(tip - 0.06) * 32.0) * exp(-abs(step_d) * 8.0));
        // ── Idea (2026-11-30): hairspring. An Archimedean coil in the gear plane.
        // Kinetic Speed adds turns.
        let sprR = length(pos.xz);
        let coil = abs(fract(sprR * (5.5 + u.zoom_params.w) - atan2(pos.z, pos.x) * 0.15915494) - 0.5);
        let spring = exp(-coil * 20.0) * smoothstep(0.04, 0.1, sprR) * exp(-sprR * 1.2) * exp(-abs(pos.y) * 10.0);
        g_spring = max(g_spring, spring * exp(-abs(step_d) * 5.0));

        orbit_trap = min(orbit_trap, length(pos));
        g_plate = pos;
    }

    return vec3<f32>(d, orbit_trap, escapement_trap);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.5773 * 0.001;
    return normalize(e.xyy * map(p + e.xyy).x +
                     e.yyx * map(p + e.yyx).x +
                     e.yxy * map(p + e.yxy).x +
                     e.xxx * map(p + e.xxx).x);
}

// Cosine based palette
fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos( 6.28318 * (c * t + d) );
}


@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dimensions = vec2<f32>(u.config.zw);
    let coords = vec2<i32>(id.xy);

    if (f32(coords.x) >= dimensions.x || f32(coords.y) >= dimensions.y) {
        return;
    }

    var uv = (vec2<f32>(coords) - 0.5 * dimensions) / dimensions.y;
    uv.y = -uv.y; // Rescue: screen y grows downward; render upright.

    // Jitter for AA / Chromatic Aberration
    let t = u.config.x;

    // Ray setup
    let ro = vec3<f32>(0.0, 0.0, -5.0 + t * 2.0); // Moving forward
    let ta = vec3<f32>(0.0, 0.0, ro.z + 1.0);

    let cw = normalize(ta - ro);
    let cu = normalize(cross(cw, vec3<f32>(0.0, 1.0, 0.0)));
    let cv = cross(cu, cw);

    var col = vec3<f32>(0.0);
    var nearest_depth = MAX_DIST;
    var hit_coverage = 0.0;
    var escapement_glow = 0.0;
    var oilAcc = 0.0;
    var jewelAcc = 0.0;
    var cupAcc = 0.0;
    var springAcc = 0.0;
    var plateHit = vec3<f32>(0.0);
    let audio = plasmaBuffer[0].xyz;

    let iridescence = u.zoom_params.z;

    for (var i = 0; i < 3; i++) {
        let channel_offset = (1.0 - f32(i)) * 0.005;
        let rd_uv = uv + vec2<f32>(channel_offset, 0.0) * iridescence * 0.5;
        let rd = normalize(rd_uv.x * cu + rd_uv.y * cv + 1.5 * cw);

        var dO = 0.0;
        var m = 0.0;
        var escapement = 0.0;
        var p = vec3<f32>(0.0);
        var oilHit = 0.0;
        var jewelHit = 0.0;
        var cupHit = 0.0;
        var springHit = 0.0;

        for (var i_step = 0; i_step < MAX_STEPS; i_step++) {
            p = ro + rd * dO;
            let dS = map(p);
            dO += dS.x;
            m = dS.y;
            escapement = max(escapement, dS.z);
            if (dS.x < SURF_DIST || dO > MAX_DIST) {
                let onSurf = dS.x < SURF_DIST;
                oilHit = select(0.0, g_oil, onSurf);
                jewelHit = select(0.0, g_jewel, onSurf);
                cupHit = select(0.0, g_cup, onSurf);
                springHit = select(0.0, g_spring, onSurf);
                plateHit = g_plate;
                break;
            }
        }

        var channel_col = 0.0;

        if (dO < MAX_DIST) {
            let n = calcNormal(p);

            // Lighting
            let light_dir = normalize(vec3<f32>(1.0, 1.0, -1.0));
            let diff = max(dot(n, light_dir), 0.0);

            // Iridescent Coloring based on orbit trap and view angle
            let view_dir = normalize(ro - p);
            let fresnel = pow(1.0 - max(dot(n, view_dir), 0.0), 3.0);

            let pal_a = vec3<f32>(0.5, 0.5, 0.5);
            let pal_b = vec3<f32>(0.5, 0.5, 0.5);
            let pal_c = vec3<f32>(1.0, 1.0, 1.0);
            let pal_d = vec3<f32>(0.263, 0.416, 0.557) + m * 0.1 + iridescence * fresnel;

            let base_col = palette(m * 2.0 + t, pal_a, pal_b, pal_c, pal_d);

            // ── Idea 10 (2026-12-07): perlage. Watch plates are finished with overlapping circular
            // graining (spots of radial brushing laid in a staggered grid). Object-locked: the pattern is
            // taken from this gear layer's own coordinates (plane xz), so it turns with the metal.
            let pq = plateHit.xz / 0.085;
            let pa = fract(pq) - 0.5;
            let pb = fract(pq + vec2<f32>(0.5, 0.25)) - 0.5;
            let pr = min(length(pa), length(pb)); // the later spot overlaps the earlier one
            let perlage = 1.0 + 0.16 * cos(pr * 44.0) * (1.0 - smoothstep(0.35, 0.6, pr));
            // Wash trim: rim and orbit-trap glow were added at full weight (meanL 0.8).
            let final_val = base_col * diff * perlage + fresnel * iridescence * 0.45;
            channel_col = final_val[i];

            // Idea 3: torsion-shaft filaments wrap through the stacked mechanisms.
            let shaftHelix = 0.5 + 0.5 * sin(atan2(p.y, p.x) * 8.0 + p.z * 6.0 - t * 2.3);
            let shaftBand = exp(-abs(length(p.xy) - 0.45) * 20.0);
            channel_col += shaftHelix * shaftBand * 0.2;

            // Idea 4: flyball-governor flare spokes that strengthen with kinetic speed.
            let governor = pow(max(cos(length(p.xz) * 12.0 - t * (1.5 + u.zoom_params.w)), 0.0), 12.0);
            channel_col += governor * (0.14 + audio.x * 0.12);

            // Add a neon bloom mask
            channel_col += exp(-m * 5.0) * 0.25; // Glow based on orbit trap
            channel_col += escapement * (0.35 + audio.z * 0.15);
            // Idea 5: amber-past temporal depth haze - far gear layers recede
            // into a warm sepia past, near ones stay cool; mids thicken it.
            let hazeAmt = 1.0 - exp(-dO * (0.09 + audio.y * 0.03));
            let hazeCol = vec3<f32>(0.55, 0.32, 0.12);
            channel_col = mix(channel_col, hazeCol[i], hazeAmt * 0.85);
            nearest_depth = min(nearest_depth, dO);
            hit_coverage = max(hit_coverage, clamp(diff * 0.65 + fresnel * 0.5, 0.0, 1.0));
            escapement_glow = max(escapement_glow, escapement);
            oilAcc = max(oilAcc, oilHit);
            jewelAcc = max(jewelAcc, jewelHit);
            cupAcc = max(cupAcc, cupHit);
            springAcc = max(springAcc, springHit);
        } else {
            // Background / Void
            channel_col = 0.01;
        }

        col[i] = channel_col;
    }

    col += vec3<f32>(1.0, 0.42 + audio.y * 0.08, 0.08) * escapement_glow * 0.25;

    // ── Idea 9 (2026-12-07): pallet-strike afterglow (THE C READ). Each pallet-and-tooth contact flashes
    // (the escapement glow above); the struck steel stays hot a moment and cools from amber to dull red.
    // The strike heat is a scalar kept in A.a (−heat − 1e-4; C.a < 0 = this shader's own history, so a zero
    // C or another effect's picture holds no heat). heat = max(contact now, 0.9 × last frame's heat): a
    // geometric decay (bounded, ~10 frames), never more than a contact can give. Only the heat the current
    // contact no longer explains is drawn, before ACES like the flash, cooler as it fades.
    let prevC = textureLoad(dataTextureC, clamp(coords, vec2<i32>(0), vec2<i32>(dimensions) - vec2<i32>(1)), 0);
    let prevHeat = select(0.0, clamp(-prevC.a - 1e-4, 0.0, 1.0), prevC.a < 0.0);
    let strikeNow = clamp(escapement_glow, 0.0, 1.0);
    let heat = max(strikeNow, prevHeat * 0.9);
    let ember = max(heat - strikeNow, 0.0);
    let emberCol = mix(vec3<f32>(0.85, 0.10, 0.03), vec3<f32>(1.0, 0.42, 0.08), saturate(heat * 1.6));
    col += emberCol * ember * (0.45 + audio.z * 0.15);
    // Oil darkens the neck; a thin green specular sits on the bead.
    col = mix(col, col * vec3<f32>(0.28, 0.36, 0.16), clamp(oilAcc, 0.0, 1.0) * 0.85);
    col = col + vec3<f32>(0.12, 0.2, 0.08) * oilAcc * 0.35;
    // Ruby endstones on the pivots. Iridescence brightens the stone, it does not recolour the metal.
    col = col + vec3<f32>(0.9, 0.06, 0.1) * jewelAcc * (0.55 + iridescence * 0.25);
    col = mix(col, col * vec3<f32>(0.22, 0.2, 0.18), clamp(cupAcc, 0.0, 1.0) * 0.8);
    col = col + vec3<f32>(0.72, 0.74, 0.78) * springAcc * 0.4;

    // Idea 6: time-dilation lens ring - a thin chromatic halo around the
    // cursor's gravity well; radius follows Warp Strength, bass pulses it.
    let aspectR = dimensions.x / dimensions.y;
    let mouseUv = vec2<f32>((u.zoom_config.y - 0.5) * aspectR, 0.5 - u.zoom_config.z);
    let ringR = 0.08 + u.zoom_params.y * 0.08 + audio.x * 0.03;
    let rDist = length(uv - mouseUv);
    let ringSplit = 0.006 * (0.5 + iridescence);
    col += vec3<f32>(
        exp(-abs(rDist - ringR - ringSplit) * 160.0),
        exp(-abs(rDist - ringR) * 160.0),
        exp(-abs(rDist - ringR + ringSplit) * 160.0)) * 0.6;
    let display_rgb = acesToneMap(max(col, vec3<f32>(0.0)));
    let alpha = clamp(0.04 + hit_coverage * 0.72 + escapement_glow * 0.3, 0.0, 1.0);
    let outColor = vec4<f32>(display_rgb, alpha);
    let source_depth = textureLoad(readDepthTexture, coords, 0).r;
    let outDepth = select(source_depth, clamp(1.0 - nearest_depth / MAX_DIST, 0.0, 1.0), nearest_depth < MAX_DIST);

    textureStore(writeTexture, coords, outColor);
    textureStore(dataTextureA, coords, vec4<f32>(outColor.rgb, -heat - 1e-4));
    textureStore(writeDepthTexture, coords, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
