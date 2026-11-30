// ═══════════════════════════════════════════════════════════════════
//  Liquid Warp — RK4 Advection with Analytic Strain Tensor
//  Category: interactive-mouse
//  Features: mouse-driven, held-drag, bounded-click-ripples, audio-reactive,
//            per-band-fft, rk4-advection, Cauchy-Green-deformation,
//            fold-caustics, strain-tensor, chromatic-aberration,
//            depth-aware, upgraded-rgba, semantic-alpha, aces
//  Upgraded: 2026-10-17, 2026-11-30
//  Ideas: stretch threads along the principal axis; vortex eye in high vorticity;
//         Bernoulli surface gloss; refraction caustics
//  A packing: raw velocity.xy, displacement, vorticity
// ═══════════════════════════════════════════════════════════════════
//  A carries SIM STATE (rg = velocity, b = displacement, a = vorticity) and is
//  read back next frame as dataTextureC. Display RGBA goes to writeTexture.
//
//  2026-11-30 RESCUE: the velocity state diverged (median |v| 1e7 by one second,
//  NaN and a black frame by five). The principal stretch no longer multiplies the
//  stored velocity (it lengthens the sampling displacement), forcing is injected
//  against the 0.965 retention, and loaded velocity is clamped. The strain
//  stencil now has a constant on-screen size, the noise fade is quintic, and the
//  three octave "bands" read the engine FFT bins (plasmaBuffer[1..] was never
//  written).
//
//  TWO BUGS FIXED 2026-10-17
//
//  1. Alpha was pinned at 1.0. The old line was
//
//         alpha = clamp(0.82 + 0.10*omegaVisual + 0.05*displacementMag*resolution.x, 0, 1)
//
//     which multiplies a UV-space magnitude by a PIXEL COUNT. At 1920 wide, a
//     displacement of just 0.0002 uv saturates the term, so alpha was 1.0
//     everywhere and the shader had no working transparency at any resolution.
//     The resolution factor is gone; alpha is now keyed on vorticity and
//     displacement in their own units.
//
//  2. Filtered reads of dataTextureC. `stateAt()` sampled the rgba32float state
//     through the FILTERING sampler, and it was called NINE times per pixel
//     (RK4 stages plus four finite-difference neighbours). `float32-filterable`
//     is optional on this engine (src/renderer/webgpu/device.ts), so the read is
//     invalid where the feature is absent. State now comes from exact
//     textureLoad with a hand-rolled bilinear fetch.
//
//  Two new structures, sized to keep the cost roughly where it was:
//
//    1. Analytic strain tensor — the four extra velocityField() calls that built
//       du/dx, dv/dy, du/dy, dv/dx are gone. Shear and vorticity now come from
//       four cheap exact textureLoads of the STORED velocity field plus the
//       closed-form Jacobian of the pointer and centre-rotation terms, so the
//       cursor's contribution stays exact. That removed ~4/9 of the per-pixel
//       field work (each dropped call ran three curlNoise octaves = 12
//       value-noise fetches plus four depth samples), which pays for:
//
//    2. Bounded click vortex rings — clicks emit expanding rings that inject a
//       tangential impulse and a bright rim, capped at 50 ripples and ~2.4 s.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=WarpScale, y=Turbulence, z=Stretch, w=Chroma

fn clampUV(uv: vec2<f32>) -> vec2<f32> {
  return clamp(uv, vec2<f32>(0.001), vec2<f32>(0.999));
}

fn safeNormalize(v: vec2<f32>) -> vec2<f32> {
  let len2 = dot(v, v);
  if (len2 < 1e-8) { return vec2<f32>(0.0, 0.0); }
  return v * inverseSqrt(len2);
}

