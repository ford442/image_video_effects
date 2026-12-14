// ═══════════════════════════════════════════════════════════════════
//  Holographic Bismuth-Core Reactor
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-14
//  Ideas: hopper-step terrace edge diffraction glints; multi-order oxide thin-film interference; magnetic containment field flux lines; control-rod bank whose insertion throttles the plasma bloom; fold-seam fuel channels glowing along the KIFS mirror planes; KIFS fold-generation terrace oxide stepping & 4-tap cavity AO (§12.2E Fold count as material); Cherenkov phase-cone radiation & control-rod coolant wake rings (§12.2F Fresnel–Schlick / Henyey–Greenstein); discrete fuel pellets along the seam; xenon-poison quench spots on the core oxide
//  A packing: HDR history RGBA (pre-controls); display = ACES(controls(A))
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Intensity, y=Speed, z=Scale, w=MouseInfluence

fn applyGenerativePrimaryControls(color: vec4<f32>) -> vec4<f32> {
  let primaryIntensity = mix(0.55, 1.45, clamp(u.zoom_params.x, 0.0, 1.0));
  // Slider 0.5 is mix(0.25, 5, 0.5) = 2.625. Phase only, so a late nudge does not jump.
  let speedSlider = clamp(u.zoom_params.y, 0.0, 1.0);
  let speedPulse = 0.92 + 0.16 * (0.5 + 0.5 * sin(u.config.x * 2.625 + (speedSlider - 0.5) * 4.0));
  let detailContrast = mix(0.75, 1.6, clamp(u.zoom_params.z, 0.0, 1.0));
  let mouseDistance = length(u.zoom_config.yz - vec2<f32>(0.5));
  let mouseInfluence = mix(0.95, 1.15, clamp(u.zoom_params.w * mouseDistance * 2.0, 0.0, 1.0));
  let controlled = pow(max(color.rgb * primaryIntensity * speedPulse * mouseInfluence, vec3<f32>(0.0)), vec3<f32>(1.0 / detailContrast));
  return vec4<f32>(controlled, color.a);
}

