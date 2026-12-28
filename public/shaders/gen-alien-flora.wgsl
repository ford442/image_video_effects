// ═══════════════════════════════════════════════════════════════════
//  Alien Flora
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-08, 2026-12-13, 2026-12-28
//  Ideas: gill ridges; spore motes; margin bioluminescence; mycelial veins; mycelial signal pulses; spore print under each cap
//  Ideas (2026-12-28): dew beads on the cap margin (mids, treble glints); young shoots between grown stems (bass, mids); spores that settle into the print (music; a click taps the plant under the pointer)
//    All three are zero in silence with no click: there the picture is the one it was.
//  Rescue 2026-12-13: spore lift and stem pulse multiplied absolute time by audio (the phase jumped by t * k * dAudio); now constant rate + bounded audio offset, identical when silent
//  A packing: linear history RGB + organic alpha (ACES on display)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Density, y=SwaySpeed, z=GlowIntensity, w=ColorShift

// Organic Material Properties
const TISSUE_DENSITY: f32 = 2.5;
const SCATTERING_COEFF: f32 = 1.8;
const ABSORPTION_BASE: f32 = 0.3;

const TAP_LIFE: f32 = 5.5;       // seconds a tapped plant keeps shedding
const RAIN_GRAINS: i32 = 3;
const TAP_GRAINS: i32 = 14;
const FALL_SHARE: f32 = 0.78;    // part of a grain's cycle spent falling; the rest is the landing glow

// The plant tapped by the newest click. Set once in main(), read by lateMap() and the ground shading.
var<private> g_tapCell: vec2<f32> = vec2<f32>(1e6, 1e6);
var<private> g_tapAge: f32 = -1.0;
// Gates of ideas 9 to 11, 0 in silence. Set once in main().
var<private> g_dew: f32 = 0.0;
var<private> g_shoot: f32 = 0.0;
var<private> g_rain: f32 = 0.0;

// SDF Primitives
fn sdSphere(p: vec3<f32>, s: f32) -> f32 {
    return length(p) - s;
}

