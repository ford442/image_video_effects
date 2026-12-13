// ═══════════════════════════════════════════════════════════════════════════════
//  gen-ritual-sand-mandala
//
//  Category: generative
//  Created: 2026-12-13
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

  if (cleared || r > 0.62) {
    dep = vec4<f32>(0.0);
  } else if (hit > 0.2 && buildAmt > 0.0) {
    let add = 0.18 * hit;
    dep = vec4<f32>(mix(prev.rgb, hue, clamp(add + (1.0 - prev.a) * 0.5, 0.0, 1.0)), min(prev.a + add, 1.0));
  }

  var cloth = mix(vec3<f32>(0.05, 0.035, 0.06), vec3<f32>(0.09, 0.05, 0.045), smoothstep(0.0, 0.7, r));
  cloth *= 0.92 + 0.08 * sin(p.x * 140.0) * sin(p.y * 130.0);
  var col = mix(cloth, dep.rgb, clamp(dep.a, 0.0, 1.0));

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
