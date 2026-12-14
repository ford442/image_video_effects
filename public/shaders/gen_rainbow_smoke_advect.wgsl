// ═══════════════════════════════════════════════════════════════════
//  Rainbow Smoke — advect + forces
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-14
//  A packing: raw (velocity.xy uv/frame, pressure, packed density+temperature)
// ═══════════════════════════════════════════════════════════════════
//  HEAD's advection, emitters, curl forcing, vorticity confinement,
//  buoyancy, KH billows and click bursts. The pressure pass then makes the
//  velocity divergence-free and the render pass projects and shades it.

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

  // Slider wiring (saved-preset contract — ids/defaults unchanged):
  //   Emission    -> base emitter gain + spectral FFT emitter gains + click burst density
  //   Turbulence  -> multi-scale curl forcing + vorticity confinement strength
  //   Scattering  -> Mie/Rayleigh gains, body brightness, extinction alpha
  //   Advection   -> semi-Lagrangian backtrace distance (0.45x..1.45x)
  let emissionControl = saturate(u.zoom_params.x);
  let turbulenceControl = saturate(u.zoom_params.y);
  let scatteringControl = saturate(u.zoom_params.z);
  let advectionControl = mix(0.45, 1.45, u.zoom_params.w);

  // Rescue: the spring kept its state in extraBuffer[133..136], which the
  // engine rewrites every frame, so it never integrated. Use the pointer
  // directly; generative rows are y-up, the pointer is y-down.
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);

  let prevRaw = textureLoad(dataTextureC, coord, 0);
  let prev = vec4<f32>(prevRaw.xy, unpackDT(prevRaw.w));
  let prevVelocity = prev.rg;
  let advected = sampleState(uv - prevVelocity * advectionControl, resolution, size);

  var velocity = advected.rg * 0.972;
  var density = advected.b * 0.994;
  var temperature = advected.a * 0.992;

  let onCanvas = select(0.0, 1.0, all(u.zoom_config.yz >= vec2<f32>(0.0)));
  let mouseMask = (1.0 - smoothstep(0.0, 0.22, distance(uv, mouse))) * (0.2 + u.zoom_config.w * 1.35) * onCanvas;
  let mouseDir = safeNormalize2(mouse - vec2<f32>(0.5, 0.5), vec2<f32>(1.0, 0.0));

  let baseEmissionCenter = vec2<f32>(0.5 + 0.18 * sin(time * 0.18), 0.88);
  let baseEmission = (1.0 - smoothstep(0.0, 0.24, distance(uv, baseEmissionCenter))) * (0.03 + emissionControl * 0.12 + bass * 0.18);

  // Spectral emitters: two extra smoke sources drifting on slow Lissajous
  // paths, ignited by per-bin FFT energy so different frequency ranges light
  // up different parts of the domain (low bins -> warm left source, high bins
  // -> cool right source).
  let lissLow = vec2<f32>(0.32 + 0.22 * sin(time * 0.11), 0.55 + 0.26 * sin(time * 0.17 + 1.3));
  let lissHigh = vec2<f32>(0.68 + 0.22 * sin(time * 0.07 + 2.1), 0.45 + 0.26 * sin(time * 0.13 + 4.2));
  let fftLow = fftRangeAvg(1u, 4u);
  let fftHigh = fftRangeAvg(5u, 8u);
  let specEmissionLow = (1.0 - smoothstep(0.0, 0.17, distance(uv, lissLow))) * fftLow * (0.10 + emissionControl * 0.16);
  let specEmissionHigh = (1.0 - smoothstep(0.0, 0.14, distance(uv, lissHigh))) * fftHigh * (0.08 + emissionControl * 0.13);
  let spectralEmission = specEmissionLow + specEmissionHigh;

  let curl1 = curlNoise(uv, time, 2.0, 0.0, pixel * 5.0);
  let curl2 = curlNoise(uv + vec2<f32>(1.7, -2.3), time * 1.2, 4.5, 7.1, pixel * 4.0);
  let curl3 = curlNoise(uv + vec2<f32>(-4.4, 5.1), time * 1.45, 8.0, 13.7, pixel * 3.0);
  let multiCurl = curl1 + curl2 * 0.5 + curl3 * 0.25;
  velocity += multiCurl * (0.0015 + turbulenceControl * 0.011);

  let vNtex = loadU(coord + vec2<i32>(0, -1), size);
  let vStex = loadU(coord + vec2<i32>(0, 1), size);
  let vEtex = loadU(coord + vec2<i32>(1, 0), size);
  let vWtex = loadU(coord + vec2<i32>(-1, 0), size);
  let vN = vNtex.rg;
  let vS = vStex.rg;
  let vE = vEtex.rg;
  let vW = vWtex.rg;
  let omega = (vE.y - vW.y) - (vN.x - vS.x);
  let gradAbsOmega = vec2<f32>(abs(vE.y) - abs(vW.y), abs(vN.x) - abs(vS.x));
  let confDir = safeNormalize2(gradAbsOmega, vec2<f32>(0.0, 1.0));
  velocity += vec2<f32>(confDir.y, -confDir.x) * omega * (0.001 + turbulenceControl * 0.012) * (1.0 + bass * 3.0);

  velocity += mouseDir * mouseMask * 0.008;
  velocity.y -= mouseMask * 0.005;
  velocity.y -= 0.0015 + temperature * 0.014 + density * 0.004;

  // Idea 2 — Kelvin-Helmholtz billows: shear along the interface wrinkles
  // the smoke/air edge (vorticity magnitude * interface tangent).
  let shear = abs(vE.x - vW.x) + abs(vN.y - vS.y);
  let densGrad = vec2<f32>(vEtex.b - vWtex.b, vNtex.b - vStex.b);
  let khTangent = safeNormalize2(vec2<f32>(-densGrad.y, densGrad.x), vec2<f32>(1.0, 0.0));
  let kh = sin(dot(uv, khTangent) * 52.0 + time * 4.2 + omega * 6.0)
         * shear * (0.00035 + turbulenceControl * 0.0028);
  velocity += khTangent * kh;

  // Click smoke bursts: each recorded click injects a radial velocity pulse
  // plus density/temperature impulses that decay over ~3 seconds.
  var clickDensity = 0.0;
  var clickHeat = 0.0;
  let clickCount = min(u32(u.config.y), 50u);
  for (var ci: u32 = 0u; ci < clickCount; ci = ci + 1u) {
    let click = u.ripples[ci];
    let clickAge = time - click.z;
    if (clickAge > 0.0 && clickAge < 3.0) {
      let toPixel = uv - vec2<f32>(click.x, 1.0 - click.y);
      let clickDist = length(toPixel);
      let ring = exp(-clickDist * clickDist * 180.0);
      let decay = exp(-clickAge * 1.8);
      let burstDir = safeNormalize2(toPixel, vec2<f32>(0.0, 1.0));
      velocity += burstDir * ring * decay * 0.02;
      clickDensity += ring * decay * 0.45;
      clickHeat += ring * decay * 0.35;
      // Idea 1 — vortex-ring clicks: toroidal swirl around the expanding
      // ring radius, on top of the existing radial burst.
      let ringR = 0.045 + clickAge * 0.075;
      let ringBand = exp(-abs(clickDist - ringR) * 30.0) * decay;
      let tang = safeNormalize2(vec2<f32>(-toPixel.y, toPixel.x), vec2<f32>(1.0, 0.0));
      velocity += tang * ringBand * 0.018;
      velocity += burstDir * ringBand * 0.007;
      clickDensity += ringBand * 0.18;
      clickHeat += ringBand * 0.12;
    }
  }

  // CFL safety clamp: confinement scaled by (1 + bass*3) plus click bursts can
  // push |v| past 1 px/frame on hard hits; cap magnitude to keep the
  // semi-Lagrangian advection stable. Nothing else about the solver changes.
  velocity = clampMag(velocity, 0.05);

  density = saturate(density + baseEmission + spectralEmission + clickDensity * (0.4 + emissionControl * 0.6) + mouseMask * 0.02 - 0.003);
  temperature = saturate(temperature + baseEmission * (0.8 + bass * 1.4) + spectralEmission * (0.5 + mids * 0.6) + clickHeat * 0.6 + mouseMask * 0.05 - 0.002);

  textureStore(dataTextureA, coord, vec4<f32>(velocity, prevRaw.z, packDT(density, temperature)));
}
