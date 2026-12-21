// ═══════════════════════════════════════════════════════════════════════════════
//  gen-jfa-burn-front — render
//
//  The flood field is distance to the nearest ignition. Over each 10 s
//  segment that distance is a front: behind it the picture is char, on it
//  an ember rim, ahead of it the source. No source: a fibered parchment.
//  Face Radius defaults off. Inside the ellipse the picture is not eaten.
//
//  Upgraded: 2026-12-21
//  Ideas: drawn fuse (a held drag leaves a white-hot sputtering line that
//         keeps igniting until the segment ends); lofted embers that leave
//         the rim and rise on treble; preheat curl ahead of the front on
//         mids (shimmer, shrink-back, browning); coal veins that breathe
//         back from the rim on bass
//  A packing: the raw flood field, copied back. ACES is display only.
//  Seed ids >= 2 are fuse seeds born at (id - 2) seconds; see the seed pass.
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

fn hashV(p: vec2<f32>) -> f32 {
  var q = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hashV(i), hashV(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hashV(i + vec2<f32>(0.0, 1.0)), hashV(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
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
  let mids = plasmaBuffer[0].y;
  let mouseRaw = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i = i + 1) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // Pointer in storage uv (the generator stage shows row 0 at the bottom).
  let mouse = vec2<f32>(mouseRaw.x, select(1.0 - mouseRaw.y, mouseRaw.y, hasSource));
  let upY = select(1.0, -1.0, hasSource);   // storage direction that is up on screen
  let aspect = res.x / max(res.y, 1.0);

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

  // Preheat curl (mids): the band just ahead of the front shimmers, shrinks
  // back from the fire and browns before it chars.
  var srcUv = uv;
  var scorch = 0.0;
  if (mids > 0.001) {
    let pre = exp(min(behind, 0.0) / 0.075) * (1.0 - char) * clamp(mids, 0.0, 1.0);
    let away = (uv - st.xy) / max(dist, 1e-4);
    let shimmer = vec2<f32>(sin(uv.y * 150.0 + time * 7.0 + uv.x * 31.0), cos(uv.x * 130.0 - time * 6.0)) * 0.006;
    srcUv = uv + (shimmer + away * 0.03 + vec2<f32>(0.0, upY * 0.006)) * pre;
    scorch = pre;
  }
  let photo = textureSampleLevel(readTexture, u_sampler, srcUv, 0.0).rgb;
  var src = select(parchment(srcUv), photo, hasSource);
  src = src * mix(vec3<f32>(1.0), vec3<f32>(0.42, 0.22, 0.1), min(scorch * 1.3, 1.0));

  let crack = step(0.94, hash21(floor(uv * 55.0)));
  var ash = src * vec3<f32>(0.07, 0.035, 0.028);
  ash = ash + vec3<f32>(0.35, 0.06, 0.02) * crack * char;
  let ember = vec3<f32>(1.5, 0.42, 0.06) * rim + vec3<f32>(1.8, 1.2, 0.55) * core + vec3<f32>(0.9, 0.22, 0.04) * coals;
  let spark = step(0.97, hash21(floor(uv * 90.0))) * rim * (0.4 + treble);

  // Lofted embers (treble): sparks leave sites on the hot rim and rise,
  // swaying and cooling. Each pixel looks at the sites below it.
  var loft = vec3<f32>(0.0);
  if (treble > 0.001) {
    let cellsN = 46.0;
    let g0 = floor(uv * cellsN);
    for (var dy = 0; dy <= 5; dy = dy + 1) {
      for (var dx = -1; dx <= 1; dx = dx + 1) {
        let g = g0 + vec2<f32>(f32(dx), -upY * f32(dy));
        let h = hash21(g + vec2<f32>(11.0, 3.0));
        let h2 = hash21(g + vec2<f32>(37.0, 17.0));
        if (h > 0.42) { continue; }
        let ph = fract(time * (0.4 + 0.45 * h2) + h * 9.0);
        let site = (g + vec2<f32>(0.5) + (vec2<f32>(h2, fract(h * 7.3)) - 0.5) * 0.7) / cellsN;
        let sp = textureLoad(dataTextureC, clamp(vec2<i32>(site * res), vec2<i32>(0), resI - vec2<i32>(1)), 0);
        let sb = reach - sqrt(max(sp.z, 0.0));
        let hot = exp(-sb * sb / max(rimW * rimW, 1e-6));
        let pos = site + vec2<f32>(sin(ph * 7.0 + h * 40.0) * 0.012 * ph, upY * ph * (0.05 + 0.07 * h2));
        let dv = (uv - pos) * vec2<f32>(aspect, 1.0);
        let cool = (1.0 - ph) * (1.0 - ph);
        let glow = exp(-dot(dv, dv) / 0.000009) * hot * cool;
        loft += mix(vec3<f32>(1.6, 0.35, 0.05), vec3<f32>(2.2, 1.5, 0.6), cool) * glow;
      }
    }
    loft = loft * clamp(treble, 0.0, 1.0) * 1.6;
  }

  // Coal-vein breath (bass): ridged veins in the coal bed flare in waves
  // that travel back from the rim.
  var veins = vec3<f32>(0.0);
  if (bass > 0.001) {
    let vp = uv * vec2<f32>(aspect, 1.0) * 26.0;
    let warp = vec2<f32>(vnoise(vp * 0.5 + 3.7), vnoise(vp * 0.5 + 11.2)) * 1.6;
    let ridge = 1.0 - abs(2.0 * vnoise(vp + warp) - 1.0);
    let bed = exp(-max(behind, 0.0) * 9.0) * char;
    let wave = 0.5 + 0.5 * sin(behind * 70.0 - time * 5.0);
    veins = vec3<f32>(1.5, 0.42, 0.06) * pow(ridge, 9.0) * bed * (0.25 + 0.75 * wave) * clamp(bass, 0.0, 1.0) * 0.9;
  }

  // Drawn fuse: the nearest seed is a fuse (id >= 2, born at id - 2 s).
  var fuse = vec3<f32>(0.0);
  if (st.w >= 2.0) {
    let fAge = max(time - (st.w - 2.0), 0.0);
    let sputter = 0.7 + 0.3 * sin(time * 9.0 + st.x * 180.0 + st.y * 140.0);
    let fresh = exp(-fAge * 1.6);
    let line = exp(-dist * dist / 0.000018);
    let halo = exp(-dist * dist / 0.0009);
    fuse = vec3<f32>(2.6, 2.3, 1.7) * line * (0.25 + 1.6 * fresh) * sputter
         + vec3<f32>(1.4, 0.5, 0.1) * halo * (0.12 + 0.6 * fresh);
  }

  var faceC = vec2<f32>(0.5, 0.38);
  if (down) { faceC = mouse; }
  let faceR = faceRadius * 0.42;
  let guard = faceGuardMask(uv, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.25), 0.03));

  var col = mix(src, ash, char * guard);
  col = col + (ember * (0.45 + heat) + vec3<f32>(1.0, 0.8, 0.3) * spark) * guard;
  let extra = (loft + veins + fuse) * guard;
  col = col + extra;
  if (faceR > 0.004) {
    let ed = length((uv - faceC) / vec2<f32>(faceR, faceR * 1.25));
    col = col + vec3<f32>(0.5, 0.35, 0.2) * smoothstep(0.08, 0.0, abs(ed - 1.0)) * 0.25;
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(8.0));
  let alpha = clamp(0.35 + 0.65 * max(dot(src, vec3<f32>(0.3, 0.5, 0.2)), max(rim * guard, dot(extra, vec3<f32>(0.3)))), 0.0, 1.0);
  textureStore(writeTexture, pixel, vec4<f32>(aces(col), alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(clamp(0.3 + 0.5 * rim, 0.0, 1.0), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, pixel, st);
}