fn acesToneMap(color: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

const MAX_STEPS: i32 = 100;
const MAX_DIST: f32  = 50.0;
const SURF_DIST: f32 = 0.001;

// Speed slider 0.5 is mix(0.2, 2.4, 0.5) = 1.3. Keep that rate; the slider is a phase.
fn reactorClock(time: f32, speed: f32) -> f32 {
    return time * 1.3 + (speed - 1.3) * 0.9;
}

// 3D rotation helper — column-major mat3x3 for WGSL
fn rot3D(axis: vec3<f32>, angle: f32) -> mat3x3<f32> {
    let a  = normalize(axis);
    let s  = sin(angle);
    let c  = cos(angle);
    let oc = 1.0 - c;
    return mat3x3<f32>(
        vec3<f32>(oc * a.x * a.x + c,         oc * a.x * a.y + a.z * s,  oc * a.z * a.x - a.y * s),
        vec3<f32>(oc * a.x * a.y - a.z * s,   oc * a.y * a.y + c,        oc * a.y * a.z + a.x * s),
        vec3<f32>(oc * a.z * a.x + a.y * s,   oc * a.y * a.z - a.x * s,  oc * a.z * a.z + c      )
    );
}

// Box SDF
fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Reactor frame: mouse tilts the whole vessel (core + control rods)
fn reactorFrame(p_in: vec3<f32>) -> vec3<f32> {
    let mouse = u.zoom_config.yz;
    let held = step(0.5, u.zoom_config.w);
    let mouseGain = u.zoom_params.w * (1.0 + held * 0.65);
    var p = rot3D(vec3<f32>(1.0, 0.0, 0.0), (mouse.y - 0.5) * 3.14 * mouseGain) * p_in;
    p = rot3D(vec3<f32>(0.0, 1.0, 0.0), (mouse.x - 0.5) * 3.14 * mouseGain) * p;
    return p;
}

// ─── Native Idea 4: Control-Rod Bank ───
// Four rods on the vessel diagonals; 0 = withdrawn, 1 = fully inserted.
// Bass pulls the rods out (reactor runs hotter on the beat).
fn rodInsertion(i: i32, time: f32, bass: f32) -> f32 {
    let speed = mix(0.2, 2.4, clamp(u.zoom_params.y, 0.0, 1.0));
    let wave = 0.5 + 0.5 * sin(reactorClock(time, speed) * 0.35 + f32(i) * 1.7);
    return clamp(wave * (1.0 - bass * 0.6), 0.0, 1.0);
}

// uv.y grows downward (id.y, no flip), so world -y is screen-top: rods hang from
// y=-4.5 and insertion pushes the tip toward +y (screen-down) into the core.
fn rodTipY(ins: f32) -> f32 { return mix(-1.3, 0.7, ins); }

fn rodXZ(i: i32) -> vec2<f32> {
    let a = 0.7854 + f32(i) * 1.5708;
    return vec2<f32>(cos(a), sin(a)) * 1.45;
}

// x = distance, y = rod index
fn sdRods(p: vec3<f32>, time: f32, bass: f32) -> vec2<f32> {
    var best = vec2<f32>(1e5, 0.0);
    for (var i = 0; i < 4; i = i + 1) {
        let tipY = rodTipY(rodInsertion(i, time, bass));
        var q = p - vec3<f32>(rodXZ(i).x, tipY, rodXZ(i).y);
        q.y = q.y - clamp(q.y, -4.5 - tipY, 0.0);
        let d = length(q) - 0.085;
        if (d < best.x) { best = vec2<f32>(d, f32(i)); }
    }
    return best;
}

// ─── Native Idea 5 & Idea 6: Fold-Seam Fuel Channels & KIFS Fold-Generation Count (§12.2E) ───
// Same KIFS fold as the core; returns (trap, foldGen) where foldGen counts mirror-plane reflections.
fn coreSeamTrap(p_in: vec3<f32>, time: f32, bass: f32) -> vec2<f32> {
    var p = reactorFrame(p_in);
    let speed = mix(0.2, 2.4, clamp(u.zoom_params.y, 0.0, 1.0));
    let pulse = sin(reactorClock(time, speed) * 2.0) * 0.5 + 0.5;
    let core_scale = mix(0.28, 1.05, clamp(u.zoom_params.z, 0.0, 1.0)) *
                     (1.0 + pulse * (1.0 + bass * 0.5) * (0.08 + u.zoom_params.x * 0.32));
    var s: f32 = 1.0;
    var trap: f32 = 1e5;
    var foldGen: f32 = 0.0;
    for (var i = 0; i < 4; i = i + 1) {
        foldGen += select(0.0, 1.0, p.x < 0.0) + select(0.0, 1.0, p.y < 0.0) + select(0.0, 1.0, p.z < 0.0);
        p = abs(p) - vec3<f32>(0.5, 0.5, 0.5) * core_scale;
        let a = abs(p);
        trap = min(trap, min(a.x, min(a.y, a.z)) / s);
        p = rot3D(vec3<f32>(0.0, 1.0, 0.0), 1.5708) * p;
        p = rot3D(vec3<f32>(1.0, 0.0, 0.0), 1.5708) * p;
        p = p * 1.5;
        s *= 1.5;
    }
    return vec2<f32>(trap, foldGen);
}

fn map(p_in: vec3<f32>, time: f32, bass: f32) -> vec2<f32> {
    var p = reactorFrame(p_in);
    let rods = sdRods(p, time, bass);

    var s: f32 = 1.0;

    // Audio-reactive pulse: bass modulates the pulse amplitude
    let speed = mix(0.2, 2.4, clamp(u.zoom_params.y, 0.0, 1.0));
    let pulse      = sin(reactorClock(time, speed) * 2.0) * 0.5 + 0.5;
    let bass_boost = 1.0 + bass * 0.5;
    let core_scale = mix(0.28, 1.05, clamp(u.zoom_params.z, 0.0, 1.0)) *
                     (1.0 + pulse * bass_boost * (0.08 + u.zoom_params.x * 0.32));

    // KIFS Bismuth fractals
    for (var i = 0; i < 4; i = i + 1) {
        p = abs(p) - vec3<f32>(0.5, 0.5, 0.5) * core_scale;
        p = rot3D(vec3<f32>(0.0, 1.0, 0.0), 1.5708) * p; // 90 deg folding
        p = rot3D(vec3<f32>(1.0, 0.0, 0.0), 1.5708) * p;
        p = p * 1.5;
        s *= 1.5;
    }

    let d1 = sdBox(p, vec3<f32>(0.3, 0.3, 0.3)) / max(s, 0.001);

    // Orbiting micro-crystals
    var p2 = p_in;
    p2 = rot3D(vec3<f32>(0.0, 1.0, 0.0), reactorClock(time, speed)) * p2;
    p2 = p2 - round(p2 / 2.0) * 2.0; // Domain repetition
    let d2 = sdBox(p2, vec3<f32>(0.05, 0.05, 0.05));

    let isCore = step(d2, d1);
    let dMin   = mix(d2, d1, isCore);
    let idMin  = mix(2.0, 1.0, isCore);
    if (rods.x < dMin) { return vec2<f32>(rods.x, 3.0 + rods.y); }
    return vec2<f32>(dMin, idMin);
}

fn getNormal(p: vec3<f32>, time: f32, bass: f32) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    let d = map(p, time, bass).x;
    let n = vec3<f32>(
        d - map(p - vec3<f32>(e.x, e.y, e.y), time, bass).x,
        d - map(p - vec3<f32>(e.y, e.x, e.y), time, bass).x,
        d - map(p - vec3<f32>(e.y, e.y, e.x), time, bass).x
    );
    return normalize(n);
}

