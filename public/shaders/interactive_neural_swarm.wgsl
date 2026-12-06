// ═══════════════════════════════════════════════════════════════════════════════
//  interactive_neural_swarm.wgsl - Neural Network Swarm Visualization (Batch 18)
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-19, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: myelinated axons with saltatory node hops; synaptic bouton arrival flare;
//         dendritic spines breathing with activation; synaptic summation on the
//         receiving soma with Dale's-principle inhibitory neurons; refractory wake
//         behind the saltatory spike; axon growth cones with filopodia reaching
//         across gaps just too wide to wire; back-propagating action potential
//         running out the dendritic spines after an excitatory arrival;
//         astrocyte calcium waves through the glial background; calcium-indicator
//         (GCaMP) afterglow read back from C
//  A packing: ACES display RGB + max activation in A.a (C rgb read as display colour for the afterglow)
//  Rescue 2026-11-30: alpha and depth took the frame-wide peak activation, so
//       empty background was about half opaque and its depth was pulled forward.
//
//  Role: Interactivist
//  Techniques:
//    - Agent-based neural swarm (particles = neurons, hash-placed topology)
//    - Curl of smooth value noise (bounded divergence-free drift, per neuron)
//    - O(N^2) proximity connection weights with dynamic modulation
//    - Signal propagation: traveling pulses along axons + click wavefronts
//    - Pointer attractor (stateless: the engine clears extraBuffer[133..] per frame)
//    - Honest audio: bass = global energy, per-neuron FFT bins = activation
//    - Honest depth from neuron proximity / signal strength (never constant)
//
//  Audio map (read-only):
//    plasmaBuffer[0].x            = bass -> global activation energy
//    extraBuffer[7 + (i%8)*12]    = per-neuron FFT bin -> per-neuron activation
//
//  Engine uniform truth: config = [time, rippleCount, resW, resH]
//    zoom_config = [time, mouseX, mouseY, mouseDown] (w is a BUTTON, not audio)
//    mouseY / ripple y are 0 at the screen top = the HIGHEST storage row here
//
//  Target: 4.8★ rating
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const MAX_NEURONS: i32 = 40;
const CONNECTION_RADIUS: f32 = 0.15;
const TAU: f32 = 6.28318530718;
const MYELIN_NODES: f32 = 6.0;     // [idea 1] nodes of Ranvier per axon
const SPINE_COUNT: i32 = 5;        // [idea 3] dendritic spines per soma

const INHIBITORY_SHARE: f32 = 0.2; // [idea 4] Dale's principle: ~1 neuron in 5
const GROW_RADIUS: f32 = 0.22;     // [idea 6] farthest partner a growth cone senses
const BAP_SPAN: f32 = 0.45;        // [idea 7] spike-cycle share the back-spike lasts

// Per-invocation cache: positions are reused by every pair, and each soma
// collects the spikes arriving from lower-indexed afferents before it is drawn.
var<private> nPos: array<vec2<f32>, 40>;
var<private> nPsp: array<f32, 40>;
var<private> nBap: array<f32, 40>; // [idea 7] freshest excitatory arrival, 1 -> 0

fn hash2(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn smoothFalloff(d: f32, radius: f32) -> f32 {
    let x = d / radius;
    let k = max(1.0 - x * x, 0.0);
    return k * k; // same curve as pow(k, 2.0), much cheaper
}

// Divergence-free curl of smooth value noise (analytic gradient): organic flow
// without sinks/sources. HEAD differenced the raw white-noise hash, so every
// frame threw each neuron to an unrelated place, mostly off screen.
fn curlNoise2(p: vec2<f32>) -> vec2<f32> {
    let i = floor(p);
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);
    let ds = 6.0 * f * (1.0 - f);
    let a = hash2(i);
    let b = hash2(i + vec2<f32>(1.0, 0.0));
    let c = hash2(i + vec2<f32>(0.0, 1.0));
    let d = hash2(i + vec2<f32>(1.0, 1.0));
    let k = a - b - c + d;
    let grad = ds * vec2<f32>((b - a) + k * s.y, (c - a) + k * s.x);
    return vec2<f32>(grad.y, -grad.x);
}

