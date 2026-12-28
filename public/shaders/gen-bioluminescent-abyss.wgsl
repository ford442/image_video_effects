// ═══════════════════════════════════════════════════════════════════
//  Bioluminescent Abyss
//  Category: generative
//  Features: deep-sea-ecosystem, seasonal-audio, mouse-as-light, volumetric-bioluminescence, depth-stratified, upgraded-rgba
//  Complexity: High
//  Chunks From: previous abyssal work + audio season patterns
//  Created: 2026-05-23
//  Updated: 2026-05-31
//  By: Grok (seasonal audio ecosystem + submarine light mouse upgrade)
//  Upgraded: 2026-10-17, 2026-12-13, 2026-12-28
//  Ideas: tube-worm plume crown (radial gill lamellae bump, retracts under spotlight/click); chemosynthetic bacterial mats zoned around the nearest vent; arrival-gated click chain-reaction hopping worm to worm; black-smoker plumes billowing from each vent over a glowing orange mouth; tip-light pools where each worm crown lights the seabed around its base; marine snow sinking along world-down; peristaltic light pulses climbing the segmented tubes
//  Ideas (2026-12-28): an isopod scavenger crossing a tip-light pool in silhouette (mids, eyeshine on treble); mineral crust and hot cracks on the vent chimney (bass); snow that flares while it is inside the plume (bass)
//    All three are zero in silence: there the picture is the one it was.
//  Rescue 2026-12-13: bass now deepens the sway (seasonHarsh was computed and never used)
//  A packing: ACES display RGBA (rgb trail + alpha trail)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Density, y=Current/Sway, z=GlowIntensity, w=WaterClarity

// Deep Sea Organism Properties
const WORM_TISSUE_DENSITY: f32 = 3.2;      // Tube worms are relatively dense
const WORM_SCATTERING: f32 = 1.5;          // Moderate scattering
const VENT_MINERAL_DENSITY: f32 = 8.0;     // Mineral deposits are opaque
const GLOW_TRANSPARENCY: f32 = 0.65;       // Bioluminescent areas are translucent

