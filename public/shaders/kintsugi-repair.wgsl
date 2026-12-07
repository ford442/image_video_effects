// ═══════════════════════════════════════════════════════════════════
//  Kintsugi Repair
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-08, 2026-11-01, 2026-12-07
//  Ideas: F2 second-edge T-junction cracks; raised gold meniscus; urushi bed; glaze lip; cooling molten-gold runner trail; shard settle lag
//  A packing: writeTexture = ACES display RGBA; dataTextureA = state (held runner light, settled
//    interaction, clock = fract(t/8)*8, tag -181.5)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=ShardSize, y=GoldWidth, z=ShatterAmount, w=GoldSparkle

fn hash22(p: vec2<f32>) -> vec2<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}

fn acesTonemap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn voronoi(uv: vec2<f32>, scale: f32) -> vec4<f32> {
  let p = uv * scale;
  let i_st = floor(p);
  let f_st = fract(p);

  var minDist = 8.0;
  var secondDist = 8.0;
  var idPoint = vec2<f32>(0.0);
  var cellCenter = vec2<f32>(0.0);

  for (var y: i32 = -1; y <= 1; y = y + 1) {
    for (var x: i32 = -1; x <= 1; x = x + 1) {
      let neighbor = vec2<f32>(f32(x), f32(y));
      let point = hash22(i_st + neighbor);
      let anim = sin(u.config.x * 0.1 + 6.28318 * point) * 0.1;
      let diff = neighbor + point + anim - f_st;
      let dist = length(diff);
      if (dist < minDist) {
        secondDist = minDist;
        minDist = dist;
        idPoint = point;
        cellCenter = diff;
      } else if (dist < secondDist) {
        secondDist = dist;
      }
    }
  }

  var minEdgeDist = 8.0;
  for (var y: i32 = -1; y <= 1; y = y + 1) {
    for (var x: i32 = -1; x <= 1; x = x + 1) {
      let neighbor = vec2<f32>(f32(x), f32(y));
      let point = hash22(i_st + neighbor);
      let anim = sin(u.config.x * 0.1 + 6.28318 * point) * 0.1;
      let diff = neighbor + point + anim - f_st;
      let toNeighbor = diff - cellCenter;
      if (dot(toNeighbor, toNeighbor) > 0.0001) {
        let edgeDist = dot(0.5 * (cellCenter + diff), normalize(toNeighbor));
        minEdgeDist = min(minEdgeDist, edgeDist);
      }
    }
  }

  let f2Ridge = secondDist - minDist;
  return vec4<f32>(f2Ridge, idPoint.x, idPoint.y, minEdgeDist);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }

  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let mouse = u.zoom_config.yz;
  let audio = plasmaBuffer[0].xyz;
  let time = u.config.x;
  let held = step(0.5, u.zoom_config.w);

  let scale = u.zoom_params.x * 20.0 + 3.0;
  let crackWidth = u.zoom_params.y * 0.10 + 0.001;
  let displacement = u.zoom_params.z * 0.06;
  let sparkleAmount = u.zoom_params.w;

  let uvCorr = vec2<f32>(uv.x * aspect, uv.y);
  let mouseDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  let interactionNow = (1.0 - smoothstep(0.0, 0.45, mouseDist)) * mix(0.15, 1.0, held);

  // History (dataTextureC = last frame's A): valid only with our tag and a real-time gap <= 0.5 s.
  let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let tNow = fract(time / 8.0) * 8.0;
  let dtC = fract((tNow - clamp(prevC.b, 0.0, 8.0)) / 8.0) * 8.0;
  let histOk = abs(prevC.a + 181.5) < 0.25 && dtC <= 0.5;
  // ── Idea 6: shard settle lag ──
  // Pushed shards have mass: the pointer field that displaces them eases toward its target with a
  // 0.25 s first-order lag (both ways), so shards settle after the pointer passes instead of snapping.
  let settleKeep = select(0.0, exp(-dtC / 0.25), histOk);
  let interaction = mix(interactionNow, clamp(prevC.g, 0.0, 1.0), settleKeep);
  let vor = voronoi(uvCorr, scale);
  let edgeDist = vor.w;
  let id = vor.yz;
  let f2Ridge = vor.x;

  var clickFront = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var rippleIndex: u32 = 0u; rippleIndex < rippleCount; rippleIndex = rippleIndex + 1u) {
    let ripple = u.ripples[rippleIndex];
    let rippleAge = max(time - ripple.z, 0.0);
    let front = abs(distance(uv, ripple.xy) - rippleAge * (0.19 + audio.x * 0.12));
    clickFront += exp(-front * 130.0) * exp(-rippleAge * 1.65);
  }

  let stablePhase = dot(id, vec2<f32>(12.9898, 78.233)) * 6.28318;
  let repairRunner = pow(max(0.0, sin(edgeDist * 92.0 + stablePhase - time * (10.0 + audio.y * 7.0))), 14.0);
  let goldRunner = pow(max(0.0, sin((uvCorr.x + uvCorr.y * 0.45) * 48.0 - time * (16.0 + audio.z * 8.0))), 18.0);

  let primaryCrack = 1.0 - smoothstep(0.0, crackWidth * (1.0 + audio.z * 0.4 + clickFront * 0.5), edgeDist);
  let tJunction = 1.0 - smoothstep(0.0, crackWidth * 0.55, f2Ridge);
  let crack = max(primaryCrack, tJunction * 0.72);
  let halo = 1.0 - smoothstep(0.0, crackWidth * 4.0 + 0.01 + clickFront * 0.012, edgeDist);
  let shift = (id - 0.5) * displacement * (0.70 + 0.60 * interaction + audio.x * 0.35 + clickFront * 0.35);
  let uvDisplaced = clamp(uv + shift, vec2<f32>(0.0), vec2<f32>(1.0));

  let sourceColor = textureSampleLevel(readTexture, u_sampler, uvDisplaced, 0.0).rgb;
  let sparklePhase = sin(stablePhase + time * (8.0 + 5.0 * audio.y));
  let sparkle = pow(abs(sparklePhase), mix(18.0, 6.0, clamp(sparkleAmount + audio.x * 0.35, 0.0, 1.0)));
  let goldBase = mix(vec3<f32>(0.82, 0.58, 0.16), vec3<f32>(1.0, 0.88, 0.35), halo);
  let lacquer = goldBase * (0.55 + 0.75 * crack + sparkle * (0.25 + 0.75 * sparkleAmount));
  let ceramicShade = mix(vec3<f32>(1.0), vec3<f32>(0.85, 0.80, 0.76), halo * 0.35);

  var finalColor = sourceColor * ceramicShade;
  // ── Idea 1: urushi bed — black lacquer wider than the gold ──
  let urushi = smoothstep(crackWidth * 0.7, crackWidth * 1.15, edgeDist)
    * (1.0 - smoothstep(crackWidth * 1.15, crackWidth * 2.4, edgeDist));
  finalColor = mix(finalColor, finalColor * vec3<f32>(0.12, 0.07, 0.04), urushi * 0.82);
  finalColor = mix(finalColor, lacquer, crack);
  // ── Idea 2: glaze lip — a chip of light, then a short shadow ──
  let lipHi = smoothstep(crackWidth * 1.7, crackWidth * 2.15, edgeDist)
    * (1.0 - smoothstep(crackWidth * 2.15, crackWidth * 2.9, edgeDist));
  let lipShade = smoothstep(crackWidth * 2.9, crackWidth * 3.4, edgeDist)
    * (1.0 - smoothstep(crackWidth * 3.4, crackWidth * 4.6, edgeDist));
  finalColor = finalColor + vec3<f32>(0.92, 0.9, 0.84) * lipHi * 0.28;
  finalColor = finalColor * (1.0 - lipShade * 0.32);
  finalColor = finalColor + halo * (0.10 + 0.22 * audio.x + 0.12 * audio.z + 0.12 * interaction) * goldBase;
  finalColor += goldBase * (repairRunner * (0.06 + audio.y * 0.18) + goldRunner * crack * (0.04 + sparkleAmount * 0.15) + clickFront * 0.12);

  let meniscus = crack * (1.0 - crack) * 4.0;
  let meniscusN = normalize(vec3<f32>(0.15, 0.55, 0.8 + meniscus));
  let goldSpec = pow(max(dot(meniscusN, vec3<f32>(0.25, 0.65, 0.72)), 0.0), 28.0);
  finalColor += goldBase * meniscus * 0.28 + vec3<f32>(1.0, 0.94, 0.72) * goldSpec * meniscus * 0.55;

  finalColor = acesTonemap(clamp(finalColor, vec3<f32>(0.0), vec3<f32>(4.0)));

  // ── Idea 5: cooling molten-gold runner trail (C read) ──
  // The runners are hot metal racing down the seams: behind each pulse the gold cools over ~0.12 s
  // from bright to dull orange-red. Hold the runner light inside the gold halo with a real-time
  // decay and screen only the deficit (held - now), in display space after ACES.
  let runnerNow = clamp(max(repairRunner, goldRunner * crack) * halo, 0.0, 1.0);
  let runnerKeep = select(0.0, exp(-dtC / 0.12), histOk);
  let runnerHeld = max(runnerNow, clamp(prevC.r, 0.0, 1.0) * runnerKeep * halo);
  let cooling = (runnerHeld - runnerNow) * 0.7;
  finalColor = finalColor + (vec3<f32>(1.0) - finalColor) * vec3<f32>(1.0, 0.42, 0.12) * cooling;

  let finalAlpha = clamp(0.88 + crack * 0.10 - displacement * halo * 0.40 + interaction * 0.04 + meniscus * 0.06, 0.72, 1.0);
  let baseDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthOut = clamp(mix(baseDepth, 0.30 + 0.70 * halo, crack * 0.35 + meniscus * 0.12), 0.0, 1.0);

  let display = vec4<f32>(finalColor, finalAlpha);
  textureStore(writeTexture, vec2<i32>(global_id.xy), display);
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depthOut, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(runnerHeld, interaction, tNow, -181.5));
}
