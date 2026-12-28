// ═══════════════════════════════════════════════════════════════════
//  Lenia 2.0 - Multi-Species
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-28 (prev 2026-12-13, 2026-11-19, 2026-09-14)
//  Ideas (2026-12-28, shade pass only): pressed membranes — one pale seam where two species
//         meet with equal mass (mids); spore prints — dusty rings round the cells the step
//         pass's spore rain is landing on (treble); loop scratch — the inoculating loop's
//         scrape, in the clicked species' colour, healing over 5 s (click); broth drop — a
//         meniscus at the feeding radius (hold)
//  Ideas (2026-12-13, multipass): true radial shell kernels and spore rain
//         in gen-lenia-2-step; iso-mass contour etching; bioluminescent halo
//  Ideas (earlier): growth-field membranes; mass-field gel relief; cytoplasm cores; competition furrows
//  Graph: step (gen-lenia-2-step, repeat 2) -> this pass (shade only; A untouched)
//  A packing: raw sim state (species R, G, B, A masses) written by the step pass; ACES display RGBA on writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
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

// The step pass's hash (gen-lenia-2-step.wgsl hash21), so this pass can tell where its spore
// rain lands. Keep in step with it.
fn stepHash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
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
  // Generative rows are y-up, the pointer is y-down: genPointerUv() is the pixel under it.
  let mouse = genPointerUv();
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
  let sL = load_state(coord - vec2<i32>(reliefPx, 0), size);
  let sR = load_state(coord + vec2<i32>(reliefPx, 0), size);
  let sD = load_state(coord - vec2<i32>(0, reliefPx), size);
  let sU = load_state(coord + vec2<i32>(0, reliefPx), size);
  let mL = dot(sL, vec4<f32>(0.25));
  let mR = dot(sR, vec4<f32>(0.25));
  let mD = dot(sD, vec4<f32>(0.25));
  let mU = dot(sU, vec4<f32>(0.25));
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

  // ── Ideas (2026-12-28). Each waits for its input (a band, a click, a hold), so a silent,
  // untouched frame is the frame it was. Their light is summed in `added`, clamped, and goes
  // through the same tone curve. A is not written.
  var added = vec3<f32>(0.0);
  var addedCov = 0.0;
  let aspectX = res.x / res.y;
  let pix = vec2<f32>(id.xy) + 0.5;

  // Pressed membranes: where two species meet with the same mass, their walls lie flat against
  // each other. Masses are averaged over the relief taps first, so two colonies that touch
  // without mixing still share a border zone. The seam is the zero line of (mass i − mass j);
  // dividing by that difference's own gradient gives the distance to the line in pixels, so it
  // is one width on steep and shallow flanks alike.
  let gMid = smoothstep(0.0, 0.3, audioMid);
  if (gMid > 0.0) {
    let near5 = (state + sL + sR + sD + sU) * 0.2;
    let gx = (sR - sL) / f32(2 * reliefPx);
    let gy = (sU - sD) / f32(2 * reliefPx);
    for (var i: i32 = 0; i < 3; i = i + 1) {
      for (var j: i32 = i + 1; j < 4; j = j + 1) {
        let both = smoothstep(0.02, 0.08, min(near5[i], near5[j]));
        if (both > 0.0) {
          let slope = length(vec2<f32>(gx[i] - gx[j], gy[i] - gy[j]));
          let distPx = abs(near5[i] - near5[j]) / max(slope, 1e-4);
          let seam = (1.0 - smoothstep(0.6 * sc + 0.4, 1.6 * sc + 1.0, distPx)) * both;
          added += (mix(speciesHue[i], speciesHue[j], 0.5) * 0.7 + vec3<f32>(0.55)) * seam * gMid * 0.9;
          addedCov = max(addedCov, seam * gMid);
        }
      }
    }
  }

  // Spore prints: the step pass rains spores on the 24 px cells whose hash passes 0.992 in the
  // current 6 s epoch. A dropped spore mass leaves a print: fine rings of dust that spread from
  // the cell and thin out as the epoch runs, in the landing species' colour, on bare agar only.
  let gTreble = smoothstep(0.0, 0.3, audioHigh);
  if (gTreble > 0.0 && density < 0.1) {
    let epoch = floor(time / 6.0);
    let run = fract(time / 6.0);
    let cellPx = 24.0 * sc;
    let myCell = floor(pix / cellPx);
    var print = vec3<f32>(0.0);
    for (var j: i32 = -2; j <= 2; j = j + 1) {
      for (var i: i32 = -2; i <= 2; i = i + 1) {
        let c = myCell + vec2<f32>(f32(i), f32(j));
        if (stepHash21(c + epoch * 1.7) > 0.992) {
          let dist = length(pix - (c + 0.5) * cellPx) / cellPx;
          let reach = 0.55 + 1.4 * run;
          let ring = pow(0.5 + 0.5 * cos((dist - run * 1.1) * 6.2831853 * 3.2), 3.0);
          let body = smoothstep(reach + 0.12, reach - 0.15, dist) * smoothstep(0.45, 0.62, dist);
          let fade = smoothstep(0.0, 0.05, run) * (1.0 - run) * (1.0 - run);
          print += mix(speciesHue[i32(stepHash21(c + epoch) * 4.0)], vec3<f32>(0.8), 0.45) * ring * body * fade;
        }
      }
    }
    let dust = 0.45 + 0.55 * hash21(pix);
    let bare = 1.0 - smoothstep(0.02, 0.1, density);
    added += print * dust * bare * gTreble * 0.55;
    addedCov = max(addedCov, min(dot(print, vec3<f32>(0.33)), 1.0) * bare * gTreble * 0.5);
  }

  // Loop scratch: a click inoculates species i % 4 (step pass). The wire loop drags a short
  // curved scrape through the agar: a groove in that species' colour with a pale raised lip on
  // one side. The agar closes over it in 5 s.
  let rc = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rc; i = i + 1u) {
    let start = u.ripples[i].z;
    let age = time - start;
    if (start > 0.0 && age >= 0.0 && age < 5.0) {
      let rel = (uv - genRippleUv(i)) * vec2<f32>(aspectX, 1.0);
      if (dot(rel, rel) < 0.02) {
        let th = hash21(vec2<f32>(start, f32(i) + 3.0)) * 6.2831853;
        let along = rel.x * cos(th) + rel.y * sin(th);
        let across = rel.y * cos(th) - rel.x * sin(th) - along * along * 4.5;
        let taper = 1.0 - smoothstep(0.05, 0.085, abs(along));
        let w = 0.0032 * (0.6 + 0.4 * taper);
        let groove = exp(-across * across / (w * w)) * taper;
        let lip = exp(-(across - 2.2 * w) * (across - 2.2 * w) / (w * w)) * taper;
        let heal = (1.0 - age / 5.0) * (1.0 - age / 5.0) * smoothstep(0.0, 0.12, age);
        added += (speciesHue[i % 4u] * groove * 0.85 + vec3<f32>(0.7, 0.72, 0.68) * lip * 0.35) * heal;
        addedCov = max(addedCov, groove * heal);
      }
    }
  }

  // Broth drop: the held pointer feeds inside 0.12 (step pass). That feed is a drop standing on
  // the agar. Its edge is a thin meniscus, brighter on the side the light comes from, and the
  // wet gel inside it glints more.
  if (u.zoom_config.w > 0.5) {
    let toDrop = (uv - mouse) * vec2<f32>(aspectX, 1.0);
    let md = length(toDrop);
    if (md < 0.14) {
      let edge = (md - 0.12) / 0.0035;
      let side = 0.5 + 0.5 * dot(toDrop / max(md, 1e-4), normalize(lightDir.xy + vec2<f32>(1e-4)));
      let meniscus = exp(-edge * edge) * (0.25 + 0.75 * side);
      let wet = 1.0 - smoothstep(0.112, 0.12, md);
      added += vec3<f32>(0.7, 0.85, 1.0) * meniscus * 0.6 + vec3<f32>(spec) * wet * 1.5 * smoothstep(0.02, 0.12, density)
             + vec3<f32>(0.02, 0.035, 0.05) * wet;
      addedCov = max(addedCov, meniscus * 0.6 + wet * 0.08);
    }
  }
  litColor += min(added, vec3<f32>(2.0));

  let display = acesToneMap(litColor * 1.25);
  let alpha = clamp(density * 1.35 + membraneCov * 0.35 + addedCov * 0.3, 0.0, 0.96);
  let depth = clamp(density + membraneCov * 0.05, 0.0, 1.0);
  textureStore(writeTexture, id.xy, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
