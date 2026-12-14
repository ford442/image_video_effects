// ═══════════════════════════════════════════════════════════════════
//  Rainbow Smoke with Dual Scattering
//  Category: generative
//  Features: upgraded-rgba, depth-aware, audio-reactive, mouse-driven, temporal
//  Complexity: Very High
//  Scientific: Multi-scale curl-noise smoke with vorticity confinement, buoyancy, Rayleigh edge scattering, and Mie forward glow
//  Upgraded: 2026-10-17, 2026-12-14
//  Ideas (2026-12-14, multipass): incompressible projection (10 Jacobi
//         iterations a frame) so curl forcing and buoyancy roll up instead
//         of piling into a slab; schlieren knife-edge shading of the
//         pressure gradient; heat shimmer that refracts a bound picture
//  Ideas (earlier): CFL clamp; spectral emitters; vortex rings; KH billows; soot cap; ash fall
//  Graph: advect (gen_rainbow_smoke_advect) -> pressure (gen_rainbow_smoke_pressure, repeat 10) -> this pass
//  A packing: raw (velocity.xy uv/frame, pressure px², density + temperature
//             packed as 12-bit integers, see packDT); ACES on writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn clampCoord(p: vec2<i32>, size: vec2<i32>) -> vec2<i32> {
  return clamp(p, vec2<i32>(0, 0), size - vec2<i32>(1, 1));
}

fn saturate(x: f32) -> f32 {
  return clamp(x, 0.0, 1.0);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn safeNormalize2(v: vec2<f32>, fallback: vec2<f32>) -> vec2<f32> {
  let len = length(v);
  if (len > 1e-5) {
    return v / len;
  }
  return fallback;
}

fn safeNormalize3(v: vec3<f32>, fallback: vec3<f32>) -> vec3<f32> {
  let len = length(v);
  if (len > 1e-5) {
    return v / len;
  }
  return fallback;
}

// CFL guard: cap |v| so the semi-Lagrangian backtrace stays stable on bass hits.
fn clampMag(v: vec2<f32>, maxMag: f32) -> vec2<f32> {
  let len = length(v);
  if (len > maxMag) {
    return v * (maxMag / len);
  }
  return v;
}

// Rescue: this read plasmaBuffer[1..8], which the engine never fills
// (one vec4). The FFT bins live in extraBuffer[5..132]; lo/hi are band
// indices 1..8 of 16 bins each, as before.
fn fftRangeAvg(lo: u32, hi: u32) -> f32 {
  var sum = 0.0;
  var count = 0.0;
  for (var b: u32 = lo; b <= hi; b = b + 1u) {
    for (var k: u32 = 0u; k < 16u; k = k + 4u) {
      sum += extraBuffer[5u + (b - 1u) * 16u + k];
      count += 1.0;
    }
  }
  return sum / max(count, 1.0);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  let a = hash21(i + vec2<f32>(0.0, 0.0));
  let b = hash21(i + vec2<f32>(1.0, 0.0));
  let c = hash21(i + vec2<f32>(0.0, 1.0));
  let d = hash21(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, u2.x), mix(c, d, u2.x), u2.y);
}

fn fbm3(p: vec2<f32>) -> f32 {
  var value = 0.0;
  var amplitude = 0.55;
  var frequency = 1.0;
  for (var i: i32 = 0; i < 3; i = i + 1) {
    value += amplitude * valueNoise(p * frequency);
    frequency *= 2.15;
    amplitude *= 0.48;
  }
  return value;
}

fn streamFunction(p: vec2<f32>, time: f32, scale: f32, phase: f32) -> f32 {
  return fbm3(p * scale + vec2<f32>(time * 0.026 + phase, -time * 0.018 + phase * 0.5));
}

fn curlNoise(p: vec2<f32>, time: f32, scale: f32, phase: f32, eps: f32) -> vec2<f32> {
  let dy = streamFunction(p + vec2<f32>(0.0, eps), time, scale, phase) - streamFunction(p - vec2<f32>(0.0, eps), time, scale, phase);
  let dx = streamFunction(p + vec2<f32>(eps, 0.0), time, scale, phase) - streamFunction(p - vec2<f32>(eps, 0.0), time, scale, phase);
  return vec2<f32>(dy, -dx) / max(2.0 * eps, 1e-4);
}

