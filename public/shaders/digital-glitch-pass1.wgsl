// ═══════════════════════════════════════════════════════════════
//  Digital Glitch Pass 1
//  Category: retro-glitch
//  Features: audio-reactive, mouse-driven
//  Complexity: High
//  Upgraded: 2026-10-18, 2026-12-06
//  Ideas: macroblock motion carry; Schmitt-trigger scan tear; dropped-DCT flat macroblocks; vertical hold roll
//  A packing: raw (displacedUV.xy, intensity, blockSeed). No ACES on A or writeTexture by design:
//  pass 2 always follows in the slot, reads this field from C and overwrites writeTexture with ACES.
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  var n = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(n) * 43758.5453123);
}

fn hash33(p: vec3<f32>) -> f32 {
  var n = dot(p, vec3<f32>(127.1, 311.7, 74.7));
  return fract(sin(n) * 43758.5453123);
}

fn floatToByte(v: f32) -> u32 {
  return u32(clamp(v, 0.0, 1.0) * 255.0);
}

fn byteToFloat(b: u32) -> f32 {
  return f32(b & 0xFFu) / 255.0;
}

fn bitRotateRight(b: u32, n: u32) -> u32 {
  let shift = n % 8u;
  return ((b >> shift) | (b << (8u - shift))) & 0xFFu;
}

fn xorCorrupt(b: u32, mask: u32) -> u32 {
  return (b ^ mask) & 0xFFu;
}

fn bitFlip(b: u32, pos: u32) -> u32 {
  return b ^ (1u << (pos % 8u));
}

fn randomBitFlip(b: u32, seed: f32, probability: f32) -> u32 {
  let bitPos = u32(seed * 1000.0) % 8u;
  return select(b, bitFlip(b, bitPos), seed < probability);
}

fn nibbleSwap(b: u32) -> u32 {
  return ((b & 0x0Fu) << 4u) | ((b & 0xF0u) >> 4u);
}

fn bitReverse(b: u32) -> u32 {
  var result = 0u;
  result = result | ((b & 0x01u) << 7u);
  result = result | ((b & 0x02u) << 5u);
  result = result | ((b & 0x04u) << 3u);
  result = result | ((b & 0x08u) << 1u);
  result = result | ((b & 0x10u) >> 1u);
  result = result | ((b & 0x20u) >> 3u);
  result = result | ((b & 0x40u) >> 5u);
  result = result | ((b & 0x80u) >> 7u);
  return result;
}

fn corruptByte(b: u32, corruptionType: f32, seed: f32, intensity: f32) -> u32 {
  let typeIdx = u32(corruptionType * 5.0) % 6u;
  let rotAmt = u32(seed * 8.0);
  let case0 = bitRotateRight(b, rotAmt);
  let case1 = xorCorrupt(b, u32(seed * 255.0));
  let case2 = randomBitFlip(b, seed, intensity * 0.3);
  let case3 = nibbleSwap(b);
  let case4 = bitReverse(b);
  let case5 = xorCorrupt(bitRotateRight(b, 2u), u32(seed * 128.0));
  var result = select(0u, case0, typeIdx == 0u);
  result = select(result, case1, typeIdx == 1u);
  result = select(result, case2, typeIdx == 2u);
  result = select(result, case3, typeIdx == 3u);
  result = select(result, case4, typeIdx == 4u);
  result = select(result, case5, typeIdx == 5u);
  return result & 0xFFu;
}

