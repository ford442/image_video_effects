// ═══════════════════════════════════════════════════════════════════
//  Lenia 2.0 - Multi-Species
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-13 (prev 2026-11-19, 2026-09-14)
//  Ideas (2026-12-13, multipass): true radial shell kernels and spore rain
//         in gen-lenia-2-step; iso-mass contour etching; bioluminescent halo
//  Ideas (earlier): growth-field membranes; mass-field gel relief; cytoplasm cores; competition furrows
//  Graph: step (gen-lenia-2-step, repeat 2) -> this pass (shade only; A untouched)
//  A packing: raw sim state (species R, G, B, A masses) written by the step pass; ACES display RGBA on writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Global Growth, y=Kernel Radius, z=Evolution Speed, w=Cross-Species Mix

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Bell growth function (species-specific peak & width)
fn bell(x: f32, peak: f32, width: f32) -> f32 {
  return exp(-pow((x - peak) / width, 2.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn load_state(pixel: vec2<i32>, size: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), size - vec2<i32>(1)), 0);
}

// 4x4 predator-prey interaction matrix
fn species_interaction(species_a: f32, species_b: f32) -> f32 {
  let sa = clamp(species_a, 0.0, 1.0);
  let sb = clamp(species_b, 0.0, 1.0);
  let ia = i32(sa * 3.99);
  let ib = i32(sb * 3.99);
  if (ia == ib) { return 0.0; }
  if ((ia == 0 && ib == 1) || (ia == 1 && ib == 2) || (ia == 2 && ib == 3) || (ia == 3 && ib == 0)) {
    return 0.08;
  }
  return -0.04;
}

