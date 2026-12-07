// ═══════════════════════════════════════════════════════════════════
//  Crystalline Nebula-Weaver Forge
//  Category: generative
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-01, 2026-11-28, 2026-12-07
//  Ideas: real crystal refraction (refract() + short interior march tinted by absorption, driven by Crystal Refraction); pulsing forge core (emissive core in the 1.5 hollow lighting the facets with 1/d² falloff, paced by Core Pulse Speed + bass); woven light threads (filaments along the fold axes, accumulated as a trap in the fold loop); Cauchy dispersion on the exit refraction (§12.2F, per-channel ior, fringes scale with Crystal Refraction); fold-count growth-sector tint (§12.2E, mirror reflections counted in the KIFS loop); step-count ambient occlusion in contact crevices (§12.2E, 5 taps); Strömgren ionisation zoning (forge core ionises an [O III] teal bubble with an H-alpha rose front inside the blue nebula, radius ∝ cbrt(core output) / density^(2/3)); piezoluminescent pressure front (one spherical front per core beat flashes the crystals it strains and compresses the gas); thermoluminescent afterglow (C read: light that leaves a crystal facet is re-emitted as a cooling violet glow after each front and beat); Bok-globule dust silhouettes (cold dark globules and lanes absorb the nebula's glow)
//  A packing: ACES display RGBA, a = coverage minus transmission (hit) / glow (background); C read back as display colour on crystal hits (Idea 9)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Folding Complexity, .y = Nebula Density, .z = Crystal Refraction, .w = Core Pulse Speed

const PI: f32 = 3.14159265359;
const MAX_STEPS: i32 = 120;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 20.0;
const BOUND_R: f32 = 3.0;   // the folded crystal lives inside this radius
const VOID_R: f32 = 1.5;

fn rot2D(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 2: forge core radius and brightness (Core Pulse Speed paces, bass kicks)
fn coreState() -> vec2<f32> {
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let rate = 0.8 + u.zoom_params.w * 4.0;
    let beat = 0.5 + 0.5 * sin(u.config.x * rate);
    let pulse = beat * beat * (3.0 - 2.0 * beat) + bass * 0.8;
    return vec2<f32>(0.28 + pulse * 0.08, 0.6 + pulse * 1.4);
}

struct Scene {
    d: f32,       // crystal ∪ core
    crystal: f32, // crystal only
    core: f32,    // core only
    thread: f32,  // Idea 3: distance to the nearest woven thread
    along: f32,   // coordinate along that thread
    folds: f32,   // Idea 5: mirror reflections the point went through in the KIFS loop
};

// Kaleidoscopic Iterated Function System (KIFS) fractal
fn mapScene(p_in: vec3<f32>) -> Scene {
    var p = p_in;

    // Apply mouse interaction if held
    if (u.zoom_config.w > 0.5) {
        let mouse_uv = u.zoom_config.yz * 2.0 - 1.0;
        let rot_mouse = rot2D(mouse_uv.x * PI);
        let pxz = p.xz * rot_mouse;
        p = vec3<f32>(pxz.x, p.y, pxz.y);

        let rot_mouse_y = rot2D(mouse_uv.y * PI);
        let pyz = p.yz * rot_mouse_y;
        p = vec3<f32>(p.x, pyz.x, pyz.y);
    }

    // Rotate entire structure slowly
    let t = u.config.x * u.zoom_params.w * 0.2;
    let r_base = rot2D(t);
    let pxz = p.xz * r_base;
    p = vec3<f32>(pxz.x, p.y, pxz.y);

    var scale = 1.0;
    var thread = 1e3;
    var along = 0.0;
    var folds = 0.0;

    // Complexity mapped to zoom_params.x
    let iters = i32(floor(mix(3.0, 7.0, u.zoom_params.x)));
    // fold rotations are the same for every iteration
    let rFold = rot2D(PI / 4.0 + t * 0.1);
    let rTilt = rot2D(-PI / 6.0);

    for(var i = 0; i < iters; i++) {
        // Idea 5: each negative coordinate is one mirror reflection (growth-sector count)
        folds += f32(p.x < 0.0) + f32(p.y < 0.0) + f32(p.z < 0.0);
        p = abs(p) - vec3<f32>(0.5, 0.4, 0.5) * scale;
        let pxy = p.xy * rFold;
        p = vec3<f32>(pxy.x, pxy.y, p.z);
        let pxz2 = p.xz * rTilt;
        p = vec3<f32>(pxz2.x, p.y, pxz2.y);

        // Idea 3: woven light threads — warp (z-running) on even folds, weft
        // (x-running) on odd folds; the trap keeps the nearest one.
        let even = (i & 1) == 0;
        let dl = select(length(p.yz), length(p.xy), even);
        if (dl < thread) {
            thread = dl;
            along = select(p.x, p.z, even) + f32(i) * 1.7;
        }

        scale *= 0.75;
    }

    // Folds and rotations are isometries and p is never scaled, so this is
    // already a true distance (HEAD divided by scale → up to ~4× overestimate).
    let d1 = length(p) - 0.2 * scale;

    // Subtractive central void
    let d2 = length(p_in) - VOID_R;
    let crystal = max(d1, -d2);

    // Idea 2: forge core floating in the hollow
    let core = length(p_in) - coreState().x;

    var s: Scene;
    s.crystal = crystal;
    s.core = core;
    s.d = min(crystal, core);
    s.thread = thread;
    s.along = along;
    s.folds = folds;
    return s;
}

fn crystalNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let n = vec3<f32>(
        mapScene(p + e.xyy).crystal - mapScene(p - e.xyy).crystal,
        mapScene(p + e.yxy).crystal - mapScene(p - e.yxy).crystal,
        mapScene(p + e.yyx).crystal - mapScene(p - e.yyx).crystal
    );
    return normalize(n + vec3<f32>(1e-6));
}

