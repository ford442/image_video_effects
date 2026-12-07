// ═══════════════════════════════════════════════════════════════════
//  Engraving Stipple
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba, line-art
//  Complexity: High
//  Upgraded: 2026-09-08, 2026-11-02, 2026-12-07
//  Ideas: roulette-wheel stipple; burin taper from |grad|; foul bite; wipe sheen; fresh-cut copper gleam
//  A packing: state (held burin cut, ink, 0, -234 - 0.99*fract(t/8) band tag + clock); C (previous A) read at the same texel
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn luminance(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn sampleLuma(uv: vec2<f32>) -> f32 {
  return luminance(textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
    return;
  }

  let uv = vec2<f32>(gid.xy) / dims;
  let mouse = u.zoom_config.yz;
  let aspect = dims.x / dims.y;
  let time = u.config.x;
  let audio = plasmaBuffer[0].xyz;

  let lineDensity = mix(50.0, 280.0, u.zoom_params.x);
  let stippleScale = mix(3.0, 26.0, u.zoom_params.y);
  let contrast = mix(0.7, 3.2, u.zoom_params.z);
  let lightRotation = u.zoom_params.w * 6.28318 + time * 0.15;

  let px = vec2<f32>(1.0 / dims.x, 1.0 / dims.y);
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let luma = pow(clamp(luminance(src.rgb), 0.0, 1.0), contrast);

  let gx = sampleLuma(uv + vec2<f32>(px.x, 0.0)) - sampleLuma(uv - vec2<f32>(px.x, 0.0));
  let gy = sampleLuma(uv + vec2<f32>(0.0, px.y)) - sampleLuma(uv - vec2<f32>(0.0, px.y));
  let gradMag = length(vec2<f32>(gx, gy));
  let gradDir = atan2(gy, gx);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let lineWidth = mix(1.0, 0.4, depth) * (1.0 + audio.x * 0.3);

  let contourDir = vec2<f32>(cos(gradDir), sin(gradDir));
  let hatchDir = vec2<f32>(cos(lightRotation), sin(lightRotation));
  let crossDir = vec2<f32>(-hatchDir.y, hatchDir.x);

  let contourLine = 0.5 + 0.5 * sin(dot(uv * vec2<f32>(aspect, 1.0), contourDir) * lineDensity * 0.6 - time * 5.0);
  let hatchLine = 0.5 + 0.5 * sin(dot(uv * vec2<f32>(aspect, 1.0), hatchDir) * lineDensity - time * 8.0);
  let crossLine = 0.5 + 0.5 * sin(dot(uv * vec2<f32>(aspect, 1.0), crossDir) * lineDensity * 0.7 + time * 6.0);

  let densityMask = smoothstep(0.0, 0.35, gradMag);
  let hatchMix = mix(hatchLine, contourLine, densityMask);
  let taper = mix(0.72, 1.42, smoothstep(0.0, 0.35, gradMag));
  let lineRunner = pow(max(0.0, sin(dot(uv * vec2<f32>(aspect, 1.0), hatchDir) * lineDensity * 1.7 - time * 14.0)), 14.0);
  let combinedHatch = clamp((hatchMix * 0.55 + crossLine * 0.3 + lineRunner * (0.12 + audio.z * 0.12)) * taper, 0.0, 1.5);

  let burrUV = uv * stippleScale * 60.0;
  let stipple = hash12(floor(burrUV));
  let burr = smoothstep(0.45, 0.55, sin(dot(uv, hatchDir) * lineDensity * 2.0) * sin(dot(uv, crossDir) * lineDensity * 1.4));
  let rouletteCell = fract(uv * vec2<f32>(aspect, 1.0) * stippleScale * 28.0) - vec2<f32>(0.5);
  let roulette = (1.0 - smoothstep(0.18, 0.42, length(rouletteCell))) * smoothstep(0.15, 0.7, 1.0 - luma);

  let pressure = 1.0 + audio.x * 0.5;
  // ── Idea 1: foul bite — acid pits in the open copper, away from the burin lines
  let openPlate = 1.0 - smoothstep(0.02, 0.2, gradMag);
  let pit = step(0.93, hash12(floor(uv * 220.0))) * openPlate * (0.4 + (1.0 - luma) * 0.45);
  let ink = clamp((1.0 - luma) * pressure * 1.15 + combinedHatch * 0.28 - stipple * 0.5 + burr * 0.08 + roulette * 0.22 + pit * 0.7, 0.0, 1.0);

  let mouseDelta = (uv - mouse) * vec2<f32>(aspect, 1.0);
  let burin = 1.0 - smoothstep(0.0, 0.5, length(mouseDelta));
  let toolPacket = smoothstep(0.25, 0.8, 0.5 + 0.5 * sin(dot(uv * vec2<f32>(aspect, 1.0), hatchDir) * lineDensity * 2.0 - time * 16.0));
  let heldPressure = mix(0.35, 1.0, step(0.5, u.zoom_config.w));
  var burinCut = burin * toolPacket * heldPressure * 0.18;

  // Clicks send rapidly engraved rings across the plate.
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 2.0) {
      let delta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
      let impactLine = smoothstep(0.018, 0.0, abs(length(delta) - age * 0.38));
      burinCut += impactLine * exp(-age * 1.3) * (0.28 + audio.x * 0.15);
    }
  }

  let paperNoise = hash12(floor(uv * 400.0)) * 0.04;
  let warmPaper = mix(vec3<f32>(0.95, 0.92, 0.85), vec3<f32>(0.88, 0.94, 0.98), audio.y * 0.2) + paperNoise;
  let inkColor = mix(vec3<f32>(0.10, 0.08, 0.06), vec3<f32>(0.04, 0.09, 0.16), audio.z * 0.3);
  let deepBlack = inkColor * 0.6 - vec3<f32>(0.02, 0.0, 0.01) * ink * 0.15;

  let poolInk = smoothstep(0.75, 1.0, ink) * 0.12;
  var finalColor = mix(warmPaper, inkColor, clamp(ink + burinCut, 0.0, 1.0));
  finalColor = mix(finalColor, deepBlack, poolInk);
  // ── Idea 2: wipe sheen — the rag leaves a grazing highlight on the wiped ground
  let wipe = pow(clamp(0.5 + 0.5 * sin(dot(uv * vec2<f32>(aspect, 1.0), crossDir) * 96.0), 0.0, 1.0), 12.0);
  let wipeSheen = wipe * (1.0 - clamp(ink + burinCut, 0.0, 1.0)) * 0.22;
  finalColor = finalColor + vec3<f32>(0.95, 0.9, 0.78) * wipeSheen;
  finalColor = acesToneMap(clamp(finalColor * 1.1, vec3<f32>(0.0), vec3<f32>(4.0)));

  // ── Idea 3: fresh-cut copper gleam — the burin ploughs a bright lip of fresh copper that dulls within a moment.
  // A.r holds the normalised cut (state, not colour); only the deficit (held - now) is drawn, after ACES.
  let cutNow = clamp(burinCut / 0.18, 0.0, 1.5);
  let coordC = vec2<i32>(gid.xy);
  let prevC = textureLoad(dataTextureC, coordC, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevC.a <= -234.0 && prevC.a > -235.0;
  let prevClock = clamp(-234.0 - prevC.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtC = fract((clock - prevClock) / 8.0) * 8.0;
  let validC = inBand && dtC > 0.0 && dtC <= 0.5;
  let heldCut = max(cutNow, select(0.0, clamp(prevC.r, 0.0, 1.5) * exp(-dtC / 0.18), validC));
  let gleam = clamp(heldCut - cutNow, 0.0, 1.0) * 0.3;
  finalColor = min(finalColor + vec3<f32>(0.98, 0.62, 0.38) * gleam, vec3<f32>(1.0));

  let lineDensityAlpha = clamp(ink * 0.85 + combinedHatch * 0.35 + burinCut * 0.5, 0.0, 1.0);
  let inkSat = length(inkColor);
  let finalAlpha = clamp(lineDensityAlpha * inkSat * depth + 0.06, 0.05, 0.95);

  let outDepth = clamp(mix(depth, 0.18 + ink * 0.75, 0.26), 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(outDepth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coordC, vec4<f32>(heldCut, ink, 0.0, -234.0 - 0.99 * (clock / 8.0)));
}