// Generate neuron positions — hash placement preserved VERBATIM (topology
// emerges from these exact constants; do not retune).
fn getNeuronPos(i: i32, time: f32, mousePos: vec2<f32>) -> vec2<f32> {
    let fi = f32(i);
    let hash1 = hash2(vec2<f32>(fi * 1.618, fi * 2.718));
    let hash2v = hash2(vec2<f32>(fi * 3.142, fi * 1.414));

    let baseX = hash1 * 0.8 + 0.1;
    let baseY = hash2v * 0.8 + 0.1;

    // Curl-noise drift replaces the old sin/cos wobble: each neuron rides a
    // divergence-free flow sampled at ITS OWN base position (not per-pixel).
    let flowP = vec2<f32>(baseX, baseY) * 3.0 + vec2<f32>(time * 0.07, -time * 0.05);
    let drift = curlNoise2(flowP) * 0.03;

    // Mouse attraction (neurons cluster near the pointer)
    let toMouse = mousePos - vec2<f32>(baseX, baseY);
    let attraction = toMouse * 0.2 * smoothstep(0.5, 0.0, length(toMouse));

    return vec2<f32>(baseX, baseY) + drift + attraction;
}

// Connection weight — O(N^2) pairing preserved VERBATIM from the original.
fn connectionStrength(p1: vec2<f32>, p2: vec2<f32>, time: f32) -> f32 {
    let dist = length(p1 - p2);
    if (dist > CONNECTION_RADIUS || dist < 0.001) {
        return 0.0;
    }
    let baseStrength = 1.0 - dist / CONNECTION_RADIUS;
    let modulation = sin(time * 2.0 + dist * 20.0) * 0.3 + 0.7;
    return baseStrength * modulation;
}

// Expanding stimulus ring from the attractor (speed is slider-driven)
fn signalWave(uv: vec2<f32>, source: vec2<f32>, time: f32, speed: f32) -> f32 {
    let dist = length(uv - source);
    let wave = sin(dist * 30.0 - time * speed * 5.0);
    let envelope = smoothstep(0.4, 0.0, dist) * smoothstep(0.0, 0.05, dist);
    return wave * envelope;
}

