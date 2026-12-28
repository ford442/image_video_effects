// ═══════════════════════════════════════════════════════════════════
//  Cosmic Slime Mold
//  Category: generative
//  Features: slime-mold, cosmic, organic, audio-reactive, mouse-interactive,
//             semantic-alpha, temporal-feedback, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-05-31
//  Upgraded: 2026-12-28 (prev 2026-12-13)
//  Ideas (2026-12-28): retreating veins — a network given up at the end of its
//         growth cycle stays as a pale thread that thins and breaks into beads
//         (bass); crumbs beside each oat flake, eaten nearest first (mids); a
//         click drops one more flake that feeds the field for 20 s and is eaten
//         like the others. All three are drawn after the history mix, so A.rgb
//         is unchanged; the dropped flake's deposit is in the chemo pass
//  Ideas (2026-12-13, multipass): chemotactic vein steering along the
//         gradient of a diffusing chemoattractant field (chemo pass, A.a);
//         Tero tube reinforcement — veins thicken and brighten where the
//         field is rich and thin out where it starves; oat-flake food
//         pellets that glow, get eaten down, and relocate every 24 s
//  Ideas (2026-10-18): persistent growth memory (single cell: A(0,0).a = 7 + memory,
//         read back from exact C; untagged values from a previous shader read
//         as 0) — a well-fed colony stays visibly larger after the pointer
//         lifts; per-frame decay, half-life ~1400 frames (~23 s at 60 fps); mature-colony core glow lights thick
//         trunks once memory crosses a threshold; fan-shaped reticulated
//         advancing front (the plasmodium sheet that resolves into veins
//         behind it, steered outward / toward the feeder); extracellular slime
//         memory (aged trail loses its neon and settles to a pale mucus sheen)
//  Graph: chemo (gen-cosmic-slime-mold-chemo, repeat 2) -> this pass
//  A packing: exact HDR temporal history in rgb; alpha = chemoattractant
//             (0..3, from the chemo pass), except texel (0,0).a = 7.0 +
//             growth memory (0..1) tag. Output alpha stays semantic.
// ═══════════════════════════════════════════════════════════════════
//  History: Kimi Agent (Bright batch, 2026-06-01)

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PI: f32 = 3.141592653589793;
const TAU: f32 = 6.283185307179586;

