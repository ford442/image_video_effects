// ═══════════════════════════════════════════════════════════════════
//  cyber-organic-ecosystem
//  Category: advanced-hybrid
//  Features: mouse-driven, temporal, rgba-state-machine, organic, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Chunks From: cyber-organic.wgsl, alpha-multi-state-ecosystem.wgsl
//  Created: 2026-04-18
//  Upgraded: 2026-10-31, 2026-11-30
//  Ideas: scanner-beam inoculation; warped tissue and rim refraction; isotropic 9-point Laplacian (§12.2D); phosphor afterglow trail (bass); quantised sensor readout (treble)
//  A packing: raw (s1, s2, resourceLevel, toxin)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
    max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(0.001)),
    vec3<f32>(0.0), vec3<f32>(1.0));
}

// A.r of the corner texel marks C as this shader's own state (f16-exact, never a density).
// Without it (shader switched in after start, or after another shader's history) C is foreign
// and reads as an empty field that re-seeds; `time < 0.1` alone never fires mid-session.
const STATE_SENTINEL: f32 = -0.6875;
var<private> stateOwned: bool = false;

// Exact history load. Foreign history reads as an empty field.
fn stateAt(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  if (!stateOwned) { return vec4<f32>(0.0, 0.0, 0.5, 0.0); }
  let q = clamp(p, vec2<i32>(0), dims - vec2<i32>(1));
  var v = textureLoad(dataTextureC, q, 0);
  if (q.x == 0 && q.y == 0) { v.r = 0.0; }
  return v;
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(.1031, .1030, .0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}

fn noise(p: vec2<f32>) -> f32 {
  var i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  return mix(mix(dot(hash22(i + vec2<f32>(0.0, 0.0)), f - vec2<f32>(0.0, 0.0)),
                 dot(hash22(i + vec2<f32>(1.0, 0.0)), f - vec2<f32>(1.0, 0.0)), u2.x),
             mix(dot(hash22(i + vec2<f32>(0.0, 1.0)), f - vec2<f32>(0.0, 1.0)),
                 dot(hash22(i + vec2<f32>(1.0, 1.0)), f - vec2<f32>(1.0, 1.0)), u2.x), u2.y);
}

fn fbm(p: vec2<f32>) -> f32 {
  var val = 0.0;
  var amp = 0.5;
  var pos = p;
  for (var i = 0; i < 4; i++) {
    val += amp * noise(pos);
    pos = pos * 2.0;
    amp *= 0.5;
  }
  return val + 0.5;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let ps = 1.0 / res;
  let coord = vec2<i32>(i32(gid.x), i32(gid.y));
  let dims = vec2<i32>(res);
  let time = u.config.x;

  stateOwned = textureLoad(dataTextureC, vec2<i32>(0, 0), 0).r == STATE_SENTINEL;
  let aspect = res.x / res.y;

  let scanSpeed = u.zoom_params.x * 2.0;
  let organicScale = mix(5.0, 20.0, u.zoom_params.y);
  let revealRadius = u.zoom_params.z * 0.5;
  let pulseSpeed = u.zoom_params.w * 5.0;

  let mouse = u.zoom_config.yz;

  // Scanner front geometry (shared by inoculation and reveal mask)
  let scanPos = fract(time * scanSpeed * 0.2);
  let scanDist = abs(uv.x - scanPos);
  let scanMask = smoothstep(0.05, 0.0, scanDist) * 0.5;
  let scanNoise = noise(vec2<f32>(uv.y * 50.0, time * 10.0));
  let finalScanMask = scanMask * step(0.2, scanNoise);

  // === ECOSYSTEM SIMULATION ===
  let prevState = stateAt(coord, dims);
  var s1 = prevState.r;
  var s2 = prevState.g;
  var resourceLevel = prevState.b;
  var toxin = prevState.a;

  if (time < 0.1 || !stateOwned) {
    s1 = 0.0; s2 = 0.0; resourceLevel = 0.5; toxin = 0.0;
    let n1 = fract(sin(dot(uv, vec2<f32>(12.9898, 78.233))) * 43758.5453);
    if (n1 > 0.92) { s1 = 0.8; }
    let n2 = fract(sin(dot(uv + vec2<f32>(5.0), vec2<f32>(93.0, 17.0))) * 271.0);
    if (n2 > 0.95) { s2 = 0.7; }
  }

  s1 = clamp(s1, 0.0, 2.0);
  s2 = clamp(s2, 0.0, 2.0);
  resourceLevel = clamp(resourceLevel, 0.0, 2.0);
  toxin = clamp(toxin, 0.0, 2.0);

  // ── Idea 3: isotropic 9-point Laplacian (§12.2D) on exact dataTextureC ──
  let left = stateAt(coord + vec2<i32>(-1, 0), dims);
  let right = stateAt(coord + vec2<i32>(1, 0), dims);
  let down = stateAt(coord + vec2<i32>(0, -1), dims);
  let up = stateAt(coord + vec2<i32>(0, 1), dims);
  let dl = stateAt(coord + vec2<i32>(-1, -1), dims);
  let dr = stateAt(coord + vec2<i32>(1, -1), dims);
  let ul = stateAt(coord + vec2<i32>(-1, 1), dims);
  let ur = stateAt(coord + vec2<i32>(1, 1), dims);

  let lap9 = (left + right + down + up) * 0.20 + (dl + dr + ul + ur) * 0.05 - prevState;
  let lapS1 = lap9.r * 4.0;
  let lapS2 = lap9.g * 4.0;
  let lapResource = lap9.b * 4.0;
  let lapToxin = lap9.a * 4.0;

  let growthRate1 = mix(0.02f, 0.08f, 0.5f);
  let growthRate2 = mix(0.015f, 0.06f, 0.4f);

  let food1 = s1 * resourceLevel * growthRate1;
  let food2 = s2 * resourceLevel * growthRate2;
  let competition = s1 * s2 * 0.1;
  let toxinProduction1 = s1 * 0.005;
  let toxinProduction2 = s2 * 0.003;
  let toxinDamage = toxin * 0.02;

  resourceLevel += 0.001 - food1 - food2 + lapResource * 0.1;
  s1 += food1 - competition - toxinDamage + lapS1 * 0.05;
  s2 += food2 - competition - toxinDamage + lapS2 * 0.05;
  toxin += toxinProduction1 + toxinProduction2 - toxin * 0.01 + lapToxin * 0.08;
  toxin *= 0.95;
  s1 *= 0.998;
  s2 *= 0.998;

  // ── Idea 1: scanner-beam inoculation — sweeping scan line seeds spores & nutrients ──
  let beamCore = smoothstep(0.018, 0.0, scanDist) * step(0.15, scanNoise);
  let bandSelect = step(0.5, fract(uv.y * organicScale + time * 0.35));
  resourceLevel += beamCore * 0.08;
  s1 += beamCore * bandSelect * 0.06;
  s2 += beamCore * (1.0 - bandSelect) * 0.06;

  s1 = clamp(s1, 0.0, 2.0);
  s2 = clamp(s2, 0.0, 2.0);
  resourceLevel = clamp(resourceLevel, 0.0, 2.0);
  toxin = clamp(toxin, 0.0, 2.0);

  // Mouse nurtures
  let mouseDist = length(uv - mouse);
  let mouseDown = u.zoom_config.w;
  let mouseInfluence = smoothstep(0.1, 0.0, mouseDist) * mouseDown;
  resourceLevel += mouseInfluence * 0.5;
  toxin -= mouseInfluence * 0.3;
  toxin = max(toxin, 0.0);

  // Ripples seed life
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let rDist = length(uv - ripple.xy);
    let age = time - ripple.z;
    if (age < 1.0 && rDist < 0.04) {
      let strength = smoothstep(0.04, 0.0, rDist) * max(0.0, 1.0 - age);
      let sign = select(1.0, 0.0, f32(i) % 2.0 < 1.0);
      s1 += strength * sign * 0.5;
      s2 += strength * (1.0 - sign) * 0.5;
    }
  }
  s1 = clamp(s1, 0.0, 2.0);
  s2 = clamp(s2, 0.0, 2.0);
  resourceLevel = clamp(resourceLevel, 0.0, 2.0);

  let isCorner = gid.x == 0u && gid.y == 0u;
  textureStore(dataTextureA, coord, vec4<f32>(select(s1, STATE_SENTINEL, isCorner), s2, resourceLevel, toxin));

  // === VISUALIZATION ===
  let colorS1 = vec3<f32>(0.0, 0.8, 1.0) * min(s1, 1.0);
  let colorS2 = vec3<f32>(1.0, 0.2, 0.6) * min(s2, 1.0);
  let colorResource = vec3<f32>(0.2, 0.7, 0.2) * min(resourceLevel, 1.0) * 0.3;
  let colorToxin = vec3<f32>(0.3, 0.0, 0.4) * min(toxin, 1.0) * 0.5;
  var ecosystemColor = colorS1 + colorS2 + colorResource + colorToxin;
  ecosystemColor = clamp(ecosystemColor, vec3<f32>(0.0), vec3<f32>(1.0));

  let s1Grad = length(vec2<f32>(left.r - right.r, down.r - up.r));
  let s2Grad = length(vec2<f32>(left.g - right.g, down.g - up.g));
  let edgeHighlight = (s1Grad + s2Grad) * 2.0;
  ecosystemColor += vec3<f32>(1.0, 0.9, 0.5) * edgeHighlight * 0.3;
  ecosystemColor = clamp(ecosystemColor, vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Idea 2: warped tissue & rim refraction using the organic FBM warp vector ──
  let warp = vec2<f32>(
    fbm(uv * organicScale + vec2<f32>(time * 0.1, 0.0)) - 0.5,
    fbm(uv * organicScale + vec2<f32>(0.0, time * 0.1)) - 0.5
  );
  ecosystemColor = mix(ecosystemColor, vec3<f32>(0.8, 0.2, 0.6), 0.15);
  let warpedVeinUV = uv * organicScale * 2.0 + warp * 1.4 + time * 0.2;
  let vein = smoothstep(0.4, 0.6, abs(fbm(warpedVeinUV) - 0.5));
  ecosystemColor += vec3<f32>(max(vein * sin(time * pulseSpeed) * 0.5, 0.0), vein * 0.08, vein * 0.12);

  // === REVEAL MASKS ===
  let mouseUV = mouse;
  let distVec = (uv - mouseUV) * vec2<f32>(aspect, 1.0);
  let mDist = length(distVec);
  let mouseMask = smoothstep(revealRadius, revealRadius * 0.8, mDist);

  // ── Idea 4: phosphor afterglow — the beam's reveal persists and decays behind it (stateless:
  // wrapped distance behind scanPos). Bass lengthens and brightens the persistence (bounded).
  let audio = plasmaBuffer[0].xyz;
  let bass = clamp(audio.x, 0.0, 1.0);
  let treble = clamp(audio.z, 0.0, 1.0);
  let behind = fract(scanPos - uv.x);
  let glowLen = 0.07 + 0.13 * bass;
  let afterglow = exp(-behind / glowLen) * smoothstep(0.0, 0.01, behind) * (0.45 + 0.3 * bass)
                * step(0.001, scanSpeed);
  let reveal = clamp(mouseMask + finalScanMask + afterglow, 0.0, 1.0);

  // ── Idea 5: quantised sensor readout — where only the scanner (not the lens) reveals, the
  // tissue reads as the scanner's digitised output: posterised levels and a row raster.
  // Treble raises the raster contrast (bounded).
  let scanOnly = clamp(finalScanMask * 2.0 + afterglow, 0.0, 1.0) * (1.0 - mouseMask);
  let levels = 4.0;
  let quant = floor(ecosystemColor * levels + 0.5) / levels;
  let rowDim = select(1.0, 0.62 - 0.25 * treble, (gid.y & 1u) == 1u);
  ecosystemColor = mix(ecosystemColor, quant * rowDim, scanOnly);

  // Digital grid overlay on edge
  let grid = step(0.98, fract(uv.x * 50.0)) + step(0.98, fract(uv.y * 50.0 * aspect));
  let edge = smoothstep(0.0, 0.1, abs(reveal - 0.5)) * (1.0 - abs(reveal - 0.5) * 2.0);
  let gridOverlay = grid * edge * vec3<f32>(0.0, 1.0, 0.5);

  // Base image refracted across the organic transition rim by warp
  let refractedUV = clamp(uv + warp * ps * 18.0 * edge, vec2<f32>(0.0), vec2<f32>(1.0));
  let baseColor = textureSampleLevel(readTexture, u_sampler, refractedUV, 0.0);

  // Mix base with ecosystem
  let rawRgb = max(mix(baseColor.rgb, ecosystemColor, reveal) + gridOverlay, vec3<f32>(0.0));
  let mappedRgb = aces(rawRgb);
  let biomass = min(s1 + s2, 1.0);
  let outAlpha = clamp(mix(baseColor.a, 0.68 + biomass * 0.32, reveal) + edge * 0.15, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(mappedRgb, outAlpha));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
