// ═══════════════════════════════════════════════════════════════════
//  Vitreous Quantum-Lotus Singularity  (visualist upgrade b31)
//  Category: generative
//  Tags: ["organic", "quantum", "cosmic", "fractal", "flower", "refraction", "audio-reactive", "sdf", "thin-film"]
//  Upgrade: canonical uniforms fix, slider mapping fix, thin-film
//           iridescent glass petals, per-petal cell variation, radial
//           vein inlay, 3-point lighting + Fresnel, ACES, real depth.
//  Upgraded: 2026-11-08, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: petal torsion chirality bands; photon-sphere shear arcs; quantum fluctuation core; pistil stamen filaments; lotus-effect dew beads (refracting bead lenses with key-light caustic); gravitational redshift of petal light near the singularity; lotus receptacle carpel pits on a golden-angle spiral (12.2E Golden-angle layout); singularity light piped through the glass petals by total internal reflection (12.2F Snell); carpel seeds in the pit centres; wine-red anthocyanin on the piping-leak rim; uranium-glass phosphorescence (piped-light packets leave a decaying green afterglow, kept in A); photon-ring reflections in the inner petal faces
//  A packing: raw fields in A: rgb = normal*0.5+0.5, a = 8 + matTag + 0.999*afterglow on hits, 0 in the void
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Petal Complexity, y=Singularity Mass, z=Refraction Index, w=Audio Pulse Glow

const PI: f32 = 3.14159265359;
const MAX_STEPS: i32 = 120;
const MAX_DIST: f32 = 100.0;
const SURF_DIST: f32 = 0.001;
const STAMENS: f32 = 28.0;
const CARPELS: i32 = 21;
const GOLDEN_ANGLE: f32 = 2.39996323;

// Rotations that are constant over a frame, built once per invocation.
var<private> spinZ: mat2x2<f32>;
var<private> spinX: mat2x2<f32>;
var<private> foldTurn: mat2x2<f32>;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Fractal noise / volumetric dust
fn hash31(p: vec3<f32>) -> f32 {
    let q = fract(p * vec3<f32>(17.1, 31.7, 47.9));
    return fract(dot(q, vec3<f32>(137.5, 311.7, 193.3)));
}

// Thin-film interference for the vitreous petal shell
fn thinFilm(dot_nv: f32, film: f32, time: f32) -> vec3<f32> {
    let optical = (1.0 - dot_nv) * 4.0 + film * 3.0 + time * 0.15;
    let r = 0.5 + 0.5 * cos(optical * 1.8 + 0.0);
    let g = 0.5 + 0.5 * cos(optical * 2.1 + 2.094);
    let b = 0.5 + 0.5 * cos(optical * 2.4 + 4.188);
    // Bias toward cool vitreous hues (cyan/violet/rose)
    return mix(vec3<f32>(r, g, b), vec3<f32>(0.6, 0.3, 1.0), 0.25) * vec3<f32>(0.8, 1.05, 1.2);
}

// The flower's two slow spins (applied to directions as well as positions).
fn lotusRotate(v: vec3<f32>) -> vec3<f32> {
    let q = vec3<f32>(spinZ * v.xy, v.z);
    return vec3<f32>(q.x, spinX * q.yz);
}

// World → flower frame. Surface ornament is evaluated here so that it turns and
// travels with the petals instead of staying fixed on screen.
fn lotusLocal(p: vec3<f32>) -> vec3<f32> {
    // Spacetime distortion & mouse interaction
    // Rescue: was p -= mouse*3, which parked the bloom in the bottom-right
    // corner at the idle cursor (0.5,0.5). Centre on the idle cursor instead.
    let mouse = u.zoom_config.yz;
    return lotusRotate(p - vec3<f32>((mouse.x - 0.5) * 1.5, (0.5 - mouse.y) * 1.5, 0.0));
}

// Gravitational stretch of the flower frame around the singularity.
fn lotusWarp(l: f32, mass: f32) -> f32 {
    return mix(1.0, 1.0 + (mass / (l * l + 0.1)), 0.2);
}

