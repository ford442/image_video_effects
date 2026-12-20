// ═══════════════════════════════════════════════════════════════════════════════
//  gen-jfa-burn-front — render
//
//  The flood field is distance to the nearest ignition. Over each 10 s
//  segment that distance is a front: behind it the picture is char, on it
//  an ember rim, ahead of it the source. No source: a fibered parchment.
//  Face Radius defaults off. Inside the ellipse the picture is not eaten.
//
//  A packing: the raw flood field, copied back. ACES is display only.
//  Reach is segmentPhase times a constant span, plus a bounded bass offset.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  let h = q.x * (q.y + 33.33) + q.y * (q.x + 33.33);
  return fract(h);
}

fn parchment(uv: vec2<f32>) -> vec3<f32> {
  let fiber = 0.82 + 0.18 * sin(uv.x * 90.0 + sin(uv.y * 50.0) * 2.0);
  let speck = step(0.985, hash21(floor(uv * 70.0)));
  return vec3<f32>(0.62, 0.48, 0.3) * fiber * (1.0 - speck * 0.35);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = vec2<f32>(u.config.zw);
  let resI = vec2<i32>(res);
  if (pixel.x >= resI.x || pixel.y >= resI.y) { return; }

  let uv = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let reachAmt = u.zoom_params.x;
  let heat = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i = i + 1) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let photo = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let src = select(parchment(uv), photo, hasSource);

  let st = textureLoad(dataTextureC, pixel, 0);
  let dist = sqrt(max(st.z, 0.0));
  let phase = segmentPhase(time, SEGMENT_10S, 0.0);
  let span = mix(0.35, 0.95, reachAmt);
  let reach = phase * span + bass * 0.04;
  // Positive behind the front (the fire has passed this pixel).
  let behind = reach - dist;
  let char = smoothstep(-0.008, 0.02, behind);
  let rimW = mix(0.02, 0.055, heat);
  let rim = exp(-behind * behind / max(rimW * rimW, 1e-6));
  let core = exp(-behind * behind / max(rimW * rimW * 0.28, 1e-6));
  let coals = exp(-max(behind, 0.0) * 7.0) * char;

  let crack = step(0.94, hash21(floor(uv * 55.0)));
  var ash = src * vec3<f32>(0.07, 0.035, 0.028);
  ash = ash + vec3<f32>(0.35, 0.06, 0.02) * crack * char;
  let ember = vec3<f32>(1.5, 0.42, 0.06) * rim + vec3<f32>(1.8, 1.2, 0.55) * core + vec3<f32>(0.9, 0.22, 0.04) * coals;
  let spark = step(0.97, hash21(floor(uv * 90.0))) * rim * (0.4 + treble);

  var faceC = vec2<f32>(0.5, 0.38);
  if (down) { faceC = mouse; }
  let faceR = faceRadius * 0.42;
  let guard = faceGuardMask(uv, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.25), 0.03));

  var col = mix(src, ash, char * guard);
  col = col + (ember * (0.45 + heat) + vec3<f32>(1.0, 0.8, 0.3) * spark) * guard;
  if (faceR > 0.004) {
    let ed = length((uv - faceC) / vec2<f32>(faceR, faceR * 1.25));
    col = col + vec3<f32>(0.5, 0.35, 0.2) * smoothstep(0.08, 0.0, abs(ed - 1.0)) * 0.25;
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(8.0));
  let alpha = clamp(0.35 + 0.65 * max(dot(src, vec3<f32>(0.3, 0.5, 0.2)), rim * guard), 0.0, 1.0);
  textureStore(writeTexture, pixel, vec4<f32>(aces(col), alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(clamp(0.3 + 0.5 * rim, 0.0, 1.0), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, pixel, st);
}