// Idea 6: step-count ambient occlusion (§12.2E) on the surface already marched: 5 taps
// along the normal compare the distance walked with the distance the SDF reports, so
// crystals that crowd each other (contact crevices, the hollow's rim) sit darker.
fn crystalAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 5; i = i + 1) {
        let h = 0.01 + 0.12 * f32(i) / 5.0;
        occ += max(h - mapScene(p + n * h).crystal, 0.0) * sca;
        sca *= 0.5;
    }
    return clamp(1.0 - 3.0 * occ, 0.0, 1.0);
}

// Light the core casts on a point: 1/d² falloff, facing term.
fn coreLight(p: vec3<f32>, n: vec3<f32>, coreI: f32) -> vec3<f32> {
    let toCore = -p;
    let d2 = dot(toCore, toCore);
    let facing = max(dot(n, toCore * inverseSqrt(max(d2, 1e-4))), 0.0);
    return vec3<f32>(1.0, 0.55, 0.2) * coreI * facing / (d2 + 0.35);
}

// Glow seen along a ray from the core (closest-approach falloff).
fn coreGlowAlong(ro: vec3<f32>, rd: vec3<f32>, coreR: f32, coreI: f32) -> vec3<f32> {
    let tc = max(-dot(ro, rd), 0.0);
    let dist = length(ro + rd * tc);
    let g = exp(-max(dist - coreR, 0.0) * 3.0);
    return vec3<f32>(1.0, 0.5, 0.18) * coreI * g;
}

// ── Idea 7: Strömgren sphere. The forge core ionises the gas around it out to
// R ∝ Q^(1/3) / n^(2/3): a brighter beat inflates the bubble, denser nebula squeezes it.
fn stromgrenR(coreI: f32, density: f32) -> f32 {
    return clamp(1.9 * pow(coreI, 0.3333) / pow(0.5 + density, 0.6667), 1.5, 2.9);
}

// Zone weights at radius r: x = ionised interior ([O III]), y = ionisation front (H-alpha).
fn ionZones(r: f32, rs: f32) -> vec2<f32> {
    let front = 1.0 - smoothstep(0.0, 0.28, abs(r - rs));
    let inner = 1.0 - smoothstep(rs - 0.35, rs, r);
    return vec2<f32>(inner, front);
}

