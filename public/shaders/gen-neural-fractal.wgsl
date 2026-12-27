// ═══════════════════════════════════════════════════════════════════
//  Neural Fractal
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-14, 2026-10-19, 2026-12-14, 2026-12-27
//  Ideas: dendritic arborization stalk-trap with advancing growth cone; activation-saturation firing-rate glow; inhibitory surround ring that suppresses over-fired branch pockets; Hebbian potentiation memory that reinforces repeatedly active dendritic corridors through feedback; nodes of Ranvier with saltatory (node-hopping) conduction along the dendrite; axo-somatic synaptic boutons that flash after a synaptic delay; activation-layer tint (a dendrite takes the hue of the activation function of the layer that grew it: sigmoid warm, tanh cool, swish green, mixed rose); Golgi stain (a few neuron territories at a time take up the silver stain, dendrites and soma inked sepia-black against the pale field, a new few every ~14 s); backprop sweep (the error signal runs back through the layers, output to input, as a deep-indigo band over the branch order)
//  Second pass (2026-12-27; zero in silence with no click): myelin sheath (mids: the dendrite between two Ranvier nodes becomes a cream tube with dark thin walls); vesicle release
//       (treble, click: round vesicles cross from the bouton to soma 2 on staggered clocks); soma halo (bass: a faint ring opens round a firing soma); refractory wake (click: the tissue
//       behind the stimulus ring goes cool and quiet, and recovers from the middle outward)
//  A packing: ACES display RGBA in A
//  Rescue (2026-12-14): uv.y is +1 at the screen top (storage row 0 is the bottom) but the pointer and the click y are top-down, so the pointer's domain pull and the click's stimulus
//       ring sat at the mirror image of the pointer / click (the file's own comment says "screen-top = +Y/up", but no flip was done). Both are read at 1 - y now.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
const TAU_N: f32 = 6.28318530718;
// zoom_params: .x = Zoom Level, .y = Color Cycling, .z = Iteration Depth, .w = Mutation Factor

// --- Color Science: OkLab ---
fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(2.2));
}
fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    return pow(c, vec3<f32>(1.0 / 2.2));
}
fn linear_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let lms = mat3x3<f32>(
        vec3<f32>(0.8189330101, 0.3618667424, -0.1288597137),
        vec3<f32>(0.0329845436, 0.9293118715, 0.0361456387),
        vec3<f32>(0.0482003018, 0.2643662691, 0.6338517070)
    ) * c;
    let lms_ = sign(lms) * pow(abs(lms), vec3<f32>(1.0/3.0));
    return mat3x3<f32>(
        vec3<f32>(0.2104542553, 1.9779984951, 0.0259040371),
        vec3<f32>(0.7936177850, -2.4285922050, 0.7827717662),
        vec3<f32>(-0.0040720468, 0.4505937099, -0.8086757660)
    ) * lms_;
}
fn oklab_to_linear(c: vec3<f32>) -> vec3<f32> {
    let lms_ = mat3x3<f32>(
        vec3<f32>(1.0, 1.0, 1.0),
        vec3<f32>(0.3963377774, -0.1055613458, -0.0894841775),
        vec3<f32>(0.2158037573, -0.0638541728, -1.2914855480)
    ) * c;
    let lms = lms_ * lms_ * lms_;
    return mat3x3<f32>(
        vec3<f32>(1.2270138510, -0.5577992887, 0.2812561490),
        vec3<f32>(-0.0405801784, 1.1122568696, -0.0716766787),
        vec3<f32>(-0.0763812845, -0.4214819784, 1.5861632204)
    ) * lms;
}
fn oklab_mix(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    return oklab_to_linear(mix(linear_to_oklab(a), linear_to_oklab(b), t));
}

// --- Blackbody Color Temperature ---
fn blackbody(t: f32) -> vec3<f32> {
    var col = vec3<f32>(1.0);
    col.y = 0.3900815787690196 * log(t) - 0.6318414437886275;
    col.z = 0.5432067891101961 * log(t) - 1.1964741063266880;
    return clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
}

// --- Cosine Palette (Inigo Quilez) ---
fn cosinePalette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(6.28318 * (c * t + d));
}

