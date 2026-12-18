// ═══════════════════════════════════════════════════════════════════
//  Crystal Lattice Growth
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba, procedural
//  Complexity: Medium-High
//  Created: 2026-05-30
//  Upgraded: 2026-12-14
//  Ideas: twin-boundary mirror on odd arms; hopper inner-edge on each segment; growth striae; faceted nucleation core; inclusion veils; triple junctions; growth-front cap on the outermost tip; re-entrant notch at mid-segment
//  A packing: raw HDR display RGBA in A; ACES on writeTexture
//  Mineral dendrites crystallise from a nucleation seed, each
//  branch angle tuned to the golden ratio. Bass pulses growth.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Symmetry, y=GrowthRate, z=Hue, w=Thickness

// Segment SDF: distance from p to segment a→b
fn sdSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1.0e-5), 0.0, 1.0);
  return length(pa - ba * h);
}

// Draw one recursive crystal branch, depth levels deep
fn crystalBranch(
  p: vec2<f32>,
  origin: vec2<f32>, direction: vec2<f32>,
  length_: f32, depth: u32,
  time: f32, bass: f32, thickness: f32
) -> f32 {
  var glow = 0.0;
  var o = origin;
  var d = direction;
  var l = length_;
  var thk = thickness;

  for (var i = 0u; i < 5u; i++) {
    if (i >= depth) { break; }
    let glow0 = glow;
    let tip = o + d * l;
    let dist = sdSeg(p, o, tip);
    glow += exp(-dist * dist / (thk * thk * 2.0)) * (1.0 - f32(i) * 0.15);

    // Idea 2 — hopper face: a parallel inner edge so the segment reads hollow.
    let nrm = vec2<f32>(-d.y, d.x);
    let nLen = max(length(nrm), 1.0e-4);
    let n = nrm / nLen;
    let hop = sdSeg(p, o + n * thk * 2.4, tip + n * thk * 2.4);
    glow += exp(-hop * hop / (thk * thk * 2.0)) * 0.42 * (1.0 - f32(i) * 0.15);

    // Idea 3 — growth striae: lines along the segment, inside the arm.
    let across = abs(dot(p - o, n));
    let stria = abs(fract(across / max(thk, 1.0e-4) * 2.6) - 0.5);
    let onArm = exp(-dist * dist / (thk * thk * 2.0));
    glow += exp(-stria * stria * 46.0) * onArm * 0.22 * (1.0 - f32(i) * 0.12);

    // ── Idea: inclusion veils — dust planes along the growth axis ──
    let ba = tip - o;
    let alongH = clamp(dot(p - o, ba) / max(dot(ba, ba), 1.0e-5), 0.0, 1.0);
    let veil = abs(fract(alongH * 3.0) - 0.5);
    glow += exp(-veil * veil * 70.0) * onArm * 0.18;

    // Re-entrant notch: the hopper face caves in at the middle of the segment.
    // Scales only this segment's own glow, so it dents the face instead of
    // erasing the arm and any arm crossing it.
    let notch = exp(-pow((alongH - 0.5) * 5.5, 2.0));
    glow = glow0 + (glow - glow0) * (1.0 - 0.5 * notch);
    // Growth-front cap: only the outermost tip, wider than the junction dot.
    if (i + 1u >= depth) {
      let cap = exp(-dot(p - tip, p - tip) / 0.0009);
      glow += cap * (1.35 + bass * 0.45);
    }

    // ── Idea: triple junction where the child branch leaves the parent ──
    let junction = exp(-dot(p - tip, p - tip) / max(thk * thk * 2.2, 1.0e-6));
    glow += junction * 0.5;

    // Branch: two children at ±golden angle
    let goldenAngle = 2.399963;  // ~137.5 degrees in radians
    let leftAngle = goldenAngle * 0.5;
    let childLen = l * 0.65;
    let cos1 = cos(leftAngle);
    let sin1 = sin(leftAngle);
    let childDir = vec2<f32>(cos1 * d.x - sin1 * d.y, sin1 * d.x + cos1 * d.y);
    let tip2 = o + d * l;
    let subDist = sdSeg(p, tip2, tip2 + childDir * childLen);
    glow += exp(-subDist * subDist / (thk * thk * 4.0)) * 0.5 * (1.0 - f32(i) * 0.2);

    // Advance along current branch for next iteration
    o = tip;
    l = childLen;
    thk *= 0.7;
  }
  return glow;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }
  let coord = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / vec2<f32>(dims);
  let t = u.config.x;

  let bass   = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids   = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  let symCount  = i32(mix(3.0, 12.0, u.zoom_params.x));
  let growRate  = mix(0.1, 1.0, u.zoom_params.y) * (1.0 + bass * 0.4);
  let hueBase   = fract(u.zoom_params.z + t * 0.04 + mids * 0.1);
  let thickness = mix(0.005, 0.025, u.zoom_params.w) * (1.0 + bass * 0.3);

  // Mouse attraction of nucleation seed
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z) * 2.0 - 1.0;
  let aspect = u.config.z / max(u.config.w, 1.0);
  var p = (uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  p -= mouse * 0.35 * u.zoom_config.w;

  var totalGlow = 0.0;
  let branchLen = (0.15 + 0.5 * growRate) * (0.8 + 0.2 * sin(t * 0.4));
  let depth = 4u;

  // Radial symmetry: spawn arms at equal angles.
  // Idea 1 — twin-boundary: odd arms query a reflected copy of p.
  let twinN = vec2<f32>(cos(t * 0.07), sin(t * 0.07));
  for (var a = 0; a < symCount; a++) {
    let armAngle = f32(a) * 6.28318 / f32(symCount) + t * 0.05;
    let armDir = vec2<f32>(cos(armAngle), sin(armAngle));
    let isTwin = (a % 2) == 1;
    let qp = select(p, p - 2.0 * twinN * dot(p, twinN), isTwin);
    totalGlow += crystalBranch(qp, vec2<f32>(0.0), armDir, branchLen, depth, t, bass, thickness);
  }

  // Idea 4 — faceted nucleation seed the arms leave.
  let coreR = length(p);
  let coreN = f32(max(symCount, 3));
  let coreAng = abs(fract(atan2(p.y, p.x) * coreN / 6.2831853 + 0.5) - 0.5);
  let coreFace = 1.0 - smoothstep(0.08, 0.22, coreAng);
  let core = exp(-coreR * coreR / 0.0022) * (0.45 + 0.55 * coreFace);
  totalGlow += core * (1.15 + bass * 0.35);

  // Clicks seed short-lived secondary crystallisation fronts.
  var clickFront = 0.0;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var i = 0u; i < rippleCount; i++) {
    let ripple = u.ripples[i];
    let age = t - ripple.z;
    if (age > 0.0 && age < 3.0) {
      let center = (vec2<f32>(ripple.x, 1.0 - ripple.y) * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
      let radius = age * (0.22 + growRate * 0.12);
      clickFront += exp(-abs(distance(p, center) - radius) * 42.0) * exp(-age * 1.2);
    }
  }
  totalGlow += min(clickFront, 1.5) * (0.5 + treble);

  // Colour: prismatic mapping along hue spectrum
  let hue = fract(hueBase + totalGlow * 0.15 + treble * 0.05);
  var col = vec3<f32>(
    0.5 + 0.5 * cos(6.2832 * hue),
    0.5 + 0.5 * cos(6.2832 * (hue + 0.33)),
    0.5 + 0.5 * cos(6.2832 * (hue + 0.67))
  ) * min(totalGlow, 2.5);

  // Facets: small angular ripple adds crystalline refractive shimmer
  let facet = 0.5 + 0.5 * cos(atan2(p.y, p.x) * f32(symCount * 2));
  col *= 0.85 + 0.15 * facet;

  // Dark mineral background
  col = mix(vec3<f32>(0.02, 0.02, 0.04), col, min(totalGlow * 0.8, 1.0));

  // Chromatic aberration
  let caStr = 0.003 * (1.0 + bass);
  col = vec3<f32>(col.r + caStr, col.g, col.b - caStr * 0.5);

  // Exact temporal load: the host copies display history A → C.
  let history = textureLoad(dataTextureC, coord, 0);
  let historyMix = 0.06 + bass * 0.08;
  let hdrColor = clamp(mix(col, history.rgb, historyMix), vec3<f32>(0.0), vec3<f32>(6.0));
  let mappedColor = acesToneMap(hdrColor * 1.1);
  let luma = dot(mappedColor, vec3<f32>(0.299, 0.587, 0.114));
  let alpha = clamp(luma * 0.75 + totalGlow * 0.12 + clickFront * 0.12, 0.0, 1.0);
  let depth2 = clamp(1.0 - length(p) * 0.5, 0.0, 1.0);

  let finalColor = vec4<f32>(mappedColor, alpha);
  textureStore(writeTexture,      coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth2, 0.0, 0.0, 0.0));
  textureStore(dataTextureA,      coord, vec4<f32>(hdrColor, alpha));
}
