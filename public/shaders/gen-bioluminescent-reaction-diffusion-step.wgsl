// ═══════════════════════════════════════════════════════════════════
//  Bioluminescent Reaction-Diffusion — step
//  Category: generative
//  Features: mouse-driven, audio-reactive, simulation, multi-pass, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-13
//  Ideas: predator species P grazes B in hunting waves (A.w); ocean-current
//         advection drifts the colonies; morphology regime map (spots, worms,
//         mazes) when no picture is bound
//  A packing: raw (A substrate, B species, luciferin-age, P predator)
// ═══════════════════════════════════════════════════════════════════
//  One Gray-Scott substep; the graph repeats it 3 times per frame, then the
//  render pass shades the result and passes the state through unchanged.

#include "_prelude.wgsl"

const SUBSTEPS: f32 = 3.0;

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn loadS(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

// Bilinear read of the raw state (C is exact; no filtered sampler on raw state).
fn loadBilinear(p: vec2<f32>, maxC: vec2<i32>) -> vec4<f32> {
  let q = p - 0.5;
  let i = vec2<i32>(floor(q));
  let f = fract(q);
  let s00 = loadS(i, maxC);
  let s10 = loadS(i + vec2<i32>(1, 0), maxC);
  let s01 = loadS(i + vec2<i32>(0, 1), maxC);
  let s11 = loadS(i + vec2<i32>(1, 1), maxC);
  return mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(gid.xy);
  let maxC = vec2<i32>(resolution) - vec2<i32>(1);
  let pix = vec2<f32>(coord) + 0.5;
  let uv = pix / resolution;
  let time = u.config.x;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  let simulationSpeed = mix(0.35, 1.65, clamp(u.zoom_params.y, 0.0, 1.0));
  let spatialScale = mix(0.65, 1.35, clamp(u.zoom_params.z, 0.0, 1.0));
  let mouseInfluence = clamp(u.zoom_params.w, 0.0, 1.0);

  // ── Idea: ocean-current advection ──────────────────────────────────
  // A slow divergence-free current (curl of a drifting noise) carries the
  // colonies; about a pixel per frame at most, split across the substeps.
  let np = uv * vec2<f32>(resolution.x / resolution.y, 1.0) * 2.2 + vec2<f32>(time * 0.03, -time * 0.02);
  let e = 0.01;
  let psiX = vnoise(np + vec2<f32>(e, 0.0)) - vnoise(np - vec2<f32>(e, 0.0));
  let psiY = vnoise(np + vec2<f32>(0.0, e)) - vnoise(np - vec2<f32>(0.0, e));
  let current = vec2<f32>(psiY, -psiX) / (2.0 * e) * 0.45 / SUBSTEPS;
  let center = loadBilinear(pix - current, maxC);

  var a = center.x;
  var b = center.y;
  let prevAge = center.z;
  var p = center.w;

  // Rescue: an all-zero C (first frame, or after another shader) never
  // started; seed substrate plus sparse spores instead.
  let fresh = a == 0.0 && b == 0.0;
  if (fresh || time < 0.1) {
    a = 1.0;
    b = select(0.0, 1.0, hash21(floor(pix / 6.0)) > 0.985);
    p = select(0.0, 0.6, hash21(floor(pix / 9.0) + 17.0) > 0.997);
  }

  let nR = loadS(coord + vec2<i32>(1, 0), maxC);
  let nL = loadS(coord + vec2<i32>(-1, 0), maxC);
  let nU = loadS(coord + vec2<i32>(0, 1), maxC);
  let nD = loadS(coord + vec2<i32>(0, -1), maxC);
  let nNE = loadS(coord + vec2<i32>(1, 1), maxC);
  let nSW = loadS(coord + vec2<i32>(-1, -1), maxC);
  let nSE = loadS(coord + vec2<i32>(1, -1), maxC);
  let nNW = loadS(coord + vec2<i32>(-1, 1), maxC);
  let ring = (nR + nL + nU + nD) * 0.2 + (nNE + nSW + nSE + nNW) * 0.05;
  let lapl = ring - vec4<f32>(a, b, prevAge, p);

  // Feed/kill map: source luma, or — with no picture — Idea: a slowly
  // drifting regime map that puts spots, worms and mazes side by side.
  let video = textureLoad(readTexture, coord, 0);
  var luma = dot(video.rgb, vec3<f32>(0.299, 0.587, 0.114));
  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  if (!hasSource) {
    luma = 0.38 + 0.26 * vnoise(uv * 2.4 + vec2<f32>(time * 0.004, 0.0));
  }
  let feed = mix(0.01, 0.08, clamp(luma + mids * 0.1 * sin(time * 0.2), 0.0, 1.0));
  let kill = mix(0.045, 0.065, clamp(luma + bass * 0.05 * cos(time * 0.15), 0.0, 1.0));

  let spatialDiffusion = mix(1.55, 0.65, (spatialScale - 0.65) / 0.70);
  let diffA = mix(1.0, 0.5, bass) * spatialDiffusion;
  let diffB = mix(0.5, 0.2, bass) * 0.5 * spatialDiffusion;

  // ── Idea: predator species P ───────────────────────────────────────
  // P grows by grazing B and starves without it, so it sweeps through dense
  // colonies as a hunting wave and leaves grazed ground for B to regrow.
  let graze = 0.5 * b * p;
  let reaction = a * b * b;
  let newA = a + simulationSpeed * (diffA * lapl.x - reaction + feed * (1.0 - a));
  let newB = b + simulationSpeed * (diffB * lapl.y + reaction - (kill + feed) * b - graze * 0.25);
  let newP = p + simulationSpeed * (0.35 * lapl.w + graze * 0.28 - 0.02 * p);

  var finalA = clamp(newA, 0.0, 1.0);
  var finalB = clamp(newB, 0.0, 1.0);
  var finalP = clamp(newP, 0.0, 1.0);
  // Spores keep landing on bare substrate, so a grazed-out patch regrows.
  finalB = max(finalB, select(0.0, 0.8, finalA > 0.9 && hash21(floor(pix / 5.0) + floor(time * 0.5) * 3.1) > 0.9996));
  // Keep a trickle of predators alive so a hunt can always restart.
  finalP = max(finalP, select(0.0, 0.4, hash21(floor(pix / 7.0) + floor(time * 0.25)) > 0.9995 && finalB > 0.3));

  // Rescue: generative rows are y-up, the pointer is y-down.
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let distToMouse = distance(pix, mouse * resolution);
  let mouseRadius = mix(8.0, 72.0, mouseInfluence);
  let mouseStrength = mouseInfluence * mix(0.25, 1.0, step(0.5, u.zoom_config.w));
  let mouseSeed = smoothstep(mouseRadius, 0.0, distToMouse) * mouseStrength;
  finalB = mix(finalB, 1.0, mouseSeed);

  // Luciferin age, per substep (HEAD rates divided across the substeps).
  let k = 1.0 / SUBSTEPS;
  let grown = clamp(select(prevAge * pow(0.92, k), prevAge + simulationSpeed * 0.04 * k, finalB > 0.45), 0.0, 1.0);
  let luciferinAge = mix(grown, 0.0, mouseSeed * 0.85);

  textureStore(dataTextureA, coord, vec4<f32>(finalA, finalB, luciferinAge, finalP));
}
