// ═══════════════════════════════════════════════════════════════════
//  Interactive Ripple v2
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba, wave
//  Complexity: High
//  Chunks From: interactive-ripple
//  Created: 2026-05-31
//  By: 4-Agent Shader Upgrade Swarm
//  Upgraded: 2026-10-26, 2026-12-07
//  Ideas: traveling ring window; trough caustic focus; whitecap foam persistence; capillary ripples ahead of the ring front
//  A packing: state — r = held whitecap foam (0..1), g = ripple height, b = 0, a = -220 - 0.99*fract(t/8)
//             (band (-221,-220] tag + frame clock). C (previous A) is read at the same texel. ACES on display only.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = vec3<f32>(2.51);
  let b = vec3<f32>(0.03);
  let c = vec3<f32>(2.43);
  let d = vec3<f32>(0.59);
  let e = vec3<f32>(0.14);
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn causticPattern(p: vec2<f32>, t: f32) -> f32 {
  let c1 = sin(p.x * 12.0 + t * 2.0) + sin(p.y * 10.0 - t * 1.5);
  let c2 = sin((p.x + p.y) * 8.0 + t) * 0.5;
  return smoothstep(0.2, 1.8, c1 + c2) * 0.5;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
    return;
  }

  let uv = vec2<f32>(gid.xy) / dims;
  let time = u.config.x;
  let aspect = dims.x / dims.y;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let waveHeight = u.zoom_params.x * 0.045;
  let waveCount = mix(3.0, 22.0, u.zoom_params.y + bass * 0.25);
  let waveSpeedBase = 0.25 + u.zoom_params.z * 3.5;
  let damping = mix(0.3, 2.5, u.zoom_params.w);
  let waterDepth = mix(0.2, 3.0, depth);
  let rippleCount = min(u32(u.config.y), 50u);
  let mouse = u.zoom_config.yz;
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);

  var totalOffset = vec2<f32>(0.0);
  var rippleHeight = 0.0;
  var signedWave = 0.0;
  var dispersionIntensity = 0.0;

  let pointerDelta = (uv - mouse) * vec2<f32>(aspect, 1.0);
  let pointerDist = max(length(pointerDelta), 1e-4);
  let pointerPacket = sin(pointerDist * waveCount * 10.0 - time * waveSpeedBase * 8.0) * exp(-pointerDist * 8.0) * held;
  totalOffset += pointerDelta / pointerDist * pointerPacket * waveHeight * 2.0;
  rippleHeight += abs(pointerPacket);
  signedWave += pointerPacket;

  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let center = ripple.xy;
    let delta = (uv - center) * vec2<f32>(aspect, 1.0);
    let dist = length(delta);
    let age = max(0.0, time - ripple.z);
    let waveSpeed = waveSpeedBase * sqrt(waterDepth) * (1.0 + bass * 0.3);
    // ── Idea 1: traveling ring window ───────────────────────────────
    // The disc envelope stays. A ring at the front carries the energy.
    let ringRadius = age * waveSpeed * 0.15;
    let ring = exp(-abs(dist - ringRadius) * (4.5 + damping));
    let envelope = exp(-age * damping) * exp(-dist * (3.0 + damping)) * mix(0.5, 1.0, ring);
    let phase = dist * waveCount * 8.0 - age * waveSpeed * 6.0;
    var wave = sin(phase) * envelope;
    // ── Idea 4: capillary ripples ahead of the ring front ──────────
    // Short capillary waves outrun the gravity ring: a faint, fine-pitched
    // fringe just outside the front, dying within a few wavelengths.
    let ahead = dist - ringRadius;
    if (ahead > 0.0 && ahead < 0.12) {
      wave += sin(dist * waveCount * 24.0 - age * waveSpeed * 22.0) * exp(-ahead * 28.0) * exp(-age * damping) * 0.6;
    }

    let dispersionFreq = waveCount * (1.0 + treble * 0.5);
    let waveDisp = sin(phase * 1.3 + age * 2.0) * envelope * 0.35;
    let dir = delta / max(dist, 1e-4);

    totalOffset = totalOffset + dir * (wave + waveDisp) * waveHeight;
    rippleHeight = rippleHeight + abs(wave);
    signedWave += wave;
    dispersionIntensity = dispersionIntensity + abs(waveDisp);
  }

  let boundReflect = vec2<f32>(1.0) - smoothstep(vec2<f32>(0.92), vec2<f32>(1.0), abs(uv - 0.5) * 2.0);
  let lattice = sin((uv.x + uv.y) * waveCount * 6.0 - time * waveSpeedBase) *
    sin((uv.x - uv.y) * waveCount * 5.0 + time * waveSpeedBase * 1.3);
  let packet = sin(uv.x * waveCount * 7.0 - time * waveSpeedBase * 4.0) *
    exp(-abs(fract(uv.y - time * 0.08 * waveSpeedBase) - 0.5) * 12.0);
  totalOffset += vec2<f32>(lattice, packet) * waveHeight * (0.18 + mids * 0.2);
  rippleHeight += abs(lattice) * 0.12 + abs(packet) * 0.18;
  signedWave += lattice * 0.12 + packet * 0.18;
  totalOffset = totalOffset * boundReflect;

  let sampleUV = clamp(uv + totalOffset, vec2<f32>(0.0), vec2<f32>(1.0));
  let src = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0);

  let crestMask = smoothstep(0.15, 0.55, rippleHeight);
  let chromaDisp = totalOffset * crestMask * 0.06 * (1.0 + treble * 0.5);
  let r = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV + chromaDisp, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let b = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV - chromaDisp, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  var finalColor = vec3<f32>(r, src.g, b);

  // ── Idea 2: trough caustic focus ────────────────────────────────
  // Valleys of the signed wave concentrate the existing caustic.
  let focus = smoothstep(0.02, 0.45, -signedWave);
  let caustic = causticPattern(sampleUV * 3.0, time) * smoothstep(0.35, 0.85, rippleHeight) * (0.25 + mids * 0.35) * (1.0 + focus * 0.85);
  let causticTint = mix(vec3<f32>(0.85, 0.95, 1.0), vec3<f32>(0.6, 0.9, 1.0), 0.5 + 0.5 * sin(time * 1.2));
  finalColor = finalColor + causticTint * caustic;

  let bloom = pow(max(0.0, rippleHeight - 0.5), 2.0) * (0.2 + bass * 0.25);
  let bloomTint = mix(vec3<f32>(0.1, 0.5, 0.9), vec3<f32>(0.95, 0.75, 1.0), 0.5 + 0.5 * sin(time * 0.8));
  finalColor = finalColor + bloomTint * bloom;
  let film = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + rippleHeight * 8.0 - time * vec3<f32>(0.7, 0.9, 1.1));
  finalColor += film * smoothstep(0.18, 0.9, rippleHeight) * (0.08 + treble * 0.12);

  let sss = smoothstep(0.0, 0.4, rippleHeight) * depth * 0.15;
  let sssTint = vec3<f32>(0.08, 0.35, 0.55);
  finalColor = mix(finalColor, finalColor + sssTint * sss, 0.4);

  let wetRefl = smoothstep(0.5, 1.0, rippleHeight) * 0.08;
  finalColor = finalColor + vec3<f32>(wetRefl);

  finalColor = acesToneMap(max(finalColor, vec3<f32>(0.0)) * 1.1);

  // ── Idea 3: whitecap foam persistence ───────────────────────────
  // Crests that break (pointer packet, click rings, the traveling packet's
  // peak) shed foam; the foam outlives the crest and drains in real time
  // (tau 0.3 s). Only the deficit (held - now) is drawn, after ACES, as a
  // laced white film, so a crest never doubles and a calm surface is untouched.
  let coord = vec2<i32>(gid.xy);
  let foamNow = max(smoothstep(0.55, 1.0, rippleHeight), smoothstep(0.8, 1.0, packet) * 0.6);
  let prevS = textureLoad(dataTextureC, coord, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -220.0 && prevS.a > -221.0;
  let prevClock = clamp(-220.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtF = fract((clock - prevClock) / 8.0) * 8.0;
  let validF = inBand && dtF <= 0.5;
  let foamPrev = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtF / 0.3), validF);
  let foamHeld = max(foamNow, foamPrev);
  let foamTrail = foamHeld - foamNow;
  if (foamTrail > 0.002) {
    let lace = 0.55 + 0.45 * sin(sampleUV.x * 173.0 + sin(sampleUV.y * 151.0) * 2.3);
    finalColor = mix(finalColor, vec3<f32>(0.93, 0.97, 1.0), clamp(foamTrail * lace * 0.35, 0.0, 0.35));
  }

  let finalAlpha = clamp(rippleHeight * dispersionIntensity * depth * 2.5 + 0.55 + caustic * 0.3, 0.06, 0.98);
  let outDepth = clamp(mix(depth, 0.2 + rippleHeight * 0.15, 0.3), 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(outDepth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(foamHeld, rippleHeight, 0.0, -220.0 - 0.99 * (clock / 8.0)));
}
