// ═══════════════════════════════════════════════════════════════════
//  Navier-Stokes Ink — advect + forces
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-14
//  Upgraded: 2026-12-27
//  Ideas (2026-12-27): surface ripples (click) rock the water under the
//         free surface; see the display pass for the full list
//  A packing: raw (vel.x px/frame, vel.y px/frame, ink density, pressure)
// ═══════════════════════════════════════════════════════════════════
//  HEAD's semi-Lagrangian step, viscosity, vorticity confinement, drop
//  impacts, Boussinesq sinking and Marangoni skim. The pressure pass makes
//  the velocity divergence-free; the render pass projects and shades.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Injection Rate, .y = Viscosity, .z = Dispersion, .w = Vorticity Scale

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hue-preserve-clamp (from AGENTS.md) ═══
fn huePreserveClamp(c: vec3<f32>, maxLum: f32) -> vec3<f32> {
  let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return c * min(1.0, maxLum / max(l, 1e-4));
}

// ═══ CHUNK: ign-dither (from AGENTS.md) ═══
fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

// ═══ Exact loads from the previous sim state (no sampler on C) ═══
fn loadC(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

// Manual bilinear from 4 clamped exact loads — semi-Lagrangian back-trace
// needs sub-texel interpolation. pos is in pixel units (texel centres at +0.5).
fn bilinearC(pos: vec2<f32>, maxC: vec2<i32>) -> vec4<f32> {
  let q = pos - vec2<f32>(0.5);
  let i0 = vec2<i32>(floor(q));
  let f = fract(q);
  let c00 = loadC(i0, maxC);
  let c10 = loadC(i0 + vec2<i32>(1, 0), maxC);
  let c01 = loadC(i0 + vec2<i32>(0, 1), maxC);
  let c11 = loadC(i0 + vec2<i32>(1, 1), maxC);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn rotY(a: f32) -> mat3x3<f32> {
  let s = sin(a); let c = cos(a);
  return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotX(a: f32) -> mat3x3<f32> {
  let s = sin(a); let c = cos(a);
  return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
  let pa = p - a; let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

// ═══ Click-born surface ripples (same code in advect and display) ═══
// Two packets leave the click and run along the water line. On the unfolded
// line of period 2 the mirror image at -x carries each reflection, so slope
// and flow vanish at both walls and the wave stays in the tank.
//   .x = surface height, .y = flow along x, .z = matching flow along y
const WATER_Y: f32 = 0.977;

fn wrap2(d: f32) -> f32 {
  return d - 2.0 * round(d * 0.5);
}

fn surfaceWave(x: f32, time: f32) -> vec3<f32> {
  var sum = vec3<f32>(0.0);
  let count = min(u32(u.config.y), 50u);
  for (var r: u32 = 0u; r < count; r = r + 1u) {
    let src = genRippleUv(r);
    let deep = clamp(WATER_Y - src.y, 0.0, 1.0);
    // A deeper click reaches the surface later, wider and weaker.
    let age = time - u.ripples[r].z - deep * 0.3;
    if (age <= 0.0 || age >= 7.0) { continue; }
    let amp = mix(1.0, 0.45, deep) * exp(-age * 0.42) * smoothstep(0.0, 0.18, age) * smoothstep(7.0, 5.0, age);
    let w = 0.055 + 0.04 * deep + age * 0.012;
    let k = TAU / (0.1 + 0.05 * deep);
    for (var s: i32 = 0; s < 4; s = s + 1) {
      let dir = select(-1.0, 1.0, (s & 1) == 1);
      let side = select(-1.0, 1.0, s >= 2);
      let d = wrap2(side * x - (src.x + dir * age * 0.32));
      let env = amp * exp(-(d * d) / (w * w));
      sum += env * vec3<f32>(cos(k * d), dir * side * cos(k * d), dir * sin(k * d));
    }
  }
  return clamp(sum, vec3<f32>(-1.5), vec3<f32>(1.5));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let time = u.config.x;
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let coord = vec2<i32>(global_id.xy);
  let maxC = vec2<i32>(i32(resolution.x) - 1, i32(resolution.y) - 1);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  // Rescue: generative rows are y-up while the pointer is y-down, and the
  // app parks an off-canvas pointer at (-1,-1), which swung the camera.
  let onCanvas = all(u.zoom_config.yz >= vec2<f32>(0.0));
  let mouseRaw = select(vec2<f32>(0.5), u.zoom_config.yz, onCanvas);
  let mouseUV = vec2<f32>(mouseRaw.x, 1.0 - mouseRaw.y);
  let mouseDown = step(0.5, u.zoom_config.w);
  let aspect = resolution.x / resolution.y;

  let injectionRate = mix(0.3, 1.2, u.zoom_params.x) * (1.0 + bass * 0.5);
  let viscosity = mix(0.92, 0.65, u.zoom_params.y);
  let dispersion = u.zoom_params.z;
  let vorticityScale = u.zoom_params.w;

  // Smoothed-bass persistent state (slot 133, guarded). Fake extraBuffer
  // "FFT bins" [8]/[64] removed — real audio comes from plasmaBuffer only.
  // Rescue: the "smoothed bass" lived in extraBuffer[133], which the engine
  // rewrites every frame, so it never smoothed. Use the bass directly.
  let bassS = bass;

  let dt = 0.7;

  let c = loadC(coord, maxC);
  let vel = c.rg;

  // Semi-Lagrangian advection: back-trace in pixel space, bilinear exact loads
  let backPos = vec2<f32>(coord) + vec2<f32>(0.5) - vel * dt;
  let advected = bilinearC(backPos, maxC);
  var newVel = advected.rg;
  var newInk = advected.b;

  let mouseForce = (mouseUV - uv) * mouseDown * 4.0;
  newVel = newVel + mouseForce * dt;

  let vn = loadC(coord + vec2<i32>(0, 1), maxC);
  let vs = loadC(coord - vec2<i32>(0, 1), maxC);
  let ve = loadC(coord + vec2<i32>(1, 0), maxC);
  let vw = loadC(coord - vec2<i32>(1, 0), maxC);

  let avgVel = (vn.rg + vs.rg + ve.rg + vw.rg) * 0.25;
  newVel = mix(newVel, avgVel, 1.0 - viscosity);

  // ── Idea: bass drip feeder ──
  // A pipette over the tank releases a bead on each strong bass hit (and a
  // slow idle drip), so the tank is never empty while nobody touches it.
  let dripX = 0.5 + 0.32 * sin(time * 0.21) * cos(time * 0.13);
  let dripPhase = fract(time * 0.25);
  let dripGate = smoothstep(0.92, 1.0, dripPhase) + smoothstep(0.45, 0.8, bass);
  let dD = (uv - vec2<f32>(dripX, 0.9)) * vec2<f32>(aspect, 1.0);
  newInk = newInk + exp(-dot(dD, dD) * 1400.0) * dripGate * 0.6 * injectionRate * dt;
  let source = exp(-length(uv - mouseUV) * length(uv - mouseUV) * 600.0) * mouseDown * injectionRate;
  newInk = newInk + source * dt;

  let curl = (ve.g - vw.g) - (vn.r - vs.r);
  let vorticity = abs(curl) * vorticityScale;

  // ── IDEA 1: vorticity confinement (Fedkiw, Stam & Jensen 2001) ──
  // Numerical dissipation in semi-Lagrangian advection smears small eddies.
  // Confinement measures where |omega| peaks (N = grad|omega| / |grad|omega||)
  // and pushes fluid around those peaks: f = eps * (N x omega z-hat).
  let dNE = loadC(coord + vec2<i32>(1, 1), maxC);
  let dSE = loadC(coord + vec2<i32>(1, -1), maxC);
  let dNW = loadC(coord + vec2<i32>(-1, 1), maxC);
  let dSW = loadC(coord + vec2<i32>(-1, -1), maxC);
  let e2 = loadC(coord + vec2<i32>(2, 0), maxC);
  let w2 = loadC(coord - vec2<i32>(2, 0), maxC);
  let n2 = loadC(coord + vec2<i32>(0, 2), maxC);
  let s2 = loadC(coord - vec2<i32>(0, 2), maxC);
  let curlE = (e2.g - c.g) - (dNE.r - dSE.r);
  let curlW = (c.g - w2.g) - (dNW.r - dSW.r);
  let curlN = (dNE.g - dNW.g) - (n2.r - c.r);
  let curlS = (dSE.g - dSW.g) - (c.r - s2.r);
  let omegaGrad = vec2<f32>(abs(curlE) - abs(curlW), abs(curlN) - abs(curlS)) * 0.5;
  let Nw = omegaGrad / (length(omegaGrad) + 1e-5);
  let confineEps = vorticityScale * 0.18 * (1.0 + bassS * 0.4);
  newVel = newVel + vec2<f32>(Nw.y * curl, -Nw.x * curl) * confineEps * dt;

  // ═══ Click ripples → per-pixel deformation wave + ink-drop impacts ═══
  var rippleWave = 0.0;
  var dropInk = 0.0;
  var dropPush = vec2<f32>(0.0);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var r: u32 = 0u; r < rippleCount; r = r + 1u) {
    let rp = u.ripples[r];
    let age = time - rp.z;
    if (age > 0.0 && age < 4.0) {
      let rpUV = vec2<f32>(rp.x, 1.0 - rp.y);
      let rd2 = length(uv - rpUV);
      rippleWave += exp(-rd2 * 9.0) * sin(rd2 * 40.0 - age * 8.0) * exp(-age * 1.5);
      // Drop impact: first 0.35 s deposits a dense ink bead and splashes
      // momentum radially outward (in pixel units).
      if (age < 0.35) {
        let k = 1.0 - age / 0.35;
        let dAsp = (uv - rpUV) * vec2<f32>(aspect, 1.0);
        let rr = dot(dAsp, dAsp);
        dropInk += exp(-rr * 2500.0) * k * 0.6 * injectionRate;
        let dPix = (uv - rpUV) * resolution;
        dropPush += dPix / (length(dPix) + 1e-3) * exp(-rr * 900.0) * k * 1.5;
      }
    }
  }
  rippleWave = clamp(rippleWave, -0.8, 1.5);
  newInk = newInk + dropInk * dt;
  newVel = newVel + dropPush * dt;

  // ── IDEA 2: negative-buoyancy Boussinesq ink ──
  // Ink is denser than the ambient water: f_y = g * (rho_ink - rho_0), with
  // the excess measured against the local mean so uniform layers stay put and
  // only density contrasts fall — dropped beads sink and finger into plumes.
  // Rescue: generative rows are y-up, so sinking is -y (HEAD used +y and
  // the ink rose).
  let inkSat = 1.0 - exp(-newInk * 1.5);
  let avgInkSat = 1.0 - exp(-(vn.b + vs.b + ve.b + vw.b) * 0.25 * 1.5);
  let buoyG = 0.22 * (1.0 + mids * 0.3) * (0.6 + (1.0 - viscosity) * 1.2);
  newVel.y = newVel.y - (inkSat - avgInkSat * 0.6) * buoyG * dt;

  // Idea: Marangoni skim. Ink lowers surface tension, so the surface is
  // pulled from dense ink toward clear water (force opposes grad ink).
  let inkGrad = vec2<f32>(ve.b - vw.b, vn.b - vs.b);
  let marangoni = 0.16 * (0.7 + treble * 0.5);
  newVel = newVel - inkGrad * marangoni * dt;

  // ── Idea: surface ripples, orbital flow ──
  // Deep-water motion under the packets, divergence-free and fading with
  // depth: it rocks the ink below the water line back and forth.
  let below = WATER_Y - uv.y;
  if (u.config.y > 0.5 && below < 0.4) {
    let wave = surfaceWave(uv.x, time);
    newVel = newVel + wave.yz * exp(-max(below, 0.0) * 13.0) * 0.4 * (resolution.y / 288.0) * dt;
  }

  // Rescue: HEAD faded ink by 0.986 a frame at the default (half-life
  // under a second), so a drop vanished before it could sink or curl.
  // Dispersion still sets the fade, now over seconds.
  newInk = newInk * (0.999 - dispersion * 0.004);
  // Stability bound on the carried velocity (px/frame)
  let vLen = length(newVel);
  newVel = newVel * min(1.0, 24.0 / max(vLen, 1e-5));

  // Pressure (A.w) carries over as the Jacobi warm start.
  textureStore(dataTextureA, coord, vec4<f32>(newVel, clamp(newInk, 0.0, 4.0), c.a));
}
