// ═══════════════════════════════════════════════════════════════════
//  Cymatic Plasma-Mandalas
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba, chromatic-aberration,
//            temporal-symmetry-memory, audio-cymatic-frequency, depth-edge-glow
//  Complexity: High
//  Created: 2026-05-10
//  Upgraded: 2026-10-25, 2026-12-13
//  Ideas: three-band wave interference replacing the single-sine cymatic fake;
//         standing-wave sand speckle gathering at true zero-crossing nodes; antinode bellies; circular nodal rings;
//         angular Chladni spokes; belly evacuation of nodal sand;
//         Chladni plate figure (frequency selects the mode); film iridescence keyed to wave height
//  Rescue 2026-12-13: swirl centre and click ripples took the pointer without the generative y flip
//  A packing: A/C = final ACES display RGBA; exact temporal symmetry memory
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn fold(uv: vec2<f32>, symmetryOrder: f32) -> vec2<f32> {
    let radius = length(uv);
    let angle = atan2(uv.y, uv.x);
    let sector = 6.2831853 / max(symmetryOrder, 1.0);
    let foldedAngle = angle - sector * floor((angle + sector * 0.5) / sector);
    return vec2<f32>(cos(foldedAngle), sin(foldedAngle)) * radius;
}

fn sdPolygon(p: vec2<f32>, sides: f32) -> f32 {
    let a = atan2(p.y, p.x);
    let b = 6.2831853 / sides;
    let modA = a - b * floor((a + b * 0.5) / b);
    return length(p) * cos(modA);
}

fn sdCircle(p: vec2<f32>, r: f32) -> f32 {
    return length(p) - r;
}

fn getPalette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    return a + b * cos(6.28318 * (c * t + d));
}

