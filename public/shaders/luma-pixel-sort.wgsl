// ═══════════════════════════════════════════════════════════════════
//  Luma Pixel Sort
//  Category: post-processing
//  Features: upgraded-rgba, mouse-driven, audio-reactive, depth-aware, branchless-sort
//  Complexity: Medium
//  Upgraded: 2026-11-09, 2026-12-28
//  Ideas: anisotropic span axis (Sort Angle steers a streak, not an isotropic disk);
//         sticky spans latched from C (last frame's sorted alpha lowers the threshold)
//  Ideas (2026-12-28): rank ramp (rank follows the place in the run); ragged rows (each row draws its
//         own run length and start); spill (run tails bleed on through C until they fall under the cutoff)
//  A packing: ACES display RGBA; .a = sorted coverage (read back as span latch)
//  History: Phase B 2026-07-08; optimizer pass 2026-07-21 (25-comparator network,
//           param-wired angle, bass threshold drop, cosine tint on spans)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const LUMA_WEIGHTS: vec3<f32> = vec3<f32>(0.2126, 0.7152, 0.0722);
const SAMPLES: u32 = 8u;
const SORT_SAMPLE_COUNT: u32 = 9u;

// Tuned constants for the two sliders retired by the Optimizer pass.
// DEPTH_BLEND keeps its original 0.5 default; NOISE_MIX keeps 0.3.
const DEPTH_BLEND: f32 = 0.5;
const NOISE_MIX: f32 = 0.3;
// Bass threshold-drop shaping: beats pull the luma threshold down by
// up to this amount, letting sorted spans grow on the low end.
const BASS_THRESHOLD_DROP: f32 = 0.2;
// Span-width range (in luma units) over which the palette tint fades in.
const SPAN_TINT_LO: f32 = 0.02;
const SPAN_TINT_HI: f32 = 0.35;

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn luma(rgb: vec3<f32>) -> f32 {
  return dot(rgb, LUMA_WEIGHTS);
}

fn fibonacciDiskOffset(i: u32, radius: f32) -> vec2<f32> {
  let angle = f32(i) * 2.3999632297;
  let r = radius * sqrt(f32(i + 1u) / f32(SAMPLES + 1u));
  return vec2<f32>(cos(angle), sin(angle)) * r;
}

