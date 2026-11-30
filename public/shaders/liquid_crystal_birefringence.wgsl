// ═══════════════════════════════════════════════════════════════════════════════
//  liquid_crystal_birefringence.wgsl - Liquid Crystal Optical Effects
//
//  RGBA Focus: Alpha = polarization rotation amount
//  Techniques:
//    - Birefringent double refraction
//    - Polarization rotation through twisted nematic
//    - Color shifting based on cell thickness
//    - Electric field response (mouse-driven + click voltage pulses)
//    - Schlieren texture visualization
//    - Honest audio: bass -> Frederiks cell compression, mids -> twist
//      oscillation, treble -> Schlieren sparkle grain
//    - 8-band spectral retardation fringes from the engine FFT bins
//    - Pointer-owned defect core (nematic, doubled-angle blend)
//    - Crossed-polarizer analyzer obeying Malus's law, steered by the pointer
//    - Frederiks relaxation lag read back from dataTextureC
//  Target: 4.7★ rating
//  Upgraded: 2026-10-17, 2026-11-30
//  Ideas: crossed-polarizer Malus analyzer; asymmetric Frederiks relaxation lag in C; conoscopic Maltese-cross isogyres & melatope rings around defect core; extraordinary-ray birefringent double-refraction walk-off; Williams electroconvection domains (roll pitch follows the cell gap, focal lines above a voltage onset, break-up far above it); Grandjean-Cano disclinations (twist terraces toward half-turns, thin line where the zone jumps)
//  A packing: ACES display RGBA in A (x vignette; decoded back to linear on read)
//
//  Rescue (2026-11-30): history was ACES output fed back as linear light (grey wash with posterised
//  magenta/yellow blobs after a few seconds); the extraBuffer pointer spring was zeroed every frame and
//  raced across workgroups (16x16 tiles); fringes read unwritten plasmaBuffer slots; atan2 seams left of
//  the pointer; negative linear colour and pow(negative, 2) reached the tone map.
//
//  BUG FIXED IN THIS PASS — depth clobber. The shader wrote its polarization
//  alpha into writeDepthTexture:
//
//      textureStore(writeDepthTexture, coord, vec4<f32>(finalAlpha, 0, 0, 1));
//
//  so every depth-aware shader chained after this one read polarization instead
//  of scene geometry, and the engine's depth swap fed that back in. Scene depth
//  is now preserved and only modulated by the cell's effective thickness.
//
//  TWO NEW STRUCTURES
//
//    1. Crossed-polarizer analyzer (Malus's law) — the cell now sits between a
//       fixed polarizer and an analyzer whose angle follows the held pointer.
//       Transmission goes as cos² of the angle between the emergent
//       polarization and the analyzer axis, which is what produces the dark
//       extinction brushes real liquid-crystal microscopy shows wherever the
//       director lines up with either axis. Previously the "polarization" was
//       applied with no analyzer at all, so the extinction structure — the most
//       recognisable feature of the effect — could not appear.
//
//    2. Frederiks relaxation lag — real nematic cells do not switch instantly;
//       rise time falls with applied voltage while decay is voltage-independent
//       and slow. The transmitted field is now relaxed toward its new state
//       through dataTextureC with an asymmetric time constant, so bright
//       transitions snap under voltage and dark ones bleed away.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

// Schlieren texture (liquid crystal director field)
fn schlierenTexture(uv: vec2<f32>, time: f32) -> vec2<f32> {
    let scale = 8.0;
    let x = uv.x * scale;
    let y = uv.y * scale;

    // Twisted nematic pattern
    let twist = sin(x + time * 0.5) * cos(y + time * 0.3);
    let angle = twist * PI * 0.5;

    return vec2<f32>(cos(angle), sin(angle));
}