fn applyChromaticAberration(distR: f32, distG: f32, distB: f32, density: f32) -> vec3<f32> {
    let safeDensity = max(density, 0.1);
    let plasmaR = exp(-abs(distR) * (20.0 / safeDensity));
    let plasmaG = exp(-abs(distG) * (20.0 / safeDensity));
    let plasmaB = exp(-abs(distB) * (20.0 / safeDensity));
    return vec3<f32>(plasmaR, plasmaG, plasmaB);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }

    let dims = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(global_id.xy);
    var uv = (fragCoord * 2.0 - dims) / min(dims.x, dims.y);

    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let rawMouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let hasSpring = arrayLength(&extraBuffer) >= 139u;
    var mouseUv = rawMouse;
    var mouseVelocity = vec2<f32>(0.0);
    var springInitialized = false;
    var springLastTime = u.config.x;
    if (hasSpring) {
        mouseUv = vec2<f32>(extraBuffer[133], extraBuffer[134]);
        mouseVelocity = vec2<f32>(extraBuffer[135], extraBuffer[136]);
        springInitialized = extraBuffer[137] > 0.5;
        springLastTime = extraBuffer[138];
    }
    if (!springInitialized) { mouseUv = rawMouse; mouseVelocity = vec2<f32>(0.0); }
    let springDt = select(0.016, clamp(u.config.x - springLastTime, 0.001, 0.05), springInitialized);
    let springOmega = 10.0;
    mouseVelocity += ((rawMouse - mouseUv) * springOmega * springOmega - mouseVelocity * 2.0 * springOmega) * springDt;
    mouseUv += mouseVelocity * springDt;
    if (global_id.x == 0u && global_id.y == 0u && hasSpring) {
        extraBuffer[133] = mouseUv.x; extraBuffer[134] = mouseUv.y;
        extraBuffer[135] = mouseVelocity.x; extraBuffer[136] = mouseVelocity.y;
        extraBuffer[137] = 1.0; extraBuffer[138] = u.config.x;
    }

    // Preserve integer kaleidoscope sectors; audio animates the nodes, not topology.
    let symmetryOrder = clamp(round(u.zoom_params.x), 1.0, 12.0);
    let plasmaDensity = u.zoom_params.y;
    let cymaticFreq = u.zoom_params.z * (1.0 + mids * 0.5);
    let swirlChaos = u.zoom_params.w;

    let t = u.config.x * 0.5;
    let audio = bass * 0.05;

    let mX = mouseUv.x * 2.0 - 1.0;
    // Generative input presents storage row 0 at the screen bottom; the pointer's y runs from the top.
    let mY = (1.0 - mouseUv.y) * 2.0 - 1.0;
    let mouse = vec2<f32>(mX, mY);

    let mDist = length(uv - mouse);
    let heldGain = select(1.0, 1.75, u.zoom_config.w > 0.5);
    let swirlStrength = exp(-mDist * 2.0) * swirlChaos * heldGain;
    let swirlAngle = swirlStrength * sin(t + mDist * 10.0);
    let s = sin(swirlAngle);
    let c = cos(swirlAngle);
    let rotMat = mat2x2<f32>(c, -s, s, c);
    let uvPlate = uv;   // the plate is rigid: it does not take the cursor swirl
    uv = rotMat * uv;

    let foldedUv = fold(uv, symmetryOrder);
    let radius = length(uv);
    let angle = atan2(uv.y, uv.x);
    let sector = 6.2831853 / symmetryOrder;
    let foldedAngle = angle - sector * floor((angle + sector * 0.5) / sector);

    var clickNode = 0.0;
    let uv01 = fragCoord / dims;
    let aspect = dims.x / dims.y;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = u.config.x - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let delta = (uv01 - vec2<f32>(ripple.x, 1.0 - ripple.y)) * vec2<f32>(aspect, 1.0);
            let r = length(delta);
            clickNode += sin((r - age * 0.28) * 90.0) * exp(-r * 3.0 - age * 1.7);
        }
    }
    clickNode = clamp(clickNode, -1.0, 1.0);

    // Idea 1 — three-band interference: a real Chladni plate rings at several
    // modes at once. Sum three audio-band-keyed radial waves instead of the
    // single sine, so their crossings form genuine nodal interference lines.
    let waveBass = sin(radius * cymaticFreq * 0.72 - t * 1.4 + bass * 4.0);
    let waveMids = sin(radius * cymaticFreq - t * 2.0 + audio * 5.0 + mids * 0.5 + clickNode);
    let waveTreble = sin(radius * cymaticFreq * 1.68 - t * 2.6 + treble * 6.0);
    let waveSum = (waveBass + waveMids + waveTreble) / 3.0;
    let wave = waveSum * cos(foldedAngle * symmetryOrder + t);

    // Idea 2 — standing-wave sand: fine speckle brightens only where all three
    // sources sit near zero together, i.e. a true shared node, not just one wave's.
    let nodeProximity = 1.0 - clamp(abs(waveBass) + abs(waveMids) + abs(waveTreble), 0.0, 1.0);
    let sandSpeckle = pow(nodeProximity, 6.0) * (0.5 + 0.5 * sin(radius * cymaticFreq * 9.0 + foldedAngle * 40.0));

    var d = sdPolygon(foldedUv, 6.0) - 0.4 - wave * 0.1;
    d = min(d, sdCircle(foldedUv - vec2<f32>(0.5, 0.0), 0.2 - wave * 0.05));
    d = d + sin(d * 10.0 - t * 3.0 + audio * 10.0 + treble * 2.0) * 0.02;

    let colorBase = getPalette(radius * 0.5 - t * 0.2 + audio);
    // Idea 8 — film iridescence: the film's thickness is the summed wave, so on the antinode bellies
    // the hue follows surface height: crests and troughs carry opposite hues.
    let filmColor = getPalette(radius * 0.5 - t * 0.2 + audio + waveSum * 0.34);

    let distR = d - 0.01 * plasmaDensity * (1.0 + bass * 0.3);
    let distG = d;
    let distB = d + 0.01 * plasmaDensity * (1.0 + treble * 0.3);

    let aberration = applyChromaticAberration(distR, distG, distB, plasmaDensity);
    var col = colorBase * aberration;

    col = col + vec3<f32>(1.0, 0.8, 0.9) * exp(-length(uv) * 5.0) * (0.5 + audio * 0.5 + treble * 0.2);
    // Idea: antinode bellies — brightest where the summed wave is fullest.
    let belly = smoothstep(0.72, 0.96, abs(waveSum));
    // ── Idea: belly evacuation — grains slide off the antinodes onto the nodes ──
    let settledSand = sandSpeckle * (1.0 - belly * 0.85);
    col += vec3<f32>(0.95, 0.92, 0.85) * settledSand * (0.6 + treble * 0.5);
    col += mix(colorBase, filmColor, 0.75) * belly * 0.4;
    // ── Idea: angular Chladni spokes — zeros of the fold's angular mode ──
    let spoke = 1.0 - smoothstep(0.0, 0.08, abs(cos(foldedAngle * symmetryOrder + t)));
    col += vec3<f32>(0.82, 0.90, 0.72) * spoke * (0.10 + nodeProximity * 0.45);
    // Idea: circular nodal rings — the bass wave's zero crossings, under the fold.
    let nodalRing = 1.0 - smoothstep(0.0, 0.07, abs(waveBass));
    col += vec3<f32>(0.72, 0.9, 1.0) * nodalRing * 0.22;

    // Temporal symmetry memory: previous frame burns into current
    let prev = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).rgb;
    let symMemory = mix(col, prev * 0.9, 0.06 + bass * 0.02);
    col = mix(col, symMemory, 0.5);

    // Depth-aware edge glow: read depth and modulate edge intensity
    let inputDepth = textureLoad(readDepthTexture, vec2<i32>(global_id.xy), 0).r;
    let relief = clamp(1.0 - abs(d) * 7.0, 0.0, 1.0);
    let edgeGlow = smoothstep(0.05, 0.0, abs(d)) * (0.65 + inputDepth * 0.25 + relief * 0.35);
    col += vec3<f32>(0.4, 0.7, 0.9) * edgeGlow * treble;

    // Idea 7 — Chladni plate figure. A square plate's nodal lines are P = 0 with
    // P = cos(n pi x) cos(m pi y) - cos(m pi x) cos(n pi y). Mirror-folding the sector keeps the
    // figure seamless across sector boundaries. The frequency slider (and the mids) pick the mode, with a
    // slow bounded wander so the plate retunes on its own; grains sit where |P| is small.
    let plateRadius = length(uvPlate);
    let plateAngle = atan2(uvPlate.y, uvPlate.x);
    let mirrorAngle = abs(plateAngle - sector * floor((plateAngle + sector * 0.5) / sector));
    let plateUv = vec2<f32>(cos(mirrorAngle), sin(mirrorAngle)) * plateRadius;
    let plateN = clamp(cymaticFreq * 0.26 + 0.8 * sin(t * 0.4), 0.8, 9.0);
    let plateM = plateN + 1.0;
    let pnx = cos(plateN * 3.14159265 * plateUv.x);
    let pny = cos(plateN * 3.14159265 * plateUv.y);
    let pmx = cos(plateM * 3.14159265 * plateUv.x);
    let pmy = cos(plateM * 3.14159265 * plateUv.y);
    let plate = pnx * pmy - pmx * pny;
    let plateEdge = abs(plate) / (0.6 * 3.14159265 * (plateN + plateM));
    let plateWidth = 0.007 * (1.0 + bass * 0.8);
    let plateLine = exp(-(plateEdge * plateEdge) / (plateWidth * plateWidth));
    let plateEnv = 1.0 - smoothstep(0.85, 1.2, plateRadius);
    col += mix(colorBase, vec3<f32>(1.0), 0.65) * plateLine * plateEnv * (0.2 + treble * 0.3);

    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(luma * 0.7 + 0.2 + bass * 0.05 + settledSand * 0.15 + spoke * 0.08, 0.0, 1.0);
    let finalColor = vec4<f32>(acesToneMap(col * 1.1), alpha);

    textureStore(writeTexture, vec2<i32>(global_id.xy), finalColor);
    textureStore(dataTextureA, global_id.xy, finalColor);

    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(relief, 0.0, 0.0, 0.0));
}
