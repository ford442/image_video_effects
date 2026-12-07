// ═══════════════════════════════════════════════════════════════════
//  mouse-neural-dreamscape
//  Category: interactive-mouse
//  Features: mouse-driven, network, generative, audio-reactive
//  Complexity: High
//  Chunks From: chunk-library.md (hash12, palette)
//  Created: 2026-04-18
//  By: Agent 2C
// ═══════════════════════════════════════════════════════════════════
//  A grid of virtual neurons activates based on mouse proximity.
//  Connections pulse between nearby activated cells. Click ripples
//  send activation waves propagating through the neural network.
//  Alpha channel stores neuron activation level.
//
//  Upgraded: 2026-11-09, 2026-12-06, 2026-12-07
//  Ideas: impulse packets running along the synapses (source = more active cell); Hebbian trace (A.g keeps lit wires); saltatory nodes; refractory wake; dendritic twigs off the soma; afterhyperpolarization tint on the wake
//  A packing: raw sim state — A = (activation, connection memory, 0, 0); C.r / C.g read back as exactly that
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash12 (from gen_grid.wgsl) ═══
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// ═══ CHUNK: palette (from gen-xeno-botanical-synth-flora.wgsl) ═══
fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
  return a + b * cos(6.28318 * (c * t + d));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;

  let networkDensity = mix(8.0, 40.0, u.zoom_params.x);
  let activationRadius = mix(0.05, 0.3, u.zoom_params.y);
  let pulseSpeed = mix(1.0, 5.0, u.zoom_params.z);
  let synapseStrength = u.zoom_params.w;

  let mousePos = u.zoom_config.yz;
  let mouseDown = u.zoom_config.w;

  // Neuron grid coordinates
  let neuronUV = uv * networkDensity;
  let neuronId = floor(neuronUV);
  let neuronFrac = fract(neuronUV);

  // Neuron center in UV space
  let neuronCenter = (neuronId + 0.5) / networkDensity;

  // Distance from pixel to neuron center
  let toNeuron = (uv - neuronCenter) * vec2<f32>(aspect, 1.0);
  let distToNeuron = length(toNeuron);

  // Base activation from mouse proximity
  let mouseToNeuron = length((neuronCenter - mousePos) * vec2<f32>(aspect, 1.0));
  var activation = smoothstep(activationRadius, 0.0, mouseToNeuron);
  let selfMouseAct = activation;   // pointer-only activation: decides the impulse direction on each wire

  // Mouse down boosts activation
  activation = activation * (1.0 + mouseDown * 2.0);

  // Ripple activation waves
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let elapsed = time - ripple.z;
    if (elapsed > 0.0 && elapsed < 3.0) {
      let rippleToNeuron = length((neuronCenter - ripple.xy) * vec2<f32>(aspect, 1.0));
      let wave = sin(rippleToNeuron * 20.0 - elapsed * pulseSpeed * 5.0);
      let waveEnvelope = smoothstep(activationRadius * 3.0, 0.0, rippleToNeuron) * exp(-elapsed * 0.8);
      activation = activation + waveEnvelope * max(wave, 0.0) * 0.5;
    }
  }

  // Decay from previous state (exact load: C holds raw activation, never filtered)
  let prevState = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let prevActivation = prevState.r;
  activation = max(activation, prevActivation * 0.95);
  activation = clamp(activation, 0.0, 2.0);

  // Synapse connections: check neighboring neurons
  var connectionGlow = 0.0;
  var connectionBase = 0.0;   // HEAD's glow, without the packets (what the Hebbian trace remembers)
  var packetCore = 0.0;
  var refractory = 0.0;
  for (var dx: i32 = -1; dx <= 1; dx = dx + 1) {
    for (var dy: i32 = -1; dy <= 1; dy = dy + 1) {
      if (dx == 0 && dy == 0) { continue; }
      let neighborId = neuronId + vec2<f32>(f32(dx), f32(dy));
      let neighborCenter = (neighborId + 0.5) / networkDensity;
      let neighborAct = smoothstep(activationRadius, 0.0, length((neighborCenter - mousePos) * vec2<f32>(aspect, 1.0)));

      // Connection line from this pixel to neighbor
      let lineDir = neighborCenter - neuronCenter;
      let lineLen = length(lineDir * vec2<f32>(aspect, 1.0));
      let lineDirNorm = select(vec2<f32>(0.0), normalize(lineDir), lineLen > 0.001);

      let toPixel = uv - neuronCenter;
      let projection = dot(toPixel, lineDirNorm);
      let perpDist = length(toPixel - lineDirNorm * projection);

      let onLine = step(0.0, projection) * step(projection, lineLen) * smoothstep(0.003, 0.0, perpDist);
      let lineEnergy = onLine * activation * neighborAct * synapseStrength * 2.0;
      connectionBase = connectionBase + lineEnergy;

      // ── Idea 1: impulse packets on the synapse ──
      // A real synapse carries directed impulses. The more pointer-active end
      // is the source (tie → fixed axis order, so both cells that draw the
      // wire agree); s runs 0→1 from source to target and is continuous across
      // the cell boundary. The packet rides Pulse Speed and is phase-seeded
      // per wire so the network does not pulse in unison. It only brightens
      // wires that are already lit (same lineEnergy gate as HEAD).
      let isSource = (selfMouseAct > neighborAct) || (selfMouseAct == neighborAct && (f32(dx) * 1.0 + f32(dy) * 0.37) > 0.0);
      let tAlong = clamp(projection / max(lineLen, 0.001), 0.0, 1.0);
      let sAlong = select(1.0 - tAlong, tAlong, isSource);
      let srcId = select(neighborId, neuronId, isSource);
      let dirKey = select(-vec2<f32>(f32(dx), f32(dy)), vec2<f32>(f32(dx), f32(dy)), isSource);
      let wireSeed = hash12(srcId * 0.1 + dirKey * 0.37 + 31.0);
      // Pulse Speed used to scale absolute time, so a nudge at long uptime
      // jumped every packet. The clock is the old default rate (0.4 * 0.3).
      // The slider offsets phase and tightens the packet.
      let packetPos = fract(time * 0.12 + wireSeed + (pulseSpeed - 0.4) * 0.22);
      let packetD = (sAlong - packetPos) * 7.0 * mix(0.65, 1.55, pulseSpeed);
      let packet = exp(-packetD * packetD) * smoothstep(0.0, 0.1, packetPos) * smoothstep(1.0, 0.9, packetPos);
      // ── Idea 3: saltatory nodes ─────────────────────────────────────
      // A myelinated wire flares at the nodes and stays dim between them.
      // The continuous packet above is unchanged. Synapse Strength sets
      // how many nodes sit on the wire.
      let nodes = mix(3.0, 8.0, synapseStrength);
      let nodeDist = abs(fract(sAlong * nodes + wireSeed) - 0.5);
      let node = 1.0 - smoothstep(0.06, 0.2, nodeDist);
      connectionGlow = connectionGlow + lineEnergy * (1.0 + 2.0 * packet + node * 1.15);
      packetCore = packetCore + lineEnergy * packet;
      // ── Idea 4: refractory wake ─────────────────────────────────────
      // Just behind the packet the axon cannot fire. gap is 0 on the
      // packet and small positive behind it.
      let gap = fract(packetPos - sAlong);
      let wake = exp(-gap * 7.0) * smoothstep(0.0, 0.045, gap);
      refractory = max(refractory, onLine * wake * clamp(lineEnergy, 0.0, 1.0));
    }
  }

  // ── Idea 2: Hebbian trace ──
  // Wires that fired together stay faintly lit: A.g keeps a slowly decaying
  // max of the wire glow (exact C load), and is redrawn at a fraction of its
  // value wherever the wire is not lit right now.
  connectionGlow = connectionGlow * (1.0 - 0.55 * clamp(refractory, 0.0, 1.0));

  let lineMemory = clamp(max(min(connectionBase, 2.0), prevState.g * 0.99), 0.0, 2.0);
  let traceGlow = lineMemory * 0.22 * (1.0 - clamp(connectionBase, 0.0, 1.0));
  connectionGlow = connectionGlow + traceGlow;

  // Neuron body glow
  let neuronGlow = smoothstep(0.02, 0.0, distToNeuron) * activation;

  // ── Idea 5: dendritic twigs. Short stubs off the soma, not the grid axons.
  // Width is in pixels so the twig survives at the working size.
  var twig = 0.0;
  let twigW = 2.4 / max(resolution.y, 1.0);
  let reach = 0.95 / networkDensity;
  for (var k: i32 = 0; k < 5; k = k + 1) {
    let ang = hash12(neuronId + vec2<f32>(f32(k), 2.0)) * 6.2831853;
    let dir = vec2<f32>(cos(ang), sin(ang));
    let along = dot(toNeuron, dir);
    let perp = abs(dot(toNeuron, vec2<f32>(-dir.y, dir.x)));
    let onTwig = step(0.0, along) * step(along, reach) * (1.0 - smoothstep(twigW * 0.35, twigW, perp));
    twig = max(twig, onTwig);
  }
  twig = twig * smoothstep(0.05, 0.4, activation);

  // Color from activation level and neuron ID
  let neuronHash = hash12(neuronId * 0.1 + 100.0);
  let actColor = palette(
    fract(activation * 0.2 + neuronHash + time * 0.1),
    vec3<f32>(0.5, 0.5, 0.5),
    vec3<f32>(0.5, 0.5, 0.5),
    vec3<f32>(1.0, 1.0, 0.5),
    vec3<f32>(0.8, 0.9, 0.3)
  );

  // Base image visible through network
  let baseImage = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;

  // Combine: neurons and synapses overlaid on image
  var finalColor = baseImage * 0.6;
  finalColor = finalColor + actColor * neuronGlow;
  finalColor = finalColor + actColor * twig * 0.55;
  finalColor = finalColor + vec3<f32>(0.4, 0.8, 1.0) * connectionGlow + vec3<f32>(0.9, 0.97, 1.0) * packetCore * 0.6;
  // ── Idea 6: afterhyperpolarization. The wake already dims the wire.
  // The membrane there is purple, not only darker.
  finalColor = finalColor + vec3<f32>(0.55, 0.18, 0.62) * refractory * 0.4;
  // Plasma is display-only so it cannot latch through the 0.95 activation decay.
  // Silence adds zero.
  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  let afferent = audio.x * exp(-mouseToNeuron * mouseToNeuron * 30.0);
  finalColor = finalColor + actColor * afferent * 0.55;
  finalColor = finalColor + vec3<f32>(0.9, 0.97, 1.0) * packetCore * audio.z * 0.55;
  finalColor = finalColor + vec3<f32>(0.4, 0.8, 1.0) * traceGlow * audio.y;

  // Global network pulse
  let globalPulse = sin(time * 0.4 + (pulseSpeed - 0.4) * 1.3) * 0.5 + 0.5;
  finalColor = finalColor + actColor * globalPulse * activation * 0.1;

  // Alpha = neuron activation level
  let alpha = clamp(activation * 0.5 + connectionGlow, 0.0, 1.0);

  let display = aces(max(finalColor, vec3<f32>(0.0)));
  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, alpha));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(activation, lineMemory, 0.0, 0.0));

  // Depth passthrough
  let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
