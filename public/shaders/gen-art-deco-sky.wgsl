// ═══════════════════════════════════════════════════════════════════
//  Art Deco Skyscraper
//  Category: generative
//  Features: raymarching, architectural, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-12-13, 2026-12-27
//  Ideas: ziggurat setbacks; casement mullions; stepped zenith sunburst sky
//         (tiered gold rays fanning from the tower's vanishing point);
//         elevator cabs climbing a lit shaft behind each facade's glass;
//         radial fan-vault tessellation of lacquer tiles between the rays;
//         minor rays and stepped chevron tips on the sunburst;
//         engraved sunburst fan relief on the tower's gold bands
//  Ideas (2026-12-27): lit cornice under every setback (mids); scalloped cloud bank
//         crossing the sunburst (bass, hold); a called elevator cab stops at a floor
//         and opens its doors (click). All three are off in silence without input
//  Rescue 2026-12-27: searchlight and click halos were mirrored in y under the generative flip
//  A packing: pre-ACES history RGB (ACES on display)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=City Density, y=Ascent Speed, z=Gold Glow, w=Fog Density

// --- SDF Functions ---

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdBox2D(p: vec2<f32>, b: vec2<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

// Equivalent to capped cylinder
fn sdCappedCylinder(p: vec3<f32>, h: f32, r: f32) -> f32 {
  let d = abs(vec2<f32>(length(p.xz), p.y)) - vec2<f32>(r, h);
  return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

// Basic operations
fn opRepY(p: vec3<f32>, c: f32) -> vec3<f32> {
    return vec3<f32>(p.x, fract((p.y + c*0.5)/c) * c - c*0.5, p.z);
}

fn opSymXZ(p: vec3<f32>) -> vec3<f32> {
    return vec3<f32>(abs(p.x), p.y, abs(p.z));
}

// Rotations
fn rotateY(p: vec3<f32>, a: f32) -> vec3<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec3<f32>(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
}

// Noise / Hash
fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

// ACES filmic tone mapping (replaces Reinhard — hue-neutral highlights for gold accents)
fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Every vertical period in the scene (ziggurat 80, floors 10, bg floors 15,
// motif 2, mullions 1/0.55) divides 240, so the ascent wraps there seamlessly.
const ASCENT_WRAP: f32 = 240.0;

// Building-frame ascent offset, wrapped so f32 precision (and calcNormal's
// 0.001 epsilon) holds over long sessions.
fn ascentOffset() -> f32 {
    return fract(u.config.x * u.zoom_params.y * 5.0 / ASCENT_WRAP) * ASCENT_WRAP;
}

// --- Scene Mapping ---

fn map(p: vec3<f32>) -> vec2<f32> {
    // Parameters
    let density = u.zoom_params.x; // 0..1
    var y_offset = ascentOffset(); // Global Y movement (Ascent Speed, wrapped)

    // We will apply the offset to p.y before mapping
    var pos = vec3<f32>(p.x, p.y + y_offset, p.z);

    var res_d = 1000.0;
    var res_mat = 0.0; // 1 = Black Marble, 2 = Gold, 3 = Glass Windows

    // 1. Central Tower
    var cp = pos;
    // Symmetry
    cp = opSymXZ(cp);

    // Base tower shape
    let base_width = 8.0;
    let base_depth = 8.0;

    // Idea 1 — repeating ziggurat setbacks (four terraces, then the shaft repeats)
    let tierStep = floor(fract(pos.y / 80.0) * 4.0);
    let wallW = max(3.2, 6.0 - tierStep * 0.7);

    // Core pillar
    let d_core = sdBox(cp, vec3<f32>(wallW, 1000000.0, wallW));

    // Fluting (subtractive waves on X and Z facades)
    let fluting_freq = 2.0;
    let fluting_depth = 0.5;
    let fluting_x = cos(cp.x * fluting_freq) * fluting_depth;
    let fluting_z = cos(cp.z * fluting_freq) * fluting_depth;
    let d_fluting_facade = d_core + max(fluting_x, fluting_z) * (1.0 - smoothstep(5.0, 6.0, cp.y % 10.0));

    // Let's build a more structured repeating facade
    // Repetition period for floors/sections
    let floor_h = 10.0;
    let local_y = (fract((cp.y + floor_h * 0.5) / floor_h) - 0.5) * floor_h;

    // Main walls
    var d_walls = sdBox(vec3<f32>(cp.x, local_y, cp.z), vec3<f32>(wallW, 5.0, wallW));

    // Recessed windows
    let window_w = wallW * 0.66;
    let d_windows_cut = sdBox(vec3<f32>(cp.x, local_y, cp.z), vec3<f32>(window_w, 4.0, wallW + 0.5));
    var d_windows = sdBox(vec3<f32>(cp.x, local_y, cp.z), vec3<f32>(window_w - 0.2, 3.8, wallW - 0.2));

    // Subtract windows from walls
    d_walls = max(d_walls, -d_windows_cut);

    // Add vertical columns (fluted)
    let d_col1 = sdBox(vec3<f32>(cp.x - wallW * 0.83, local_y, cp.z - wallW), vec3<f32>(0.5, 5.0, 0.5));
    let d_col2 = sdBox(vec3<f32>(cp.x - wallW, local_y, cp.z - wallW * 0.83), vec3<f32>(0.5, 5.0, 0.5));

    let fluted_col1 = d_col1 + cos(cp.x*10.0)*0.1 + cos(cp.z*10.0)*0.1;
    let fluted_col2 = d_col2 + cos(cp.x*10.0)*0.1 + cos(cp.z*10.0)*0.1;
    d_walls = min(d_walls, min(fluted_col1, fluted_col2));

    // Gold Trim (horizontal bands and geometric motifs)
    // Horizontal band
    let d_band = sdBox(vec3<f32>(cp.x, local_y - 4.5, cp.z), vec3<f32>(wallW + 0.2, 0.5, wallW + 0.2));

    // Sunburst or stepped motif on the band
    let motif_x = sdBox(vec3<f32>(cp.x, local_y - 4.0, cp.z - (wallW + 0.2)), vec3<f32>(2.0 - cp.y%2.0, 1.0, 0.2));

    var d_gold = min(d_band, motif_x);

    // Decide materials
    if (d_walls < res_d) { res_d = d_walls; res_mat = 1.0; }
    if (d_windows < res_d) { res_d = d_windows; res_mat = 3.0; }
    if (d_gold < res_d) { res_d = d_gold; res_mat = 2.0; }

    // 2. Background Towers
    // Create a grid of background towers
    let cell_size = 40.0;
    let grid_xz = floor((pos.xz + cell_size * 0.5) / cell_size);
    let local_xz = (fract((pos.xz + cell_size * 0.5) / cell_size) - 0.5) * cell_size;

    let dist_to_center = length(grid_xz);
    if (dist_to_center > 0.5 && density > 0.0) {
        let h = hash(grid_xz);
        if (h < density) {
            // Build a simpler background tower
            let w = 4.0 + h * 4.0;
            // Repeating floor structure
            let bg_local_y = (fract((pos.y + 15.0 * 0.5) / 15.0) - 0.5) * 15.0;

            var d_bg_tower = sdBox(vec3<f32>(local_xz.x, bg_local_y, local_xz.y), vec3<f32>(w, 7.5, w));

            // Background windows
            let d_bg_win = sdBox(vec3<f32>(local_xz.x, bg_local_y, local_xz.y), vec3<f32>(w*0.8, 6.0, w+0.5));
            d_bg_tower = max(d_bg_tower, -d_bg_win);

            if (d_bg_tower < res_d) {
                res_d = d_bg_tower;
                res_mat = 1.0;
            }

            // BG interior windows
            let d_bg_win_inside = sdBox(vec3<f32>(local_xz.x, bg_local_y, local_xz.y), vec3<f32>(w*0.7, 5.0, w-0.5));
            if (d_bg_win_inside < res_d) {
                res_d = d_bg_win_inside;
                res_mat = 3.0;
            }
        }
    }

    return vec2<f32>(res_d, res_mat);
}

// --- Normals & Raymarching ---

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    let d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> vec2<f32> {
    var t = 0.0;
    var mat = 0.0;
    for(var i=0; i<110; i++) { // was 150 — adaptive relaxation keeps silhouette crisp
        var p = ro + rd * t;
        var res = map(p);
        var d = res.x;
        mat = res.y;
        if(d < 0.002 || t > 200.0) { break; }
        // Adaptive: 0.8 near surfaces for safety, 0.95 in open air to cover distance faster
        let stepScale = select(0.95, 0.8, d < 1.0);
        t += d * stepScale;
    }
    return vec2<f32>(t, mat);
}

// Basic ambient occlusion
fn calcAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for(var i=0; i<5; i++) {
        var h = 0.01 + 0.12 * f32(i) / 4.0;
        var d = map(p + h * n).x;
        occ += (h - d) * sca;
        sca *= 0.95;
    }
    return clamp(1.0 - 3.0 * occ, 0.0, 1.0);
}

// ── Idea (2026-12-27): a called cab stops at a floor ──
// A click calls the nearest cab on the face the camera is looking at. It rides express to the floor that is
// coming into view, stands there with its doors open, then rides back to its old schedule, so the cab ends up
// exactly where it would have been. Returns (offset to subtract from the schedule, 0..1 standing, 0..1 doors open).
const CAB_SPEED: f32 = 3.2;
const CAB_RIDE: f32 = 1.3;
const CAB_DWELL: f32 = 3.6;
const CAB_RETURN: f32 = 4.5;
fn cabCall(faceId: f32) -> vec3<f32> {
    let time = u.config.x;
    let count = min(u32(u.config.y), 50u);
    var call = vec3<f32>(0.0);
    var busyUntil = -1.0;                                  // one call at a time per face
    for (var i = 0u; i < count; i = i + 1u) {
        let called = u.ripples[i].z;
        let age = time - called;
        if (age < 0.0 || called < busyUntil) { continue; }
        let view = (u.ripples[i].x - 0.5) * 6.28 + called * 0.05;      // the orbit angle at the click
        let eye = vec2<f32>(sin(view), cos(view));
        let xFace = abs(eye.x) > abs(eye.y);
        let face = select(0.0, 1.0, xFace) + select(0.0, 2.0, select(eye.y, eye.x, xFace) < 0.0);
        if (face != faceId) { continue; }
        busyUntil = called + CAB_RIDE + CAB_DWELL + CAB_RETURN;
        if (time > busyUntil) { continue; }
        // The floor level with the camera's view two seconds after the click (sills sit 3.6 under each centre).
        let ascent = fract((called + 2.0) * u.zoom_params.y * 5.0 / ASCENT_WRAP) * ASCENT_WRAP;
        let sill = round((ascent + 5.0) / 10.0) * 10.0 - 3.6;
        // Shortest way there from the schedule (cars repeat every 40), measured once so it cannot flip later.
        let due = (called + 2.0) * CAB_SPEED + faceId * 17.0;
        let way = (fract((sill - due) / 40.0 + 0.5) - 0.5) * 40.0 - CAB_SPEED * (age - 2.0);
        let leaves = CAB_RIDE + CAB_DWELL;
        let there = smoothstep(0.0, CAB_RIDE, age) * (1.0 - smoothstep(leaves, leaves + CAB_RETURN, age));
        call = vec3<f32>(-way * there,
                         smoothstep(CAB_RIDE - 0.3, CAB_RIDE, age) * (1.0 - smoothstep(leaves, leaves + 0.4, age)),
                         smoothstep(CAB_RIDE, CAB_RIDE + 0.7, age) * (1.0 - smoothstep(leaves - 0.8, leaves - 0.1, age)));
    }
    return call;
}

// ── Idea (2026-12-27): scalloped cloud bank ──
// Three overlapping rows of flat half-round scallops, as on a deco poster. az runs 0..1 round the sky and every
// count is a whole number, so the atan2 seam stays closed. Returns (body, gold rim, row shade).
fn cloudBank(az: f32, elev: f32, time: f32) -> vec3<f32> {
    let drift = az + time * 0.0035;
    let lump = 0.5 + 0.5 * cos(6.2831853 * (drift * 5.0) + 1.4 * cos(6.2831853 * drift));
    let bank = smoothstep(0.06, 0.5, lump);
    var body = 0.0;
    var rim = 0.0;
    var shade = 0.0;
    for (var i = 0; i < 3; i = i + 1) {                    // back row first, each nearer row covers it
        let row = f32(2 - i);
        let x = fract(drift * (40.0 + row * 8.0) + row * 0.5) * 2.0 - 1.0;
        let dome = sqrt(max(1.0 - x * x, 0.0));
        let base = 0.36 + row * 0.050;
        let top = base + (0.012 + 0.052 * dome) * bank;
        let foot = base - 0.055 * bank;
        let fill = smoothstep(0.0, 0.004, top - elev) * smoothstep(0.0, 0.012, elev - foot) * smoothstep(0.0, 0.12, bank);
        let line = (1.0 - smoothstep(0.002, 0.006, abs(top - 0.005 - elev))) * smoothstep(0.1, 0.4, bank);
        body = max(body, fill);
        rim = mix(rim, line, fill);
        shade = mix(shade, clamp((elev - foot) / 0.12, 0.0, 1.0) * (0.55 + 0.2 * row), fill);
    }
    return vec3<f32>(body, rim, shade);
}

fn historyLoadUV(uv: vec2<f32>) -> vec4<f32> {
    let size = vec2<i32>(textureDimensions(dataTextureC));
    let pixel = vec2<i32>(floor(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(size)));
    return textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), size - vec2<i32>(1)), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
    let uv_screen = vec2<f32>(global_id.xy) / resolution;
    let prev = historyLoadUV(uv_screen);

    // Audio reactivity — bass amplifies gold glow and window flicker
    let bass = plasmaBuffer[0].x;
    let mid = plasmaBuffer[0].y;

    // Gates of the 2026-12-27 ideas: saturating, exactly 0 in silence with nothing held.
    let cornice = mid / (mid + 0.15);
    let cloudGate = max(bass / (bass + 0.12), clamp(u.zoom_config.w, 0.0, 1.0));

    // Parameters
    let goldGlow = u.zoom_params.z * (1.0 + bass * 0.5); // 0..2, bass-boosted
    let fogDensity = u.zoom_params.w; // 0..1
    var time = u.config.x;
    var mouse = u.zoom_config.yz; // 0..1
    let mouseDown = u.zoom_config.w;

    // Camera setup
    // Ascending with the tower (but we handle Y movement in the map function)
    // So camera stays relatively static in Y, looking around

    // Orbit camera based on mouse
    let cam_radius = 20.0 + (mouse.y - 0.5) * 10.0 - mouseDown * 3.0;
    let cam_angle = (mouse.x - 0.5) * 6.28 + time * 0.05 + mouseDown * 0.4;

    // Look slightly up
    let ro = vec3<f32>(sin(cam_angle) * cam_radius, -5.0, cos(cam_angle) * cam_radius);
    let ta = vec3<f32>(0.0, 5.0, 0.0);

    // Camera Basis
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));

    // Pixel rows grow downward and uu = cross(ww, Y) points screen-right:
    // negate only the vertical term so the scene renders upright, unmirrored.
    let rd = normalize(uv.x * uu - uv.y * vv + 1.5 * ww);

    // Raymarch
    var res = raymarch(ro, rd);
    var t = res.x;
    var mat = res.y;

    // Atmospheric Colors (Art Deco Night / Cyberpunk vibe)
    let fogColor = vec3<f32>(0.02, 0.05, 0.1); // Dark blueish night
    let lightColor1 = vec3<f32>(1.0, 0.8, 0.5); // Warm gold/yellow light
    let lightColor2 = vec3<f32>(0.2, 0.5, 1.0); // Cool blue fill light

    var color = fogColor;
    var coverage = 0.16;

    // Global Y offset for materials that depend on world pos
    var y_offset = ascentOffset();

    if (t < 200.0) {
        var p = ro + rd * t;
        let world_p = vec3<f32>(p.x, p.y + y_offset, p.z);
        let n = calcNormal(p);
        let v = normalize(ro - p);

        // Material Properties
        var albedo = vec3<f32>(0.0);
        var rough = 0.5;
        var metallic = 0.0;
        var emission = vec3<f32>(0.0);

        if (mat == 1.0) {
            // Black Marble
            albedo = vec3<f32>(0.02, 0.02, 0.02);
            rough = 0.1; // highly reflective
            metallic = 0.2;
        } else if (mat == 2.0) {
            // Gold
            albedo = vec3<f32>(1.0, 0.7, 0.2);
            rough = 0.2;
            metallic = 1.0;
        } else if (mat == 3.0) {
            // Glass / Windows
            albedo = vec3<f32>(0.05, 0.05, 0.05);
            rough = 0.1;
            metallic = 0.8;

            // Window lights (randomly lit)
            // Determine grid cell for window
            // Seeded on the wrapped height so lit windows do not reshuffle at the wrap
            let wy = world_p.y - ASCENT_WRAP * floor(world_p.y / ASCENT_WRAP);
            let win_cell = floor(wy) * 10.0 + floor(world_p.x) + floor(world_p.z);
            var h = hash(vec2<f32>(win_cell, floor(wy / 10.0))); // change per floor block too

            if (h > 0.6) {
                // Lit window
                emission = vec3<f32>(1.0, 0.8, 0.4) * goldGlow * 1.5;
                // Flicker — mid-range audio modulates window twinkle
                emission *= 0.8 + 0.2 * sin(time * 5.0 + h * 100.0) + mid * 0.25;
            }
            // Idea 4 — elevator cabs: on the central tower, a lit car rides a shaft
            // behind the middle of each facade's glass. Cars climb in the building
            // frame (two per ziggurat cycle, phase per face), so they overtake or
            // fall behind the camera's own ascent.
            if (max(abs(world_p.x), abs(world_p.z)) < 7.0) {
                let xFace = abs(world_p.x) > abs(world_p.z);
                let along = select(world_p.x, world_p.z, xFace);
                let faceId = select(0.0, 1.0, xFace) + select(0.0, 2.0, select(world_p.z, world_p.x, xFace) < 0.0);
                var call = vec3<f32>(0.0);
                if (u.config.y > 0.5) { call = cabCall(faceId); }
                let cabY = fract((wy - time * 3.2 - faceId * 17.0 + call.x) / 40.0) * 40.0;
                let cabBody = smoothstep(0.0, 0.4, cabY) * (1.0 - smoothstep(2.6, 3.2, cabY));
                let shaft = 1.0 - smoothstep(0.7, 1.1, abs(along));
                let cab = cabBody * shaft;
                // the shaft itself is a faint lit slot; the car is a warm box of light
                emission += vec3<f32>(1.0, 0.86, 0.6) * (shaft * 0.12 + cab * (1.6 + mid * 0.6)) * (0.4 + goldGlow * 0.6);
                // Idea (2026-12-27): the standing cab shows its doors, dark bronze leaves that part from the
                // middle, and the open doorway throws a warm fan across the glass of that floor.
                if (call.y > 0.0) {
                    let gap = 0.05 + 0.75 * call.z;
                    let leaf = cabBody * smoothstep(gap - 0.04, gap + 0.04, abs(along)) * (1.0 - smoothstep(1.0, 1.1, abs(along)));
                    emission *= 1.0 - 0.85 * leaf * call.y;
                    let nearCab = min(cabY, 40.0 - cabY + 3.0);           // height above the cab floor, wrapped
                    let spillY = exp(-max(nearCab - 3.0, 0.0) * 1.2) * smoothstep(-0.2, 0.3, cabY);
                    let spill = exp(-along * along * 0.16) * spillY * call.z;
                    emission += min(vec3<f32>(1.0, 0.74, 0.38) * (spill * 1.5 + (1.0 - leaf) * cab * call.z * 1.4)
                                    * (0.4 + goldGlow * 0.6), vec3<f32>(4.0));
                }
            }
            // Idea 2 — casement mullions over the glass
            let mullion = max(
                1.0 - smoothstep(0.0, 0.07, abs(fract(world_p.x * 0.55) - 0.5)),
                1.0 - smoothstep(0.0, 0.07, abs(fract(world_p.y * 0.55) - 0.5))
            );
            emission *= 1.0 - mullion * 0.88;
            albedo = mix(albedo, vec3<f32>(0.012, 0.01, 0.008), mullion * 0.92);
        }

        // ── Idea (2026-12-27): lit cornices. A warm tube runs under the lip of every setback and washes the
        // wall below. The tiers brighten one after another up the tower; 20 units is the tier height in map().
        if (cornice > 0.0 && max(abs(world_p.x), abs(world_p.z)) < 7.5) {
            let below = (1.0 - fract(world_p.y / 20.0)) * 20.0;          // distance under the next tier edge
            let tierNo = floor(world_p.y / 20.0);
            let turn = fract(time * 0.25 - tierNo * 0.25);
            let lit = 0.4 + 0.6 * smoothstep(0.0, 0.12, turn) * (1.0 - smoothstep(0.25, 0.8, turn));
            let tube = smoothstep(0.02, 0.10, below) * (1.0 - smoothstep(0.30, 0.42, below));
            let wash = exp(-below * 0.55) * select(1.0, 0.45, mat == 3.0);
            emission += min(vec3<f32>(1.0, 0.70, 0.34) * (tube * 2.6 + wash * 0.75) * lit * cornice * (0.4 + goldGlow * 0.6),
                            vec3<f32>(4.0));
        }

        // Lighting
        // Light 1: Directional Moon/City
        let l1_dir = normalize(vec3<f32>(1.0, 1.0, 1.0));
        let diff1 = max(dot(n, l1_dir), 0.0);
        let h1 = normalize(l1_dir + v);
        let spec1 = pow(max(dot(n, h1), 0.0), 128.0 * (1.0 - rough));

        // Light 2: Upward city glow
        let l2_dir = normalize(vec3<f32>(-1.0, -1.0, -0.5));
        let diff2 = max(dot(n, l2_dir), 0.0);

        let ao = calcAO(p, n);

        // Combine lighting
        var diffuse = (diff1 * lightColor1 + diff2 * lightColor2 * 0.5 + 0.1) * albedo;
        var specular = (spec1 * lightColor1) * (1.0 - rough) * (metallic * 0.5 + 0.5);

        // Fake reflections for metallic/smooth surfaces (mat 1 and 2)
        if (metallic > 0.1 || rough < 0.2) {
            let refl = reflect(-v, n);
            // Sample a fake env map (just use directional light and sky color)
            let env_spec = pow(max(dot(refl, l1_dir), 0.0), 32.0);
            // Add vertical gradient to reflection for sky/city
            let env_color = mix(fogColor, lightColor1 * 0.5, refl.y * 0.5 + 0.5);
            specular += (env_spec * lightColor1 + env_color * 0.2) * (1.0 - rough) * metallic;

            // If it's gold, tint reflection
            if (mat == 2.0) {
                specular *= albedo;
            }
        }

        // Idea 6 — facade sunburst relief: on the central tower's gold band, an
        // engraved fan of rays spreads up from the band's lower centre (a deco
        // spandrel). Shading only: grooves darken the gold, ridges catch a glint.
        if (mat == 2.0 && max(abs(world_p.x), abs(world_p.z)) < 7.5) {
            let bandY = fract((world_p.y + 5.0) / 10.0) * 10.0 - 5.0;   // same floor period as map()
            let alongFace = select(world_p.x, world_p.z, abs(world_p.x) > abs(world_p.z));
            let fanP = vec2<f32>(alongFace, bandY - 3.6);
            if (fanP.y > 0.0) {
                let fanA = atan2(fanP.y, fanP.x) / 3.14159265;          // 0..1 over the upper half-plane
                let fanR = length(fanP);
                let fanE = abs(fract(fanA * 14.0) - 0.5) * 2.0;           // 0 mid-groove, 1 on a ridge
                let groove = 1.0 - smoothstep(0.08, 0.2, fanE);
                let reach = smoothstep(0.15, 0.4, fanR) * (1.0 - smoothstep(2.6, 3.0, fanR));
                let relief = groove * reach;
                diffuse *= 1.0 - relief * 0.55;
                albedo *= 1.0 - relief * 0.55;
                specular *= 1.0 - relief * 0.6;
                let ridge = smoothstep(0.82, 1.0, fanE) * reach;
                emission += vec3<f32>(1.0, 0.78, 0.4) * ridge * goldGlow * 0.18 * (0.9 + bass * 0.3);
            }
        }

        color = (diffuse + specular) * ao + emission;

        // Add some glowing gold effect globally to gold material
        if (mat == 2.0) {
             color += albedo * goldGlow * 0.3 * ao;
        }

        // Distance Fog
        let fog_amount = 1.0 - exp(-t * (0.01 + fogDensity * 0.05));
        let emitAmt = clamp(length(emission) * 0.28, 0.0, 1.0);
        coverage = clamp(0.36 + emitAmt * 0.34 + metallic * 0.22 + ao * 0.08, 0.2, 0.96);
        coverage *= 1.0 - fog_amount * 0.4;
        color = mix(color, fogColor, fog_amount);

        // Height Fog / City Glow
        // Simulate glow from the city below
        // capped: below y=0 the exponential grew without bound and washed the
        // frame out to cream after ACES
        let height_fog = min(exp(-p.y * 0.1), 1.6) * 0.5;
        color += lightColor1 * height_fog * fogDensity;
    } else {
        // Sky / Void
        // Add a vertical gradient for city glow
        let sky_glow = exp(-max(rd.y, -0.3) * 4.0) * 0.5;
        color += lightColor1 * sky_glow * fogDensity;
        // Idea 3 — stepped zenith sunburst: the tower's verticals converge on
        // the zenith, so the sky carries the deco crown motif there — gold rays
        // fanning by azimuth, narrowing in stepped tiers as they climb, thinned
        // by fog. World-fixed, so the orbiting camera sweeps through the fan.
        let az = atan2(rd.z, rd.x) / 6.2831853 + 0.5;
        let tier = floor(clamp(rd.y, 0.0, 0.999) * 4.0);
        let rayW = 0.34 - tier * 0.07;
        let rayF = abs(fract(az * 24.0) - 0.5);
        let ray = 1.0 - smoothstep(rayW - 0.03, rayW, 0.5 - rayF);
        let tierEdge = 1.0 - smoothstep(0.0, 0.012, abs(fract(rd.y * 4.0) - 0.02));
        let skyMask = smoothstep(0.05, 0.3, rd.y) * goldGlow * (1.0 - fogDensity * 0.6);

        // Idea 5 — sunburst ray detail: a thinner minor ray midway between each
        // pair of major rays, starting one tier higher, and a stepped chevron mark
        // just above each tier edge inside every major ray.
        let rayDist = 0.5 - rayF;                                  // 0 on a major ray's centre line
        let minorF = abs(fract(az * 24.0 + 0.5) - 0.5);
        let minorW = rayW * 0.45;
        let minorRay = (1.0 - smoothstep(minorW - 0.02, minorW, 0.5 - minorF)) * step(1.0, tier);
        let tierFrac = fract(clamp(rd.y, 0.0, 0.999) * 4.0);
        let chevron = (1.0 - smoothstep(0.0, 0.03, abs(rayDist - 0.02 - tierFrac * 0.9 * rayW)))
                    * (1.0 - smoothstep(0.12, 0.24, tierFrac)) * ray;
        let burst = (ray * 0.16 + tierEdge * ray * 0.25 + minorRay * 0.09 + chevron * 0.2) * skyMask
                  * (0.85 + bass * 0.3);

        // Idea 4 — radial fan tessellation: the zenith becomes a stepped fan vault.
        // Each tier ring is tiled into fan-shaped lacquer panels whose count halves
        // per tier (48, 24, 12, 6 — integers, so the atan2 seam stays closed), with
        // thin gold grout and alternating lacquer shades, all behind the rays.
        let tileCount = 48.0 / exp2(tier);
        let tileU = az * tileCount;
        let tileId = floor(tileU);
        let groutAz = abs(fract(tileU) - 0.5) * 2.0;               // 1 at a tile's side edges
        let groutW = 0.06 + tier * 0.02;
        let grout = max(1.0 - smoothstep(1.0 - groutW, 1.0, groutAz),
                        1.0 - smoothstep(0.0, 0.03, min(tierFrac, 1.0 - tierFrac)));
        let parity = (tileId + tier) - 2.0 * floor((tileId + tier) * 0.5);
        let lacquer = select(vec3<f32>(0.010, 0.022, 0.050), vec3<f32>(0.024, 0.016, 0.042), parity > 0.5);
        let open = (1.0 - ray) * (1.0 - minorRay);
        let vault = smoothstep(0.05, 0.3, rd.y) * open * (1.0 - fogDensity * 0.6);
        color += lacquer * 2.2 * vault;
        let groutGlow = grout * open * skyMask * 0.07;
        color += vec3<f32>(1.0, 0.72, 0.3) * groutGlow;

        color += vec3<f32>(1.0, 0.72, 0.3) * burst;
        coverage = 0.14 + sky_glow * fogDensity * 0.2 + burst * 0.3 + groutGlow * 0.5;

        // ── Idea (2026-12-27): the cloud bank passes in front of rays and vault.
        if (cloudGate > 0.0) {
            let cloud = cloudBank(az, rd.y, time);
            let cover = cloud.x * cloudGate * (1.0 - fogDensity * 0.35);
            let cloudCol = mix(vec3<f32>(0.018, 0.030, 0.075), vec3<f32>(0.42, 0.45, 0.52), cloud.z * cloud.z);
            color = mix(color, cloudCol + lightColor1 * sky_glow * fogDensity * 0.6, cover * 0.92);
            let gilt = cloud.y * cloudGate * (0.35 + 0.5 * goldGlow) * (1.0 - fogDensity * 0.4);
            color += min(vec3<f32>(1.0, 0.74, 0.34) * gilt, vec3<f32>(3.0));
            coverage = clamp(coverage + cover * 0.35, 0.0, 0.98);
        }
    }

    // Post processing / Vignette
    let vign = 1.0 - length(uv) * 0.5;
    color = color * vign;

    // Drag paints a moving deco searchlight; clicks launch gold skyline halos.
    let aspect = resolution.x / resolution.y;
    let pointerDelta = (uv_screen - genPointerUv()) * vec2<f32>(aspect, 1.0);
    let searchlight = exp(-abs(pointerDelta.x) * 28.0) * exp(-max(pointerDelta.y, 0.0) * 3.0) * mouseDown;
    color += lightColor1 * searchlight * (0.35 + goldGlow * 0.25);
    coverage = clamp(coverage + searchlight * 0.22, 0.0, 0.98);

    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i++) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age < 0.0 || age > 3.5) { continue; }
        let d = length((uv_screen - genRippleUv(i)) * vec2<f32>(aspect, 1.0));
        let halo = exp(-abs(d - age * 0.3) * 75.0) * exp(-age * 1.1);
        color += mix(lightColor1, lightColor2, fract(age * 0.4)) * halo * (0.6 + bass);
        coverage = clamp(coverage + halo * 0.18, 0.0, 0.98);
    }

    // Temporal blend before ACES
    let decay = 0.96;
    let temporal = mix(prev.rgb * decay, color, 0.25 + mouseDown * 0.12);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(temporal, coverage));

    // ACES filmic tone mapping (replaces Reinhard — gold accents keep their warmth)
    color = acesToneMapping(temporal);
    // (no extra pow(1/2.2): the presenter already treats output as display
    // values, and the second gamma lifted the night palette to a cream wash)

    // IGN dither — suppresses banding in the dark night-sky gradient
    let ign = fract(52.9829189 * fract(dot(vec2<f32>(global_id.xy), vec2<f32>(0.06711056, 0.00583715))));
    color = clamp(color + (ign - 0.5) * (1.0 / 255.0), vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, global_id.xy, vec4<f32>(color, coverage));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(t / 200.0, 0.0, 0.0, 0.0));
}
