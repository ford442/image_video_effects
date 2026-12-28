// ═══════════════════════════════════════════════════════════════════
//  Magnetic Ferrofluid
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-12-13, 2026-12-27
//  Ideas: Rosensweig hexagonal spike lattice; labyrinthine fingering; Rayleigh l=2/l=3 ringing; studio softbox; secondary peak bifurcation above the critical field; magnetite chains along the applied field; magnetic stress field (tension across H, compression along H); spike-neck stress rings;
//         spike meniscus (music); lattice lean toward the pointer (music, hold);
//         Rayleigh-Plateau pinch-off droplets (hard bass hit)
//  Default look: the 2026-12-27 ideas wait for sound or a held pointer; at rest the picture is unchanged
//  Rescue 2026-12-27: click shells took the click without the generative y flip
//  A packing: ACES display RGBA in A. Alpha of texels (0..4, 0) = play, lean x, lean y, slow bass and
//             last hit time while non-zero, as -(value + 2); C.a is read only there
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Magnetic Strength (Spikes), y=Fluid Density, z=Oscillation Speed, w=Iridescence Shift

const HIT_CYCLE: f32 = 8.0;    // the hit time is stored modulo this many seconds
const VOLLEY: f32 = 1.75;      // seconds from a bass hit until its last droplet is back

// Per-invocation state, set once in main().
var<private> gLean: vec3<f32>;  // lean of the lattice toward the pointer, world space, |gLean| <= 1
var<private> gLeaning: bool;
var<private> gHitAge: f32;      // seconds since the last hard bass hit, -1 when none is in flight
var<private> gHitSeed: f32;
var<private> gDrops: i32;       // droplets in flight; the arrays below hold what map() needs of each
var<private> gDropDir: array<vec4<f32>, 3>;    // xyz = axis, w = distance of the droplet from the centre
var<private> gDropSize: array<vec4<f32>, 3>;
var<private> gDropShape: array<vec4<f32>, 3>;

// --- Helper Functions ---

// State texels: a value lives in the alpha of a row-0 texel of A as -(value + 2), only while it is
// non-zero. An alpha is never negative, so a plain alpha (or another shader's) reads back as 0.
fn stateAt(x: i32) -> f32 {
    let a = textureLoad(dataTextureC, vec2<i32>(x, 0), 0).a;
    return select(0.0, -a - 2.0, a < -0.5);
}

// One heavy step toward a goal, with a floor on the step so it always arrives (16-bit A included).
fn creep(v: f32, goal: f32, rate: f32) -> f32 {
    let gap = goal - v;
    return v + clamp(gap, -max(abs(gap) * rate, 0.004), max(abs(gap) * rate, 0.004));
}

fn hash11(n: f32) -> f32 {
    return fract(sin(n * 127.1 + 11.7) * 43758.5453);
}

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Native idea 1: Rosensweig normal-field instability. Above the critical
// field Hc the flat interface breaks into a hexagonal lattice of peaks whose
// spacing is set by the capillary wavenumber kc = sqrt(rho*g/sigma); the
// amplitude grows as a supercritical sqrt(H - Hc) bifurcation. Evaluated
// triplanar over the fluid mass: three plane waves 120 degrees apart.
fn hexLattice2(q: vec2<f32>, k: f32) -> f32 {
    let k1 = vec2<f32>(1.0, 0.0);
    let k2 = vec2<f32>(-0.5, 0.8660254);
    let k3 = vec2<f32>(-0.5, -0.8660254);
    let h = cos(k * dot(q, k1)) + cos(k * dot(q, k2)) + cos(k * dot(q, k3));
    // h in [-1.5, 3]; peaks (3) are the hexagonal spike sites.
    return clamp((h + 1.5) / 4.5, 0.0, 1.0);
}

// `shift` slides the lattice in space (idea 10); the face weights stay with the surface point.
fn rosensweigLattice(p: vec3<f32>, kc: f32, shift: vec3<f32>) -> f32 {
    let w = pow(abs(normalize(p + vec3<f32>(1e-5))), vec3<f32>(4.0));
    let ws = w / (w.x + w.y + w.z);
    let q = p - shift;
    let h = hexLattice2(q.yz, kc) * ws.x + hexLattice2(q.zx, kc) * ws.y + hexLattice2(q.xy, kc) * ws.z;
    // Sharpen into cusped Rosensweig peaks.
    return pow(h, 3.0);
}