// Rotate a 2D offset by `angle` radians. Used to steer the sort axis.
fn rotateOffset(v: vec2<f32>, angle: f32) -> vec2<f32> {
  let c = cos(angle);
  let s = sin(angle);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Cosine palette (IQ-style): cheap periodic grade for tinting spans.
fn cosinePalette(t: f32) -> vec3<f32> {
  let a = vec3<f32>(0.5, 0.5, 0.5);
  let b = vec3<f32>(0.5, 0.5, 0.5);
  let c = vec3<f32>(1.0, 1.0, 1.0);
  let d = vec3<f32>(0.0, 0.33, 0.67);
  return a + b * cos(TAU * (c * t + d));
}

// Branchless swap of a color+luma pair into ascending luma order.
fn sortPair(
  lumas: ptr<function, array<f32, 9>>,
  colors: ptr<function, array<vec4<f32>, 9>>,
  a: u32,
  b: u32
) {
  let la = (*lumas)[a];
  let lb = (*lumas)[b];
  let ca = (*colors)[a];
  let cb = (*colors)[b];
  let swap = la > lb;
  (*lumas)[a] = select(la, lb, swap);
  (*lumas)[b] = select(lb, la, swap);
  (*colors)[a] = select(ca, cb, swap);
  (*colors)[b] = select(cb, ca, swap);
}

// Optimal 25-comparator sorting network for 9 elements.
// Verified to sort all 9! permutations; replaces the prior 36-comparator
// insertion-sort network with identical output semantics.
// DO NOT MODIFY — compare-exchange sequence is load-bearing (see brief).
fn sortByLuma(lumas: ptr<function, array<f32, 9>>, colors: ptr<function, array<vec4<f32>, 9>>) {
  // Layer 1
  sortPair(lumas, colors, 0u, 3u); sortPair(lumas, colors, 1u, 7u);
  sortPair(lumas, colors, 2u, 5u); sortPair(lumas, colors, 4u, 8u);
  // Layer 2
  sortPair(lumas, colors, 0u, 7u); sortPair(lumas, colors, 2u, 4u);
  sortPair(lumas, colors, 3u, 8u); sortPair(lumas, colors, 5u, 6u);
  // Layer 3
  sortPair(lumas, colors, 0u, 2u); sortPair(lumas, colors, 1u, 3u);
  sortPair(lumas, colors, 4u, 5u); sortPair(lumas, colors, 7u, 8u);
  // Layer 4
  sortPair(lumas, colors, 1u, 4u); sortPair(lumas, colors, 3u, 6u);
  sortPair(lumas, colors, 5u, 7u);
  // Layer 5
  sortPair(lumas, colors, 0u, 1u); sortPair(lumas, colors, 2u, 4u);
  sortPair(lumas, colors, 3u, 5u); sortPair(lumas, colors, 6u, 8u);
  // Layer 6
  sortPair(lumas, colors, 2u, 3u); sortPair(lumas, colors, 4u, 5u);
  sortPair(lumas, colors, 6u, 7u);
  // Layer 7
  sortPair(lumas, colors, 1u, 2u); sortPair(lumas, colors, 3u, 4u);
  sortPair(lumas, colors, 5u, 6u);
}

// Idea 5 helper: last frame's display colour `reach` pixels up the axis, dimmed by the distance it was
// carried, and gone once it falls under the cutoff. Nothing is carried in from outside the frame.
fn carryFrom(pixel: vec2<i32>, axis: vec2<f32>, reach: f32, carryLength: f32, cutoff: f32, res: vec2<f32>) -> vec3<f32> {
  let upstream = pixel - vec2<i32>(round(axis * reach));
  if (any(upstream < vec2<i32>(0)) || any(upstream >= vec2<i32>(res))) { return vec3<f32>(0.0); }
  let held = clamp(textureLoad(dataTextureC, upstream, 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  let carried = held * exp(-reach / max(carryLength, 0.001));
  return carried * smoothstep(cutoff * 0.86, max(cutoff, 0.001), luma(carried));
}

// Convenience writer used by every early-exit path so that all three
// required outputs are always populated.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// `spill` is light carried in from C (display space, already tone-mapped), so it joins after ACES.
fn writeOutputs(pixel: vec2<i32>, colorIn: vec4<f32>, depth: f32, spill: vec3<f32>) {
  // FIX: HEAD claimed upgraded-rgba with no tone map. Unit exposure.
  let toned = acesToneMap(max(colorIn.rgb, vec3<f32>(0.0)));
  let color = vec4<f32>(max(toned, spill), colorIn.a);
  textureStore(writeTexture, pixel, color);
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, pixel, color);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  // Rescue: without the half texel every pixel, sorted or not, was a 2x2 blur of the photo.
  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let invRes = 1.0 / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;

  // Parameter unpacking (exactly four sliders, index 0–3).
  //   x = Luma Threshold  (base cutoff for the sort pipeline)
  //   y = Sort Length     (Fibonacci disk radius, 0–64 px)
  //   z = Sort Angle      (0–1 mapped to 0–180°, steers the span axis)
  //   w = Palette Mix     (cosine-palette tint strength on sorted spans)
  let threshold = u.zoom_params.x;
  let sortLengthBase = u.zoom_params.y;
  let sortAngleParam = u.zoom_params.z;
  let paletteMix = clamp(u.zoom_params.w, 0.0, 1.0);

  // Audio analysis (hoisted out of the sampling loop).
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Depth-aware early exit for sky / background pixels.
  // (Depth is canvas-sized and unfilterable, so it is sampled at uv.)
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let bgMask = step(0.99, depth) * step(0.01, DEPTH_BLEND);
  if (bgMask > 0.5) {
    let c = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    writeOutputs(pixel, c, depth, vec3<f32>(0.0));
    return;
  }

  // Centre pixel and luma.
  let centerColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let centerLuma = luma(centerColor.rgb);

  // Audio-reactive threshold modulation: treble/mids shave the cutoff as
  // before, and bass now smoothly drops it further so beats extend spans.
  // smoothstep keeps the bass term soft instead of twitchy.
  let bassDrop = smoothstep(0.15, 1.2, bass) * BASS_THRESHOLD_DROP;
  // Idea 2: sticky spans — a pixel that was sorted last frame (C.a = sorted coverage > 0.3)
  // keeps sorting at a lower cutoff, so spans latch and creep instead of flickering at the edge.
  let prevA = textureLoad(dataTextureC, pixel, 0).a;
  let latch = smoothstep(0.3, 0.8, select(0.0, prevA, prevA == prevA)) * 0.08;
  let localThreshold = clamp(threshold - treble * 0.25 - mids * 0.1 - bassDrop - latch, 0.0, 1.0);

  // Param-wired sort direction: 0–1 slider sweeps 0–180°.
  let sortAngle = sortAngleParam * PI;
  let axis = vec2<f32>(cos(sortAngle), sin(sortAngle));

  // Idea 4: ragged rows. A real sort works one row at a time and every row breaks where it likes.
  // Rows are thin bands along the span axis; each draws one number for its run length and start.
  let centred = vec2<f32>(global_id.xy) + 0.5 - res * 0.5;
  let along = dot(centred, axis);
  let across = dot(centred, vec2<f32>(-axis.y, axis.x));
  let rowHeight = max(res.y / 360.0, 1.5);
  let row = floor(across / rowHeight);
  let rowDraw = hash21(vec2<f32>(row, 3.7));
  let rowStart = hash21(vec2<f32>(row, 41.3));

  // Idea 5: spill. The tail of a run bleeds on along the axis: take last frame's colour a few pixels
  // up the axis and let it lose light on the way. It is a max, and each step loses a fixed share, so
  // it settles instead of building up. It stops where the carried light falls under the cutoff.
  // Sort Length is the carry distance; at 0 there is no spill.
  // Two taps, one pixel apart in reach, so features thinner than a step do not leave dotted trails.
  let carryStep = 3.0 + floor(rowDraw * 3.0);
  let carryLength = sortLengthBase * (0.35 + rowDraw * 1.3) * res.y * 0.4;
  let displayCutoff = luma(acesToneMap(vec3<f32>(localThreshold)));
  let spill = max(carryFrom(pixel, axis, carryStep, carryLength, displayCutoff, res),
                  carryFrom(pixel, axis, carryStep - 1.0, carryLength, displayCutoff, res));

  // Early exit: dark pixels never get sorted, so skip the whole kernel.
  let aboveThreshold = centerLuma >= localThreshold;
  if (!aboveThreshold) {
    let dimColor = vec4<f32>(centerColor.rgb, centerColor.a * 0.3);
    writeOutputs(pixel, dimColor, depth, spill);
    return;
  }

  // Bass expands sort radius; mouse proximity further boosts it.
  let mouseDist = length(uv - mouse);
  let mouseBoost = 1.0 + (1.0 - smoothstep(0.0, 0.35, mouseDist)) * 0.4;
  let sortLength = sortLengthBase * 64.0 * (1.0 + bass * 0.3) * mouseBoost * (0.45 + rowDraw * 1.1);

  // Early exit: zero effective radius means every sample is the centre pixel.
  if (sortLength < 0.5) {
    let alpha = clamp(centerLuma * 2.0, 0.2, 1.0);
    writeOutputs(pixel, vec4<f32>(centerColor.rgb, alpha), depth, spill);
    return;
  }

  // Far pixels (low depth) and mouse proximity sort more aggressively.
  let sortFactor = clamp(DEPTH_BLEND * (1.0 - depth) + (1.0 - mouseDist) * 0.15, 0.0, 1.0);

  let noiseScale = NOISE_MIX * sortLength * 0.5;

  // Gather Fibonacci-disk neighbours into register arrays.
  var colors: array<vec4<f32>, 9>;
  var lumas: array<f32, 9>;

  colors[0] = centerColor;
  lumas[0] = centerLuma;

  for (var i: u32 = 0u; i < SAMPLES; i = i + 1u) {
    // Idea 1: anisotropic span axis — FIX: rotating an isotropic golden-angle disk is a no-op,
    // so Sort Angle was dead. Squash the disk across the axis (0.15) so taps form a streak
    // the angle can steer; bass widens it a touch.
    let diskOffset = fibonacciDiskOffset(i, sortLength) * vec2<f32>(1.0, 0.15 + bass * 0.1);
    let offset = rotateOffset(diskOffset, sortAngle);
    // Rescue: the hash took time as an input (a new pattern every frame), and one number was added to
    // x and y alike (a diagonal bias at every angle). It holds still and runs along the axis.
    let n = (hash21(uv + f32(i)) - 0.5) * noiseScale * axis;
    let sampleUV = clamp(uv + (offset + n) * invRes, vec2<f32>(0.0), vec2<f32>(1.0));
    let c = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0);
    colors[i + 1u] = c;
    lumas[i + 1u] = luma(c.rgb);
  }

  // Sort the disk by luma (25-comparator network, untouched).
  sortByLuma(&lumas, &colors);

  // Pick from sorted array: sortFactor=0 -> median, sortFactor=1 -> brightest.
  // Idea 3: rank ramp. In a sorted run the k-th pixel shows the k-th value. The place along the run
  // (0 at its head, 1 at its tail) walks the rank from the dark end to the bright end, around the
  // rank HEAD used, so a run reads as a gradient. The rank is fractional: no steps between values.
  let runLength = max(sortLength * 1.6, 4.0);
  let place = fract(along / runLength + rowStart);
  let baseRank = mix(4.0, 8.0, sortFactor);
  let rank = clamp(mix(baseRank, place * 8.0, 0.75), 0.0, 8.0);
  let rankLow = u32(rank);
  let sortedColor = mix(colors[rankLow], colors[min(rankLow + 1u, 8u)], fract(rank));

  // Branchless threshold selection and semantic alpha from sorted-luma intensity.
  // The ramp needs the sorted value to show, so it is mixed in more firmly than the bare rank was.
  let sortedRGB = mix(centerColor.rgb, sortedColor.rgb, clamp(sortFactor + 0.4, 0.0, 1.0));
  let sortedAlpha = clamp(luma(sortedRGB) * 2.0, 0.2, 1.0);

  // Cosine-palette tint on sorted spans. Keyed by the sorted luma so the
  // grade follows the span's brightness, and gated by the span width so
  // flat regions stay clean. Palette Mix = 0 disables the tint entirely.
  let spanWidth = max(lumas[8] - lumas[0], 0.0);
  let spanMask = smoothstep(SPAN_TINT_LO, SPAN_TINT_HI, spanWidth);
  let paletteT = fract(luma(sortedRGB) + time * 0.05);
  let paletteRGB = cosinePalette(paletteT) * max(luma(sortedRGB), 0.05);
  let tintAmount = paletteMix * spanMask * sortFactor;
  let tintedRGB = mix(sortedRGB, paletteRGB, tintAmount);

  let finalColor = select(centerColor.rgb, tintedRGB, aboveThreshold);
  let outAlpha = select(centerColor.a * 0.3, sortedAlpha, aboveThreshold);

  writeOutputs(pixel, vec4<f32>(finalColor, outAlpha), depth, spill);
}
