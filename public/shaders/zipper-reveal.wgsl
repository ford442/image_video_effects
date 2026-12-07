// ═══════════════════════════════════════════════════════════════════
//  Zipper Reveal v2
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Chunks From: zipper-reveal
//  Created: 2026-05-30
//  Upgraded: 2026-09-11, 2026-11-01, 2026-12-07
//  Ideas: slider puller at zipper head; staggered L/R teeth; binding stitch; lip shadow; pull-tab pendulum swing
//  A packing: ACES display RGBA, except state texels (0,0) = (prev pointer xy, prev pointer velocity xy) and
//             (1,0) = (tab angle, tab angular velocity, 0, -218 - 0.99*fract(t/8)) — band (-219,-218] tag + frame clock.
//             C (previous A) is read at those two texels only.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn rotate(v: vec2<f32>, a: f32) -> vec2<f32> {
  let s = sin(a);
  let c = cos(a);
  return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

fn aces_tone_map(color: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn fabric_weave(uv: vec2<f32>, scale: f32) -> f32 {
  let weave = sin(uv.x * scale) * sin(uv.y * scale * 1.3);
  return 0.5 + weave * 0.5;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  var uv = vec2<f32>(coord) / resolution;

  let time = u.config.x;
  let hasAudio = arrayLength(&plasmaBuffer) > 0u;
  let bass = select(0.0, plasmaBuffer[0].x, hasAudio);
  let mouse = u.zoom_config.yz;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let spread = u.zoom_params.x * 0.5;
  let toothSize = 0.003 + u.zoom_params.y * 0.06;
  let angle = u.zoom_params.z * 3.14159;
  let toothAmp = u.zoom_params.w * 0.06;

  let aspect = resolution.x / max(resolution.y, 1.0);
  let local = rotate((uv - mouse) * vec2<f32>(aspect, 1.0), -angle);

  // Bass-driven zipper speed
  let zipSpeed = 1.0 + bass * 2.0;
  let openAmount = max(0.0, spread * (0.55 - local.y)) * zipSpeed;
  let halfGap = openAmount * 0.5;

  // Parallax from depth: fabric layers shift with depth
  let parallax = (depth - 0.5) * 0.04;
  let pushDir = select(-1.0, 1.0, local.x >= 0.0);
  let displacedLocal = vec2<f32>(local.x + pushDir * (halfGap + parallax), local.y);
  let sampleUV = clamp(rotate(displacedLocal, angle) / vec2<f32>(aspect, 1.0) + mouse, vec2<f32>(0.0), vec2<f32>(1.0));

  // Chromatic aberration on fast-moving teeth
  let chroma = toothAmp * 0.5 * bass;
  let rSample = textureSampleLevel(readTexture, u_sampler, sampleUV + vec2<f32>(chroma, 0.0), 0.0).r;
  let gSample = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).g;
  let bSample = textureSampleLevel(readTexture, u_sampler, sampleUV - vec2<f32>(chroma, 0.0), 0.0).b;
  var sampleColor = vec3<f32>(rSample, gSample, bSample);

  // Fabric texture
  let weave = fabric_weave(displacedLocal * 80.0, 200.0);
  sampleColor *= 0.9 + weave * 0.2;

  // Tooth geometry
  let toothPitch = max(toothSize * 2.8, 0.002);
  let toothWave = abs(fract(local.y / toothPitch) - 0.5) * 2.0;
  let openMask = select(0.0, 1.0, halfGap > 0.001);

  // Interlocking tooth profile
  let toothProfile = sin(local.y * 60.0 + time * 4.0 * zipSpeed) * 0.5 + 0.5;
  let toothIndex = floor(local.y / toothPitch);
  let stagger = select(-1.0, 1.0, fract(toothIndex * 0.5) > 0.25);
  let toothOffset = toothAmp * toothProfile * openMask * stagger;
  let seamDist = abs(local.x) - toothOffset;

  let pullerY = 0.0;
  let puller = (1.0 - smoothstep(0.0, 0.045, abs(local.y - pullerY))) * (1.0 - smoothstep(0.0, 0.07, abs(local.x)));

  let toothLine = 1.0 - smoothstep(0.0, toothSize * 0.5, abs(seamDist - halfGap));
  let toothRow = 1.0 - smoothstep(0.22, 0.50, toothWave);
  let toothMask = openMask * toothLine * toothRow;

  // Specular highlights on metal teeth
  let lightDir = normalize(vec2<f32>(0.3, 0.7));
  let toothNormal = normalize(vec2<f32>(cos(local.y * 80.0), 0.5));
  let spec = pow(max(dot(toothNormal, lightDir), 0.0), 16.0);
  let metalBase = vec3<f32>(0.45, 0.40, 0.35);
  let metalHighlight = vec3<f32>(1.0, 0.85, 0.55) * (0.4 + spec * 0.6 + bass * 0.2);
  let metalColor = mix(metalBase, metalHighlight, 0.5);

  // Under-fabric
  let underPattern = 0.5 + 0.5 * sin(local.y * 100.0 + time * 5.0);
  var underColor = mix(vec3<f32>(0.03, 0.02, 0.05), vec3<f32>(0.2, 0.04, 0.25), underPattern);
  // ── Idea 2: lip shadow — the opened slot darkens against each fabric edge ──
  let lipDist = max(halfGap - abs(local.x), 0.0);
  let lipShadow = exp(-lipDist / max(toothSize * 1.6, 0.002)) * openMask;
  underColor = underColor * (1.0 - lipShadow * 0.55);

  // Fabric edge confidence
  let edgeConf = smoothstep(0.0, toothSize * 2.0, abs(abs(local.x) - halfGap));

  var finalColor = sampleColor;
  finalColor = mix(finalColor, underColor, openMask * (1.0 - toothMask) * edgeConf * 0.8);
  finalColor = mix(finalColor, metalColor, toothMask);
  let pullerMetal = vec3<f32>(0.75, 0.72, 0.68) + spec * 0.4;
  finalColor = mix(finalColor, pullerMetal, puller * openMask);

  // ── Idea 3: pull-tab pendulum swing — the tab hangs from the slider on a pivot; a jerk of the slider kicks it and
  // gravity swings it back. Uniform state in C texels (0,0)/(1,0): every thread integrates the same values.
  let clockNow = fract(time / 8.0) * 8.0;
  let isStateTexel = global_id.y == 0u && global_id.x < 2u;
  // Only texels that can show the tab read the held angle; only the two state texels integrate the pendulum
  // (the tab is drawn with the angle integrated at the end of the previous frame).
  let nearTab = openMask > 0.5 && abs(local.x) < 0.12 && local.y > -0.06 && local.y < 0.13;
  var vNow = vec2<f32>(0.0);
  var tabAng = 0.0;
  var tabVel = 0.0;
  if (nearTab || isStateTexel) {
    let s1 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let tagOk = s1.a <= -218.0 && s1.a > -219.0;
    let prevClock = clamp(-218.0 - s1.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clockNow - prevClock) / 8.0) * 8.0;
    let validS = tagOk && dtS > 0.0005 && dtS <= 0.5;
    tabAng = select(0.0, clamp(s1.x, -1.2, 1.2), validS);
    tabVel = select(0.0, clamp(s1.y, -40.0, 40.0), validS);
    if (isStateTexel) {
      let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
      let aspectV = vec2<f32>(aspect, 1.0);
      vNow = select(vec2<f32>(0.0), clamp((mouse - s0.xy) * aspectV / max(dtS, 0.0005), vec2<f32>(-20.0), vec2<f32>(20.0)), validS);
      let vPrev = select(vec2<f32>(0.0), s0.zw, validS);
      // Velocity change in the zipper's own frame; the kick (impulse) is frame-rate independent.
      let dvLocal = rotate(vNow - vPrev, -angle);
      tabVel = tabVel - 1.5 * dvLocal.x * cos(tabAng);
      let subSteps = select(0u, min(u32(ceil(dtS / 0.03)), 17u), validS);
      let hSub = dtS / f32(max(subSteps, 1u));
      for (var k = 0u; k < subSteps; k = k + 1u) {
        tabVel = tabVel + (-121.0 * sin(tabAng) - 4.0 * tabVel) * hSub;
        tabAng = clamp(tabAng + tabVel * hSub, -1.2, 1.2);
      }
    }
    if (nearTab) {
      let tabDir = vec2<f32>(sin(tabAng), cos(tabAng));
      let tabP0 = vec2<f32>(0.0, 0.03);
      let tabLen = 0.075;
      let tabH = clamp(dot(local - tabP0, tabDir) / tabLen, 0.0, 1.0);
      let tabDist = length(local - tabP0 - tabDir * tabLen * tabH);
      let tabMask = 1.0 - smoothstep(0.010, 0.014, tabDist);
      let tabCol = pullerMetal * (0.72 + 0.28 * (1.0 - tabH)) * (0.85 + 0.15 * smoothstep(0.012, 0.004, tabDist));
      finalColor = mix(finalColor, tabCol, tabMask);
    }
  }

  // ── Idea 1: binding stitch — dashed thread just outside the teeth ──
  let stitchX = abs(abs(local.x) - (halfGap + toothSize * 1.85));
  let stitchLine = 1.0 - smoothstep(0.0, max(toothSize * 0.28, 0.0008), stitchX);
  let stitchDash = smoothstep(0.38, 0.62, fract(local.y / toothPitch + 0.5));
  let stitch = stitchLine * stitchDash * (1.0 - puller);
  let thread = vec3<f32>(0.62, 0.48, 0.32) * (0.75 + weave * 0.35);
  finalColor = mix(finalColor, thread, stitch * 0.88);

  // ACES tone mapping
  finalColor = aces_tone_map(finalColor);

  // Alpha: Tooth visibility * fabric_edge_confidence * depth
  let alpha = clamp(toothMask * 0.9 + edgeConf * 0.4 * openMask + depth * 0.3, 0.1, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(finalColor, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + toothMask * 0.1 + stitch * 0.04, 0.0, 1.0), 0.0, 0.0, 0.0));
  var aOut = vec4<f32>(finalColor, alpha);
  if (global_id.x == 0u && global_id.y == 0u) { aOut = vec4<f32>(mouse, vNow); }
  if (global_id.x == 1u && global_id.y == 0u) { aOut = vec4<f32>(tabAng, tabVel, 0.0, -218.0 - 0.99 * (clockNow / 8.0)); }
  textureStore(dataTextureA, coord, aOut);
}
