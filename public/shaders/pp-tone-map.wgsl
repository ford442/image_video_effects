// ═══════════════════════════════════════════════════════════════════
//  PP Tone Map
//  Category: post-processing
//  Features: audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-06, 2026-11-15, 2026-12-07
//  Ideas: continuous algorithm mix; hue-preserving contrast; underexposure toe (§12.2A); hue-stable highlight shoulder; eye-adaptation lag; Purkinje shift while dark-adapting
//  A packing: display RGBA (tone-mapped; no second ACES), except texel (0,0) = adaptation state
//             (adapted log2 L, scene log2 L, 0, -246 - 0.99*fract(t/8)); C(0,0) read back as that state
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn uncharted2Tonemap(x: vec3<f32>) -> vec3<f32> {
  let A = 0.15; let B = 0.50; let C = 0.10; let D = 0.20; let E = 0.02; let F = 0.30;
  let W = 11.2;
  let whiteScale = 1.0 / (((W * (A * W + C * B) + D * E) / (W * (A * W + B) + D * F)) - E / F);
  var c = ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
  c *= whiteScale;
  return clamp(c, vec3<f32>(0.0), vec3<f32>(1.0));
}

fn reinhardToneMap(x: vec3<f32>) -> vec3<f32> {
  return x / (1.0 + x);
}

fn agxToneMap(x: vec3<f32>) -> vec3<f32> {
  let sigmoid = (x * (x * 0.8 + 0.1)) / (x * (x * 0.7 + 0.4) + 0.05);
  return clamp(sigmoid, vec3<f32>(0.0), vec3<f32>(1.0));
}

fn applyExposure(color: vec3<f32>, exposure: f32) -> vec3<f32> {
  let scaled = color * pow(2.0, exposure);
  // ── Idea 3: underexposure toe (§12.2A) ─────────────────────────
  // Below middle exposure, shadows roll off. At exposure ≥ 0 the four curves see `scaled` unchanged.
  let under = max(-exposure, 0.0);
  let k = under * 0.22;
  let safe = max(scaled, vec3<f32>(0.0));
  let toe = safe * (1.0 + k) / (safe + vec3<f32>(k + 1e-4));
  return mix(scaled, toe, step(0.001, under));
}

fn applyContrastHue(color: vec3<f32>, contrast: f32) -> vec3<f32> {
  let l = dot(color, vec3<f32>(0.2126, 0.7152, 0.0722));
  let newL = (l - 0.5) * contrast + 0.5;
  return color * (newL / max(l, 1e-4));
}

fn applySaturation(color: vec3<f32>, saturation: f32) -> vec3<f32> {
  let l = dot(color, vec3<f32>(0.2126, 0.7152, 0.0722));
  return mix(vec3<f32>(l), color, saturation);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let bass = plasmaBuffer[0].x;

  let algorithm = clamp(u.zoom_params.x, 0.0, 1.0);
  let exposure = (u.zoom_params.y - 0.5) * 4.0 + bass * 0.15;
  let contrast = max(u.zoom_params.z * 2.0, 0.01);
  let saturation = u.zoom_params.w * 2.0;
  let time = u.config.x;

  // ── Idea 5: eye-adaptation lag ─────────────────────────────────
  // The eye's adapted level (log2 scene luminance) lives in texel (0,0). Only the
  // transient (scene − adapted) moves exposure: a still frame is untouched, a cut to a
  // brighter scene dazzles and settles, a cut to dark goes murky and opens up.
  let state = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let clockNow = fract(time / 8.0) * 8.0;
  var dtAdapt = clockNow + (state.a + 246.0) / 0.99 * 8.0;
  dtAdapt = select(dtAdapt, dtAdapt + 8.0, dtAdapt < 0.0);
  let stateOk = state.a <= -246.0 && state.a > -247.0 && dtAdapt <= 0.5;
  let adaptedPrev = clamp(state.r, -14.0, 8.0);
  let scenePrev = clamp(state.g, -14.0, 8.0);
  let stops = select(0.0, clamp(0.6 * (scenePrev - adaptedPrev), -1.5, 1.5), stateOk);

  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  // The adaptation gain scales after the slider's toe, so the toe's own curve is unchanged.
  var color = applyExposure(src.rgb, exposure) * exp2(stops);

  let c0 = acesToneMap(color);
  let c1 = uncharted2Tonemap(color);
  let c2 = reinhardToneMap(color);
  let c3 = agxToneMap(color);
  let t = algorithm * 3.0;
  var ldr = mix(c0, c1, clamp(t, 0.0, 1.0));
  ldr = mix(ldr, c2, clamp(t - 1.0, 0.0, 1.0));
  ldr = mix(ldr, c3, clamp(t - 2.0, 0.0, 1.0));

  ldr = applyContrastHue(ldr, contrast);
  ldr = applySaturation(ldr, saturation);
  // ── Idea 4: hue-stable highlight shoulder ──────────────────────
  // The hottest channel used to hit 1 first and shift the hue. Mid-grey contrast is unchanged.
  let peak = max(ldr.r, max(ldr.g, ldr.b));
  let shoulder = smoothstep(0.78, 1.05, peak);
  let lSh = dot(max(ldr, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722));
  ldr = mix(ldr, vec3<f32>(lSh), shoulder * 0.4);
  // ── Idea 6: Purkinje shift while dark-adapting ─────────────────
  // While the eye is still adapted brighter than the scene, rods take the shadows:
  // they lose colour and lean blue. Relative channel gains, zero at steady state.
  let purk = clamp(-stops, 0.0, 1.5) * 0.45;
  if (purk > 0.0) {
    let lP = dot(max(ldr, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722));
    let rod = purk * (1.0 - smoothstep(0.05, 0.4, lP));
    ldr = mix(ldr, vec3<f32>(lP), rod * 0.7);
    ldr = ldr * (vec3<f32>(1.0) + rod * (vec3<f32>(0.75, 1.0, 1.45) - vec3<f32>(1.0)));
  }
  ldr = clamp(ldr, vec3<f32>(0.0), vec3<f32>(1.0));

  let rolloff = smoothstep(0.55, 1.0, dot(ldr, vec3<f32>(0.2126, 0.7152, 0.0722)));
  let alpha = clamp(src.a * 0.6 + rolloff * 0.4, 0.0, 1.0);
  let outCol = vec4<f32>(ldr, alpha);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeTexture, coord, outCol);
  var aOut = outCol;
  if (gid.x == 0u && gid.y == 0u) {
    // Scene meter: 16 sparse taps, mean log2 luminance of the source.
    var logSum = 0.0;
    for (var j = 0; j < 16; j += 1) {
      let tuv = (vec2<f32>(f32(j % 4), f32(j / 4)) + 0.5) / 4.0;
      let ts = textureSampleLevel(readTexture, u_sampler, tuv, 0.0).rgb;
      logSum += log2(max(dot(max(ts, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722)), 1e-3));
    }
    let sceneLog = clamp(logSum / 16.0, -14.0, 8.0);
    let tauA = select(1.1, 0.35, sceneLog > adaptedPrev); // light adaptation is faster than dark
    let adaptedRaw = select(sceneLog, sceneLog + (adaptedPrev - sceneLog) * exp(-dtAdapt / tauA), stateOk);
    let adapted = clamp(adaptedRaw, sceneLog - 3.0, sceneLog + 3.0); // the eye's adaptation range
    aOut = vec4<f32>(adapted, sceneLog, 0.0, -246.0 - 0.99 * fract(time / 8.0));
  }
  textureStore(dataTextureA, coord, aOut);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
