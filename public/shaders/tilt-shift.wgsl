// ═══════════════════════════════════════════════════════════════════
//  Tilt Shift Miniature v2
//  Category: image
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Created: 2026-05-10
//  Upgraded: 2026-09-06, 2026-11-15, 2026-12-07
//  Ideas: hexagonal CoC aperture; specular bloom only in defocus; cat's-eye optical vignetting; Airy ring on defocus specular (§12.2F); focus-ring rack lag; focus breathing
//  A packing: state — every texel = (held focal-plane centre, held tilt angle, 0, -217 - 0.99*fract(t/8)) (band (-218,-217]
//             tag + clock); C is read at texel (0,0) only. writeTexture = ACES display RGBA, alpha = focus confidence.
//  Chunks From: scheimpflug-coc, aces-tonemap, chromatic-aberration
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Strength, y=FocusWidth, z=Saturation, w=TiltAngle

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = vec3<f32>(2.51);
  let b = vec3<f32>(0.03);
  let c = vec3<f32>(2.43);
  let d = vec3<f32>(0.59);
  let e = vec3<f32>(0.14);
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 4 — Airy-shaped weight. The first ring is lifted so it reads on a photo.
fn airyDisc(x: f32) -> f32 {
  let z = max(abs(x), 1e-4);
  let lobe = sin(z) / z;
  let ring = exp(-abs(z - 5.136) * 2.2) * 0.22;
  return max(lobe * lobe, ring);
}

fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
  var K = vec4<f32>(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
  var p = mix(vec4<f32>(c.bg, K.wz), vec4<f32>(c.gb, K.xy), step(c.b, c.g));
  let q = mix(vec4<f32>(p.xyw, c.r), vec4<f32>(c.r, p.yzx), step(p.x, c.r));
  let d = q.x - min(q.w, q.y);
  let e = 1.0e-10;
  return vec3<f32>(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

fn hsv2rgb(c: vec3<f32>) -> vec3<f32> {
  var K = vec4<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
  var p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
  return c.z * mix(K.xxx, clamp(p - K.xxx, vec3<f32>(0.0), vec3<f32>(1.0)), c.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  if (global_id.x >= u32(u.config.z) || global_id.y >= u32(u.config.w)) { return; }

  let resolution = u.config.zw;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;

  // Bass drives tilt angle oscillation
  let tiltOsc = sin(u.config.x * 2.0) * bass * 0.1;
  let strength = u.zoom_params.x * 24.0 * (1.0 + bass * 0.15);
  let focusWidth = u.zoom_params.y * 0.25 + 0.04;
  let saturation = u.zoom_params.z * 2.2 * (1.0 + mids * 0.15);
  let tiltTarget = (u.zoom_params.w - 0.5) * 1.2 + tiltOsc;

  // ── Idea 5: focus-ring rack lag — the lens is focused by turning a ring, so the focal plane racks toward the
  // pointer and settles (first-order, tau 0.15 s, real time) instead of jumping. The plane is uniform state: one texel.
  let focusTarget = u.zoom_config.z;
  let time = u.config.x;
  let prevS = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -217.0 && prevS.a > -218.0;
  let prevClock = clamp(-217.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let validS = inBand && dtS > 0.0 && dtS <= 0.5;
  let keep = select(0.0, exp(-dtS / 0.15), validS);
  let focusCenter = mix(focusTarget, clamp(prevS.r, -0.5, 1.5), keep);
  let tiltAngle = mix(tiltTarget, clamp(prevS.g, -1.0, 1.0), keep);

  // ── Idea 6: focus breathing — racking focus changes the lens's magnification a little; the frame scales about the
  // centre while the focal plane is still travelling, and is exactly HEAD once it has settled.
  let breathe = 1.0 + clamp((focusTarget - focusCenter) * 0.06, -0.03, 0.03);
  let uv = vec2<f32>(0.5) + (vec2<f32>(global_id.xy) / resolution - vec2<f32>(0.5)) / breathe;

  // Depth controls local blur radius (shallow DOF)
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // Scheimpflug principle: tilted focal plane
  let tiltedDist = abs(uv.y - focusCenter + tiltAngle * (uv.x - 0.5));
  let coc = smoothstep(focusWidth * 0.4, focusWidth * 1.6, tiltedDist) * strength * (0.6 + (1.0 - depth) * 0.8);
  let radius = max(coc, 0.5);

  // Angular blur kernel (golden angle spiral)
  var colorSum = vec3<f32>(0.0);
  var totalWeight = 0.001;
  let samples = 16.0;

  for (var i = 0.0; i < samples; i = i + 1.0) {
    let r = sqrt(i + 0.5) / sqrt(samples) * radius;
    let theta = 2.3999632 * i + tiltAngle * 3.0;
    let dir = vec2<f32>(cos(theta), sin(theta));
    let q = abs(dir * (r / max(radius, 0.5)));
    let hex = max(q.x * 0.866025 + q.y * 0.5, q.y);
    let hexW = 1.0 - smoothstep(0.92, 1.08, hex);
    // ── Idea 3: cat's-eye optical vignetting ─────────────────────
    // Off axis, the barrel clips the outward side of the hex. The sharp band stays round.
    let aspect = resolution.x / max(resolution.y, 1.0);
    let fromAxis = (uv - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0);
    let catGate = smoothstep(0.18, 0.62, length(fromAxis)) * smoothstep(1.2, 7.0, coc);
    let catW = mix(1.0, 1.0 - smoothstep(-0.15, 0.55, dot(dir, fromAxis)), catGate);
    let offset = dir * r / resolution;
    let sampleUV = clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0));
    let tap = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
    // ── Idea 4: Airy ring on defocus specular taps (§12.2F) ──────
    let tapHi = max(dot(tap, vec3<f32>(0.2126, 0.7152, 0.0722)) - 0.72, 0.0);
    let specGate = smoothstep(0.02, 0.2, tapHi) * smoothstep(1.0, 6.0, coc);
    let w = hexW * catW * mix(1.0, airyDisc(7.0156 * r / max(radius, 0.5)), specGate);
    colorSum += tap * w;
    totalWeight += w;
  }

  var finalColor = colorSum / totalWeight;
  let sharp = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let hi = max(dot(sharp, vec3<f32>(0.2126, 0.7152, 0.0722)) - 0.72, 0.0);
  finalColor += sharp * hi * smoothstep(0.8, 6.0, coc) * 0.55;

  // Chromatic aberration in out-of-focus areas
  let caStrength = coc * 0.003;
  let rOffset = clamp(uv + vec2<f32>(caStrength, -caStrength * 0.5), vec2<f32>(0.0), vec2<f32>(1.0));
  let bOffset = clamp(uv - vec2<f32>(caStrength * 0.5, caStrength), vec2<f32>(0.0), vec2<f32>(1.0));
  finalColor.r = mix(finalColor.r, textureSampleLevel(readTexture, u_sampler, rOffset, 0.0).r, smoothstep(0.5, 4.0, coc));
  finalColor.b = mix(finalColor.b, textureSampleLevel(readTexture, u_sampler, bOffset, 0.0).b, smoothstep(0.5, 4.0, coc));

  // Toy miniature aesthetic: boosted saturation
  var hsv = rgb2hsv(finalColor);
  hsv.y = clamp(hsv.y * saturation, 0.0, 1.0);
  finalColor = hsv2rgb(hsv);

  // Vignette on blurred regions
  let edgeDist = length(uv - 0.5);
  let blurVignette = 1.0 - smoothstep(0.3, 0.75, edgeDist) * smoothstep(0.0, 8.0, coc) * 0.4;
  finalColor *= blurVignette;

  // ACES tone mapping
  finalColor = acesToneMap(finalColor);

  // Alpha: in_focus_confidence × saturation_boost × depth
  let focusConf = 1.0 - smoothstep(focusWidth * 0.3, focusWidth * 1.2, tiltedDist);
  let satBoost = hsv.y / max(saturation, 0.001);
  let alpha = clamp(focusConf * satBoost * (0.2 + depth * 0.8), 0.0, 1.0);

  let fc = vec4<f32>(finalColor, alpha);

  textureStore(writeTexture, vec2<i32>(global_id.xy), fc);
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(focusCenter, tiltAngle, 0.0, -217.0 - 0.99 * (clock / 8.0)));
}