// Hash functions
fn hash2(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash1(n: f32) -> f32 {
    return fract(sin(n * 127.1) * 43758.5453123);
}

// Same pellet layout as gen-cosmic-slime-mold-chemo.wgsl (keep in step).
fn pellet(k: i32, time: f32, aspect: f32) -> vec3<f32> {
    let epoch = floor(time / 24.0 + f32(k) * 0.25);
    let ph = fract(time / 24.0 + f32(k) * 0.25);
    let s = epoch * 7.13 + f32(k) * 31.7;
    let p = vec2<f32>((hash1(s) - 0.5) * 0.8 * aspect, (hash1(s + 1.9) - 0.5) * 0.8);
    let fade = smoothstep(0.0, 0.12, ph) * (1.0 - smoothstep(0.85, 1.0, ph));
    return vec3<f32>(p, fade);
}

fn chemoLoad(p: vec2<i32>, dimsI: vec2<i32>) -> f32 {
    let q = clamp(p, vec2<i32>(0), dimsI - vec2<i32>(1));
    let qq = select(q, vec2<i32>(1, 0), q.x == 0 && q.y == 0);
    let a = textureLoad(dataTextureC, qq, 0).a;
    return select(clamp(a, 0.0, 3.0), 0.0, a > 3.5);
}

// Value noise
fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash2(i), hash2(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash2(i + vec2<f32>(0.0, 1.0)), hash2(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

// Fractal Brownian Motion
fn fbm(p: vec2<f32>) -> f32 {
    var val: f32 = 0.0;
    var amp: f32 = 0.5;
    var freq: f32 = 1.0;
    for (var i: i32 = 0; i < 5; i = i + 1) {
        val += amp * vnoise(p * freq);
        freq *= 2.0;
        amp *= 0.5;
    }
    return val;
}

// Ridged noise for vein structures
fn ridgedNoise(p: vec2<f32>) -> f32 {
    return 1.0 - abs(vnoise(p) * 2.0 - 1.0);
}

// Ridged FBM for dendritic patterns
fn rfbm(p: vec2<f32>) -> f32 {
    var val: f32 = 0.0;
    var amp: f32 = 0.5;
    var freq: f32 = 1.0;
    for (var i: i32 = 0; i < 4; i = i + 1) {
        val += amp * ridgedNoise(p * freq);
        freq *= 2.1;
        amp *= 0.55;
    }
    return val;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = x * (x * 0.15 + 0.05) + 0.004;
  let b = x * (x * 0.15 + 0.50) + 0.06;
  return clamp(a / b - 0.0033, vec3<f32>(0.0), vec3<f32>(1.0));
}

// Physarum growth ~1 mm/h, Steiner tree approximation
fn slimeGradient(p: vec2<f32>, time: f32) -> vec2<f32> {
    // Nutrient gradient following: moves toward higher chemoattractant concentrations
    let chemotaxis = 0.3;
    let nR = vnoise(p + vec2<f32>(0.01, 0.0) + time * 0.05);
    let nL = vnoise(p - vec2<f32>(0.01, 0.0) + time * 0.05);
    let nU = vnoise(p + vec2<f32>(0.0, 0.01) + time * 0.05);
    let nD = vnoise(p - vec2<f32>(0.0, 0.01) + time * 0.05);
    return vec2<f32>(nR - nL, nU - nD) * chemotaxis * 10.0;
}

// 2D rotation
fn rot2(a: f32) -> mat2x2<f32> {
    let c = cos(a);
    let s = sin(a);
    return mat2x2<f32>(c, -s, s, c);
}

// Slime color gradient: deep purple -> hot pink -> electric cyan
fn slimeColor(t: f32) -> vec3<f32> {
    let c0 = vec3<f32>(0.25, 0.0, 0.45);    // Deep purple
    let c1 = vec3<f32>(0.7, 0.0, 0.6);      // Magenta
    let c2 = vec3<f32>(1.0, 0.08, 0.58);    // Hot pink
    let c3 = vec3<f32>(0.0, 0.85, 1.0);      // Electric cyan
    let c4 = vec3<f32>(0.0, 1.0, 0.6);       // Neon green edge

    let tt = clamp(t, 0.0, 1.0);
    if (tt < 0.25) {
        return mix(c0, c1, tt / 0.25);
    } else if (tt < 0.5) {
        return mix(c1, c2, (tt - 0.25) / 0.25);
    } else if (tt < 0.75) {
        return mix(c2, c3, (tt - 0.5) / 0.25);
    } else {
        return mix(c3, c4, (tt - 0.75) / 0.25);
    }
}

// Dendritic branching SDF - returns distance to vein structure
fn veinStructure(p: vec2<f32>, seed: f32, scale: f32, time: f32) -> f32 {
    // Multiple branching levels
    var d: f32 = 1000.0;

    // Main trunk
    let n1 = vnoise(vec2<f32>(p.x * 2.0 * scale, seed));
    let trunk = abs(p.y - n1 * 0.4);
    d = min(d, trunk);

    // Branch 1
    let branchAngle1 = 0.6 + sin(seed * 3.0 + time * 0.5) * 0.3;
    let b1 = rot2(branchAngle1) * p;
    let n2 = vnoise(vec2<f32>(b1.x * 3.0 * scale, seed + 10.0));
    let branch1 = abs(b1.y - n2 * 0.2);
    d = min(d, branch1);

    // Branch 2
    let branchAngle2 = -0.5 + cos(seed * 2.0 + time * 0.3) * 0.2;
    let b2 = rot2(branchAngle2) * p;
    let n3 = vnoise(vec2<f32>(b2.x * 3.5 * scale, seed + 20.0));
    let branch2 = abs(b2.y - n3 * 0.18);
    d = min(d, branch2);

    // Branch 3 - finer
    let branchAngle3 = 1.2 + sin(seed * 5.0 + time * 0.7) * 0.4;
    let b3 = rot2(branchAngle3) * p;
    let n4 = vnoise(vec2<f32>(b3.x * 5.0 * scale, seed + 30.0));
    let branch3 = abs(b3.y - n4 * 0.12);
    d = min(d, branch3);

    return d;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let resolution = vec2<f32>(u.config.z, u.config.w);
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let uv = (vec2<f32>(pixel) + 0.5 - resolution * 0.5) / min(resolution.x, resolution.y);
    let uv01 = (vec2<f32>(pixel) + 0.5) / resolution;
    let time = u.config.x;
    // Rescue: generative rows are y-up, the pointer is y-down.
    let mouse = genPointerUv();
    let mouseDown = u.zoom_config.w;
    let mouseNorm = (mouse - 0.5) * vec2<f32>(resolution.x / resolution.y, 1.0);

    var clickFeed = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 4.0) {
            let delta = (uv01 - genRippleUv(i)) * vec2<f32>(resolution.x / resolution.y, 1.0);
            let front = abs(length(delta) - age * (0.08 + u.zoom_params.y * 0.11));
            clickFeed += (1.0 - smoothstep(0.0, 0.024, front)) * (1.0 - age / 4.0);
        }
    }
    clickFeed = min(clickFeed, 2.0);

    // Audio reactivity
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let intensity = u.zoom_params.x * (1.0 + bass * 1.5);
    // Rescue: mids used to multiply absolute time (phase jumps that grow
    // with uptime). Time rate is the slider alone; mids add a bounded offset.
    let speed = u.zoom_params.y;
    let midsPhase = mids * 0.6;
    let scale = u.zoom_params.z;
    let colorShift = u.zoom_params.w;

    // Idea: persistent growth memory. Texel (0,0) alpha of the exact A/C
    // history is a single-writer accumulator (written below) that rises while
    // the colony is fed and decays slowly otherwise. (extraBuffer is
    // re-uploaded every frame, so it can't hold this.)
    // Stored as 7 + memory so a previous shader's alpha (0..1) can't seed it.
    let memRaw = textureLoad(dataTextureC, vec2<i32>(0, 0), 0).a;
    let growthMemory = select(0.0, clamp(memRaw - 7.0, 0.0, 1.0), memRaw >= 7.0 && memRaw <= 8.0);

    var col = vec3<f32>(0.0);
    // Light of the 2026-12-28 ideas. It is added to the display after the history mix and never
    // enters A, so the stored history and the chemoattractant evolve as they did.
    var late = vec3<f32>(0.0);
    let gBass = smoothstep(0.0, 0.3, bass);
    let gMids = smoothstep(0.0, 0.3, mids);

    // Dark cosmic background
    let bgStars = vnoise(uv * 25.0);
    let starMask = smoothstep(0.88, 0.95, bgStars);
    col += vec3<f32>(0.5, 0.7, 1.0) * starMask * 0.3 * (1.0 + treble * 2.0);
    col += vec3<f32>(0.03, 0.0, 0.08);

    // Subtle nebula background
    let nebula = fbm(uv * 3.0 + vec2<f32>(time * 0.02 * speed, time * 0.03 * speed));
    col += slimeColor(fract(nebula * 0.3 + colorShift)) * nebula * 0.1;

    // ── Chemoattractant field from the chemo pass (C.a) ───────────────
    let dimsI = vec2<i32>(resolution);
    let gs = max(2, i32(resolution.y / 64.0));
    let chemo = chemoLoad(pixel, dimsI);
    let chemoGrad = vec2<f32>(
        chemoLoad(pixel + vec2<i32>(gs, 0), dimsI) - chemoLoad(pixel - vec2<i32>(gs, 0), dimsI),
        chemoLoad(pixel + vec2<i32>(0, gs), dimsI) - chemoLoad(pixel - vec2<i32>(0, gs), dimsI));
    let chemoN = chemo / (chemo + 0.35);
    // Idea: Tero tube reinforcement — rich field thickens, starved thins.
    let tube = 0.55 + 1.1 * chemoN;

    // ---- SLIME MOLD VEINS ----
    // Multiple vein networks growing from different seed points
    let numVeins = 6;
    for (var v: i32 = 0; v < numVeins; v = v + 1) {
        let fv = f32(v);
        let seed = fv * 17.31 + 100.0;

        // Seed point for this vein network
        let seedAngle = seed * 0.7 + time * 0.1 * speed + midsPhase * 0.3;
        let seedRadius = 0.1 + 0.3 * abs(sin(seed * 0.5));
        var seedPos = vec2<f32>(cos(seedAngle), sin(seedAngle)) * seedRadius;

        // Mouse feeding - veins grow toward mouse when down
        if (mouseDown > 0.5) {
            let toMouse = mouseNorm - seedPos;
            seedPos += toMouse * 0.3;
        }

        // Local coordinates relative to seed
        let localP = uv - seedPos;
        let nutrientGrad = slimeGradient(localP, time);
        // Idea: chemotactic steering — the vein domain is pulled up the
        // chemoattractant gradient, so veins bend toward food.
        let chemoPull = chemoGrad / (length(chemoGrad) + 0.15) * 0.12 * chemoN;
        let scaledP = (localP + nutrientGrad * 0.05 - chemoPull) * (1.5 + 2.0 * scale);

        // Growth factor - veins extend over time with pulses
        let growthPhase = fract(time * 0.06 * speed + fv * 0.17 + midsPhase * 0.05);
        let growthPulse = smoothstep(0.0, 0.3, growthPhase) * (1.0 - smoothstep(0.7, 1.0, growthPhase));
        let extraGrowth = mouseDown * 0.5 * (1.0 + 0.5 * sin(time * 4.0 * speed));
        let growth = growthPhase + extraGrowth + growthMemory * 0.25;

        // Vein distance field
        let vDist = veinStructure(scaledP, seed, scale, time);

        // Dendritic noise overlay for organic texture
        let dendrite = rfbm(scaledP * 2.0 + seed);
        let dendrite2 = rfbm(scaledP * 3.5 + seed + 50.0);

        // Combined vein mask
        let veinWidth = 0.015 * (1.0 + growth * 0.5) / scale * tube;
        let veinMask = smoothstep(veinWidth, 0.0, vDist) * growth * tube;
        let dendriteMask = smoothstep(0.35, 0.65, dendrite) * smoothstep(0.3, 0.7, dendrite2) * growth * 0.4 * (1.0 + treble * 2.0);

        let combinedMask = max(veinMask, dendriteMask);

        // Tip glow - bright leading edge
        let tipRadius = growth * 0.5;
        let distFromSeed = length(localP);
        let tipMask = smoothstep(tipRadius + 0.05, tipRadius - 0.05, distFromSeed)
                    * smoothstep(tipRadius - 0.15, tipRadius - 0.05, distFromSeed);

        // Color based on vein age/distance from center
        let colorT = fract(fv / f32(numVeins) + growth * 0.3 + colorShift + distFromSeed * 0.5);
        let veinColor = slimeColor(colorT);
        let tipColor = vec3<f32>(1.0, 0.9, 0.7); // Bright tip

        // Contribution
        col += veinColor * combinedMask * intensity * 2.0;
        col += tipColor * tipMask * intensity * 1.5 * (1.0 + treble * 2.0);

        // Fan-shaped advancing front: the plasmodium advances as a continuous
        // reticulated sheet that resolves into discrete veins behind it. It
        // fans outward from the colony centre, or toward the feeder when held.
        var heading = seedPos / max(length(seedPos), 1e-3);
        if (mouseDown > 0.5) {
            let toFeed = mouseNorm - seedPos;
            heading = toFeed / max(length(toFeed), 1e-3);
        }
        let dirP = localP / max(distFromSeed, 1e-3);
        let fanSector = smoothstep(0.15, 0.65, dot(dirP, heading));
        let behind = tipRadius - distFromSeed;
        let sheet = smoothstep(-0.02, 0.01, behind) * (1.0 - smoothstep(0.02, 0.13, behind));
        let reticulum = smoothstep(0.55, 0.85, ridgedNoise(localP * 46.0 + seed))
                      + 0.35 * smoothstep(0.5, 0.9, ridgedNoise(localP * 90.0 - seed));
        let fanMask = sheet * fanSector * clamp(0.25 + reticulum, 0.0, 1.0) * step(0.05, tipRadius);
        col += mix(veinColor, tipColor, 0.35) * fanMask * intensity * 0.7;

        // Glow around veins
        let glowMask = smoothstep(veinWidth * 4.0, 0.0, vDist) * growth * 0.3;
        col += veinColor * glowMask * intensity * 0.8;

        // Idea (continued): mature-colony core glow — once growth memory
        // crosses a threshold, thick trunks pick up a warm established-colony
        // glow distinct from the cool neon vein palette
        let matureGlow = smoothstep(0.4, 0.9, growthMemory) * smoothstep(veinWidth * 2.5, 0.0, vDist) * 0.4;
        col += vec3<f32>(1.0, 0.85, 0.5) * matureGlow * intensity;

        // ── Idea (2026-12-28): retreating veins. At the end of its cycle the network used to go
        // out at once (growth wraps from 1 to 0). For the first 45 % of the next cycle the old
        // network now stays as the tube the plasmodium has left: mucus-pale, thinning from its
        // full-grown width, and breaking into beads as noise gaps open along it.
        if (gBass > 0.0 && growthPhase < 0.45) {
            let gone = growthPhase / 0.45;
            let oldWidth = 0.015 * 1.5 / scale * tube * (1.0 - 0.75 * gone);
            let thread = smoothstep(oldWidth, 0.0, vDist);
            let beads = smoothstep(gone * 0.95 - 0.12, gone * 0.95 + 0.06, vnoise(scaledP * 26.0 + seed));
            let fadeOut = (1.0 - gone) * (1.0 - gone);
            late += mix(vec3<f32>(1.0, 0.93, 0.72), veinColor, 0.25) * thread * beads * fadeOut * intensity * 1.1 * gBass;
        }
    }

    // ---- FEEDER ZONES AT MOUSE ----
    if (mouseDown > 0.5) {
        // Rapid growth pulse at mouse position
        let mouseDist = length(uv - mouseNorm);
        let feedGlow = exp(-mouseDist * mouseDist * 20.0);
        let feedPulse = 0.5 + 0.5 * sin(time * 8.0 * speed);

        // Spreading tendrils from mouse
        let tendril = rfbm((uv - mouseNorm) * 5.0 * scale + time * speed);
        let tendrilMask = smoothstep(0.4, 0.7, tendril) * smoothstep(0.5, 0.0, mouseDist);

        let feedColor = slimeColor(fract(time * 0.1 * speed + colorShift + 0.3));
        col += feedColor * feedGlow * feedPulse * intensity * 4.0;
        col += feedColor * tendrilMask * intensity * 2.5;

        // Core white-hot spot
        let coreGlow = exp(-mouseDist * mouseDist * 80.0);
        col += vec3<f32>(1.0, 0.8, 0.9) * coreGlow * intensity * 3.0 * (1.0 + treble);
    }

    // Idea: oat-flake food pellets — glow while fresh, eaten down as the
    // field around them saturates, relocate every 24 s (fade in / out).
    let aspect = resolution.x / resolution.y;
    for (var k = 0; k < 4; k++) {
        let pl = pellet(k, time, aspect);
        let pd = length(uv - pl.xy);
        let eaten = smoothstep(0.6, 2.2, chemo);
        let flake = smoothstep(0.03, 0.017, pd + 0.004 * sin(atan2(uv.y - pl.y, uv.x - pl.x) * 5.0 + f32(k)));
        let halo = exp(-pd * pd * 300.0) * 0.6;
        col += vec3<f32>(1.0, 0.82, 0.45) * (flake * (1.0 - 0.7 * eaten) + halo) * pl.z * intensity;

        // ── Idea (2026-12-28): crumbs. Seven flecks shed beside the flake, each with its own
        // place, size and tilt. They go one by one as the field saturates, nearest first.
        if (gMids > 0.0 && pd < 0.14) {
            let epochK = floor(time / 24.0 + f32(k) * 0.25) * 7.13 + f32(k) * 31.7;
            for (var c = 0; c < 7; c++) {
                let ch = vec3<f32>(hash1(epochK + f32(c) * 3.1), hash1(epochK + f32(c) * 5.3 + 2.0), hash1(epochK + f32(c) * 7.7 + 4.0));
                let cr = 0.045 + 0.065 * ch.x;
                let ca = ch.y * TAU;
                let rel = rot2(ch.z * PI) * (uv - pl.xy - vec2<f32>(cos(ca), sin(ca)) * cr);
                let size = 0.005 + 0.005 * ch.z;
                let fleck = smoothstep(1.0, 0.55, length(rel / vec2<f32>(size * 1.6, size)));
                let left = 1.0 - smoothstep(0.25, 0.6, eaten * 1.5 - (cr - 0.045) / 0.065 * 0.6);
                late += vec3<f32>(1.0, 0.86, 0.55) * fleck * left * pl.z * intensity * 0.9 * gMids;
            }
        }
    }

    // ── Idea (2026-12-28): dropped flake. Each click leaves one more oat flake where it landed,
    // for 20 s. The chemo pass feeds the field from it for as long, so the veins bend to it and
    // thicken; it is eaten down by the same rule as the four cycling flakes, which stay where
    // they are.
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let age = time - u.ripples[i].z;
        if (u.ripples[i].z > 0.0 && age >= 0.0 && age < 20.0) {
            let dp = (genRippleUv(i) - 0.5) * vec2<f32>(aspect, 1.0);
            let dd = length(uv - dp);
            let drop = smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(16.0, 20.0, age));
            let eaten = smoothstep(0.6, 2.2, chemo);
            let flake = smoothstep(0.03, 0.017, dd + 0.004 * sin(atan2(uv.y - dp.y, uv.x - dp.x) * 5.0 + f32(i) * 1.7));
            let halo = exp(-dd * dd * 300.0) * 0.6;
            // It lands: a quick squash ring in the first half second.
            let land = (1.0 - smoothstep(0.0, 0.5, age)) * exp(-abs(dd - 0.03 - age * 0.05) * 260.0);
            late += vec3<f32>(1.0, 0.82, 0.45) * (flake * (1.0 - 0.7 * eaten) + halo + land * 0.8) * drop * intensity
                  + vec3<f32>(1.0, 0.9, 0.7) * land * 0.5 * intensity;
        }
    }

    // Global organic noise overlay
    let organicNoise = vnoise(uv * 8.0 * scale + time * speed * 0.5);
    let organicMask = smoothstep(0.4, 0.6, organicNoise) * 0.1 * intensity;
    col += slimeColor(fract(time * 0.05 * speed + colorShift)) * organicMask;
    col += slimeColor(fract(colorShift + time * 0.08 + 0.45)) * clickFeed * intensity * (0.45 + bass * 0.6);

    // Pulsing vignette
    let vigPulse = 1.0 + 0.1 * sin(time * 2.0 * speed);
    let vig = 1.0 - dot(uv * 0.7, uv * 0.7) * vigPulse;
    col *= clamp(vig, 0.0, 1.0) * 1.3;

    // Read depth for chromatic aberration
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv01, 0.0).r;

    // Chromatic aberration
    let caStr = 0.003 * (1.0 + bass) + depth * 0.001;
    col = vec3<f32>(col.r + caStr, col.g, col.b - caStr * 0.5);

    // Exact temporal feedback in HDR, followed by ACES display mapping.
    let prev = textureLoad(dataTextureC, pixel, 0);
    let decay = 0.96;
    // Extracellular slime memory: Physarum leaves a translucent mucus where it
    // has been. Each generation the trail loses a little neon chroma toward a
    // pale gold sheen, so old ground reads as spent slime, not as live veins.
    let prevLuma = dot(prev.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let mucus = vec3<f32>(1.0, 0.93, 0.72) * prevLuma;
    let aged = max(mix(prev.rgb, mucus, 0.05), vec3<f32>(0.0));
    let temporal = mix(aged * decay, col, 0.25 + treble * 0.03);
    // The late light takes the same vignette as the rest and is clamped before the curve.
    late = min(late * clamp(vig, 0.0, 1.0) * 1.3, vec3<f32>(3.0));
    let mapped = pow(acesToneMap(temporal + late), vec3<f32>(0.9));

    // Semantic alpha follows living trail energy and click-fed expansion.
    let alpha = clamp(length(temporal + late) * 0.42 + clickFeed * 0.22 + starMask * 0.08, 0.04, 0.96);
    // Single-writer growth-memory cell: texel (0,0) alpha of A (rgb stays history).
    var storedAlpha = alpha;
    if (global_id.x == 0u && global_id.y == 0u) {
        let feed = select(0.0, 0.004, mouseDown > 0.5);
        // Per-frame (no dt uniform): half-life ~1400 frames, ~23 s at 60 fps.
        storedAlpha = 7.0 + clamp(growthMemory * 0.9995 + feed, 0.0, 1.0);
    }
    // A.a carries the chemoattractant forward (texel (0,0) keeps its tag).
    let storedA = select(chemo, storedAlpha, global_id.x == 0u && global_id.y == 0u);
    textureStore(dataTextureA, pixel, vec4<f32>(temporal, storedA));

    textureStore(writeTexture, pixel, vec4<f32>(mapped, alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(clamp(1.0 - alpha * 0.8, 0.0, 1.0), 0.0, 0.0, 0.0));
}
