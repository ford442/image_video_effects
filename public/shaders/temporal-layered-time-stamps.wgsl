// ═══════════════════════════════════════════════════════════════════
//  Temporal Layered Time-Stamps
//  Category: post-processing
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-30, 2026-12-06
//  Ideas: true per-age spiral; onion-skin outlines; peg-bar shift; inter-stamp smear; light table through pale paper; peg-bar punches on each sheet
//  A packing: clean-luma history ring — A = (luma(live frame), C.r, C.g, C.b), so next frame's
//             C.rgba = the source luma at ages 1..4. The picture itself is NOT stored in A.
//  Rescue (2026-11-22): the onion outlines were detected on the history ring, which holds this
//             shader's own previous OUTPUTS — i.e. last frame's ink. Each frame re-detected the
//             ink and re-inked it one pixel wider, so the outlines grew into full-frame noise
//             within ~20 frames. They now come from the clean luma ring above (exact
//             textureLoad of C); the four newest sheets are outlined.
//  Floor: history ring wraps at textureNumLayers (8, 4 or 1), not a
//         hardcoded 8 — see HISTORY RING DEPTH below
//  Requires: binding 13 (historyTexture — up to 8-layer ring buffer)
//  Created: 2026-05-23
//  By: Copilot (binding-13 infrastructure proof shader)
//
//  Samples ≥4 distinct past frames from the history ring (binding 13),
//  applying per-layer hue rotation and spiral UV distortion to create a
//  psychedelic temporal echo effect.
//
//  extraBuffer layout:
//    [0] = audio bass   [1] = audio mid   [2] = audio treble
//    [3] = reserved     [4] = historyHead (next write target)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=echoLayers, y=warpStrength, z=colorIntensity, w=blendMix
@group(0) @binding(13) var historyTexture: texture_2d_array<f32>;

const TAU: f32 = 6.28318530718;
// Echo spacing for the spiral / tint / weight ramps — a look, not the ring
// depth (that comes from textureNumLayers). Kept at 8 so a 4-layer ring keeps
// the same per-age warp and hue.
const ECHO_SLOTS: u32 = 8u;

// ── Helpers ──────────────────────────────────────────────────────────────────

fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
  let c = v * s;
  let h6 = h * 6.0;
  let x = c * (1.0 - abs(h6 % 2.0 - 1.0));
  let m = v - c;
  var rgb: vec3<f32>;
  if (h6 < 1.0)      { rgb = vec3<f32>(c, x, 0.0); }
  else if (h6 < 2.0) { rgb = vec3<f32>(x, c, 0.0); }
  else if (h6 < 3.0) { rgb = vec3<f32>(0.0, c, x); }
  else if (h6 < 4.0) { rgb = vec3<f32>(0.0, x, c); }
  else if (h6 < 5.0) { rgb = vec3<f32>(x, 0.0, c); }
  else               { rgb = vec3<f32>(c, 0.0, x); }
  return rgb + m;
}

