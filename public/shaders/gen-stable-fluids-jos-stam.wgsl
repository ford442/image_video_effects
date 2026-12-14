// ═══════════════════════════════════════════════════════════════════
//  Stable Fluids (Jos Stam)
//  Category: generative
//  Features: generative, simulation, audio-reactive, mouse-driven, temporal,
//            upgraded-rgba, aces-tone-map, chromatic-aberration, depth-aware
//  Complexity: Very High
//  Description: Classic stable fluids solver with pressure projection.
//  Velocity advection, force application, divergence estimation,
//  Jacobi pressure solve (warm-started), gradient subtraction,
//  dye advection, and audio-reactive color mapping.
//  Created: 2026-06-06
//  Upgraded: 2026-09-27, 2026-10-18, 2026-12-14
//  Ideas (2026-12-14, multipass): converged projection (12 Jacobi
//         iterations a frame, so plumes roll up into mushroom caps and
//         vortex pairs); vortex-sign tint — clockwise eddies run warm,
//         counter-clockwise cool; pressure-relief lighting of the dye
//  Ideas (earlier): vorticity confinement along the velocity curl; buoyancy lift from the dye field; baroclinic shear jets; enstrophy-cascade shimmer; MacCormack dye; no-slip walls
//  Graph: advect (…-advect) -> pressure (…-pressure, repeat 12) -> this pass
//  A packing: raw (vel.x, vel.y, pressure, dye); ACES on display only
// ═══════════════════════════════════════════════════════════════════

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

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
  let colorIntensity = u.zoom_params.w;

  // ── Projection: subtract the converged pressure gradient ──────────
  let c = loadC(coord, resolution);
  let pE = loadC(coord + vec2<i32>(1, 0), resolution).b;
  let pW = loadC(coord - vec2<i32>(1, 0), resolution).b;
  let pN = loadC(coord + vec2<i32>(0, 1), resolution).b;
  let pS = loadC(coord - vec2<i32>(0, 1), resolution).b;
  let gradP = vec2<f32>(pE - pW, pN - pS) * 0.5;
  let vel = c.rg - gradP;
  let dye = c.a;
  // Pressure relaxes toward 0 so the warm start cannot drift.
  textureStore(dataTextureA, coord, vec4<f32>(vel, c.b * 0.99, dye));

  // ── Color mapping (HEAD) ───────────────────────────────────────────
  let hue = fract(time * 0.08 + colorIntensity * 0.2 + bass * 0.1);
  let sourceColor = vec3<f32>(
    0.5 + 0.5 * cos(hue * 6.283),
    0.5 + 0.5 * cos(hue * 6.283 + 2.094),
    0.5 + 0.5 * cos(hue * 6.283 + 4.189)
  );
  let velMag = length(vel);
  let w = vorticityAt(coord, resolution);
  let vortMag = abs(w);
  let hotColor = vec3<f32>(1.0, 0.6, 0.2);
  let coolColor = vec3<f32>(0.1, 0.3, 0.8);
  let temp = clamp(velMag * 0.5, 0.0, 1.0);
  let flowColor = mix(coolColor, hotColor, temp);

  // ── Idea: vortex-sign tint ─────────────────────────────────────────
  // Clockwise and counter-clockwise eddies take opposite tints, so a vortex
  // pair shed off a plume reads as warm/cool twins.
  let spin = clamp(w * 1.5, -1.0, 1.0);
  let spinTint = mix(vec3<f32>(0.55, 0.75, 1.25), vec3<f32>(1.25, 0.8, 0.5), spin * 0.5 + 0.5);
  let dyeColor = sourceColor * mix(vec3<f32>(1.0), spinTint, smoothstep(0.05, 0.5, abs(spin))) * dye * 3.0;

  var color = mix(flowColor * 0.15, dyeColor, clamp(dye * 2.0, 0.0, 1.0));
  color = color + flowColor * min(velMag * 0.25, 1.0) * dye;
  let enstrophy = smoothstep(0.15, 1.2, vortMag);
  color = color + vec3<f32>(0.35, 0.9, 1.0) * enstrophy * (0.08 + treble * 0.1);

  // ── Idea: pressure-relief lighting ─────────────────────────────────
  // The pressure field is a height map of the flow: high pressure where
  // jets pile up, low in vortex cores. Light the dye as if it were relief.
  let nrm = normalize(vec3<f32>(-gradP * 6.0, 1.0));
  let lit = 0.75 + 0.45 * dot(nrm, normalize(vec3<f32>(-0.5, 0.6, 0.65)));
  color = color * mix(1.0, lit, clamp(dye * 1.5, 0.0, 1.0));

  color = color * (0.9 + bass * 0.2 + treble * 0.1);

  let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depth = mix(0.3, 1.0, inputDepth);
  let presence = clamp(length(color) * 1.5, 0.0, 1.0);
  let alpha = clamp(presence * (0.6 + depth * 0.3) + dye * 0.3, 0.15, 0.92);
  color = acesToneMap(max(color, vec3<f32>(0.0)) * 1.1);
  let finalColor = mix(inputColor.rgb, color, alpha);
  textureStore(writeTexture, coord, vec4<f32>(finalColor, max(inputColor.a, alpha)));
  textureStore(writeDepthTexture, coord, vec4<f32>(dye * depth, 0.0, 0.0, 0.0));
}