// Director field with defects. x = director angle, yz = extraordinary-ray walk direction.
// A director has no head or tail, so the +1/2 defect is blended in doubled-angle space (its
// doubled director is simply the unit vector from the core) — blending the half-angle vector
// tore a seam along the atan2 cut. Outside the defect both outputs equal the twisted host.
fn directorField(uv: vec2<f32>, time: f32, mouse: vec2<f32>) -> vec3<f32> {
    // Base twist
    let baseAngle = uv.x * PI * 2.0 + time * 0.2;
    let base = vec2<f32>(cos(baseAngle), sin(baseAngle));

    // Add turbulence
    let turb = schlierenTexture(uv * 2.0, time);
    let host = normalize(base + turb * 0.3);

    // Mouse creates defect
    let toMouse = uv - mouse;
    let dist = length(toMouse);
    let defectStrength = smoothstep(0.3, 0.0, dist);
    let defectQ = toMouse / max(dist, 1e-5);

    let hostQ = vec2<f32>(host.x * host.x - host.y * host.y, 2.0 * host.x * host.y);
    let q = mix(hostQ, defectQ, defectStrength);
    let qn = q / max(length(q), 1e-4);
    let psi = 0.5 * atan2(qn.y, qn.x);

    // Walk-off n(n.x) inside the defect: sign-free, so the double image cannot jump.
    let walk = mix(host, vec2<f32>(0.5 + 0.5 * qn.x, 0.5 * qn.y), defectStrength);

    return vec3<f32>(psi, walk);
}

// Birefringent phase retardation (physical constants preserved verbatim)
fn phaseRetardation(thickness: f32, birefringence: f32, wavelength: f32) -> f32 {
    return 2.0 * PI * thickness * birefringence / wavelength;
}

// Apply polarization rotation (Mueller-matrix math preserved verbatim)
fn rotatePolarization(color: vec3<f32>, angle: f32, retardation: vec3<f32>) -> vec3<f32> {
    // Simplified Mueller matrix for twisted nematic
    let cosA = cos(angle);
    let sinA = sin(angle);

    // Each channel gets different retardation
    var result: vec3<f32>;
    result.r = color.r * cosA * cosA + color.g * sinA * sinA * cos(retardation.r);
    result.g = color.r * sinA * sinA + color.g * cosA * cosA * cos(retardation.g);
    result.b = color.b * cos(retardation.b);

    return result;
}

// Color from birefringence
fn birefringenceColor(phase: f32) -> vec3<f32> {
    // Newton's rings color sequence
    let hue = fract(phase / (2.0 * PI));
    return vec3<f32>(
        sin(hue * 6.28) * 0.5 + 0.5,
        sin(hue * 6.28 + 2.09) * 0.5 + 0.5,
        sin(hue * 6.28 + 4.19) * 0.5 + 0.5
    );
}

// ── Spectrum retardation bands ────────────────────────────────────────────────
// Each of 8 bands of the engine FFT (extraBuffer[5..132], read-only) adds a radial
// Newton-ring fringe to the phase retardation: the rainbow decomposes into 8 bands.
fn spectralFringe(uv: vec2<f32>, center: vec2<f32>, time: f32) -> f32 {
    let dist = length(uv - center);
    var fringe = 0.0;
    for (var i: u32 = 1u; i <= 8u; i = i + 1u) {
        let bin = 5u + (i * i * 5u) / 4u;        // slots 6..85, quadratic band spacing
        let energy = clamp(extraBuffer[bin], 0.0, 1.0);
        let binFreq = 4.0 + f32(i) * 3.0; // higher bins -> tighter rings
        let ring = cos(dist * binFreq * 2.0 * PI - time * (1.0 + f32(i) * 0.35));
        fringe += energy * ring;
    }
    return fringe * 0.18; // modest phase modulation, keeps physical colors dominant
}

// ── Click voltage pulses ──────────────────────────────────────────────────────
// Each click ripple is a propagating voltage front: a travelling Gaussian ring
// that locally flips the director orientation as it passes, then relaxes.
fn clickVoltagePulse(uv: vec2<f32>, time: f32) -> f32 {
    var pulse = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age > 0.0 && age < 3.0) {
            let frontRadius = age * 0.45;             // front propagation speed
            let dist = length(uv - ripple.xy);
            let band = dist - frontRadius;
            let ring = exp(-band * band * 90.0);      // thin travelling front
            let decay = max(0.0, 1.0 - age / 3.0);
            pulse += ring * decay;
        }
    }
    return min(pulse, 1.5);
}

