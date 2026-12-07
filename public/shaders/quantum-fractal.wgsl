// ═══════════════════════════════════════════════════════════════════
//  Quantum Fractal
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-16, 2026-12-06, 2026-12-07
//  Ideas: phase fringes of the first wavefunction; photo pulled by the second phase; nodal lines; plate print-through; decoherence wake of the nodal lines (C read: a swept nodal line leaves a fading violet wake, real-time 0.2 s); eigenstate shells (quantised probability levels drawn as thin bright contours)
//  A packing: A.rg = ACES display RG (wake-free), A.b = frame clock (time mod 8 s), A.a = -80 - 0.99*N (held nodal coverage,
//             band (-81,-80]); C reads it back. writeTexture = ACES display RGBA + wake (alpha unchanged); depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

struct WaveFunction {
  real: f32,
  imaginary: f32
}

fn complexMul(a: WaveFunction, b: WaveFunction) -> WaveFunction {
  return WaveFunction(
    a.real * b.real - a.imaginary * b.imaginary,
    a.real * b.imaginary + a.imaginary * b.real
  );
}

fn complexAdd(a: WaveFunction, b: WaveFunction) -> WaveFunction {
  return WaveFunction(a.real + b.real, a.imaginary + b.imaginary);
}

fn waveFunctionMagnitude(wf: WaveFunction) -> f32 {
  return sqrt(wf.real * wf.real + wf.imaginary * wf.imaginary);
}

// `spin` is time * 0.3 at the default Edge Glow, plus a bounded phase offset.
fn quantumFractal(z_in: vec2<f32>, c: vec2<f32>, maxIter: u32, spin: f32) -> WaveFunction {
  var psi = WaveFunction(z_in.x, z_in.y);
  var potential = WaveFunction(0.0, 0.0);
  
  for (var i = 0u; i < maxIter; i = i + 1u) {
    // Schrödinger evolution step
    let z_squared = WaveFunction(
      psi.real * psi.real - psi.imaginary * psi.imaginary,
      2.0 * psi.real * psi.imaginary
    );
    
    // Quantum tunneling effect. Rescue: the two components are not a unit
    // complex number, so |tunnel| sometimes falls well below 1 and the
    // iteration damps to a flat field (the t=600 frame). Magnitude is held
    // at >= 1; at the default early frames it is already above 1, so those
    // frames are unchanged. Direction is untouched.
    let tr = sin(spin * 0.5 + f32(i) * 0.1);
    let ti = cos(spin * 0.3 + f32(i) * 0.07);
    let tmag = max(sqrt(tr * tr + ti * ti), 1e-3);
    let held = max(tmag, 1.0);
    let tunnel = WaveFunction(tr / tmag * held, ti / tmag * held);
    
    psi = complexAdd(z_squared, WaveFunction(c.x, c.y));
    psi = complexMul(psi, tunnel);
    
    // Probability collapse visualization
    potential.real = potential.real + psi.real / (f32(i) + 1.0);
    potential.imaginary = potential.imaginary + psi.imaginary / (f32(i) + 1.0);
    
    // Escape condition with quantum uncertainty
    if (waveFunctionMagnitude(psi) > 4.0 + sin(spin * 0.1) * 0.5) {
      break;
    }
  }
  
  return potential;
}