// Idea 10: lattice lean. The pointer pulls like a magnet: the lattice slides toward it, more at the
// tip of a spike than at its foot, so the spikes tilt.
fn leanShift(p: vec3<f32>) -> vec3<f32> {
    let lift = clamp(length(p) - (1.12 + u.zoom_params.y * 0.65), 0.0, 0.3);
    return gLean * (0.14 + lift * 0.9);
}

// Idea 11: pinch-off. Three spikes stretch on a hard bass hit; the neck (the smooth-union width) thins
// and snaps, and each droplet flies out, slows and falls back, a satellite bead behind it. The axis
// points of the triplanar lattice are always spike sites, so the droplets leave from real tips.
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}

fn launchDroplets(surfaceR: f32) {
    gDrops = 0;
    let first = floor(hash11(gHitSeed) * 6.0);
    for (var i = 0; i < 3; i++) {
        let fi = f32(i);
        let h = hash11(gHitSeed + fi * 5.7 + 1.0);
        let x = (gHitAge - fi * 0.11) / 1.45;
        if (x <= 0.0 || x >= 1.0) { continue; }
        let site = i32(first + fi * 2.0) % 6;
        let sgn = select(1.0, -1.0, site >= 3);
        var axis = vec3<f32>(0.0, sgn, 0.0);
        if (site % 3 == 1) { axis = vec3<f32>(sgn, 0.0, 0.0); }
        if (site % 3 == 2) { axis = vec3<f32>(0.0, 0.0, sgn); }
        let rise = 4.0 * x * (1.0 - x) * (0.62 + h * 0.4);
        let r = (0.095 + h * 0.035) * smoothstep(0.0, 0.1, x) * (1.0 - smoothstep(0.93, 1.0, x));
        gDropDir[gDrops] = vec4<f32>(normalize(axis * surfaceR + gLean * 0.2), surfaceR - 0.06 + rise);
        // Droplet radius, union width at its root, neck thread radius, satellite bead radius.
        gDropSize[gDrops] = vec4<f32>(r,
            0.34 * max(1.0 - smoothstep(0.0, 0.2, x), smoothstep(0.84, 1.0, x)) + 0.002,
            0.055 * (1.0 - smoothstep(0.05, 0.19, x)) * smoothstep(0.0, 0.04, x),
            r * 0.42 * smoothstep(0.2, 0.26, x) * (1.0 - smoothstep(0.7, 0.8, x)));
        // A freshly snapped droplet wobbles between long and flat; the neck is thinnest in the middle.
        gDropShape[gDrops] = vec4<f32>(1.0 - 0.22 * cos(x * 42.0) * exp(-x * 5.0),
            0.65 * smoothstep(0.03, 0.17, x), surfaceR - 0.1, surfaceR - 0.06 + rise * 0.62);
        gDrops = gDrops + 1;
    }
}

fn pinchOff(d_in: f32, pos: vec3<f32>) -> f32 {
    var d = d_in;
    for (var i = 0; i < gDrops; i++) {
        let dir = gDropDir[i].xyz;
        let size = gDropSize[i];
        let shape = gDropShape[i];
        let h = dot(pos, dir);
        let side = pos - dir * h;
        let side2 = dot(side, side);
        let axial = (h - gDropDir[i].w) * shape.x;
        if (size.x > 0.004) {
            d = smin(d, sqrt(side2 + axial * axial) - size.x, size.y);
        }
        if (size.z > 0.003) {
            let root = shape.z;
            let s = clamp((h - root) / max(gDropDir[i].w - root, 0.01), 0.0, 1.0);
            let along = h - mix(root, gDropDir[i].w, s);
            let waist = 1.0 - shape.y * 4.0 * s * (1.0 - s);
            d = smin(d, sqrt(side2 + along * along) - size.z * waist, 0.05);
        }
        if (size.w > 0.004) {
            d = min(d, sqrt(side2 + (h - shape.w) * (h - shape.w)) - size.w);
        }
    }
    return d;
}