// Gas colour for those weights; `base` is the neutral blue nebula outside the bubble.
fn zoneColor(base: vec3<f32>, z: vec2<f32>, gain: f32) -> vec3<f32> {
    let oiii = vec3<f32>(0.08, 0.82, 0.66) * gain;
    let halpha = vec3<f32>(1.05, 0.14, 0.34) * gain;
    return mix(mix(base, oiii, clamp(z.x, 0.0, 1.0)), halpha, clamp(z.y, 0.0, 1.0));
}

// ── Idea 8: one pressure front per core beat (same rate as coreState, launched at the
// beat peak). x = radius, y = strength.
fn pressureFront(coreR: f32) -> vec2<f32> {
    let rate = 0.8 + u.zoom_params.w * 4.0;
    let phase = fract((u.config.x * rate - 0.5 * PI) / (2.0 * PI));
    let radius = coreR + phase * (BOUND_R + 0.2 - coreR);
    let envelope = smoothstep(0.0, 0.1, phase) * (1.0 - smoothstep(0.75, 1.0, phase));
    return vec2<f32>(radius, envelope * (0.7 + 0.8 * clamp(plasmaBuffer[0].x, 0.0, 1.0)));
}

fn frontBand(r: f32, radius: f32) -> f32 {
    let x = max(1.0 - abs(r - radius) / 0.16, 0.0);
    return x * x;
}

// ── Idea 10: Bok globules. Value-noise fBm (3 octaves) for the cold dust clumps and
// elephant-trunk lanes silhouetted against the emission nebula; drifts very slowly.
fn dustHash(p: vec2<f32>) -> f32 {
    let q = fract(p * vec2<f32>(123.34, 456.21));
    return fract(q.x * q.y * 95.43 + dot(q, q + 45.32));
}
fn dustNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let a = dustHash(i);
    let b = dustHash(i + vec2<f32>(1.0, 0.0));
    let c = dustHash(i + vec2<f32>(0.0, 1.0));
    let d = dustHash(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}