fn colormap(t: f32) -> vec3<f32> {
  let a = vec3<f32>(0.5, 0.5, 0.5);
  var b = vec3<f32>(0.5, 0.5, 0.5);
  let c = vec3<f32>(1.0, 1.0, 1.0);
  let d = vec3<f32>(0.26, 0.42, 0.65);
  
  return a + b * cos(6.28318 * (c * t + d));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  
  var uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Parameters
  let scale = u.zoom_params.x; // Default ~3.0
  let iterParam = u.zoom_params.y; // JSON range is 0..1
  let entanglementStrength = u.zoom_params.z; // Default ~1.0
  let zoom_params_w = u.zoom_params.w; // Edge glow / animation speed

  // Rescue: the 0..1 slider used to feed max(10, param), so every value was 10.
  // 0.5 still maps to 10. The rest of the range is 4..16.
  let maxIter = u32(mix(4.0, 16.0, clamp(iterParam, 0.0, 1.0)) + 0.5);
  // Rescue: Edge Glow multiplied absolute time. At 0.3, spin = time * 0.3,
  // which is what every `time * k * glow` was. The slider now offsets phase.
  let spin = time * 0.3 + (zoom_params_w - 0.3) * 6.0;

  // Animate fractal center
  var center = vec2<f32>(
    sin(spin * 0.23) * 0.3,
    cos(spin * 0.31) * 0.3
  );
  let pointer = (clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0)) - vec2<f32>(0.5)) * 0.45;
  center = center + pointer;
  
  // Create multiple entangled fractal points
  let c1 = vec2<f32>(
    -0.7269 + sin(spin * 0.1) * 0.05,
    0.1889 + cos(spin * 0.15) * 0.05
  );
  
  let c2 = vec2<f32>(
    0.285 + cos(spin * 0.07) * 0.03,
    0.01 + sin(spin * 0.09) * 0.03
  );
  
  // Coordinate transformation with cosmic rotation
  let rot = spin * 0.1;
  let rotatedUV = vec2<f32>(
    (uv.x - 0.5) * cos(rot) - (uv.y - 0.5) * sin(rot) + 0.5,
    (uv.x - 0.5) * sin(rot) + (uv.y - 0.5) * cos(rot) + 0.5
  );
  
  let z = (rotatedUV - vec2<f32>(0.5, 0.5)) * vec2<f32>(aspect, 1.0) * scale + center;
  
  // Calculate primary quantum fractal
  let psi1 = quantumFractal(z, c1, maxIter, spin);
  let mag1 = waveFunctionMagnitude(psi1);
  
  // Secondary entangled fractal with phase shift
  let phaseShift = vec2<f32>(sin(spin * 0.5), cos(spin * 0.5)) * 0.1;
  let psi2 = quantumFractal(z + phaseShift, c2, u32(f32(maxIter) * 0.8), spin);
  let mag2 = waveFunctionMagnitude(psi2);
  
  // Quantum entanglement visualization
  let entanglement = sin(mag1 * 10.0 + time) * cos(mag2 * 8.0 + spin * 1.3) * entanglementStrength;
  
  // Probability interference pattern
  let probability = abs(mag1 - mag2) * (1.0 + entanglement);
  
  // Chromatic aberration through probability space
  let r = sin(probability * 3.0 + time) * 0.5 + 0.5;
  let g = sin(probability * 3.0 + time + 2.094) * 0.5 + 0.5;  // 2π/3
  var b = sin(probability * 3.0 + time + 4.188) * 0.5 + 0.5;  // 4π/3
  
  // Add temporal evolution
  let evolution = sin(spin * 2.0 + probability * 10.0) * 0.1;
  
  // Idea 2 — the photo is sampled along the second wavefunction's phase.
  let phase2 = atan2(psi2.imaginary, psi2.real);
  let pull = vec2<f32>(cos(phase2), sin(phase2)) * entanglementStrength * 0.02 * (1.0 + mids * 0.25);
  let src = textureSampleLevel(readTexture, u_sampler, clamp(uv + pull, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  
  // Quantum decoherence effect, folded into the phase fringe below.
  let decoherence = 0.05 * sin(spin * 0.7 + uv.x * 10.0) * cos(spin * 0.9 + uv.y * 10.0);
  
  // Final color with quantum effects
  var color = vec3<f32>(
    r * (1.0 + evolution),
    g * (1.0 - evolution),
    b * (1.0 + evolution * 0.5)
  );
  
  // Add entanglement glow
  color = color + vec3<f32>(0.2, 0.1, 0.3) * entanglement;
  
  // Apply colormap based on probability
  color = mix(color, colormap(probability * 0.5), 0.3);
  
  // Idea 1 — phase fringes from the argument of the first wavefunction.
  let phase1 = atan2(psi1.imaginary, psi1.real);
  let fringe = 0.5 + 0.5 * cos(phase1 * 8.0);
  let fringeMix = clamp(fringe * (0.28 + treble * 0.12 + decoherence), 0.0, 1.0);
  color = mix(color, color * vec3<f32>(0.72, 0.88, 1.2), fringeMix);

  // ── Idea: plate print-through. Fractal brightness follows the source luma.
  let srcLuma = dot(src, vec3<f32>(0.2126, 0.7152, 0.0722));
  let plate = mix(0.62, 1.18, smoothstep(0.12, 0.82, srcLuma));
  color *= plate;

  // Mix with source image (instead of feedback) to ground it
  color = mix(color, src, 0.2 + bass * 0.04);

  // ── Idea: nodal lines. Where the two phases oppose, the color darkens.
  let oppose = pow(clamp(0.5 - 0.5 * cos(phase1 - phase2), 0.0, 1.0), 3.0);
  let nodalNow = oppose * clamp(entanglementStrength, 0.0, 1.0);
  color *= 1.0 - nodalNow * 0.62;

  // ── Idea 6: eigenstate shells ────────────────────────────────────
  // Bound states are quantised: the probability field carries thin bright iso-lines at
  // discrete levels, like energy shells. Three levels per unit, brighter with treble.
  let shellF = fract(probability * 3.0);
  let shell = 1.0 - smoothstep(0.0, 0.05, min(shellF, 1.0 - shellF));
  color = color + vec3<f32>(0.55, 0.75, 1.0) * shell * (0.18 + treble * 0.1);
  
  // Output with HDR for glow effects
  color = color * (1.5 + sin(spin * 0.5) * 0.2);
  
  // Add infinite regression effect (Simulated by sampling source at different scale)
  let regressUV = fract(uv * exp(sin(spin * 0.1) * 0.5) + spin * 0.01);
  let regress = textureSampleLevel(readTexture, u_sampler, regressUV, 0.0).rgb * 0.1;
  color = color + regress;
  
  let alpha = clamp(0.35 + fringe * 0.25 + clamp(probability, 0.0, 1.0) * 0.3 + entanglementStrength * 0.1, 0.0, 1.0);
  let display = aces(max(color, vec3<f32>(0.0)));
  let pixel = vec2<i32>(global_id.xy);

  // ── Idea 5: decoherence wake of the nodal lines (THE READ) ───────
  // A measured interference pattern does not vanish at once: where a nodal line just swept
  // past, the plate keeps a fading violet wake while the superposition decoheres. The held
  // nodal coverage N lives in A.a (band (-81,-80]); it decays in REAL time (dt from the frame
  // clock in A.b), so 10 fps and 60 fps show the same wake length. Only the deficit
  // N_held - N_now is drawn, after ACES on writeTexture only: a resting line adds nothing and
  // A stays wake-free. Zero / foreign C or a stale clock read N_prev = 0: frame 1 is HEAD.
  let prevQ = textureLoad(dataTextureC, pixel, 0);
  let clockNow = time - 8.0 * floor(time / 8.0);
  let dtQ = fract((time - prevQ.b) / 8.0) * 8.0;
  let qOk = prevQ.a <= -80.0 && prevQ.a > -81.0 && dtQ <= 0.5;
  let nPrev = select(0.0, clamp((-80.0 - prevQ.a) / 0.99, 0.0, 1.0), qOk);
  let nHeld = max(oppose, nPrev * exp(-dtQ / 0.2));
  let wake = smoothstep(0.03, 0.35, nHeld - oppose) * (0.4 + 0.6 * clamp(entanglementStrength, 0.0, 1.0));
  let shown = mix(display, display * vec3<f32>(0.55, 0.42, 0.85), wake * 0.6);
  textureStore(writeTexture, pixel, vec4<f32>(shown, alpha));
  textureStore(dataTextureA, pixel, vec4<f32>(display.rg, clockNow, -80.0 - 0.99 * nHeld));

  let sceneDepth = textureLoad(readDepthTexture, pixel, 0).r;
  let relief = clamp(probability * 0.12, 0.0, 1.0);
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(mix(sceneDepth, relief, 0.35), 0.0, 0.0, 0.0));
}
