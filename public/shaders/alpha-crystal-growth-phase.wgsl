// ═══════════════════════════════════════════════════════════════════
//  Alpha Crystal Growth Phase
//  Category: simulation
//  Features: mouse-driven, temporal, rgba-state-machine, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-12, 2026-11-01, 2027-01-01
//  Ideas: secondary dendrite arms at high impurity; grain-boundary darkening; recalescence thermal layer + incandescent tips; interface thermal noise seeding side branches
//  Ideas (2027-01-01): self-heating front grows arms; six-fold lattice; crossed polarisers on a turning stage
//  A packing: raw (phase, temp, orientation, impurity); texel (0,0) = ownership mark
// ═══════════════════════════════════════════════════════════════════
//  RGBA Channels:
//    R = Phase field (0.0 = liquid, 1.0 = solid)
//    G = Temperature / supercooling (can be negative)
//    B = Crystal orientation angle (0 to 2pi)
//    A = Impurity concentration (affects growth rate and color)
//  Why f32: Phase field is a smooth continuous interface; 8-bit
//  would make the solid-liquid boundary 1-pixel wide and destroy
//  dendritic branching. Orientation needs full 0-2pi range.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) /
        max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(0.001)),
        vec3<f32>(0.0), vec3<f32>(1.0));
}

const TAU: f32 = 6.283185307;

// Texel (0,0) holds this mark instead of crystal. No phase is ever -2.5, so a C that another
// effect wrote is never taken for a crystal.
const CRYSTAL_MARK = vec4<f32>(-2.5, 7.25, -11.5, 3.75);

// A load that lands on the mark takes the texel beside it.
fn stateAt(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
    var q = clamp(p, vec2<i32>(0), dims - vec2<i32>(1));
    q.x = max(q.x, 1 - min(q.y, 1));
    return textureLoad(dataTextureC, q, 0);
}

// Signed shortest turn from angle a to angle b, so nothing slides through the atan2 cut.
fn turnTo(a: f32, b: f32) -> f32 {
    return (fract((b - a) / TAU + 0.5) - 0.5) * TAU;
}

