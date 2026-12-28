// ═══════════════════════════════════════════════════════════════════
//  Alpha Depth Fog Volumetric
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-08-27, 2026-11-15, 2026-12-28
//  Ideas: source-tinted in-scatter; mid-slab multiple scatter; aerial cooling
//  Ideas (2026-12-28): ridge mist behind nearer edges; lamp aureole; displaced rim round the pointer
//  A packing: ACES display RGB, transmittance in alpha
// ═══════════════════════════════════════════════════════════════════
// Layered turbulent extinction. A/C packing remains
// [tone-mapped fogged display rgb, transmittance]. B and extraBuffer are unused.

#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14),
               vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0)), w.x), w.y);
}

fn fbm(p: vec2<f32>) -> f32 {
  var q = p;
  var value = 0.0;
  var amplitude = 0.5;
  for (var i = 0; i < 4; i = i + 1) {
    value += noise(q) * amplitude;
    q = mat2x2<f32>(0.8, 0.6, -0.6, 0.8) * q * 2.07 + vec2<f32>(4.3, 8.1);
    amplitude *= 0.5;
  }
  return value;
}

fn safeCoord(uv: vec2<f32>, resolution: vec2<f32>) -> vec2<i32> {
  return clamp(vec2<i32>(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * resolution),
               vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1));
}

fn historyAt(uv: vec2<f32>, resolution: vec2<f32>) -> vec4<f32> {
  return textureLoad(dataTextureC, safeCoord(uv, resolution), 0);
}