fn bokGlobules(uv: vec2<f32>, time: f32) -> f32 {
    var p = uv * 2.6 + vec2<f32>(time * 0.012, -time * 0.007);
    var f = 0.0;
    var amp = 0.55;
    for (var o = 0; o < 3; o++) {
        f += amp * dustNoise(p);
        p = p * 2.03 + vec2<f32>(17.1, 9.3);
        amp *= 0.5;
    }
    // opaque cores with soft rims; ~20 % of the frame carries dust
    return smoothstep(0.48, 0.66, f);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) {
        return;
    }

    let uv = (vec2<f32>(global_id.xy) + 0.5 - 0.5 * res) / res.y;
    let time = u.config.x;
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
    let refrAmt = clamp(u.zoom_params.z, 0.0, 1.0);
    let cs = coreState();

    // Camera setup
    let ro = vec3<f32>(0.0, 0.0, -5.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    // Raymarching. Inside the crystal's bound the step is capped so the
    // volume terms (nebula, threads, core haze) are sampled evenly.
    var t = 0.0;
    var i = 0;
    var nebulaAcc = 0.0;
    var threadAcc = 0.0;
    var coreHaze = 0.0;
    var hitCore = false;
    var hit = false;
    var hitFolds = 0.0;
    var zoneAcc = vec2<f32>(0.0);
    var shockAcc = 0.0;
    let threadRate = 1.0 + u.zoom_params.w * 3.0;
    let strom = stromgrenR(cs.y, clamp(u.zoom_params.y, 0.0, 1.0));
    let front = pressureFront(cs.x);
    for(i = 0; i < MAX_STEPS; i++) {
        let p = ro + rd * t;
        let s = mapScene(p);
        let d = s.d;
        let radius = length(p);
        let inside = radius < BOUND_R;
        let stepLen = select(d * 0.8, min(d * 0.8, 0.2), inside);

        let gas = exp(-max(s.crystal, 0.0) * 4.0);
        nebulaAcc += gas;
        // Idea 7: remember which ionisation zone the glowing gas sits in
        zoneAcc += gas * ionZones(radius, strom);
        if (inside) {
            // Idea 8: gas compressed inside the travelling front brightens
            shockAcc += frontBand(radius, front.x) * (0.25 + gas) * max(stepLen, 0.0);
            // Idea 3: threads shimmer with light running along them
            let weave = 0.55 + 0.45 * sin(s.along * 6.0 - time * threadRate);
            threadAcc += 0.0008 / (s.thread * s.thread + 0.0008) * weave * stepLen;
            coreHaze += exp(-max(s.core, 0.0) * 2.5) * stepLen;
        }

        if(abs(d) < SURF_DIST) {
            hit = true;
            hitCore = s.core <= s.crystal;
            hitFolds = s.folds;
            break;
        }
        if (t > MAX_DIST) { break; }
        t += stepLen;
    }

    var color = vec3<f32>(0.0);
    var alpha = 0.0;

    // Nebula accumulation (volumetric approximation)
    let nebula_density = u.zoom_params.y;
    let nebula_glow = nebulaAcc / f32(MAX_STEPS) * nebula_density * 2.0;
    let glow_color = vec3<f32>(0.2, 0.5, 1.0) * mix(0.1, 1.0, u.zoom_params.w);
    let background = vec3<f32>(0.02, 0.01, 0.05) + length(uv) * vec3<f32>(0.05, 0.02, 0.1);

    let p = ro + rd * t;
    if (hit && hitCore) {
        // Idea 2: the forge core itself — white-hot centre, orange limb
        let n = normalize(p);
        let limb = max(dot(n, -rd), 0.0);
        color = mix(vec3<f32>(1.0, 0.35, 0.08), vec3<f32>(1.0, 0.9, 0.7), limb) * cs.y * 2.0;
        alpha = 1.0 - 0.2 * (1.0 - limb);
    } else if (hit) {
        let n = crystalNormal(p);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let viewDir = normalize(ro - p);

        // Refraction/Iridescence (zoom_params.z)
        let fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);
        let iridescence = 0.5 + 0.5 * cos(3.0 * p.x + vec3<f32>(0.0, 2.0, 4.0) + t * u.zoom_params.z);

        let spec = pow(max(dot(reflect(-lightDir, n), viewDir), 0.0), 32.0) * (1.0 + treble);

        color = diff * vec3<f32>(0.8, 0.9, 1.0) * 0.1 + spec * vec3<f32>(1.0) + fresnel * iridescence;
        // Mix with internal glow — Idea 7: the glow is that of the gas the facet sits in
        let facetR = length(p);
        let glowGain = mix(0.1, 1.0, u.zoom_params.w);
        let zoneTint = zoneColor(glow_color, ionZones(facetR, strom), glowGain);
        color = mix(color, mix(glow_color, zoneTint, 0.7), 0.3);

        // ── Idea 5: fold-count growth sectors (§12.2E). Facets that were mirrored a different
        // number of times take a different hue, like sector zoning in a real crystal.
        let sector = 0.5 + 0.5 * cos(hitFolds * 0.85 + vec3<f32>(0.0, 2.1, 4.2));
        color = color * mix(vec3<f32>(1.0), 0.55 + 0.9 * sector, 0.7) + sector * diff * 0.06;

        // Idea 2: facets lit by the core (1/d² falloff)
        color += coreLight(p, n, cs.y) * 0.35;

        // ── Idea 6: crevice occlusion on the lit surface (not on the transmitted light below).
        color *= mix(0.4, 1.0, crystalAO(p, n));

        // ── Idea 8: piezoluminescence — a crystal strained by the passing front emits cold
        // violet-white light, strongest on its grazing facets.
        color += vec3<f32>(0.72, 0.62, 1.0) * frontBand(facetR, front.x) * front.y * (0.22 + 0.9 * fresnel);

        // Idea 1: real crystal refraction — bend into the crystal, march to the
        // far face, absorb by thickness, bend out and see what lies behind.
        let ior = 1.0 + refrAmt * 0.7;
        var rdIn = refract(rd, n, 1.0 / ior);
        if (dot(rdIn, rdIn) < 1e-4) { rdIn = rd; }
        var ti = 0.004;
        for (var k = 0; k < 16; k++) {
            let di = -mapScene(p + rdIn * ti).crystal;
            if (di < SURF_DIST) { break; }
            ti += max(di, 0.002);
            if (ti > 1.2) { break; }
        }
        let pOut = p + rdIn * ti;
        let nOut = -crystalNormal(pOut); // inward-facing at the exit face, opposes rdIn
        var rdOut = refract(rdIn, nOut, ior);
        if (dot(rdOut, rdOut) < 1e-4) { rdOut = reflect(rdIn, nOut); } // total internal reflection
        let absorb = exp(-ti * vec3<f32>(3.0, 1.3, 0.5) * (1.0 + refrAmt * 3.0));
        // ── Idea 4: Cauchy dispersion (§12.2F). n(λ) = A + B/λ² at 650/550/450 nm; green keeps
        // the original exit ray, red and blue leave it at their own ior, so fringes grow with
        // Crystal Refraction and with the exit face's tilt.
        let cauchyB = 0.08 * refrAmt;
        var rdR = refract(rdIn, nOut, ior - 0.94 * cauchyB);
        if (dot(rdR, rdR) < 1e-4) { rdR = rdOut; }
        var rdB = refract(rdIn, nOut, ior + 1.63 * cauchyB);
        if (dot(rdB, rdB) < 1e-4) { rdB = rdOut; }
        let glowG = coreGlowAlong(pOut, rdOut, cs.x, cs.y).y;
        let glowR = coreGlowAlong(pOut, rdR, cs.x, cs.y).x;
        let glowB = coreGlowAlong(pOut, rdB, cs.x, cs.y).z;
        let behind = background + glow_color * 0.15 + vec3<f32>(glowR, glowG, glowB);
        let transmit = behind * absorb * (1.0 - fresnel);
        color += transmit * refrAmt * 1.5;

        alpha = clamp(1.0 - refrAmt * 0.35 * (1.0 - fresnel), 0.3, 1.0);
    } else {
        // Deep space background with slight gradient
        color = background;
    }

    // Add volumetric nebula glow, coloured by the Strömgren zones it passed through
    let zoneMix = zoneAcc / max(nebulaAcc, 1e-3);
    // ── Idea 10: Bok globules absorb the gas glow in front of them (not the crystals,
    // the core or the threads); denser nebula, darker globules.
    let dust = bokGlobules(uv, time) * (0.7 + 0.25 * clamp(nebula_density, 0.0, 1.0));
    color += zoneColor(glow_color, zoneMix * vec2<f32>(1.0, 1.2), mix(0.1, 1.0, u.zoom_params.w) * 1.15) * nebula_glow * (1.0 - dust);
    if (!hit) { color *= 1.0 - 0.7 * dust; }
    // Idea 8: the front itself, lit in the compressed gas
    color += vec3<f32>(0.62, 0.5, 1.0) * shockAcc * front.y * (0.05 + 0.2 * nebula_density);
    // Idea 2: haze around the core
    color += vec3<f32>(1.0, 0.5, 0.2) * coreHaze * cs.y * 0.12;
    // Idea 3: woven threads — gold light, mids brighten the weave
    color += vec3<f32>(1.0, 0.78, 0.4) * threadAcc * 0.25 * (0.6 + mids * 1.2);

    var display = acesToneMap(max(color, vec3<f32>(0.0)));
    // ── Idea 9: thermoluminescent afterglow (THE READ). Crystals strained by the
    // pressure front and heated by each beat store charge in traps and release it as
    // a slow violet glow after the stimulus has gone. On crystal hits only, the light
    // that LEFT this facet since last frame (structure rotates ~0.1 rad/s, so the
    // same-pixel history is coherent) is re-emitted, tinted violet. Steady facets
    // (prev ~ now) are untouched; loop gain luma(tl)·0.72 < 0.6 → bounded; zero C →
    // nothing. Display space, after ACES.
    if (hit && !hitCore) {
        let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
        let lumW = vec3<f32>(0.299, 0.587, 0.114);
        let released = max(dot(prevC.rgb, lumW) - dot(display, lumW), 0.0);
        let tlColour = vec3<f32>(0.78, 0.6, 1.0);
        display = min(display + tlColour * released * 0.72, vec3<f32>(1.0));
    }
    if (!hit) {
        alpha = clamp(dot(display, vec3<f32>(0.299, 0.587, 0.114)) * 1.5, 0.0, 0.8);
    }
    let depth = select(0.0, clamp(1.0 - t / MAX_DIST, 0.0, 1.0), hit);

    textureStore(writeTexture, global_id.xy, vec4<f32>(display, alpha));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