fn hash12(p: vec2<f32>) -> f32 {
  let h = sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123;
  return fract(h);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  // Quintic fade: with a C1 fade the strain (and so the caustics and gloss)
  // jumped along the noise lattice and drew boxes on the surface.
  let w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  let a = hash12(i);
  let b = hash12(i + vec2<f32>(1.0, 0.0));
  let c = hash12(i + vec2<f32>(0.0, 1.0));
  let d = hash12(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn curlNoise(p: vec2<f32>) -> vec2<f32> {
  let e = 0.04;
  let dx = valueNoise(p + vec2<f32>(e, 0.0)) - valueNoise(p - vec2<f32>(e, 0.0));
  let dy = valueNoise(p + vec2<f32>(0.0, e)) - valueNoise(p - vec2<f32>(0.0, e));
  return safeNormalize(vec2<f32>(dy, -dx));
}

// Velocity state (uv per backtrace step). Each forcing is injected as *_SETTLE times the
// retention loss; with the advection mix and 0.95 damping in main, a steady state sits near
// a quarter of *_SETTLE x forcing. (HEAD injected at full strength on a gain above 1.)
const VEL_RETAIN: f32 = 0.965;
const CURRENT_SETTLE: f32 = 12.0;  // ambient curl-noise currents
const POINTER_SETTLE: f32 = 12.0;  // held vortex
const BEAT_SETTLE: f32 = 6.0;      // bass centre rotation
const RING_INJECT: f32 = 0.5;   // click rings sweep a pixel in a few frames
const VEL_MAX: f32 = 0.12;      // bound for the state, also when C holds another shader's colours
const STRETCH_REACH: f32 = 4.0; // how far principal stretch lengthens the sampling displacement
const ROT_CORE: f32 = 0.05;     // solid core of the bass rotation (a point vortex pinched a star)

// Display gains fitted to that bounded velocity range.
const OMEGA_GAIN: f32 = 0.7;
const ANISO_GAIN: f32 = 0.3;
const CAUSTIC_POWER: f32 = 2.0;
const GLOSS_SPEED: f32 = 0.01;  // speed that counts as 1 in the surface-height proxy
const GLOSS_TILT: f32 = 0.035;

fn safeVel(v: vec2<f32>) -> vec2<f32> {
  return clamp(v, vec2<f32>(-VEL_MAX), vec2<f32>(VEL_MAX));
}

fn velAt(c: vec2<i32>, maxC: vec2<i32>) -> vec2<f32> {
  return safeVel(textureLoad(dataTextureC, clamp(c, vec2<i32>(0), maxC), 0).rg);
}

// Mean of four engine FFT bins inside octave band k of 8 (extraBuffer[5..132]).
fn fftBand(k: u32) -> f32 {
  if (arrayLength(&extraBuffer) < 133u) { return 0.0; }
  let base = 5u + k * 16u;
  let sum = extraBuffer[base + 1u] + extraBuffer[base + 5u] + extraBuffer[base + 9u] + extraBuffer[base + 13u];
  return clamp(sum * 0.25, 0.0, 1.0);
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

// Exact float32 state fetch, bilinear by hand.
fn stateAt(uv: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let p = clampUV(uv) * vec2<f32>(dims);
  let maxC = dims - vec2<i32>(1);
  let f = fract(p);
  let i0 = vec2<i32>(floor(p));
  let s00 = textureLoad(dataTextureC, clamp(i0,                     vec2<i32>(0), maxC), 0);
  let s10 = textureLoad(dataTextureC, clamp(i0 + vec2<i32>(1, 0), vec2<i32>(0), maxC), 0);
  let s01 = textureLoad(dataTextureC, clamp(i0 + vec2<i32>(0, 1), vec2<i32>(0), maxC), 0);
  let s11 = textureLoad(dataTextureC, clamp(i0 + vec2<i32>(1, 1), vec2<i32>(0), maxC), 0);
  return mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);
}

fn depthGradient(uv: vec2<f32>, texel: vec2<f32>) -> vec2<f32> {
  let left  = textureSampleLevel(readDepthTexture, non_filtering_sampler, clampUV(uv - vec2<f32>(texel.x, 0.0)), 0.0).r;
  let right = textureSampleLevel(readDepthTexture, non_filtering_sampler, clampUV(uv + vec2<f32>(texel.x, 0.0)), 0.0).r;
  let up    = textureSampleLevel(readDepthTexture, non_filtering_sampler, clampUV(uv - vec2<f32>(0.0, texel.y)), 0.0).r;
  let down  = textureSampleLevel(readDepthTexture, non_filtering_sampler, clampUV(uv + vec2<f32>(0.0, texel.y)), 0.0).r;
  return vec2<f32>((right - left) / (2.0 * texel.x), (down - up) / (2.0 * texel.y));
}

struct Flow {
  velocity: vec2<f32>,
  // Jacobian of the analytic (non-advected) part: [du/dx, du/dy, dv/dx, dv/dy].
  jacobian: vec4<f32>,
};

// Velocity field plus its analytic Jacobian. The mouse and centre-rotation
// terms are differentiated in closed form; the curl-noise octaves contribute
// through the strain stencil on the stored field in main, so one call yields
// what previously took five.
fn velocityFlow(
  uv: vec2<f32>,
  texel: vec2<f32>,
  time: f32,
  warpScale: f32,
  turbulence: f32,
  mouse: vec2<f32>,
  mouseDown: f32,
  bass: f32,
  treble: f32,
  aspect: f32,
  dims: vec2<i32>,
  bands: vec3<f32>
) -> Flow {
  let previous = safeVel(stateAt(uv, dims).rg);
  let dragGradient = depthGradient(uv, texel);
  let density = clamp(length(dragGradient) * 0.02, 0.0, 0.85);

  // Octave amplitudes banded across the spectrum.
  var flow = curlNoise(uv * 3.0  + vec2<f32>( time * 0.09, -time * 0.05)) * (0.0010 + 0.0045 * turbulence + 0.0040 * bass  + 0.0030 * bands.x);
  flow += curlNoise(uv * 9.0  + vec2<f32>(-time * 0.17,  time * 0.11)) * (0.0006 + 0.0025 * turbulence + 0.0025 * treble + 0.0020 * bands.y);
  flow += curlNoise(uv * 21.0 + vec2<f32>( time * 0.29,  time * 0.23)) * (0.00025 + 0.0016 * treble + 0.0014 * bands.z);

  // ── Pointer terms, with closed-form derivatives ──────────────────────────
  let delta = (uv - mouse) * vec2<f32>(aspect, 1.0);
  let dist = length(delta);
  let decayK = 8.0 + 12.0 * warpScale;
  let envelope = exp(-dist * decayK) * mouseDown;
  let tangent = safeNormalize(vec2<f32>(-delta.y, delta.x));
  let radial = safeNormalize(delta);
  let swirlAmp = 0.0015 + 0.0100 * warpScale;
  let pullAmp = 0.0008 + 0.0040 * turbulence;
  let swirl = tangent * envelope * swirlAmp;
  let pull = -radial * envelope * pullAmp;

  let centered = (uv - vec2<f32>(0.5, 0.5)) * vec2<f32>(aspect, 1.0);
  let rmsAmp = bass * (0.0007 + 0.0035 * warpScale);
  let rc = length(centered);
  let invRc = 1.0 / max(rc, ROT_CORE);
  let rmsRotation = vec2<f32>(-centered.y, centered.x) * invRc * rmsAmp;

  let scale = 1.0 - density;
  let loss = 1.0 - VEL_RETAIN;
  let forcing = flow * CURRENT_SETTLE + (swirl + pull) * POINTER_SETTLE + rmsRotation * BEAT_SETTLE;
  let velocity = (previous * VEL_RETAIN + forcing * loss) * scale;

  // ── Analytic Jacobian of the pointer + rotation terms ────────────────────
  // For a tangential field T = amp * env(r) * (-dy, dx)/r, the derivatives
  // follow from d(env)/dr = -k*env and d(1/r)/dr = -1/r^2.
  var jac = vec4<f32>(0.0);
  if (dist > 1e-5) {
    let invR = 1.0 / dist;
    let dEnv = -decayK * envelope;
    let ux = delta.x * invR;
    let uy = delta.y * invR;

    // Swirl: (-dy, dx) * invR * env * amp
    let sA = swirlAmp;
    jac.x += sA * ( ux * dEnv * (-uy) + envelope * ( uy * ux * invR));         // du/dx
    jac.y += sA * ( uy * dEnv * (-uy) + envelope * (-invR + uy * uy * invR));  // du/dy
    jac.z += sA * ( ux * dEnv * ( ux) + envelope * ( invR - ux * ux * invR));  // dv/dx
    jac.w += sA * ( uy * dEnv * ( ux) + envelope * (-ux * uy * invR));         // dv/dy

    // Radial pull: -(dx, dy) * invR * env * amp
    let pA = -pullAmp;
    jac.x += pA * ( ux * dEnv * ux + envelope * ( invR - ux * ux * invR));
    jac.y += pA * ( uy * dEnv * ux + envelope * (-ux * uy * invR));
    jac.z += pA * ( ux * dEnv * uy + envelope * (-ux * uy * invR));
    jac.w += pA * ( uy * dEnv * uy + envelope * ( invR - uy * uy * invR));
  }

  // Centre rotation: amp * (-cy, cx)/|c| outside the core, solid body inside it.
  if (rc > ROT_CORE) {
    let cx = centered.x * invRc;
    let cy = centered.y * invRc;
    jac.x += rmsAmp * ( cy * cx * invRc);
    jac.y += rmsAmp * (-invRc + cy * cy * invRc);
    jac.z += rmsAmp * ( invRc - cx * cx * invRc);
    jac.w += rmsAmp * (-cx * cy * invRc);
  } else {
    jac.y -= rmsAmp * invRc;
    jac.z += rmsAmp * invRc;
  }

  var out: Flow;
  out.velocity = velocity;
  out.jacobian = jac * scale * vec4<f32>(aspect, 1.0, aspect, 1.0);
  return out;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let dimsI = vec2<i32>(textureDimensions(writeTexture));
  if (global_id.x >= u32(dimsI.x) || global_id.y >= u32(dimsI.y)) { return; }

  let coord = vec2<i32>(global_id.xy);
  let resolution = vec2<f32>(dimsI);
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let texel = 1.0 / resolution;
  let time = u.config.x;
  let aspect = resolution.x / max(resolution.y, 1.0);

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let warpScale = 0.35 + 1.45 * clamp(u.zoom_params.x, 0.0, 1.0);
  let turbulence = clamp(u.zoom_params.y, 0.0, 1.0);
  let stretchParam = clamp(u.zoom_params.z, 0.0, 1.0);
  let chroma = 0.2 + 1.4 * clamp(u.zoom_params.w, 0.0, 1.0);
  let mouse = u.zoom_config.yz;
  let mouseDown = clamp(u.zoom_config.w, 0.0, 1.0);
  let dt = 0.7;

  let bands = vec3<f32>(fftBand(1u), fftBand(4u), fftBand(7u));

  // ── Structure 1: one field evaluation carries its own Jacobian ───────────
  let f0 = velocityFlow(uv, texel, time, warpScale, turbulence, mouse, mouseDown, bass, treble, aspect, dimsI, bands);
  let k1 = f0.velocity;

  // RK4 stages still sample the field, but only for the velocity — the strain
  // tensor no longer needs four extra calls.
  let k2 = velocityFlow(clampUV(uv - 0.5 * dt * k1), texel, time, warpScale, turbulence, mouse, mouseDown, bass, treble, aspect, dimsI, bands).velocity;
  let k3 = velocityFlow(clampUV(uv - 0.5 * dt * k2), texel, time, warpScale, turbulence, mouse, mouseDown, bass, treble, aspect, dimsI, bands).velocity;
  let k4 = velocityFlow(clampUV(uv - dt * k3), texel, time, warpScale, turbulence, mouse, mouseDown, bass, treble, aspect, dimsI, bands).velocity;
  let departure = clampUV(uv - (dt / 6.0) * (k1 + 2.0 * k2 + 2.0 * k3 + k4));

  let advectedState = stateAt(departure, dimsI);
  var velocity = mix(safeVel(advectedState.rg), k1, 0.45 + 0.25 * bass);

  // ── Structure 2: bounded click vortex rings ──────────────────────────────
  var ringImpulse = vec2<f32>(0.0);
  var ringGlow = 0.0;
  var ringVorticity = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (age >= 0.0 && age < 2.4) {
      let d = (uv - rp.xy) * vec2<f32>(aspect, 1.0);
      let r = max(length(d), 1e-4);
      let front = r - age * 0.55;
      let env = exp(-front * front * 170.0) * exp(-age * 1.4);
      ringImpulse += safeNormalize(vec2<f32>(-d.y, d.x)) * env * (0.004 + 0.010 * warpScale);
      ringVorticity += env * 18.0;
      ringGlow += env * env;
    }
  }
  ringGlow = min(ringGlow, 1.2);
  velocity += ringImpulse * RING_INJECT;

  // ── Strain tensor: state stencil + analytic pointer Jacobian ─────────────
  // Neighbour velocities come from the STORED field (exact textureLoads, no
  // noise evaluation) on a stencil that keeps the same size on screen at any
  // working resolution, so stretch and curl measure eddies, not single texels.
  // The analytic pointer/rotation Jacobian is layered on top so the cursor's
  // contribution stays exact even though it is not yet in the stored state.
  let maxC = dimsI - vec2<i32>(1);
  let step = max(i32(resolution.y / 128.0), 1);
  let ox = vec2<i32>(step, 0);
  let oy = vec2<i32>(0, step);
  let vE = velAt(coord + ox, maxC);
  let vW = velAt(coord - ox, maxC);
  let vN = velAt(coord + oy, maxC);
  let vS = velAt(coord - oy, maxC);
  let spanX = 2.0 * f32(step) * texel.x;
  let spanY = 2.0 * f32(step) * texel.y;

  let du_dx = (vE.x - vW.x) / spanX + f0.jacobian.x;
  let du_dy = (vN.x - vS.x) / spanY + f0.jacobian.y;
  let dv_dx = (vE.y - vW.y) / spanX + f0.jacobian.z;
  let dv_dy = (vN.y - vS.y) / spanY + f0.jacobian.w;
  let shear = du_dy + dv_dx;
  let flowVorticity = dv_dx - du_dy;
  // Finite-time deformation gradient F = I - dt*J. Its Cauchy-Green tensor
  // C = FᵀF gives rotation-invariant principal stretches, unlike using the
  // single off-diagonal shear component alone.
  let f00 = 1.0 - dt * du_dx;
  let f01 = -dt * du_dy;
  let f10 = -dt * dv_dx;
  let f11 = 1.0 - dt * dv_dy;
  let c00 = f00 * f00 + f10 * f10;
  let c01 = f00 * f01 + f10 * f11;
  let c11 = f01 * f01 + f11 * f11;
  let cTrace = c00 + c11;
  let cDisc = sqrt(max((c00 - c11) * (c00 - c11) + 4.0 * c01 * c01, 0.0));
  let lambdaMax = max(0.5 * (cTrace + cDisc), 1e-6);
  let lambdaMin = max(0.5 * (cTrace - cDisc), 1e-6);
  let principalStretch = clamp(sqrt(lambdaMax), 0.6, 1.8);
  let stretchAnisotropy = clamp(log2(lambdaMax / lambdaMin) * ANISO_GAIN, 0.0, 1.0);
  let areaJacobian = f00 * f11 - f01 * f10;
  let foldCaustic = exp(-abs(areaJacobian) * 10.0) * stretchAnisotropy;
  let stretch = mix(1.0, principalStretch, stretchParam);
  // The principal stretch lengthens the sampling displacement below. Feeding it
  // back into the stored velocity gave a per-frame gain above 1.
  velocity = safeVel(velocity * (0.95 + 0.05 * mids));

  let displaced = uv - departure;
  let displacementMag = length(displaced);
  let omegaVisual = clamp(abs(flowVorticity) * OMEGA_GAIN + ringVorticity * 0.015, 0.0, 1.0);
  let warped = clampUV(uv - displaced * max(1.0 + (stretch - 1.0) * STRETCH_REACH, 0.0));

  // ── Sample the plate with velocity-aligned dispersion ────────────────────
  let principalAxis = safeNormalize(vec2<f32>(lambdaMax - c11, c01));
  let aberrationDir = safeNormalize(displaced + velocity * 0.5 + principalAxis * stretchAnisotropy * 0.01);
  let aberration = aberrationDir * displacementMag * chroma
                 * (1.6 + 1.4 * treble + stretchAnisotropy * 1.2);
  let sampleR = textureSampleLevel(readTexture, u_sampler, clampUV(warped - aberration), 0.0).r;
  let sampleG = textureSampleLevel(readTexture, u_sampler, warped, 0.0);
  let sampleB = textureSampleLevel(readTexture, u_sampler, clampUV(warped + aberration), 0.0).b;
  // ── Idea 3: Bernoulli surface gloss ──────────────────────────────────────
  // A free surface sags where the flow runs fast (eta ~ -|v|^2 / 2g). Light
  // from the upper left glints off the slopes that face it; flat water adds 0.
  let invRef = 1.0 / GLOSS_SPEED;
  let eE = dot(vE, vE) * invRef * invRef;
  let eW = dot(vW, vW) * invRef * invRef;
  let eN = dot(vN, vN) * invRef * invRef;
  let eS = dot(vS, vS) * invRef * invRef;
  let slope = vec2<f32>((eE - eW) / spanX, (eN - eS) / spanY) * GLOSS_TILT;
  let surfN = normalize(vec3<f32>(slope, 1.0));   // eta falls as |v|^2 rises
  let lightDir = normalize(vec3<f32>(-0.5, -0.6, 0.62));
  let halfDir = normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0));
  let gloss = max(pow(max(dot(surfN, halfDir), 0.0), 40.0) - pow(halfDir.z, 40.0), 0.0);
  let shade = clamp(dot(surfN, lightDir) - lightDir.z, -0.35, 0.35);

  // ── Idea 4: refraction caustics ──────────────────────────────────────────
  // A refracting surface conserves light: where the flow map squeezes area
  // (|det F| < 1) the image brightens, where it spreads it out the image dims.
  let caustic = clamp(pow(1.0 / max(abs(areaJacobian), 0.4), CAUSTIC_POWER), 0.65, 1.6);
  let warpedColor = vec3<f32>(sampleR, sampleG.g, sampleB) * caustic * (1.0 + 0.4 * shade);

  let depthSample = textureSampleLevel(readDepthTexture, non_filtering_sampler, warped, 0.0).r;
  var highlight = vec3<f32>(0.10, 0.18, 0.30) * omegaVisual
                + vec3<f32>(0.06, 0.02, 0.14) * displacementMag * 3.5;
  highlight += vec3<f32>(0.45, 0.70, 1.0) * ringGlow * (0.5 + bass * 0.6);
  let spectralFold = 0.5 + 0.5 * cos(6.28318530718 *
                     (vec3<f32>(stretchAnisotropy * 1.7 - time * 0.04)
                      + vec3<f32>(0.00, 0.31, 0.67)));
  highlight += spectralFold * foldCaustic * (0.25 + 0.35 * treble);
  // Idea 1 — threads follow the principal stretch where the fluid is pulled thin
  let threadPhase = fract(dot(uv, principalAxis) * mix(16.0, 42.0, stretchParam));
  // Gated to strongly stretched fluid; at weak anisotropy the axis wanders per pixel
  // and the lines break into dots.
  let thread = (1.0 - smoothstep(0.0, 0.07, min(threadPhase, 1.0 - threadPhase)))
             * stretchAnisotropy * smoothstep(0.18, 0.45, stretchAnisotropy);
  highlight += vec3<f32>(0.9, 0.96, 1.0) * thread * 0.28;
  // Idea 2 — vortex eye: the spin core darkens instead of only glowing
  let vortexEye = smoothstep(0.42, 0.88, omegaVisual);
  highlight *= 1.0 - vortexEye * 0.4;
  highlight += vec3<f32>(1.0, 0.95, 0.86) * gloss * 0.45;
  let finalColor = acesFilm(warpedColor + highlight);

  // ── Semantic alpha (resolution factor removed — see header) ──────────────
  let substance = clamp(omegaVisual * 0.9 + displacementMag * 25.0 + ringGlow * 0.5, 0.0, 1.0);
  let alpha = clamp(mix(sampleG.a * 0.75 + 0.15, 1.0, substance), 0.0, 1.0);
  let depthProxy = clamp(depthSample * 0.55 + displacementMag * 6.0 + omegaVisual * 0.35, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(finalColor, alpha));
  // A carries SIM STATE, not display colour.
  textureStore(dataTextureA, coord, vec4<f32>(velocity, clamp(displacementMag * 6.0, 0.0, 1.0), omegaVisual));
  textureStore(dataTextureB, coord, vec4<f32>(clamp(abs(shear) * 0.01, 0.0, 1.0),
                                              stretchAnisotropy,
                                              clamp(length(velocity) * 80.0, 0.0, 1.0), foldCaustic));
  textureStore(writeDepthTexture, coord, vec4<f32>(depthProxy, 0.0, 0.0, 1.0));
}
