// ═══════════════════════════════════════════════════════════════════
//  Hoarfrost DLA
//  Category: generative
//  Features: audio-reactive, mouse-driven, temporal, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-13
//  Ideas: windward rime needles — short ice needles nucleate on the edges
//         of whatever is in the picture and grow outward one pixel at a
//         time, leaning into the wind; ballistic aggregation (a needle only
//         extends from the cell straight behind it, so it stays thin) with
//         rare 35° side spurs; edge-shielded nucleation that leaves a
//         bristle band, not a sheet; warm breath melts, click drops a gust
//         of spurs
//  Upgraded: 2026-12-21
//  Ideas (2nd pass): pointer gust steering — the hovering pointer is a fan
//         that bends the wind radially, so new needles lean away from it;
//         prismatic backlight scatter — needles in front of bright areas
//         split light by their angle to it (hexagonal-prism dispersion);
//         click sublimation burst — an expanding ring sublimates older rime
//         into glittering vapour mist, and the click's gust nuclei regrow it
//  A packing: raw (ice 0|1, needle angle rad, needle length left in px,
//             freeze time s); all-zero C reads as clear air. On clear
//             pixels .w may hold a sublimation time (mist), .xyz stay 0.
// ═══════════════════════════════════════════════════════════════════
//  Unlike gen-frost-fern-dla (vapour DLA on a window pane, long hexagonal
//  ferns, refraction) this keeps the picture sharp and furs its edges with
//  short silver rime, the way hoarfrost coats twigs and wire on a still,
//  freezing night. With no picture bound: twigs, a fence wire and a frozen
//  seed head against a blue night. Orientation: no source ⇒ storage row 0
//  is the screen bottom; a source ⇒ row 0 is the top.

#include "_prelude.wgsl"