// ── Treble sparkle grain ──────────────────────────────────────────────────────
// Cheap hash grain; treble makes the Schlieren texture glitter.
fn sparkleGrain(uv: vec2<f32>, time: f32) -> f32 {
    let p = uv * 512.0 + vec2<f32>(time * 37.0, time * 61.0);
    let h = sin(p.x * 12.9898 + p.y * 78.233) * 43758.5453;
    return fract(h);
}

// Value noise drifting in time: the irregular flow of the broken-up roll state.
fn turbulence(p: vec2<f32>, t: f32) -> f32 {
    let q = p + vec2<f32>(sin(p.y * 0.37 + t), cos(p.x * 0.31 - t)) * 1.5;
    let i = floor(q);
    let f = fract(q);
    let w = f * f * (3.0 - 2.0 * f);
    let h = fract(sin(vec4<f32>(dot(i, vec2<f32>(127.1, 311.7)),
                                dot(i + vec2<f32>(1.0, 0.0), vec2<f32>(127.1, 311.7)),
                                dot(i + vec2<f32>(0.0, 1.0), vec2<f32>(127.1, 311.7)),
                                dot(i + vec2<f32>(1.0, 1.0), vec2<f32>(127.1, 311.7)))) * 43758.5453);
    return mix(mix(h.x, h.y, w.x), mix(h.z, h.w, w.x), w.y);
}

// ── ACES filmic tone map (Narkowicz fit) ─────────────────────────────────────
fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

// Exact inverse of acesFilm on [0,1]: the history texture holds display colour, the
// Frederiks lag below works in linear light.
fn acesInverse(y: vec3<f32>) -> vec3<f32> {
    let yc = clamp(y, vec3<f32>(0.0), vec3<f32>(1.0));
    let qa = yc * 2.43 - 2.51;                 // always < 0
    let qb = yc * 0.59 - 0.03;
    let qc = yc * 0.14;
    let disc = sqrt(max(qb * qb - 4.0 * qa * qc, vec3<f32>(0.0)));
    return max((-qb - disc) / (2.0 * qa), vec3<f32>(0.0));
}

