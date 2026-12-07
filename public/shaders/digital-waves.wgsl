// ═══════════════════════════════════════════════════════════════════
//  Digital Waves
//  Category: retro-glitch
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-10, 2026-11-01, 2026-12-07
//  Ideas: standing nodes; crest scanlines; crest-following posterize; wave-sheared pixel grid; phosphor crest persistence; cursor bow wake
//  A packing: state, tag -161.5 in .a: texel (0,0) = (spring pos xy, clock, tag), (1,0) = (spring vel xy, clock, tag),
//             every other texel = (held crest glow, clock = time mod 8 s, 0, tag); C = last frame's A
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn cyberPalette(t: f32) -> vec3<f32> {
  return vec3<f32>(0.5) + vec3<f32>(0.5) * cos(6.28318 * (vec3<f32>(1.0) * t + vec3<f32>(0.0, 0.33, 0.67)));
}

fn digitalWavePattern(uv: vec2<f32>, time: f32, depth: f32, scale: f32, detail: f32) -> vec2<f32> {
  let waveFreq = mix(8.0, 28.0, scale) + depth * 10.0 * detail;
  let waveSpeed = mix(1.0, 4.0, detail);
  let waveA = sin(uv.x * waveFreq + time * waveSpeed);
  let waveB = sin(uv.y * waveFreq * 0.82 - time * waveSpeed * 0.7);
  let waveC = sin((uv.x + uv.y) * waveFreq * 0.55 + time * waveSpeed * 1.15);
  let pattern = waveA * 0.5 + waveB * 0.3 + waveC * 0.2;
  // Idea: standingNodes — dark where the three sines cancel.
  let standingNodes = smoothstep(0.22, 0.0, abs(pattern)) * (abs(waveA) + abs(waveB) + abs(waveC)) * 0.33;
  return vec2<f32>(pattern, standingNodes);
}

fn scanlines(uv: vec2<f32>, time: f32, intensity: f32, crest: f32) -> f32 {
  // Idea: crestScan — pitch bunches on the wave crests.
  let crestScan = 1.0 + max(crest, 0.0) * 0.35;
  let line = sin((uv.y * 300.0 * crestScan + time * 50.0) * PI);
  return 1.0 - pow(abs(line), 0.5) * intensity * (0.65 + max(crest, 0.0) * 0.7);
}