// ═══ CHUNK: hash12 (from chunk-library.md / gen_grid.wgsl) ═══
fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let aspect = vec2<f32>(res.x / max(res.y, 1.0), 1.0);
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let dims = vec2<i32>(res);
    let time = u.config.x;
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));

    // Read previous state
    let prevState = stateAt(coord, dims);
    var phase = prevState.r;
    var temp = prevState.g;
    var orientation = prevState.b;
    var impurity = prevState.a;

    // Seed whenever C is not ours: first frame, or another effect ran before this one
    let own = all(textureLoad(dataTextureC, vec2<i32>(0), 0) == CRYSTAL_MARK);
    if (!own) {
        phase = 0.0;
        temp = -0.2; // Undercooled liquid
        orientation = 0.0;
        impurity = hash12(uv * 100.0) * 0.1;
        // Seed crystal at center
        let centerDist = length((uv - vec2<f32>(0.5)) * aspect);
        // At least a pixel in radius: in a frame 32 pixels high nothing lies within 0.02
        if (centerDist < max(0.02, 1.0 / res.y)) {
            phase = 1.0;
            temp = 0.0;
            orientation = atan2(uv.y - 0.5, uv.x - 0.5);
        }
    }

    phase = clamp(phase, 0.0, 1.0);
    temp = clamp(temp, -1.0, 1.0);
    impurity = clamp(impurity, 0.0, 1.0);
    let before = vec4<f32>(phase, temp, orientation, impurity);

    // === PARAMETERS ===
    let supercooling = mix(0.1, 0.8, u.zoom_params.x) * (1.0 + audio.x * 0.28);
    let anisotropy = mix(0.0, 0.5, u.zoom_params.y) * (1.0 + audio.y * 0.35);
    let growthRate = mix(0.001, 0.01, u.zoom_params.z) * (1.0 + audio.z * 0.5);
    let impurityLevel = mix(0.02, 0.7, u.zoom_params.w);
    // Time step per frame. The equation is Kobayashi's, which needs about 0.7; HEAD stepped by
    // growthRate itself (0.005) and the front stuck to the pixel grid. The root keeps the
    // whole slider inside the range where the explicit step is stable.
    let pace = min(12.0 * sqrt(growthRate), 1.2);

    // === PHASE-FIELD UPDATE ===
    // The frame that seeds has no neighbours of its own yet, so it stands still.
    let left = select(before, stateAt(coord + vec2<i32>(-1, 0), dims), own);
    let right = select(before, stateAt(coord + vec2<i32>(1, 0), dims), own);
    let down = select(before, stateAt(coord + vec2<i32>(0, -1), dims), own);
    let up = select(before, stateAt(coord + vec2<i32>(0, 1), dims), own);
    let corners = select(before.rg * 4.0,
        stateAt(coord + vec2<i32>(-1, -1), dims).rg + stateAt(coord + vec2<i32>(1, -1), dims).rg +
        stateAt(coord + vec2<i32>(-1, 1), dims).rg + stateAt(coord + vec2<i32>(1, 1), dims).rg, own);

    // Nine-point Laplacian of phase and temperature: the same in every direction, so the
    // arms follow the lattice and not the pixel grid.
    let lap = ((left.rg + right.rg + down.rg + up.rg) * 0.2 + corners * 0.05 - before.rg) / 0.3;

    // Anisotropic growth: prefer growth along orientation direction
    let angle = orientation;
    let dir = vec2<f32>(cos(angle), sin(angle));
    let gradPhase = vec2<f32>(right.r - left.r, up.r - down.r) * 0.5;
    let alignment = abs(dot(normalize(gradPhase + vec2<f32>(0.0001)), dir));
    let anisoFactor = 1.0 + anisotropy * (alignment - 0.5) * 2.0;

    // ── Idea 1 (2027-01-01): self-heating front ──
    // Freezing warms the front (latent heat, below) and a warm front stalls. A flat face sits in
    // its own heat; a tip that pokes into cold melt runs on, and its flanks do the same. That is
    // all an arm is. The drive saturates far from the melting point, as in Kobayashi (1993).
    let m = supercooling * (1.0 - 2.0 * impurity) - temp;
    let drive = 0.2865 * atan(10.0 * m);
    let phaseReaction = phase * (1.0 - phase) * (phase - 0.5 + drive);

    // ── Idea 2 (2027-01-01): six-fold lattice ──
    // Atoms attach faster along six directions of the crystal. Anisotropy sets by how much.
    let slope = length(gradPhase);
    let facing = atan2(gradPhase.y, gradPhase.x + 0.000001);
    let lattice = 1.0 + min(anisotropy * 1.2, 0.6) * smoothstep(0.0, 0.02, slope) * cos(6.0 * facing);

    phase += (phaseReaction * anisoFactor + lap.x * 0.1) * pace * lattice;

    // Idea 1 — secondary dendrite arms when impurity is high (perpendicular to primary orientation)
    let frontBand = smoothstep(0.12, 0.35, phase) * smoothstep(0.88, 0.55, phase);
    let perp = vec2<f32>(-dir.y, dir.x);
    let sideAlign = abs(dot(normalize(gradPhase + vec2<f32>(0.0001)), perp));
    let sideArm = impurity * impurityLevel * sideAlign * frontBand * pace * 1.6;
    phase += sideArm;

    // ── 2026-11-01 Idea 2: interface thermal noise (Karma–Rappel Langevin term):
    // a small zero-mean fluctuation on the driving force, confined to the
    // interface band and scaled by Growth Rate and Impurity Level, so side
    // branches nucleate irregularly between the deterministic impurity sites.
    // The solver integrates it; the seed cadence is 10 Hz, not per-frame strobe.
    let phasePreNoise = phase;   // freezing-rate signal below excludes the noise
    let thermalNoise = hash12(vec2<f32>(gid.xy) + floor(time * 10.0) * 7.31) - 0.5;
    phase += thermalNoise * frontBand * pace * (0.4 + impurityLevel) * 0.15;
    phase = clamp(phase, 0.0, 1.0);

    // === TEMPERATURE UPDATE ===
    // Latent heat release on solidification. It has to outweigh the supercooling for a front to
    // stall in its own heat, and to spread a little faster than the front runs.
    let latentHeat = (phase - before.r) * 0.8;
    temp += lap.y * min(0.33 * pace, 0.34) + latentHeat;
    temp = clamp(temp, -1.0, 1.0);

    // === ORIENTATION UPDATE ===
    // Orientation diffuses along solid regions
    let lapOrient = turnTo(orientation, left.b) + turnTo(orientation, right.b) +
                    turnTo(orientation, down.b) + turnTo(orientation, up.b);
    orientation += lapOrient * 0.01 * phase;
    // Align with the way the front runs while it solidifies, at the pace it does
    if (phase > 0.1 && phase < 0.9) {
        orientation += turnTo(orientation, atan2(-gradPhase.y, -gradPhase.x - 0.000001)) * (0.05 + 0.2 * pace);
    }

    // === IMPURITY REJECTION ===
    // Impurities get pushed ahead of growing crystal: what the solid refuses flows down the phase
    // slope into the melt beside it, and hardly moves again once it is frozen in.
    let push = 1.0 + impurityLevel * 3.0;
    let mobility = 0.1 + impurityLevel * 0.2;
    var flow = 0.0;
    for (var k = 0; k < 4; k = k + 1) {
        var n = left;
        if (k == 1) { n = right; } else if (k == 2) { n = down; } else if (k == 3) { n = up; }
        let melt = 1.0 - 0.5 * (n.r + before.r);
        flow += (0.0015 + mobility * melt * melt) *
                ((n.a - before.a) + push * 0.5 * (n.a + before.a) * (n.r - before.r));
    }
    impurity += flow + (impurityLevel * 0.22 - impurity) * 0.0008 * (1.0 - phase);
    impurity = clamp(impurity, 0.0, 1.0);

    // === MOUSE SEED CRYSTALS ===
    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;
    let mouseDist = length((uv - mousePos) * aspect);
    let mouseInfluence = smoothstep(0.04, 0.0, mouseDist) * mouseDown;
    phase = mix(phase, 1.0, mouseInfluence);
    if (mouseInfluence > 0.01) {
        orientation = atan2(uv.y - mousePos.y, (uv.x - mousePos.x) * aspect.x);
        temp = mix(temp, 0.0, mouseInfluence);
    }

    // === RIPPLE NUCLEATION ===
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rDist = length((uv - ripple.xy) * aspect);
        let age = time - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let nucleation = exp(-abs(rDist - age * 0.16) * 60.0 - age * 1.5);
            phase = mix(phase, 1.0, nucleation * 0.5);
            orientation += nucleation * (f32(i) * 2.39996 + audio.y);
        }
    }
    phase = clamp(phase, 0.0, 1.0);
    orientation = turnTo(0.0, orientation);

    // === STORE STATE ===
    textureStore(dataTextureA, coord, select(vec4<f32>(phase, temp, orientation, impurity), CRYSTAL_MARK, all(gid.xy == vec2<u32>(0u))));

    // === VISUALIZATION ===
    // Solid = crystal color based on orientation
    let orientNorm = fract(orientation / 6.283185307);
    let h6 = orientNorm * 6.0;
    let c = 0.8;
    let x = mix(0.3, c, 1.0 - abs(h6 - floor(h6 / 2.0) * 2.0 - 1.0));
    var crystalColor: vec3<f32>;
    if (h6 < 1.0) { crystalColor = vec3(c, x, 0.3); }
    else if (h6 < 2.0) { crystalColor = vec3(x, c, 0.3); }
    else if (h6 < 3.0) { crystalColor = vec3(0.3, c, x); }
    else if (h6 < 4.0) { crystalColor = vec3(0.3, x, c); }
    else if (h6 < 5.0) { crystalColor = vec3(x, 0.3, c); }
    else { crystalColor = vec3(c, 0.3, x); }

    // ── Idea 3 (2027-01-01): crossed polarisers ──
    // Between crossed polarisers a crystal goes dark whenever its axis lines up with one of them,
    // four times a turn. The stage turns once in about two minutes, so the dark cross wanders.
    let axis = 2.0 * (orientation - time * 0.05);
    crystalColor *= 0.3 + 0.95 * sin(axis) * sin(axis);

    // Liquid = dark undercooled
    let liquidColor = vec3<f32>(0.05, 0.08, 0.15) * (1.0 + temp * 0.5);

    // Interface = bright
    let interfaceMask = smoothstep(0.3, 0.5, phase) * smoothstep(0.7, 0.5, phase);
    let interfaceColor = vec3<f32>(0.9, 0.95, 1.0);

    var displayColor = mix(liquidColor, crystalColor, smoothstep(0.4, 0.6, phase));
    displayColor = mix(displayColor, interfaceColor, interfaceMask * 0.5);

    // Impurity tint
    displayColor = mix(displayColor, vec3<f32>(0.8, 0.6, 0.4), impurity * 0.3);

    // ── 2026-11-01 Idea 1: recalescence. Latent heat warms a thermal boundary
    // layer in the liquid ahead of the front. It is drawn the way growth is
    // photographed — schlieren, i.e. the magnitude of the temperature gradient
    // (scale-free: the bulk melt warms as the crystal fills, so an absolute
    // temperature threshold would drift). Tips that are solidifying right now
    // (reaction-driven phase change, noise excluded, normalised by Growth Rate)
    // glow incandescent; settled solid stays cool.
    let gradT = 0.5 * length(vec2<f32>(right.g - left.g, up.g - down.g));
    let thermalLayer = smoothstep(0.012, 0.12, gradT) * (1.0 - smoothstep(0.25, 0.6, phase));
    let freezeRate = max(phasePreNoise - before.r, 0.0) / (pace * 0.2 + 0.0001);
    let tipFreezing = smoothstep(0.12, 0.5, freezeRate) * interfaceMask;
    displayColor += vec3<f32>(0.95, 0.42, 0.12) * thermalLayer * 0.4;
    displayColor += vec3<f32>(1.0, 0.86, 0.55) * tipFreezing * 0.7;

    // Idea 2 — grain-boundary darkening where neighbor orientation jumps
    let wrap2pi = 6.283185307;
    let dL = abs(fract((left.b - orientation) / wrap2pi + 0.5) - 0.5);
    let dR = abs(fract((right.b - orientation) / wrap2pi + 0.5) - 0.5);
    let dD = abs(fract((down.b - orientation) / wrap2pi + 0.5) - 0.5);
    let dU = abs(fract((up.b - orientation) / wrap2pi + 0.5) - 0.5);
    let grainJump = max(max(dL, dR), max(dD, dU)) * 2.0;
    let grainBound = smoothstep(0.04, 0.12, grainJump) * smoothstep(0.35, 0.7, phase);
    displayColor *= 1.0 - grainBound * 0.55;
    displayColor += vec3<f32>(0.08, 0.07, 0.1) * grainBound;

    displayColor += audio * vec3<f32>(0.12, 0.07, 0.18) * interfaceMask;

    textureStore(writeTexture, coord, vec4<f32>(aces(displayColor), clamp(phase * 0.82 + interfaceMask * 0.18, 0.0, 1.0)));

    // Depth pass-through
    let depthVal = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depthVal, 0.0, 0.0, 0.0));
}
