// ═══════════════════════════════════════════════════════════════════
//  Lenia 2.0 — step
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Ideas: true radial shell kernels per species (ring, disk, Gaussian,
//         four-armed cross) over a 4-ring × 8-angle stencil; spore rain
//         that re-inoculates bare ground so the world never goes extinct
//  A packing: raw four-species state (R, G, B, A masses, 0..1)
// ═══════════════════════════════════════════════════════════════════
//  One Lenia substep: A += dt · G(K * A); the graph repeats it twice per
//  frame at half the step. The render pass shades the state without
//  changing it.

#include "_prelude.wgsl"

const SUBSTEPS: f32 = 2.0;
const SIGK: f32 = 1.1; // growth-bell width scale (1.0 sparse, 1.3+ one species tiles the dish)

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn loadS(p: vec2<i32>, size: vec2<i32>) -> vec4<f32> {
  // Wrapped (toroidal) world, as in Lenia.
  return textureLoad(dataTextureC, (p % size + size) % size, 0);
}

fn bell(x: f32, m: f32, s: f32) -> f32 {
  let a = (x - m) / s;
  return exp(-0.5 * a * a);
}

// Radial profile of species s at q = r / R (0..1), angle th.
fn kprofile(s: i32, q: f32, th: f32) -> f32 {
  if (s == 0) { return bell(q, 0.55, 0.16); }                 // ring
  if (s == 1) { return 1.0 - smoothstep(0.75, 1.0, q); }       // disk
  if (s == 2) { return exp(-q * q / (2.0 * 0.4 * 0.4)); }      // Gaussian
  return bell(q, 0.6, 0.2) * (0.25 + 0.75 * abs(cos(2.0 * th))); // cross
}

// U for all four species: each uses its own kernel and radius.
fn potential(coord: vec2<i32>, size: vec2<i32>, R: f32, jit: f32) -> vec4<f32> {
  var u_ = vec4<f32>(0.0);
  for (var s = 0; s < 4; s++) {
    let Rs = R * (0.8 + f32(s) * 0.15);
    var acc = 0.0;
    var wsum = 0.0;
    for (var ring = 0; ring < 4; ring++) {
      let q = (f32(ring) + 0.75) / 4.0;
      for (var a = 0; a < 8; a++) {
        // Per-pixel stencil rotation: a fixed 45° stencil leaves moiré stripes.
        let th = (f32(a) + f32(ring) * 0.5 + jit) * 0.785398;
        let off = vec2<i32>(round(vec2<f32>(cos(th), sin(th)) * q * Rs));
        let w = kprofile(s, q, th) * q;   // q: area of the ring
        acc += loadS(coord + off, size)[s] * w;
        wsum += w;
      }
    }
    u_[s] = acc / max(wsum, 1e-4);
  }
  return u_;
}

fn species_interaction(species_a: f32, species_b: f32) -> f32 {
  let ia = i32(clamp(species_a, 0.0, 1.0) * 3.99);
  let ib = i32(clamp(species_b, 0.0, 1.0) * 3.99);
  if (ia == ib) { return 0.0; }
  if ((ia == 0 && ib == 1) || (ia == 1 && ib == 2) || (ia == 2 && ib == 3) || (ia == 3 && ib == 0)) {
    return 0.08;
  }
  return -0.04;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let res = u.config.zw;
  if (id.x >= u32(res.x) || id.y >= u32(res.y)) { return; }
  let coord = vec2<i32>(id.xy);
  let size = vec2<i32>(res);
  let pix = vec2<f32>(id.xy) + 0.5;
  let uv = pix / res;
  let time = u.config.x;
  let sc = res.y / 360.0;

  var state = loadS(coord, size);
  // Fresh C: noise patches, which is what Lenia creatures grow out of.
  if (dot(state, vec4<f32>(1.0)) == 0.0) {
    let cell = floor(pix / (28.0 * sc));
    let on = step(0.8, hash21(cell));
    let sp = i32(hash21(cell + 5.0) * 4.0);
    var v = vec4<f32>(0.0);
    v[sp] = on * hash21(pix) * 0.9;
    state = v;
  }

  // The sparse ring stencil cannot see pixel-scale noise, so it would
  // grow speckle; a light 3x3 smoothing of the state damps it.
  var blur = state * 4.0;
  blur += (loadS(coord + vec2<i32>(1, 0), size) + loadS(coord - vec2<i32>(1, 0), size)
         + loadS(coord + vec2<i32>(0, 1), size) + loadS(coord - vec2<i32>(0, 1), size)) * 2.0;
  blur += loadS(coord + vec2<i32>(1, 1), size) + loadS(coord - vec2<i32>(1, 1), size)
        + loadS(coord + vec2<i32>(1, -1), size) + loadS(coord - vec2<i32>(1, -1), size);
  state = mix(state, blur / 16.0, 0.5);

  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let globalGrowth = u.zoom_params.x;
  let R = (6.0 + u.zoom_params.y * 30.0) * sc;
  let dt = (0.04 + u.zoom_params.z * 0.18) / SUBSTEPS;
  let crossMix = u.zoom_params.w;

  let U = potential(coord, size, R, hash21(pix * 0.731 + vec2<f32>(fract(time * 7.13) * 97.0)));
  // Lenia growth: narrow bells. Bass nudges mu a little (denser on the beat).
  let muKick = bass * 0.01;
  var growth = vec4<f32>(
    bell(U.r, 0.15 + globalGrowth * 0.06 + muKick, 0.017 * SIGK),
    bell(U.g, 0.17 + globalGrowth * 0.05 + muKick, 0.02 * SIGK),
    bell(U.b, 0.13 + globalGrowth * 0.06 + muKick, 0.02 * SIGK),
    bell(U.a, 0.16 + globalGrowth * 0.05 + muKick, 0.022 * SIGK)
  ) * 2.0 - 1.0;

  var inter = vec4<f32>(0.0);
  inter.r = species_interaction(state.r, state.g) + species_interaction(state.r, state.b) + species_interaction(state.r, state.a);
  inter.g = species_interaction(state.g, state.r) + species_interaction(state.g, state.b) + species_interaction(state.g, state.a);
  inter.b = species_interaction(state.b, state.r) + species_interaction(state.b, state.g) + species_interaction(state.b, state.a);
  inter.a = species_interaction(state.a, state.r) + species_interaction(state.a, state.g) + species_interaction(state.a, state.b);
  growth += inter * 0.5;

  var newState = state + dt * growth;
  newState = mix(newState, newState.gbra, crossMix * 0.03 / SUBSTEPS);

  // Pointer feeds (generative rows are y-up).
  let aspect = res.x / res.y;
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let md = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  if (u.zoom_config.w > 0.5 && md < 0.12) {
    newState += vec4<f32>(0.3, 0.25, 0.35, 0.2) * (hash21(pix + time) * smoothstep(0.12, 0.0, md)) * 0.5;
  }
  let rc = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rc; i++) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 0.5) {
      let rr = length((uv - vec2<f32>(rp.x, 1.0 - rp.y)) * vec2<f32>(aspect, 1.0));
      var seedV = vec4<f32>(0.0);
      seedV[i % 4u] = 1.0;
      newState += seedV * smoothstep(0.08, 0.0, rr) * hash21(pix * 1.3 + rp.z) * 0.5;
    }
  }

  // ── Idea: spore rain ──────────────────────────────────────────────
  // Every 6 s a few cells of bare ground get a fresh noise patch, so the
  // dish never empties for good.
  let epoch = floor(time / 6.0);
  let cell = floor(pix / (24.0 * sc));
  if (hash21(cell + epoch * 1.7) > 0.992 && dot(state, vec4<f32>(1.0)) < 0.02) {
    var v = vec4<f32>(0.0);
    v[i32(hash21(cell + epoch) * 4.0)] = hash21(pix + epoch) * 0.8;
    newState += v * 0.25;
  }

  textureStore(dataTextureA, coord, clamp(newState, vec4<f32>(0.0), vec4<f32>(1.0)));
}