// Density and temperature share one channel as exact integers
// (12 bits each, < 2^24 so f32 holds them exactly), which frees A.z for
// pressure. Every bilinear read unpacks per tap, then interpolates.
fn packDT(d: f32, t: f32) -> f32 {
  return round(clamp(d, 0.0, 1.0) * 4095.0) + round(clamp(t, 0.0, 1.0) * 4095.0) * 4096.0;
}

fn unpackDT(w: f32) -> vec2<f32> {
  let q = max(round(w), 0.0);
  let t = floor(q / 4096.0);
  return vec2<f32>(q - t * 4096.0, t) / 4095.0;
}

// State as (vel.x, vel.y, density, temperature).
fn loadU(p: vec2<i32>, size: vec2<i32>) -> vec4<f32> {
  let c = textureLoad(dataTextureC, clampCoord(p, size), 0);
  return vec4<f32>(c.xy, unpackDT(c.w));
}

fn sampleState(uv: vec2<f32>, resolution: vec2<f32>, size: vec2<i32>) -> vec4<f32> {
  let pos = clamp(uv * resolution - vec2<f32>(0.5), vec2<f32>(0.0), resolution - vec2<f32>(1.001));
  let i0 = vec2<i32>(i32(floor(pos.x)), i32(floor(pos.y)));
  let f = fract(pos);
  let c00 = loadU(i0, size);
  let c10 = loadU(i0 + vec2<i32>(1, 0), size);
  let c01 = loadU(i0 + vec2<i32>(0, 1), size);
  let c11 = loadU(i0 + vec2<i32>(1, 1), size);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn phaseMie(cosTheta: f32, g: f32) -> f32 {
  let denom = pow(max(1.0 + g * g - 2.0 * g * cosTheta, 0.08), 1.5);
  return (1.0 - g * g) / (4.0 * PI * denom);
}

fn phaseRayleigh(cosTheta: f32) -> f32 {
  return 0.75 * (1.0 + cosTheta * cosTheta);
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
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }

  let coord = vec2<i32>(global_id.xy);
  let size = vec2<i32>(i32(resolution.x), i32(resolution.y));
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let time = u.config.x;
  let pixel = 1.0 / min(resolution.x, resolution.y);

  let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let scatteringControl = saturate(u.zoom_params.z);

  // ── Projection: subtract the pressure gradient (pixel units) ───────
  let raw = textureLoad(dataTextureC, coord, 0);
  let pE = textureLoad(dataTextureC, clampCoord(coord + vec2<i32>(1, 0), size), 0).z;
  let pW = textureLoad(dataTextureC, clampCoord(coord - vec2<i32>(1, 0), size), 0).z;
  let pN = textureLoad(dataTextureC, clampCoord(coord + vec2<i32>(0, 1), size), 0).z;
  let pS = textureLoad(dataTextureC, clampCoord(coord - vec2<i32>(0, 1), size), 0).z;
  let gradP = vec2<f32>(pE - pW, pN - pS) * 0.5;
  let velocity = raw.xy - gradP / resolution;
  let dt = unpackDT(raw.w);
  let density = dt.x;
  let temperature = dt.y;
  textureStore(dataTextureA, coord, vec4<f32>(velocity, raw.z * 0.99, raw.w));

  let densityN = sampleState(uv + vec2<f32>(0.0, -pixel * 2.0), resolution, size).b;
  let densityS = sampleState(uv + vec2<f32>(0.0, pixel * 2.0), resolution, size).b;
  let densityE = sampleState(uv + vec2<f32>(pixel * 2.0, 0.0), resolution, size).b;
  let densityW = sampleState(uv + vec2<f32>(-pixel * 2.0, 0.0), resolution, size).b;
  let gradient = vec2<f32>(densityE - densityW, densityN - densityS);
  let khVis = 0.5 + 0.5 * sin(dot(uv, safeNormalize2(vec2<f32>(-gradient.y, gradient.x), vec2<f32>(1.0, 0.0))) * 40.0 + time * 3.1);
  let edge = smoothstep(0.015, 0.14, length(gradient)) * mix(1.0, khVis, 0.4);

  let spectralPhase = fract(time * 0.045 + density * 0.22 + uv.x * 0.25 + uv.y * 0.18 + treble * 0.25);
  let rainbow = 0.55 + 0.45 * cos(6.28318 * vec3<f32>(spectralPhase, spectralPhase + 0.33, spectralPhase + 0.67));
  let colorTemp = saturate(temperature + treble * 0.55);
  let thermalColor = mix(vec3<f32>(0.24, 0.45, 1.0), vec3<f32>(1.0, 0.68, 0.26), colorTemp);
  let albedo = mix(rainbow, thermalColor, 0.45 + mids * 0.15);

  let normal = safeNormalize3(vec3<f32>(-gradient.x * 5.0, 0.6 + temperature * 0.8, -gradient.y * 5.0), vec3<f32>(0.0, 1.0, 0.0));
  let lightDir = safeNormalize3(vec3<f32>(0.35, 0.22, 1.0), vec3<f32>(0.35, 0.22, 1.0));
  let cosTheta = dot(normal, lightDir);
  let mie = phaseMie(cosTheta, 0.68) * (0.25 + density * 0.95) * (0.35 + temperature * 0.9);
  let rayleigh = phaseRayleigh(cosTheta) * edge * (0.4 + (1.0 - colorTemp) * 0.8);

  let mieColor = albedo * density * mie * (0.10 + scatteringControl * 0.22);
  let rayleighColor = vec3<f32>(0.28, 0.54, 1.0) * rayleigh * (0.25 + scatteringControl * 0.6);
  let coreGlow = vec3<f32>(1.0, 0.9, 0.72) * smoothstep(0.42, 0.95, density) * (0.18 + bass * 0.9 + temperature * 0.55);
  let bodyColor = albedo * density * (0.35 + scatteringControl * 0.55);

  let alpha = 1.0 - exp(-density * (1.8 + scatteringControl * 2.2));
  // Idea 3 — soot cap on hot smoke at the top of the rising plume (velocity.y is upward)
  var plume = mieColor + rayleighColor + bodyColor + coreGlow;
  let sootCap = smoothstep(0.55, 0.95, temperature) * smoothstep(0.5, 0.08, uv.y) * density;
  plume *= 1.0 - sootCap * 0.48;
  // Idea 4 — cooled density settles as ash on the downward side
  let ashFall = (1.0 - temperature) * smoothstep(0.55, 0.95, uv.y) * density * (1.0 - edge);
  plume += vec3<f32>(0.24, 0.22, 0.2) * ashFall * 0.4;
  let generatedColor = acesToneMap(plume);
  // ── Idea: heat shimmer ─────────────────────────────────────────────
  // Hot, high-gradient air refracts what is behind it: a bound picture
  // wavers through the plume.
  let shimmerUv = uv + gradP / resolution * (2.0 + 6.0 * temperature) * 0.02;
  let shimmerIn = textureSampleLevel(readTexture, u_sampler, clamp(shimmerUv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  // ── Idea: schlieren knife-edge ─────────────────────────────────────
  // Schlieren photography turns density gradients into light and shadow
  // along one axis; the pressure gradient does the same for the flow.
  let knife = clamp(dot(gradP, vec2<f32>(0.8, 0.6)) * 0.08, -1.0, 1.0);
  let schlieren = vec3<f32>(0.55, 0.6, 0.75) * knife * (0.12 + scatteringControl * 0.18);
  let background = max(mix(vec3<f32>(0.02, 0.02, 0.03), shimmerIn, 0.35) + schlieren, vec3<f32>(0.0));
  let finalColor = mix(background, generatedColor, alpha);
  let finalAlpha = max(inputColor.a, alpha);
  let finalDepth = mix(inputDepth, saturate(0.12 + density * 0.72 + temperature * 0.12), 0.9);

  textureStore(writeTexture, coord, vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(finalDepth, 0.0, 0.0, 0.0));
}
