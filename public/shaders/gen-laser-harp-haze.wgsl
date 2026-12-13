// ═══════════════════════════════════════════════════════════════════════════════
//  gen-laser-harp-haze
//
//  Category: generative
//  Created: 2026-12-13
//
//  A laser harp in haze. Strings fan from a neck to a wide bridge. A pluck
//  travels each string on a fixed clock; bass, mids, and treble brighten
//  every third string, and a click or the 10 s segment hit strums them all.
//  The fog is the previous frame's glow, decayed, so a pluck leaves a smear.
//  With no picture bound, the harp stands on a dark stage. Face Radius
//  defaults to 0 and only the beams obey it.
//
//  A packing (pre-ACES): rgb is the haze smear, not tone-mapped. a is unused.
//  Display on writeTexture is ACES'd. Silence still has the traveling pluck.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn distSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ab = b - a;
  let s = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - (a + ab * s));
}

fn alongSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ab = b - a;
  return clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
}

fn stage(p: vec2<f32>) -> vec3<f32> {
  var col = mix(vec3<f32>(0.01, 0.012, 0.03), vec3<f32>(0.04, 0.02, 0.015), smoothstep(0.2, 0.95, p.y));
  if (p.y > 0.78) {
    let board = 0.85 + 0.15 * sin(p.x * 40.0);
    col = vec3<f32>(0.07, 0.045, 0.03) * board;
  }
  let spot = exp(-length((p - vec2<f32>(0.5, 0.42)) * vec2<f32>(1.1, 1.6)) * 2.4);
  col += vec3<f32>(0.18, 0.1, 0.05) * spot;
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;
  let strings = u.zoom_params.x;
  let hazeAmt = u.zoom_params.y;
  let strum = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let screen = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  var base: vec3<f32>;
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, clamp(suv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.72;
  } else {
    base = stage(screen);
  }

  let phase = segmentPhase(t, SEGMENT_10S, 0.0);
  let hit = max(
    dropFromClicks(t, 0.025, mix(0.2, 1.2, strum)),
    segmentDrop(phase, 0.7, SEGMENT_10S, 0.03, mix(0.25, 0.8, strum)),
  );
  let nStrings = 5 + i32(clamp(strings, 0.0, 1.0) * 4.0);
  let coreW = mix(0.0016, 0.0045, strum);
  let fogW = mix(0.008, 0.028, hazeAmt);

  var beams = vec3<f32>(0.0);
  var glow = vec3<f32>(0.0);
  for (var s = 0; s < 9; s++) {
    if (s < nStrings) {
      let u = (f32(s) + 0.5) / f32(nStrings);
      let top = vec2<f32>(mix(0.36, 0.64, u), 0.14);
      let bot = vec2<f32>(mix(0.1, 0.9, u), 0.9);
      let d = distSeg(screen, top, bot);
      let v = alongSeg(screen, top, bot);
      let travel = fract(t * 0.11 + f32(s) * 0.137);
      let q = v - travel;
      let pluck = exp(-q * q / 0.004);
      var band = bass;
      if (s % 3 == 1) { band = mids; } else if (s % 3 == 2) { band = treble; }
      let pick = select(0.0, exp(-abs(mouse.x - bot.x) * 14.0), down);
      let lit = (0.28 + 0.72 * pluck) * (0.4 + band * 1.1) + hit * 0.85 + pick * 0.7;
      var tint = vec3<f32>(0.35, 1.15, 1.35);
      if (s % 3 == 1) { tint = vec3<f32>(1.2, 0.45, 0.95); } else if (s % 3 == 2) { tint = vec3<f32>(1.3, 0.85, 0.45); }
      beams += tint * exp(-d * d / max(coreW * coreW, 1e-8)) * lit;
      glow += tint * exp(-d * d / max(fogW * fogW, 1e-8)) * lit * 0.22;
    }
  }

  let mark = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var faceC = vec2<f32>(0.5, 0.38);
  if (mark.z > 0.5) { faceC = mark.xy; }
  if (down) { faceC = mouse; }
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(screen, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.25), 0.03));

  let prev = textureLoad(dataTextureC, coord, 0);
  var prevFog = prev.rgb;
  if (coord.x == 0 && coord.y == 0) { prevFog = vec3<f32>(0.0); }
  let fog = min(prevFog * (0.9 + 0.06 * hazeAmt) + glow * guard, vec3<f32>(3.0));

  var col = base + (beams + fog) * guard;
  if (faceR > 0.004) {
    let ed = length((screen - faceC) / vec2<f32>(faceR, faceR * 1.25));
    col += vec3<f32>(0.5, 0.8, 0.85) * smoothstep(0.07, 0.0, abs(ed - 1.0)) * 0.28;
  }
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(10.0));
  let alpha = clamp(0.2 + 0.8 * max(luma(base), luma(beams + fog) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(0.3 + 0.5 * clamp(luma(beams), 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(fog, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(faceC, 1.0, 0.0);
  }
  textureStore(dataTextureA, coord, stored);
}
