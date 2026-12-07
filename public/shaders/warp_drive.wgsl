// ═══════════════════════════════════════════════════════════════════
//  Warp Drive
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-12-07
//  Ideas: Alcubierre wall at the sign change; bow-blue wake-red Doppler along the streak; aurora packet afterglow
//  A packing: state — r = held aurora-packet emission, g = warpFactor*0.1, b = dopplerMag (diagnostics kept),
//             a = -224 - 0.99*fract(t/8) (band (-225,-224] tag + frame clock). C (previous A) is read at the same texel.
// ═══════════════════════════════════════════════════════════════════
//  Streak packets, analytic stars, and click fronts stay. The bubble wall
//  is the existing Alcubierre sign change. Doppler follows the streak.


#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = vec3<f32>(2.51);
  let b = vec3<f32>(0.03);
  let c = vec3<f32>(2.43);
  let d = vec3<f32>(0.59);
  let e = vec3<f32>(0.14);
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let k = vec2<f32>(0.3183099, 0.3678794);
  var h = fract(p * k);
  h = h - floor(h);
  return fract(h * 17.0);
}

fn vignette(uv: vec2<f32>, strength: f32) -> f32 {
  let d = length(uv - 0.5);
  return 1.0 - smoothstep(0.3, 0.8, d) * strength;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }

  let uv = vec2<f32>(gid.xy) / dims;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let held = f32(u.zoom_config.w > 0.5);
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let depth = textureLoad(readDepthTexture, pixel, 0).r;

  let warpFactor = mix(1.0, 10.0, u.zoom_params.x + bass * 0.4) * (1.0 + held * 0.12);
  let prismSplit = mix(0.0, 0.04, u.zoom_params.y);
  let coreGlow = mix(0.05, 1.0, u.zoom_params.z);
  let blurQuality = i32(mix(6.0, 18.0, u.zoom_params.w));
  let starDensity = mix(12.0, 40.0, depth);

  let center = mouse + vec2<f32>(sin(time * 0.3) * 0.04, cos(time * 0.25) * 0.03);
  let dir = uv - center;
  let dist = length(dir);
  let dirSafe = dir / max(dist, 1e-4);
  let angle = atan2(dirSafe.y, dirSafe.x);

  var accum = vec3<f32>(0.0);
  var weightSum = 0.0;
  var dopplerSum = 0.0;

  for (var i: i32 = 0; i < blurQuality; i = i + 1) {
    let t = f32(i) / max(f32(blurQuality - 1), 1.0);
    let alcubierre = select(-0.35 * warpFactor, 0.55 * warpFactor, t > 0.5);
    let offset = dir * (0.015 + warpFactor * 0.018) * t * (1.0 + dist * 2.0 + alcubierre * dist);
    let split = dirSafe * prismSplit * t * warpFactor;
    let sampleUV = clamp(uv - offset, vec2<f32>(0.0), vec2<f32>(1.0));

    let r = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV + split, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, clamp(sampleUV - split, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;

    let starPhase = sin(f32(i) * 7.3 + time * 0.1) * 0.5 + 0.5;
    let starN = hash22(vec2<f32>(f32(i) * 7.3, angle * starDensity));
    let star = smoothstep(0.97, 0.995, starN.x) * starN.y * starPhase * (0.5 + bass * 0.5);
    let streak = star * pow(max(0.0, 1.0 - t), 2.0) * coreGlow;

    // ── Idea 1: bubble wall at the existing sign change (t = 0.5).
    let wall = exp(-abs(t - 0.5) * 36.0) * coreGlow;
    // ── Idea 2: bow (small t) blue, wake (large t) red. Same mix, radial axis.
    let bow = 1.0 - t;
    let wakeTint = vec3<f32>(1.0 + warpFactor * 0.06, 0.82, 0.48);
    let bowTint = vec3<f32>(0.55, 0.88, 1.0 + warpFactor * 0.05);
    let doppler = mix(wakeTint, bowTint, bow);
    let w = mix(1.0, 0.12, t);
    let tap = vec3<f32>(r, g, b) + vec3<f32>(streak) + vec3<f32>(0.82, 0.90, 1.05) * wall;
    accum = accum + tap * doppler * w;
    weightSum = weightSum + w;
    dopplerSum = dopplerSum + length(doppler - vec3<f32>(1.0)) * w;
  }

  var finalColor = accum / max(weightSum, 1e-4);
  let packet = smoothstep(0.06, 0.0, abs(fract(dist * 5.0 - time * (3.0 + mids)) - 0.5));
  let oilSlick = 0.5 + 0.5 * cos(TAU * (vec3<f32>(angle * 2.0 + time * 0.4) + vec3<f32>(0.0, 0.33, 0.67)));

  let velocity = warpFactor * (1.0 - dist * 1.4);
  let ca = smoothstep(2.0, 8.0, velocity);
  let caShift = dirSafe * ca * 0.012;
  let caR = textureSampleLevel(readTexture, u_sampler, clamp(uv + caShift, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let caB = textureSampleLevel(readTexture, u_sampler, clamp(uv - caShift, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  finalColor = vec3<f32>(mix(finalColor.r, caR, ca), finalColor.g, mix(finalColor.b, caB, ca));
  finalColor += oilSlick * packet * 0.15;

  var clickRing = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.5) {
      let d = length(uv - rp.xy);
      clickRing = max(clickRing, exp(-abs(d - age * 0.45) * 48.0) * (1.0 - age / 1.5));
    }
  }

  let starburst = pow(max(0.0, 1.0 - dist * 2.0), 3.0) * (coreGlow * 0.4 + mids * 0.3);
  finalColor = finalColor + oilSlick * (starburst + clickRing * 0.4);
  finalColor = acesToneMap(finalColor * 1.2);
  finalColor = finalColor * vignette(uv, 0.25);

  // ── Idea 3: aurora packet afterglow — the packets are fronts of excited plasma travelling outward; the gas they
  // leave behind de-excites over ~0.06 s, so each packet drags a short fading tail. A.r holds the packet emission as
  // state (real-time decay, valid only with this file's tag and 0 < dt <= 0.5 s); only the deficit is drawn, in the
  // packet's own oil-slick hue, after ACES. The photo is never stored, so a still frame cannot smear.
  let prevS = textureLoad(dataTextureC, pixel, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -224.0 && prevS.a > -225.0;
  let prevClock = clamp(-224.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let validS = inBand && dtS > 0.0 && dtS <= 0.5;
  let heldPacket = max(packet, select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.06), validS));
  let packetTail = clamp(heldPacket - packet, 0.0, 1.0);
  finalColor = min(finalColor + oilSlick * packetTail * 0.15 * vignette(uv, 0.25), vec3<f32>(1.0));

  let srcAlpha = textureSampleLevel(readTexture, u_sampler, uv, 0.0).a;
  let dopplerMag = dopplerSum / max(weightSum, 1e-4);
  let warpIntensity = smoothstep(1.0, 10.0, warpFactor);
  let finalAlpha = clamp(warpIntensity * dopplerMag * depth + srcAlpha * 0.2 + starburst * 0.3, 0.06, 0.98);
  let outDepth = clamp(mix(depth, 0.12 + starburst * 0.75, 0.22), 0.0, 1.0);

  textureStore(writeTexture, pixel, vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, pixel, vec4<f32>(heldPacket, warpFactor * 0.1, dopplerMag, -224.0 - 0.99 * (clock / 8.0)));
}