// Distance to segment a->b, returns (distance, h along segment)
fn segDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return vec2<f32>(length(pa - ba * h), h);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Half-maximum at radius/3, zero past ~2.3 radii (HEAD's half-maximum sat at
// radius/10, which drew each soma about one pixel wide).
fn glow(uv: vec2<f32>, center: vec2<f32>, intensity: f32, radius: f32) -> f32 {
    let d = uv - center;
    let g = 1.0 / (1.0 + dot(d, d) * 9.0 / (radius * radius));
    return intensity * max(g - 0.02, 0.0) / 0.98;
}

// Neon HSV ramp driven by activation level
fn activationColor(activation: f32, baseHue: f32) -> vec3<f32> {
    let hue = baseHue + activation * 0.2;
    let sat = min(0.8 + activation * 0.2, 1.0); // > 1 made channels negative
    let val = 0.5 + activation * 0.5;
    let c = val * sat;
    let x = c * (1.0 - abs(fract(hue * 6.0) * 2.0 - 1.0));
    let m = val - c;
    var rgb: vec3<f32>;
    if (hue < 1.0 / 6.0) {
        rgb = vec3<f32>(c, x, 0.0);
    } else if (hue < 2.0 / 6.0) {
        rgb = vec3<f32>(x, c, 0.0);
    } else if (hue < 3.0 / 6.0) {
        rgb = vec3<f32>(0.0, c, x);
    } else if (hue < 4.0 / 6.0) {
        rgb = vec3<f32>(0.0, x, c);
    } else if (hue < 5.0 / 6.0) {
        rgb = vec3<f32>(x, 0.0, c);
    } else {
        rgb = vec3<f32>(c, 0.0, x);
    }
    return rgb + m;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    let coord = vec2<i32>(global_id.xy);

    if (f32(coord.x) >= resolution.x || f32(coord.y) >= resolution.y) {
        return;
    }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let time = u.config.x;
    // Pixel distances are measured in height units so somas and rings are round.
    // Topology (positions, connection radius) stays in uv, as before.
    let asp = vec2<f32>(resolution.x / resolution.y, 1.0);
    let q = uv * asp;

    // ── Sliders (saved-preset contract: zoom_params.x/y/z/w) ──────────────
    let connectionThreshold = u.zoom_params.x;        // param1: visibility gate
    let signalSpeed = 0.5 + u.zoom_params.y * 2.0;    // param2: 0.5..2.5 pulse rate
    let glowRadius = 0.02 + u.zoom_params.z * 0.03;   // param3: 0.02..0.05 soma size
    let networkDensity = u.zoom_params.w;             // param4: gates neuron count

    // ── Honest audio (plasmaBuffer FFT, not the mouse button) ─────────────
    let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
    let clickPulse = u.zoom_config.w;                 // mouse-DOWN: stimulus only
    // Generative output is presented bottom-up (storage row 0 is the bottom of
    // the screen) while pointer and click y are 0 at the top: flip them.
    let mousePos = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);

    // Network Density is honest now: it gates the ACTIVE neuron count (20..40),
    // not just downstream brightness.
    let activeNeurons = i32(mix(20.0, f32(MAX_NEURONS), networkDensity));

    for (var i: i32 = 0; i < activeNeurons; i = i + 1) {
        nPos[i] = getNeuronPos(i, time, mousePos);
    }

    var color = vec3<f32>(0.02, 0.02, 0.04);
    // Widest on-axon feature: node halos, or the bouton flare's whole support
    let axonReach = max(0.012, glowRadius * 1.42);

    // Ambient neural mist: faint hash dither so the void never reads flat
    let mist = hash2(floor(uv * 24.0) + vec2<f32>(floor(time * 0.5)));
    color += vec3<f32>(0.010, 0.014, 0.030) * mist * (0.6 + bass * 0.4);

    // ── Click signal wavefronts (ripples carry (x, y, startTime, _)) ──────
    // Each click emits an expanding activation ring that propagates through
    // the connection web: it lights pixels AND boosts neuron/web activity.
    let rippleCount = min(u32(u.config.y), 50u);
    var rippleWave = 0.0;
    for (var ri: u32 = 0u; ri < rippleCount; ri = ri + 1u) {
        let rp = u.ripples[ri];
        let age = time - rp.z;
        if (age > 0.0 && age < 4.0) {
            let dist = length(q - vec2<f32>(rp.x, 1.0 - rp.y) * asp);
            let front = age * 0.65;
            let off = (dist - front) * 18.0;
            rippleWave += exp(-off * off) * exp(-age * 1.6);
        }
    }

    // Attractor stimulus ring: louder with bass, sharper while the button is held
    let mouseSignal = signalWave(q, mousePos * asp, time, signalSpeed);
    color += vec3<f32>(0.3, 0.6, 1.0) * abs(mouseSignal) * (0.25 + bass * 0.4 + clickPulse * 0.5);
    color += vec3<f32>(0.5, 0.9, 1.0) * rippleWave * 0.8;

    // proximityField accumulates neuron proximity + signal strength per pixel;
    // it is the honest input for the depth write below.
    var proximityField = 0.0;
    var maxActivation = 0.0;   // frame-wide peak, stored in A.a
    var localActivation = 0.0; // activation of the somas that cover THIS pixel

    for (var i: i32 = 0; i < activeNeurons; i = i + 1) {
        let pos = nPos[i];
        let qp = pos * asp;
        let neuronGlow = glow(q, qp, 1.0, glowRadius);

        // Per-neuron activation: attractor proximity + bass energy + own FFT bin
        let bin = clamp(extraBuffer[7u + (u32(i) % 8u) * 12u], 0.0, 1.0);
        let toMouse = length(pos - mousePos);
        let baseActivation = smoothstep(0.3, 0.0, toMouse);
        let activation = baseActivation + bass * 0.5 + bin * 0.4 + rippleWave * 0.3;
        maxActivation = max(maxActivation, activation);

        // Soma glow + activation halo ring (radius breathes with activation)
        let neuronColor = activationColor(activation, f32(i) / f32(MAX_NEURONS));
        let somaDist = length(q - qp);
        localActivation = max(localActivation, activation * neuronGlow);
        let halo = smoothFalloff(somaDist, glowRadius * 4.0 * (1.0 + activation)) * 0.15 * activation;
        color += neuronColor * neuronGlow * (0.5 + activation);
        color += neuronColor * halo;
        proximityField += neuronGlow * (0.5 + activation) + halo;

        // [idea 3] Dendritic spines: short tapered spokes at hashed angles that
        // reach further as the neuron activates (dendrites "listening").
        let spineLen = glowRadius * (2.2 + activation * 1.6);
        let bap = nBap[i];
        if (somaDist < spineLen + 0.006) {
            let spineSeed = hash2(vec2<f32>(f32(i) * 7.31, 2.9)) * TAU;
            for (var k: i32 = 0; k < SPINE_COUNT; k = k + 1) {
                let a = spineSeed + f32(k) * TAU / f32(SPINE_COUNT) + sin(time * 0.7 + f32(k) * 1.9 + f32(i)) * 0.25;
                let tip = qp + vec2<f32>(cos(a), sin(a)) * spineLen;
                let sd = segDist(q, qp, tip);
                let width = mix(0.0026, 0.0006, sd.y);
                let spine = smoothstep(width, 0.0, sd.x) * smoothstep(0.25, 0.45, sd.y);
                color += neuronColor * spine * (0.25 + activation * 0.35);
                proximityField += spine * 0.2;

                // ── Idea 7: back-propagating action potential. Once an
                // excitatory spike has landed, the soma fires back into its
                // own dendrites: a streak in the cell's own hue runs out along
                // each spine, shrinking and fading with distance (real bAPs
                // decay). Branches conduct at slightly different delays.
                if (bap > 0.0) {
                    let lag = fract(f32(k) * 0.618 + f32(i) * 0.37);
                    let prog = (1.0 - bap) * 1.35 - lag * 0.35;
                    if (prog > 0.0 && prog < 1.0) {
                        let s = mix(0.28, 1.02, prog);
                        let d = sd.y - s;                       // + ahead of the front
                        let tail = max(1.0 + d * 2.7, 0.0);
                        let shape = select(tail * tail, smoothstep(0.07, 0.0, d), d > 0.0);
                        let decay = 1.2 - s;                    // ~0.9 near soma, ~0.2 at tip
                        let girth = 0.0024 + 0.0056 * decay;
                        let hot = smoothstep(girth, 0.0, sd.x) * shape * decay
                                * smoothstep(0.16, 0.34, sd.y)
                                * smoothstep(0.0, 0.12, prog);
                        color += mix(neuronColor, vec3<f32>(1.0), 0.18) * hot * 2.2;
                        proximityField += hot * 0.3;
                    }
                }
            }
        }

        // ── Idea 4: synaptic summation. Spikes landing now from this soma's
        // afferents add up (inhibitory ones subtract). Net excitation throws a
        // membrane ring that widens as it decays; net inhibition hyperpolarises
        // the soma: it dims inside a cool halo.
        let psp = nPsp[i];
        if (abs(psp) > 0.001 && somaDist < glowRadius * 2.4) {
            let amp = clamp(abs(psp) * 1.8, 0.0, 1.5);
            let ringR = glowRadius * (0.45 + 0.7 * (1.0 - clamp(abs(psp), 0.0, 1.0)));
            let ring = smoothstep(0.005, 0.0, abs(somaDist - ringR));
            if (psp > 0.0) {
                color += mix(neuronColor, vec3<f32>(1.0, 0.97, 0.85), 0.7) * (ring + neuronGlow) * amp;
                proximityField += ring * amp * 0.5;
            } else {
                color *= 1.0 - clamp(amp, 0.0, 0.75) * smoothstep(ringR, ringR * 0.4, somaDist);
                color += vec3<f32>(0.15, 0.3, 1.0) * ring * amp;
            }
        }

        let inhibitory = hash2(vec2<f32>(f32(i) * 5.17, 9.3)) < INHIBITORY_SHARE;
        let synapseSign = select(1.0, -1.0, inhibitory);

        var growJ = -1;
        var growBest = GROW_RADIUS * GROW_RADIUS;
        var growNext = GROW_RADIUS * GROW_RADIUS;
        var growWired = false;

        // Draw connections to nearby neurons (O(N^2) pairing preserved)
        for (var j: i32 = i + 1; j < activeNeurons; j = j + 1) {
            let pos2 = nPos[j];
            let strength = connectionStrength(pos, pos2, time);

            // [idea 6] remember the nearest partner (and the runner-up, so a
            // change of partner can fade) and whether it is already wired.
            let sep = pos2 - pos;
            let gap2 = dot(sep, sep);
            if (gap2 < growBest) {
                growNext = growBest;
                growBest = gap2;
                growJ = j;
                growWired = strength > connectionThreshold * 0.5;
            } else {
                growNext = min(growNext, gap2);
            }

            if (strength > connectionThreshold * 0.5) {
                // Spike timing is a property of the pair, not of the pixel.
                let hopPhase = fract(time * signalSpeed * 0.45 + hash2(vec2<f32>(f32(i), f32(j))));
                let hopIdx = floor(hopPhase * (MYELIN_NODES + 1.0));
                let arrival = select(0.0, 1.0, hopIdx >= MYELIN_NODES) * (1.0 - fract(hopPhase * (MYELIN_NODES + 1.0)));
                nPsp[j] += synapseSign * arrival * strength;
                // [idea 7] time since that arrival, for excitatory synapses only
                let since = fract(hopPhase - MYELIN_NODES / (MYELIN_NODES + 1.0));
                if (!inhibitory && since < BAP_SPAN) {
                    nBap[j] = max(nBap[j], 1.0 - since / BAP_SPAN);
                }

                // Distance to the axon segment
                let qp2 = pos2 * asp;
                let seg = segDist(q, qp, qp2);
                let h = seg.y;
                let dist = seg.x;
                if (dist > axonReach) { continue; }
                let ba = qp2 - qp;

                let connectionGlow = smoothstep(0.005, 0.0, dist) * strength;

                // Action potential traveling along the axon; click wavefronts
                // passing through the web amplify it (signal propagation).
                // Gated to the axon: without it every pulse striped the screen.
                let alongLine = h;
                let signal = sin(alongLine * 10.0 - time * signalSpeed * 3.0 + f32(i));
                let webBoost = 1.0 + rippleWave * 1.5;
                let signalGlow = smoothstep(0.1, 0.0, abs(signal - alongLine)) * smoothstep(0.007, 0.0, dist) * strength * webBoost;

                let connectionColor = mix(
                    vec3<f32>(0.3, 0.5, 0.8),
                    vec3<f32>(0.8, 0.3, 0.6),
                    clamp(activation, 0.0, 1.0)
                );

                color += connectionColor * connectionGlow * 0.3;
                color += vec3<f32>(1.0, 0.9, 0.7) * signalGlow * 0.5 * (0.5 + bass);
                proximityField += (connectionGlow + signalGlow) * 0.5;

                // [idea 1] Myelin sheath: beads at the nodes of Ranvier. The
                // spike hops node to node (saltatory conduction) rather than
                // gliding: hopPhase advances continuously, the lit node steps.
                let nodeIdx = round(h * MYELIN_NODES);
                let nodePos = qp + ba * (nodeIdx / MYELIN_NODES);
                let nodeD = length(q - nodePos);
                let nodeBead = smoothstep(0.0045, 0.0, nodeD) * strength;
                let hopLit = select(0.0, 1.0, nodeIdx == hopIdx) * webBoost;
                color += connectionColor * nodeBead * 0.35;
                color += vec3<f32>(1.0, 0.95, 0.8) * smoothstep(0.009, 0.0, nodeD) * hopLit * strength * (0.6 + bass * 0.5);

                // ── Idea 5: refractory wake. The two nodes the spike has just
                // left are still recovering (cool, fading), which is why a
                // saltatory impulse can only run one way.
                let behind = (hopIdx - nodeIdx + MYELIN_NODES + 1.0) % (MYELIN_NODES + 1.0);
                let refractory = select(0.0, 1.0, behind == 1.0) + select(0.0, 0.45, behind == 2.0);
                color += vec3<f32>(0.22, 0.12, 1.0) * smoothstep(0.011, 0.002, nodeD) * refractory * strength * 0.9;

                // [idea 2] Synaptic bouton: terminal knob just short of the
                // receiving soma that flares as the spike reaches the last node.
                // Inhibitory terminals (idea 4) are cyan.
                let boutonPos = qp + ba * 0.9;
                let boutonD = length(q - boutonPos);
                let bouton = smoothstep(0.006, 0.0, boutonD) * strength;
                let flare = glow(q, boutonPos, arrival * strength, glowRadius * 0.6);
                let terminalCol = select(mix(connectionColor, vec3<f32>(1.0, 0.85, 0.95), 0.5),
                                         vec3<f32>(0.1, 0.95, 0.85), inhibitory);
                color += terminalCol * (bouton * 0.4 + flare * 0.9);
                proximityField += nodeBead * 0.3 + hopLit * nodeBead + flare * 0.5;
            }
        }

        // ── Idea 6: growth cones. A soma whose nearest partner is still just
        // out of wiring reach sends a wavy neurite toward it and gets one back,
        // each tipped with a fan of filopodia. The reach grows as the gap
        // closes and the two tips meet about where the axon above takes over.
        if (growJ >= 0 && !growWired) {
            let gap = sqrt(growBest);
            let meet = CONNECTION_RADIUS * (1.0 - connectionThreshold * 0.5 / 0.7);
            let swap = smoothstep(0.0, 0.015, sqrt(min(growNext, GROW_RADIUS * GROW_RADIUS)) - gap);
            let grow = smoothstep(GROW_RADIUS, meet, gap) * swap;
            if (grow > 0.12) {
                let qp2 = nPos[growJ] * asp;
                let seg = segDist(q, qp, qp2);
                if (seg.x < 0.034) {
                    let ba = qp2 - qp;
                    let len = max(length(ba), 1e-4);
                    let axis = ba / len;
                    let nrm = vec2<f32>(axis.y, -axis.x);
                    let seed = f32(i) * 1.7 + f32(growJ) * 2.3;
                    let reach = 0.5 * grow;
                    let fromJ = seg.y > 0.5;
                    // Distance along the neurite from its own soma, 0..0.5
                    let own = select(seg.y, 1.0 - seg.y, fromJ);
                    let wig = sin(seg.y * len * 95.0 + seed + time * 1.3) * 0.006 * sin(seg.y * PI);
                    let across = abs(dot(q - qp, nrm) - wig);
                    // Unclamped position: nothing sticks out behind either soma.
                    let along = dot(q - qp, ba) / (len * len);
                    let onSpan = select(0.0, 1.0, along >= 0.0 && along <= 1.0);
                    let shaft = smoothstep(mix(0.0055, 0.0027, own * 2.0), 0.0, across)
                              * smoothstep(reach, reach - 0.04, own) * onSpan;
                    let tipH = select(reach, 1.0 - reach, fromJ);
                    let tipWig = sin(tipH * len * 95.0 + seed + time * 1.3) * 0.006 * sin(tipH * PI);
                    let tipPos = qp + ba * tipH + nrm * tipWig;
                    let tipD = length(q - tipPos);
                    var cone = 0.0;
                    if (tipD < 0.03) {
                        // Each side draws its own tip, so the halo fades out at
                        // the midline instead of being cut there.
                        let halo = smoothFalloff(tipD, 0.029) * smoothstep(0.0, 0.02, abs(seg.y - 0.5) * len);
                        cone = smoothstep(0.0075, 0.0, tipD) + 0.28 * halo;
                        let heading = axis * select(1.0, -1.0, fromJ);
                        for (var k: i32 = -1; k <= 1; k = k + 1) {
                            let fa = f32(k) * 0.8 + sin(time * 2.6 + seed + f32(k) * 2.1 + select(0.0, 3.0, fromJ)) * 0.35;
                            let c = cos(fa);
                            let sn = sin(fa);
                            let fdir = vec2<f32>(heading.x * c - heading.y * sn, heading.x * sn + heading.y * c);
                            let fd = segDist(q, tipPos, tipPos + fdir * 0.021);
                            cone = max(cone, smoothstep(mix(0.0032, 0.0012, fd.y), 0.0, fd.x) * 0.8);
                        }
                    }
                    let ownCol = select(neuronColor, activationColor(0.5, f32(growJ) / f32(MAX_NEURONS)), fromJ);
                    // Newly sprouted cones fade in so none sits bright on a soma.
                    let vigor = (0.45 + 0.55 * grow) * swap * smoothstep(0.12, 0.45, grow);
                    color += mix(ownCol, vec3<f32>(0.45, 0.75, 0.7), 0.35) * shaft * vigor * 0.6;
                    color += mix(ownCol, vec3<f32>(0.75, 1.0, 0.8), 0.65) * cone * vigor * 0.9;
                    proximityField += (shaft * 0.3 + cone * 0.45) * vigor;
                }
            }
        }
    }

    // Global network pulse (breathing), scaled by density so sparse nets rest
    let networkPulse = sin(time * 0.5) * 0.5 + 0.5;
    color *= 1.0 + networkPulse * networkDensity * 0.3;

    // ── Idea 8: astrocyte calcium waves. Glia sit between the neurons; every
    // ~6 s each of four hashed astrocytes releases a slow teal Ca2+ wave that
    // creeps outward through the background mist (faint, wide, never a ring
    // shock). Bass widens the wavefront.
    var glia = 0.0;
    for (var g: i32 = 0; g < 4; g = g + 1) {
        let gs = hash2(vec2<f32>(f32(g) * 7.3, 19.1));
        let gp = vec2<f32>(0.15 + 0.7 * gs, 0.15 + 0.7 * hash2(vec2<f32>(f32(g) * 3.7, 5.9))) * asp;
        let gage = fract(time / 6.0 + gs);
        let gr = gage * 0.55;
        let gw = 0.05 + bass * 0.03;
        let gd = (length(q - gp) - gr) / gw;
        glia += exp(-gd * gd) * (1.0 - gage) * smoothstep(0.0, 0.08, gage);
    }
    color += vec3<f32>(0.03, 0.12, 0.11) * glia;

    // Tone mapping (ACES on display) + vignette
    color = acesToneMap(max(color, vec3<f32>(0.0)) * 0.9);
    color *= 1.0 - length(uv - 0.5) * 0.3;

    // ── Idea 9: calcium-indicator afterglow (GCaMP imaging). C is last frame's
    // display colour (exact load). Only what was BRIGHTER last frame than now
    // survives (a spike that hopped on, a soma that drifted), decaying 0.9 per
    // frame and re-tinted toward indicator green: the slow fluorescence of
    // calcium imaging behind the fast electrical spikes. Output never exceeds
    // max(prev, now); zero C is a no-op.
    let prevC = textureLoad(dataTextureC, coord, 0).rgb;
    let excess = max(prevC - color, vec3<f32>(0.0));
    let exL = max(excess.r, max(excess.g, excess.b));
    let gcamp = mix(excess, vec3<f32>(0.25, 1.0, 0.45) * exL, 0.35);
    color = color + clamp(gcamp, vec3<f32>(0.0), vec3<f32>(1.0)) * 0.88 * smoothstep(0.04, 0.15, exL);

    // ── Honest depth: derived from neuron proximity / signal strength ─────
    // Active somas, axons and wavefronts push TOWARD the camera (lower depth)
    // instead of the old constant 0.0 write that clobbered the layer chain.
    let inDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    // Rescue (2026-11-30): the frame-wide maxActivation was added here, giving
    // empty background about half opacity and pulling its depth forward.
    let signalField = clamp(proximityField * 0.6 + localActivation * 0.4 + rippleWave * 0.3, 0.0, 1.0);
    let depth = mix(inDepth, 0.15 + (1.0 - signalField) * 0.55, clamp(signalField * 2.0, 0.0, 1.0));

    // Semantic alpha: network coverage (somas, axons, spines, wavefronts)
    // Visible light is coverage too (the stimulus ring owns no proximity field);
    // the dark field and its mist stay below the 0.05 floor.
    let seen = clamp((max(color.r, max(color.g, color.b)) - 0.05) * 1.3, 0.0, 1.0);
    let alpha = clamp(0.15 + max(signalField, seen) * 0.85, 0.0, 1.0);
    textureStore(writeTexture, coord, vec4<f32>(color, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

    // dataTextureA: color + activation/field stats for downstream layers
    textureStore(dataTextureA, coord, vec4<f32>(color, maxActivation));
}