// Narkowicz ACES. Display only — the luma ring in A is not tone-mapped.
fn aces(x_in: vec3<f32>) -> vec3<f32> {
  let x = max(x_in, vec3<f32>(0.0));
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Three registration holes along the top of a sheet. `shift` is that sheet's peg offset.
fn pegHoles(uv: vec2<f32>, shift: f32) -> f32 {
  var h = 0.0;
  for (var i: i32 = 0; i < 3; i = i + 1) {
    let c = vec2<f32>(0.18 + 0.32 * f32(i) + shift, 0.06);
    let d = length((uv - c) * vec2<f32>(1.0, 1.35));
    h = max(h, 1.0 - smoothstep(0.012, 0.030, d));
  }
  return h;
}

// ── Main ─────────────────────────────────────────────────────────────────────

// ── History ring read (#1307) ────────────────────────────────────
// Every ring read goes through here. Ages clamp to the oldest layer the ring
// actually holds; age 0 is the live frame — which is all a 1-layer ring has
// (the host never writes a 1-layer ring, so its layer 0 is stale). On an
// 8-layer ring this is the same layer lookup as before. Mirrors
// temporal-slit-scan.wgsl frameAt.
fn frameAt(uv: vec2<f32>, head: u32, depth: u32, age: u32, current: vec4<f32>) -> vec4<f32> {
  let a = min(age, depth - 1u);
  if (a == 0u) { return current; }
  let layer = (head + depth - a) % depth;
  return textureSampleLevel(historyTexture, u_sampler, uv, i32(layer), 0.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.z, u.config.w);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;

  // Audio reactivity (bass pulses warp depth, mids drive saturation)
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // ── HISTORY RING DEPTH (floor fix, 2026-09-21) ───────────────────────────
  // The ring is at most 8 layers; after the VRAM probe the runtime may
  // allocate 8, 4 or 1, and it wraps its write head at the ALLOCATED count
  // (renderer/webgpu/frame.ts). A hardcoded ring depth of 8 asked for layers
  // that do not exist on a 4- or 1-layer device and WGSL clamped them to the
  // last layer: scrambled frame order, silently. `reach` is the oldest age
  // this ring can actually supply.
  let histDepth = max(textureNumLayers(historyTexture), 1u);
  let reach = histDepth - 1u;

  // Parameters
  // Ring ages actually read: 4–7 on a full ring, all 3 on a 4-layer ring, none
  // on a 1-layer ring (the composite then shows only the live frame).
  let echoLayers  = min(clamp(u32(u.zoom_params.x * 7.0 + 1.0), 4u, ECHO_SLOTS), reach);
  let warpAmt     = u.zoom_params.y * 0.06 * (1.0 + bass * 0.5);
  let colorSat    = clamp(0.4 + u.zoom_params.z * 0.6 + mids * 0.3, 0.0, 1.0);
  let blendMix    = 0.25 + u.zoom_params.w * 0.65;

  // historyHead: index of the slot we are about to write this frame.
  // Slot (historyHead - age + histDepth) % histDepth holds the frame
  // that is `age` frames old (age 1 = most recent stored frame), clamped
  // to `reach` so a request never reads a layer the ring doesn't have.
  let historyHead = u32(extraBuffer[4]);

  // ── Base frame ──────────────────────────────────────────────────────────────
  let base = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  // ── Accumulate history layers ───────────────────────────────────────────────
  var accumulated = vec4<f32>(0.0);
  var totalWeight = 0.0;
  var onionRGB = vec3<f32>(0.0);
  var onionAmt = 0.0;
  var holeRGB = vec3<f32>(0.0);
  var holeAmt = 0.0;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let aspect = res.x / max(res.y, 1.0);
  let resI = vec2<i32>(res);
  let cMax = resI - vec2<i32>(1);

  for (var age: u32 = 1u; age <= echoLayers; age = age + 1u) {
    // Per-layer spiral UV warp: older frames warp more
    let t      = f32(age) / f32(ECHO_SLOTS);
    let angle  = time * 0.25 + f32(age) * TAU / f32(ECHO_SLOTS);
    let warpUV = uv + vec2<f32>(
      sin(angle + uv.y * 7.0 + time * 0.3) * warpAmt * t,
      cos(angle + uv.x * 7.0 + time * 0.3) * warpAmt * t
    );
    // Idea 1 — true spiral about the cursor: each older layer is turned further around
    // the pointer and pushed slightly outward (HEAD's "spiral" was only the wobble above,
    // and the mouse was never read).
    let spinA = f32(age) * warpAmt * 2.5;
    let rel = (warpUV - mouse) * vec2<f32>(aspect, 1.0) / (1.0 + f32(age) * warpAmt * 0.4);
    let spun = vec2<f32>(rel.x * cos(spinA) - rel.y * sin(spinA), rel.x * sin(spinA) + rel.y * cos(spinA));
    let sampleUV = clamp(mouse + spun / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));
    // ── Idea 1: peg-bar shift ───────────────────────────────────────
    // Older onion sheets step along X, so they don't register with the newest.
    let peg = (f32(age) - 1.0) * warpAmt * 0.35;
    let pegUV = clamp(sampleUV + vec2<f32>(peg, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));

    // Sample the history frame
    let frame = frameAt(pegUV, historyHead, histDepth, age, base);
    // ── Idea 2: inter-stamp smear ───────────────────────────────────
    // Mix this sheet with the next-older frame at the same peg so motion
    // between stamps reads as a short blur. Outlines stay on `frame`.
    let olderAge = min(age + 1u, max(reach, 1u));
    let older = frameAt(pegUV, historyHead, histDepth, olderAge, base);
    let smeared = mix(frame, older, 0.35 * t);

    // Per-layer hue-rotated tint
    let hue  = fract(f32(age) / f32(ECHO_SLOTS) + time * 0.04);
    let tint = vec4<f32>(hsv2rgb(hue, colorSat, 1.0), 1.0);

    // Exponential weight: recent frames count more
    let weight = exp(-t * 2.5);

    // Idea 2 — onion-skin outlines: each layer's luminance edges are inked in its own
    // hue, like an animator's onion skin, so past frames read as outlined time-stamps.
    // Rescue: edges are read from the CLEAN luma ring in C (age k = channel k-1, exact
    // textureLoad at the sheet's own registered texel), never from the history ring, so
    // the ink cannot be re-detected as an edge next frame. Gradient × 1.5 keeps HEAD's
    // 1.5 px threshold scale on 1 px texel differences. Sheets 5+ keep tint/smear, no ink.
    let pc = clamp(vec2<i32>(pegUV * res), vec2<i32>(0), cMax);
    let ch = min(age, 4u) - 1u;
    let lc = textureLoad(dataTextureC, pc, 0)[ch];
    let lx = textureLoad(dataTextureC, min(pc + vec2<i32>(1, 0), cMax), 0)[ch];
    let ly = textureLoad(dataTextureC, min(pc + vec2<i32>(0, 1), cMax), 0)[ch];
    let edge = select(0.0, smoothstep(0.04, 0.18, length(vec2<f32>(lx - lc, ly - lc)) * 1.5), age <= 4u);
    onionRGB += tint.rgb * edge * weight;
    onionAmt += edge * weight;
    // ── Idea 6: peg-bar punches ride this sheet's peg shift ─────────
    // The holes are on the cel, so they slide by the same peg as the drawing.
    let hole = pegHoles(uv, -peg);
    holeRGB += tint.rgb * hole * weight;
    holeAmt += hole * weight;
    accumulated += smeared * tint * weight;
    totalWeight += weight;
  }

  // Normalize
  if (totalWeight > 0.001) {
    accumulated = accumulated / totalWeight;
  } else {
    // 1-layer ring: no echoes were read, so the "history" is the live frame
    // (HEAD left it at 0, which darkened the base by blendMix).
    accumulated = base;
  }

  // ── Composite: blend base with history layers ────────────────────────────────
  var outRGB = mix(base.rgb, accumulated.rgb, blendMix);
  if (totalWeight > 0.001) {
    let onionCov = clamp(onionAmt / totalWeight * 2.0, 0.0, 1.0) * (0.35 + u.zoom_params.z * 0.5);
    outRGB = mix(outRGB, onionRGB / max(onionAmt, 0.001), onionCov);
  }
  // ── Idea 5: light table ─────────────────────────────────────────────
  // Backlight under the stack. Pale paper transmits it; onion ink blocks it.
  // A one-layer ring is still a single drawing on the table.
  let sheetL = dot(outRGB, vec3<f32>(0.2126, 0.7152, 0.0722));
  let inkBlock = select(0.0, clamp(onionAmt / max(totalWeight, 1e-3), 0.0, 1.0), totalWeight > 0.001);
  let table = smoothstep(0.40, 0.88, sheetL) * (1.0 - inkBlock) * 0.11;
  outRGB = outRGB + vec3<f32>(0.55, 0.72, 1.0) * table;
  // Punches: older sheets when the ring has them, otherwise the live sheet.
  var holeCov = 0.0;
  if (totalWeight > 0.001 && holeAmt > 0.001) {
    holeCov = clamp(holeAmt, 0.0, 1.0);
    outRGB = mix(outRGB, holeRGB / holeAmt, clamp(holeAmt * 1.6, 0.0, 0.9));
  } else {
    holeCov = pegHoles(uv, 0.0);
    outRGB = mix(outRGB, vec3<f32>(0.72, 0.82, 0.95), holeCov);
  }
  // Alpha encodes temporal echo energy: how much history overrides the base frame.
  let echoEnergy = clamp(length(accumulated.rgb - base.rgb) * blendMix, 0.0, 1.0);
  let alpha = clamp(base.a * (1.0 - blendMix) + echoEnergy + bass * 0.15 + holeCov * 0.25, 0.0, 1.0);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, vec4<f32>(aces(outRGB), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  // A = clean luma ring (see header): newest age first, shifted one slot per frame.
  let cHere = textureLoad(dataTextureC, coord, 0);
  let baseLuma = dot(base.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  textureStore(dataTextureA, coord, vec4<f32>(baseLuma, cHere.r, cHere.g, cHere.b));
}