// --- Noise Functions ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
    var i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);

    return mix(mix(hash(i + vec2<f32>(0.0, 0.0)),
                   hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash(i + vec2<f32>(0.0, 1.0)),
                   hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var shift = vec2<f32>(100.0);
    var pos = p;
    let rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
    for (var i = 0; i < 5; i++) {
        v += a * noise(pos);
        pos = rot * pos * 2.0 + shift;
        a *= 0.5;
    }
    return v;
}

// --- SDF Primitives ---

fn sdCappedCylinder(p: vec3<f32>, h: f32, r: f32) -> f32 {
    let d = abs(vec2<f32>(length(p.xz), p.y)) - vec2<f32>(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

fn sdCappedCone(p: vec3<f32>, h: f32, r1: f32, r2: f32) -> f32 {
    var q = vec2<f32>(length(p.xz), p.y);
    let k1 = vec2<f32>(r2, h);
    let k2 = vec2<f32>(r2 - r1, 2.0 * h);
    let ca = vec2<f32>(q.x - min(q.x, select(r2, r1, q.y < 0.0)), abs(q.y) - h);
    let cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    let s = select(1.0, -1.0, cb.x < 0.0 && ca.y < 0.0);
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Calculate tube worm tissue thickness
fn calculateWormThickness(p: vec3<f32>, n: vec3<f32>, radius: f32, relHeight: f32) -> f32 {
    // Tube worms have thicker walls at base, thinner at glowing tips
    let baseThickness = radius * 0.4;  // Wall is 40% of radius at base
    let tipThickness = radius * 0.15;  // 15% at tip
    return mix(baseThickness, tipThickness, relHeight);
}

// Subsurface scattering for marine organisms
fn marineOrganismSSS(n: vec3<f32>, l: vec3<f32>, thickness: f32, 
                     baseColor: vec3<f32>, isGlowing: bool) -> vec3<f32> {
    // Marine organisms often show rim scattering
    let rimDot = 1.0 - max(0.0, dot(n, -l));
    let rimScatter = pow(rimDot, 3.0) * WORM_SCATTERING;
    
    // Absorption through tissue
    let absorption = exp(-thickness * 1.5);
    
    // Glowing tips have internal scattering
    var internalGlow = vec3<f32>(0.0);
    if (isGlowing) {
        internalGlow = baseColor * absorption * 0.5;
    }
    
    return baseColor * rimScatter * absorption + internalGlow;
}

// Calculate alpha for deep sea organisms
fn calculateMarineAlpha(mat: f32, thickness: f32, n: vec3<f32>, l: vec3<f32>, 
                        isGlowing: bool, glowIntensity: f32) -> f32 {
    var alpha = 1.0;
    
    if (mat == 2.0) {  // Worm body
        // Tube worm tissue absorption
        let absorption = exp(-thickness * WORM_TISSUE_DENSITY);
        alpha = 0.35 + absorption * 0.6;
        
        // Backlit rim glow reduces alpha
        let rimLight = pow(1.0 - max(0.0, dot(n, l)), 2.0);
        alpha = mix(alpha, alpha * 0.8, rimLight * 0.5);
        
    } else if (mat == 3.0) {  // Glowing tip
        // Bioluminescent emission creates transparency
        let baseAlpha = GLOW_TRANSPARENCY;
        alpha = mix(baseAlpha, 0.5, glowIntensity * 0.4);
        
    } else if (mat == 4.0) {  // Vent body
        // Mineral deposits are nearly opaque
        alpha = 0.92;
        
    } else {  // Floor
        alpha = 0.95;
    }
    
    return clamp(alpha, 0.3, 0.98);
}

// --- Upgrade helpers (2026-09-27) ---

const CROWN_GILLS: f32 = 14.0;     // even, so the angular pattern wraps at the atan2 seam
const CHAIN_SPEED: f32 = 6.0;      // world units / s for the click relay between worms
const MAT_COLOR_SULPHUR: vec3<f32> = vec3<f32>(1.0, 0.92, 0.7);
const MAT_COLOR_ORANGE: vec3<f32> = vec3<f32>(1.0, 0.42, 0.1);
const MAT_COLOR_TEAL: vec3<f32> = vec3<f32>(0.05, 0.6, 0.5);

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Same world mapping as the mouse spotlight, anchored to the camera ground position
// (target.z = 0.5 * clock). Pass the clock of the moment the point was placed.
fn viewToWorld(uvxy: vec2<f32>, atClock: f32) -> vec2<f32> {
    return vec2<f32>(uvxy.x * 10.0 - 5.0, atClock * 0.5 + uvxy.y * 8.0 - 4.0);
}

struct WormFrame {
    q: vec3<f32>,        // worm-local position (swayed axis at x=z=0, y=0 at the ground)
    h: f32,              // per-worm hash
    height: f32,
    radius: f32,
    center: vec2<f32>,   // worm cell centre in world xz
};

// Mirrors the worm cell + sway logic of map() (keep in sync) so shading can find the swayed axis.
fn wormFrame(p: vec3<f32>) -> WormFrame {
    let cell_size = mix(10.0, 4.0, u.zoom_params.x);
    let id = floor(p.xz / cell_size);
    let q_xz = (fract(p.xz / cell_size) - 0.5) * cell_size;
    let h = hash(id);
    let center = (id + 0.5) * cell_size;
    let ground_y = -4.0 - fbm(center * 0.2) * 2.0;
    var q = vec3<f32>(q_xz.x, p.y - ground_y, q_xz.y);
    let time = u.config.x;
    let sway_amount = (q.y * 0.15) * swayGain();
    q.x -= sin(time * 0.5 + h * 10.0) * sway_amount;
    q.z -= cos(time * 0.3 + h * 10.0) * sway_amount;
    var f: WormFrame;
    f.q = q;
    f.h = h;
    f.height = 2.0 + h * 3.0;
    f.radius = 0.15 + h * 0.1;
    f.center = center;
    return f;
}

// IDEA 3 + feeding bloom: x = local click bloom at the tip, y = chain-reaction pulse of this worm.
// Ages use the real clock (config.x), the same clock as ripple.z.
fn clickField(pxz: vec2<f32>, wcenter: vec2<f32>, wh: f32, clock: f32) -> vec2<f32> {
    var bloom = 0.0;
    var chain = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = clock - ripple.z;
        if (age <= 0.0 || age > 9.0) { continue; }
        let cw = viewToWorld(ripple.xy, ripple.z);
        let rDist = length(pxz - cw);
        if (rDist < 1.5 && age < 3.0) {
            bloom += exp(-rDist) * (1.0 - age * 0.3) * 0.4;
        }
        // Arrival-gated relay: this worm fires only once the front (plus its own reaction lag) reaches it.
        let wd = length(wcenter - cw);
        let a = age - (wd / CHAIN_SPEED + wh * 0.4);
        if (a > 0.0) {
            chain += smoothstep(0.0, 0.1, a) * exp(-a * 1.7) * exp(-wd * 0.05);
        }
    }
    return vec2<f32>(bloom, min(chain, 2.0));
}

// IDEA 2: distance to, and hash of, the nearest thermal vent centre (3x3 scan of the 30-unit vent cells in map()).
fn nearestVent(pxz: vec2<f32>) -> vec2<f32> {
    let cs = 30.0;
    let base = floor(pxz / cs);
    var best = 1000.0;
    var bh = 0.0;
    for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
            let cell = base + vec2<f32>(f32(i), f32(j));
            let vh = hash(cell + vec2<f32>(12.34, 56.78));
            if (vh > 0.7) {
                let d = length(pxz - (cell + 0.5) * cs);
                if (d < best) { best = d; bh = vh; }
            }
        }
    }
    return vec2<f32>(best, bh);
}

// IDEA 4: black-smoker plume. x = smoke density, y = hot vent-mouth glow, at p.
// Only the vent cell under p is tested, and the fbm ground lookup runs only inside
// the plume's bounding radius, so open water pays a single hash per march step.
fn plumeField(p: vec3<f32>, clock: f32, bass: f32) -> vec3<f32> {
    let cs = 30.0;
    let cell = floor(p.xz / cs);
    let vh = hash(cell + vec2<f32>(12.34, 56.78));
    if (vh <= 0.7) { return vec3<f32>(0.0); }
    let center = (cell + 0.5) * cs;
    let r = length(p.xz - center);
    if (r > 3.4) { return vec3<f32>(0.0); }
    let ventTop = -4.0 - fbm(center * 0.2) * 2.0 + 3.0 + vh * 2.0;
    let hy = p.y - ventTop;
    if (hy < -0.4 || hy > 14.0) { return vec3<f32>(0.0); }
    // z = 1 inside the bounds: the march takes short steps here so the smoke is sampled.
    let rise = max(hy, 0.0);
    let R = 0.45 + rise * 0.18;
    // Rising billows: noise advected upward, drifting with the current.
    let billow = noise(vec2<f32>(rise * 1.3 - clock * 0.9 - bass * 0.5, r * 2.2 + vh * 17.0));
    let dens = (1.0 - smoothstep(R * 0.3, R, r)) * (0.45 + 0.8 * billow) * exp(-rise * 0.12)
             * smoothstep(-0.4, 0.1, hy);
    let mouth = exp(-r * 2.6) * exp(-abs(hy - 0.1) * 3.0);
    return vec3<f32>(dens, mouth, 1.0);
}

// Sway gain shared by map() and wormFrame() (keep in sync). Bass deepens the current, as the audio-season note
// always said (an amplitude: no time x audio).
fn swayGain() -> f32 {
    return u.zoom_params.y * (1.0 + plasmaBuffer[0].x * 0.55);
}

// 0 in silence, close to 1 once music plays. It saturates, so an idea stays in instead of flickering with the beat.
fn musicGate(level: f32) -> f32 {
    return 1.0 - exp(-7.0 * max(level, 0.0));
}

// IDEA 11: how strongly the vent mouth lights a flake at p: only inside the smoke, most just above the mouth.
fn plumeLight(p: vec3<f32>, clock: f32, bass: f32) -> f32 {
    let pf = plumeField(p, clock, bass);
    if (pf.x <= 0.0) { return 0.0; }
    let center = (floor(p.xz / 30.0) + 0.5) * 30.0;
    let vh = hash(floor(p.xz / 30.0) + vec2<f32>(12.34, 56.78));
    let rise = max(p.y - (-4.0 - fbm(center * 0.2) * 2.0 + 3.0 + vh * 2.0), 0.0);
    return smoothstep(0.05, 0.4, pf.x) * exp(-rise * 0.28);
}

// IDEA 9: scavenger. A giant isopod (0.9 units long) walks a chord through the light pool under a worm, seen
// from above as a shape on the floor. x = body cover, y = plate edges, z = eyes, w = the shade under it.
// Each worm cell has its own animal, its own heading and a long pause between crossings.
fn scavenger(pxz: vec2<f32>, clock: f32) -> vec4<f32> {
    let cs = mix(10.0, 4.0, u.zoom_params.x);
    let id = floor(pxz / cs);
    let h = hash(id + vec2<f32>(5.7, 91.3));
    let trip = fract(clock / 17.0 + h * 9.0) / 0.62;          // walks for 62 % of the time
    if (trip >= 1.0) { return vec4<f32>(0.0); }
    let heading = h * 37.0;
    let dir = vec2<f32>(cos(heading), sin(heading));
    let side = vec2<f32>(-dir.y, dir.x);
    let span = cs * 0.42;
    let gait = clock * 5.0 + h * 20.0;
    // The chord misses the tube, and the path wanders a little.
    let at = dir * (trip * 2.0 - 1.0) * span + side * (0.75 + 0.18 * sin(trip * 9.0 + h * 6.0));
    let rel = (fract(pxz / cs) - 0.5) * cs - at;
    let b = vec2<f32>(dot(rel, dir), dot(rel, side) + 0.012 * sin(gait)) / 0.45;   // x = 1 at the nose
    if (abs(b.x) > 1.9 || abs(b.y) > 1.5) { return vec4<f32>(0.0); }
    let shown = smoothstep(0.0, 0.08, trip) * (1.0 - smoothstep(0.92, 1.0, trip));
    // Oval of overlapping plates, blunt at the head, a fan at the tail.
    let half = 0.46 * sqrt(max(1.0 - b.x * b.x * 0.96, 0.0)) * (1.0 + 0.08 * cos(b.x * 22.0));
    let body = (1.0 - smoothstep(half - 0.05, half + 0.04, abs(b.y))) * step(abs(b.x), 1.02);
    let plates = body * smoothstep(0.72, 1.0, cos((b.x + 0.35 * b.y * b.y) * 22.0));
    // Seven legs a side: each swings about its hip, neighbours out of step.
    let hip = clamp(floor(b.x / 0.22 + 0.5), -3.0, 3.0);
    let s = sign(b.y);
    let swing = 0.13 * sin(gait + hip * 1.9 + s * 1.57);
    let out = clamp((abs(b.y) - 0.40) / 0.48, 0.0, 1.0);
    let legX = hip * 0.22 + (swing - 0.10 * hip * 0.33) * out - 0.05 * out * out;
    let leg = (1.0 - smoothstep(0.018, 0.05, abs(b.x - legX))) * step(0.3, abs(b.y)) * (1.0 - smoothstep(0.80, 0.90, abs(b.y)));
    // Two long feelers sweep ahead of it.
    let ahead = clamp((b.x - 0.85) / 0.8, 0.0, 1.0);
    let feelY = 0.14 + 0.42 * ahead + 0.06 * sin(gait * 0.4 + s) * ahead;
    let feeler = (1.0 - smoothstep(0.012, 0.04, abs(abs(b.y) - feelY))) * step(0.85, b.x) * (1.0 - smoothstep(0.7, 1.0, ahead));
    let eyeD = length(vec2<f32>(b.x - 0.86, abs(b.y) - 0.19));
    let shade = exp(-dot(b * vec2<f32>(0.9, 1.5), b * vec2<f32>(0.9, 1.5)) * 1.3);
    return vec4<f32>(max(body, max(leg, feeler) * 0.9), plates, 1.0 - smoothstep(0.05, 0.10, eyeD), shade) * shown;
}

// IDEA 10: chimney crust. rgb = mineral colour, a = cover. `seam` receives the hot light in the cracks.
// v runs 0 at the foot to 1 at the mouth.
fn chimneyCrust(p: vec3<f32>, clock: f32, seam: ptr<function, f32>) -> vec4<f32> {
    let center = (floor(p.xz / 30.0) + 0.5) * 30.0;
    let vh = hash(floor(p.xz / 30.0) + vec2<f32>(12.34, 56.78));
    let foot = -4.0 - fbm(center * 0.2) * 2.0;
    let v = clamp((p.y - foot) / (3.0 + vh * 2.0), 0.0, 1.0);
    let rel = p.xz - center;
    let around = rel / max(length(rel), 1e-3);                 // no angle, so no seam at the back
    let lump = fbm(around * 2.6 + vec2<f32>(p.y * 1.1, vh * 31.0));
    let ledge = 0.5 + 0.5 * sin(p.y * 7.0 + lump * 9.0);       // sagging shelves, one below the other
    let grain = noise(vec2<f32>(around.x * 9.0 + p.y * 6.0, around.y * 9.0 - p.y * 5.0));
    let cover = smoothstep(0.30, 0.62, lump + 0.28 * ledge - 0.05);
    let anhydrite = vec3<f32>(0.62, 0.60, 0.54);
    let rust = vec3<f32>(0.40, 0.15, 0.05);
    let sulphide = vec3<f32>(0.16, 0.17, 0.13);
    let old = mix(sulphide, rust, smoothstep(0.35, 0.65, grain));
    let fresh = smoothstep(0.35, 0.95, v + 0.25 * (lump - 0.5));
    let crackLine = abs(noise(around * 3.4 + vec2<f32>(p.y * 1.9, vh * 11.0)) - 0.5);
    *seam = (1.0 - smoothstep(0.0, 0.035, crackLine)) * smoothstep(0.25, 0.8, v) * (0.7 + 0.3 * sin(clock * 1.3 + p.y * 3.0));
    return vec4<f32>(mix(old, anhydrite, fresh) * (0.55 + 0.45 * ledge) * (0.75 + 0.5 * grain), cover);
}

fn tipHue(hue: f32) -> vec3<f32> {
    let k = vec3<f32>(1.0, 2.0/3.0, 1.0/3.0);
    let p_col = abs(fract(vec3<f32>(hue) + k) * 6.0 - 3.0);
    return clamp(p_col - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
}

// IDEA 8: peristaltic light pulse. x = the wave's band at this height, y = the tube's growth-ring phase.
// The front climbs from the base to the crown at a constant rate (period 4.5 s, a per-worm phase).
fn tubePulse(wf: WormFrame, clock: f32) -> vec2<f32> {
    let phase = fract(clock / 4.5 + wf.h * 7.0);
    let front = phase * (wf.height + 0.8);
    let dy = (wf.q.y - front) / 0.3;
    return vec2<f32>(exp(-dy * dy), 0.5 + 0.5 * cos(wf.q.y * 28.0));
}

// IDEA 7: marine snow. A world-fixed lattice of flakes sinking along world -y (so the drift is right in any
// camera orientation) and drifting a little with the current. 14 depth slices, each tests the lattice cell it
// lands in with the exact ray-to-flake distance, so flakes keep perspective size; slices past the hit are skipped.
fn marineSnow(ro: vec3<f32>, rd: vec3<f32>, tHit: f32, clock: f32) -> f32 {
    let cs = 1.7;
    let drift = vec3<f32>(-0.05, 0.22, 0.0) * clock / cs;
    var acc = 0.0;
    for (var k = 0; k < 14; k++) {
        let D = 2.0 + f32(k) * 1.15;
        if (D >= tHit) { break; }
        let cell = floor((ro + rd * D) / cs + drift);
        let h = hash(cell.xy + cell.z * 17.3);
        if (h > 0.7) {
            let jit = vec3<f32>(hash(cell.xy * 1.7 + cell.z), hash(cell.yz * 2.3 + 3.1), hash(cell.zx * 1.3 + 7.7));
            let C = (cell + 0.2 + 0.6 * jit - drift) * cs;
            let d = length(cross(rd, C - ro));
            let r = 0.05 + 0.06 * hash(cell.xy + 9.1);
            let twinkle = 0.6 + 0.4 * sin(clock * 2.5 + h * 60.0);
            acc += exp(-(d * d) / (r * r)) * twinkle * exp(-D * 0.09);
        }
    }
    return acc;
}

// IDEA 11: snow in the plume. The same lattice of flakes, read where the ray runs through smoke (tSmoke): vents
// stand beyond the reach of marineSnow, whose flakes are too dim to see that far. Here the vent mouth lights them
// from below, so a flake flares as it sinks into the smoke and goes grey when it leaves. The light is asked at
// the flake's own centre, so a flake turns on and off as one.
fn plumeSnow(ro: vec3<f32>, rd: vec3<f32>, tSmoke: f32, tHit: f32, clock: f32, bass: f32) -> f32 {
    let cs = 1.7;
    let drift = vec3<f32>(-0.05, 0.22, 0.0) * clock / cs;
    let first = floor(tSmoke / 1.15) - 3.0;      // slices fixed along the ray, so they do not slide with tSmoke
    var lit = 0.0;
    for (var k = 0; k < 7; k++) {
        let D = (first + f32(k)) * 1.15;
        if (D < 0.5) { continue; }
        if (D >= tHit) { break; }
        let cell = floor((ro + rd * D) / cs + drift);
        let h = hash(cell.xy + cell.z * 17.3);
        if (h > 0.4) {
            let jit = vec3<f32>(hash(cell.xy * 1.7 + cell.z), hash(cell.yz * 2.3 + 3.1), hash(cell.zx * 1.3 + 7.7));
            let C = (cell + 0.2 + 0.6 * jit - drift) * cs;
            let d = length(cross(rd, C - ro));
            let r = 0.07 + 0.05 * hash(cell.xy + 9.1);
            let flake = exp(-(d * d) / (r * r)) + 0.20 * exp(-(d * d) / (r * r * 5.0));
            if (flake > 0.01) {
                lit += flake * plumeLight(C, clock, bass) * exp(-D * 0.02);
            }
        }
    }
    return lit;
}

// --- Map Function ---

fn map(p: vec3<f32>) -> vec2<f32> {
    // 1. Terrain
    let d_floor = p.y + 4.0 + fbm(p.xz * 0.2) * 2.0;

    // 2. Tube Worms (Domain Repetition)
    let density = mix(10.0, 4.0, u.zoom_params.x);
    let cell_size = density;

    let id = floor(p.xz / cell_size);
    let q_xz = (fract(p.xz / cell_size) - 0.5) * cell_size;

    var h = hash(id);

    let cell_center = (id + 0.5) * cell_size;
    let ground_y = -4.0 - fbm(cell_center * 0.2) * 2.0;

    var q = vec3<f32>(q_xz.x, p.y - ground_y, q_xz.y);

    // Swaying Logic
    var time = u.config.x;
    let current_strength = swayGain();
    let sway_amount = (q.y * 0.15) * current_strength;
    let sway = vec3<f32>(
        sin(time * 0.5 + h * 10.0) * sway_amount,
        0.0,
        cos(time * 0.3 + h * 10.0) * sway_amount
    );
    q.x -= sway.x;
    q.z -= sway.z;

    // Tube Worm geometry
    let worm_height = 2.0 + h * 3.0;
    let worm_radius = 0.15 + h * 0.1;
    let p_worm = q - vec3<f32>(0.0, worm_height * 0.5, 0.0);
    let d_worm = sdCappedCylinder(p_worm, worm_height * 0.5, worm_radius);

    // 3. Thermal Vents (sparser)
    let vent_cell_size = 30.0;
    let vent_id = floor(p.xz / vent_cell_size);
    let vent_q_xz = (fract(p.xz / vent_cell_size) - 0.5) * vent_cell_size;
    let vent_h = hash(vent_id + vec2<f32>(12.34, 56.78));

    var d_vent = 1000.0;

    if (vent_h > 0.7) {
        let vent_center = (vent_id + 0.5) * vent_cell_size;
        let vent_ground_y = -4.0 - fbm(vent_center * 0.2) * 2.0;
        let q_vent = vec3<f32>(vent_q_xz.x, p.y - vent_ground_y, vent_q_xz.y);

        let vent_height = 3.0 + vent_h * 2.0;
        let vent_r1 = 1.5;
        let vent_r2 = 0.5;
        let p_vent = q_vent - vec3<f32>(0.0, vent_height * 0.5, 0.0);
        d_vent = sdCappedCone(p_vent, vent_height * 0.5, vent_r1, vent_r2);
    }

    // Material logic
    var d = d_floor;
    var mat = 1.0;

    if (d_worm < d) {
        d = d_worm;
        mat = 2.0;
        let rel_h = q.y;
        if (rel_h > worm_height - 0.5) {
            mat = 3.0;
        }
    }

    if (d_vent < d) {
        d = d_vent;
        mat = 4.0;
    }

    return vec2<f32>(d, mat);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    var d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

struct MarchResult {
    t: f32,
    mat: f32,
    smoke: f32,   // fog-weighted plume optical depth along the ray (IDEA 4)
    mouth: f32,   // fog-weighted vent-mouth glow along the ray (IDEA 4)
    smokeT: f32,  // mean distance of that smoke along the ray (IDEA 11)
};

fn raymarch(ro: vec3<f32>, rd: vec3<f32>, clock: f32, bass: f32) -> MarchResult {
    var t = 0.1;
    var mat = 0.0;
    var smoke = 0.0;
    var mouth = 0.0;
    var smokeT = 0.0;
    for(var i=0; i<160; i++) { // +32 steps: budget for the capped stride inside plumes
        var p = ro + rd * t;
        var res = map(p);
        var d = res.x;
        mat = res.y;
        if(d < 0.001 || t > 100.0) { break; }
        // The plume is not part of the SDF, so inside its bounds the stride is capped
        // and the smoke integrated over the step actually taken.
        let pf = plumeField(p, clock, bass);
        var stepLen = d;
        if (pf.z > 0.5) {
            stepLen = min(d, 0.45);
            let w = stepLen * exp(-t * 0.03);
            smoke += pf.x * w;
            smokeT += pf.x * w * t;
            mouth += pf.y * w;
        }
        t += stepLen;
    }
    var r: MarchResult;
    r.t = t;
    r.mat = mat;
    r.smoke = smoke;
    r.mouth = mouth;
    r.smokeT = smokeT / max(smoke, 1e-4);
    return r;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    let prev = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);

    var uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;

    // Camera
    var mouse = u.zoom_config.yz;
    var time = u.config.x * 0.1;   // camera drift clock only
    let clock = u.config.x;        // real clock (ripple.z, animation)

    let yaw = (mouse.x - 0.5) * 10.0 + time * 0.5;
    let pitch = ((mouse.y - 0.5)) * 2.0;
    let dist = 10.0;

    let target_pos = vec3<f32>(0.0, -2.0, time * 5.0);

    let ro = vec3<f32>(
        target_pos.x + sin(yaw) * dist,
        target_pos.y + pitch * 5.0 + 5.0,
        target_pos.z + cos(yaw) * dist
    );

    let forward = normalize(target_pos - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
    let up = cross(forward, right);
    // Screen rows grow downward; negate uv.y so world-up (vent plumes, worm
    // crowns) points up the screen instead of the seabed hanging overhead.
    let rd = normalize(forward + right * uv.x - up * uv.y);

    // === AUDIO SEASONS FOR THE ABYSS (Grok upgrade) ===
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Bass = harsh/deep currents (more sway, slightly reduced glow)
    // Mids = bloom / nutrient upwelling (stronger bioluminescence)
    // Treble = volatile / "feeding frenzy" (erratic pulses, higher local glow)
    let seasonBloom = mids * 0.7;
    let seasonHarsh = bass * 0.55;
    let seasonVolatile = treble * 0.8;

    let res = raymarch(ro, rd, clock, bass);
    var t = res.t;
    var mat = res.mat;

    var color = vec3<f32>(0.0);
    var alpha = 1.0;
    let fogColor = vec3<f32>(0.0, 0.02, 0.05);
    let lightDir = normalize(vec3<f32>(0.2, 1.0, 0.2));

    if (t < 100.0) {
        var p = ro + rd * t;
        let n = calcNormal(p);

        // Grok upgrade: mouse as submarine spotlight (hoisted for whole hit block)
        // Spotlight world position is anchored to the camera ground point (== HEAD mapping at clock 0);
        // viewToWorld() is the shared mapping that click ripples use too.
        let mouseSpot = smoothstep(0.4, 0.05, length(p.xz - viewToWorld(mouse, clock))) * u.zoom_config.w;

        let diff = max(dot(n, lightDir), 0.0);

        // Caustics projection
        let caustic_time = u.config.x * 2.0;
        let caustic_noise = noise(p.xz * 0.5 + caustic_time * 0.1);
        let caustic = smoothstep(0.4, 0.8, caustic_noise) * 0.5;

        var baseColor = vec3<f32>(0.05, 0.05, 0.07);
        var thickness = 0.2;
        var isGlowing = false;
        var glowIntensity = 0.0;
        var matGlow = vec3<f32>(0.0);
        var clickBloom = 0.0;
        var scavLight = 0.0;

        if (mat == 2.0) { // Worm Body
            baseColor = vec3<f32>(0.1, 0.05, 0.05);
            thickness = 0.12;
            
            // Add marine organism SSS
            let sss = marineOrganismSSS(n, lightDir, thickness, baseColor, false);
            baseColor += sss * 0.3;

            // IDEA 8: a luminous wave climbs the tube, lighting its growth rings one segment at a time.
            let wfb = wormFrame(p);
            let tp = tubePulse(wfb, clock);
            matGlow += tipHue(p.y * 0.1) * tp.x * (0.3 + 0.7 * tp.y) * 1.6 * u.zoom_params.z * (1.0 + seasonVolatile * 0.6);
            
        } else if (mat == 3.0) { // Worm Tip
            isGlowing = true;
            
            // Grok upgrade: Audio seasons + mouse as submarine spotlight
            let seasonGlow = seasonBloom * 0.6 + seasonVolatile * 0.9;
            glowIntensity = u.zoom_params.z * (0.7 + seasonGlow + mouseSpot * 1.8 + bass * 0.25);

            // Click feeding bloom + IDEA 3 chain-reaction. Accumulated BEFORE the colour is built
            // (HEAD added the bloom after baseColor, so it only ever changed alpha).
            let wf = wormFrame(p);
            let cf = clickField(p.xz, wf.center, wf.h, clock);
            clickBloom = cf.x;
            let chain = cf.y;
            glowIntensity += clickBloom + chain * 1.4;
            glowIntensity += tubePulse(wf, clock).x * 0.9; // IDEA 8: the crown flares as the pulse arrives

            let hue = p.y * 0.1;
            var glowColor = tipHue(hue);
            glowColor = mix(glowColor, vec3<f32>(0.7, 1.0, 1.0), clamp(chain, 0.0, 1.0) * 0.6); // IDEA 3 flash tint

            // IDEA 1: plume crown. Radial gill lamellae around the swayed worm axis, in shading/bump only.
            let ang = atan2(wf.q.z, wf.q.x);
            let crownH = clamp((wf.q.y - (wf.height - 0.5)) * 2.0, 0.0, 1.0);
            let retract = clamp(mouseSpot * 1.2 + clickBloom * 2.0 + chain * 1.2, 0.0, 1.0);
            let crownAmp = (1.0 - retract) * (0.35 + 0.65 * crownH);
            let gphase = ang * CROWN_GILLS + wf.q.y * 3.0 - clock * 0.35;
            let lam = smoothstep(0.12, 0.88, 0.5 + 0.5 * cos(gphase));
            let barb = 0.5 + 0.5 * sin(wf.q.y * 46.0 + ang * CROWN_GILLS * 0.5);
            let gill = lam * (0.75 + 0.25 * barb);
            let tang = vec3<f32>(-sin(ang), 0.0, cos(ang));
            let nb = normalize(n + tang * (-sin(gphase)) * crownAmp * 0.7);
            let gillRim = pow(1.0 - max(dot(nb, -rd), 0.0), 3.0);
            let crownMod = mix(1.0, 0.3 + 1.2 * gill, crownAmp);

            baseColor = glowColor * 2.0 * glowIntensity;
            baseColor *= crownMod;
            baseColor += glowColor * gillRim * crownAmp * 0.6 * glowIntensity;
            baseColor *= (0.8 + 0.2 * sin(u.config.x * 2.0));
            thickness = 0.05; // Very thin at glowing tip
            
        } else if (mat == 4.0) { // Vent Body
            baseColor = vec3<f32>(0.02, 0.02, 0.02);
            let crustGate = musicGate(bass);
            if (crustGate > 0.0) { // IDEA 10
                var seam = 0.0;
                let crust = chimneyCrust(p, clock, &seam);
                baseColor = mix(baseColor, crust.rgb, crust.a * crustGate);
                matGlow += vec3<f32>(1.0, 0.36, 0.07) * seam * crustGate * (0.7 + bass * 0.8) * (0.5 + u.zoom_params.z * 0.5);
            }
        } else if (mat == 1.0) { // Floor
            // IDEA 2: chemosynthetic bacterial mat, zoned by distance to the nearest vent.
            let nv = nearestVent(p.xz);
            let matR = 8.0 + nv.y * 8.0;
            let zoneT = clamp(nv.x / matR, 0.0, 1.0);
            let reach = 1.0 - smoothstep(0.35, 1.0, zoneT);
            let patchy = fbm(p.xz * 0.9 + vec2<f32>(7.0));
            let cover = reach * smoothstep(0.32, 0.62, patchy + reach * 0.35);
            let mcol = mix(mix(MAT_COLOR_SULPHUR, MAT_COLOR_ORANGE, smoothstep(0.05, 0.45, zoneT)),
                           MAT_COLOR_TEAL, smoothstep(0.4, 0.85, zoneT));
            let breathe = 0.75 + 0.25 * sin(nv.x * 0.9 - clock * 1.2 + nv.y * 6.0);
            matGlow = mcol * cover * breathe * 0.3 * u.zoom_params.z * (1.0 + seasonBloom * 0.8 + mouseSpot);
        }

        // IDEA 5: tip-light pools. The crown of this cell's worm is a light source:
        // the seabed and vent flanks under it pick up its hue with inverse-square-ish
        // falloff. Uses the swayed worm frame, so the pool slides as the worm sways.
        if (mat == 1.0 || mat == 4.0) {
            let wf = wormFrame(p);
            let tipLocal = vec3<f32>(0.0, wf.height - 0.25, 0.0);
            let toTip = tipLocal - wf.q;
            let dTip = length(toTip);
            let tipWorldY = p.y + toTip.y;
            let lambert = max(dot(n, toTip / max(dTip, 1e-3)), 0.0);
            let poolGlow = u.zoom_params.z * (0.7 + seasonBloom * 0.6 + seasonVolatile * 0.9)
                         * (0.8 + 0.2 * sin(u.config.x * 2.0));
            // Only this cell's worm lights the floor: fade toward the cell border
            // so neighbouring pools don't meet in a visible seam grid.
            let poolCs = mix(10.0, 4.0, u.zoom_params.x);
            let poolQc = abs(fract(p.xz / poolCs) - 0.5);
            let edgeFade = 1.0 - smoothstep(0.3, 0.5, max(poolQc.x, poolQc.y));
            let pool = lambert * poolGlow * edgeFade / (1.0 + dTip * dTip * 0.6);
            matGlow += tipHue(tipWorldY * 0.1) * pool * 0.5;
            scavLight = pool;
        }

        // Apply lighting
        var lighting = baseColor * (diff * 0.5 + 0.5);

        // Add Caustics to non-emissive parts
        if (mat != 3.0) {
            lighting += vec3<f32>(0.1, 0.2, 0.3) * caustic * diff;
            lighting += matGlow;
            // IDEA 9: the animal takes light away. It is as clear as the pool it crosses is bright.
            let scavGate = musicGate(mids);
            if (mat == 1.0 && scavGate > 0.0) {
                let sv = scavenger(p.xz, clock) * scavGate * smoothstep(0.015, 0.10, scavLight);
                lighting *= 1.0 - 0.45 * sv.w;
                lighting = mix(lighting, vec3<f32>(0.006, 0.007, 0.010) + lighting * 0.10 * sv.y, sv.x);
                lighting += vec3<f32>(0.75, 1.0, 0.85) * sv.z * (0.25 + min(treble, 1.0) * 1.2);
            }
        } else {
            lighting = baseColor;
        }

        color = lighting;

        // Fog
        let fogAmount = 1.0 - exp(-t * 0.03);
        color = mix(color, fogColor, fogAmount);
        
        // Calculate marine organism alpha
        alpha = calculateMarineAlpha(mat, thickness, n, lightDir, isGlowing, glowIntensity);

        // Depth-based water clarity fog
        let clarity = u.zoom_params.w * 0.05 + 0.005;
        alpha = alpha * exp(-t * clarity);

        // Bioluminescence glow slightly reduces alpha
        if (isGlowing) {
            alpha = mix(alpha, 0.35, glowIntensity * 0.15);
        }

        // Grok upgrade: Mouse spotlight + bloom seasons + ripple disturbance (life is attracted to movement)
        if (isGlowing) {
            alpha = mix(alpha, alpha * 0.6 + 0.3, mouseSpot * 0.5 + seasonBloom * 0.3);
        }

        // Click feeding bloom (computed above, before the tip colour) also thins the tip alpha as in HEAD.
        if (isGlowing) {
            alpha = mix(alpha, 0.5, clamp(clickBloom * 0.5, 0.0, 1.0));
        }

    } else {
        color = fogColor;
        alpha = 0.0;
    }

    // IDEA 4: black-smoker plumes. Mineral smoke absorbs what is behind it and
    // scatters a little of the down-welling caustic light; the vent mouth glows.
    let smokeOpacity = 1.0 - exp(-res.smoke * 0.45);
    let smokeScatter = vec3<f32>(0.07, 0.10, 0.13) * (0.8 + mids * 0.6);
    color = mix(color, smokeScatter, smokeOpacity * 0.85);
    color += vec3<f32>(1.0, 0.38, 0.08) * min(res.mouth, 2.0) * 0.8 * (0.6 + u.zoom_params.z * 0.5 + bass * 0.5);
    alpha = max(alpha, smokeOpacity * 0.7);

    // IDEA 7: marine snow, in front of anything the ray did not reach first.
    let snow = marineSnow(ro, rd, t, clock);
    color += vec3<f32>(0.5, 0.72, 0.9) * snow * (0.5 + mids * 0.5);
    alpha = max(alpha, clamp(snow, 0.0, 1.0) * 0.7);
    let plumeGate = musicGate(bass);
    if (plumeGate > 0.0 && res.smoke > 0.01) { // IDEA 11
        let lit = plumeSnow(ro, rd, res.smokeT, t, clock, bass) * plumeGate;
        color += vec3<f32>(1.0, 0.62, 0.30) * min(lit * 2.0, 2.0);
        alpha = max(alpha, clamp(lit, 0.0, 1.0) * 0.8);
    }

    // Temporal feedback via dataTextureA
    let decay = 0.96;
    let a = clamp(alpha, 0.0, 1.0);
    let display = aces(color * 1.4);
    let temporal = mix(prev.rgb * decay, display, 0.25);
    let temporalA = mix(prev.a * decay, a, 0.25);
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(temporal, temporalA));

    // Final premultiplied write with improved alpha for layering
    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display * a, a));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(t / 100.0, 0.0, 0.0, 0.0));
}