// Idea 2: pistil stamen filaments — a crown of filaments with anther beads
// standing off the core on both faces (warped space). Returns
// vec2(distance, 0 at the root .. 1 on the anther).
fn stamenField(p: vec3<f32>, ang: f32, coreR: f32) -> vec2<f32> {
    let sector = PI * 2.0 / STAMENS;
    let idx = floor(ang / sector + 0.5);
    let dA = ang - idx * sector;
    let r = length(p.xy);
    // |dA| <= sector/2 ≈ 0.11, so the small-angle forms save two trig calls per step
    let q = vec3<f32>(r * (1.0 - 0.5 * dA * dA), r * dA, abs(p.z));
    let phase = fract(u.config.x * 0.2 + ((idx + STAMENS) % STAMENS) * 0.381966);
    let sway = (abs(phase * 2.0 - 1.0) - 0.5) * 0.08;
    // Root on the core, a fixed length beyond it (a big core grows no spikes).
    let root = vec3<f32>(coreR * 0.95, 0.0, coreR * 0.45);
    let tip = root + vec3<f32>(0.25, sway * 0.6, 0.22);
    // (stamenBound below must enclose root..tip plus the anther radius)
    let pa = q - root;
    let ba = tip - root;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
    let filament = length(pa - ba * h) - 0.018;
    let anther = length(q - tip) - 0.036;
    return vec2<f32>(min(filament, anther), select(h * 0.8, 1.0, anther < filament));
}

// Lower bound on the distance to the whole crown: a ring-shaped box in (r, |z|).
fn stamenBound(p: vec3<f32>, coreR: f32) -> f32 {
    let rz = vec2<f32>(length(p.xy), abs(p.z));
    let lo = vec2<f32>(coreR * 0.95, coreR * 0.45) - 0.04;
    let hi = vec2<f32>(coreR * 0.95 + 0.29, coreR * 0.45 + 0.26);
    let d = max(lo - rz, rz - hi);
    return max(d.x, d.y);
}

// Distance map: returns vec2(distance, materialId) — 1=petals, 2=singularity, 3=stamens
fn map(p_in: vec3<f32>) -> vec2<f32> {
    var p = lotusLocal(p_in);
    let time = u.config.x;

    // Sliders are RAW values (see JSON defaults)
    let petalComplexity = clamp(u.zoom_params.x, 1.0, 10.0);
    let singularityMass = clamp(u.zoom_params.y, 0.1, 5.0);

    // Gravitational singularity warping
    let warpScale = lotusWarp(length(p), singularityMass);
    p = p * warpScale;

    // Central Singularity Sphere
    // Idea 1: quantum fluctuation core
    // Rescue: a per-point hash made the core SDF discontinuous (static speckle);
    // use a smooth interfering-wave field so the fluctuation actually boils.
    let qf = sin(p.x * 9.0 + time * 2.1) * sin(p.y * 10.0 - time * 1.7) * sin(p.z * 11.0 + time * 2.6);
    let quantumFluct = qf * 0.05 * (u.zoom_params.w + 0.1);
    let singularity = length(p) - (singularityMass * 0.5) + quantumFluct;

    // Polar folding for lotus petals
    let polar = atan2(p.y, p.x);
    var a = polar;
    let r = length(p.xy);

    let petals = petalComplexity * 2.0;
    a = (a * petals / (PI * 2.0)) % 1.0;
    if (a < 0.0) { a += 1.0; }
    a = a * PI * 2.0 / petals;

    var folded = vec3<f32>(cos(a) * r, sin(a) * r, p.z);

    // Petal shaping using smooth-min iterated folds
    var d = 100.0;
    let iterations = i32(petalComplexity);

    var scale = 1.0;
    var fp = folded;
    for (var i = 0; i < iterations; i++) {
        fp.x = abs(fp.x) - 0.5 * scale;
        fp.y = fp.y - 0.2 * scale;
        fp = vec3<f32>(foldTurn * fp.xy, fp.z);
        // Idea 1: alternating chirality torsion along petal depth.
        let chir = select(-1.0, 1.0, (i & 1) == 0);
        let twist = chir * fp.z * (0.22 + singularityMass * 0.05);
        fp = vec3<f32>(rot(twist) * fp.xy, fp.z);

        let hw = 0.2 * scale;
        let hl = 0.8 * scale;
        let ht = 0.05 * scale;
        let px = clamp(fp.x, -hw, hw);
        let py = clamp(fp.y, -hl, hl);
        let pz = clamp(fp.z, -ht, ht);

        let petalBox = length(fp - vec3<f32>(px, py, pz)) - 0.01;

        d = smin(d, petalBox, 0.2 * scale);
        scale *= 0.8;
    }

    let combined = smin(d, singularity, 0.5);
    
    // HEAD's stamen SDF was a non-negative field zero only on lines inside the
    // core, so no ray ever hit it. Bounding sphere first, real geometry near it.
    let coreR = singularityMass * 0.5;
    // The warp stretches distances; undo it so rays do not step over the
    // thin filaments. Skip the crown when its bound is behind the flower.
    var stamen = stamenBound(p, coreR) / warpScale;
    if (stamen < min(combined, 0.03 / warpScale)) {
        stamen = stamenField(p, polar, coreR).x / warpScale;
    }
    
    let finalDist = min(combined, stamen);
    var matId = 1.0;
    if (singularity < d) { matId = 2.0; }
    if (stamen < combined) { matId = 3.0; }
    
    return vec2<f32>(finalDist, matId);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let g = vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    );
    // Inside a petal box the distance is flat: normalize(0) put NaN into A.
    return g / max(length(g), 1e-6);
}