fn getCorruptionMask(uv: vec2<f32>, time: f32, patternType: f32, intensity: f32) -> u32 {
  let t = time * 0.5;
  let stripe = floor(uv.x * 32.0 + sin(t * 2.0) * 4.0);
  let stripeMask = u32(stripe) % 255u;
  let blockCoord = floor(uv * vec2<f32>(16.0));
  let blockSeed = hash21(blockCoord + vec2<f32>(floor(t), 0.0));
  let blockMask = u32(blockSeed * 255.0);
  let scanLine = abs(uv.y - fract(t * 0.2));
  let scanMask = select(0u, 0xAAu, scanLine < 0.02);
  let noiseMask = u32(hash21(uv * 1000.0 + t) * 255.0);
  let patternSelect = fract(patternType * 4.0 + t * 0.1);
  let s0 = step(patternSelect, 0.25);
  let s1 = step(0.25, patternSelect) * step(patternSelect, 0.5);
  let s2 = step(0.5, patternSelect) * step(patternSelect, 0.75);
  let s3 = step(0.75, patternSelect);
  var mask = select(0u, stripeMask, s0 > 0.0);
  mask = select(mask, blockMask, s1 > 0.0);
  mask = select(mask, scanMask, s2 > 0.0);
  mask = select(mask, noiseMask, s3 > 0.0);
  return select(mask, mask & 0x0Fu, intensity < 0.5);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let texelCoord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let aspect = resolution.x / resolution.y;
  let held = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let corruptionIntensity = clamp(u.zoom_params.x * (1.0 + bass * 0.35), 0.0, 1.0);
  let bitManipulationType = u.zoom_params.y;
  let errorSpread = clamp(u.zoom_params.z, 0.0, 1.0);
  let decayRate = clamp(u.zoom_params.w, 0.0, 1.0);

  // Rescue 2026-12-06: the extraBuffer[133..138] mouse spring is dead state (the engine
  // zeroes that range every frame) and only texel (0,0) wrote it while every other texel
  // read it, so the mouse hot-spot raced towards (0,0). Use the pointer directly.
  let smoothMouse = mouse;

  let mouseDist = distance(uv, smoothMouse);
  let mouseInfluence = smoothstep(0.35, 0.0, mouseDist);
  var effectiveIntensity = clamp(corruptionIntensity + mouseInfluence * 0.35, 0.0, 1.0);
  effectiveIntensity = clamp(effectiveIntensity * select(1.0, 1.4, held), 0.0, 1.0);

  let prevField = textureLoad(dataTextureC, texelCoord, 0);
  let prevMask = prevField.b;
  var rippleBurst = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age >= 0.0 && age < 1.0) {
      let rDist = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
      rippleBurst += smoothstep(0.12, 0.0, rDist) * (1.0 - age);
    }
  }
  effectiveIntensity = clamp(effectiveIntensity + rippleBurst * 0.45 + prevMask * 0.12, 0.0, 1.0);

  let blockSize = mix(8.0, 64.0, effectiveIntensity);
  let blockCoord = floor(uv * blockSize);
  let blockSeed = hash21(blockCoord + vec2<f32>(time * 0.1, 0.0));
  let maxShift = mix(0.0, 0.06, effectiveIntensity);
  let xShift = (blockSeed - 0.5) * maxShift;
  let yShift = (hash21(blockCoord + vec2<f32>(7.0, 3.0) + vec2<f32>(time * 0.07, 0.0)) - 0.5) * maxShift;
  var displacedUV = clamp(uv + vec2<f32>(xShift, yShift), vec2<f32>(0.0), vec2<f32>(1.0));

  // ── Idea 1: macroblock motion carry ─────────────────────────────────
  // Last frame's displaced UV is the block's previous motion. Error
  // Propagation keeps that smear; Decay Rate lets the P-frame go.
  let prevDisp = prevField.rg - uv;
  let carry = errorSpread * (1.0 - decayRate * 0.7);
  displacedUV = clamp(displacedUV + prevDisp * carry, vec2<f32>(0.0), vec2<f32>(1.0));

  // ── Idea 3: dropped-DCT flat macroblocks ───────────────────────────
  // A block whose coefficients were lost keeps only its DC term: the whole
  // macroblock samples one texel and turns into a flat tile.
  let dctLost = step(1.0 - effectiveIntensity * (0.18 + bass * 0.1), hash21(blockCoord + vec2<f32>(31.0, floor(time * 4.0))));
  let blockCentre = (blockCoord + 0.5) / blockSize + vec2<f32>(xShift, yShift);
  displacedUV = mix(displacedUV, clamp(blockCentre, vec2<f32>(0.0), vec2<f32>(1.0)), dctLost);

  // ── Idea 4: vertical hold roll ──────────────────────────────────────
  // Lost V-sync: a band of the picture slips vertically and rolls down the
  // screen; the band's edges show as hard frame seams.
  let rollY = fract(time * (0.07 + errorSpread * 0.08));
  let rollBand = smoothstep(0.0, 0.03, uv.y - rollY + 0.22) * smoothstep(0.0, 0.03, rollY - uv.y);
  let rollShift = rollBand * effectiveIntensity * (0.12 + mids * 0.08);
  displacedUV.y = fract(displacedUV.y + rollShift);

  let row = floor(uv.y * blockSize);
  let scanSeed = hash21(vec2<f32>(row, floor(time * 10.0)));
  // ── Idea 2: Schmitt-trigger scan tear ───────────────────────────────
  // The tear latches while the row is still hot and releases only under
  // a lower seed, so tracking errors hold instead of flickering.
  let prevLock = step(0.42 + decayRate * 0.2, prevField.b);
  var tear = prevLock;
  tear = select(tear, 1.0, scanSeed > 0.94);
  tear = select(tear, 0.0, scanSeed < 0.78);
  displacedUV.x = displacedUV.x + tear * (0.16 + treble * 0.05) * (blockSeed - 0.5) * effectiveIntensity;
  displacedUV = clamp(displacedUV, vec2<f32>(0.0), vec2<f32>(1.0));

  let baseColor = textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0);
  var color = baseColor.rgb;

  if (effectiveIntensity > 0.01) {
    let corruptionMask = getCorruptionMask(uv, time, blockSeed, effectiveIntensity);
    for (var channel: i32 = 0; channel < 3; channel = channel + 1) {
      var byteVal = floatToByte(color[channel]);
      let channelSeed = hash21(uv + vec2<f32>(f32(channel) * 100.0, time));
      let flipProb = effectiveIntensity * 0.22 * (1.0 + sin(time * 3.0 + uv.y * 10.0) * 0.3);
      byteVal = randomBitFlip(byteVal, channelSeed, flipProb);
      let patternCondition = step(0.7 - effectiveIntensity * 0.4, blockSeed);
      let patternIntensity = (blockSeed - 0.7 + effectiveIntensity * 0.4) / max(0.3 + effectiveIntensity * 0.4, 0.0001);
      let typeVar = bitManipulationType + f32(channel) * 0.1;
      byteVal = select(byteVal, corruptByte(byteVal, typeVar, channelSeed, patternIntensity), patternCondition > 0.0);
      let xorCondition = step(0.5, patternIntensity) * patternCondition;
      byteVal = select(byteVal, xorCorrupt(byteVal, corruptionMask), xorCondition > 0.0);
      color[channel] = byteToFloat(byteVal);
    }
  }

  color = mix(baseColor.rgb, color, 0.5 + mids * 0.3);

  textureStore(writeTexture, texelCoord, vec4<f32>(color, baseColor.a));
  textureStore(dataTextureA, texelCoord, vec4<f32>(displacedUV.x, displacedUV.y, effectiveIntensity, blockSeed));

  let depth = textureLoad(readDepthTexture, texelCoord, 0).r;
  textureStore(writeDepthTexture, texelCoord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