fn sdCappedCylinder(p: vec3<f32>, h: f32, r: f32) -> f32 {
    let d = abs(vec2<f32>(length(p.xz), p.y)) - vec2<f32>(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

// Smooth Min for organic blending
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// 2D Rotation
fn rotate2D(p: vec2<f32>, angle: f32) -> vec2<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return vec2<f32>(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Hash function for random values
fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Calculate organic tissue thickness from SDF
fn calculateThickness(d: f32, normal: vec3<f32>, p: vec3<f32>) -> f32 {
    // Sample SDF slightly inside the surface
    let inner_d = map(p - normal * 0.1).x;
    // Thickness estimate based on surface gradient
    return max(0.05, min(1.0, abs(inner_d - d) * 5.0));
}

// 0 in silence, close to 1 once music plays. It saturates, so an idea stays in instead of flickering with the beat.
fn musicGate(level: f32) -> f32 {
    return 1.0 - exp(-7.0 * max(level, 0.0));
}

// Terrain height, the same formula as in map().
fn groundAt(xz: vec2<f32>) -> f32 {
    return sin(xz.x * 0.2) * sin(xz.y * 0.2) * 2.0 + sin(xz.x * 0.5 + xz.y * 0.3) * 0.5;
}

// Idea 9: dew. A string of beads hangs on the cap's edge, one per angular step, each its own size.
fn dewDistance(pCap: vec3<f32>, ang: f32, capRadius: f32, rand: f32, swell: f32) -> f32 {
    let count = floor(capRadius * 13.0);
    let slot = floor((ang / 6.2831853 + 0.5) * count);
    let h = hash(vec2<f32>(slot, rand * 91.0));
    let a = ((slot + 0.5) / count - 0.5) * 6.2831853;
    let r = (0.045 + 0.085 * h * h) * swell;
    let bead = pCap - vec3<f32>(cos(a) * capRadius * 0.985, -0.35 * r, sin(a) * capRadius * 0.985);
    return length(bead * vec3<f32>(1.0, 0.88, 1.0)) - r;   // a little taller than wide: it hangs
}

// Idea 10: a young shoot at the corner between four grown stems, on its own slow life (about 50 s).
fn shootDistance(p: vec3<f32>, cell: f32, time: f32, grow: f32) -> f32 {
    let g = p.xz / cell + 0.5;
    let id = floor(g);
    let clear = length((fract(g) - 0.5) * cell) - 1.05;   // the whole shoot stays inside this radius
    if (clear > 0.3) { return clear; }
    let h = hash(id + vec2<f32>(41.7, 9.3));
    if (h < 0.35) { return 1e3; }
    let age = fract(time * 0.02 + h * 13.0);
    let tall = (0.9 + 1.1 * h) * grow * smoothstep(0.0, 0.3, age) * (1.0 - smoothstep(0.78, 1.0, age));
    if (tall < 0.04) { return 1e3; }
    let foot = id * cell;
    var q = vec3<f32>((fract(g.x) - 0.5) * cell, p.y - groundAt(foot), (fract(g.y) - 0.5) * cell);
    // It leans, and the lean closes into a crook at the top, so the button nods.
    let k = clamp(q.y / tall, 0.0, 1.1);
    let nod = vec2<f32>(cos(h * 40.0), sin(h * 40.0)) * tall * 0.24 * k * k * (1.0 + 0.12 * sin(time * 0.7 + h * 20.0));
    q.x -= nod.x;
    q.z -= nod.y;
    let slim = 0.05 + 0.05 * tall;
    let stalk = sdCappedCylinder(q - vec3<f32>(0.0, tall * 0.5, 0.0), tall * 0.5, slim * mix(1.25, 0.8, k)) - 0.01;
    let button = (length((q - vec3<f32>(0.0, tall + slim, 0.0)) * vec3<f32>(1.0, 0.68, 1.0)) - slim * 2.3) * 0.9;
    return smin(stalk, button, 0.08);
}

// Idea 11: the k-th settling grain of a plant. xyz = where it is in the plant's frame (y = 0 on the ground), w = the
// glow it leaves for a moment where it landed. It leaves a gill and lands on that gill's own spoke of the print.
// The first RAIN_GRAINS are the slow rain music brings; the rest are the shower a click shakes out.
fn settlingGrain(rand: f32, k: i32, capRadius: f32, stemHeight: f32, time: f32) -> vec4<f32> {
    var h = 0.0;
    var life = 0.0;
    if (k < RAIN_GRAINS) {
        let clock = time * 0.14 + rand * 5.3 + f32(k) * 0.35;
        h = hash(vec2<f32>(floor(clock) + rand * 17.0, f32(k) * 3.7));
        life = fract(clock);
    } else {
        h = hash(vec2<f32>(rand * 23.0 + 4.0, f32(k) * 2.3 + 0.7));
        life = (g_tapAge - 1.3 * fract(h * 91.0)) / (2.2 + 1.6 * fract(h * 53.0));
        if (life <= 0.0 || life >= 1.0) { return vec4<f32>(0.0, -50.0, 0.0, 0.0); }
    }
    let ang = (floor(h * 24.0) + 0.5) * 0.2617994;                      // the crests of |sin(12 a)|
    let rad = capRadius * (0.38 + 0.5 * fract(h * 24.0));
    let fall = min(life / FALL_SHARE, 1.0);
    let dim = clamp((1.0 - life) / (1.0 - FALL_SHARE), 0.0, 1.0);
    return vec4<f32>(cos(ang) * rad, stemHeight * (1.0 - fall), sin(ang) * rad, select(0.0, dim * dim, life > FALL_SHARE));
}

// Which plant did a click hit? Rebuilds the ray the camera had at that moment (the pointer steers the camera) and
// walks it past the caps and stems. `at` is the click in storage uv, `canvas` the same click as the camera read it.
fn tappedCell(at: vec2<f32>, canvas: vec2<f32>, when: f32, aspect: f32, cell: f32) -> vec2<f32> {
    let uv = vec2<f32>((at.x - 0.5) * aspect, 0.5 - at.y);
    let drift = when * 0.1;
    let yaw = (canvas.x - 0.5) * 10.0 + drift;
    let look = vec3<f32>(0.0, 2.0, drift * 10.0);
    let ro = look + vec3<f32>(sin(yaw) * 10.0, ((canvas.y - 0.5) * 2.0 + 0.5) * 5.0 + 2.0, cos(yaw) * 10.0);
    let forward = normalize(look - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
    let rd = normalize(forward + right * uv.x + cross(forward, right) * uv.y);
    for (var i = 0; i < 46; i++) {
        let p = ro + rd * (2.0 + f32(i) * 0.8);
        let id = floor(p.xz / cell);
        let rand = hash(id);
        let mid = (id + 0.5) * cell;
        let y = p.y - groundAt(mid);
        let r = length(p.xz - mid);
        let top = 2.0 + rand * 3.0;
        let capR = 1.0 + rand * 1.5;
        let inCap = r < capR && y > top - 0.4 && y < top + capR * 0.5 + 0.2;
        if (inCap || (r < 0.6 && y < top) || p.y < groundAt(p.xz)) { return id; }
    }
    return vec2<f32>(1e6, 1e6);
}

// Scene Map function
fn map(p: vec3<f32>) -> vec2<f32> {
    // 1. Terrain
    let terrainHeight = sin(p.x * 0.2) * sin(p.z * 0.2) * 2.0 + sin(p.x * 0.5 + p.z * 0.3) * 0.5;
    let d_terrain = p.y - terrainHeight;

    // 2. Vegetation (Domain Repetition)
    let density = mix(16.0, 4.0, u.zoom_params.x);
    let cell_size = density;

    let id = floor(p.xz / cell_size);
    let q_xz = (fract(p.xz / cell_size) - 0.5) * cell_size;

    let rand = hash(id);

    let cell_center = (id + 0.5) * cell_size;
    let ground_y = sin(cell_center.x * 0.2) * sin(cell_center.y * 0.2) * 2.0 + sin(cell_center.x * 0.5 + cell_center.y * 0.3) * 0.5;

    var q = vec3<f32>(q_xz.x, p.y - ground_y, q_xz.y);

    // Swaying Motion
    var time = u.config.x;
    let swaySpeed = u.zoom_params.y;

    let swayAmount = 0.5 * (q.y * 0.1) * (q.y * 0.1);
    let sway = vec3<f32>(
        sin(time * swaySpeed + id.x) * swayAmount,
        0.0,
        cos(time * swaySpeed * 0.8 + id.y) * swayAmount
    );

    q.x -= sway.x;
    q.z -= sway.z;

    // Mushroom/Plant SDF
    let stemHeight = 2.0 + rand * 3.0;
    let stemRadius = 0.2 + rand * 0.1;
    let p_stem = q - vec3<f32>(0.0, stemHeight * 0.5, 0.0);
    let stem = sdCappedCylinder(p_stem, stemHeight * 0.5, stemRadius);

    let capRadius = 1.0 + rand * 1.5;
    let capHeight = 0.5 + rand * 0.5;
    let p_cap = q - vec3<f32>(0.0, stemHeight, 0.0);
    let d_cap_sphere = length(p_cap * vec3<f32>(1.0, 2.0, 1.0)) - capRadius;
    let d_cap_cut = max(d_cap_sphere, -p_cap.y);
    // Idea 1 — gill ridges on the cap underside
    let gillAng = atan2(p_cap.z, p_cap.x);
    let underside = smoothstep(0.12, -0.08, p_cap.y);
    let gillReach = smoothstep(0.2, 0.75, length(p_cap.xz) / max(capRadius, 0.2));
    let gill = abs(sin(gillAng * 12.0)) * 0.055 * underside * gillReach;
    let cap = d_cap_cut + gill;

    // Blend stem and cap
    let d_plant = smin(stem, cap, 0.3);

    // Idea 2 — spore motes lifting off the cap rim
    let bass = plasmaBuffer[0].x;
    let treble = plasmaBuffer[0].z;
    var d_spore = 8.0;
    for (var s = 0; s < 3; s = s + 1) {
        let sf = f32(s);
        let ang = rand * 6.2831853 + sf * 2.094395;
        let lift = fract(time * 0.12 + bass * 0.18 + rand * 3.1 + sf * 0.37);   // rescue: bass is an offset, not a clock multiplier
        let sporeP = vec3<f32>(
            cos(ang) * capRadius * 0.82,
            stemHeight + lift * (1.5 + bass * 0.9),
            sin(ang) * capRadius * 0.82
        );
        d_spore = min(d_spore, sdSphere(q - sporeP, 0.065 + treble * 0.03));
    }

    var d = d_terrain;
    var mat = 1.0;

    if (d_plant < d) {
        d = d_plant;
        mat = 2.0;
    }
    if (d_spore < d) {
        d = d_spore;
        mat = 3.0;
    }

    return vec2<f32>(d, mat);
}

// Ideas 9 to 11: dew, young shoots and falling grains. They are marched on their own, after the scene and only as far
// as the scene's hit, so map() and its march stay exactly what they were. The plant frame repeats map() (keep in sync).
fn lateMap(p: vec3<f32>) -> vec2<f32> {
    let time = u.config.x;
    let cell = mix(16.0, 4.0, u.zoom_params.x);
    let id = floor(p.xz / cell);
    let q_xz = (fract(p.xz / cell) - 0.5) * cell;
    let rand = hash(id);
    var q = vec3<f32>(q_xz.x, p.y - groundAt((id + 0.5) * cell), q_xz.y);
    let swayAmount = 0.5 * (q.y * 0.1) * (q.y * 0.1);
    q.x -= sin(time * u.zoom_params.y + id.x) * swayAmount;
    q.z -= cos(time * u.zoom_params.y * 0.8 + id.y) * swayAmount;
    let stemHeight = 2.0 + rand * 3.0;
    let capRadius = 1.0 + rand * 1.5;

    // A step may not jump over the next cell's plant, or the next corner's shoot: neither is measured from here.
    let toEdge = 0.5 * cell - max(abs(q_xz.x), abs(q_xz.y));
    let g = abs(fract(p.xz / cell + 0.5) - 0.5) * cell;
    var d = min(toEdge + max(0.5 * cell - 2.65, 0.2), 0.5 * cell - max(g.x, g.y) + 0.5 * cell - 1.1);
    var mat = 0.0;

    let shed = g_tapAge >= 0.0 && all(id == g_tapCell);
    if (g_dew > 0.0) {
        let p_cap = q - vec3<f32>(0.0, stemHeight, 0.0);
        // Far from the edge ring a bound is enough: no bead reaches 0.3 out of it.
        var bead = length(vec2<f32>(length(p_cap.xz) - capRadius, p_cap.y)) - 0.3;
        if (bead < 0.2) { bead = dewDistance(p_cap, atan2(p_cap.z, p_cap.x), capRadius, rand, g_dew); }
        if (bead < d) { d = bead; mat = 4.0; }
    }
    if (g_shoot > 0.0) {
        let shoot = shootDistance(p, cell, time, g_shoot);
        if (shoot < d) { d = shoot; mat = 5.0; }
    }
    if (g_rain > 0.0 || shed) {
        // Grains stay under the cap, so away from it the bound is enough and the loop does not run.
        let outside = max(length(q.xz) - capRadius * 0.9, q.y - stemHeight) - 0.1;
        if (outside > 0.15) {
            if (outside < d) { d = outside; mat = 3.0; }
        } else {
            for (var k = select(RAIN_GRAINS, 0, g_rain > 0.0); k < select(RAIN_GRAINS, RAIN_GRAINS + TAP_GRAINS, shed); k++) {
                let grain = sdSphere(q - settlingGrain(rand, k, capRadius, stemHeight, time).xyz, select(0.085, 0.055 * g_rain, k < RAIN_GRAINS));
                if (grain < d) { d = grain; mat = 3.0; }
            }
        }
    }
    return vec2<f32>(d, mat);
}

// Nearest late hit in front of tScene: x = distance, y = material (0 = none).
fn marchLate(ro: vec3<f32>, rd: vec3<f32>, tScene: f32) -> vec2<f32> {
    let reach = min(tScene, 55.0);          // past this the fog has nine tenths of it
    var t = 0.1;
    for (var i = 0; i < 96; i++) {
        let p = ro + rd * t;
        if (t >= reach || (rd.y > 0.0 && p.y > 10.0)) { break; }
        let s = lateMap(p);
        if (s.x < 0.0015) { return vec2<f32>(t, s.y); }
        t += s.x * 0.95;
    }
    return vec2<f32>(tScene, 0.0);
}

fn lateNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.002;
    let d = lateMap(p).x;
    return normalize(vec3<f32>(
        lateMap(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        lateMap(p + vec3<f32>(0.0, e, 0.0)).x - d,
        lateMap(p + vec3<f32>(0.0, 0.0, e)).x - d
    ) + vec3<f32>(0.0, 1e-7, 0.0));
}

// Calculate normal
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    var d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> vec2<f32> {
    var t = 0.1;
    var mat = 0.0;
    for(var i=0; i<128; i++) {
        var p = ro + rd * t;
        var res = map(p);
        var d = res.x;
        mat = res.y;
        if(d < 0.001 || t > 100.0) { break; }
        t += d;
    }
    return vec2<f32>(t, mat);
}

// Subsurface scattering calculation for organic tissue
fn subsurfaceScattering(n: vec3<f32>, l: vec3<f32>, v: vec3<f32>, thickness: f32, baseColor: vec3<f32>) -> vec3<f32> {
    // Back-scattering (translucency)
    let backDot = max(0.0, dot(n, -l));
    let scattering = pow(backDot, 3.0) * SCATTERING_COEFF;
    
    // Beer-Lambert absorption
    let absorption = exp(-vec3<f32>(thickness * ABSORPTION_BASE * 0.8, 
                                     thickness * ABSORPTION_BASE * 1.2, 
                                     thickness * ABSORPTION_BASE * 1.5));
    
    return baseColor * scattering * absorption * 2.0;
}

// Calculate organic alpha based on tissue properties
fn calculateOrganicAlpha(mat: f32, thickness: f32, n: vec3<f32>, l: vec3<f32>) -> f32 {
    if (mat == 1.0) {
        // Terrain - mostly opaque with slight variation
        return 0.95;
    }
    
    // Plant tissue - variable translucency
    // Thicker tissue = more opaque
    let baseAlpha = min(0.95, 0.4 + thickness * TISSUE_DENSITY);
    
    // Backlit areas more translucent
    let backlitFactor = max(0.0, dot(n, -l));
    let translucency = backlitFactor * 0.35;
    
    return mix(baseAlpha, baseAlpha * 0.65, translucency);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    var uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
    // Rescue: gid.y grows downward, so the world rendered upside down (ground on top).
    uv.y = -uv.y;
    let dimsC = vec2<i32>(textureDimensions(dataTextureC));
    let prev = textureLoad(dataTextureC, clamp(vec2<i32>(global_id.xy), vec2<i32>(0), dimsC - vec2<i32>(1)), 0);

    // Camera Setup
    var mouse = u.zoom_config.yz;
    var time = u.config.x * 0.1;
    let yaw = (mouse.x - 0.5) * 10.0 + time;
    let pitch = ((mouse.y - 0.5)) * 2.0 + 0.5;
    let dist = 10.0;

    let target_pos = vec3<f32>(0.0, 2.0, time * 10.0);

    let ro = vec3<f32>(
        target_pos.x + sin(yaw) * dist,
        target_pos.y + pitch * 5.0 + 2.0,
        target_pos.z + cos(yaw) * dist
    );

    let forward = normalize(target_pos - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
    let up = cross(forward, right);

    let rd = normalize(forward + right * uv.x + up * uv.y);

    g_dew = musicGate(plasmaBuffer[0].y);
    g_shoot = musicGate(0.5 * (plasmaBuffer[0].x + plasmaBuffer[0].y));
    g_rain = musicGate((plasmaBuffer[0].x + plasmaBuffer[0].y + plasmaBuffer[0].z) / 3.0);
    // Idea 11: the newest click taps a plant.
    let clicks = min(u32(u.config.y), 50u);
    for (var i = 0u; i < clicks; i++) {
        let since = u.config.x - u.ripples[i].z;
        if (since >= 0.0 && since < TAP_LIFE && (g_tapAge < 0.0 || since < g_tapAge)) {
            g_tapAge = since;
            g_tapCell = tappedCell(genRippleUv(i), u.ripples[i].xy, u.ripples[i].z, resolution.x / resolution.y,
                                   mix(16.0, 4.0, u.zoom_params.x));
        }
    }

    // Raymarch
    var res = raymarch(ro, rd);
    var t = res.x;
    var mat = res.y;
    var late = false;
    if (g_dew > 0.0 || g_shoot > 0.0 || g_rain > 0.0 || g_tapAge >= 0.0) {
        let extra = marchLate(ro, rd, t);
        if (extra.y > 0.0) {
            t = extra.x;
            mat = extra.y;
            late = true;
        }
    }

    var color = vec3<f32>(0.0);
    var alpha = 0.2;
    let fogColor = vec3<f32>(0.02, 0.05, 0.1);
    let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.5));

    if (t < 100.0) {
        var p = ro + rd * t;
        var n = vec3<f32>(0.0, 1.0, 0.0);
        if (late) { n = lateNormal(p); } else { n = calcNormal(p); }

        // Calculate tissue thickness for subsurface effects
        var thickness = 0.15;
        if (!late) { thickness = calculateThickness(res.x, n, p); }

        let diff = max(dot(n, lightDir), 0.0);

        // Color Palette
        var baseColor = vec3<f32>(0.1, 0.3, 0.1);

        if (mat == 2.0) {
            // Plant bioluminescent colors
            let shift = u.zoom_params.w;
            let hue = fract(p.x * 0.1 + p.z * 0.1 + shift);

            let k = vec3<f32>(1.0, 2.0/3.0, 1.0/3.0);
            let p_col = abs(fract(vec3<f32>(hue) + k) * 6.0 - 3.0);
            let hueColor = clamp(p_col - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));

            baseColor = mix(vec3<f32>(0.2, 0.8, 0.9), hueColor, 0.5);

            // Glow intensity affects emission, not alpha directly
            let glow = u.zoom_params.z;
            baseColor = baseColor * glow;

            // ── Idea 3: margin bioluminescence — the light lives in the cap rim
            // and pulses down the stem; the pulse front rides mids.
            let cellSz = mix(16.0, 4.0, u.zoom_params.x);
            let cid = floor(p.xz / cellSz);
            let crand = hash(cid);
            let cq = (fract(p.xz / cellSz) - 0.5) * cellSz;
            let cc = (cid + 0.5) * cellSz;
            let gy = sin(cc.x * 0.2) * sin(cc.y * 0.2) * 2.0 + sin(cc.x * 0.5 + cc.y * 0.3) * 0.5;
            let stemH = 2.0 + crand * 3.0;
            let capR = 1.0 + crand * 1.5;
            let rimBand = smoothstep(0.65, 0.95, length(cq) / capR) * smoothstep(-0.4, 0.2, p.y - gy - stemH);
            let hgt = clamp((p.y - gy) / stemH, 0.0, 1.0);
            let pulse = smoothstep(0.85, 1.0, sin(hgt * 9.0 + u.config.x * 1.5 + plasmaBuffer[0].y * 3.0 + crand * 6.28) * 0.5 + 0.5);
            let stemMask = 1.0 - smoothstep(0.85, 1.0, hgt);
            baseColor += hueColor * glow * (rimBand * 1.4 + pulse * stemMask * 0.6);
        } else if (mat == 3.0) {
            let treble = plasmaBuffer[0].z;
            baseColor = vec3<f32>(0.72, 0.95, 1.0) * (0.7 + treble * 1.5);
            if (late && g_tapAge >= 0.0 && all(floor(p.xz / mix(16.0, 4.0, u.zoom_params.x)) == g_tapCell)) {
                baseColor = vec3<f32>(1.0, 1.0, 0.82) * 1.9; // Idea 11: the shaken shower is bright enough to follow
            }
        } else if (mat == 4.0) {
            // Idea 9: a bead is a small lens. It shows the scene upside down: dark ground colour at its top, the
            // cap's own light gathered at its bottom, and one hard point from the light. Treble glints on a few.
            let hue = fract(p.x * 0.1 + p.z * 0.1 + u.zoom_params.w);
            let hueColor = clamp(abs(fract(vec3<f32>(hue) + vec3<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
            let gathered = mix(vec3<f32>(0.35, 0.95, 1.0), hueColor, 0.35) * (0.6 + 0.5 * u.zoom_params.z);
            let flip = smoothstep(-0.55, 0.65, n.y);
            let spark = pow(max(dot(reflect(rd, n), lightDir), 0.0), 40.0);
            let picked = step(0.7, hash(floor(p.xz * 3.0)));
            let glint = picked * plasmaBuffer[0].z * (0.5 + 0.5 * sin(u.config.x * 2.3 + p.x * 9.0));
            baseColor = min(mix(gathered, vec3<f32>(0.10, 0.34, 0.36), flip) + vec3<f32>(1.0) * (spark * 2.0 + glint * 1.6), vec3<f32>(3.0));
        } else if (mat == 5.0) {
            // Idea 10: young tissue, pale and thin, greener at the foot. The closed button holds a little light.
            let above = clamp((p.y - groundAt(p.xz)) * 0.6, 0.0, 1.0);
            let held = 0.5 + 0.5 * dot(n, -rd);
            baseColor = mix(vec3<f32>(0.30, 0.62, 0.28), vec3<f32>(0.95, 0.93, 0.62), above)
                      * (0.55 + 0.35 * above * held * min(u.zoom_params.z, 2.0));
        }

        // Apply subsurface scattering for organic materials
        if (mat == 2.0) {
            let sss = subsurfaceScattering(n, lightDir, -rd, thickness, baseColor);
            baseColor += sss;
        }

        // ── Idea 4: mycelial veins — the plants share a glowing root net on the
        // ground: branching radial veins around each plant's foot, fading outward.
        if (mat == 1.0) {
            let cellSzG = mix(16.0, 4.0, u.zoom_params.x);
            let gid2 = floor(p.xz / cellSzG);
            let gq = (fract(p.xz / cellSzG) - 0.5) * cellSzG;
            let gr = length(gq);
            let ang0 = atan2(gq.y, gq.x);
            let gang = ang0 + hash(gid2) * 6.28;
            let vein = smoothstep(0.82, 1.0, abs(sin(gang * 4.0 + log(gr + 0.3) * 3.0)))
                     + smoothstep(0.9, 1.0, abs(sin(gang * 9.0 - log(gr + 0.3) * 5.0))) * 0.5;
            let reach = exp(-gr / (cellSzG * 0.22));
            let veinCol = mix(vec3<f32>(0.2, 0.8, 0.9), vec3<f32>(0.6, 0.3, 1.0), fract(u.zoom_params.w));
            // Idea 7 — mycelial signal pulses. Mycelium carries travelling electrical spikes: each
            // plant's root net fires on its own beat and a front runs out along the veins from the
            // foot, fading as it goes. Constant rate, per-plant phase; the veins lit are the ones
            // above, so with no front the picture is the one it was.
            let beat = fract(u.config.x * 0.17 + hash(gid2 + vec2<f32>(3.1, 7.7)) * 5.0);
            let frontD = gr - beat * cellSzG * 0.5;
            let signal = exp(-(frontD * frontD) / (cellSzG * cellSzG * 0.0016)) * (1.0 - beat) * smoothstep(0.0, 0.08, beat);
            let veinLit = vein * (reach + 5.0 * signal * exp(-gr / (cellSzG * 0.4)));
            baseColor += veinCol * veinLit * u.zoom_params.z * 0.35 * (0.6 + plasmaBuffer[0].x * 0.8);
            // Idea 8 — spore print. A mature cap drops its spores in its own gill pattern: pale radial
            // dust on the ground under the cap, the same 12 gills as idea 1 (24 blades of |sin|, same
            // polar angle as map()), fading out past the cap's radius.
            let capRg = 1.0 + hash(gid2) * 1.5;
            let printMask = smoothstep(capRg * 1.08, capRg * 0.55, gr) * smoothstep(0.1, 0.3, gr / capRg);
            let spokes = 0.3 + 0.7 * smoothstep(0.5, 0.95, abs(sin(ang0 * 12.0)));
            baseColor += vec3<f32>(0.78, 0.95, 0.85) * printMask * spokes * 0.28 * (0.5 + u.zoom_params.z * 0.5);
            // Idea 11: a grain that has just landed lights the spoke it fell on, then dims into the dust.
            let tapped = g_tapAge >= 0.0 && all(gid2 == g_tapCell);
            let firstG = select(RAIN_GRAINS, 0, g_rain > 0.0);
            let lastG = select(RAIN_GRAINS, RAIN_GRAINS + TAP_GRAINS, tapped);
            let gRand = hash(gid2);
            let spoke = smoothstep(0.55, 0.95, abs(sin(ang0 * 12.0)));
            var settled = 0.0;
            for (var k = firstG; k < lastG; k++) {
                let g = settlingGrain(gRand, k, capRg, 2.0 + gRand * 3.0, u.config.x);
                // Along the spoke the dust runs further than across it, so the light takes the print's shape.
                let dir = g.xz / max(length(g.xz), 1e-3);
                let away = gq - g.xz;
                let lengthwise = dot(away, dir);
                let across = dot(away, vec2<f32>(-dir.y, dir.x));
                settled += g.w * select(1.5, g_rain, k < RAIN_GRAINS)
                         * (exp(-lengthwise * lengthwise * 7.0 - across * across * 70.0) * (0.4 + 0.6 * spoke)
                            + 0.8 * exp(-dot(away, away) * 160.0));
            }
            if (settled > 0.0) {
                baseColor += vec3<f32>(0.85, 1.0, 0.80) * min(settled, 1.5) * 0.9;
            }
        }

        // Shading
        let ambient = vec3<f32>(0.05, 0.1, 0.1);
        color = baseColor * (diff * 0.5 + 0.5);

        // Rim light for atmosphere
        let rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        color += vec3<f32>(0.5, 0.8, 1.0) * rim * 0.5;

        // Distance Fog
        let fogAmount = 1.0 - exp(-t * 0.05);
        color = mix(color, fogColor, fogAmount);
        
        // Calculate organic alpha
        alpha = calculateOrganicAlpha(mat, thickness, n, lightDir);
        
        // Bioluminescent areas have slightly lower alpha for glow effect
        if (mat == 2.0 && u.zoom_params.z > 0.7) {
            alpha = mix(alpha, 0.75, 0.3);
        }

    } else {
        color = fogColor;
        color = mix(fogColor, vec3<f32>(0.0, 0.0, 0.05), rd.y * 0.5 + 0.5);
        alpha = 0.18;
    }

    let decay = 0.96;
    let temporal = mix(prev.rgb * decay, color, 0.25);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(temporal, alpha));
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(acesToneMap(color), alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(t / 100.0, 0.0, 0.0, 0.0));
}
