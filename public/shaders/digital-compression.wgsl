// ═══════════════════════════════════════════════════════════════════
//  Digital Compression
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, click-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-27, 2026-12-07
//  Ideas: AC quantization (§12.2B); mosquito noise on the block edge; progressive refinement lag; DCT basis ringing
//  A packing: state — r = held crush (influence after refinement lag), g = artifact strength, b = blocks*0.01,
//             a = -197 - 0.99*fract(t/8) (band (-198,-197] tag + clock). Texels (0,0)/(1,0) instead hold the focus
//             spring: (0,0) = (pos.x, pos.y, vel.x, tag), (1,0) = (vel.y, 0, 0, tag). C (previous A) is read there and at
//             the same texel. ACES on display only.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn rgb2yuv(rgb: vec3<f32>) -> vec3<f32> {
  let y = 0.29900 * rgb.r + 0.58700 * rgb.g + 0.11400 * rgb.b;
  let u = -0.14713 * rgb.r - 0.28886 * rgb.g + 0.43600 * rgb.b;
  let v = 0.61500 * rgb.r - 0.51499 * rgb.g - 0.10001 * rgb.b;
  return vec3<f32>(y, u, v);
}

fn yuv2rgb(yuv: vec3<f32>) -> vec3<f32> {
  let r = yuv.x + 1.13983 * yuv.z;
  let g = yuv.x - 0.39465 * yuv.y - 0.58060 * yuv.z;
  let b = yuv.x + 2.03211 * yuv.y;
  return vec3<f32>(r, g, b);
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn blockEdge(blockUV: vec2<f32>, blocks: f32, aspect: f32) -> f32 {
  let cell = fract(vec2<f32>(blockUV.x * blocks * aspect, blockUV.y * blocks));
  let edge = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y));
  return 1.0 - smoothstep(0.0, 0.1, edge);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let aspect = resolution.x / max(resolution.y, 0.001);
  let held = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let blockSizeParam = u.zoom_params.x;
  let colorDepthParam = u.zoom_params.y;
  let artifactParam = u.zoom_params.z;
  let focusRadius = u.zoom_params.w * select(1.0, 1.25, held);

  // RESCUE: HEAD kept the focus spring in extraBuffer[133..138], which the engine rewrites every frame while
  // thread (0,0) wrote it mid-dispatch, so workgroups saw either zeros (window in the corner) or the raw mouse and
  // identical runs tore differently. The spring now lives in C texels (0,0)/(1,0); every thread integrates the same
  // previous-frame state, so the window glides as intended and the output is deterministic.
  let clock = fract(time / 8.0) * 8.0;
  let tagNow = -197.0 - 0.99 * (clock / 8.0);
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let s1 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let prevClock0 = clamp(-197.0 - s0.a, 0.0, 0.99) / 0.99 * 8.0;
  let springGap = fract((clock - prevClock0) / 8.0) * 8.0;
  let springValid = s0.a <= -197.0 && s0.a > -198.0 && s1.a <= -197.0 && s1.a > -198.0 && springGap <= 0.5;
  var springPos = mouse;
  var springVel = vec2<f32>(0.0);
  if (springValid) {
    springPos = clamp(s0.xy, vec2<f32>(-0.5), vec2<f32>(1.5));
    springVel = clamp(vec2<f32>(s0.z, s1.x), vec2<f32>(-50.0), vec2<f32>(50.0));
    let dt = clamp(springGap, 0.001, 0.05);
    let omega = 10.0;
    let accel = (mouse - springPos) * (omega * omega) - springVel * (2.0 * omega);
    springVel += accel * dt;
    springPos += springVel * dt;
  }
  let smoothMouse = springPos;

  let dist = distance(vec2<f32>(uv.x * aspect, uv.y), vec2<f32>(smoothMouse.x * aspect, smoothMouse.y));
  var influence = smoothstep(focusRadius * 0.45, focusRadius, dist);

  var rippleClear = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age >= 0.0 && age < 1.0) {
      let rDist = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
      rippleClear += smoothstep(0.12, 0.0, rDist) * (1.0 - age);
    }
  }
  influence = clamp(influence - rippleClear * 0.7, 0.0, 1.0);

  // ── Idea 3: progressive refinement lag — an encoder does not jump to full quality the moment a region gets
  // the bit budget: blocks the focus window (or a click) newly uncovers refine over a few frames (tau 0.35 s),
  // while a region leaving the window re-crushes at once. The held crush is state, never colour.
  // Fully crushed texels (influence 1) cannot be raised further, so only texels inside the window read C.
  let isSpringTexel = global_id.y == 0u && global_id.x < 2u;
  if (influence < 0.999 && !isSpringTexel) {
    let prevS = textureLoad(dataTextureC, coord, 0);
    let prevClock = clamp(-197.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let refineGap = fract((clock - prevClock) / 8.0) * 8.0;
    let refineValid = prevS.a <= -197.0 && prevS.a > -198.0 && refineGap <= 0.5;
    let heldCrush = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-refineGap / 0.35), refineValid);
    influence = max(influence, heldCrush);
  }

  let bassBlockBoost = 1.0 + bass * 0.5;
  let blocks = mix(256.0, 16.0, blockSizeParam * influence) / bassBlockBoost;
  let blockUV = vec2<f32>(
    floor(uv.x * blocks * aspect) / max(blocks * aspect, 0.001),
    floor(uv.y * blocks) / max(blocks, 0.001)
  );

  let noise = hash12(blockUV * 10.0 + time);
  let artifactThresh = artifactParam * 0.1 * influence * (1.0 + treble * 0.5);
  let displaceActive = step(0.001, artifactParam) * step(noise, artifactThresh);
  let displaceX = (noise - 0.5) * 0.1 * displaceActive;
  let sampleUV = clamp(vec2<f32>(blockUV.x + displaceX, blockUV.y), vec2<f32>(0.0), vec2<f32>(1.0));

  let sampled = textureSampleLevel(readTexture, non_filtering_sampler, sampleUV, 0.0);
  var color = sampled.rgb;

  // ── Idea 1: AC quantization (§12.2B) ────────────────────────────
  // The block corner stays the DC. The pixel-minus-DC residual is rounded
  // to a step from Bit Crush and added back. Bit Crush at zero keeps the
  // flat block sample.
  let localRgb = textureSampleLevel(readTexture, non_filtering_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  let quantStep = max(mix(0.02, 0.18, colorDepthParam * influence), 0.001);
  let acQuant = round((localRgb - sampled.rgb) / quantStep) * quantStep;
  color += acQuant * step(0.001, colorDepthParam);

  let colorActive = step(0.001, colorDepthParam);
  let levels = mix(255.0, 2.0, colorDepthParam * influence);
  color = mix(color, floor(color * levels) / max(levels, 0.001), colorActive);

  let chromaActive = step(0.001, artifactParam);
  let yuv = rgb2yuv(color);
  let uvLevels = mix(255.0, 4.0, artifactParam * influence);
  let chromaColor = yuv2rgb(vec3<f32>(yuv.x, floor(yuv.y * uvLevels) / max(uvLevels, 0.001), floor(yuv.z * uvLevels) / max(uvLevels, 0.001)));
  color = mix(color, chromaColor, chromaActive);

  let edge = blockEdge(blockUV, blocks, aspect);
  color = mix(color, color * vec3<f32>(1.15, 0.9, 1.1), edge * mids * 0.35 * influence);

  // ── Idea 4: DCT basis ringing — a coarse quantiser keeps one dominant AC coefficient in busy blocks, so its
  // cosine basis pattern shows through as a faint checker/stripe texture inside the block.
  let lw = vec3<f32>(0.299, 0.587, 0.114);
  let busy = smoothstep(0.01, 0.08, abs(dot(localRgb - sampled.rgb, lw)));
  let basisAmp = artifactParam * influence * busy * 0.08;
  if (basisAmp > 0.0005) {
    let bcell = fract(vec2<f32>(uv.x * blocks * aspect, uv.y * blocks));
    let kh = hash12(blockUV * 31.0 + 5.3);
    let kx = 1.0 + floor(kh * 3.0);
    let ky = 1.0 + floor(fract(kh * 7.13) * 3.0);
    color += vec3<f32>(cos(3.14159265 * kx * bcell.x) * cos(3.14159265 * ky * bcell.y) * basisAmp);
  }

  // ── Idea 2: mosquito noise ──────────────────────────────────────
  // MPEG mosquito grain sits on the block edge this file already measures.
  // Artifacts still scales it. The phase steps with time, like a codec.
  let mozPhase = floor(time * 9.0);
  let mosquito = (hash12(blockUV * 13.0 + vec2<f32>(mozPhase, 2.7)) - 0.5) * edge * artifactParam * influence;
  color += vec3<f32>(mosquito * 0.4);

  color = acesToneMap(clamp(color, vec3<f32>(0.0), vec3<f32>(4.0)) * (0.96 + bass * 0.06));
  let artifactStrength = clamp(artifactParam * influence + displaceActive * 0.3, 0.0, 1.0);
  let alpha = clamp(artifactStrength * 0.5 + influence * 0.3 + bass * 0.2, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(color, alpha));
  var stateOut = vec4<f32>(influence, artifactStrength, blocks * 0.01, tagNow);
  if (isSpringTexel) {
    stateOut = select(vec4<f32>(springVel.y, 0.0, 0.0, tagNow), vec4<f32>(springPos, springVel.x, tagNow), global_id.x == 0u);
  }
  textureStore(dataTextureA, coord, stateOut);
  let depth = textureLoad(readDepthTexture, coord, 0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
