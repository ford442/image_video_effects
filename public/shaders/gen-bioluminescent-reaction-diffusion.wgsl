// ═══════════════════════════════════════════════════════════════════
//  Bioluminescent Reaction-Diffusion
//  Category: generative
//  Features: mouse-driven, audio-reactive, simulation, upgraded-rgba,
//            chromatic-species, temporal-mutation, depth-scaled-glow
//  Complexity: Medium
//  Upgraded: 2026-09-27, 2026-10-25, 2026-12-13
//  Ideas (2026-12-13, multipass): step pass (repeat 3) with a predator
//         species in A.w, ocean-current advection and a morphology regime
//         map; amber predator sparks where P grazes a live colony
//  Ideas (earlier): luciferin quench from stored B-age; excitation flash on advancing B fronts;
//         pointer wake resets local luciferin-age for an unquenched glow trail;
//         quorum-sensing ignition flash at local B concentration maxima;
//         substrate veins on |grad A|; quenched-core bleach
//  Graph: step (gen-bioluminescent-reaction-diffusion-step, repeat 3) -> this pass
//  A packing: raw (A, B, luciferin-age, P predator), passed through from C
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn loadStateClamped(coord: vec2<i32>, maxCoord: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), maxCoord), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  let maxCoord = vec2<i32>(resolution) - vec2<i32>(1);
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // The four legacy controls now drive the named mechanisms directly.
  let intensity = mix(0.45, 1.80, clamp(u.zoom_params.x, 0.0, 1.0));
  // Simulation Speed, Spatial Scale and Mouse Influence (zoom_params.yzw)
  // drive the step pass.

  // The step pass (graph repeat 3) already advanced the simulation; this
  // pass shades it and carries the state forward unchanged.
  let center = loadStateClamped(coord, maxCoord);
  let finalA = center.x;
  let finalB = center.y;
  let luciferinAge = center.z;
  let predator = center.w;
  let nR = loadStateClamped(coord + vec2<i32>(1, 0), maxCoord);
  let nL = loadStateClamped(coord + vec2<i32>(-1, 0), maxCoord);
  let nU = loadStateClamped(coord + vec2<i32>(0, 1), maxCoord);
  let nD = loadStateClamped(coord + vec2<i32>(0, -1), maxCoord);
  let nNE = loadStateClamped(coord + vec2<i32>(1, 1), maxCoord);
  let nSW = loadStateClamped(coord + vec2<i32>(-1, -1), maxCoord);
  let nSE = loadStateClamped(coord + vec2<i32>(1, -1), maxCoord);
  let nNW = loadStateClamped(coord + vec2<i32>(-1, 1), maxCoord);

  let video_color = textureLoad(readTexture, coord, 0);
  let quench = 1.0 - smoothstep(0.35, 0.95, luciferinAge) * 0.55;

  textureStore(dataTextureA, coord, center);

  let concDiff = clamp(finalA - finalB, 0.0, 1.0);
  let fftBin = min(u32(concDiff * 8.0), 7u) + 1u;
  // Rescue: plasmaBuffer holds one vec4, so plasmaBuffer[1..8] read nothing.
  // Use the band's FFT bins in extraBuffer[5..132] (16 bins per band).
  let binBase = 5u + (fftBin - 1u) * 16u;
  let spectralVoice = clamp((extraBuffer[binBase] + extraBuffer[binBase + 4u] + extraBuffer[binBase + 8u]) / 3.0, 0.0, 1.0);

  // State-derived bioluminescence: deep water, cyan A-species, violet B-
  // species, with bins 1-8 supplying bounded regional shimmer (not a palette).
  let deepWater = vec3<f32>(0.008, 0.025, 0.075);
  let speciesA = vec3<f32>(0.08, 0.95, 0.68) * finalA * (1.0 + treble * 0.25);
  let speciesB = vec3<f32>(0.82, 0.18, 1.0) * finalB * (1.0 + mids * 0.30);
  let spectralPhase = f32(fftBin - 1u) / 8.0 + time * 0.015;
  let spectralTint = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.1, 4.2) + spectralPhase * 6.2831853);
  let mixedSpecies = (deepWater + speciesA + speciesB) * (0.7 + spectralVoice * 0.65)
    + spectralTint * spectralVoice * concDiff * 0.18;

  // Idea 2 — excitation front: flash where B is advancing vs neighbors
  let neighborB = (nR.y + nL.y + nU.y + nD.y) * 0.25;
  let advancing = clamp(finalB - neighborB, 0.0, 1.0);
  let excitation = pow(advancing * 2.4, 2.0) * (0.55 + treble * 0.45);

  // Idea 4 — quorum-sensing ignition: using the same 8-neighbor samples already
  // loaded for the Laplacian, flash a cell that is a strict local B maximum,
  // like a dinoflagellate colony igniting once local density peaks. Younger
  // (low-age) colonies ignite brighter than long-quenched ones.
  let neighborMaxB = max(max(max(nR.y, nL.y), max(nU.y, nD.y)), max(max(nNE.y, nSW.y), max(nSE.y, nNW.y)));
  let isLocalMax = step(neighborMaxB, finalB) * step(0.5, finalB);
  let ignition = pow(finalB, 3.0) * isLocalMax * (1.0 - luciferinAge * 0.6);

  let glow = clamp(finalB * 2.0, 0.0, 1.0) * quench;

  // ── Idea: substrate veins ──
  // The four edge neighbors already loaded for the Laplacian. A ridge in substrate
  // is the trail the reaction has not yet consumed.
  let aGrad = vec2<f32>(nR.x - nL.x, nU.x - nD.x);
  let substrateVein = clamp(length(aGrad) * 7.0, 0.0, 1.0) * finalA;

  // Depth-scaled glow intensity
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthScale = 0.5 + depth * 0.5;
  let alpha = mix(video_color.a, 1.0, glow * 0.7 * depthScale + substrateVein * 0.12);
  var finalRGB = mixedSpecies * glow * depthScale * intensity
    + vec3<f32>(0.55, 0.95, 1.0) * excitation * intensity
    + vec3<f32>(0.9, 1.0, 0.65) * ignition * intensity
    + vec3<f32>(0.15, 0.85, 0.7) * substrateVein * intensity * 0.45;
  // ── Idea (2026-12-13): predator sparks ──
  // Where P is grazing a live colony the water flares amber like Noctiluca
  // disturbed in a wake; spent predator ground stays a dim rust haze.
  let pFront = smoothstep(0.015, 0.12, predator * finalB);
  finalRGB += vec3<f32>(1.0, 0.45, 0.12) * pFront * intensity * (0.9 + bass * 0.5)
    + vec3<f32>(0.3, 0.08, 0.03) * smoothstep(0.0, 0.3, predator) * intensity;

  // ── Idea: quenched-core bleach ──
  // Spent luciferin pulls the colony back toward the deep-water color instead of leaving a pastel.
  let coreBleach = smoothstep(0.55, 0.95, luciferinAge) * finalB;
  finalRGB = mix(finalRGB, deepWater, clamp(coreBleach * 0.72, 0.0, 0.72));

  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(finalRGB * 1.1), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
