// ═══════════════════════════════════════════════════════════════════
//  Cymatic Plasma-Mandalas
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba, chromatic-aberration,
//            temporal-symmetry-memory, audio-cymatic-frequency, depth-edge-glow
//  Complexity: High
//  Created: 2026-05-10
//  Upgraded: 2026-10-25, 2026-12-13, 2026-12-27
//  Ideas: three-band wave interference replacing the single-sine cymatic fake;
//         standing-wave sand speckle gathering at true zero-crossing nodes; antinode bellies; circular nodal rings;
//         angular Chladni spokes; belly evacuation of nodal sand;
//         Chladni plate figure (frequency selects the mode); film iridescence keyed to wave height;
//         hopping sand off the Chladni lines (music); mode beat with a neighbouring figure (music);
//         one raised angular spoke (click)
//  Default look: the 2026-12-27 ideas wait for sound or a click; at rest the picture is unchanged
//  Rescue 2026-12-13: swirl centre and click ripples took the pointer without the generative y flip
//  Rescue 2026-12-27: the pointer spring in extraBuffer is gone. The engine clears that buffer every frame, so
//         it never moved, and pixels that read it half written took the pointer at (0, 0)
//  A packing: A/C = final ACES display RGBA; exact temporal symmetry memory.
//             Alpha of texel (0, 0), never read as memory, = play while non-zero, as -(value + 2)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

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

// State texels: a value lives in the alpha of a row-0 texel of A as -(value + 2), only while it is
// non-zero. An alpha is never negative, so a plain alpha (or another shader's) reads back as 0.
fn stateAt(x: i32) -> f32 {
    let a = textureLoad(dataTextureC, vec2<i32>(x, 0), 0).a;
    return select(0.0, -a - 2.0, a < -0.5);
}

