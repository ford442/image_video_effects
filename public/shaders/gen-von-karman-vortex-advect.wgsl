// ═══════════════════════════════════════════════════════════════════
//  Von Kármán Vortex Street — advect + forces
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-14
//  Upgraded: 2026-12-27
//  Ideas (2026-12-27): vortex pairing (mids) and wake meander (treble) are
//         forces on the far wake only; see the display pass for the full list
//  A packing: raw (vel.x, vel.y px/frame, pressure, inflow label)
// ═══════════════════════════════════════════════════════════════════
//  Uniform inflow from the left past a solid cylinder. Velocity and the
//  inflow label (the height each parcel entered at) are advected
//  semi-Lagrangian; the pressure pass makes the flow divergence-free.

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn loadS(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

fn sampleS(pos: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let q = pos - 0.5;
  let i0 = vec2<i32>(floor(q));
  let f = fract(q);
  let a = loadS(i0, dims);
  let b = loadS(i0 + vec2<i32>(1, 0), dims);
  let c = loadS(i0 + vec2<i32>(0, 1), dims);
  let d = loadS(i0 + vec2<i32>(1, 1), dims);
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Shared with the other passes: cylinder centre (px) and radius (px).
// Rescue: the pointer was read y-down in y-up generative rows, and the
// parked off-canvas pointer (-1,-1) put the obstacle off screen.
fn obstacle(res: vec2<f32>) -> vec3<f32> {
  let m = u.zoom_config.yz;
  let onCanvas = all(m >= vec2<f32>(0.0)) && all(m <= vec2<f32>(1.0));
  let c = select(vec2<f32>(0.22, 0.5), vec2<f32>(m.x, 1.0 - m.y), onCanvas);
  let r = (0.035 + u.zoom_params.y * 0.035) * res.y;
  return vec3<f32>(c * res, r);
}

// ── Ideas: vortex pairing (mids) and wake meander (treble) ───────────
// Both are one streamfunction. Its curl, taken with the same central
// differences as the pressure pass, is a force with no divergence. It is zero
// up to four diameters behind the cylinder, so the shedding is left alone.
//   Pairing: a travelling wave at half the shedding frequency, moving with
//     the eddies. It lifts one eddy of a row and lowers the next, so the
//     two orbit and merge.
//   Meander: a slow sway, one swing in 14 s, growing downstream.
fn farPsi(q: vec2<f32>, centre: vec2<f32>, diam: f32, flow: f32, time: f32, mids: f32, treble: f32) -> f32 {
  let d = (q - centre) / diam;
  let far = smoothstep(4.0, 8.0, d.x);
  if (far <= 0.0) { return 0.0; }
  // Eddies are 0.85 / St = 4.25 diameters apart; the subharmonic is twice that.
  let phase = TAU * (d.x / 8.5 - fract(0.1 * flow / diam * time * 60.0));
  let pair = mids * 0.0034 * flow * diam * 1.35 * cos(phase) * exp(-d.y * d.y / 5.0);
  let reach = min((d.x - 4.0) * (d.x - 4.0) / 16.0, 4.0);
  let sway = treble * 0.0016 * flow * diam * reach * sin(TAU * fract(time / 14.0)) * exp(-d.y * d.y / 14.0);
  return far * (pair + sway);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  let dims = vec2<i32>(res);
  let p = vec2<i32>(gid.xy);
  if (any(p >= dims)) { return; }
  let pos = vec2<f32>(p) + 0.5;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;

  // Flow Speed -> inflow speed in px/frame (scaled to the canvas).
  let U = (0.35 + u.zoom_params.x * 0.9) * (res.y / 256.0) * (1.0 + bass * 0.5);
  // Vortex Spacing -> viscosity: thicker, rounder, wider-spaced eddies.
  let visc = 0.02 + u.zoom_params.z * 0.2;

  var ob = obstacle(res);
  // Idea — Strouhal lock-in: the cylinder heaves across the stream at the
  // natural shedding frequency f = St·U/D (St ≈ 0.2); bass sets the
  // amplitude, so a beat locks and fattens the street.
  let fShed = 0.2 * U / (2.0 * ob.z);
  let heave = sin(TAU * fShed * time * 60.0) * ob.z * (0.08 + bass * 0.5);
  ob.y += heave;

  let c = loadS(p, dims);
  var outV: vec2<f32>;
  var label: f32;
  if (c.w <= 0.0) {
    // Cold start: uniform flow, labels = entry height.
    outV = vec2<f32>(U, 0.0);
    label = pos.y / res.y;
  } else {
    let back = pos - c.xy;
    let s = sampleS(back, dims);
    outV = s.xy;
    label = s.w;
    let avg = (loadS(p + vec2<i32>(1, 0), dims).xy + loadS(p - vec2<i32>(1, 0), dims).xy
             + loadS(p + vec2<i32>(0, 1), dims).xy + loadS(p - vec2<i32>(0, 1), dims).xy) * 0.25;
    outV = mix(outV, avg, visc);
  }

  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  if (mids + treble > 0.0) {
    let flow = (0.35 + u.zoom_params.x * 0.9) * (res.y / 256.0);
    let mid = obstacle(res);
    let diam = 2.0 * mid.z;
    if (pos.x > mid.x + diam * 4.0 - 2.0) {
      let e = vec2<f32>(1.0, 0.0);
      let n = farPsi(pos + e.yx, mid.xy, diam, flow, time, mids, treble);
      let sth = farPsi(pos - e.yx, mid.xy, diam, flow, time, mids, treble);
      let est = farPsi(pos + e, mid.xy, diam, flow, time, mids, treble);
      let wst = farPsi(pos - e, mid.xy, diam, flow, time, mids, treble);
      outV += vec2<f32>(n - sth, wst - est) * 0.5;
    }
  }

  // Inflow boundary: fresh labels and uniform velocity.
  if (p.x < 2) {
    outV = vec2<f32>(U, 0.0);
    label = pos.y / res.y;
  }
  // Solid cylinder: no-slip, moves with the heave.
  let dOb = length(pos - ob.xy) - ob.z;
  if (dOb < 0.0) {
    outV = vec2<f32>(0.0, cos(TAU * fShed * time * 60.0) * TAU * fShed * ob.z * (0.08 + bass * 0.5));
  }
  let mag = length(outV);
  outV = select(outV, outV * (3.0 * U / mag), mag > 3.0 * U);
  textureStore(dataTextureA, p, vec4<f32>(outV, c.z, max(label, 1e-4)));
}
