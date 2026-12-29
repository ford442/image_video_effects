// ═══════════════════════════════════════════════════════════════════
//  Alpha Watercolor Wetness
//  Category: artistic
//  Features: mouse-driven, paint, wetness, audio-bleed, depth-paper, pigment-settle, temporal, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-12-29
//  Ideas: cockling warp; salt bloom on leaving water; paper tooth pins pigment in grain valleys; photo-luma glaze transmission through dried washes
//  Ideas (2026-12-29): wicking along paper fibres; tide line at the dried rim; cauliflower where a clean drop lands in a damp wash
//  A packing: raw pigment.rgb + water.a
// ═══════════════════════════════════════════════════════════════════
//  RGBA Channels:
//    R = Pigment red concentration
//    G = Pigment green concentration
//    B = Pigment blue concentration
//    A = Water level (0.0 = bone dry, 1.0 = soaking wet)
//  Why f32: Water level gradients drive capillary flow via partial
//  derivatives. 8-bit would create stair-step flow artifacts and
//  prevent smooth wet-to-dry transitions.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let a = mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), w.x);
    let b = mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), w.x);
    return mix(a, b, w.y);
}

// Paper tooth: value noise at grain size, 0 = valley, 1 = ridge
fn paperTooth(uv: vec2<f32>, res: vec2<f32>) -> f32 {
    return valueNoise(uv * res * 0.35);
}

// How fast water creeps through the paper here: quick along a fibre, almost stopped between them
fn fibreRate(p: vec2<i32>) -> f32 {
    let px = vec2<f32>(p);
    let fibre = valueNoise(px * vec2<f32>(0.11, 0.08)) * 0.65 + valueNoise(px * 0.33 + 31.0) * 0.35;
    return 0.004 + 0.105 * smoothstep(0.38, 0.62, fibre);
}

// Water crossing from a neighbour into this pixel (negative = leaving). The rate grows with how wet
// the pair is, which keeps the front sharp; the slower of the two fibres decides, so nothing is lost.
fn wickFlux(waterHere: f32, waterThere: f32, rateHere: f32, there: vec2<i32>) -> f32 {
    let wet = min(0.5 * (waterHere + waterThere), 1.0);
    return min(rateHere, fibreRate(there)) * wet * (waterThere - waterHere);
}

fn pigmentLoad(p: vec3<f32>) -> f32 {
    return max(p.r, max(p.g, p.b));
}

// Mean pigment on the four diagonals at distance s
fn loadAround(c: vec2<i32>, s: i32, res: vec2<f32>) -> f32 {
    return 0.25 * (pigmentLoad(loadC(c + vec2<i32>(s, s), res).rgb) + pigmentLoad(loadC(c + vec2<i32>(-s, s), res).rgb)
                 + pigmentLoad(loadC(c + vec2<i32>(s, -s), res).rgb) + pigmentLoad(loadC(c + vec2<i32>(-s, -s), res).rgb));
}

