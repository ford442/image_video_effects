// ═══════════════════════════════════════════════════════════════════
//  Smoke Bloom Fireworks
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-05
//  Upgraded: 2026-12-14 (prev 2026-10-27)
//  Ideas: rising-shell smoke columns; smoke-scattered bloom
//  Retained: buoyancy; burst-lit smoke; vortex-ring cap; smoke extinction;
//            entrainment billows; flash-facing smoke silver lining
//  Rescues: stars grow out from the burst instead of popping to full size
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.141592653589793;
const TAU: f32 = 6.283185307179586;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash1(n: f32) -> f32 { return fract(sin(n * 127.1) * 43758.5453123); }
fn hash2(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(i), hash2(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash2(i + vec2<f32>(0.0, 1.0)), hash2(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var v = 0.0; var a = 0.5; var f = 1.0;
  for (var i = 0; i < oct; i = i + 1) { v += a * vnoise(p * f); f *= 2.02; a *= 0.5; }
  return v;
}

fn softGlow(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = length(uv - c);
  return (exp(-d * d / (r * r * 0.5)) + 0.3 * exp(-d / (r * 3.0))) * i;
}

// Rescue: HEAD placed a star at o + v * exp(-drag t), so every star sat at full radius on the
// first frame of the burst and then shrank back toward the centre. Stars now travel out and
// slow down (the same final radius |v|), while gravity pulls them down as before.
fn sparkPos(o: vec2<f32>, v: vec2<f32>, age: f32, g: f32, drag: f32) -> vec2<f32> {
  let t = age;
  let reach = 1.0 - exp(-(2.6 + drag * 4.0) * t);
  return o + vec2<f32>(v.x * reach, v.y * reach - g * t * t * 0.5);
}

fn shellColor(hue: f32, hot: f32) -> vec3<f32> {
  let gold = vec3<f32>(1.0, 0.82, 0.3);
  let crimson = vec3<f32>(1.0, 0.22, 0.15);
  let violet = vec3<f32>(0.55, 0.35, 1.0);
  let cyan = vec3<f32>(0.2, 0.9, 0.95);
  var col = mix(gold, crimson, smoothstep(0.0, 0.33, hue));
  col = mix(col, violet, smoothstep(0.33, 0.66, hue));
  col = mix(col, cyan, smoothstep(0.66, 1.0, hue));
  return mix(col, vec3<f32>(1.0, 0.97, 0.92), hot);
}

fn smokePuff(uv: vec2<f32>, center: vec2<f32>, age: f32, density: f32, time: f32) -> f32 {
  let q = (uv - center) * 6.0;
  let roll = vec2<f32>(sin(q.y * 2.3 - age * 0.9), cos(q.x * 2.1 + age * 0.7));
  let entrainment = vnoise(q * 1.7 + roll * 0.4 + vec2<f32>(0.0, -age * 0.3));
  let n = fbm(q + roll * smoothstep(0.0, 1.2, age) * 0.24 + vec2<f32>(time * 0.015, age * 0.08), 3)
    * (0.7 + entrainment * 0.6);
  let d = length(uv - center);
  return n * exp(-d * d * 1.8) * density;
}

fn smokeLining(uv: vec2<f32>, center: vec2<f32>, age: f32, density: f32, time: f32, body: f32) -> f32 {
  let towardFlash = vec2<f32>(0.0, -0.035);
  let neighbor = smokePuff(uv + towardFlash, center, age, density, time);
  return max(body - neighbor, 0.0) * 5.0 * exp(-body * 1.5);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);
  let time = u.config.x;
  let uv01 = (vec2<f32>(pixel) + 0.5) / res;

  let mouseDown = u.zoom_config.w;
  let mouseUV = (u.zoom_config.yz - vec2<f32>(0.5)) * res / min(res.x, res.y);

  let smokeDensity = mix(0.25, 1.1, u.zoom_params.x);
  let bloomStrength = mix(0.15, 0.75, u.zoom_params.y);
  let energy = mix(0.45, 1.5, u.zoom_params.z);
  let trailDecay = mix(0.9, 0.97, u.zoom_params.w);

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv01, 0.0).r;
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;

  var col = vec3<f32>(0.01, 0.008, 0.024);
  let star = step(0.993, hash2(floor(uv * 140.0))) * (0.5 + 0.5 * sin(time * 4.5 + hash2(uv * 55.0) * 20.0));
  col += vec3<f32>(0.8, 0.85, 1.0) * star * 0.6;

  // Smoke at this pixel this frame, gathered for the scattering bloom (idea 6).
  var smokeHere = 0.0;

  // ── Mortar shells with smoke and bloom ──
  let numShells = 6;
  for (var s: i32 = 0; s < numShells; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 29.0 + 3.0);
    let seed2 = hash1(si * 47.0 + 9.0);

    let cycle = 7.5 + 2.3 * (0.8 + seed * 0.5);
    let age = fract(time / cycle + seed) * cycle;
    if (age < 0.0 || age > 7.5) { continue; }

    let baseX = (seed - 0.5) * 1.65;
    let baseY = -0.78;
    let burstDelay = 1.2 + seed * 0.6;
    let burstAge = max(0.0, age - burstDelay);
    let shellEnergy = energy * (0.75 + bass * 0.7);
    let hue = fract(seed * 1.5 + time * 0.012);

    if (age < burstDelay) {
      let t = age / burstDelay;
      let y = mix(baseY, baseY + 1.28, t * t);
      col += vec3<f32>(1.0, 0.9, 0.6) * softGlow(uv, vec2<f32>(baseX, y), 0.009, shellEnergy * 2.1);
    }

    // Idea 5 — rising-shell smoke column: the mortar's fuse smokes on the way up, leaving a thin
    // column that thickens, sways and thins out after the shell has passed each height. The
    // burst flash lights its top from above; the climbing shell lights the fresh smoke under it.
    let colTop = baseY + 1.28;
    if (uv.y > baseY && uv.y < colTop && age < burstDelay + 4.5) {
      let passT = burstDelay * sqrt(max(uv.y - baseY, 0.0) / 1.28);
      let passAge = age - passT;
      if (passAge > 0.0) {
        let width = 0.005 + passAge * 0.014;
        let sway = sin(uv.y * 7.0 + seed * TAU + time * 0.35) * passAge * 0.018
          + (vnoise(vec2<f32>(uv.y * 14.0, seed * 9.0 + passAge * 0.6)) - 0.5) * width * 1.4;
        let dx = uv.x - baseX - sway;
        let column = exp(-dx * dx / (width * width)) * sqrt(0.005 / width) * exp(-passAge * 0.55)
          * smokeDensity * (0.7 + 0.3 * vnoise(vec2<f32>(dx * 60.0, uv.y * 30.0 - passAge)));
        smokeHere += column * 0.6;
        let headY = select(colTop, baseY + 1.28 * (age / burstDelay) * (age / burstDelay), age < burstDelay);
        let fuseLit = exp(-max(headY - uv.y, 0.0) * 9.0) * select(0.0, 1.0, age < burstDelay);
        let burstLit = exp(-max(age - burstDelay, 0.0) * 8.0) * select(0.0, 1.0, age >= burstDelay)
          * exp(-(colTop - uv.y) * 4.0);
        col += vec3<f32>(0.16, 0.15, 0.19) * column * (0.6 + bass * 0.25) * shellEnergy;
        col += vec3<f32>(1.0, 0.78, 0.45) * column * fuseLit * 0.9 * shellEnergy;
        col += shellColor(hue, 0.6) * column * burstLit * 1.2 * shellEnergy;
      }
    }

    if (burstAge > 0.0 && burstAge < 5.8) {
      let center = vec2<f32>(baseX, baseY + 1.28);
      let fade = smoothstep(5.2, 0.3, burstAge);

      // Core flash + smoke puff at center
      let flashLit = exp(-burstAge * 8.0);
      col += vec3<f32>(1.0, 0.96, 0.85) * exp(-burstAge * 9.0) * shellEnergy * 2.2 * softGlow(uv, center, 0.07, 1.0);
      // Idea 1 — buoyancy: puff lifts while sparks fall
      let puffCenter = center + vec2<f32>(0.0, burstAge * 0.12);
      let puffBody = smokePuff(uv, puffCenter, burstAge, smokeDensity * (0.6 + bass * 0.4), time);
      let lining = smokeLining(uv, puffCenter, burstAge, smokeDensity * (0.6 + bass * 0.4), time, puffBody);
      // Idea 3 — vortex-ring cap: the rising puff hollows into a side-on smoke torus
      let vortexRing = smoothstep(0.6, 3.0, burstAge);
      let torusR = 0.04 + burstAge * 0.035;
      let torusD = length((uv - puffCenter) * vec2<f32>(1.0, 1.9)) - torusR;
      let torus = exp(-torusD * torusD * 220.0);
      let smoke = puffBody * mix(1.0, 0.2 + 1.7 * torus, vortexRing);
      smokeHere += smoke * fade;
      // Idea 2 — burst-lit smoke: puff brightness from the local flash
      col += vec3<f32>(0.12, 0.1, 0.14) * smoke * fade * shellEnergy * (0.35 + flashLit * 1.45);
      col += shellColor(hue, 0.6) * lining * fade * shellEnergy * (0.18 + flashLit * 1.5);
      // Idea 4 — smoke extinction: this shell's sparks dim and redden through its puff
      let extinction = exp(-smoke * 2.6 * fade);
      let extinctTint = mix(vec3<f32>(1.0, 0.62, 0.45), vec3<f32>(1.0), extinction) * extinction;

      // Primary sparks
      let nSparks = i32(28.0 + energy * 42.0 + mids * 12.0);
      for (var j: i32 = 0; j < nSparks; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si * 71.0 + jf * 4.1);
        let js2 = hash1(si * 17.0 + jf * 6.3);
        let ang = (jf / f32(nSparks)) * TAU + (js - 0.5) * 0.7;
        let spd = (0.5 + js2 * 0.6) * shellEnergy;
        let vel = vec2<f32>(cos(ang), sin(ang)) * spd;
        let sp = sparkPos(center, vel, burstAge, 1.0, 0.2);
        let sz = 0.006 + js * 0.004;
        let g = softGlow(uv, sp, sz, fade * shellEnergy * 1.5);
        col += shellColor(hue + js * 0.25, smoothstep(0.5, 0.0, burstAge * 0.2)) * g * extinctTint;

        // Trail smoke behind bright sparks
        if (js2 > 0.65) {
          let trailPuff = sp + vec2<f32>(0.0, burstAge * 0.08);
          let trailSmoke = smokePuff(uv, trailPuff, burstAge + js, smokeDensity * 0.6, time);
          smokeHere += trailSmoke * fade * 0.5;
          col += vec3<f32>(0.08, 0.07, 0.1) * trailSmoke * fade * shellEnergy * 0.7 * (0.4 + flashLit);
        }
      }

      // Secondary bloom ring (mids-driven)
      let secondaries = i32(1.0 + mids * 3.5);
      for (var sec: i32 = 0; sec < secondaries; sec = sec + 1) {
        let sf = f32(sec);
        let secDelay = 0.25 + sf * 0.18;
        let secAge = max(0.0, burstAge - secDelay);
        if (secAge <= 0.0 || secAge > 3.5) { continue; }
        let secCenter = center + vec2<f32>(cos(sf * 2.0), sin(sf * 1.7)) * 0.08 * shellEnergy;
        let secN = i32(20.0 + energy * 24.0);
        for (var k: i32 = 0; k < secN; k = k + 1) {
          let kf = f32(k);
          let ks = hash1(si * 37.0 + sf * 11.0 + kf * 3.0);
          let ang = (kf / f32(secN)) * TAU + ks;
          let vel = vec2<f32>(cos(ang), sin(ang)) * (0.35 + ks * 0.35) * shellEnergy;
          let sp = sparkPos(secCenter, vel, secAge, 0.9, 0.28);
          let g = softGlow(uv, sp, 0.005, smoothstep(3.2, 0.2, secAge) * shellEnergy);
          col += shellColor(hue + ks * 0.3 + sf * 0.1, 0.3) * g * extinctTint;
        }
      }

      // Treble micro-sparkle
      let microN = i32(6.0 + treble * 16.0);
      for (var m: i32 = 0; m < microN; m = m + 1) {
        let mf = f32(m);
        let ms = hash1(si * 53.0 + mf * 7.0);
        let mAng = ms * TAU;
        let mVel = vec2<f32>(cos(mAng), sin(mAng)) * (0.3 + ms * 0.4);
        let mPos = sparkPos(center, mVel, burstAge * 0.7, 0.7, 0.3);
        col += vec3<f32>(0.9, 0.95, 1.0) * softGlow(uv, mPos, 0.003, fade * treble * 0.85);
      }
    }
  }

  // ── Mouse smoky peony ──
  if (mouseDown > 0.5) {
    let mAge = fract(time * 0.8) * 4.0;
    if (mAge > 0.8 && mAge < 5.0) {
      let mbAge = mAge - 0.8;
      let mCenter = mouseUV + vec2<f32>(0.0, 0.1);
      let mEnergy = energy * (1.4 + bass);
      let mFade = smoothstep(4.5, 0.2, mbAge);

      col += vec3<f32>(1.0, 0.96, 0.85) * exp(-mbAge * 10.0) * mEnergy * 2.5 * softGlow(uv, mCenter, 0.08, 1.0);
      let mPuff = mCenter + vec2<f32>(0.0, mbAge * 0.12);
      let mSmoke = smokePuff(uv, mPuff, mbAge, smokeDensity, time);
      smokeHere += mSmoke * mFade;
      let mLining = smokeLining(uv, mPuff, mbAge, smokeDensity, time, mSmoke);
      col += vec3<f32>(0.1, 0.09, 0.12) * mSmoke * mFade * mEnergy * (0.35 + exp(-mbAge * 8.0) * 1.4);
      col += shellColor(fract(time * 0.02), 0.6) * mLining * mFade * mEnergy * (0.18 + exp(-mbAge * 8.0) * 1.5);

      let mSparks = i32(40.0 + energy * 50.0);
      let mHue = fract(time * 0.02 + u.zoom_params.w * 0.5);
      for (var k: i32 = 0; k < mSparks; k = k + 1) {
        let ks = hash1(f32(k) * 2.7 + 2.0);
        let ang = (f32(k) / f32(mSparks)) * TAU + (ks - 0.5) * 0.8;
        let vel = vec2<f32>(cos(ang), sin(ang)) * (0.6 + ks * 0.7) * mEnergy;
        let sp = sparkPos(mCenter, vel, mbAge, 1.0, 0.18);
        let g = softGlow(uv, sp, 0.0065, mFade * mEnergy);
        col += shellColor(fract(ks * 1.4 + mHue), 0.5) * g;
      }
    }
  }

  // ── Feedback light bloom from dataTextureC ──
  let maxCoord = vec2<i32>(i32(res.x) - 1, i32(res.y) - 1);
  let tightBloom = (
    textureLoad(dataTextureC, clamp(pixel + vec2<i32>(1, 0), vec2<i32>(0), maxCoord), 0).rgb +
    textureLoad(dataTextureC, clamp(pixel + vec2<i32>(-1, 0), vec2<i32>(0), maxCoord), 0).rgb +
    textureLoad(dataTextureC, clamp(pixel + vec2<i32>(0, 1), vec2<i32>(0), maxCoord), 0).rgb +
    textureLoad(dataTextureC, clamp(pixel + vec2<i32>(0, -1), vec2<i32>(0), maxCoord), 0).rgb +
    prev
  ) * 0.2;
  // Idea 6 — smoke-scattered bloom: light scatters in smoke, so where this pixel holds smoke the
  // halo reaches further (an eight-tap ring a few pixels out, rotated per pixel against banding)
  // and takes a warmer cast; in clear sky it stays the tight five-tap glow. Same total gain as
  // the tight bloom, so the feedback loop is no hotter than HEAD's.
  let scatter = clamp(smokeHere * 1.4, 0.0, 1.0);
  var bloom = tightBloom;
  if (scatter > 0.02) {
    let spread = 2.0 + scatter * 4.0;
    let rot = hash2(vec2<f32>(pixel)) * 0.785;
    var wide = vec3<f32>(0.0);
    for (var k = 0; k < 8; k = k + 1) {
      let a = f32(k) * 0.785 + rot;
      let off = vec2<i32>(round(vec2<f32>(cos(a), sin(a)) * spread));
      wide += textureLoad(dataTextureC, clamp(pixel + off, vec2<i32>(0), maxCoord), 0).rgb;
    }
    wide = wide * 0.125 * vec3<f32>(1.06, 1.0, 0.9);
    bloom = mix(tightBloom, wide, scatter * 0.6);
  }
  col += bloom * bloomStrength * (0.6 + bass * 0.4);

  // ── Temporal persistence ──
  let haze = fbm(uv * 2.0 + vec2<f32>(time * 0.01, -time * 0.012), 2) * 0.018;
  col = mix(prev * trailDecay + haze, col, 0.28);

  let vig = 1.0 - dot(uv * 0.7, uv * 0.7);
  col *= clamp(vig, 0.15, 1.0) * (0.7 + depth * 0.55);

  col = acesToneMap(col * 1.08);
  let alpha = clamp(length(col) * 1.1 + 0.13, 0.14, 0.96);

  let generatedDepth = clamp(dot(col, vec3<f32>(0.2126, 0.7152, 0.0722)) * 0.9 + smokeDensity * 0.04, 0.0, 1.0);
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(generatedDepth, 0.0, 0.0, 0.0));
}