// Radial vein inlay: symmetry-folded spokes + concentric arcs that trace
// the lotus vasculature across the glass petals (2D polar ornament).
fn veinInlay(p: vec3<f32>, petals: f32, time: f32) -> f32 {
    let r = length(p.xy);
    let ang = atan2(p.y, p.x);
    // Fold angle into the petal symmetry; veins sit on the fold boundaries
    let spokes = abs(sin(ang * petals)) * r;
    let arcs = abs(fract(r * 2.5 - time * 0.3) - 0.5) * 0.4;
    let vein = min(spokes * 0.6, arcs);
    let fade = 1.0 - smoothstep(0.5, 3.5, r); // veins live on the bloom, not the void
    return (1.0 - smoothstep(0.0, 0.05, vein)) * fade;
}

// Cheap 3-tap ambient occlusion along the normal (petal crevice shading)
fn calcAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sc = 1.0;
    for (var i = 1; i < 4; i++) {
        let h = 0.1 * f32(i);
        occ += (h - map(p + n * h).x) * sc;
        sc *= 0.7;
    }
    return clamp(1.0 - 1.5 * occ, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let pixel = vec2<i32>(id.xy);
    let res = u.config.zw;
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

    let time = u.config.x;
    spinZ = rot(time * 0.1);
    spinX = rot(time * 0.05);
    foldTurn = rot(0.2);
    // Rescue: flip y so +y is up in the world (screen rows grow downward).
    let uvRaw = (vec2<f32>(id.xy) - res * 0.5) / res.y;
    let uv = vec2<f32>(uvRaw.x, -uvRaw.y);

    // Camera setup
    var ro = vec3<f32>(0.0, 0.0, -5.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    let mouse = u.zoom_config.yz;
    ro.x += (mouse.x - 0.5) * 2.0;
    ro.y += (0.5 - mouse.y) * 2.0;

    // Raymarching
    var dO = 0.0;
    var dS = 0.0;
    var matId = 0.0;
    var p = ro;
    for (var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * dO;
        let dm = map(p);
        dS = dm.x;
        matId = dm.y;
        dO += dS;
        if (dO > MAX_DIST || abs(dS) < SURF_DIST) { break; }
    }

    var col = vec3<f32>(0.0);
    var depth = 0.0;
    var nrm = vec3<f32>(0.0);
    var matTag = 0.0;
    var glowE = 0.0;

    // Parameters (raw slider values)
    let audioPulseGlow = clamp(u.zoom_params.w, 0.0, 3.0);
    let audioReactiveLuminescence = plasmaBuffer[0].x * audioPulseGlow;
    let mids = plasmaBuffer[0].y;
    let refractionIndex = clamp(u.zoom_params.z, 1.0, 2.5);
    let petalComplexity = clamp(u.zoom_params.x, 1.0, 10.0);
    let singularityMass = clamp(u.zoom_params.y, 0.1, 5.0);

    if (dO < MAX_DIST) {
        let n = calcNormal(p);
        nrm = n;
        matTag = matId;
        let v = -rd;
        let dot_nv = clamp(dot(n, v), 0.0, 1.0);

        // Hit point in the flower frame (pl) and in the warped space the core
        // and stamens are defined in (pw).
        let pl = lotusLocal(p);
        let pw = pl * lotusWarp(length(pl), singularityMass);
        let coreR = singularityMass * 0.5;

        // Per-petal cell variation: quantize polar cell of the hit point
        let cellSeed = hash31(floor(vec3<f32>(atan2(pl.y, pl.x) * petalComplexity, length(pl.xy) * 3.0, pl.z * 3.0)));

        // Chromatic Refraction / Dispersion (signature look, kept)
        let refDirR = refract(rd, n, 1.0 / refractionIndex);
        let refDirG = refract(rd, n, 1.0 / (refractionIndex * 1.02));
        let refDirB = refract(rd, n, 1.0 / (refractionIndex * 1.04));
        let envR = dot(refDirR, vec3<f32>(0.0, 1.0, 0.0)) * 0.5 + 0.5;
        let envG = dot(refDirG, vec3<f32>(1.0, 0.5, 0.0)) * 0.5 + 0.5;
        let envB = dot(refDirB, vec3<f32>(0.0, 0.5, 1.0)) * 0.5 + 0.5;

        // 3-point lighting rig
        let keyL = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let fillL = normalize(vec3<f32>(-0.7, 0.3, 0.6));
        let backL = normalize(vec3<f32>(0.2, -0.8, 0.8));
        let diffKey = clamp(dot(n, keyL), 0.0, 1.0);
        let diffFill = clamp(dot(n, fillL), 0.0, 1.0);
        let diffBack = clamp(dot(n, backL), 0.0, 1.0);

        if (matId < 1.5) {
            // Vitreous petal: dispersion base + thin-film skin
            var baseColor = vec3<f32>(envR, envG, envB) * 0.5;
            let film = thinFilm(dot_nv, cellSeed * 2.0, time);
            baseColor = mix(baseColor, film, 0.45);
            baseColor *= 0.85 + cellSeed * 0.3;

            col += baseColor * (0.25 + diffKey * 0.75);
            col += baseColor.bgr * diffFill * 0.25;
            col += film * diffBack * 0.3; // translucent back-light through glass

            // Blinn-Phong specular
            let halfDir = normalize(keyL + v);
            let spec = pow(clamp(dot(n, halfDir), 0.0, 1.0), 48.0);
            col += vec3<f32>(1.0) * spec * 0.8;

            // Fresnel rim: glass edge lights up
            col += film * pow(1.0 - dot_nv, 3.0) * (0.8 + mids * 0.4);

            // Radial vein inlay glowing with the audio pulse
            let veins = veinInlay(pl, petalComplexity, time);
            let pulse = sin(length(pl.xy) * 10.0 - time * 5.0) * 0.5 + 0.5;
            let glowCol = mix(vec3<f32>(1.0, 0.0, 0.5), vec3<f32>(1.0, 0.8, 0.0), pulse);
            col += glowCol * (veins * 0.8 + pow(pulse, 4.0) * 0.3) * audioReactiveLuminescence;

            // Idea 5 — lotus-effect dew beads: the superhydrophobic petal skin
            // beads water into spheres; each bead is a tiny lens with a dark
            // refracted rim and a hot key-light caustic dot.
            let bq = pl * 7.0;
            let keyLocal = lotusRotate(keyL);
            let bc = floor(bq);
            let bh = hash31(bc + 3.1);
            let bf = fract(bq) - 0.5 - (vec3<f32>(hash31(bc + 7.7), hash31(bc + 1.9), bh) - 0.5) * 0.4;
            let bR = 0.12 + bh * 0.1;
            let bd = length(bf);
            let bead = step(0.72, bh) * smoothstep(bR, bR * 0.6, bd);
            let beadRim = step(0.72, bh) * smoothstep(bR * 0.55, bR * 0.85, bd) * smoothstep(bR, bR * 0.85, bd);
            col *= 1.0 - beadRim * 0.55;
            let glint = pow(clamp(1.0 - length(bf.xy - keyLocal.xy * bR * 0.45) / (bR * 0.35), 0.0, 1.0), 3.0);
            col += vec3<f32>(1.0, 0.98, 0.92) * bead * glint * (1.2 + plasmaBuffer[0].z * 0.8);

            // ── Idea 8: light piping (Snell). Core light that meets the glass
            // beyond the critical angle stays trapped in the petal (fraction
            // cos θc = sqrt(1 - 1/n²), squared here so Refraction Index reads
            // strongly; almost none at index 1). It escapes where the glass
            // bends away from the flat face — rims, seams and side walls — and
            // where a dew bead touches the surface and frustrates the
            // reflection, in pulses running out from the core.
            let leak = smoothstep(0.995, 0.75, abs(lotusRotate(n).z));
            let nRGB = refractionIndex * vec3<f32>(1.0, 1.02, 1.04);
            let trapped = sqrt(max(vec3<f32>(1.0) - 1.0 / (nRGB * nRGB), vec3<f32>(0.0)));
            let reach = length(pl);
            let wave = 0.5 + 0.5 * sin(reach * 9.0 - time * 3.5);
            let packet = wave * wave * wave;
            let guided = exp(-max(reach - 0.4, 0.0) * 0.45);
            // A little also scatters out of the faces as each packet passes.
            let escape = leak * (0.45 + packet * (1.4 + mids)) + packet * packet * 0.16;
            let wet = bead * (0.35 + packet * (3.2 + mids * 2.0));
            let piped = trapped * trapped * guided * (escape + wet);
            col += vec3<f32>(0.35, 0.55, 1.5) * piped;

            // ── Idea 11 (2026-12-06): uranium-glass phosphorescence. The glass
            // absorbs the piped packets and re-emits green for a moment after
            // each one passes, so every outgoing packet drags a fading wake.
            // Last frame's afterglow comes from C.a (8 + matTag + 0.999*E);
            // anything below 8 (first frame, another effect's picture) is no
            // history. Decay 0.9/frame, bounded below 1: it cannot run away.
            let prevA = textureLoad(dataTextureC, pixel, 0).a;
            let prevE = select(0.0, fract(prevA), prevA >= 8.0 && prevA < 12.0);
            let srcE = clamp(dot(piped, vec3<f32>(0.25, 0.35, 0.4)) * 2.5, 0.0, 1.0);
            glowE = clamp(max(srcE, prevE * 0.9), 0.0, 0.999);
            let afterglow = max(glowE - srcE * 0.6, 0.0);
            col += vec3<f32>(0.42, 1.0, 0.22) * afterglow * (1.1 + mids * 0.5);

            // ── Idea 12 (2026-12-06): photon-ring reflections. The petal is a
            // mirror as well as a lens: the reflected ray's closest approach to
            // the core (impact parameter b) lights a thin violet arc where it
            // grazes the photon sphere (b ≈ 1.3·rs), on faces turned to the core.
            let rRef = reflect(rd, n);
            let toCore = vec3<f32>((mouse.x - 0.5) * 1.5, (0.5 - mouse.y) * 1.5, 0.0) - p;
            let along = dot(rRef, toCore);
            let bImp = length(toCore - rRef * along);
            let rsR = singularityMass * 0.5;
            let bOff = (bImp - rsR * 1.3) / max(rsR * 0.3, 0.05);
            let ringRefl = exp(-bOff * bOff) * smoothstep(-0.6, 0.3, along / max(length(toCore), 1e-3)) * (0.4 + 0.6 * (1.0 - dot_nv));
            col += vec3<f32>(0.6, 0.3, 1.0) * ringRefl * 3.0 * (0.7 + plasmaBuffer[0].x * 0.5);

            // ── Idea (2026-11-30): margin anthocyanin. Pigment concentrates
            // where the glass bends — the same rim that leaks the piped light.
            // Flat faces stay clear.
            let margin = smoothstep(0.55, 0.95, leak);
            col = mix(col, col * vec3<f32>(0.42, 0.1, 0.24) + vec3<f32>(0.16, 0.02, 0.07), margin * 0.72);

            // Idea 6 — gravitational redshift: light leaving the petals deep in
            // the singularity's well shifts toward red (z = 1/sqrt(1 - rs/r) - 1).
            let rs = singularityMass * 0.5;
            let rr = max(reach, rs * 1.05);
            let zShift = clamp(1.0 / sqrt(max(1.0 - rs / rr, 0.05)) - 1.0, 0.0, 2.0);
            let lumP = dot(col, vec3<f32>(0.3, 0.5, 0.2));
            col = mix(col, vec3<f32>(1.3, 0.35, 0.1) * lumP, clamp(zShift * 0.6, 0.0, 0.75));
        } else if (matId > 2.5) {
            // Idea 2 (stamens): pollen-gold filaments with lit anthers
            let sf = stamenField(pw, atan2(pw.y, pw.x), coreR);
            col += vec3<f32>(1.0, 0.66, 0.14) * (0.16 + diffKey * 0.6 + diffFill * 0.2);
            col += vec3<f32>(1.0, 0.9, 0.5) * smoothstep(0.8, 1.0, sf.y) * (0.35 + audioReactiveLuminescence * 0.8);
            col += vec3<f32>(0.6, 0.3, 1.0) * (1.0 - dot_nv) * (1.0 - dot_nv) * 0.5;
        } else {
            // Singularity core: event-horizon disc + photon ring
            let ring = pow(1.0 - dot_nv, 2.0);
            col += vec3<f32>(0.05, 0.0, 0.1) * diffKey; // near-black horizon
            col += vec3<f32>(0.6, 0.3, 1.0) * ring * 2.0 * (0.6 + plasmaBuffer[0].x * 0.6);
            col += vec3<f32>(1.0, 0.9, 0.6) * pow(ring, 6.0) * audioPulseGlow;
            // ── Idea 7: lotus receptacle. Carpel pits set into the core on a
            // golden-angle spiral, each a small horizon with a lit lip that
            // fires outward in turn.
            let disc = pw.xy / max(coreR, 0.05);
            var pitD = 10.0;
            var pitK = 0.0;
            let turn = rot(GOLDEN_ANGLE);
            var spoke = vec2<f32>(1.0, 0.0);
            for (var k = 0; k < CARPELS; k++) {
                let fk = f32(k);
                let rk = 0.7 * sqrt((fk + 0.5) / f32(CARPELS));
                let dk = length(disc - rk * spoke);
                if (dk < pitD) { pitD = dk; pitK = fk; }
                spoke = turn * spoke;
            }
            let pit = smoothstep(0.085, 0.055, pitD);
            let lip = smoothstep(0.045, 0.0, abs(pitD - 0.098));
            let fire = pow(0.5 + 0.5 * sin(time * 2.4 - pitK * 0.6), 6.0) * (0.5 + plasmaBuffer[0].x);
            col *= 1.0 - pit * 0.92;
            // A swollen core spreads the lips over its bumps: dim them with size.
            col += vec3<f32>(1.0, 0.72, 0.3) * lip * (0.22 + fire * 1.2) * min(1.0, 0.8 / coreR);
            // ── Idea (2026-11-30): carpel seeds. A pale kernel sits in the
            // centre of each pit the receptacle already cuts.
            let seed = smoothstep(0.032, 0.01, pitD);
            col += vec3<f32>(0.96, 0.9, 0.7) * seed * (0.4 + fire * 0.25) * min(1.0, 0.8 / coreR);
            // Idea 2: photon-sphere shear arcs around the core. (Evaluated in
            // the core's warped space: HEAD's world-space band lay wholly
            // outside the core, so the arcs never appeared.)
            let pr = length(pw.xy);
            let phi = atan2(pw.y, pw.x);
            let arcOff = (pr - coreR * 0.8) * 8.0;
            let arcBand = exp(-arcOff * arcOff);
            let shear = pow(0.5 + 0.5 * sin(phi * 12.0 - time * (3.0 + mids * 2.8) + pr * 16.0), 6.0);
            col += vec3<f32>(0.7, 0.9, 1.0) * arcBand * shear * (0.6 + plasmaBuffer[0].x * 0.5);
        }

        depth = clamp(1.0 - dO / MAX_DIST, 0.0, 1.0);
    }

    // Quantum Dust / Volumetric glow
    var dustCol = vec3<f32>(0.0);
    for (var i = 1; i < 20; i++) {
        let tp = ro + rd * (f32(i) * MAX_DIST / 20.0);
        let dens = hash31(tp + time * 0.1);
        if (dens > 0.95) {
            dustCol += vec3<f32>(0.2, 0.5, 1.0) * (dens - 0.95) * 20.0 * audioReactiveLuminescence;
        }
    }
    col += dustCol * 0.1;

    // Fog
    col = mix(col, vec3<f32>(0.01, 0.01, 0.03), 1.0 - exp(-0.02 * dO));

    // ACES filmic tonemap + gamma
    col = acesToneMap(col * 1.15);
    col = pow(col, vec3<f32>(1.0 / 2.2));

    // Semantic alpha: void stays faint, glass bloom is near-solid
    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(luma * 0.7 + select(0.05, 0.45, dO < MAX_DIST), 0.0, 1.0);

    textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
    // Raw fields: normal + (8 + matTag + afterglow); void texels stay 0.
    let aField = select(0.0, 8.0 + matTag + glowE, dO < MAX_DIST);
    textureStore(dataTextureA, pixel, vec4<f32>(nrm * 0.5 + 0.5, aField));
}
