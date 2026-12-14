// ═══════════════════════════════════════════════════════════════════
//  Quantum Singularity-Forge — Keplerian disk field
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation
//  Complexity: Medium
//  Created: 2026-12-14
//  A packing: rgb = previous display frame (passed through untouched),
//             w = hot-gas density on a polar disk map (x = azimuth, y = radius)
// ═══════════════════════════════════════════════════════════════════
//  Persistent accretion-disk gas. Every texel is one cell of a polar map
//  of the disk plane: column = azimuth θ in [0, 2π), row = radius in
//  [0.3, 2.6]. Each frame the gas is advected by Keplerian shear
//  (Ω ∝ r^-3/2, so inner rings lap the outer ones and any clump winds into
//  a trailing spiral arm), drifts slowly inward, and cools. Magnetic flares
//  seed hot clumps (more on the bass), and a click tears a star apart into
//  a long tidal-disruption stream. The render pass samples this map where
//  rays hit the disk and where they cross the plunging region.

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;
const R_IN: f32 = 0.3;
const R_OUT: f32 = 2.6;

fn hash11(x: f32) -> f32 {
  return fract(sin(x * 127.1 + 17.3) * 43758.5453);
}

// Bilinear read of the field, wrapped in azimuth and clamped in radius.
fn fieldAt(cell: vec2<f32>, dims: vec2<i32>) -> f32 {
  let c = cell - 0.5;
  let i = floor(c);
  let f = c - i;
  let x0 = ((i32(i.x) % dims.x) + dims.x) % dims.x;
  let x1 = (x0 + 1) % dims.x;
  let y0 = clamp(i32(i.y), 0, dims.y - 1);
  let y1 = clamp(i32(i.y) + 1, 0, dims.y - 1);
  let a = textureLoad(dataTextureC, vec2<i32>(x0, y0), 0).w;
  let b = textureLoad(dataTextureC, vec2<i32>(x1, y0), 0).w;
  let cc = textureLoad(dataTextureC, vec2<i32>(x0, y1), 0).w;
  let d = textureLoad(dataTextureC, vec2<i32>(x1, y1), 0).w;
  return mix(mix(a, b, f.x), mix(cc, d, f.x), f.y);
}

// Angular distance on the circle.
fn dAng(a: f32, b: f32) -> f32 {
  let d = abs(a - b);
  return min(d, TAU - d);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dimsU = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dimsU.x || gid.y >= dimsU.y) { return; }
  let dims = vec2<i32>(dimsU);
  let coord = vec2<i32>(gid.xy);
  let fdims = vec2<f32>(dimsU);
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;

  let zparams = clamp(u.zoom_params, vec4<f32>(0.0), vec4<f32>(1.0));
  let accretionSpeed = mix(0.1, 2.0, zparams.y);
  let ejectionRate = mix(0.0, 1.0, zparams.z);

  let cellUV = (vec2<f32>(gid.xy) + 0.5) / fdims;
  let theta = cellUV.x * TAU;
  let r = mix(R_IN, R_OUT, cellUV.y);

  // Keplerian shear: angular speed matches the torus spin at r = 1.2 and
  // scales as r^-3/2. The gas orbits toward -θ (the Doppler pass beams
  // along (z, 0, -x)), so the upstream cell lies at +Ω. ~60 fps assumed.
  let omega = accretionSpeed / 60.0 * pow(1.2 / r, 1.5);
  // Slow radial infall (viscous drift), faster near the inner edge.
  let vr = 0.0009 * (0.5 + accretionSpeed) * (1.0 + 0.6 / r);
  let srcTheta = theta + omega;
  let srcR = r + vr;
  let srcCell = vec2<f32>(srcTheta / TAU * fdims.x, (srcR - R_IN) / (R_OUT - R_IN) * fdims.y);
  var h = fieldAt(srcCell, dims);

  // Radiative cooling; hotter inner gas holds its heat a little longer.
  h = h * (0.988 + 0.008 * (1.0 - cellUV.y));

  // Idea: magnetic-reconnection flares. A few clumps per second ignite at
  // hashed spots in the disk band; the bass makes them bigger and brighter.
  let slot = floor(time * 4.0);
  let age = fract(time * 4.0);
  for (var k: i32 = 0; k < 2; k = k + 1) {
    let s = slot * 2.0 + f32(k);
    let ft = hash11(s) * TAU;
    let fr = mix(0.85, 2.2, hash11(s + 7.7));
    let rad = 0.06 + 0.05 * bass;
    let dx = dAng(theta, ft) * fr;
    let dy = r - fr;
    let g = exp(-(dx * dx + dy * dy) / (rad * rad));
    h = h + g * (0.2 + 0.5 * bass) * (1.0 - age);
  }

  // Idea: tidal-disruption streams. A click flings a star in at the
  // clicked azimuth; it is torn into a long arc at the outer disk that the
  // shear then stretches and wraps. Ejection Rate scales the stellar mass.
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let rAge = time - rp.z;
    if (rAge < 0.0 || rAge > 0.5) { continue; }
    let ct = rp.x * TAU;
    let cr = mix(1.1, 2.2, 1.0 - rp.y);
    let along = dAng(theta, ct);
    let arc = exp(-along * along / 0.35) * exp(-pow((r - cr) / 0.05, 2.0));
    h = h + arc * (0.12 + 0.3 * ejectionRate) * (1.0 - rAge * 2.0);
  }

  // Gas inside the horizon is gone.
  h = h * smoothstep(R_IN, R_IN + 0.08, r);
  h = clamp(h, 0.0, 4.0);

  let prev = textureLoad(dataTextureC, coord, 0);
  textureStore(dataTextureA, coord, vec4<f32>(prev.rgb, h));
}