// Native idea 2: labyrinthine fingering. When the applied field lies in the
// film plane the hexagonal lattice is no longer selected; the thin film breaks
// into meandering, branching stripe domains (magnetic labyrinth) whose width
// is again set by the critical wavelength and whose walls repel each other.
fn labyrinthFingers(p: vec3<f32>, kc: f32, time: f32) -> f32 {
    // Low-frequency domain warp makes stripes meander and branch.
    let warp = vec3<f32>(
        sin(p.y * 1.7 + time * 0.23) + sin(p.z * 2.3 - time * 0.17),
        sin(p.z * 1.9 - time * 0.19) + sin(p.x * 2.1 + time * 0.21),
        sin(p.x * 1.6 + time * 0.13) + sin(p.y * 2.5 - time * 0.27)
    ) * 0.35;
    let q = p + warp;
    // Stripes run perpendicular to the in-plane (tangential) field direction.
    let fieldDir = normalize(vec3<f32>(1.0, 0.35, 0.2));
    let s1 = cos(kc * dot(q, fieldDir));
    let s2 = cos(kc * 0.93 * dot(q, normalize(vec3<f32>(0.2, 1.0, -0.4))) + 1.3);
    let stripes = max(s1, s2 * 0.85);
    return smoothstep(0.1, 0.95, stripes);
}

// Native idea 3: Rayleigh shape modes. A free liquid drop rings in
// Legendre modes P_l(cos theta) with omega_l ~ sqrt(l(l-1)(l+2)); the l=2
// (prolate/oblate) and l=3 (pear) modes are kicked by bass and ring down.
fn rayleighModes(pos: vec3<f32>, time: f32, bass: f32) -> f32 {
    let c = pos.y / max(length(pos), 1e-3);
    let p2 = 0.5 * (3.0 * c * c - 1.0);
    let p3 = 0.5 * (5.0 * c * c * c - 3.0 * c);
    let a2 = 0.02 + bass * 0.11;
    let a3 = 0.012 + bass * 0.07;
    return p2 * a2 * sin(time * 2.83 * 1.6) + p3 * a3 * sin(time * 5.48 * 1.6 + 1.3);
}

// Native idea 4: studio softbox environment. Two rectangular boxes (warm key,
// cool strip) and a thin horizon line, defined on the reflection direction, so
// the black mirror surface carries the classic ferrofluid product-photo glints.
fn softboxEnv(refl: vec3<f32>) -> vec3<f32> {
    let az = atan2(refl.z, refl.x);
    let el = asin(clamp(refl.y, -1.0, 1.0));
    let key = smoothstep(0.07, 0.0, max(abs(az - 0.7) - 0.32, abs(el - 0.55) - 0.4));
    let strip = smoothstep(0.05, 0.0, max(abs(az + 2.1) - 0.1, abs(el - 0.1) - 0.7));
    let top = smoothstep(0.08, 0.0, max(abs(refl.x) - 0.35, abs(refl.z - 0.15) - 0.25)) * step(0.7, refl.y);
    let horizon = smoothstep(0.035, 0.0, abs(el + 0.03));
    return vec3<f32>(1.0, 0.93, 0.82) * key * 2.6
         + vec3<f32>(0.75, 0.88, 1.0) * strip * 2.2
         + vec3<f32>(1.0) * top * 1.8
         + vec3<f32>(0.5, 0.65, 0.9) * horizon * 0.5;
}

// --- SDFs ---

