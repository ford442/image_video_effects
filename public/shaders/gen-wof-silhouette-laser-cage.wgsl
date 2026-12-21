// ═══════════════════════════════════════════════════════════════════
//  WoF Silhouette Laser Cage — render
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, upgraded-rgba
//  Created: 2026-12-13
//  Ideas: contour cage rings from the jump-flood distance field; normal
//         spokes keyed to the nearest edge seed; the cage snaps shut on
//         the drop envelope with a white-hot hug flash; face guard
//  Upgraded: 2026-12-21
//  Ideas (2nd pass): harmonic iso-contour cage — rings 1/2/3 pulse with
//         bass / mids / treble; chromatic diffraction at sharp silhouette
//         corners (corner factor from how fast the flood's nearest seed
//         moves); held-pointer cage pinch; drop lock-and-flare — anamorphic
//         streaks off the rings on the snap
// ═══════════════════════════════════════════════════════════════════
//  Reads the flood result in dataTextureC: nearest silhouette edge seed and
//  the inside flag. Distance is in units of frame height, + outside.
//  Drop: dropAmount from _wof.wgsl (clicks, with the bass level as the cue)
//  and a 10 s segment that builds and fires at 0.72.
//  Face Radius (zoom_params.w, default 0 = off) places a face guard at
//  (0.5, 0.3); hold the pointer to move it. Drawing space has y = 1 at the top.

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Distance of a flood texel's pixel to the silhouette edge (frame-height
// units, + outside), the same formula main uses for its own texel.
fn floodSd(p: vec2<i32>, dimsI: vec2<i32>, res: vec2<f32>) -> f32 {
  let q = clamp(p, vec2<i32>(0), dimsI - vec2<i32>(1));
  let g = textureLoad(dataTextureC, q, 0);
  let quv = (vec2<f32>(q) + 0.5) / res;
  var d = select(9.0, length((quv - g.xy) * res / res.y), g.x >= 0.0);
  return select(d, -d, g.z > 0.5);
}

// The three contour rings at one signed distance (outside only).
fn cageRings(sd: f32, cageR: f32, w: f32) -> f32 {
  var acc = 0.0;
  for (var k = 1; k <= 3; k++) {
    let dd = abs(sd - cageR * f32(k) / 3.0);
    acc += exp(-dd * dd / (w * w));
  }
  return acc * step(0.0, sd);
}

