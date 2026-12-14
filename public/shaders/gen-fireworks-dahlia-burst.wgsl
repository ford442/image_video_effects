// ═══════════════════════════════════════════════════════════════════
//  Dahlia Burst
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-12
//  Upgraded: 2026-10-10, 2026-10-25, 2026-12-14
//  Ideas: even-row imbrication (half-petal offset); midrib along each petal dir; involute curl as rows age; pistil disk inside the first row; tip notch; falling pollen; sepal collar; petal vein pair
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const GRAVITY: f32 = 0.85;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x*(2.51*x+0.03))/(x*(2.43*x+0.59)+0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn hash1(n: f32) -> f32 { return fract(sin(n*127.1)*43758.5453); }
fn hash2(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx)*0.1031); p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y)*p3.z);
}
fn softGlow(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = length(uv - c);
  return (exp(-d*d/(r*r*0.45)) + 0.3*exp(-d/(r*2.8)))*i;
}
fn hexBokeh(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = uv - c;
  let q = vec2<f32>(d.x*1.2 + d.y*0.6, d.y);
  return softGlow(uv, c, r, i)*(0.7 + 0.3*smoothstep(r*0.5, r*1.5, length(q)));
}
fn sparkPos(o: vec2<f32>, v: vec2<f32>, age: f32, g: f32) -> vec2<f32> {
  return o + v*age - vec2<f32>(0.0, g)*age*age*0.5;
}
fn starField(uv: vec2<f32>) -> vec3<f32> {
  return vec3<f32>(0.8, 0.9, 1.0)*step(0.992, hash2(floor(uv*160.0)))*0.35;
}
fn palette(t: f32) -> vec3<f32> {
  let h = fract(t);
  return clamp(vec3<f32>(abs(h*6.0-3.0)-1.0, abs(h*6.0-2.0)-1.0, abs(h*6.0-4.0)-1.0), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Dahlia petal color: warm core → magenta/coral petals → gold tips
fn dahliaColor(petalT: f32, row: f32, seed: f32) -> vec3<f32> {
  let core = vec3<f32>(1.0, 0.95, 0.88);
  let inner = vec3<f32>(1.0, 0.35, 0.45);
  let outer = vec3<f32>(0.95, 0.55, 0.15);
  let tip = vec3<f32>(1.0, 0.82, 0.35);
  let hue = fract(seed * 1.7 + row * 0.15);
  let mid = mix(inner, outer, hue);
  let edge = mix(mid, tip, petalT);
  return mix(core, edge, smoothstep(0.0, 1.0, petalT));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(pixel) - res*0.5) / min(res.x, res.y);
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let mouseUV = (u.zoom_config.yz - vec2<f32>(0.5)) * res / min(res.x, res.y);

  let petalCount = mix(12.0, 36.0, u.zoom_params.x);
  let diskSize = mix(0.25, 0.75, u.zoom_params.y);
  let petalRows = mix(1.0, 4.0, u.zoom_params.z);
  let hueCycle = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
  var col = vec3<f32>(0.01, 0.008, 0.024);
  col += starField(uv);
  col += camera * 0.04;

  for (var s: i32 = 0; s < 7; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 37.0 + 11.0);
    let cycle = 2.2 * (0.85 + seed * 0.35);
    // Repeat the opening 15s. Age is real time against a 0.68 launch clock, so an unwrapped
    // clock walks every shell past the 6.5s burn and the sky stays empty.
    let showTime = fract(time / 15.0) * 15.0;
    let birth = floor((showTime * 0.68 + seed * 1.4) / cycle) * cycle - seed * 1.4;
    let age = showTime - birth;
    if (age < 0.0 || age > 6.5) { continue; }

    let bx = (seed - 0.5) * 1.5;
    let by = -0.78;
    let bDelay = 1.1 + seed * 0.4;
    let bAge = max(0.0, age - bDelay);
    let energy = diskSize * (0.75 + bass * 0.55);
    if (energy < 0.01) { continue; }

    if (age < bDelay) {
      let y = mix(by, by + 1.15, (age / bDelay) * (age / bDelay));
      col += vec3<f32>(1.0, 0.88, 0.55) * softGlow(uv, vec2<f32>(bx, y), 0.009, energy * 2.0);
    }

    if (bAge > 0.0 && bAge < 5.8) {
      let center = vec2<f32>(bx, by + 1.2);
      let fade = smoothstep(5.2, 0.25, bAge);
      let rows = i32(petalRows + mids * 1.5);
      let petals = i32(petalCount + treble * 8.0);

      col += vec3<f32>(1.0) * exp(-bAge * 9.0) * energy * hexBokeh(uv, center, 0.06, 1.4);

      // Idea — pistil disk: short central florets, count from Petal Count.
      let florets = i32(clamp(petalCount * 0.45, 6.0, 18.0));
      for (var f = 0; f < florets; f = f + 1) {
        let ff = f32(f);
        let fa = ff / f32(florets) * TAU + seed * 2.0;
        let fr = energy * (0.035 + hash1(ff * 9.1 + seed) * 0.03);
        let pistilDisk = center + vec2<f32>(cos(fa), sin(fa)) * fr;
        let pistilCol = dahliaColor(0.12, 0.0, seed + ff * 0.02 + hueCycle);
        col += pistilCol * hexBokeh(uv, pistilDisk, 0.0032, fade * energy * 0.85);
      }

      // ── Idea: falling pollen ──
      // Gold grains leave the pistil and drop under the same gravity as the petal tips.
      for (var g = 0; g < 5; g = g + 1) {
        let gf = f32(g);
        let gseed = hash1(si * 13.0 + gf * 3.1);
        let gAng = gseed * TAU;
        let grainOrigin = center + vec2<f32>(cos(gAng), sin(gAng)) * energy * 0.045;
        let grain = sparkPos(grainOrigin, vec2<f32>(cos(gAng), sin(gAng)) * 0.025, max(0.0, bAge - 0.35) * 0.4, GRAVITY * 0.16);
        col += vec3<f32>(1.0, 0.88, 0.4) * hexBokeh(uv, grain, 0.0024, fade * energy * 0.45);
      }

      // Sepal collar — a darker, shorter calyx under the first petal row.
      for (var q = 0; q < 8; q = q + 1) {
        let qf = f32(q);
        let qa = qf / 8.0 * TAU + seed * 1.3;
        let sepal = center + vec2<f32>(cos(qa), sin(qa)) * energy * 0.11 + vec2<f32>(0.0, -0.02);
        col += vec3<f32>(0.34, 0.24, 0.08) * hexBokeh(uv, sepal, 0.009, fade * energy * 0.85);
      }

      for (var row = 0; row < rows; row = row + 1) {
        let rf = f32(row);
        let rowDelay = rf * 0.08 * (1.0 + mids * 0.2);
        let rowAge = max(0.0, bAge - rowDelay);
        if (rowAge <= 0.0) { continue; }
        let rowRadius = energy * (0.15 + rf * 0.12) * rowAge;
        let rowFade = fade * exp(-rowAge * (1.2 + rf * 0.3));

        for (var p = 0; p < petals; p = p + 1) {
          let pf = f32(p);
          let ps = hash1(si * 71.0 + rf * 19.0 + pf * 2.9);
          // Imbrication: even rows rotate by half a petal so rows nest.
          let imb = select(0.0, TAU * 0.5 / max(f32(petals), 1.0), (row % 2) == 1);
          let ang = pf / f32(petals) * TAU + seed * 0.3 + rf * 0.15 + imb;
          let petalWidth = 0.25 + ps * 0.2;
          let dir = vec2<f32>(cos(ang), sin(ang));
          let perp = vec2<f32>(-dir.y, dir.x);

          // Flat disk petal: elongate along radial direction
          let along = rowRadius * (0.6 + ps * 0.4);
          let across = petalWidth * 0.04 * energy;
          // Idea — involute curl: the tip hooks sideways as the row ages, then falls.
          let involuteCurl = smoothstep(0.3, 2.2, rowAge) * (0.22 + rf * 0.06);
          let hook = perp * sin(pf * 0.7 + rowAge) * along * involuteCurl;
          let petalCenter = center + dir * along * 0.5 + hook * 0.35;
          let tipPos = center + dir * along + perp * across * (ps - 0.5) + hook;
          let fallPos = sparkPos(tipPos, dir * 0.08 + vec2<f32>(0.0, -0.05), rowAge * 0.5, GRAVITY * 0.3);

          let petalT = along / max(energy * 0.7, 0.01);
          let pc = dahliaColor(petalT, rf, seed + ps + hueCycle);
          let glowR = 0.004 + ps * 0.003 + rf * 0.001;
          // ── Idea: tip notch ──
          // Two lobes along the petal perpendicular, center tip slightly reduced: a laciniated dahlia tip.
          let notch = smoothstep(0.35, 1.8, rowAge);
          col += pc * hexBokeh(uv, fallPos, glowR, rowFade * energy * (0.8 + treble * 0.3) * (1.0 - notch * 0.28));
          col += pc * hexBokeh(uv, fallPos + perp * glowR * 2.6, glowR * 0.62, rowFade * energy * 0.42 * notch);
          col += pc * hexBokeh(uv, fallPos - perp * glowR * 2.6, glowR * 0.62, rowFade * energy * 0.42 * notch);
          col += pc * 0.4 * hexBokeh(uv, petalCenter, glowR * 1.5, rowFade * energy * 0.5);
          // Midrib — thin bright line along this petal's dir.
          let rib1 = center + dir * along * 0.32;
          let rib2 = center + dir * along * 0.68;
          let ribCol = mix(pc, vec3<f32>(1.0, 0.96, 0.88), 0.55);
          col += ribCol * hexBokeh(uv, rib1, glowR * 0.42, rowFade * energy * 0.55);
          col += ribCol * hexBokeh(uv, rib2, glowR * 0.38, rowFade * energy * 0.4);
          // Vein pair — two thin lines flanking the midrib on the first row.
          if (row == 0) {
            let veinOff = perp * 0.016;
            let veinI = rowFade * energy * 0.5;
            col += pc * softGlow(uv, rib1 + veinOff, 0.0032, veinI);
            col += pc * softGlow(uv, rib1 - veinOff, 0.0032, veinI);
            col += pc * softGlow(uv, rib2 + veinOff, 0.0028, veinI * 0.85);
            col += pc * softGlow(uv, rib2 - veinOff, 0.0028, veinI * 0.85);
          }
        }
      }
    }
  }

  // Mouse dahlia — flat disk burst at cursor
  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time * 0.9) * 3.5;
    if (mAge > 0.5) {
      let mb = mAge - 0.5;
      let mFade = smoothstep(2.8, 0.1, mb);
      let mPetals = i32(petalCount * 0.8);
      for (var p = 0; p < mPetals; p = p + 1) {
        let ang = f32(p) / f32(mPetals) * TAU;
        let dir = vec2<f32>(cos(ang), sin(ang));
        let tip = mouseUV + dir * diskSize * mb * 0.35;
        let fall = sparkPos(tip, dir * 0.06, mb * 0.4, GRAVITY * 0.25);
        let pc = dahliaColor(mb * 0.5, 0.0, hueCycle + f32(p) * 0.05);
        col += pc * hexBokeh(uv, fall, 0.005, mFade * diskSize);
      }
    }
  }

  col = mix(prev * 0.91, col, 0.33);
  col = acesToneMap(col * 1.12);

  let alpha = clamp(length(col) * 1.2 + 0.1, 0.12, 0.97);
  let depth = clamp((alpha - 0.12) / 0.85, 0.0, 1.0) * 0.85;
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
