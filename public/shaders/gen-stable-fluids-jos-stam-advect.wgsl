// ═══════════════════════════════════════════════════════════════════
//  Stable Fluids (Jos Stam) — advect + forces
//  Category: generative
//  Features: simulation, audio-reactive, mouse-driven, multi-pass, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-14
//  A packing: raw (vel.x, vel.y px/step, pressure, dye)
// ═══════════════════════════════════════════════════════════════════
//  Stam step 1: advect velocity and dye, apply forces (stirring, pointer,
//  clicks, audio, baroclinic jets, vorticity confinement, buoyancy, walls),
//  inject and fade dye. Pressure is solved by the next pass and projected
//  in the render pass.

#include "_prelude.wgsl"

const PI: f32 = 3.141592653589793;
const DT: f32 = 0.7;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn loadC(p: vec2<i32>, res: vec2<f32>) -> vec4<f32> {
  let hi = vec2<i32>(max(i32(res.x) - 1, 0), max(i32(res.y) - 1, 0));
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), hi), 0);
}

fn sampleC(uv: vec2<f32>, res: vec2<f32>) -> vec4<f32> {
  let p = clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * max(res, vec2<f32>(1.0)) - vec2<f32>(0.5);
  let i = vec2<i32>(floor(p));
  let f = fract(p);
  let c00 = loadC(i, res);
  let c10 = loadC(i + vec2<i32>(1, 0), res);
  let c01 = loadC(i + vec2<i32>(0, 1), res);
  let c11 = loadC(i + vec2<i32>(1, 1), res);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn vorticityAt(p: vec2<i32>, res: vec2<f32>) -> f32 {
  let vE = loadC(p + vec2<i32>(1, 0), res).rg;
  let vW = loadC(p + vec2<i32>(-1, 0), res).rg;
  let vN = loadC(p + vec2<i32>(0, 1), res).rg;
  let vS = loadC(p + vec2<i32>(0, -1), res).rg;
  return (vE.y - vW.y - (vN.x - vS.x)) * 0.5;
}

// Rescue: the stream function was raw hash12 (white noise), so its
// "curl" was per-pixel garbage that tiled the frame with cells. It is
// now the curl of smooth value noise: divergence-free stirring.
fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn curlNoise(p: vec2<f32>) -> vec2<f32> {
  let eps = 0.05;
  let n1 = vnoise(p + vec2<f32>(eps, 0.0));
  let n2 = vnoise(p - vec2<f32>(eps, 0.0));
  let n3 = vnoise(p + vec2<f32>(0.0, eps));
  let n4 = vnoise(p - vec2<f32>(0.0, eps));
  return vec2<f32>((n3 - n4) / (2.0 * eps), (n2 - n1) / (2.0 * eps));
}

fn clampMag(v: vec2<f32>, m: f32) -> vec2<f32> {
  let l = length(v);
  return select(v, v * (m / l), l > m);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let texel = 1.0 / resolution;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  // Rescue: generative rows are y-up, the pointer is y-down; and the app
  // parks the pointer at (-1,-1) off the canvas, which still stirred.
  let mouseUV = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let onCanvas = select(0.0, 1.0, all(u.zoom_config.yz >= vec2<f32>(0.0)));
  let mouseDown = u.zoom_config.w;

  // Parameters
  let viscosity = mix(0.92, 0.65, u.zoom_params.x);
  let curlStrength = u.zoom_params.y * 3.0 * (1.0 + bass * 0.5);
  let dyeRate = mix(0.3, 1.5, u.zoom_params.z) * (1.0 + mids * 0.4);
  let colorIntensity = u.zoom_params.w;

  // ── Read previous state (RG=velocity, B=pressure, A=dye) ──
  let prev = sampleC(uv, resolution);
  var vel = prev.rg;
  let prevPressure = prev.b;
  var dye = prev.a;

  // ── Velocity advection (semi-Lagrangian backtrace) ──
  let backUV = uv - vel * texel * DT;
  let advected = sampleC(backUV, resolution);
  vel = advected.rg;
  dye = advected.a;

  // ── Apply forces ──
  // Curl noise for turbulent stirring
  let curl = curlNoise(uv * 4.0 + time * 0.15);
  vel = vel + curl * curlStrength * 0.05;

  // Mouse impulse (radial push + tangential swirl)
  let toMouse = uv - mouseUV;
  let dM2 = dot(toMouse, toMouse);
  let mouseGate = exp(-dM2 * 500.0) * (mouseDown * 2.0 + 0.5) * onCanvas;
  let mouseDir = toMouse / max(length(toMouse), 1e-4);
  let tangent = vec2<f32>(-mouseDir.y, mouseDir.x);
  vel = vel + (mouseDir + tangent * 0.5) * mouseGate * 3.0;

  // Ripple forces
  for (var i = 0; i < 8; i++) {
    let rip = u.ripples[i];
    let age = time - rip.z;
    let alive = f32(rip.z > 0.0 && age > 0.0 && age < 2.0);
    let toR = uv - vec2<f32>(rip.x, 1.0 - rip.y);
    let dr = length(toR);
    let force = exp(-dr * dr * 1200.0) * (1.0 - age * 0.5) * alive;
    vel = vel + (toR / max(dr, 1e-4)) * force * 2.0;
  }

  // Audio-driven global stirring
  vel = vel + vec2<f32>(sin(time * 2.0 + bass * PI) * bass * 0.02,
                         cos(time * 1.7 + treble * PI) * treble * 0.02);

  // ── Diffusion via neighbour averaging ──
  let vN = sampleC(uv + vec2<f32>(0.0, texel.y), resolution).rg;
  let vS = sampleC(uv - vec2<f32>(0.0, texel.y), resolution).rg;
  let vE = sampleC(uv + vec2<f32>(texel.x, 0.0), resolution).rg;
  let vW = sampleC(uv - vec2<f32>(texel.x, 0.0), resolution).rg;
  let avgVel = (vN + vS + vE + vW) * 0.25;
  vel = mix(vel, avgVel, 1.0 - viscosity);

  // Last frame's projected pressure (warm start, and the baroclinic term).
  let pN = sampleC(uv + vec2<f32>(0.0, texel.y), resolution).b;
  let pS = sampleC(uv - vec2<f32>(0.0, texel.y), resolution).b;
  let pE = sampleC(uv + vec2<f32>(texel.x, 0.0), resolution).b;
  let pW = sampleC(uv - vec2<f32>(texel.x, 0.0), resolution).b;
  let gradP = vec2<f32>(pE - pW, pN - pS) * 0.5;

  // Idea 3 — baroclinic shear jets where pressure and dye gradients misalign.
  let dyeN = sampleC(uv + vec2<f32>(0.0, texel.y), resolution).a;
  let dyeS = sampleC(uv - vec2<f32>(0.0, texel.y), resolution).a;
  let dyeE = sampleC(uv + vec2<f32>(texel.x, 0.0), resolution).a;
  let dyeW = sampleC(uv - vec2<f32>(texel.x, 0.0), resolution).a;
  let dyeGrad = vec2<f32>(dyeE - dyeW, dyeN - dyeS) * 0.5;
  let baroclinic = vec2<f32>(-gradP.y, gradP.x) * length(dyeGrad);
  vel = vel + baroclinic * (0.03 + mids * 0.05);

  // Idea 1 — vorticity confinement. Curl Strength keeps eddies from dying into viscosity.
  let wC = vorticityAt(coord, resolution);
  let wE = vorticityAt(coord + vec2<i32>(1, 0), resolution);
  let wW = vorticityAt(coord + vec2<i32>(-1, 0), resolution);
  let wN = vorticityAt(coord + vec2<i32>(0, 1), resolution);
  let wS = vorticityAt(coord + vec2<i32>(0, -1), resolution);
  let eta = vec2<f32>(abs(wE) - abs(wW), abs(wN) - abs(wS));
  let nEta = eta / max(length(eta), 1e-4);
  vel = vel + vec2<f32>(nEta.y, -nEta.x) * wC * curlStrength * 0.35;
  // Idea 2 — buoyancy. Dye is density; positive vel.y backtraces downward, so lift is negative.
  vel.y = vel.y - dye * 0.18;

  // ── Idea: no-slip walls ─────────────────────────────────────────────
  // The box has edges. Viscosity sticks the fluid to the frame.
  let wall = smoothstep(0.10, 0.0, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
  vel = vel * (1.0 - wall * mix(0.25, 0.85, u.zoom_params.x));

  // ── Dye advection (velocity is projected at the end of last frame) ──
  let dyeBackUV = uv - vel * texel * DT;
  dye = sampleC(dyeBackUV, resolution).a;

  // ── Idea: MacCormack dye ────────────────────────────────────────────
  // One correction step on the same backtrace, clamped to the
  // neighborhood so the dye cannot ring.
  let velBack = sampleC(dyeBackUV, resolution).rg;
  let forthUV = clamp(dyeBackUV + velBack * texel * DT, vec2<f32>(0.0), vec2<f32>(1.0));
  let dyeForth = sampleC(forthUV, resolution).a;
  let dyeMac = dye + 0.5 * (prev.a - dyeForth);
  let dNb = sampleC(dyeBackUV + vec2<f32>(0.0, texel.y), resolution).a;
  let dSb = sampleC(dyeBackUV - vec2<f32>(0.0, texel.y), resolution).a;
  let dEb = sampleC(dyeBackUV + vec2<f32>(texel.x, 0.0), resolution).a;
  let dWb = sampleC(dyeBackUV - vec2<f32>(texel.x, 0.0), resolution).a;
  dye = clamp(dyeMac, min(dye, min(dNb, min(dSb, min(dEb, dWb)))), max(dye, max(dNb, max(dSb, max(dEb, dWb)))));

  // ── Dye sources ──
  let hue = fract(time * 0.08 + colorIntensity * 0.2 + bass * 0.1);
  let sourceColor = vec3<f32>(
    0.5 + 0.5 * cos(hue * 6.283),
    0.5 + 0.5 * cos(hue * 6.283 + 2.094),
    0.5 + 0.5 * cos(hue * 6.283 + 4.189)
  );

  // Mouse dye injection
  let mouseDye = exp(-dM2 * 600.0) * (mouseDown * 2.0 + 0.3) * dyeRate * onCanvas;
  dye = dye + mouseDye * DT;

  // Ripple dye injection
  for (var i = 0; i < 8; i++) {
    let rip = u.ripples[i];
    let age = time - rip.z;
    let alive = f32(rip.z > 0.0 && age > 0.0 && age < 2.0);
    let dr = length(uv - vec2<f32>(rip.x, 1.0 - rip.y));
    let inject = exp(-dr * dr * 1500.0) * (1.0 - age * 0.5) * alive * dyeRate;
    dye = dye + inject * 0.5;
  }

  // Audio-driven background dye injection
  let audioDye = bass * 0.01 * (0.5 + 0.5 * sin(uv.x * 10.0 + time));
  dye = dye + audioDye;

  // Fade
  dye = dye * (0.992 - u.zoom_params.z * 0.005);

  textureStore(dataTextureA, coord, vec4<f32>(clampMag(vel, 6.0), prevPressure, clamp(dye, 0.0, 4.0)));
}