// ─── Native Idea 2 & Idea 6: Multi-Order Bismuth Oxidation with KIFS Fold-Generation Stepping (§12.2E) ───
fn bismuthOxidationColor(p: vec3<f32>, dot_vn: f32, foldGen: f32, time: f32, bass: f32, mids: f32) -> vec3<f32> {
    let speed = mix(0.2, 2.4, clamp(u.zoom_params.y, 0.0, 1.0));
    let t = dot_vn * 2.0 + reactorClock(time, speed) * 0.5 + bass * u.zoom_params.x + mids * 0.3;
    let baseInterference = vec3<f32>(
        sin(t * 3.14159) * 0.5 + 0.5,
        sin(t * 3.14159 + 2.094) * 0.5 + 0.5,
        sin(t * 3.14159 + 4.189) * 0.5 + 0.5
    );

    // Multi-order physical oxide thickness stepped per KIFS fold generation
    let oxideThicknessNm = fract(length(p) * 2.2 + dot_vn * 1.1) * 420.0 + 180.0 + foldGen * 68.0;
    let phaseR = oxideThicknessNm / 650.0;
    let phaseG = oxideThicknessNm / 530.0;
    let phaseB = oxideThicknessNm / 460.0;
    let multiOrderOxide = vec3<f32>(
        cos(phaseR * 6.28318) * 0.5 + 0.5,
        cos(phaseG * 6.28318) * 0.5 + 0.5,
        cos(phaseB * 6.28318) * 0.5 + 0.5
    );

    return mix(baseInterference, multiOrderOxide * 1.4, 0.65);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let resolution = u.config.zw;
    if (id.x >= u32(resolution.x) || id.y >= u32(resolution.y)) { return; }

    let coord = vec2<i32>(id.xy);
    let uv_px = vec2<f32>(id.xy) / resolution;
    let uv = (vec2<f32>(id.xy) - 0.5 * resolution) / max(resolution.y, 0.001);

    let time = u.config.x;

    let audioBands = plasmaBuffer[0].xyz;
    let bass   = audioBands.x;
    let mids   = audioBands.y;
    let treble = audioBands.z;
    let held = step(0.5, u.zoom_config.w);
    let heldPlasma = 1.0 + held * u.zoom_params.w * (0.7 + bass * 0.8);

    // Raymarching setup
    let ro = vec3<f32>(0.0, 0.0, -5.0);
    let rd = normalize(vec3<f32>(uv.x, uv.y, 1.0));

    var p     = ro;
    var dO    = 0.0;
    var res   = vec2<f32>(0.0);
    var accum = 0.0;
    var cherenkovAccum = 0.0;
    var rodWakeAccum = 0.0;
    let speed = mix(0.2, 2.4, clamp(u.zoom_params.y, 0.0, 1.0));

    for (var i = 0; i < MAX_STEPS; i = i + 1) {
        p   = ro + rd * dO;
        res = map(p, time, bass);
        let dS = res.x;
        dO += dS;

        accum += (0.12 + u.zoom_params.x * 0.65 + treble * 0.1) * heldPlasma * 0.05 / max(1.0 + abs(dS) * 50.0, 0.001);

        // ── Idea 7: Cherenkov Phase-Cone Radiation & Control-Rod Coolant Wake Rings (§12.2F Fresnel–Schlick / Henyey–Greenstein) ──
        let pLen = length(p);
        if (pLen < 2.8) {
            let cosPhase = dot(p / max(pLen, 0.001), rd);
            let cherenkovCone = exp(-pow((cosPhase - 0.72) * 8.5, 2.0)) * exp(-pLen * 0.65);
            cherenkovAccum += cherenkovCone * 0.022;

            if ((i & 3) == 0) {
                let pr = reactorFrame(p);
                for (var rIdx = 0; rIdx < 4; rIdx = rIdx + 1) {
                    let tipY = rodTipY(rodInsertion(rIdx, time, bass));
                    let rDist = length(pr.xz - rodXZ(rIdx));
                    let ySlab = exp(-abs(pr.y - tipY) * 6.0);
                    let ringWave = pow(0.5 + 0.5 * sin(rDist * 22.0 - reactorClock(time, speed) * 5.0), 6.0) * exp(-rDist * 2.8);
                    rodWakeAccum += ringWave * ySlab * 0.035;
                }
            }
        }

        if (dS < SURF_DIST || dO > MAX_DIST) { break; }
    }

    let hit = step(dO, MAX_DIST);
    let n      = getNormal(p, time, bass);
    let v      = -rd;
    let dot_vn = max(dot(v, n), 0.0);

    let isRod = step(2.5, res.y);
    // ── Idea 6: KIFS Fold-Generation Terrace Oxide Stepping & 4-Tap Cavity AO (§12.2E Fold count as material) ──
    let seamInfo = coreSeamTrap(p, time, bass);
    let seam = seamInfo.x;
    let foldGen = seamInfo.y;
    var surface_col = bismuthOxidationColor(p, dot_vn, foldGen, time, bass, mids) * exp(-dO * 0.1) * (1.0 - isRod);

    // ─── Native Idea 1: Hopper-Step Terrace Edge Diffraction Glints ───
    // At right-angle hopper crystalline boundaries, normal components cross-align
    let terraceEdge = max(0.0, 1.0 - abs(n.x * n.y) * 2.0 - abs(n.y * n.z) * 2.0 - abs(n.z * n.x) * 2.0);
    let edgeFresnel = pow(1.0 - dot_vn, 4.0);
    let edgeGlint = (terraceEdge * 0.8 + edgeFresnel * 0.6) * (0.8 + treble * 0.9);
    let glintCol = vec3<f32>(0.9, 0.96, 1.0) * edgeGlint * 1.8;
    surface_col += glintCol * (1.0 - isRod * 0.85);

    // Idea 4 shading: graphite rod body, boron tip glowing hot as it nears the core
    if (isRod > 0.5) {
        let ri = i32(res.y - 3.0 + 0.5);
        let pr = reactorFrame(p);
        let tipY = rodTipY(rodInsertion(ri, time, bass));
        let tipHeat = exp(-max(tipY - pr.y, 0.0) * 3.5) * (1.0 - smoothstep(0.0, 1.4, abs(tipY)));
        let lightRod = max(dot(n, normalize(vec3<f32>(0.4, 0.8, -0.5))), 0.0);
        let graphite = vec3<f32>(0.07, 0.075, 0.085) * (0.35 + lightRod * 0.9);
        let bands = 0.85 + 0.15 * step(0.5, fract(pr.y * 2.5));
        surface_col += graphite * bands + vec3<f32>(1.0, 0.42, 0.12) * tipHeat * (0.6 + bass * 0.8);
    }

    // Idea 5 & Idea 6: 4-tap cavity AO grounds the stepped hopper recesses while fuel channels burn along fold seams
    let isCoreHit = step(abs(res.y - 1.0), 0.1) * hit;
    var fuelGlow = 0.0;
    if (isCoreHit > 0.5) {
        var aoOcc = 0.0;
        var aoWeight = 1.0;
        for (var k = 1; k <= 4; k = k + 1) {
            let h = 0.035 * f32(k);
            let dAo = map(p + n * h, time, bass).x;
            aoOcc += (h - dAo) * aoWeight;
            aoWeight *= 0.6;
        }
        let cavityAO = clamp(1.0 - 2.4 * aoOcc, 0.22, 1.0);
        surface_col *= cavityAO;

        fuelGlow = exp(-seam * 40.0) * (0.35 + u.zoom_params.x * 0.6) * (0.6 + bass * 1.2);
        // Fuel pellets: discrete beads on the seam, not the continuous channel.
        let pelletHash = fract(sin(dot(floor(p * 5.0), vec3<f32>(12.9898, 78.233, 45.164))) * 43758.5453);
        let pellet = smoothstep(0.42, 0.62, pelletHash) * exp(-seam * 10.0);
        // Xenon poison: spatial dark spots that quench the local fuel.
        let poisonHash = fract(sin(dot(floor(p * 2.2 + vec3<f32>(2.0, 0.5, 1.3)), vec3<f32>(19.19, 7.73, 3.37))) * 127.1);
        let poison = smoothstep(0.48, 0.72, poisonHash);
        fuelGlow *= 1.0 - poison * 0.8;
        surface_col *= mix(1.0, 0.32, poison * 0.85);
        surface_col += vec3<f32>(1.0, 0.62, 0.25) * fuelGlow * 1.6;
        surface_col += vec3<f32>(1.0, 0.78, 0.28) * pellet * (2.4 + bass * 0.6) * (1.0 - poison);
    }

    var col = surface_col * hit;

    // Add plasma bloom & Cherenkov radiation — throttled by mean control-rod insertion (criticality)
    let meanIns = (rodInsertion(0, time, bass) + rodInsertion(1, time, bass) +
                   rodInsertion(2, time, bass) + rodInsertion(3, time, bass)) * 0.25;
    let criticality = mix(1.25, 0.7, meanIns);
    col = col + vec3<f32>(0.2, 0.6, 1.0) * accum * heldPlasma * criticality;
    col = col + vec3<f32>(0.18, 0.38, 1.15) * cherenkovAccum * criticality * (0.8 + u.zoom_params.x * 0.9 + bass * 0.6);
    col = col + vec3<f32>(0.32, 0.88, 1.1) * rodWakeAccum * (0.7 + mids * 0.8);

    // Fuel pellets and xenon poison in the core gap between the rods.
    // The march often hits a rod or misses the hopper; this uses the ray's
    // closest point to the vessel so the beads still read on the plate.
    let coreT = clamp(dot(-ro, rd), 0.0, 12.0);
    let corePt = ro + rd * coreT;
    let gapMask = exp(-pow(length(corePt) * 1.15, 2.0));
    let gapPellet = fract(sin(dot(floor(corePt * 3.2), vec3<f32>(12.9898, 78.233, 45.164))) * 43758.5453);
    let gapPoison = fract(sin(dot(floor(corePt * 1.5 + vec3<f32>(2.0, 0.5, 1.3)), vec3<f32>(19.19, 7.73, 3.37))) * 127.1);
    let pelletBead = smoothstep(0.28, 0.48, gapPellet) * gapMask;
    let poisonSpot = smoothstep(0.58, 0.82, gapPoison) * gapMask;
    col = col + vec3<f32>(1.0, 0.7, 0.2) * pelletBead * 2.4 * (1.0 - poisonSpot);
    col = mix(col, col * 0.12, poisonSpot * 0.85);

    // ─── Native Idea 3: Reactor Magnetic Containment Field Flux Lines ───
    // Spherical containment shell with pulsating geodesic field lines
    let containmentRadius = 3.3;
    let rayClosestDist = length(cross(ro, rd));
    let shellProximity = exp(-pow(abs(rayClosestDist - containmentRadius) * 4.0, 2.0));
    let shellHitPoint = ro + rd * max(0.0, dot(-ro, rd));
    let fluxAngle = atan2(shellHitPoint.y, shellHitPoint.x);
    let fluxRings = pow(0.5 + 0.5 * sin(fluxAngle * 10.0 + time * 3.5 + shellHitPoint.z * 2.0), 10.0);
    let fluxHex = pow(0.5 + 0.5 * cos(shellHitPoint.z * 8.0 - time * 2.0), 12.0);
    let containmentFlux = (fluxRings + fluxHex * 0.6) * shellProximity * (0.35 + bass * 0.5) * u.zoom_params.x;
    col += vec3<f32>(0.15, 0.75, 1.0) * containmentFlux;

    // Bounded click rings excite the reactor shell
    let aspect = resolution.x / max(resolution.y, 1.0);
    let rippleCount = min(u32(u.config.y), 50u);
    var clickRings = 0.0;
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age < 0.0 || age > 2.0) { continue; }
        let dist = length((uv_px - ripple.xy) * vec2<f32>(aspect, 1.0));
        // ripple.w is padding (always 0); use a fixed click strength
        let strength = exp(-age * 1.5);
        clickRings += exp(-abs(dist - age * 0.36) * 80.0) * strength;
    }
    col += vec3<f32>(1.0, 0.28, 1.25) * clickRings * (0.45 + mids + treble * 0.6);

    let alpha = clamp(mix(clamp(accum * 3.0 + cherenkovAccum * 0.6 + rodWakeAccum * 0.5 + clickRings * 0.3 + containmentFlux * 0.5, 0.0, 1.0), 1.0, hit), 0.0, 1.0);

    let previous = textureLoad(dataTextureC, coord, 0);
    let historyWeight = clamp(0.90 - u.zoom_params.y * 0.25 - held * 0.08, 0.48, 0.90);
    let historyColor = clamp(max(col, previous.rgb * historyWeight), vec3<f32>(0.0), vec3<f32>(8.0));
    let historyAlpha = max(alpha, previous.a * historyWeight);
    // History stays pre-controls so Intensity/contrast are not re-applied every frame.
    let controlled = applyGenerativePrimaryControls(vec4<f32>(historyColor, historyAlpha));

    textureStore(writeTexture, coord, vec4<f32>(acesToneMap(controlled.rgb), controlled.a));
    textureStore(dataTextureA, coord, vec4<f32>(historyColor, historyAlpha));

    let depth_val = clamp(dO / MAX_DIST, 0.0, 1.0);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth_val, 0.0, 0.0, 0.0));
}