fn sdSphere(p: vec3<f32>, r: f32) -> f32 {
    return length(p) - r;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// --- Map Function ---

fn map(p: vec3<f32>) -> vec2<f32> {
    var pos = p;
    // Default Oscillation Speed is 1, so this is u.config.x. The slider is a phase, not a rate.
    let time = u.config.x + (u.zoom_params.z - 1.0) * 2.2;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let held = clamp(u.zoom_config.w, 0.0, 1.0);

    // Base fluid mass
    let fluidRadius = 1.15 + u.zoom_params.y * 0.65;
    var d = sdSphere(pos, fluidRadius);
    d -= rayleighModes(pos, time, bass);

    // Magnetic spikes displacement
    let spikeDensity = u.zoom_params.y * 5.0 + 3.0;
    let spikeHeight = u.zoom_params.x * (0.38 + bass * 0.18) + 0.04;

    // Use noise to generate spiky perturbations based on direction
    let spikeDisplacement = sin(spikeDensity * pos.x) * sin(spikeDensity * pos.y) * sin(spikeDensity * pos.z) * spikeHeight;

    // Add time-based oscillation to the spikes
    let oscillation = sin(time + length(pos) * 4.0 + bass * 3.0) * 0.5 + 0.5;

    d += spikeDisplacement * oscillation * 0.55;

    // Rosensweig onset: field H from Magnetic Strength, kicked by bass.
    let fieldH = u.zoom_params.x * (1.0 + bass * 0.45);
    let criticalH = 0.22;
    let supercrit = sqrt(max(fieldH - criticalH, 0.0));
    // Capillary wavenumber: denser fluid -> shorter wavelength; slight
    // tightening with field excess as in the nonlinear regime.
    let kc = (5.0 + u.zoom_params.y * 7.0) * (1.0 + supercrit * 0.25);
    let latticeAmp = supercrit * 0.42;
    // Field orientation: normal (hexagonal peaks) -> tangential (labyrinth) while held.
    let tangential = held;
    if (latticeAmp > 0.0) {
        let shift = leanShift(pos);
        let hexPeaks = rosensweigLattice(pos, kc, shift);
        // Idea: secondary bifurcation. Well above Hc each hex peak fattens into a pair.
        let split = smoothstep(0.45, 0.95, supercrit);
        let hexPair = max(hexPeaks, rosensweigLattice(pos + vec3<f32>(0.09, 0.0, 0.04), kc, shift));
        let hexUse = mix(hexPeaks, hexPair, split);
        let fingers = labyrinthFingers(pos - shift, kc * 0.8, time);
        let relief = mix(hexUse * latticeAmp, fingers * latticeAmp * 0.35, tangential);
        // Lipschitz-safe scaling: surface relief pulls the surface outward.
        d -= relief * 0.4;
        // Idea 10: spikes on the side that faces the pointer stand taller.
        if (gLeaning) {
            d -= relief * 0.4 * (0.75 * dot(pos, gLean) / max(length(pos), 1e-3));
        }
    }

    // Optional: Add smaller orbiting fluid droplets that merge smoothly
    let dropletPos = vec3<f32>(sin(time)*2.0, cos(time*1.3)*1.5, sin(time*0.8)*2.0);
    let d2 = sdSphere(pos - dropletPos, 0.24 + u.zoom_params.y * 0.28);

    d = smin(d, d2, 0.5); // Smoothly blend droplets into the main mass

    if (gDrops > 0) {
        d = pinchOff(d, pos);
    }

    return vec2<f32>(d, 1.0); // ID 1.0 for ferrofluid material
}

// --- Lighting & Rendering ---

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(u.config.z, u.config.w);
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let held = clamp(u.zoom_config.w, 0.0, 1.0);
    let fragCoord = vec2<f32>(id.xy);

    if (fragCoord.x >= dims.x || fragCoord.y >= dims.y) {
        return;
    }

    var uv = (fragCoord * 2.0 - dims) / dims.y;

    // Camera setup
    var ro = vec3<f32>(0.0, 0.0, 5.0);
    // Normalized top-down pointer drives a sprung camera orbit.
    let time = u.config.x;
    // The extraBuffer spring was cleared every frame, so the orbit already followed the pointer.
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let mouseX = mouse.x * 2.0 - 1.0;
    let mouseY = mouse.y * 2.0 - 1.0;

    let temp_ro_yz = rot(mouseY * 1.5) * ro.yz;
    ro.y = temp_ro_yz.x;
    ro.z = temp_ro_yz.y;

    let temp_ro_xz = rot(mouseX * 3.14 + u.config.x * 0.2) * ro.xz;
    ro.x = temp_ro_xz.x;
    ro.z = temp_ro_xz.y;


    let ta = vec3<f32>(0.0, 0.0, 0.0);
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
    let playPrev = stateAt(0);
    let play = clamp(playPrev + clamp(clamp((bass + mids + treble) * 1.2, 0.0, 1.0) - playPrev, -0.006, 0.03), 0.0, 1.0);
    // Idea 10: the lean creeps toward the pointer's offset from the centre.
    let pull = clamp((genPointerUv() * 2.0 - 1.0) * vec2<f32>(dims.x / dims.y, 1.0), vec2<f32>(-0.9), vec2<f32>(0.9)) * max(play, held);
    let lean = vec2<f32>(creep(stateAt(1), pull.x, 0.03), creep(stateAt(2), pull.y, 0.03));
    gLean = uu * lean.x + vv * lean.y;
    gLeaning = lean.x != 0.0 || lean.y != 0.0;
    // Idea 11: a hit is the bass jumping well above its own recent average, one volley at a time.
    let slowPrev = stateAt(3);
    let slowBass = creep(slowPrev, bass, 0.06);
    let clock = time - floor(time / HIT_CYCLE) * HIT_CYCLE;
    var hitMark = stateAt(4);        // clock at the hit + 1, or 0
    gHitAge = -1.0;
    if (hitMark > 0.5) {
        let since = clock - (hitMark - 1.0);
        gHitAge = since + select(0.0, HIT_CYCLE, since < -0.02);
        if (gHitAge > VOLLEY) { gHitAge = -1.0; hitMark = 0.0; }
    } else if (bass > 0.55 && bass - slowPrev > 0.2) {
        hitMark = clock + 1.0;
        gHitAge = 0.0;
    }
    gHitSeed = floor(hitMark * 16.0);
    if (gHitAge >= 0.0) {
        let excess = sqrt(max(u.zoom_params.x * (1.0 + bass * 0.45) - 0.22, 0.0));
        launchDroplets(1.15 + u.zoom_params.y * 0.65 + excess * 0.168);
    }

    // Raymarching
    var t = 0.0;
    var d = 0.0;
    var m = -1.0;
    var hit = false;
    for (var i = 0; i < 100; i++) {
        var p = ro + rd * t;
        let res = map(p);
        d = res.x;
        m = res.y;
        if (d < 0.001) { hit = true; break; }
        if (t > 20.0) { break; }
        t += max(abs(d) * 0.62, 0.002);
    }

    var col = vec3<f32>(0.05, 0.05, 0.08); // Background color
    var peakGlow = 0.0;

    if (hit) {
        var p = ro + rd * t;
        let n = calcNormal(p);

        // Lighting setup
        let lig = normalize(vec3<f32>(1.0, 1.0, 1.0));
        let hal = normalize(lig - rd);

        let dif = clamp(dot(n, lig), 0.0, 1.0);
        let spec = pow(clamp(dot(n, hal), 0.0, 1.0), 64.0);
        let fre = pow(clamp(1.0 + dot(n, rd), 0.0, 1.0), 5.0);

        // Base dark metal color
        var matCol = vec3<f32>(0.1, 0.1, 0.15);

        // Iridescence based on viewing angle and color shift parameter
        let iriPhase = dot(n, rd) * 3.14 + u.zoom_params.w * 5.0;
        let iriCol = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(vec3<f32>(iriPhase) + vec3<f32>(0.0, 2.0, 4.0));

        matCol = mix(matCol, iriCol, vec3<f32>(fre * 0.5));

        col = matCol * dif * (1.5 + bass * 0.4) + vec3<f32>(1.0) * spec * (1.5 + treble) + matCol * fre;

        // Rosensweig peak tips / labyrinth domain walls catch field-aligned light.
        let fieldH = u.zoom_params.x * (1.0 + bass * 0.45);
        let supercrit = sqrt(max(fieldH - 0.22, 0.0));
        if (supercrit > 0.0) {
            let kc = (5.0 + u.zoom_params.y * 7.0) * (1.0 + supercrit * 0.25);
            let shift = leanShift(p);
            let tipMask = pow(rosensweigLattice(p, kc, shift), 2.0);
            let oscTime = time + (u.zoom_params.z - 1.0) * 2.2;
            let fingers = labyrinthFingers(p - shift, kc * 0.8, oscTime);
            let wallMask = 1.0 - abs(fingers * 2.0 - 1.0);
            peakGlow = mix(tipMask, wallMask * 0.6, held) * supercrit;
            let tipCol = mix(vec3<f32>(0.55, 0.75, 1.1), vec3<f32>(1.0, 0.45, 0.9), held);
            col += tipCol * peakGlow * (0.35 + treble * 0.3) * (0.4 + spec * 2.0 + fre);
            // Idea: magnetite chains. Thin dark streaks follow the applied field.
            let fieldDir = normalize(vec3<f32>(0.2, 1.0, 0.15));
            let chainPhase = dot(p, fieldDir) * kc * 2.4;
            let chain = pow(0.5 + 0.5 * sin(chainPhase), 12.0);
            col = col * (1.0 - chain * 0.34 * clamp(supercrit, 0.0, 1.0));
            // ── Magnetic stress. Tension where the surface faces across H,
            // compression where the normal lies along H.
            let align = abs(dot(n, fieldDir));
            let tension = pow(1.0 - align, 2.0);
            col = col * (1.0 - align * 0.28 * clamp(supercrit, 0.0, 1.0));
            col += vec3<f32>(0.45, 0.72, 1.05) * tension * supercrit * (0.22 + spec * 1.4);
            // ── Spike neck. The waist of each Rosensweig peak, pulled out of the surface.
            let hexP = rosensweigLattice(p, kc, shift);
            let neck = smoothstep(0.22, 0.42, hexP) * (1.0 - smoothstep(0.58, 0.8, hexP));
            col += vec3<f32>(0.85, 0.92, 1.0) * neck * supercrit * (0.35 + fre);
            // ── Idea 9: spike meniscus. The fluid climbs the foot of each spike in a concave fillet.
            // The fillet tips the mirror away from the spike, so it catches a crescent of the key
            // light, with a dark contact line on its outer side.
            let wet = play * (1.0 - held) * smoothstep(0.0, 0.25, supercrit);
            if (wet > 0.0) {
                let e = 0.03;
                let slope = vec3<f32>(rosensweigLattice(p + vec3<f32>(e, 0.0, 0.0), kc, shift),
                                      rosensweigLattice(p + vec3<f32>(0.0, e, 0.0), kc, shift),
                                      rosensweigLattice(p + vec3<f32>(0.0, 0.0, e), kc, shift)) - vec3<f32>(hexP);
                let uphill = slope - n * dot(slope, n);
                let nFillet = normalize(n - uphill * (0.75 / max(length(uphill), 0.02)));
                let fillet = smoothstep(0.035, 0.09, hexP) * (1.0 - smoothstep(0.13, 0.24, hexP));
                let contact = smoothstep(0.004, 0.016, hexP) * (1.0 - smoothstep(0.028, 0.05, hexP));
                let glint = pow(clamp(dot(nFillet, hal), 0.0, 1.0), 12.0);
                col *= 1.0 - contact * wet * 0.3;
                col += (vec3<f32>(1.0, 0.95, 0.86) * glint * 1.4 + softboxEnv(reflect(rd, nFillet)) * 0.16)
                      * fillet * wet;
            }
        }

        // Add fake environment reflection (simple gradient mapping)
        let refl = reflect(rd, n);
        let envCol = mix(vec3<f32>(0.1, 0.2, 0.3), vec3<f32>(0.8, 0.9, 1.0), refl.y * 0.5 + 0.5);
        col += envCol * matCol * 0.8;
        // Idea 4: softbox glints on the mirror body, Fresnel-weighted
        col += softboxEnv(refl) * (0.3 + 0.7 * fre) * 0.55 * (1.0 + treble * 0.25);
    }

    let uv01 = (fragCoord + vec2<f32>(0.5)) / dims;
    var magneticPulse = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.7) {
            let delta = (uv01 - genRippleUv(i)) * vec2<f32>(dims.x / dims.y, 1.0);
            let shell = exp(-abs(length(delta) - age * 0.25) * 74.0) * exp(-age * 1.8);
            magneticPulse = max(magneticPulse, shell);
        }
    }
    col += vec3<f32>(0.25, 0.8, 1.25) * magneticPulse * (0.7 + mids * 0.35);

    // Subtle vignette
    col = col * (1.0 - 0.2 * length(uv));
    let coord = vec2<i32>(id.xy);
    let prev = textureLoad(dataTextureC, coord, 0);
    col = mix(max(col, vec3<f32>(0.0)), prev.rgb * 0.9, clamp(0.025 + mids * 0.008, 0.0, 0.05));
    col = acesToneMap(min(col, vec3<f32>(16.0)) * 1.1);
    // Alpha = fluid coverage + field-concentrated peak/wall density + click shell.
    let _alpha = clamp(select(0.08, 0.72, hit) + peakGlow * 0.2 + magneticPulse * 0.18, 0.0, 0.98);
    let outColor = vec4<f32>(col, _alpha);
    let _depth = select(0.0, clamp(1.0 - t / 20.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(_depth, 0.0, 0.0, 0.0));
    var storedA = _alpha;
    if (coord.y == 0 && coord.x < 5) {
        let state = array<f32, 5>(play, lean.x, lean.y, slowBass, hitMark)[coord.x];
        storedA = select(_alpha, -(state + 2.0), state != 0.0);
    }
    textureStore(dataTextureA, coord, vec4<f32>(col, storedA));
}