fn hash31(p: vec3<f32>) -> f32 {
    var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

// Chladni plate function and its gradient: x = P, yz = dP/dx, dP/dy.
fn chladni(p: vec2<f32>, n: f32, m: f32) -> vec3<f32> {
    let a = n * 3.14159265;
    let b = m * 3.14159265;
    let v = cos(a * p.x) * cos(b * p.y) - cos(b * p.x) * cos(a * p.y);
    let gx = b * sin(b * p.x) * cos(a * p.y) - a * sin(a * p.x) * cos(b * p.y);
    let gy = a * cos(b * p.x) * sin(a * p.y) - b * cos(a * p.x) * sin(b * p.y);
    return vec3<f32>(v, gx, gy);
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

    let mouseUv = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0));

    // Preserve integer kaleidoscope sectors; audio animates the nodes, not topology.
    let symmetryOrder = clamp(round(u.zoom_params.x), 1.0, 12.0);
    let plasmaDensity = u.zoom_params.y;
    let cymaticFreq = u.zoom_params.z * (1.0 + mids * 0.5);
    let swirlChaos = u.zoom_params.w;

    let t = u.config.x * 0.5;
    let audio = bass * 0.05;

    let mX = mouseUv.x * 2.0 - 1.0;
    let mY = mouseUv.y * 2.0 - 1.0;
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
    var ridgeLit = 0.0;
    var ridgeShade = 0.0;
    let uv01 = fragCoord / dims;
    let aspect = dims.x / dims.y;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = u.config.x - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let clickUv = genRippleUv(i);
            let delta = (uv01 - clickUv) * vec2<f32>(aspect, 1.0);
            let r = length(delta);
            clickNode += sin((r - age * 0.28) * 90.0) * exp(-r * 3.0 - age * 1.7);

            // Idea 11 — raised spoke. The click plucks the one angular spoke nearest to it: spokes are
            // the zeros of cos(angle * order + t), so each has an index that stays with it as the
            // figure turns. The spoke stands up as a lit ridge, rings a few times and settles.
            if (age < 1.9) {
                let clickT = ripple.z * 0.5;
                let clickSwirl = swirlChaos * sin(clickT);
                let cp = (clickUv * 2.0 - 1.0) * dims / min(dims.x, dims.y);
                let cq = mat2x2<f32>(cos(clickSwirl), -sin(clickSwirl), sin(clickSwirl), cos(clickSwirl)) * cp;
                let clickAngle = atan2(cq.y, cq.x + select(0.0, 1e-5, dot(cq, cq) < 1e-10));
                let plucked = round((clickAngle * symmetryOrder + clickT) / 3.14159265 - 0.5);
                let index = (angle * symmetryOrder + t) / 3.14159265 - 0.5 - plucked;
                let turns = 2.0 * symmetryOrder;
                let offset = index - turns * round(index / turns);
                let ds = offset * 3.14159265 / symmetryOrder * radius;   // arc length from the spoke
                let lift = exp(-age * 1.9) * (0.72 + 0.28 * cos(age * 13.0))
                         * smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(1.4, 1.9, age));
                let w = 0.012 + 0.012 * lift + radius * 0.014;
                let reach = smoothstep(0.1, 0.24, radius) * (1.0 - smoothstep(1.15, 1.6, radius))
                          * (1.0 - smoothstep(0.75, 0.98, abs(offset)));
                // Light comes from the upper left of the plate; the far flank and the plate behind it go dark.
                let facing = dot(vec2<f32>(-sin(angle), cos(angle)), vec2<f32>(-0.6, 0.8));
                let ridge = exp(-(ds * ds) / (w * w));
                let far = ds + sign(facing) * w * 2.1;
                ridgeLit = max(ridgeLit, ridge * (0.62 + 0.38 * clamp(facing * ds / w * 1.6, -1.0, 1.0)) * lift * reach);
                ridgeShade = max(ridgeShade, exp(-(far * far) / (w * w * 1.8)) * (0.35 + 0.65 * abs(facing)) * lift * reach);
            }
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

    // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
    let loud = clamp((bass + mids + treble) * 1.2, 0.0, 1.0);
    let playPrev = stateAt(0);
    let play = clamp(playPrev + clamp(loud - playPrev, -0.006, 0.03), 0.0, 1.0);
    var hopSand = 0.0;
    if (play > 0.0 && plateEnv > 0.0) {
        // Idea 10 — mode beat. Driven between two close resonances the plate rings in both. The
        // neighbouring figure swells and fades at the slow difference frequency, its lines sliding
        // through the first; where both share a node the line flares.
        let beat = 0.5 - 0.5 * cos(u.config.x * 1.15);
        let beatN = plateN + 0.62 - 0.34 * beat;
        let other = chladni(plateUv, beatN, beatN + 1.0);
        let otherEdge = abs(other.x) / (0.6 * 3.14159265 * (2.0 * beatN + 1.0));
        let otherWidth = 0.0085 + mids * 0.004;
        let otherLine = exp(-(otherEdge * otherEdge) / (otherWidth * otherWidth));
        let swell = beat * play * plateEnv;
        col += vec3<f32>(0.3, 0.62, 1.0) * otherLine * swell * (0.34 + mids * 0.4);
        col += vec3<f32>(1.0, 0.96, 0.88) * otherLine * plateLine * swell * 0.35;

        // Idea 9 — hopping sand. Grains resting on the Chladni lines are thrown off them: each hops on
        // its own arc to one side of its line, bright at the top, and lands back on the node.
        let pitch = 0.03;
        let px = 2.0 / min(dims.x, dims.y);
        let cell = floor(plateUv / pitch);
        var hopShade = 0.0;
        for (var gy = -1; gy <= 1; gy++) {
            for (var gx = -1; gx <= 1; gx++) {
                let id = cell + vec2<f32>(f32(gx), f32(gy));
                let h1 = hash31(vec3<f32>(id, 3.0));
                let h2 = hash31(vec3<f32>(id, 17.0));
                var home = (id + 0.2 + 0.6 * vec2<f32>(h1, h2)) * pitch;
                let field = chladni(home, plateN, plateM);
                let slope = max(length(field.yz), 0.5);
                let away = field.yz / slope;
                let offLine = field.x / slope;               // distance from the grain to its line
                if (abs(offLine) > pitch * 0.62) { continue; }
                home -= away * offLine;
                let beatClock = u.config.x * (1.25 + 0.9 * h1) + h2 * 7.0;
                let hop = floor(beatClock);
                let ph = beatClock - hop;
                let h3 = hash31(vec3<f32>(id, 31.0 + hop - 512.0 * floor(hop / 512.0)));
                let height = 4.0 * ph * (1.0 - ph) * (0.25 + 0.75 * h3) * clamp(0.3 + treble * 1.1 + bass * 0.3, 0.0, 1.0);
                let grain = home + away * select(-1.0, 1.0, h3 > 0.5) * height * 0.027;
                let size = max(0.0026 + 0.0022 * height, px * 0.75);
                let dg = plateUv - grain;
                let ds = plateUv - grain - vec2<f32>(0.4, -0.8) * height * 0.012;
                hopSand = max(hopSand, exp(-dot(dg, dg) / (size * size)) * (0.35 + 0.65 * height));
                hopShade = max(hopShade, exp(-dot(ds, ds) / (size * size * 1.7)) * height);
            }
        }
        hopSand *= play * plateEnv;
        col *= 1.0 - hopShade * play * plateEnv * 0.55;
        col += vec3<f32>(1.0, 0.93, 0.74) * hopSand * (1.1 + treble * 0.5);
    }
    // Idea 11 — the plucked spoke, over the plate.
    col *= 1.0 - ridgeShade * 0.8;
    col += (vec3<f32>(0.82, 0.90, 0.72) * 1.5 + colorBase * 0.6) * ridgeLit;
    col = min(col, vec3<f32>(16.0));

    let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let alpha = clamp(luma * 0.7 + 0.2 + bass * 0.05 + settledSand * 0.15 + spoke * 0.08 + hopSand * 0.1 + ridgeLit * 0.12, 0.0, 1.0);
    let finalColor = vec4<f32>(acesToneMap(col * 1.1), alpha);

    textureStore(writeTexture, vec2<i32>(global_id.xy), finalColor);
    let storedA = select(alpha, -(play + 2.0), play > 0.0 && global_id.x == 0u && global_id.y == 0u);
    textureStore(dataTextureA, global_id.xy, vec4<f32>(finalColor.rgb, storedA));

    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(relief, 0.0, 0.0, 0.0));
}