// DNA-based color mapping from species traits
fn species_to_color(dna: vec4<f32>) -> vec3<f32> {
  let avg = (dna.r + dna.g + dna.b + dna.a) * 0.25;
  let dominance = vec4<f32>(dna.r - avg, dna.g - avg, dna.b - avg, dna.a - avg);
  var c = vec3<f32>(0.0);
  c = c + vec3<f32>(1.0, 0.2, 0.1) * clamp(dominance.r, 0.0, 1.0);
  c = c + vec3<f32>(0.2, 1.0, 0.3) * clamp(dominance.g, 0.0, 1.0);
  c = c + vec3<f32>(0.1, 0.4, 1.0) * clamp(dominance.b, 0.0, 1.0);
  c = c + vec3<f32>(0.8, 0.3, 1.0) * clamp(dominance.a, 0.0, 1.0);
  return clamp(c, vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let res = u.config.zw;
  if (id.x >= u32(res.x) || id.y >= u32(res.y)) { return; }
  let coord = vec2<i32>(id.xy);
  let size = vec2<i32>(i32(res.x), i32(res.y));
  let uv = (vec2<f32>(id.xy) + vec2<f32>(0.5)) / res;
  // The step pass (graph repeat 2) advanced the state; this pass shades it
  // and leaves A alone, so it carries to the next frame.
  let newState = load_state(coord, size);
  let time = u.config.x;
  let audioBass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let audioMid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let audioHigh = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  // Rescue: generative rows are y-up, the pointer is y-down.
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let globalGrowth = u.zoom_params.x;
  let sc = res.y / 360.0;
  let kernelRadius = (6.0 + u.zoom_params.y * 30.0) * sc;
  let crossMix = u.zoom_params.w;
  // A light potential for the membrane and core shading (the step pass
  // owns the real kernels). Ring average at 0.6 R, 8 taps per species.
  var conv = vec4<f32>(0.0);
  for (var i: i32 = 0; i < 8; i = i + 1) {
    let a = f32(i) * 0.785398 + 0.39;
    conv += load_state(coord + vec2<i32>(round(vec2<f32>(cos(a), sin(a)) * kernelRadius * 0.6)), size);
  }
  conv = conv * 0.125;
  let growthField = vec4<f32>(
    bell(conv.r, 0.15 + globalGrowth * 0.06, 0.03),
    bell(conv.g, 0.17 + globalGrowth * 0.05, 0.04),
    bell(conv.b, 0.13 + globalGrowth * 0.06, 0.035),
    bell(conv.a, 0.16 + globalGrowth * 0.05, 0.035)) * 2.0 - 1.0;
  let state = newState;
  var interactions = vec4<f32>(0.0);
  interactions.r = species_interaction(state.r, state.g) + species_interaction(state.r, state.b) + species_interaction(state.r, state.a);
  interactions.g = species_interaction(state.g, state.r) + species_interaction(state.g, state.b) + species_interaction(state.g, state.a);
  interactions.b = species_interaction(state.b, state.r) + species_interaction(state.b, state.g) + species_interaction(state.b, state.a);
  interactions.a = species_interaction(state.a, state.r) + species_interaction(state.a, state.g) + species_interaction(state.a, state.b);

  // DNA-based color remapping
  let dnaColor = species_to_color(newState);
  var finalColor = mix(newState.rgb, dnaColor, 0.35);

  // Chromatic dispersion samples neighboring simulation state, not source media.
  let chrStrength = 0.004 + audioBass * 0.008;
  let chrPx = max(1, i32(chrStrength * res.y));
  let chrR = load_state(coord + vec2<i32>(chrPx, 0), size).r;
  let chrG = load_state(coord + vec2<i32>(0, chrPx), size).g;
  let chrB = load_state(coord + vec2<i32>(-chrPx, chrPx / 2), size).b;
  let chrColor = vec3<f32>(chrR, chrG, chrB);
  finalColor = mix(finalColor, chrColor, 0.2 + audioBass * 0.15);

  // ── Idea 1: growth-field membranes ──
  // Where a species' growth mapping G(U) crosses zero the creature is at its wall:
  // inside grows, outside decays. Brighter on the advancing front (dM/dt > 0).
  let speciesHue = array<vec3<f32>, 4>(
    vec3<f32>(1.0, 0.25, 0.12), vec3<f32>(0.25, 1.0, 0.35),
    vec3<f32>(0.15, 0.45, 1.0), vec3<f32>(0.85, 0.35, 1.0)
  );
  var membrane = vec3<f32>(0.0);
  var membraneCov = 0.0;
  let wallWidth = 0.10 + crossMix * 0.08;
  for (var s: i32 = 0; s < 4; s = s + 1) {
    let g = growthField[s];
    let present = smoothstep(0.03, 0.18, conv[s]);
    let wall = exp(-(g / wallWidth) * (g / wallWidth)) * present;
    let front = 0.55 + 0.45 * smoothstep(0.0, 0.3, g);
    membrane = membrane + speciesHue[s] * wall * front;
    membraneCov = max(membraneCov, wall);
  }

  // ── Idea: cytoplasm cores — the peak of G(U), which the wall throws away ──
  var cyto = vec3<f32>(0.0);
  for (var s: i32 = 0; s < 4; s = s + 1) {
    let core = smoothstep(0.35, 0.9, growthField[s]) * smoothstep(0.06, 0.22, state[s]);
    cyto = cyto + speciesHue[s] * core;
  }

  // ── Idea 2: mass-field gel relief ──
  // Total mass gradient from 4 exact neighbour loads gives a creature normal;
  // thick bodies absorb light per Beer-Lambert through their DNA colour.
  let reliefPx = max(1, i32(kernelRadius * 0.35));
  let mL = dot(load_state(coord - vec2<i32>(reliefPx, 0), size), vec4<f32>(0.25));
  let mR = dot(load_state(coord + vec2<i32>(reliefPx, 0), size), vec4<f32>(0.25));
  let mD = dot(load_state(coord - vec2<i32>(0, reliefPx), size), vec4<f32>(0.25));
  let mU = dot(load_state(coord + vec2<i32>(0, reliefPx), size), vec4<f32>(0.25));
  let normal = normalize(vec3<f32>((mL - mR) * 6.0, (mD - mU) * 6.0, 1.0));
  let lightDir = normalize(vec3<f32>((mouse - vec2<f32>(0.5)) * 1.5 + vec2<f32>(-0.35, -0.45), 0.8));
  let diffuse = max(dot(normal, lightDir), 0.0);
  let halfV = normalize(lightDir + vec3<f32>(0.0, 0.0, 1.0));
  let spec = pow(max(dot(normal, halfV), 0.0), 48.0) * (0.25 + audioHigh * 0.9);

  let density = dot(newState, vec4<f32>(0.25));
  // ── Idea: competition furrows — negative cross-species terms darken the overlap ──
  let suppress = max(-interactions.r, 0.0) + max(-interactions.g, 0.0) + max(-interactions.b, 0.0) + max(-interactions.a, 0.0);
  let furrow = clamp(suppress * 8.0, 0.0, 1.0) * smoothstep(0.06, 0.22, density);
  let thickness = density * 3.0;
  let absorb = exp(-thickness * (vec3<f32>(1.0) - dnaColor) * 1.2);
  var litColor = finalColor * (0.7 + 0.5 * diffuse) * mix(vec3<f32>(1.0), absorb, 0.5);
  litColor = litColor + vec3<f32>(spec) * smoothstep(0.02, 0.12, density);
  litColor = litColor + membrane * (0.45 + audioMid * 0.5);
  litColor = litColor + cyto * 0.32;
  litColor = litColor * (1.0 - furrow * 0.55);

  // ── Idea (2026-12-13): iso-mass contour etching ──
  // Fine topographic lines at fixed mass levels, like a stained slide under
  // a microscope; they crowd on steep flanks and open out on plateaus.
  let lvl = density * 9.0;
  let etch = smoothstep(0.08, 0.0, abs(fract(lvl) - 0.5) - 0.42) * smoothstep(0.03, 0.12, density);
  litColor = litColor * (1.0 - etch * 0.35) + dnaColor * etch * 0.25;

  // ── Idea (2026-12-13): bioluminescent halo ──
  // A wide 12-tap gather of creature mass glows into the dark agar around
  // each creature, tinted by whoever is nearby.
  var halo = vec3<f32>(0.0);
  for (var i: i32 = 0; i < 12; i = i + 1) {
    let a = f32(i) * 2.39996;
    let r = kernelRadius * (0.5 + 1.2 * sqrt((f32(i) + 0.5) / 12.0));
    let h = load_state(coord + vec2<i32>(round(vec2<f32>(cos(a), sin(a)) * r)), size);
    halo += species_to_color(h) * dot(h, vec4<f32>(0.25));
  }
  litColor += halo / 12.0 * (1.0 - smoothstep(0.02, 0.15, density)) * (0.6 + audioBass * 0.5);

  let display = acesToneMap(litColor * 1.25);
  let alpha = clamp(density * 1.35 + membraneCov * 0.35, 0.0, 0.96);
  let depth = clamp(density + membraneCov * 0.05, 0.0, 1.0);
  textureStore(writeTexture, id.xy, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
