// ═══════════════════════════════════════════════════════════════════
//  Audio Symphony Fireworks
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-05
//  Upgraded: 2026-12-14 (prev 2026-10-27)
//  Ideas: spectral silhouette bursts; overtone pistil rings
//  Retained: onset primary; band-tinted stars; energy/centroid latch; wavefront-lit stars;
//            antiphonal secondary voices; treble staccato chains
//  Rescues: stars grow out from the burst instead of popping to full size; Launch Density
//           sets how many shells fly instead of scaling absolute time
//  A packing: ACES display RGBA; top-row state texels: (0..5,0) and (7..8,0) = shell latch
//             vec4(energy, centroid, cycleId+1, 0), (6,0) = smoothed bass envelope,
//             (10+2s,0) / (11+2s,0) = shell s's latched 8-band spectrum; everything else display history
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

// Engine FFT bins live in extraBuffer[5..132]. Band k (0 = bass .. 7 = air) averages bins
// [edge k, edge k+1) of a roughly octave-spaced split. Only the state texels call this.
fn octaveBand(k: i32) -> f32 {
  var edges = array<i32, 9>(0, 2, 4, 8, 16, 32, 64, 96, 128);
  let lo = edges[k];
  let hi = edges[k + 1];
  var acc = 0.0;
  for (var b = lo; b < hi; b = b + 1) {
    let idx = u32(5 + b);
    acc += select(0.0, extraBuffer[min(idx, arrayLength(&extraBuffer) - 1u)], arrayLength(&extraBuffer) > idx);
  }
  return acc / f32(hi - lo);
}

// Idea 1 — spectral silhouette: a star's reach follows the latched octave spectrum at its
// angle (bass at the bottom of the shell, air at the top, mirrored left/right), so the burst
// keeps the shape of the music at the instant it opened. lo / hi are the eight bands divided by
// their mean (all 1 in silence, which leaves the shell round).
fn silhouette(dir: vec2<f32>, lo: vec4<f32>, hi: vec4<f32>) -> f32 {
  let f = clamp((1.0 - acos(clamp(dir.y, -1.0, 1.0)) / PI) * 7.0, 0.0, 7.0);
  let i0 = i32(f);
  var bands = array<f32, 8>(lo.x, lo.y, lo.z, lo.w, hi.x, hi.y, hi.z, hi.w);
  let b = mix(bands[i0], bands[min(i0 + 1, 7)], f - f32(i0));
  return clamp(1.0 + 0.55 * (b - 1.0), 0.55, 1.6);
}

fn latchX(s: i32) -> i32 { return select(s, s + 1, s >= 6); }