fn glitchBlocks(uv: vec2<f32>, time: f32, amt: f32) -> vec2<f32> {
  let blockSize = mix(0.02, 0.08, amt);
  let blockPos = floor(uv / blockSize);
  let random = hash21(blockPos + floor(time * 5.0));
  let offset = select(vec2<f32>(0.0), vec2<f32>(
    (hash21(blockPos * 2.0 + time) - 0.5) * 0.1,
    (hash21(blockPos * 3.0 + time) - 0.5) * 0.05
  ), random > 0.92);
  return uv + offset;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let aspect = resolution.x / resolution.y;
  let held = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let intensity = clamp(u.zoom_params.x, 0.0, 1.0) * (1.0 + bass * 0.3);
  let speed = mix(0.5, 3.0, u.zoom_params.y);
  let scale = clamp(u.zoom_params.z, 0.0, 1.0);
  let detail = clamp(u.zoom_params.w, 0.0, 1.0);

  // Spring cursor. RESCUE: the state used to live in extraBuffer[133..138], which the
  // engine zeroes every frame while thread (0,0) rewrote it mid-dispatch, so each
  // workgroup saw either (0,0) or the raw mouse. Now every thread reads the same
  // previous-frame state from C texels (0,0)/(1,0) and integrates it identically.
  let clockNow = time - floor(time / 8.0) * 8.0;
  let sP = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let sV = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let dtS = fract((clockNow - sP.z) / 8.0) * 8.0;
  let springOk = sP.w <= -161.0 && sP.w > -162.0 && sV.w <= -161.0 && sV.w > -162.0 && dtS > 0.0 && dtS <= 0.5;
  var springPos = mouse;
  var springVel = vec2<f32>(0.0);
  if (springOk) {
    springPos = sP.xy;
    springVel = clamp(sV.xy, vec2<f32>(-20.0), vec2<f32>(20.0));
    let dt = clamp(dtS, 0.001, 0.05);
    let omega = 9.0;
    let accel = (mouse - springPos) * (omega * omega) - springVel * (2.0 * omega);
    springVel += accel * dt;
    springPos += springVel * dt;
  }
  let smoothMouse = springPos;

  let depth = textureLoad(readDepthTexture, coord, 0).r;
  let waveField = digitalWavePattern(uv, time * speed, depth, scale, detail);
  let wavePattern = waveField.x;
  let standingNodes = waveField.y;

  let uvAspect = uv * vec2<f32>(aspect, 1.0);
  let mouseAspect = vec2<f32>(smoothMouse.x * aspect, smoothMouse.y);
  // ── Idea 6: cursor bow wake
  // A moving cursor drags its disturbance out behind it like a hull's wake:
  // the interaction zone stretches against the spring velocity.
  let dM = uvAspect - mouseAspect;
  let vA = springVel * vec2<f32>(aspect, 1.0);
  let vLen = length(vA);
  let vDir = select(vec2<f32>(0.0), vA / max(vLen, 1e-4), vLen > 1e-3);
  let behind = max(-dot(dM, vDir), 0.0);
  let wake = 1.0 / (1.0 + min(vLen, 3.0) * 1.2);
  let dWake = dM + vDir * behind * (1.0 - wake);
  let interact = smoothstep(0.25, 0.0, length(dWake)) * intensity * select(1.0, 1.4, held);

  var rippleBoost = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age >= 0.0 && age < 1.4) {
      let rDist = length(uvAspect - vec2<f32>(rp.x * aspect, rp.y));
      rippleBoost += smoothstep(0.12, 0.0, rDist) * (1.0 - age * 0.75);
    }
  }

  let waveDisplacement = vec2<f32>(
    sin(wavePattern * PI + interact * 4.0) * 0.025,
    cos(wavePattern * PI + rippleBoost * 3.0) * 0.025
  ) * intensity * (1.0 - depth * 0.5);

  var displacedUV = clamp(uv + waveDisplacement, vec2<f32>(0.0), vec2<f32>(1.0));
  displacedUV = glitchBlocks(displacedUV, time, intensity);

  let pixelSize = mix(0.001, 0.006, 1.0 - scale);
  // ── Idea 2: wave-sheared pixel grid
  // The snap lattice slides with wavePattern instead of staying axis-locked.
  let shear = wavePattern * pixelSize * (0.5 + detail);
  let sheared = displacedUV + vec2<f32>(shear, 0.0);
  let pixelatedUV = floor(sheared / max(pixelSize, 1e-4)) * pixelSize + pixelSize * 0.5 - vec2<f32>(shear, 0.0);
  displacedUV = mix(displacedUV, pixelatedUV, intensity * 0.35 * detail);

  let splitAmount = abs(sin(time * 0.5)) * 0.006 * intensity * (1.0 + depth);
  let splitAngle = wavePattern + time * 0.3;
  let offset = vec2<f32>(cos(splitAngle), sin(splitAngle)) * splitAmount;
  var color = vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, clamp(displacedUV + offset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
    textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).g,
    textureSampleLevel(readTexture, u_sampler, clamp(displacedUV - offset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
  );

  color *= scanlines(uv, time, 0.12 + intensity * 0.08, wavePattern);
  color = color * (1.0 - standingNodes * 0.55 * intensity);
  color += hash21(uv * resolution + time * 10.0) * 0.04 * intensity;
  // ── Idea 1: crest-following posterize
  // detail still sets the ceiling. Standing nodes crush to fewer steps.
  let steps = mix(8.0, 24.0, detail) * mix(0.55, 1.0, abs(wavePattern));
  color = floor(color * steps) / max(steps, 1.0);
  color += cyberPalette(wavePattern * 0.5 + time * 0.05) * abs(sin(time * 2.0)) * intensity * 0.08;
  color += vec3<f32>(0.0, 1.0, 1.0) * rippleBoost * 0.35;

  let band = min(u32(uv.x * 8.0), 7u);
  let fftSlot = band + 5u;
  var fftMag = 0.0;
  if (fftSlot < arrayLength(&extraBuffer)) { fftMag = extraBuffer[fftSlot]; }
  color += cyberPalette(fract(time * 0.08 + f32(band) * 0.1)) * fftMag * 0.06;

  color = acesToneMap(max(color, vec3<f32>(0.0)) * (0.95 + bass * 0.1));

  // ── Idea 5: phosphor crest persistence
  // CRT phosphor keeps glowing after the beam leaves: each wave crest leaves a
  // short cyan-green afterglow behind it as it travels (real-time decay,
  // tau 0.15 s). Only the deficit (held - now) is drawn, after ACES.
  let prevC = textureLoad(dataTextureC, coord, 0);
  let dtC = fract((clockNow - prevC.g) / 8.0) * 8.0;
  let isSpringTexel = global_id.y == 0u && global_id.x < 2u;
  let crestOk = !isSpringTexel && prevC.a <= -161.0 && prevC.a > -162.0 && dtC > 0.0 && dtC <= 0.5;
  let crestNow = smoothstep(0.3, 0.9, wavePattern);
  let crestHeld = max(crestNow, select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.15), crestOk));
  color = clamp(color + vec3<f32>(0.15, 0.95, 0.7) * (crestHeld - crestNow) * (0.1 + intensity * 0.2), vec3<f32>(0.0), vec3<f32>(1.0));
  let alpha = clamp(0.55 + intensity * 0.25 + interact * 0.15, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(color, alpha));
  var stateA = vec4<f32>(crestHeld, clockNow, 0.0, -161.5);
  if (global_id.x == 0u && global_id.y == 0u) { stateA = vec4<f32>(springPos, clockNow, -161.5); }
  if (global_id.x == 1u && global_id.y == 0u) { stateA = vec4<f32>(springVel, clockNow, -161.5); }
  textureStore(dataTextureA, coord, stateA);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
