// ═══════════════════════════════════════════════════════════════════════════════
//  gen-ritual-sand-mandala
//
//  Category: generative
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  Ideas: gold-leaf facet glints on the treble; chak-pur rasp of loose
//         grains from the held stylus (bass rasps harder); a click taps
//         the board and a ring leaves every folded image of the tap
//
//  A sand mandala is poured grain by grain into dataTextureA, held, then a
//  brush sweeps the circle and the store goes empty for the next pouring.
//  Radial symmetry is applied in folded coordinates, so every sector receives
//  the same grains. With a picture bound, Palette tints those grains from it.
//  With none, Palette fades the five ritual colours toward candle gold.
//
//  A packing (pre-ACES): rgb sand colour, a coverage. The sweep reads that
//  store. Display is tone-mapped only on writeTexture.
//  The pour clock is time / 14s plus a bounded slider offset.
//  The rasp grains go into the same store. Glints and tap rings are display only.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  let h = q.x * (q.y + 33.33) + q.y * (q.x + 33.33);
  return fract(h);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sandHue(ring: f32, h: f32) -> vec3<f32> {
  let i = i32(ring) % 5;
  var base = vec3<f32>(0.93, 0.9, 0.84);
  if (i == 1) { base = vec3<f32>(0.95, 0.7, 0.18); }
  else if (i == 2) { base = vec3<f32>(0.78, 0.1, 0.08); }
  else if (i == 3) { base = vec3<f32>(0.1, 0.42, 0.26); }
  else if (i == 4) { base = vec3<f32>(0.16, 0.24, 0.72); }
  return base * (0.82 + 0.22 * h);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;

  let symmetry = u.zoom_params.x;
  let build = u.zoom_params.y;
  let grain = u.zoom_params.z;
  let palette = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;

  let down = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;
  var center = vec2<f32>(0.5);
  if (down) { center = vec2<f32>(mouse.x, 1.0 - mouse.y); }
  let p = (suv - center) * vec2<f32>(aspect, 1.0);
  let r = length(p);
  let ang = atan2(p.y, p.x);

  let nfold = max(floor(mix(4.0, 12.0, clamp(symmetry, 0.0, 1.0)) + 0.5), 3.0);
  let sector = 6.2831853 / nfold;
  let fang = abs(fract(ang / sector + 0.5) - 0.5) * sector;

  let phase = fract(t / 14.0 + (build - 0.5) * 0.33);
  let buildAmt = smoothstep(0.0, 0.62, phase);
  let sweeping = phase > 0.78;
  let sweepT = clamp((phase - 0.78) / 0.22, 0.0, 1.0);
  let rel = fract((ang + 3.14159265) / 6.2831853);
  let cleared = sweeping && rel < sweepT;

  let prev = textureLoad(dataTextureC, coord, 0);
  var dep = prev;

  let accept = mix(0.22, 0.92, clamp(grain, 0.0, 1.0));
  var hit = 0.0;
  var hue = vec3<f32>(0.9, 0.62, 0.22);
  for (var ringOff = -1; ringOff <= 1; ringOff++) {
    let ring = floor(r * 16.0) + f32(ringOff);
    if (ring >= 0.0 && ring <= 8.0) {
      let grains = max(floor(nfold * (0.55 + ring * 0.22)), 4.0);
      let half = sector * 0.5;
      let ga = floor(clamp(fang / max(half, 1e-4), 0.0, 0.999) * grains);
      let h = hash21(vec2<f32>(ring * 3.1 + 1.7, ga * 5.3 + nfold));
      let gate = step(h, buildAmt * accept);
      let ringR = (ring + 0.5) / 16.0;
      let grainAng = (ga + 0.5) / grains * half;
      let gp = vec2<f32>(cos(grainAng), sin(grainAng)) * ringR;
      let fp = vec2<f32>(cos(fang), sin(fang)) * r;
      let gd = length(fp - gp);
      let rad = 0.011 + 0.004 * (1.0 - ring / 9.0);
      let near = smoothstep(rad, rad * 0.35, gd) * gate;
      if (near > hit) {
        hit = near;
        hue = sandHue(ring, h);
      }
    }
  }

  if (hasSource) {
    let src = textureSampleLevel(readTexture, u_sampler, clamp(suv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    hue = mix(hue, src, palette);
  } else {
    hue = mix(hue, vec3<f32>(0.92, 0.58, 0.2), palette);
  }

  // Chak-pur rasp: while the stylus is held, fine loose grains leave it and land
  // between the lattice grains of every folded sector, thinner further out.
  // The gate re-rolls, but a grain that lands stays in the store until the sweep.
  let fpix = vec2<f32>(cos(fang), sin(fang)) * r;
  let dustCell = floor(fpix * 110.0);
  let dh = hash21(dustCell + vec2<f32>(3.7, 9.1));
  let dustPos = (dustCell + 0.5 + (vec2<f32>(hash21(dustCell + 1.3), hash21(dustCell + 7.9)) - 0.5) * 0.5) / 110.0;
  let dustDot = smoothstep(0.004, 0.0015, length(fpix - dustPos));
  let raspRate = (0.05 + 0.14 * clamp(bass, 0.0, 1.0)) * exp(-r * 4.0);
  let raspGate = step(hash21(dustCell + floor(t * 20.0) * vec2<f32>(1.7, 2.3)), raspRate);
  let rasp = select(0.0, dustDot * raspGate * step(0.4, dh), down && !sweeping);
  var dustHue = sandHue(floor(r * 16.0), dh);
  if (hasSource) {
    let dsrc = textureSampleLevel(readTexture, u_sampler, clamp(suv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    dustHue = mix(dustHue, dsrc, palette);
  } else {
    dustHue = mix(dustHue, vec3<f32>(0.92, 0.58, 0.2), palette);
  }

  if (cleared || r > 0.62) {
    dep = vec4<f32>(0.0);
  } else if (hit > 0.2 && buildAmt > 0.0) {
    let add = 0.18 * hit;
    dep = vec4<f32>(mix(prev.rgb, hue, clamp(add + (1.0 - prev.a) * 0.5, 0.0, 1.0)), min(prev.a + add, 1.0));
  } else if (rasp > 0.2) {
    let add = 0.3 * rasp;
    dep = vec4<f32>(mix(prev.rgb, dustHue, clamp(add + (1.0 - prev.a) * 0.5, 0.0, 1.0)), min(prev.a + add, 1.0));
  }

  // Tap ripple: a click taps the board. The tap is folded like the grains, so a
  // ring leaves every mirrored image of it. Last three clicks only.
  var tap = 0.0;
  let nRip = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(nRip, 3u); k++) {
    let rp = u.ripples[nRip - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 2.5) { continue; }
    let cp = (vec2<f32>(rp.x, 1.0 - rp.y) - center) * vec2<f32>(aspect, 1.0);
    let cr = length(cp);
    var cf = 0.0;
    if (cr > 1e-4) { cf = abs(fract(atan2(cp.y, cp.x) / sector + 0.5) - 0.5) * sector; }
    let cd = length(fpix - vec2<f32>(cos(cf), sin(cf)) * cr);
    let reach = age * 0.28;
    let x1 = (cd - reach) / 0.018;
    let x2 = (cd - reach * 0.6) / 0.014;
    tap = max(tap, (exp(-x1 * x1) + 0.5 * exp(-x2 * x2)) * exp(-age * 1.3) * smoothstep(0.0, 0.06, age));
  }
  // Under a ring the grains hop outward: the display reads the store a little inward.
  var shown = dep;
  if (tap > 0.002 && r > 1e-4) {
    let hop = vec2<i32>(round(p / r * tap * 3.0 * dimsF.y / 360.0));
    let hc = clamp(coord - hop, vec2<i32>(0), dimsI - vec2<i32>(1));
    shown = mix(dep, textureLoad(dataTextureC, hc, 0), clamp(tap * 1.5, 0.0, 1.0));
  }

  var cloth = mix(vec3<f32>(0.05, 0.035, 0.06), vec3<f32>(0.09, 0.05, 0.045), smoothstep(0.0, 0.7, r));
  cloth *= 0.92 + 0.08 * sin(p.x * 140.0) * sin(p.y * 130.0);
  var col = mix(cloth, shown.rgb, clamp(shown.a, 0.0, 1.0));
  col += vec3<f32>(1.0, 0.85, 0.6) * tap * (0.18 + 0.9 * shown.a);

  // Gold-leaf glints: each grain has small facets, and a facet flashes when the
  // slowly turning candle direction lines up with it. Treble sets how many do.
  let facetCell = floor(p * 220.0);
  let fh = hash21(facetCell + vec2<f32>(11.3, 5.9));
  let align = pow(max(cos(fh * 6.2831853 - t * 0.35 + r * 9.0), 0.0), 24.0);
  let gilt = clamp((shown.r - shown.b) * 1.6, 0.0, 1.0);
  let leafCol = mix(vec3<f32>(0.95, 0.97, 1.0), vec3<f32>(1.6, 1.15, 0.4), gilt);
  let facetOn = step(1.0 - 0.6 * treble, hash21(facetCell + vec2<f32>(2.2, 8.4)));
  col += leafCol * align * facetOn * clamp(shown.a, 0.0, 1.0) * treble * 2.2;

  let front = abs(rel - sweepT);
  let brush = select(0.0, exp(-front * front * 900.0), sweeping);
  col += vec3<f32>(1.15, 0.82, 0.45) * brush * (0.65 + bass * 0.7);

  // A few grains still in the air while the mandala is pouring.
  let fall = fract(fang * 4.0 - t * 0.12 + r * 3.0);
  let pour = select(1.0, 0.0, sweeping);
  let airborne = pour * buildAmt * step(0.82, hash21(floor(p * 48.0))) * smoothstep(0.15, 0.0, abs(fall - 0.5));
  col += hue * airborne * 0.45;

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(8.0));
  let luma = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(0.18 + 0.82 * max(dep.a, brush), 0.0, 1.0) * clamp(0.55 + luma, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(0.3 + 0.5 * dep.a, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, dep);
}