fn shellColor(hue: f32, hot: f32) -> vec3<f32> {
  let gold = vec3<f32>(1.0, 0.8, 0.25);
  let rose = vec3<f32>(1.0, 0.35, 0.45);
  let blue = vec3<f32>(0.25, 0.65, 1.0);
  let lime = vec3<f32>(0.35, 1.0, 0.5);
  var col = mix(gold, rose, smoothstep(0.0, 0.33, hue));
  col = mix(col, blue, smoothstep(0.33, 0.66, hue));
  col = mix(col, lime, smoothstep(0.66, 1.0, hue));
  return mix(col, vec3<f32>(1.0, 0.97, 0.92), hot);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);
  let time = u.config.x;

  let mouse = vec2<f32>(u.zoom_config.yz);
  let mouseDown = u.zoom_config.w;
  let mouseUV = (mouse - vec2<f32>(0.5)) * res / min(res.x, res.y);

  // Rescue: HEAD divided absolute time by a Launch-Density cycle, so every nudge of the slider
  // threw all shells to a new point in their life (worse the longer the app had run). The clock
  // now runs at the default rate and the slider sets how many shells fly (about 4.4 to 7; 6 at
  // the 0.6 default, as before), fading the last one in so the slider stays smooth.
  let shellCount = 4.4 + u.zoom_params.x * 2.6;
  let bassDrive = mix(0.4, 1.6, u.zoom_params.y);
  let midsLayering = mix(0.0, 1.0, u.zoom_params.z);
  let trebleSparkle = mix(0.2, 1.0, u.zoom_params.w);

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Smoothed bass envelope for transient launches.
  // Idea 3: persisted in A texel (6,0) and read back via exact dataTextureC
  // (single writer = the invocation at that pixel; replaces the extraBuffer[133] envelope).
  let prevBass = clamp(textureLoad(dataTextureC, vec2<i32>(6, 0), 0).x, 0.0, 4.0);
  let envK = select(0.04, 0.18, bass > prevBass);
  let smoothBass = mix(prevBass, bass, envK);
  let bassPulse = max(0.0, bass - smoothBass);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, vec2<f32>(pixel) / res, 0.0).r;
  // Top-row texels (0..6,0) hold latch state in A, not colour: borrow the texel below for trail history.
  let isStateTexel = pixel.y == 0 && pixel.x <= 25;
  let prev = textureLoad(dataTextureC, select(pixel, pixel + vec2<i32>(0, 1), isStateTexel), 0).rgb;
  var latchOut = vec4<f32>(0.0);

  var col = vec3<f32>(0.01, 0.008, 0.026);
  let star = step(0.991, hash2(floor(uv * 140.0))) * (0.5 + 0.5 * sin(time * 5.0 + hash2(uv * 60.0) * 20.0));
  // Idea 2 — band-tinted stars (not the shells)
  let starTint = vec3<f32>(1.0, 0.82, 0.28) * bass
               + vec3<f32>(1.0, 0.38, 0.48) * mids
               + vec3<f32>(0.92, 0.96, 1.0) * treble;
  let starBase = vec3<f32>(0.8, 0.85, 1.0);
  let starMix = clamp(bass + mids + treble, 0.0, 1.0);
  col += mix(starBase, starTint / max(bass + mids + treble, 0.001), starMix) * star * 0.65;

  // ── Spectrum-driven shells ──
  let numShells = 8;
  for (var s: i32 = 0; s < numShells; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 29.0 + 3.0);
    let seed2 = hash1(si * 47.0 + 9.0);
    let shellGate = clamp(shellCount - si, 0.0, 1.0);

    let baseCycle = 2.553; // 2.4 / launch density at the 0.6 default
    let cycle = 7.5 + baseCycle * (0.8 + seed * 0.4);
    let shellClock = time / cycle + seed;
    let age = fract(shellClock) * cycle;

    let burstDelay = 1.1 + seed * 0.6;
    let burstAge = max(0.0, age - burstDelay);
    // Idea 1 — onset-only primary: idle mortar stays small; bassPulse opens the big shell
    let idleEnergy = bassDrive * (0.35 + bass * 0.22) * (0.8 + seed2 * 0.3);
    let onsetEnergy = bassDrive * (1.15 + bass * 0.45) * (0.8 + seed2 * 0.3);
    let liveEnergy = mix(idleEnergy, onsetEnergy, smoothstep(0.02, 0.12, bassPulse));

    // Idea 3 — per-shell onset latch + spectral-centroid hue.
    // While the mortar rises the latch tracks the live onset energy and band balance;
    // at burst it freezes, so sparks no longer pop with live audio. State lives in A
    // texel (s,0) (written only by that invocation) and is read via exact dataTextureC.
    let bandSum = bass + mids + treble;
    let liveCentroid = select(0.33, treble / (bandSum + 0.001), bandSum > 0.02);
    let cycleId = floor(shellClock) + 1.0;
    let latch = textureLoad(dataTextureC, vec2<i32>(latchX(s), 0), 0);
    let frozen = latch.z == cycleId && burstAge > 0.0 && latch.x > 0.0;
    let shellEnergy = select(liveEnergy, clamp(latch.x, 0.0, 6.0), frozen) * shellGate;
    let centroid = select(liveCentroid, clamp(latch.y, 0.0, 1.0), frozen);
    if (pixel.y == 0 && pixel.x == latchX(s)) {
      latchOut = vec4<f32>(select(liveEnergy, clamp(latch.x, 0.0, 6.0), frozen), centroid, cycleId, 0.0);
    }
    // Idea 1 — the octave spectrum latches with the energy: live while the mortar rises,
    // frozen from the burst on. Two texels per shell, each written only by its own invocation.
    let specX = 10 + 2 * s;
    let specLo = clamp(textureLoad(dataTextureC, vec2<i32>(specX, 0), 0), vec4<f32>(0.0), vec4<f32>(4.0));
    let specHi = clamp(textureLoad(dataTextureC, vec2<i32>(specX + 1, 0), 0), vec4<f32>(0.0), vec4<f32>(4.0));
    let specSum = dot(specLo, vec4<f32>(1.0)) + dot(specHi, vec4<f32>(1.0));
    let specMean = select(vec4<f32>(1.0), vec4<f32>(8.0 / max(specSum, 0.001)), specSum > 0.04);
    let shapeLo = select(vec4<f32>(1.0), specLo * specMean, specSum > 0.04);
    let shapeHi = select(vec4<f32>(1.0), specHi * specMean, specSum > 0.04);
    if (pixel.y == 0 && (pixel.x == specX || pixel.x == specX + 1)) {
      let o = select(4, 0, pixel.x == specX);
      let live = vec4<f32>(octaveBand(o), octaveBand(o + 1), octaveBand(o + 2), octaveBand(o + 3));
      latchOut = select(live, select(specLo, specHi, pixel.x != specX), frozen);
    }

    if (shellGate <= 0.0 || age < 0.0 || age > 7.5) { continue; }

    let baseX = (seed - 0.5) * 1.7;
    let baseY = -0.78;
    let hue = fract(seed * 1.7 + time * 0.02 + si * 0.1 + (centroid - 0.33) * 0.6);

    if (age < burstDelay) {
      let t = age / burstDelay;
      let y = mix(baseY, baseY + 1.28, t * t);
      col += vec3<f32>(1.0, 0.9, 0.6) * softGlow(uv, vec2<f32>(baseX, y), 0.009, shellEnergy * 2.2);
    }

    if (burstAge > 0.0 && burstAge < 5.5) {
      let center = vec2<f32>(baseX, baseY + 1.28);
      let fade = smoothstep(5.0, 0.3, burstAge);

      // Bass-driven core flash
      col += vec3<f32>(1.0, 0.95, 0.85) * exp(-burstAge * 10.0) * shellEnergy * 2.2 * softGlow(uv, center, 0.07, 1.0);

      // Cost guard: every primary and pistil star of this shell lies inside one disc (largest
      // speed x silhouette x reach so far, around the gravity-dropped centre). Pixels well
      // outside it (0.25 beyond, where a star's glow tail is below 1e-4) skip both loops.
      let drop = burstAge * burstAge;
      let cullC = center - vec2<f32>(0.0, 0.4625 * drop);
      let cullR = (1.0 - exp(-3.4 * burstAge)) * 1.08 * 1.6 * shellEnergy + 0.0375 * drop + 0.25;
      let nearBurst = length(uv - cullC) < cullR;

      // Primary sparks — bass controlled
      let nSparks = select(0, i32(30.0 + shellEnergy * 50.0), nearBurst);
      for (var j: i32 = 0; j < nSparks; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si * 71.0 + jf * 4.1);
        let js2 = hash1(si * 17.0 + jf * 6.3);
        let ang = (jf / f32(nSparks)) * TAU + (js - 0.5) * 0.7;
        let dir = vec2<f32>(cos(ang), sin(ang));
        let spd = (0.48 + js2 * 0.6) * shellEnergy * silhouette(dir, shapeLo, shapeHi);
        let vel = dir * spd;
        let sp = sparkPos(center, vel, burstAge, 1.0, 0.2);
        let sz = 0.006 + js * 0.004;
        let g = softGlow(uv, sp, sz, fade * shellEnergy * 1.5);
        col += shellColor(hue + js * 0.25, smoothstep(0.5, 0.0, burstAge * 0.2)) * g;
      }

      // Idea 4 — wavefront-lit stars: the expanding shock ring (radius burstAge*0.9)
      // ignites the existing star field with a travel delay.
      let ring = smoothstep(0.04, 0.0, abs(length(uv - center) - burstAge * 0.9));
      col += shellColor(hue, 0.6) * star * ring * fade * (0.6 + shellEnergy) * 1.6;

      // Idea 2 — overtone pistil rings: inside the primary shell, two smaller rings at 1/2 and
      // 1/3 of its reach (the 2nd and 3rd harmonics), burning a little longer like a pistil.
      // The 2nd harmonic glows with the latched mid octaves, the 3rd with the upper ones.
      let midShare = select(0.33, (specLo.w + specHi.x + specHi.y) / max(specSum, 0.001), specSum > 0.04);
      let airShare = select(0.33, (specHi.z + specHi.w) / max(specSum, 0.001), specSum > 0.04);
      let pistilFade = smoothstep(5.4, 0.25, burstAge);
      let hMax = select(1, 3, nearBurst);
      for (var h: i32 = 2; h <= hMax; h = h + 1) {
        let hf = f32(h);
        let share = select(airShare, midShare, h == 2);
        let nH = 8 + 3 * h;
        let hHue = hue + 0.5 / hf;
        for (var k: i32 = 0; k < nH; k = k + 1) {
          let kf = f32(k);
          let ks = hash1(si * 83.0 + hf * 19.0 + kf * 2.3);
          let ang = (kf + 0.5 * f32(h % 2)) / f32(nH) * TAU;
          let dir = vec2<f32>(cos(ang), sin(ang));
          let vel = dir * (0.78 / hf) * shellEnergy * silhouette(dir, shapeLo, shapeHi);
          let sp = sparkPos(center, vel, burstAge, 0.85, 0.2);
          let g = softGlow(uv, sp, 0.0045 + ks * 0.002, pistilFade * shellEnergy * (0.55 + 1.6 * share));
          col += shellColor(hHue + ks * 0.08, 0.35 + 0.25 / hf) * g;
        }
      }

      // Mids-driven secondary shells
      let secondaries = i32(1.0 + mids * midsLayering * 4.0);
      for (var sec: i32 = 0; sec < secondaries; sec = sec + 1) {
        let sf = f32(sec);
        let secDelay = 0.2 + sf * 0.15;
        let secAge = max(0.0, burstAge - secDelay);
        if (secAge <= 0.0 || secAge > 3.5) { continue; }
        let voiceSide = select(-1.0, 1.0, (sec % 2) == 0);
        let secCenter = center + (vec2<f32>(cos(sf * 2.4), sin(sf * 1.9)) * 0.08
          + vec2<f32>(voiceSide * 0.07 * midsLayering, 0.0)) * shellEnergy;
        let voiceTint = select(vec3<f32>(0.6, 0.8, 1.0), vec3<f32>(1.0, 0.72, 0.42), voiceSide > 0.0);
        let secN = i32(20.0 + shellEnergy * 25.0);
        for (var k: i32 = 0; k < secN; k = k + 1) {
          let kf = f32(k);
          let ks = hash1(si * 37.0 + sf * 11.0 + kf * 3.0);
          let ang = (kf / f32(secN)) * TAU + ks;
          let vel = vec2<f32>(cos(ang), sin(ang)) * (0.35 + ks * 0.35) * shellEnergy;
          let sp = sparkPos(secCenter, vel, secAge, 0.9, 0.28);
          let g = softGlow(uv, sp, 0.005, smoothstep(3.2, 0.2, secAge) * shellEnergy);
          let answer = 0.7 + 0.3 * pow(0.5 + 0.5 * sin(secAge * 7.0 - sf * PI), 2.0);
          col += mix(shellColor(hue + ks * 0.3 + sf * 0.15, 0.3), voiceTint, midsLayering * 0.3) * g * answer;
        }
      }

      // Treble micro-sparkle cloud
      let microN = i32(6.0 + treble * trebleSparkle * 24.0);
      for (var m: i32 = 0; m < microN; m = m + 1) {
        let mf = f32(m);
        let ms = hash1(si * 53.0 + mf * 7.0);
        let mAng = ms * TAU;
        let mVel = vec2<f32>(cos(mAng), sin(mAng)) * (0.25 + ms * 0.45);
        let mPos = sparkPos(center, mVel, burstAge * 0.8, 0.7, 0.35);
        let staccato = pow(0.5 + 0.5 * sin(burstAge * 18.0 + ms * TAU), 6.0);
        let noteStrength = fade * treble * trebleSparkle * (0.35 + staccato);
        col += vec3<f32>(0.9, 0.96, 1.0) * softGlow(uv, mPos, 0.003, noteStrength);
        let beadPos = sparkPos(center, mVel, max(0.0, burstAge * 0.8 - 0.09), 0.7, 0.35);
        col += shellColor(hue, 0.2) * softGlow(uv, beadPos, 0.0025, noteStrength * 0.65);
      }
    }
  }

  // ── Mouse command shell ──
  if (mouseDown > 0.5) {
    let mAge = fract(time * 0.9) * 4.0;
    if (mAge > 0.8 && mAge < 5.0) {
      let mbAge = mAge - 0.8;
      let mCenter = mouseUV + vec2<f32>(0.0, 0.1);
      let mEnergy = bassDrive * (1.4 + bass);
      let mFade = smoothstep(4.5, 0.2, mbAge);

      col += vec3<f32>(1.0, 0.95, 0.85) * exp(-mbAge * 10.0) * mEnergy * 2.5 * softGlow(uv, mCenter, 0.08, 1.0);

      let mSparks = i32(45.0 + bassDrive * 55.0);
      let mHue = fract(time * 0.02 + treble * 0.1);
      for (var k: i32 = 0; k < mSparks; k = k + 1) {
        let ks = hash1(f32(k) * 2.7 + 2.0);
        let ang = (f32(k) / f32(mSparks)) * TAU + (ks - 0.5) * 0.8;
        let vel = vec2<f32>(cos(ang), sin(ang)) * (0.6 + ks * 0.7) * mEnergy;
        let sp = sparkPos(mCenter, vel, mbAge, 1.0, 0.18);
        let g = softGlow(uv, sp, 0.0065, mFade * mEnergy);
        col += shellColor(fract(ks * 1.4 + mHue), 0.5) * g;
      }

      // Mouse treble halo
      let microN = i32(8.0 + treble * 20.0);
      for (var m: i32 = 0; m < microN; m = m + 1) {
        let ms = hash1(f32(m) * 4.0 + 6.0);
        let mAng = ms * TAU;
        let mVel = vec2<f32>(cos(mAng), sin(mAng)) * (0.2 + ms * 0.4);
        let mPos = sparkPos(mCenter, mVel, mbAge * 0.7, 0.6, 0.3);
        let staccato = pow(0.5 + 0.5 * sin(mbAge * 18.0 + ms * TAU), 6.0);
        let noteStrength = mFade * treble * trebleSparkle * (0.35 + staccato);
        col += vec3<f32>(0.9, 0.96, 1.0) * softGlow(uv, mPos, 0.003, noteStrength);
        let beadPos = sparkPos(mCenter, mVel, max(0.0, mbAge * 0.7 - 0.09), 0.6, 0.3);
        col += shellColor(mHue, 0.2) * softGlow(uv, beadPos, 0.0025, noteStrength * 0.65);
      }
    }
  }

  // ── Temporal trails ──
  let haze = fbm(uv * 2.0 + vec2<f32>(time * 0.01, -time * 0.012), 2) * 0.018;
  let decay = 0.93 - bassPulse * 0.02;
  col = mix(prev * decay + haze, col, 0.28);

  let vig = 1.0 - dot(uv * 0.7, uv * 0.7);
  col *= clamp(vig, 0.15, 1.0) * (0.7 + depth * 0.55);

  col = acesToneMap(col * 1.08);
  let alpha = clamp(length(col) * 1.1 + 0.13, 0.14, 0.96);

  let generatedDepth = clamp((alpha - 0.14) / 0.82, 0.0, 1.0) * 0.85;
  // A: display RGBA history, except the 7 state texels of the top row.
  var aOut = vec4<f32>(col, alpha);
  if (pixel.y == 0 && pixel.x <= 25) { aOut = latchOut; }
  if (pixel.y == 0 && pixel.x == 6) { aOut = vec4<f32>(smoothBass, 0.0, 0.0, 0.0); }
  textureStore(dataTextureA, pixel, aOut);
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(generatedDepth, 0.0, 0.0, 0.0));
}