const PI: f32 = 3.14159265;

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn segD(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// Procedural night garden, y = 1 at the top, x aspect-corrected.
fn garden(p: vec2<f32>, aspect: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.1, 0.16, 0.34), vec3<f32>(0.2, 0.3, 0.55), p.y);
  col += vec3<f32>(0.25, 0.28, 0.35) * exp(-length(p - vec2<f32>(0.78 * aspect, 0.82)) * 9.0);
  // A twig: trunk plus three side shoots.
  var d = segD(p, vec2<f32>(0.1 * aspect, 0.0), vec2<f32>(0.42 * aspect, 0.72)) - 0.012;
  d = min(d, segD(p, vec2<f32>(0.22 * aspect, 0.27), vec2<f32>(0.05 * aspect, 0.55)) - 0.007);
  d = min(d, segD(p, vec2<f32>(0.32 * aspect, 0.49), vec2<f32>(0.55 * aspect, 0.6)) - 0.006);
  d = min(d, segD(p, vec2<f32>(0.38 * aspect, 0.63), vec2<f32>(0.3 * aspect, 0.9)) - 0.005);
  // Fence wire across the lower third with a barb.
  let wireY = 0.24 + 0.02 * sin(p.x * 3.0);
  d = min(d, abs(p.y - wireY) - 0.004);
  d = min(d, segD(p, vec2<f32>(0.7 * aspect - 0.02, wireY - 0.02), vec2<f32>(0.7 * aspect + 0.02, wireY + 0.02)) - 0.003);
  // A seed head on a stalk.
  d = min(d, segD(p, vec2<f32>(0.75 * aspect, 0.0), vec2<f32>(0.72 * aspect, 0.46)) - 0.005);
  d = min(d, length(p - vec2<f32>(0.72 * aspect, 0.5)) - 0.045);
  let solid = smoothstep(0.003, 0.0, d);
  return mix(col, vec3<f32>(0.035, 0.025, 0.02), solid);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let maxC = dimsI - vec2<i32>(1);
  let pix = vec2<f32>(coord) + 0.5;
  let suv = pix / res;
  let t = u.config.x;
  let aspect = res.x / res.y;
  let sc = res.y / 360.0;

  let growth = u.zoom_params.x;
  let needleLen = mix(4.0, 22.0, u.zoom_params.y) * sc;
  let windAng = u.zoom_params.z * 2.0 * PI;
  let edgeThr = mix(0.04, 0.4, u.zoom_params.w);
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // y-up drawing space for the fallback; storage space for the sim.
  let ySign = select(1.0, -1.0, hasSource);

  // ── Picture and its edges (Sobel on luma) ─────────────────────────
  var base: vec3<f32>;
  var lum: array<f32, 9>;
  for (var k = 0; k < 9; k++) {
    let o = vec2<f32>(f32(k % 3 - 1), f32(k / 3 - 1)) * 1.5;
    let q = (pix + o) / res;
    var c: vec3<f32>;
    if (hasSource) {
      c = textureSampleLevel(readTexture, u_sampler, clamp(q, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    } else {
      c = garden(vec2<f32>(q.x * aspect, q.y), aspect);
    }
    lum[k] = luma(c);
    if (k == 4) { base = c; }
  }
  let gx = (lum[2] + 2.0 * lum[5] + lum[8]) - (lum[0] + 2.0 * lum[3] + lum[6]);
  let gy = (lum[6] + 2.0 * lum[7] + lum[8]) - (lum[0] + 2.0 * lum[1] + lum[2]);
  let gradV = vec2<f32>(gx, gy);
  // Contrast-normalised, so dim night scenes rime as readily as bright ones.
  var lsum = 0.0;
  for (var k = 0; k < 9; k++) { lsum += lum[k]; }
  let edge = length(gradV) / (lsum / 9.0 + select(0.12, 0.6, hasSource));

  // Wind in storage space (screen-left by default at z = 0.5).
  let wind = vec2<f32>(cos(windAng), sin(windAng) * ySign);

  // Idea 1: pointer gust steering. A hovering pointer (not held: held is the
  // breath) is a fan: near it the wind turns to blow radially away from it.
  // Off-canvas the app sends (-1, -1), so this is off at rest.
  let mUv = vec2<f32>(u.zoom_config.y, select(1.0 - u.zoom_config.z, u.zoom_config.z, hasSource));
  let onCanvas = all(u.zoom_config.yz >= vec2<f32>(0.0)) && all(u.zoom_config.yz <= vec2<f32>(1.0));
  var windL = wind;
  if (onCanvas && u.zoom_config.w <= 0.5) {
    let relP = (suv - mUv) * res;
    let dr = length(relP) / res.y;
    let fan = exp(-dr * dr / (0.22 * 0.22)) * smoothstep(0.004, 0.02, dr);
    let radial = relP / max(length(relP), 1e-3);
    let mixed = mix(wind, radial * 2.5, fan);
    windL = mixed / max(length(mixed), 1e-3);
  }

  // ── Simulation ─────────────────────────────────────────────────────
  let own = textureLoad(dataTextureC, coord, 0);
  var state = own;
  let rnd = hash12(pix + vec2<f32>(fract(t * 0.6173) * 917.0, fract(t * 0.3719) * 613.0));
  let rate = mix(0.15, 0.85, growth) * (1.0 + bass * 0.6);

  if (own.x < 0.5) {
    // Ballistic extension: freeze if the cell straight behind us along a
    // neighbour's needle is that neighbour, and it still has length left.
    var bestAng = 0.0;
    var bestLen = 0.0;
    var spur = false;
    var found = false;
    var crowd = 0.0;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) { continue; }
        let n = textureLoad(dataTextureC, clamp(coord + vec2<i32>(dx, dy), vec2<i32>(0), maxC), 0);
        if (n.x < 0.5) { continue; }
        crowd += 1.0;
        let toMe = -normalize(vec2<f32>(f32(dx), f32(dy)));
        let nd = vec2<f32>(cos(n.y), sin(n.y));
        let al = dot(toMe, nd);
        if (n.z >= 1.0 && al > 0.9 && n.z > bestLen) {
          bestAng = n.y;
          bestLen = n.z;
          found = true;
          spur = false;
        }
        // Rare side spur at about 35° off a needle that is long enough.
        if (!found && n.z > needleLen * 0.4 && abs(al - 0.82) < 0.1) {
          let h = hash12(pix * 1.37 + vec2<f32>(floor(t * 2.0)));
          if (h < 0.03 * (1.0 + treble)) {
            bestAng = atan2(toMe.y, toMe.x);
            bestLen = n.z * 0.45;
            found = true;
            spur = true;
          }
        }
      }
    }
    if (found && crowd <= 3.0 && rnd < rate) {
      let jit = (hash12(pix + 3.3) - 0.5) * 0.12;
      state = vec4<f32>(1.0, bestAng + jit, bestLen - 1.0, t);
    }

    // Nucleation on picture edges, shielded: only where no ice is within
    // a few pixels, so the edge grows a bristle band, not a solid sheet.
    if (!found && edge > edgeThr && crowd == 0.0) {
      var nearIce = 0.0;
      for (var r = 0; r < 6; r++) {
        let a = f32(r) * PI / 3.0;
        let q = coord + vec2<i32>(round(vec2<f32>(cos(a), sin(a)) * 3.0 * sc));
        nearIce += textureLoad(dataTextureC, clamp(q, vec2<i32>(0), maxC), 0).x;
      }
      if (nearIce < 0.5 && rnd < 0.02 * rate * smoothstep(edgeThr, edgeThr * 3.0, edge)) {
        // Grow off the edge on the windward side, leaning into the wind.
        var nrm = gradV / max(edge, 1e-4);
        if (dot(nrm, windL) < 0.0) { nrm = -nrm; }
        let dir = normalize(nrm + windL * 0.8 + vec2<f32>(hash12(pix + 7.1) - 0.5, hash12(pix + 2.9) - 0.5) * 0.5);
        let len = needleLen * mix(0.55, 1.0, hash12(pix + 11.0));
        state = vec4<f32>(1.0, atan2(dir.y, dir.x), len, t);
      }
    }
  }

  // Warm breath melts while held; a click scatters a gust of fresh nuclei.
  if (u.zoom_config.w > 0.5 && all(u.zoom_config.yz >= vec2<f32>(0.0))) {
    let d = length((suv - mUv) * vec2<f32>(aspect, 1.0));
    if (d < 0.09 && rnd < smoothstep(0.09, 0.03, d) * 0.5) {
      state = vec4<f32>(0.0);
    }
  }
  let nr = min(u32(u.config.y), 50u);
  var subFront = 0.0;
  for (var i = 0u; i < nr; i++) {
    let rp = u.ripples[i];
    let age = t - rp.z;
    let cuv = vec2<f32>(rp.x, select(1.0 - rp.y, rp.y, hasSource));
    let d = length((suv - cuv) * vec2<f32>(aspect, 1.0));
    // Idea 3: sublimation ring. Rime frozen before the click turns straight
    // to vapour as the front passes (A.w keeps the time for the mist); the
    // click's own gust nuclei are stamped after rp.z, so they survive and
    // regrow the cleared patch.
    if (rp.z > 0.0 && age >= 0.0 && age < 0.45) {
      let ringR = 0.16 * sqrt(age / 0.45);
      let band = smoothstep(ringR - 0.03, ringR - 0.005, d) * smoothstep(ringR + 0.012, ringR, d);
      subFront = max(subFront, band * (1.0 - age / 0.45));
      if (state.x > 0.5 && state.w < rp.z && d < ringR && d > ringR - 0.03) {
        state = vec4<f32>(0.0, 0.0, 0.0, t);
      }
    }
    if (rp.z > 0.0 && age >= 0.0 && age < 0.15 && state.x < 0.5) {
      if (d < 0.12 && hash12(pix * 0.73 + rp.z) < 0.012) {
        let dir = normalize((suv - cuv) * res + wind * 2.0);
        state = vec4<f32>(1.0, atan2(dir.y, dir.x), needleLen * 0.8, t);
      }
    }
  }
  textureStore(dataTextureA, coord, state);

  // ── Shading ────────────────────────────────────────────────────────
  // Gather ice in a 3x3 so needles read as crisp lines with a soft rim.
  var iceN = 0.0;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      iceN += textureLoad(dataTextureC, clamp(coord + vec2<i32>(dx, dy), vec2<i32>(0), maxC), 0).x;
    }
  }
  let ice = state.x;
  let age = t - state.w;
  let nd = vec2<f32>(cos(state.y), sin(state.y));
  // Needle facets catch the moon on one side.
  let facet = 0.5 + 0.5 * dot(nd, normalize(vec2<f32>(0.6, 0.8 * ySign)));
  let silver = mix(vec3<f32>(0.62, 0.7, 0.86), vec3<f32>(1.0, 1.0, 1.05), facet);
  let fresh = exp(-max(age, 0.0) * 1.5);
  let tipGlint = step(state.z, 1.5) * ice * (0.5 + 0.5 * sin(t * 3.0 + hash12(pix) * 40.0));
  var col = base * (1.0 - 0.12 * min(iceN / 9.0 * 3.0, 1.0));
  col += vec3<f32>(0.55, 0.62, 0.78) * smoothstep(0.0, 4.0, iceN) * (1.0 - ice) * 0.18;
  col = mix(col, silver * (0.9 + 0.35 * fresh), ice * 0.92);
  col += vec3<f32>(1.2, 1.25, 1.4) * tipGlint * (0.6 + treble * 0.6);

  // Idea 2: prismatic backlight scatter. Each needle is a little hexagonal
  // prism; in front of a bright area it disperses that light by its angle to
  // the light (min deviation ≈ 22°), so the spectrum rides the needle angle.
  // Backlight is the local picture luma (or the fallback moon), so needles
  // over dark areas stay silver.
  let moonP = vec2<f32>(0.78 * aspect, 0.82);
  let pDraw = vec2<f32>(suv.x * aspect, select(suv.y, 1.0 - suv.y, hasSource));
  var toLightD = moonP - pDraw;
  var backlit = exp(-length(toLightD) * 5.0) * 1.3;
  if (hasSource) {
    toLightD = vec2<f32>(0.0, 1.0);
    backlit = smoothstep(0.3, 0.75, lsum / 9.0);
  }
  let toLight = vec2<f32>(toLightD.x, toLightD.y * ySign) / max(length(toLightD), 1e-4);
  let devi = abs(dot(nd, vec2<f32>(-toLight.y, toLight.x)));       // sin of the needle's tilt to the light
  let spec = clamp(abs(vec3<f32>(devi * 3.0 - 1.4, devi * 3.0 - 2.0, devi * 3.0 - 2.6)), vec3<f32>(0.0), vec3<f32>(1.0));
  let prism = (vec3<f32>(1.0) - spec) * smoothstep(0.2, 0.6, devi);
  let prismW = ice * clamp(backlit, 0.0, 1.0) * smoothstep(0.2, 0.6, devi) * (0.6 + 0.3 * fresh);
  col = mix(col, prism * 1.5 + vec3<f32>(0.08), prismW);

  // Idea 3 (shading): glittering sublimation mist on cleared pixels and a
  // bright vapour front on the expanding ring.
  let subAge = select(9.0, t - state.w, state.x < 0.5 && state.w > 0.0);
  let mist = exp(-max(subAge, 0.0) / 0.5) * step(subAge, 1.5);
  let glit = step(0.93, hash12(pix * 0.61 + vec2<f32>(floor(t * 12.0)))) * mist;
  col += vec3<f32>(0.7, 0.8, 1.0) * (mist * 0.22 + glit * 1.2);
  col += vec3<f32>(0.75, 0.85, 1.0) * subFront * 0.5;
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));

  let outRgb = acesToneMap(col * 1.05);
  let alpha = select(1.0, clamp(max(ice, luma(base) * 1.4), 0.0, 1.0), hasSource);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(mix(0.6, 0.35, ice), 0.0, 0.0, 0.0));
}