// --- HDR Tone Mapping ---
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = vec3<f32>(2.51); let b = vec3<f32>(0.03);
    let c = vec3<f32>(2.43); let d = vec3<f32>(0.59);
    let e = vec3<f32>(0.14);
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// --- Fresnel Rim ---
fn fresnelRim(n: vec3<f32>, v: vec3<f32>, power: f32) -> f32 {
    return pow(1.0 + dot(n, v), power);
}

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

// Activation functions
fn sigmoid(x: f32) -> f32 { return 1.0 / (1.0 + exp(-x)); }
fn tanh_activation(x: f32) -> f32 { return tanh(x); }
fn relu(x: f32) -> f32 { return max(x, 0.0); }
fn swish(x: f32) -> f32 { return x * sigmoid(x); }

fn neuralLayer(z: vec2<f32>, c: vec2<f32>, activation: i32) -> vec2<f32> {
    var result: vec2<f32>;
    if (activation == 0) {
        result = vec2<f32>(sigmoid(z.x * z.x - z.y * z.y + c.x), sigmoid(2.0 * z.x * z.y + c.y));
    } else if (activation == 1) {
        result = vec2<f32>(tanh_activation(z.x * z.x - z.y * z.y + c.x), tanh_activation(2.0 * z.x * z.y + c.y));
    } else if (activation == 2) {
        result = vec2<f32>(swish(z.x * z.x - z.y * z.y + c.x), swish(2.0 * z.x * z.y + c.y));
    } else {
        result = vec2<f32>(sigmoid(z.x * z.x - z.y * z.y + c.x), tanh_activation(2.0 * z.x * z.y + c.y));
    }
    return result;
}

fn domainWarp(p: vec2<f32>, time: f32) -> vec2<f32> {
    let warp1 = vec2<f32>(sin(p.x * 3.0 + time * 0.5) * 0.1, cos(p.y * 3.0 + time * 0.3) * 0.1);
    let warp2 = vec2<f32>(sin(p.y * 5.0 - time * 0.4) * 0.05, cos(p.x * 5.0 + time * 0.6) * 0.05);
    return p + warp1 + warp2;
}