fn stage(up: vec2<f32>, inside: bool, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.05, 0.02, 0.06), vec3<f32>(0.32, 0.12, 0.05), smoothstep(0.1, 0.9, up.y));
  col += vec3<f32>(0.9, 0.45, 0.15) * exp(-length((up - vec2<f32>(0.5, 0.62)) * vec2<f32>(1.2, 2.0)) * 3.0);
  col = mix(col, vec3<f32>(0.04, 0.035, 0.05), smoothstep(0.13, 0.11, up.y));
  if (inside) { col = vec3<f32>(0.012, 0.01, 0.016); }
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / res;
  let t = u.config.x;

  let cageAmt = u.zoom_params.x;
  let decay = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let bands = plasmaBuffer[0].xyz;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let up = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));

  // ── Jump-flood field → signed distance to the silhouette edge ─────
  let f = textureLoad(dataTextureC, coord, 0);
  let inside = f.z > 0.5;
  let hasSeed = f.x >= 0.0;
  let dv = (suv - f.xy) * res / res.y;
  var sd = select(9.0, length(dv), hasSeed);
  sd = select(sd, -sd, inside);

  // ── Idea 3: the cage snaps shut on the drop envelope ───────────────
  let decayT = mix(0.15, 1.6, decay);
  let env = dropAmount(t, 0.02, decayT, smoothstep(0.45, 0.85, bass));
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let build = segmentBuild(seg, 0.72);
  let fire = segmentDrop(seg, 0.72, SEGMENT_10S, 0.03, decayT);
  let snap = clamp(max(env, fire), 0.0, 1.0);
  let snapE = snap * snap * (3.0 - 2.0 * snap);
  // Open radius breathes a little with the build, closes to a hug on the hit.
  let openR = mix(0.2, 0.15, build);
  var cageR = mix(openR, 0.012, snapE);

  // ── Idea 7: held-pointer pinch — the bars near the hand squeeze in ───
  // toward the silhouette and run hotter. Holding also moves the face guard,
  // as before; with the guard off (default) that move has no visible effect.
  let aspectP = res.x / res.y;
  let held = u.zoom_config.w > 0.5;
  let pUp = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let dPin = length((up - pUp) * vec2<f32>(aspectP, 1.0));
  let pinch = select(0.0, exp(-dPin * dPin / (0.18 * 0.18)), held);
  cageR *= 1.0 - 0.6 * pinch;

  // ── Idea 6: corner factor for diffraction. The direction from a pixel to
  // its nearest seed turns by κ = 1 / (R + d) radians per pixel along an
  // iso-contour at distance d outside a boundary feature of radius R (0 along
  // a straight edge). It turns smoothly even where the seed itself jumps on
  // the pixel grid, so measure it across 16 px and invert: R = 1/κ − d. A
  // corner is a feature far tighter than the cage (a fingertip, a hat brim,
  // a foot), not just any convex outline. max over x / y, because along the
  // normal the direction does not turn. Fringes fade away from the edge.
  let maxI = dimsI - vec2<i32>(1);
  var turn = 0.0;
  var seedsOk = hasSeed;
  for (var ax = 0; ax < 2; ax++) {
    let o = select(vec2<i32>(0, 8), vec2<i32>(8, 0), ax == 0);
    let qp = clamp(coord + o, vec2<i32>(0), maxI);
    let qm = clamp(coord - o, vec2<i32>(0), maxI);
    let gp = textureLoad(dataTextureC, qp, 0);
    let gm = textureLoad(dataTextureC, qm, 0);
    seedsOk = seedsOk && gp.x >= 0.0 && gm.x >= 0.0 && gp.z < 0.5 && gm.z < 0.5;
    let np = ((vec2<f32>(qp) + 0.5) / res - gp.xy) * res;
    let nm = ((vec2<f32>(qm) + 0.5) / res - gm.xy) * res;
    let c = dot(np, nm) / max(length(np) * length(nm), 1e-4);
    turn = max(turn, acos(clamp(c, -1.0, 1.0)));
  }
  let kappa = turn / 16.0;                                   // rad per pixel
  let featR = (1.0 / max(kappa, 1e-4) - max(sd, 0.0) * res.y) / res.y;
  let corner = select(0.0, smoothstep(0.024, 0.006, featR), seedsOk)
             * smoothstep(0.004, 0.02, sd) * exp(-max(sd, 0.0) / 0.06);

  // ── Idea 1: contour cage — three laser rings at fractions of cageR ─
  // Idea 5 (harmonic cage): ring k rides audio band k (bass / mids /
  // treble): wider, brighter and breathing out a touch with its band.
  // Idea 6: in corner fans the rings split per channel into diffraction
  // fringes (R inside, B outside); straight edges stay pure red.
  let px = 1.5 / res.y;
  let disp = 2.8 * px * corner;
  var lasers = 0.0;
  var core = 0.0;
  var fringe = vec3<f32>(0.0);
  for (var k = 1; k <= 3; k++) {
    let band = bands[k - 1];
    let rk = cageR * f32(k) / 3.0 * (1.0 + 0.07 * band);
    let w = px * (1.0 + 1.5 * snapE) * (1.0 + 1.1 * band);
    let gain = 1.0 + 1.4 * band;
    let dd = abs(sd - rk);
    let ck = exp(-dd * dd / (w * w)) * gain;
    core += ck;
    lasers += ck + 0.25 * exp(-dd / (w * 6.0)) * gain;
    let ddC = abs(vec3<f32>(sd + disp, sd, sd - disp) - rk);
    fringe += exp(-ddC * ddC / (w * w)) * gain;
  }
  lasers *= step(0.0, sd);
  core *= step(0.0, sd);
  fringe *= step(0.0, sd);

  // ── Idea 2: spokes along the edge normal, keyed to the nearest seed ─
  let aspect = res.x / res.y;
  let along = f.x * aspect * 23.0 + f.y * 31.0;
  let spokePhase = fract(along - t * 0.15);
  let spoke = smoothstep(0.43, 0.49, abs(spokePhase - 0.5))
            * step(0.0, sd) * smoothstep(cageR, cageR * 0.9, sd) * select(0.0, 1.0, hasSeed);
  lasers += spoke * 0.9;

  // Hug flash: white-hot on the silhouette edge itself at the snap.
  let hug = exp(-abs(sd) / (px * 2.0)) * snapE;
  // Haze the cage lights up between its bars.
  let haze = exp(-max(sd, 0.0) / max(cageR, 1e-3)) * step(0.0, sd) * (0.025 + 0.2 * snapE);

  // ── Idea 4: face guard ─────────────────────────────────────────────
  var faceC = vec2<f32>(0.5, 0.3);
  if (u.zoom_config.w > 0.5) { faceC = u.zoom_config.yz; }
  let guardUv = vec2<f32>(up.x, 1.0 - up.y);
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(guardUv, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.3), 0.035));

  var base: vec3<f32>;
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, suv, 0.0).rgb;
  } else {
    base = stage(up, inside, t);
  }
  // Dim the backdrop a touch so the red reads, more as the cage closes.
  base *= 1.0 - 0.35 * cageAmt * (0.4 + 0.6 * snapE) * guard;

  let red = vec3<f32>(1.6, 0.08, 0.12);
  let hot = vec3<f32>(1.8, 1.4, 1.3);
  let drive = 0.6 + 0.8 * build + 1.2 * snapE;
  let spectral = vec3<f32>(1.7, 1.15, 1.6) * fringe + vec3<f32>(0.5, 0.45, 0.5) * fringe.g;
  var glow = (red * ((lasers - 0.75 * corner * core) * drive + haze) + spectral * corner * drive * 0.9
             + hot * hug * 1.5) * cageAmt * (1.0 + 0.8 * pinch);

  // ── Idea 8: drop lock-and-flare — on the snap the ring crossings throw
  // anamorphic horizontal streaks (ring energy gathered along the row).
  if (snapE > 0.02) {
    let stepPx = max(3, i32(res.x / 64.0));
    let wF = px * 2.5;
    var flare = 0.0;
    for (var j = 1; j <= 6; j++) {
      let fall = exp(-f32(j) * 0.45);
      flare += (cageRings(floodSd(coord + vec2<i32>(j * stepPx, 0), dimsI, res), cageR, wF)
              + cageRings(floodSd(coord - vec2<i32>(j * stepPx, 0), dimsI, res), cageR, wF)) * fall;
    }
    // Over the cast the streak is a faint veil, so the silhouette still reads.
    glow += vec3<f32>(1.3, 0.3, 0.45) * flare * snapE * 0.22 * cageAmt * select(1.0, 0.25, inside);
  }
  var col = base + clamp(glow, vec3<f32>(0.0), vec3<f32>(8.0)) * guard;
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(10.0));

  let outRgb = acesToneMap(col);
  let lit = clamp(luma(glow) * guard, 0.0, 1.0);
  let alpha = select(1.0, clamp(max(luma(base) * 1.5, lit), 0.0, 1.0), hasSource);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(select(0.6, 0.3, inside), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, f);
}