fn loadC(p: vec2<i32>, res: vec2<f32>) -> vec4<f32> {
    let hi = vec2<i32>(res) - vec2<i32>(1);
    return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), hi), 0);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let grainUV = vec2<f32>(gid.xy) / res;
    let aspectVec = vec2<f32>(res.x / max(res.y, 1.0), 1.0);
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let time = u.config.x;

    // Read previous state
    let prevState = loadC(coord, res);
    var pigment = prevState.rgb;
    var water = prevState.a;

    // Seed on first frame
    if (time < 0.1) {
        pigment = vec3<f32>(0.0);
        water = 0.0;
        // Pre-wet some areas
        let n = fract(sin(dot(grainUV, vec2<f32>(12.9898, 78.233))) * 43758.5453);
        if (n > 0.95) {
            water = 0.6;
            pigment = vec3<f32>(0.3, 0.5, 0.8);
        }
    }

    water = clamp(water, 0.0, 2.0);
    pigment = clamp(pigment, vec3<f32>(0.0), vec3<f32>(2.0));

    // === WATER GRADIENTS ===
    let left = loadC(coord + vec2<i32>(-1, 0), res);
    let right = loadC(coord + vec2<i32>(1, 0), res);
    let down = loadC(coord + vec2<i32>(0, -1), res);
    let up = loadC(coord + vec2<i32>(0, 1), res);

    let waterGradX = (right.a - left.a) * 0.5;
    let waterGradY = (up.a - down.a) * 0.5;
    // Capillary flow runs from wet to dry; gravity adds a slow run down the page
    let waterFlow = vec2<f32>(-waterGradX, -waterGradY + 0.005);

    // ── Idea 3 (2026-12-29): cauliflower ──
    // A click drops clean water. Its front shoves pigment outward and stalls in a crinkled line.
    // The push joins the pigment advection below, so it only acts where the paper is wet.
    var dropWater = 0.0;
    var push = vec2<f32>(0.0);
    var rinse = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let rDelta = (uv - ripple.xy) * aspectVec;
        let rDist = length(rDelta);
        let age = time - ripple.z;
        if (age >= 0.0 && age < 1.0 && rDist < 0.05) {
            dropWater += smoothstep(0.05, 0.0, rDist) * max(0.0, 1.0 - age) * 0.3;
        }
        if (age >= 0.0 && age < 2.5 && rDist < 0.16) {
            let crinkleP = uv * aspectVec;
            let crinkle = valueNoise(crinkleP * 52.0) * 0.6 + valueNoise(crinkleP * 130.0 + 7.0) * 0.4;
            let speed = exp(-1.8 * age) * (1.0 - smoothstep(2.0, 2.5, age));
            let front = (0.02 + 0.095 * (1.0 - exp(-1.8 * age))) * (0.62 + 0.76 * crinkle);
            let inside = 1.0 - smoothstep(front * 0.75, front, rDist);
            push += rDelta / max(rDist, 0.0001) / aspectVec * inside * speed * 0.009;
            rinse = max(rinse, inside * speed);
        }
    }

    // === PIGMENT ADVECTION ===
    // Pigment flows with water (only where wet). flowStrength is saved param w.
    let dt = mix(0.25, 0.85, u.zoom_params.w);
    let flowStrength = water * dt;
    var hop = waterFlow * flowStrength;
    hop *= min(1.0, 0.012 / max(length(hop), 0.0001));
    let advectUV = clamp(uv - hop - push, vec2<f32>(0.0), vec2<f32>(1.0));
    let advP = vec2<i32>(clamp(floor(advectUV * res), vec2<f32>(0.0), res - 1.0));
    let advected = loadC(advP, res);

    // Mix advected pigment with current. Dry paper has none to give.
    let carried = min(water * 0.3 + rinse * min(water * 4.0, 1.0) * 0.6, 0.9) * smoothstep(0.0, 0.05, advected.a);
    pigment = mix(pigment, advected.rgb, carried);
    pigment *= 1.0 - 0.13 * rinse * min(water * 4.0, 1.0);

    // ── Idea 1 (2026-12-29): wicking ──
    // Water creeps into drier paper along the fibres and brings its pigment with it
    let wetNear = max(water, max(max(left.a, right.a), max(down.a, up.a)));
    if (wetNear > 0.002) {
        let rate = fibreRate(coord);
        let flux = vec4<f32>(wickFlux(water, left.a, rate, coord + vec2<i32>(-1, 0)),
                             wickFlux(water, right.a, rate, coord + vec2<i32>(1, 0)),
                             wickFlux(water, down.a, rate, coord + vec2<i32>(0, -1)),
                             wickFlux(water, up.a, rate, coord + vec2<i32>(0, 1)));
        // The same exchange a few texels out, so the reach does not shrink on a large canvas
        let s = max(2, i32(round(res.y / 260.0)));
        let farL = loadC(coord + vec2<i32>(-s, 0), res);
        let farR = loadC(coord + vec2<i32>(s, 0), res);
        let farD = loadC(coord + vec2<i32>(0, -s), res);
        let farU = loadC(coord + vec2<i32>(0, s), res);
        let farFlux = vec4<f32>(wickFlux(water, farL.a, rate, coord + vec2<i32>(-s, 0)),
                                wickFlux(water, farR.a, rate, coord + vec2<i32>(s, 0)),
                                wickFlux(water, farD.a, rate, coord + vec2<i32>(0, -s)),
                                wickFlux(water, farU.a, rate, coord + vec2<i32>(0, s)));
        let inNear = max(flux, vec4<f32>(0.0));
        let inFar = max(farFlux, vec4<f32>(0.0));
        let arriving = dot(inNear + inFar, vec4<f32>(1.0));
        let arrivingPigment = left.rgb * inNear.x + right.rgb * inNear.y + down.rgb * inNear.z + up.rgb * inNear.w
                            + farL.rgb * inFar.x + farR.rgb * inFar.y + farD.rgb * inFar.z + farU.rgb * inFar.w;
        pigment = (pigment * water + arrivingPigment) / max(water + arriving, 0.00001);
        water = max(water + dot(flux + farFlux, vec4<f32>(1.0)), 0.0);
    }

    // Pigment diffusion (faster when wet)
    // Idea 3 — paper tooth: ridges shed pigment, valleys hold it (diffusion scaled by grain)
    let tooth = paperTooth(grainUV, res);
    // Only wet paper lets pigment move, on both sides of the step; a dry wash is set
    let pigmentDiffusion = (0.02 + water * 0.05) * mix(1.35, 0.55, tooth) * smoothstep(0.0, 0.08, water);
    let wetSides = smoothstep(vec4<f32>(0.0), vec4<f32>(0.05), vec4<f32>(left.a, right.a, down.a, up.a));
    let lapPigment = (left.rgb - pigment) * wetSides.x + (right.rgb - pigment) * wetSides.y
                   + (down.rgb - pigment) * wetSides.z + (up.rgb - pigment) * wetSides.w;
    pigment += lapPigment * pigmentDiffusion;

    // === PARAMETERS ===
    let dryRate = mix(0.001, 0.02, u.zoom_params.x);
    let pigmentDeposit = u.zoom_params.y;
    let waterCap = 1.0 + u.zoom_params.z;

    // === WATER DRYING ===
    water *= (1.0 - dryRate);

    // === MOUSE WATER DROPS ===
    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;
    let mouseDist = length((uv - mousePos) * aspectVec);
    let mouseWater = smoothstep(0.06, 0.0, mouseDist) * mouseDown;
    water += mouseWater * 0.4;

    // Mouse also deposits pigment if moving (simplified: just deposits on click)
    let mousePigment = mouseWater * pigmentDeposit;
    let brushHue = fract(time * 0.03 + mousePos.x * 2.0);
    let h6 = brushHue * 6.0;
    let c = 1.0;
    let x = c * (1.0 - abs(h6 - floor(h6 / 2.0) * 2.0 - 1.0));
    var brushColor: vec3<f32>;
    if (h6 < 1.0) { brushColor = vec3(c, x, 0.0); }
    else if (h6 < 2.0) { brushColor = vec3(x, c, 0.0); }
    else if (h6 < 3.0) { brushColor = vec3(0.0, c, x); }
    else if (h6 < 4.0) { brushColor = vec3(0.0, x, c); }
    else if (h6 < 5.0) { brushColor = vec3(x, 0.0, c); }
    else { brushColor = vec3(c, 0.0, x); }
    pigment = mix(pigment, brushColor, mousePigment * 0.5);

    // === RIPPLE WATER DROPS ===
    water += dropWater;

    water = clamp(water, 0.0, waterCap);
    pigment = clamp(pigment, vec3<f32>(0.0), vec3<f32>(1.0));

    // === STORE STATE ===
    textureStore(dataTextureA, coord, vec4<f32>(pigment, water));

    // === VISUALIZATION - Visual Flourish ===
    // Idea 1 — cockling: wet paper buckles the photo UVs
    let waterLap = left.a + right.a + down.a + up.a - 4.0 * water;
    let cockleUV = clamp(uv + vec2<f32>(waterLap, -waterLap) * 0.012, vec2<f32>(0.0), vec2<f32>(1.0));
    let photo = textureSampleLevel(readTexture, u_sampler, cockleUV, 0.0);

    // Paper texture (shows through where dry)
    let paperColor = vec3<f32>(0.96, 0.94, 0.90);
    let wetnessVis = smoothstep(0.0, 0.2, water);
    // Idea 4 — glaze transmission: the photo's luma shows through the pigment layer
    let photoLuma = dot(photo.rgb, vec3<f32>(0.299, 0.587, 0.114));
    // Pigment is an amount of paint: (0,0,0) is none, not black. Thin paint keeps its hue.
    let load = pigmentLoad(pigment);
    let tint = pigment / sqrt(max(load, 0.2));
    let glazed = tint * mix(0.55, 1.1, photoLuma) * mix(vec3<f32>(1.0), photo.rgb * 1.2 + vec3<f32>(0.1), 0.25);
    let dryLook = mix(paperColor * photo.rgb, glazed, 0.2);
    let wetLook = mix(paperColor * photo.rgb * 0.68, glazed, smoothstep(0.0, 0.5, load));
    var displayColor = mix(dryLook, wetLook, wetnessVis);
    // cold-press tooth reads through the dry paper (side-lit relief), vanishes under water
    let toothLit = paperTooth(grainUV + vec2<f32>(0.0015, 0.0015), res);
    displayColor *= 1.0 + (tooth - toothLit) * 2.2 * (1.0 - wetnessVis * 0.8);
    // pigment settles into grain valleys as the wash dries
    let dryness = 1.0 - smoothstep(0.0, 0.5, water);
    displayColor *= 1.0 - (1.0 - tooth) * dryness * clamp(dot(pigment, vec3<f32>(0.33)) * 1.5, 0.0, 1.0) * 0.22;

    // Dark edge effect (pigment concentrates at wet boundary)
    let waterEdge = abs(waterGradX) + abs(waterGradY);
    let edgeDarken = smoothstep(0.02, 0.1, waterEdge) * smoothstep(0.5, 0.0, water);
    displayColor *= 1.0 - edgeDarken * 0.2;

    // ── Idea 2 (2026-12-29): tide line ──
    // Drying is fastest at the rim, so pigment collects there and sets as a hard outline
    var rim = 0.0;
    if (load > 0.03) {
        let rimStep = max(1, i32(round(res.y / 210.0)));
        let nearLoad = loadAround(coord, rimStep, res);
        let wideLoad = loadAround(coord, rimStep * 4, res);
        rim = max(smoothstep(0.03, 0.2, load - nearLoad), 0.7 * smoothstep(0.08, 0.32, load - wideLoad));
    }
    let tideInk = photo.rgb * mix(vec3<f32>(0.16), tint * 0.55, 0.7);
    displayColor = mix(displayColor, tideInk, rim * mix(0.8, 0.4, wetnessVis));

    // === Richer atmospheric effects ===
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    // Mids create beautiful backruns / blooms when very wet
    let backrun = pow(smoothstep(0.6, 1.0, water), 2.0) * mids * 0.25;
    displayColor = mix(displayColor, vec3<f32>(0.85, 0.9, 0.95), backrun);

    // Treble adds granulation / pigment clumping (classic watercolor texture)
    let granulation = hash12(vec2<f32>(gid.xy)) * treble * 0.15 * (1.0 - water * 0.5);
    displayColor *= (1.0 - granulation);

    // Bass adds subtle atmospheric haze when the paper is soaking
    let haze = smoothstep(0.4, 1.0, water) * bass * 0.12;
    displayColor = mix(displayColor, vec3<f32>(0.7, 0.75, 0.8), haze);

    // Bloom from wetness (enhanced)
    displayColor += vec3<f32>(0.12, 0.18, 0.22) * smoothstep(0.3, 1.0, water) * 0.12;

    // Idea 2 — salt bloom where water is leaving
    // Measured against the drying rate itself: a fixed threshold was never reached
    let leaving = clamp((prevState.a - water) / max(prevState.a * dryRate, 0.00001), 0.0, 1.0);
    let saltP = uv * aspectVec * 130.0;
    let saltSeed = hash12(floor(saltP) * 7.31 + vec2<f32>(17.0, 9.0));
    let crystal = 1.0 - smoothstep(0.15, 0.5, length(fract(saltP) - 0.5));
    let damp = smoothstep(0.02, 0.1, water) * (1.0 - smoothstep(0.35, 0.8, water));
    let salt = leaving * step(0.92, saltSeed) * crystal * damp * smoothstep(0.1, 0.4, load);
    displayColor = mix(displayColor, vec3<f32>(0.97, 0.96, 0.93), salt * 0.4);

    displayColor = acesToneMap(clamp(displayColor, vec3<f32>(0.0), vec3<f32>(1.0)));

    textureStore(writeTexture, coord, vec4<f32>(displayColor, clamp(water * 0.5 + wetnessVis * 0.3 + photo.a * 0.15, 0.0, 1.0)));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