fn depthAt(uv: vec2<f32>) -> f32 {
  return clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler,
                                  clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let aspectVec = vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
  let time = u.config.x;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let held = u.zoom_config.w > 0.5;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let depth = depthAt(uv);

  let density = mix(0.08, 2.6, u.zoom_params.x) * (1.0 + bass * 0.42);
  let height = mix(0.15, 1.35, u.zoom_params.y);
  let turbulence = mix(0.04, 1.0, u.zoom_params.z);
  let colorTemperature = u.zoom_params.w;
  let distanceThroughFog = max(1.0 - depth, 0.0);
  let pointerDelta = (uv - mouse) * aspectVec;
  let pointerDist = length(pointerDelta);
  let pointerClear = exp(-pointerDist * (8.0 + height * 3.0)) * select(0.18, 0.92, held);

  var clickDisturbance = 0.0;
  var clickSwirl = vec2<f32>(0.0);
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 3.6) {
      let delta = (uv - ripple.xy) * aspectVec;
      let rd = length(delta);
      let front = age * (0.21 + bass * 0.08);
      let shell = exp(-abs(rd - front) * 36.0) * exp(-age * 0.72);
      clickDisturbance += shell;
      clickSwirl += vec2<f32>(-delta.y, delta.x) / max(rd, 0.001) / aspectVec * shell;
    }
  }

  var opticalDepth = 0.0;
  var lightEnergy = 0.0;
  for (var layer = 0; layer < 7; layer = layer + 1) {
    let z = (f32(layer) + 0.5) / 7.0 * distanceThroughFog;
    let wind = vec2<f32>(time * 0.032 + mids * 0.06, -time * 0.014 - treble * 0.04);
    let layerUV = uv * mix(2.4, 7.8, z) + wind * (1.0 + z * 1.7) + clickSwirl * turbulence * 0.06;
    let billow = fbm(layerUV + vec2<f32>(z * 9.0, -z * 5.0));
    let vertical = exp(-max(uv.y - (1.0 - height * 0.72), 0.0) * (2.0 + height * 4.0));
    let stratum = mix(0.72, billow * 1.45, turbulence) * vertical;
    opticalDepth += stratum * density * distanceThroughFog / 7.0;
    lightEnergy += pow(max(billow - 0.35, 0.0), 2.0) * (1.0 - z) / 7.0;
  }

  opticalDepth *= 1.0 + clickDisturbance * (0.25 + turbulence * 0.4);
  // ── Idea (2026-12-28): ridge mist ──────────────────────────────
  // Fog lies in the hollow behind every nearer edge. Taps toward the viewer
  // (down the frame) look for a sudden step nearer, not a slope; the closer that
  // edge, the thicker the mist at the foot of whatever stands behind it.
  var hollow = 0.0;
  var before = depth;
  // A static per-pixel offset turns the tap spacing into fine grain, not steps.
  let spin = fract(52.9829189 * fract(dot(vec2<f32>(gid.xy), vec2<f32>(0.06711056, 0.00583715))));
  for (var k = 0; k < 8; k = k + 1) {
    let s = (f32(k) + spin) / 8.0;
    let lip = depthAt(uv + vec2<f32>(0.0, s * (0.10 + height * 0.06)));
    hollow = max(hollow, smoothstep(0.06, 0.24, lip - before) * (1.0 - s) * (1.0 - s * 0.4));
    before = lip;
  }
  let mistBillow = noise(vec2<f32>(uv.x * 6.0 + time * 0.045, uv.y * 11.0 - time * 0.01));
  opticalDepth += hollow * density * mix(0.75, mistBillow * 1.6, turbulence) * 1.5;
  opticalDepth *= 1.0 - pointerClear;
  // ── Idea (2026-12-28): displaced rim ───────────────────────────
  // The fog pushed out of the pointer's hole piles up in a billowing collar.
  let collarNoise = noise(uv * aspectVec * 9.0 + vec2<f32>(-time * 0.05, time * 0.03));
  let collarR = 0.20 + (collarNoise - 0.5) * 0.10 * (0.4 + turbulence);
  let collarX = (pointerDist - collarR) / 0.055;
  opticalDepth += exp(-collarX * collarX) * density * distanceThroughFog
                * (0.35 + collarNoise * 0.9) * select(0.10, 0.75, held);
  let transmittance = clamp(exp(-opticalDepth), 0.0, 1.0);
  let warm = vec3<f32>(1.05, 0.68, 0.36);
  let neutral = vec3<f32>(0.64, 0.72, 0.78);
  let cool = vec3<f32>(0.28, 0.52, 1.08);
  let fogColor = mix(mix(warm, neutral, smoothstep(0.0, 0.5, colorTemperature)),
                     mix(neutral, cool, smoothstep(0.5, 1.0, colorTemperature)),
                     smoothstep(0.38, 0.62, colorTemperature));
  let source = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  // ── Idea 3: aerial cooling ─────────────────────────────────────
  // Far pixels drift toward the cool stop. A warm temperature slider
  // keeps the near fog warm and weakens the drift.
  let aerial = distanceThroughFog * (1.0 - colorTemperature) * 0.55;
  let body = mix(fogColor, cool, clamp(aerial, 0.0, 0.7));
  // ── Idea 1: source-tinted in-scatter ───────────────────────────
  // Bright cloth behind the fog lends its colour to the veil.
  let srcLuma = clamp(dot(source.rgb, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
  let scatterTint = mix(body, source.rgb, srcLuma * 0.4);
  // ── Idea (2026-12-28): lamp aureole ────────────────────────────
  // Fog scatters light forward by small angles: bright spots spread a halo
  // into the veil. Sixteen spiral taps, turned per pixel so the lamp does not
  // print copies of itself; the radius follows the fog in the way.
  let haze = 1.0 - transmittance;
  let haloR = 0.015 + 0.07 * haze;
  var aureole = vec3<f32>(0.0);
  for (var k = 0; k < 16; k = k + 1) {
    let rr = (f32(k) + spin) / 16.0;
    let ang = f32(k) * 2.3999632 + spin * 6.2831853;
    let lamp = textureSampleLevel(readTexture, u_sampler,
      clamp(uv + vec2<f32>(cos(ang), sin(ang)) * haloR * rr / aspectVec, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let lampL = dot(lamp, vec3<f32>(0.299, 0.587, 0.114));
    aureole += lamp * smoothstep(0.72, 0.95, lampL) * (1.3 - rr) / 16.0;
  }
  let silverLining = lightEnergy * (0.35 + treble * 0.72) + clickDisturbance * treble * 0.18;
  var hdr = source.rgb * transmittance + scatterTint * (1.0 - transmittance) * (0.78 + mids * 0.15);
  // ── Idea 2: mid-slab multiple scatter ──────────────────────────
  // The lining peaks where the slab is half transmitting. A floor
  // keeps the existing glow at the thin and opaque extremes.
  let midSlab = 4.0 * transmittance * (1.0 - transmittance);
  hdr += scatterTint * silverLining * (0.45 + 0.55 * midSlab);
  hdr += aureole * haze * (1.0 - srcLuma * 0.6) * 0.9;
  // Drift of about a pixel per frame; an offset that grew with time walked off the frame.
  let history = historyAt(uv - vec2<f32>(1.0 / resolution.x, 0.0) - clickSwirl * 0.002, resolution);
  // C holds display colour, so it is blended after ACES.
  let display = mix(aces(max(hdr, vec3<f32>(0.0))), clamp(history.rgb, vec3<f32>(0.0), vec3<f32>(1.0)),
                    clamp(0.02 + turbulence * 0.045, 0.0, 0.07));
  let result = vec4<f32>(display, transmittance);

  textureStore(dataTextureA, coord, result);
  textureStore(writeTexture, coord, result);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