// ── Crossed-polarizer analyzer (Malus's law) ─────────────────────────────────
// Intensity through an analyzer at `analyzerAngle` for light whose plane of
// polarization has been rotated to `emergentAngle`: I = I0 * cos^2(delta).
// The retardation term reintroduces the wavelength dependence, so the
// extinction brushes are coloured rather than neutral grey.
fn malusTransmission(emergentAngle: f32, analyzerAngle: f32, retardation: vec3<f32>) -> vec3<f32> {
    let delta = emergentAngle - analyzerAngle;
    let c = cos(delta);
    let extinction = c * c;
    // sin^2(delta) * sin^2(retardation/2) is the classic crossed-polar term.
    let s = sin(delta);
    let cross = s * s;
    let half = retardation * 0.5;
    let sr = sin(half);
    return vec3<f32>(extinction) + cross * sr * sr;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dimsI = vec2<i32>(textureDimensions(writeTexture));
    if (global_id.x >= u32(dimsI.x) || global_id.y >= u32(dimsI.y)) { return; }

    let coord = vec2<i32>(global_id.xy);
    let resolution = vec2<f32>(dimsI);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;

    // ── Slider params (preset contract: zoom_params.x/y/z/w) ────────────────
    let cellThickness = 0.5 + u.zoom_params.x;        // Thickness: 0.5-1.5
    let twistAngle = u.zoom_params.y * PI * 2.0;      // Twist: 0-2π across cell
    let birefringence = 0.1 + u.zoom_params.z * 0.2;  // Birefringence Δn: 0.1-0.3
    let voltage = u.zoom_params.w;                    // Voltage: Frederiks drive

    // ── Pointer defect core ─────────────────────────────────────────────────
    // Read directly: extraBuffer[133..] is zeroed by the engine every frame.
    let mousePos = u.zoom_config.yz;

    let isMouseDown = u.zoom_config.w > 0.5;
    let distToMouse = length(uv - mousePos);
    let mouseGravity = 1.0 - smoothstep(0.0, 0.3, distToMouse);
    let clickPulse = select(0.0, 1.0, isMouseDown) * exp(-distToMouse * 5.0);

    // ── Honest audio bands ──────────────────────────────────────────────────
    let bass = plasmaBuffer[0].x;    // low end -> cell compression
    let mids = plasmaBuffer[0].y;    // mids    -> twist oscillation
    let treble = plasmaBuffer[0].z;  // treble  -> Schlieren sparkle grain

    // Director field (defect core follows the pointer)
    let field = directorField(uv, time, mousePos);

    // Click voltage fronts: propagating pulses that flip the director locally
    let voltageFront = clickVoltagePulse(uv, time);

    // ── Frederiks transition: effective thickness varies with voltage ───────
    // Bass compresses the cell around the Frederiks threshold: below threshold
    // the director barely responds, above it compression kicks in hard.
    let frederiksThreshold = 0.35;
    let bassKick = smoothstep(frederiksThreshold, frederiksThreshold + 0.3, bass);
    let effectiveVoltage = voltage + mouseGravity * 0.3 + clickPulse * 0.5
                         + voltageFront * 0.6 + bassKick * 0.45;
    let effectiveThickness = cellThickness * (1.0 - effectiveVoltage * 0.7);

    // Phase retardation for RGB (different wavelengths)
    let wavelengthR = 650.0;
    let wavelengthG = 530.0;
    let wavelengthB = 460.0;

    // Spectral fringe: 8 FFT bins bend the retardation into radial band rings
    let fringe = spectralFringe(uv, mousePos, time);

    let localBirefringence = birefringence * (1.0 + mouseGravity);
    let retardation = vec3<f32>(
        phaseRetardation(effectiveThickness, localBirefringence, wavelengthR * 0.001) + fringe,
        phaseRetardation(effectiveThickness, localBirefringence, wavelengthG * 0.001) + fringe * 1.15,
        phaseRetardation(effectiveThickness, localBirefringence, wavelengthB * 0.001) + fringe * 1.3
    );

    // ── Twist angle varies across cell ──────────────────────────────────────
    // Mids drive the twist oscillation (was fake mouse-down "audio").
    let midsWobble = mids * sin(time * 5.0 + uv.y * 10.0) * 1.6;
    let freeTwist = twistAngle * uv.x + midsWobble
                  + mouseGravity * 2.0 + clickPulse * 3.0
                  + voltageFront * PI * 0.5; // director flip behind the front

    // ── Idea 6: Grandjean–Cano disclinations ────────────────────────────────
    // The cell cannot hold an arbitrary twist: it relaxes toward whole half-turns
    // (flat Grandjean zones) and the jump between zones collapses into a thin line.
    // They are viscous defects: they sit where the slow twist (geometry, pointer, a gentle
    // mids sway) crosses a half-turn, not on the audio-rate wobble or the click fronts.
    let swayPhase = time * 0.6 + uv.y * 10.0;
    let slowTwist = twistAngle * uv.x + mids * sin(swayPhase) * 0.6
                  + mouseGravity * 2.0 + clickPulse * 3.0;
    let zone = slowTwist / PI;
    let zoneR = zone - round(zone);                              // -0.5..0.5
    let terrace = 4.0 * zoneR * zoneR * zoneR;
    // Terrace correction rides on the free twist; it is continuous at +-0.5.
    let localTwist = freeTwist + PI * (terrace - zoneR) * 0.65;
    let tm = clamp(distToMouse / 0.3, 0.0, 1.0);
    let radialSlope = -40.0 * tm * (1.0 - tm) - 15.0 * clickPulse;       // d(slowTwist)/d(dist)
    let twistGrad = vec2<f32>(twistAngle, mids * cos(swayPhase) * 6.0)
                  + (uv - mousePos) * (radialSlope / max(distToMouse, 1e-5));
    let canoPx = (0.5 - abs(zoneR)) * PI / max(length(twistGrad / resolution), 1e-6); // px to jump
    let canoGate = smoothstep(0.4, 1.4, length(twistGrad));                 // no line in flat twist
    let canoCore = (1.0 - smoothstep(0.6, 2.2, canoPx)) * canoGate;
    let canoFlank = smoothstep(1.8, 3.0, canoPx) * (1.0 - smoothstep(3.5, 6.5, canoPx))
                  * step(0.0, zoneR) * canoGate;

    // ── Idea 5: Williams electroconvection domains ──────────────────────────
    // Above an onset field the nematic rolls into convection cells across the rubbing
    // axis; the roll pitch follows the cell gap and each roll is a cylindrical lens.
    let rollExcess = smoothstep(0.24, 0.5, effectiveVoltage);
    let rollPitch = 0.018 + 0.024 * cellThickness;               // in screen heights
    let rollWarp = sin(uv.y * 23.0 + sin(uv.x * 17.0 - time * 0.4) * 2.0);
    let breakup = smoothstep(0.75, 1.15, effectiveVoltage);      // dynamic-scattering onset
    var scatter = 0.5;
    if (breakup > 0.0) {
        scatter = turbulence(uv * vec2<f32>(resolution.x / resolution.y, 1.0) * 34.0, time * 2.5);
    }
    let rollPhase = 2.0 * PI * uv.x * (resolution.x / resolution.y) / rollPitch + 1.3 * rollWarp
                  + breakup * 9.0 * (scatter - 0.5);
    let uvRoll = clamp(uv + vec2<f32>(sin(rollPhase) * rollExcess * 0.007, 0.0),
                       vec2<f32>(0.0), vec2<f32>(1.0));
    let rollCos = cos(rollPhase);
    let upper = (0.5 + 0.5 * rollCos) * (0.5 + 0.5 * rollCos);
    let lower = (0.5 - 0.5 * rollCos) * (0.5 - 0.5 * rollCos);
    let focal = upper * upper * upper * 0.9                     // bright focal line
              + lower * lower * lower * 0.4;                    // weaker alternate line
    let caustic = 1.0 + rollExcess * (focal - 0.29);            // 0.29 = mean of focal

    // ── Structure 3: Extraordinary-ray birefringent double-refraction walk-off ──
    let bgO = textureSampleLevel(readTexture, u_sampler, uvRoll, 0.0).rgb;
    let walkOff = field.yz * localBirefringence * max(effectiveThickness, 0.1) * 0.045;
    let uvE = clamp(uvRoll + walkOff, vec2<f32>(0.0), vec2<f32>(1.0));
    let bgE = vec3<f32>(
        textureSampleLevel(readTexture, u_sampler, clamp(uvRoll + walkOff * 1.12, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
        textureSampleLevel(readTexture, u_sampler, uvE, 0.0).g,
        textureSampleLevel(readTexture, u_sampler, clamp(uvRoll + walkOff * 0.88, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
    );
    let eWeight = 0.35 + 0.35 * sin(localTwist) * sin(localTwist);
    let bg = mix(bgO, bgE, eWeight);

    // Apply polarization effect
    var color = rotatePolarization(bg, localTwist, retardation);

    // Add birefringence interference colors
    let interference = birefringenceColor(retardation.g + time * 0.5);
    color = mix(color, interference, 0.3 * (1.0 - voltage * 0.5));

    // Schlieren texture overlay, with treble-driven sparkle grain
    let schlieren = length(schlierenTexture(uv, time));
    let sparkle = sparkleGrain(uv, time) * treble;
    color += vec3<f32>(0.1, 0.15, 0.2) * schlieren * (0.5 + sparkle * 0.9);
    color += vec3<f32>(sparkle * 0.08); // fine treble glitter across the cell

    // ── Structure 1: crossed-polarizer analyzer ─────────────────────────────
    // The emergent plane of polarization is the director orientation carried
    // through the twist; the analyzer axis is fixed until the pointer is held,
    // when it rotates toward the cursor and sweeps the extinction brushes.
    let emergentAngle = field.x + localTwist * 0.5;
    let toCursor = uv - mousePos;
    let heldAnalyzer = atan2(toCursor.y, toCursor.x);
    // Blend the two analyser transmissions (lerping the angle itself tore along the atan2 cut).
    var transmission = malusTransmission(emergentAngle, PI * 0.5, retardation);
    var heldWeight = 0.0;
    if (isMouseDown) {
        heldWeight = 1.0 - smoothstep(0.0, 0.6, distToMouse);
        transmission = mix(transmission, malusTransmission(emergentAngle, heldAnalyzer, retardation), heldWeight);
    }
    color *= 0.35 + transmission * 0.9;

    // Idea 5: focal lines of the roll lenses, milky once the rolls break into turbulence.
    // Idea 6: dark disclination with a bright flank.
    let veil = breakup * (0.15 + 0.35 * scatter);
    color = mix(color, vec3<f32>(dot(max(color, vec3<f32>(0.0)), vec3<f32>(0.33)) * 1.15 + 0.04), veil);
    color *= caustic * (1.0 - 0.75 * canoCore);
    color += vec3<f32>(0.55, 0.62, 0.75) * canoFlank * 0.14;

    // ── Structure 4: Conoscopic Maltese-cross isogyres & melatope rings ─────
    let conoscopicMask = smoothstep(0.42, 0.02, distToMouse);
    let isogyreSin = sin(2.0 * (heldAnalyzer - PI * 0.5));
    let isogyreArm = isogyreSin * isogyreSin * (1.0 - heldWeight);
    let melatopePhase = distToMouse * 28.0 * localBirefringence * max(effectiveThickness, 0.15);
    let melatopeRing = 0.5 + 0.5 * cos(melatopePhase * vec3<f32>(1.0, 1.22, 1.42) - time * 1.4);
    color = mix(color, color * (0.32 + 0.68 * isogyreArm) + melatopeRing * isogyreArm * 0.28, conoscopicMask * 0.65);

    // Alpha based on polarization rotation amount (the free twist, as before)
    let rotationAmount = abs(sin(freeTwist)) * (1.0 + birefringence);
    let finalAlpha = clamp(rotationAmount * 0.7 + 0.3, 0.0, 1.0);

    // ── Structure 2: Frederiks relaxation lag (exact load from C) ───────────
    // Rise time shortens with drive voltage; decay is slow and voltage-blind.
    let vignette = 1.0 - length(uv - 0.5) * 0.3;
    color = max(color, vec3<f32>(0.0));              // retardation cosines can go negative
    let prev = acesInverse(textureLoad(dataTextureC, coord, 0).rgb / vignette);
    let rising = step(dot(prev, vec3<f32>(1.0)), dot(color, vec3<f32>(1.0)));
    let riseRate = 0.45 + effectiveVoltage * 0.45;   // volts speed the switch on
    let decayRate = 0.16;                            // relaxation back is slow
    let rate = mix(decayRate, riseRate, rising);
    color = mix(prev, color, clamp(rate, 0.05, 1.0));

    color = acesFilm(color);

    // Vignette
    let outColor = vec4<f32>(color * vignette, finalAlpha * vignette);

    textureStore(writeTexture, coord, outColor);
    textureStore(dataTextureA, coord, outColor);

    // Depth: scene geometry preserved (was clobbered by finalAlpha), thinned
    // slightly where the cell compresses under voltage.
    let sceneDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord,
                 vec4<f32>(clamp(sceneDepth * (1.0 - effectiveThickness * 0.05), 0.0, 1.0),
                           0.0, 0.0, 1.0));
}
