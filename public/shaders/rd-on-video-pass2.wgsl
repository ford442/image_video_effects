// ═══════════════════════════════════════════════════════════════════
//  RD on Video (Pass 2: Turing Color Map)
//  Category: simulation
//  Features: multi-pass-2, temporal, turing-color-map, mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-17, 2026-11-30, 2026-12-07
//  Ideas: isochrone threads at one-third and two-thirds; substrate core where U is depleted;
//         (2026-11-30) held-pointer counter-stain objective (safranin U-depletion over a
//         crystal-violet V ground, dark field-stop ring); young-growth tint from pass 1's
//         reaction-activity channel; (2026-12-07) colony halo: the Laplacian front glows (HDR, treble lifts it);
//         scan thread: a travelling contour that sweeps the Turing field's levels, bass pushes it by a bounded offset
//  A packing: B = pre-ACES palette rgb + pattern (halo and scan thread included). Does not write A.
//  Pass graph: reads previous-frame chemistry from dataTextureC and writes
//              the colorized field to dataTextureB. In the Tier B chain pass 3's writeTexture is the
//              one on screen and the A -> C copy (pass 1's chemistry) wins over B, so this stage is
//              only seen when the chain ends here; its writes were left exactly as they were.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + vec3<f32>(0.03))) / (x * (2.43 * x + vec3<f32>(0.59)) + vec3<f32>(0.14)), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn palette(t: f32) -> vec3<f32> {
  let c1 = vec3<f32>(0.04, 0.08, 0.22);
  let c2 = vec3<f32>(0.12, 0.70, 0.55);
  let c3 = vec3<f32>(0.95, 0.60, 0.22);
  let c4 = vec3<f32>(1.00, 0.92, 0.68);
  let a = smoothstep(0.0, 0.35, t);
  let b = smoothstep(0.35, 0.75, t);
  let c = smoothstep(0.75, 1.0, t);
  return mix(mix(c1, c2, a), mix(c3, c4, c), b);
}

fn loadNeighborB(coord: vec2<i32>, offset: vec2<i32>, maxCoord: vec2<i32>) -> f32 {
  return textureLoad(dataTextureC, clamp(coord + offset, vec2<i32>(0, 0), maxCoord), 0).g;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }

  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let coord = vec2<i32>(gid.xy);
  let maxCoord = vec2<i32>(i32(res.x) - 1, i32(res.y) - 1);

  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let time = u.config.x;

  let state = textureLoad(dataTextureC, coord, 0);
  let b = clamp(state.g, 0.0, 1.0);
  let lumaSeed = clamp(state.b, 0.0, 1.0);

  let leftB = loadNeighborB(coord, vec2<i32>(-1, 0), maxCoord);
  let rightB = loadNeighborB(coord, vec2<i32>(1, 0), maxCoord);
  let downB = loadNeighborB(coord, vec2<i32>(0, -1), maxCoord);
  let upB = loadNeighborB(coord, vec2<i32>(0, 1), maxCoord);
  let edge = clamp(abs((leftB + rightB + downB + upB) - 4.0 * b) * 4.0, 0.0, 1.0);

  let concentrationGamma = mix(0.55, 1.45, clamp(u.zoom_params.x, 0.0, 1.0));
  let edgeGain = mix(0.10, 0.70, clamp(u.zoom_params.y, 0.0, 1.0));
  let seedGain = mix(0.05, 0.35, clamp(u.zoom_params.z, 0.0, 1.0));
  let hueOffset = (u.zoom_params.w - 0.5) * 0.35;

  let pattern = clamp(pow(b, concentrationGamma) + edge * edgeGain + lumaSeed * seedGain, 0.0, 1.0);
  var colorized = palette(fract(pattern + hueOffset));
  // Idea 1: isochrone threads — level sets of the Turing field, in the next stop.
  let iso = clamp(exp(-abs(pattern - 0.33) * 48.0) + exp(-abs(pattern - 0.66) * 48.0), 0.0, 1.0);
  colorized = mix(colorized, palette(fract(pattern + hueOffset + 0.12)), iso * 0.7);
  // Idea 2: substrate core — depleted U (state.r low) cools the interior of a high-V spot.
  let substrate = smoothstep(0.32, 0.62, b) * (1.0 - smoothstep(0.4, 0.9, state.r));
  colorized = mix(colorized, colorized * vec3<f32>(0.45, 0.72, 1.25), substrate * 0.6);

  // Idea 3 (2026-11-30): young-growth tint. Pass 1 stores reaction activity
  // (|dV|, fronts, luma change) in C.a; HEAD only used it for alpha. Where V is
  // still changing the colony is young: lift toward a pale, desaturated tone.
  let young = smoothstep(0.08, 0.6, state.a) * smoothstep(0.05, 0.3, b);
  let paleTone = vec3<f32>(dot(colorized, vec3<f32>(0.3333))) * 0.6 + vec3<f32>(0.55, 0.6, 0.5);
  colorized = mix(colorized, paleTone, young * 0.45);

  // Idea 5 (2026-12-07): colony halo. `edge` is the Laplacian of V, large on a colony's front
  // (both sides of the boundary). That front glows like a fluorescent stain at the growing margin:
  // a warm HDR rim (above 1, ACES rolls it off) that only lands where V is present. Treble lifts it.
  let halo = smoothstep(0.6, 1.0, edge) * smoothstep(0.12, 0.4, b);
  colorized = colorized + vec3<f32>(1.0, 0.80, 0.52) * halo * (0.22 + 0.55 * treble);

  // Idea 6 (2026-12-07): scan thread. One more contour of the Turing field, but travelling: its level
  // sweeps 0.1 .. 0.9 and back (constant rate on absolute time, bass adds a bounded phase offset), so
  // the field's topography is read level by level instead of at the two fixed isochrones.
  let scanLevel = 0.5 + 0.4 * sin(time * 0.35 + bass * 1.2);
  let scanThread = exp(-abs(pattern - scanLevel) * 56.0);
  colorized = colorized + vec3<f32>(0.85, 0.95, 1.0) * scanThread * 0.26;

  // Idea 4 (2026-11-30): counter-stain objective. While the pointer is held (the
  // press that makes pass 1 inoculate V), a circular objective re-stains the slide:
  // U depletion (1 - U) in safranin red over a crystal-violet V ground, framed by
  // a dark field-stop ring. Hover alone changes nothing, so the default is HEAD.
  let aspect = res.x / max(res.y, 1.0);
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
  let lensD = length((uv - u.zoom_config.yz) * vec2<f32>(aspect, 1.0));
  let lensR = 0.16;
  let field = (1.0 - smoothstep(lensR - 0.012, lensR, lensD)) * held;
  let stopQ = (lensD - lensR) / 0.006;
  let fieldStop = exp(-stopQ * stopQ) * held;
  let depletion = clamp(1.0 - state.r, 0.0, 1.0);
  let violet = vec3<f32>(0.22, 0.10, 0.42) * (0.35 + b * 1.4);
  let safranin = vec3<f32>(1.05, 0.22, 0.30) * smoothstep(0.05, 0.55, depletion);
  let counterStain = mix(violet, safranin, smoothstep(0.1, 0.5, depletion)) + vec3<f32>(edge * 0.25);
  colorized = mix(colorized, counterStain, field);
  colorized = colorized * (1.0 - fieldStop * 0.85);

  textureStore(dataTextureB, coord, vec4<f32>(colorized, pattern));
  let shown = aces(max(colorized, vec3<f32>(0.0)));
  let alpha = clamp(state.a * 0.65 + pattern * 0.35 + field * 0.3 + fieldStop * 0.3, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(shown, alpha));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