// Multi-trap coloring for richer detail
fn multiTrapColor(z: vec2<f32>, trap1: f32, trap2: f32, time: f32, bass: f32) -> vec3<f32> {
    let t1 = 1.0 - exp(-trap1 * 3.0);
    let t2 = 1.0 - exp(-trap2 * 2.0);
    let cp1 = cosinePalette(t1 + time * 0.05, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0,0.8,0.6), vec3<f32>(0.0,0.33,0.67));
    let cp2 = cosinePalette(t2 + time * 0.07, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(0.8,1.0,1.0), vec3<f32>(0.2,0.5,0.8));
    let bb1 = blackbody(mix(2000.0, 8000.0, t1));
    let bb2 = blackbody(mix(4000.0, 12000.0, t2));
    let col1 = oklab_mix(cp1, bb1, 0.4 + bass * 0.2);
    let col2 = oklab_mix(cp2, bb2, 0.3 + bass * 0.1);
    return oklab_mix(col1, col2, 0.5);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) { return; }
    let coord = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let t = u.config.x;
    let prevData = textureLoad(dataTextureC, coord, 0);
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    // Mouse Y-flip: screen-top = +Y/up (the pointer y is top-down, uv.y is up)
    let mouseX = genPointerUv().x;
    let mouseY = genPointerUv().y;
    let mouseHeld = clamp(u.zoom_config.w, 0.0, 1.0);
    let mouseDist = length(uv - vec2<f32>(mouseX, mouseY));
    let mouseInfluence = smoothstep(0.5, 0.0, mouseDist);

    let zoom = mix(0.5, 3.0, u.zoom_params.x);
    let colorSpeed = mix(0.1, 1.0, u.zoom_params.y);
    // Color Cycling: default (0.5 -> 0.55) reproduces the original palette drift rate
    let colorT = t * colorSpeed / 0.55;
    let iterations = i32(mix(30.0, 100.0, u.zoom_params.z));
    let mutation = mix(0.0, 0.5, u.zoom_params.w);
    let aspect = resolution.x / resolution.y;
    let zoomAnim = zoom * (1.0 + 0.2 * sin(t * 0.1));
    let scale = 2.5 / zoomAnim;
    let center = vec2<f32>(sin(t * 0.05) * 0.1, cos(t * 0.07) * 0.1);
    var p = (uv - 0.5) * vec2<f32>(scale * aspect, scale) + center;
    p = domainWarp(p, t);
    // Mouse warps the domain too (held = stronger pull)
    p += (uv - vec2<f32>(mouseX, mouseY)) * mouseInfluence * (0.3 + mouseHeld * 0.3);

    // Click ripples: stimulus waves that depolarize the local domain
    var stimulus = 0.0;
    // Idea 11: refractory wake — what the stimulus ring leaves behind it; longest at its edge, so it clears from the middle outward.
    var refractory = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = t - rp.z;
        if (age >= 0.0 && age < 5.0) {
            let wakeD = length((uv - genRippleUv(i)) * vec2<f32>(aspect, 1.0));
            let since = min(age, 3.0) - wakeD / 0.4;                               // seconds since the front passed here
            let rest = max(age - wakeD / 0.4, 0.0);
            refractory = max(refractory, smoothstep(0.08, 0.35, since) * exp(-rest * 0.75) * exp(-wakeD * 0.9) * (1.0 - smoothstep(3.4, 5.0, age)));
        }
        if (age >= 0.0 && age < 3.0) {
            let dv = (uv - genRippleUv(i)) * vec2<f32>(aspect, 1.0);
            let rd = length(dv);
            let front = age * 0.4;
            let ring = exp(-(rd - front) * (rd - front) * 180.0) * exp(-age * 1.4);
            p += dv / max(rd, 0.001) * ring * 0.06;
            stimulus += ring;
        }
    }
    stimulus = clamp(stimulus, 0.0, 2.0);

    let heldShift = (vec2<f32>(mouseX, mouseY) - 0.5) * mouseHeld * 0.15;
    let juliaC = vec2<f32>(sin(t * 0.1) * 0.5 + mutation * (1.0 + stimulus * 0.5) * sin(p.x * 10.0), cos(t * 0.08) * 0.5 + mutation * (1.0 + stimulus * 0.5) * cos(p.y * 10.0)) + heldShift;
    var z = p;
    var iter = 0;
    var trap1 = 1000.0;
    var trap2 = 1000.0;
    var sumZ = vec2<f32>(0.0);
    var minZ = vec2<f32>(1000.0);
    // Idea 1: dendritic stalk trap (distance to activation axes) + branch order
    var dendTrap = 1000.0;
    var dendIter = 0;
    // Ideas 5/6: what the trap minimum also knew — position along the stalk, distance to soma 2
    var dendAlong = 0.0;
    var dendSoma2 = 1000.0;
    // Ideas 9/10: where the orbit stood, relative to soma 2, at its closest pass (a flat chart of the tissue round that soma)
    var nearSoma2 = vec2<f32>(1000.0);
    // Idea 2: saturated activations = "fired" neurons
    var fireCount = 0.0;
    for (iter = 0; iter < iterations; iter++) {
        let activationType = (iter / 10) % 4;
        z = neuralLayer(z, juliaC, activationType);
        let d1 = length(z - vec2<f32>(0.5, 0.0));
        let d2 = length(z - vec2<f32>(-0.5, 0.0));
        nearSoma2 = select(nearSoma2, z - vec2<f32>(-0.5, 0.0), d2 < trap2);
        trap1 = min(trap1, d1);
        trap2 = min(trap2, d2);
        minZ = min(minZ, abs(z));
        sumZ = sumZ + z;
        let stalk = min(abs(z.x - 0.5), abs(z.y));
        if (stalk < dendTrap) {
            dendTrap = stalk; dendIter = iter;
            // along-stalk coordinate: z.y on the x=0.5 stalk, z.x on the y=0 stalk
            dendAlong = select(z.x, z.y, abs(z.x - 0.5) < abs(z.y));
            dendSoma2 = d2;
        }
        if (max(abs(z.x), abs(z.y)) > 0.9) { fireCount += 1.0; }
        if (length(z) > 10.0) { break; }
    }
    let iterRatio = f32(iter) / f32(iterations);

    // Multi-trap coloring with OkLab and Blackbody
    var col = multiTrapColor(z, trap1, trap2, colorT, bass);

    // Glow from orbit traps with Fresnel-like rim
    let glow1 = exp(-trap1 * 5.0) * 0.5;
    let glow2 = exp(-trap2 * 4.0) * 0.4;
    let rim = fresnelRim(normalize(vec3<f32>(uv - 0.5, 0.1)), vec3<f32>(0.0, 0.0, 1.0), 3.0);
    col += oklab_mix(vec3<f32>(0.4, 0.2, 0.6), blackbody(10000.0), 0.5) * (glow1 + glow2 * 0.5) * (1.0 + rim * 0.3) * (1.0 + bass * 0.4);

    // Structure from sum with cosine palette modulation
    let structure = length(sumZ) * 0.01;
    let structCol = cosinePalette(structure + colorT * 0.02, vec3<f32>(0.5), vec3<f32>(0.3), vec3<f32>(1.0,0.9,0.7), vec3<f32>(0.1,0.4,0.6));
    col = mix(col, col * (1.0 + structure) + structCol * (0.1 + mids * 0.1), 0.3);

    // Add detail from minZ
    let detail = length(minZ) * 2.0;
    col += oklab_mix(blackbody(3000.0), blackbody(7000.0), detail) * detail * 0.1;

    // Idea 1: dendritic arborization. Branches of order dendIter only exist once the
    // growth cone (an advancing iteration front) has passed them; trunk = warm, tips = cool.
    let growthFront = f32(iterations) * (0.55 + 0.45 * sin(t * 0.15)) + stimulus * 10.0 + mouseHeld * mouseInfluence * 20.0;
    let grown = smoothstep(growthFront, growthFront - 4.0, f32(dendIter));
    let branchOrder = f32(dendIter) / f32(iterations);
    let dendWidth = 60.0 / (1.0 + bass * 0.4);
    let dendrite = exp(-dendTrap * dendWidth) * grown * (1.0 - branchOrder * 0.6);
    let coneTip = exp(-abs(f32(dendIter) - growthFront) * 0.6) * exp(-dendTrap * dendWidth);
    let dendCol = oklab_mix(blackbody(2600.0), blackbody(11000.0), branchOrder);
    col += dendCol * dendrite * 0.35 + vec3<f32>(0.9, 0.95, 1.0) * coneTip * 0.3;

    // Idea 2: firing-rate glow. Fraction of iterations with a saturated activation
    // (|output| > 0.9) marks "firing" neurons; they flicker with treble-driven spike trains.
    let fireRate = fireCount / max(f32(iter), 1.0);
    let firing = smoothstep(0.4, 0.85, fireRate);
    let spikeTrain = pow(0.5 + 0.5 * sin(t * (5.0 + treble * 9.0) + trap1 * 25.0 + trap2 * 13.0), 6.0);
    let fireGlow = firing * (0.08 + spikeTrain * (0.15 + treble * 0.35) + stimulus * 0.2) * (1.0 - 0.85 * refractory);
    col += oklab_mix(vec3<f32>(0.2, 0.8, 1.0), vec3<f32>(1.0, 0.3, 0.8), spikeTrain) * fireGlow;
    // IDEA 3: inhibitory surround suppresses branch pockets around over-active loci.
    let inhibOff = (dendTrap - 0.08) * 22.0;
    let inhibitoryRing = exp(-inhibOff * inhibOff) * smoothstep(0.2, 0.8, fireRate);
    col = col * (1.0 - inhibitoryRing * 0.22) + vec3<f32>(0.15, 0.42, 1.0) * inhibitoryRing * 0.09;
    // ── Idea 5: nodes of Ranvier / saltatory conduction ──
    // Beads at fixed spacing along the stalk coordinate recorded at the trap minimum;
    // myelin dims the sheath between nodes, and the impulse lights one node at a time
    // (the node index is quantised, so the light hops node to node instead of gliding).
    let nodeCoord = dendAlong * 7.0 + f32(dendIter) * 0.37;
    let nodeIdx = floor(nodeCoord);
    let nodeOff = fract(nodeCoord) - 0.5;
    let nodeBead = exp(-nodeOff * nodeOff * 60.0);
    let hop = 0.5 + 0.5 * cos(TAU_N * (nodeIdx * 0.125 - t * (0.6 + treble * 0.8)));
    let hopLit = hop * hop * hop * hop * hop * hop * hop * hop;
    col *= 1.0 - dendrite * (1.0 - nodeBead) * 0.18;
    let ranvier = dendrite * nodeBead * (0.12 + hopLit * (0.55 + stimulus * 0.3));
    col += oklab_mix(blackbody(3200.0), vec3<f32>(0.75, 0.95, 1.0), hopLit) * ranvier;

    // ── Idea 6: axo-somatic synaptic boutons with synaptic delay ──
    // Where a dendrite (at its trap minimum) also lies on soma 2's orbit trap, it ends in a
    // bouton; the bouton releases on the same spike train as Idea 2, lagged by a fixed delay.
    let bouton = exp(-dendSoma2 * 9.0) * exp(-dendTrap * dendWidth * 0.35) * grown;
    let delayed = 0.5 + 0.5 * sin(t * (5.0 + treble * 9.0) + trap1 * 25.0 + trap2 * 13.0 - 1.4);
    let release = delayed * delayed * delayed * delayed;
    col += vec3<f32>(1.0, 0.55, 0.85) * bouton * (0.06 + release * (0.35 + mids * 0.25));

    // IDEA 5 — activation-layer tint: the activation function changes every 10 iterations, so the layer that grew a dendrite is (dendIter / 10) % 4; the dendrite takes
    // that function's hue (sigmoid warm, tanh cool, swish green, the sigmoid / tanh mix rose).
    let layerIdx = (dendIter / 10) % 4;
    let layerTint = select(select(select(vec3<f32>(1.0, 0.72, 0.38), vec3<f32>(0.42, 0.62, 1.0), layerIdx == 1), vec3<f32>(0.45, 0.95, 0.55), layerIdx == 2), vec3<f32>(1.0, 0.45, 0.75), layerIdx == 3);
    col = mix(col, col * layerTint * 1.15, clamp(dendrite * 0.9, 0.0, 0.55));

    // IDEA 7 — backprop sweep: the error signal runs back through the layers (output to input) at a constant rate; pixels whose branch order lies under the moving front
    // take a deep indigo flash, strongest on the dendrites.
    let backFront = mix(0.75, 0.05, fract(t * 0.11));            // the populated range of branch orders (5th to 95th percentile is 0.05 to 0.7)
    let backD = (branchOrder - backFront) / 0.09;
    let backBand = exp(-backD * backD);
    col = mix(col, col * vec3<f32>(0.4, 0.34, 1.0), backBand * clamp(dendrite * 1.5 + 0.3, 0.0, 0.95));

    // IDEA 4: Hebbian potentiation from exact C feedback: repeatedly active paths persist.
    let hebbian = clamp(firing * 0.7 + dendrite * 0.6, 0.0, 1.0);
    col = mix(col, max(col, prevData.rgb * 0.96), 0.16 * hebbian);

    // ── Second pass (2026-12-27): stains and thin outlines, because light alone does not show on the pale field ──
    let bassOn = bass / (bass + 0.3);
    let midsOn = mids / (mids + 0.25);
    let trebleOn = treble / (treble + 0.2);

    // IDEA 8 — myelin sheath: between two Ranvier nodes the dendrite is a wrapped tube, cream along the middle with dark thin walls, open at the nodes; a soft highlight slides along it.
    let wrapped = (1.0 - smoothstep(0.35, 0.75, nodeBead)) * grown * midsOn;
    let wallD = (dendTrap - 0.017) / 0.0045;
    let wall = exp(-wallD * wallD) * wrapped;
    let core = (1.0 - smoothstep(0.006, 0.015, dendTrap)) * wrapped;
    let slide = 0.5 + 0.5 * cos(TAU_N * (nodeOff - t * 0.35));
    col = mix(col, col * vec3<f32>(0.42, 0.34, 0.40), wall * 0.85);
    col = mix(col, vec3<f32>(1.15, 1.02, 0.78) * (0.85 + 0.5 * slide * slide * slide), core * 0.6);

    // IDEA 9 — vesicle release: round vesicles leave the bouton, cross the cleft and fade as they fuse on soma 2; five lanes on staggered clocks, more of them after a click.
    let quanta = min(trebleOn + stimulus, 1.0);
    if (quanta > 0.0 && trap2 < 0.6) {
        for (var v: i32 = 0; v < 5; v = v + 1) {
            let fv = f32(v);
            let clock = fract(t * 0.42 + fv * 0.618);
            let bearing = fv * TAU_N / 5.0 + 0.4 * sin(fv * 2.3 + floor(t * 0.42 + fv * 0.618) * 1.7);
            let at = vec2<f32>(cos(bearing), sin(bearing)) * mix(0.33, 0.06, clock * clock * (3.0 - 2.0 * clock));
            let vd = length(nearSoma2 - at) / 0.030;
            let there = smoothstep(0.0, 0.12, clock) * (1.0 - smoothstep(0.8, 1.0, clock)) * quanta;
            col = mix(col, vec3<f32>(0.50, 0.14, 0.42), exp(-(vd - 1.0) * (vd - 1.0) * 12.0) * there * 0.75);
            col = mix(col, vec3<f32>(1.15, 0.72, 0.95), (1.0 - smoothstep(0.5, 0.9, vd)) * there * 0.8);
        }
    }

    // IDEA 10 — soma halo: when the branch at soma 2 fires, a faint ring opens round it, light inside and a little darker outside.
    let somaR = trap2;
    let beat = fract(t * 0.55);
    let haloR = mix(0.06, 0.27, beat);
    let haloIn = (somaR - haloR) / 0.022;
    let haloOut = (somaR - haloR - 0.045) / 0.026;
    let haloAmt = bassOn * smoothstep(0.0, 0.15, beat) * (1.0 - beat) * (0.45 + 0.55 * firing) * (1.0 - 0.8 * refractory);
    col = mix(col, col * vec3<f32>(0.40, 0.46, 0.80), min(exp(-haloOut * haloOut) * haloAmt * 1.3, 0.8));
    col = mix(col, vec3<f32>(0.80, 1.35, 1.45), min(exp(-haloIn * haloIn) * haloAmt * 1.3, 0.8));

    // IDEA 11 — refractory wake: the tissue behind the stimulus ring is quiet for a while, cooler and dimmer.
    col = mix(col, col * vec3<f32>(0.42, 0.50, 0.66), refractory);

    // IDEA 6 — Golgi stain: a few neuron territories (soft discs over a 2.2-per-unit grid) take up the silver stain, their dendrites and soma go sepia-black against the pale
    // field. The stained few change every 14 s, crossfaded; after the Hebbian step so the memory cannot lift the ink.
    let terrP = p * 2.2;
    let terrD = length(fract(terrP) - vec2<f32>(0.5));
    let terr = 1.0 - smoothstep(0.22, 0.46, terrD);
    let terrCell = floor(terrP);
    let epoch = floor(t / 14.0);
    let pickA = step(hash21(terrCell + vec2<f32>(epoch, epoch * 1.7)), 0.3);
    let pickB = step(hash21(terrCell + vec2<f32>(epoch + 1.0, (epoch + 1.0) * 1.7)), 0.3);
    let golgi = mix(pickA, pickB, smoothstep(0.78, 1.0, fract(t / 14.0))) * terr * clamp(dendrite * 2.2 + glow1 * 0.8, 0.0, 1.0);
    col = mix(col, vec3<f32>(0.10, 0.06, 0.03), golgi * 0.92);

    // Vignette
    let vignette = 1.0 - length(uv - 0.5) * 0.8;
    col *= vignette;

    // HDR tone mapping with audio boost
    col = acesToneMap(clamp(col, vec3<f32>(0.0), vec3<f32>(64.0)) * (1.0 + bass * 0.3));

    // Alpha = neural activation density: orbit-trap glow + dendrite coverage + firing
    let alpha = clamp(0.12 + (glow1 + glow2) * 0.6 + dendrite * 0.5 + ranvier * 0.3 + bouton * 0.2 + fireGlow * 0.6 + hebbian * 0.18 + (1.0 - iterRatio) * 0.1, 0.0, 1.0) * clamp(vignette + 0.3, 0.0, 1.0);
    let finalColor = vec4<f32>(col, clamp(alpha, 0.0, 1.0));
    let depth = clamp(1.0 - iterRatio * 0.8 - dendrite * 0.1, 0.0, 1.0);
    textureStore(writeTexture, coord, finalColor);
    textureStore(dataTextureA, coord, finalColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
