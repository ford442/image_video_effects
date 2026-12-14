// ═══════════════════════════════════════════════════════════════════
//  Willow Cascade
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-05
//  Upgraded: 2026-10-27, 2026-12-14
//  Ideas: braided willow filaments; traveling charcoal burnout; curtain ripple (a lateral wave runs down the hanging strands like a drape in the breeze); shell-break ring (a thin shock ring leaves the burst); trunk shed (gold flecks peel off the lingering trunk and fall)
//  Retained: terminal hang; leeward curtain lean; gold trunk; detached tip drips
//  A packing: HDR trail history (linear light, not tone-mapped or vignetted); ACES on writeTexture only
//  Rescue (2026-12-14): (1) the tone-mapped, vignetted colour was stored in A and added back through C at trailLen, then tone-mapped again: the trails piled up
//       about 13 times over and washed the sky to a flat grey haze (HEAD meanL 0.58, stdL 0.11 after 19 s, against 0.38 / 0.225 in the first seconds); the
//       history is now HDR light (the brightest of this frame's light and the decayed, advected history) and the vignette is applied only to the picture.
//       (2) the held pointer's shell was mirrored in y, and its y was not scaled by the aspect (pointer y is top-down, shader rows are bottom-up).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.141592653589793;
const TAU: f32 = 6.283185307179586;

fn saturate(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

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
  return (exp(-d * d / (r * r * 0.5)) + 0.4 * exp(-d / (r * 4.0))) * i;
}

// Willow spark: slow fall, wind drift, terminal hang at the tip (no extra accel).
fn willowPos(origin: vec2<f32>, vel: vec2<f32>, age: f32, droop: f32, wind: f32) -> vec2<f32> {
  let t = age;
  let drag = exp(-0.08 * t);
  let windDrift = wind * t * (1.0 - exp(-t * 0.4));
  let hangT = 2.4;
  let tHang = min(t, hangT);
  let grav = droop * tHang * tHang * 0.5 + droop * hangT * max(t - hangT, 0.0);
  return origin + vec2<f32>(vel.x * drag + windDrift, vel.y * drag - grav);
}

fn willowColor(warmth: f32, silver: f32, age: f32) -> vec3<f32> {
  let gold = vec3<f32>(1.0, 0.82, 0.35);
  let silv = vec3<f32>(0.85, 0.9, 1.0);
  let amber = vec3<f32>(1.0, 0.55, 0.12);
  var col = mix(silv, gold, warmth);
  col = mix(col, amber, (1.0 - warmth) * 0.4);
  col = mix(col, silv, silver * 0.7);
  // Fade warm as spark ages
  col = mix(col, vec3<f32>(0.7, 0.45, 0.15), saturate(age * 0.08));
  return col;
}

fn willowBraid(age: f32, seed: f32, wind: f32) -> vec2<f32> {
  let side = vec2<f32>(1.0, wind) / max(length(vec2<f32>(1.0, wind)), 0.001);
  return side * sin(age * 11.0 + seed * TAU) * 0.009 * smoothstep(0.0, 0.45, age);
}

// Idea 5: curtain ripple. A lateral wave runs down the hanging strands (phase advances with time, so the crests travel downward).
fn curtainSway(p: vec2<f32>, age: f32, seed: f32, t: f32, mids: f32) -> vec2<f32> {
  return vec2<f32>(sin(p.y * 13.0 + t * 1.6 + seed * TAU) * 0.010 * (1.0 + mids * 0.5) * smoothstep(0.6, 2.0, age), 0.0);
}

fn charcoalBurn(age: f32, seed: f32, trailTime: f32) -> f32 {
  let pockets = pow(0.5 + 0.5 * sin(age * 5.0 - trailTime * 16.0 + seed * TAU), 4.0);
  return 1.0 - pockets * smoothstep(0.4, 2.0, age) * 0.7;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv = (vec2<f32>(pixel) - res * 0.5) / min(res.x, res.y);
  let time = u.config.x;

  let mouseNorm = u.zoom_config.yz;
  let mouseDown = u.zoom_config.w;
  let mouseUV = vec2<f32>(mouseNorm.x - 0.5, 0.5 - mouseNorm.y) * res / min(res.x, res.y); // pointer y is top-down, shader rows are bottom-up

  let trailLen = mix(0.88, 0.97, u.zoom_params.x);
  let droopAmt = mix(0.35, 1.15, u.zoom_params.y);
  let windAmt = mix(-0.12, 0.35, u.zoom_params.z) + sin(time * 0.15) * 0.04;
  let warmth = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, vec2<f32>(pixel) / res, 0.0).r;
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;

  var col = vec3<f32>(0.012, 0.01, 0.028);

  // Starfield
  let star = step(0.992, hash2(floor(uv * 120.0))) * (0.5 + 0.5 * sin(time * 5.0 + hash2(uv * 50.0) * 20.0));
  col += vec3<f32>(0.8, 0.85, 1.0) * star * 0.7;
  let sky = col; // the base sky; everything added after it is firework light

  // Willow shells — fewer, more majestic
  let numShells = 6;
  let basePeriod = 2.8;

  for (var s: i32 = 0; s < numShells; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 23.1 + 5.0);
    let seed2 = hash1(si * 41.7 + 3.0);

    let cycle = 9.0 + basePeriod * (0.9 + seed * 0.4);
    let age = fract(time * 0.55 / cycle + seed) * cycle;
    if (age < 0.0 || age > 9.0) { continue; }

    let baseX = (seed - 0.5) * 1.6;
    let baseY = -0.78;
    let burstDelay = 1.5 + seed * 0.7;
    let burstAge = max(0.0, age - burstDelay);
    let shellEnergy = (0.7 + bass * 0.6) * (1.0 + seed2 * 0.2);

    // Ascent comet (brief golden streak)
    if (age < burstDelay + 0.1) {
      let t = age / burstDelay;
      let y = mix(baseY, baseY + 1.4, t * t);
      let head = vec2<f32>(baseX, y);
      col += vec3<f32>(1.0, 0.9, 0.6) * softGlow(uv, head, 0.01, shellEnergy * 2.5);
      for (var k = 0; k < 3; k = k + 1) {
        let kf = f32(k) * 0.25;
        col += vec3<f32>(1.0, 0.75, 0.3) * softGlow(uv, head - vec2<f32>(0.0, kf * 0.04), 0.007, (1.0 - kf) * shellEnergy);
      }
    }

    // Willow burst — drooping curtain of sparks
    if (burstAge > 0.0 && burstAge < 8.0) {
      let burstLean = vec2<f32>(windAmt * 0.22 * burstAge / (1.0 + burstAge), -abs(windAmt) * 0.05 * burstAge);
      let burstCenter = vec2<f32>(baseX, baseY + 1.38) + burstLean;
      let burstFade = smoothstep(7.5, 0.5, burstAge);

      // Core flash
      col += vec3<f32>(1.0, 0.95, 0.8) * exp(-burstAge * 6.0) * shellEnergy * softGlow(uv, burstCenter, 0.07, 1.5);
      // Idea 6: shell-break ring — a thin shock ring leaves the burst, fast at first and slowing
      if (burstAge < 1.8) {
        let ringR = 0.62 * (1.0 - exp(-burstAge * 3.0));
        let ringD = length(uv - burstCenter) - ringR;
        col += vec3<f32>(1.0, 0.9, 0.65) * exp(-ringD * ringD / (0.009 * 0.009 + 0.0004 * burstAge)) * exp(-burstAge * 2.2) * shellEnergy * 0.7;
      }

      // Idea 3 — willow trunk: the ascent path lingers as a gold trunk under the crown.
      let trunkT = clamp((uv.y - baseY) / max(burstCenter.y - baseY, 0.01), 0.0, 1.0);
      let trunkX = baseX + burstLean.x * trunkT;
      let trunkGrain = 0.6 + 0.4 * vnoise(vec2<f32>(uv.y * 260.0, time * 2.0 + si));
      let willowTrunk = exp(-abs(uv.x - trunkX) * 220.0) * smoothstep(0.0, 0.15, trunkT) * smoothstep(1.0, 0.85, trunkT)
        * exp(-burstAge * 0.75) * trunkGrain * shellEnergy * 0.45;
      col += willowColor(warmth, 0.0, burstAge + 2.0) * willowTrunk;
      // Idea 7: trunk shed — gold flecks peel off the lingering trunk, drift downwind and fall
      for (var fk: i32 = 0; fk < 5; fk = fk + 1) {
        let fkf = f32(fk);
        let fh = hash1(si * 11.0 + fkf * 5.3);
        let fdt = burstAge - (0.25 + 0.35 * fkf);
        if (fdt > 0.0 && fdt < 2.6) {
          let th = 0.2 + 0.7 * fh;
          let trunkPt = vec2<f32>(baseX + burstLean.x * th, baseY + (burstCenter.y - baseY) * th);
          let fpos = trunkPt + vec2<f32>(windAmt * 0.05 * fdt + (fh - 0.5) * 0.04, -0.3 * droopAmt * fdt * fdt);
          col += willowColor(warmth, 0.0, burstAge + 3.0) * softGlow(uv, fpos, 0.006, exp(-fdt * 1.1) * burstFade * shellEnergy * 2.2);
        }
      }

      let numStrands = i32(28.0 + seed * 12.0);
      for (var j: i32 = 0; j < numStrands; j = j + 1) {
        let jf = f32(j);
        let jSeed = hash1(si * 67.0 + jf * 4.3);
        let jSeed2 = hash1(si * 19.0 + jf * 8.1);

        // Upward launch then gravity droop
        let angle = (jf / f32(numStrands)) * TAU + (jSeed - 0.5) * 0.5;
        let upSpeed = (0.35 + jSeed2 * 0.45) * shellEnergy;
        let vel = vec2<f32>(cos(angle) * upSpeed * 0.6 + windAmt * 0.18, sin(angle) * upSpeed + 0.25);

        var wPos = willowPos(burstCenter, vel, burstAge, droopAmt * (0.8 + bass * 0.3), windAmt + jSeed * 0.08);
        wPos += curtainSway(wPos, burstAge, jSeed, time, mids);

        // Velocity-stretched droop streak along fall direction.
        let fallDir = normalize(vec2<f32>(windAmt + jSeed * 0.08, -1.0));
        let streak = exp(-abs(dot(uv - wPos, vec2<f32>(-fallDir.y, fallDir.x))) * 120.0) *
                     exp(-abs(dot(uv - wPos, fallDir) + burstAge * 0.2) * 14.0) * burstFade * 0.4;

        // Trail samples along the arc (willow curtain effect)
        for (var t = 0; t < 5; t = t + 1) {
          let tf = f32(t) * 0.18;
          let trailAge = max(0.0, burstAge - tf);
          var tPos = willowPos(burstCenter, vel, trailAge, droopAmt * (0.8 + bass * 0.3), windAmt);
          tPos += curtainSway(tPos, trailAge, jSeed, time - tf, mids);
          let tFade = burstFade * (1.0 - tf * 0.7) * (0.5 + jSeed * 0.5);
          let tSize = 0.005 + jSeed2 * 0.004;
          let burn = charcoalBurn(burstAge, jSeed, tf);
          let tc = mix(vec3<f32>(0.6, 0.16, 0.025), willowColor(warmth, jSeed * treble, burstAge + tf), burn);
          let braid = willowBraid(trailAge, jSeed, windAmt) * (1.0 + mids * 0.2);
          let tg = softGlow(uv, tPos, tSize, tFade * shellEnergy * 1.1 * burn);
          let splitGlow = softGlow(uv, tPos + braid, tSize * 0.55, tFade * shellEnergy * 0.35 * burn)
            + softGlow(uv, tPos - braid, tSize * 0.55, tFade * shellEnergy * 0.35 * burn);
          col += tc * (tg + splitGlow);
        }
        col += willowColor(warmth, jSeed * treble, burstAge) * streak * shellEnergy;

        // Idea 4 — tip drips: a bead detaches from the strand tip and falls faster.
        let dripT = 2.2 + jSeed2 * 1.4;
        if (jSeed > 0.4 && burstAge > dripT) {
          let dAge = burstAge - dripT;
          let detach = willowPos(burstCenter, vel, dripT, droopAmt * (0.8 + bass * 0.3), windAmt + jSeed * 0.08);
          let tipDrip = detach + vec2<f32>(windAmt * 0.1 * dAge, -droopAmt * (dAge * 0.9 + dAge * dAge * 0.9));
          let dripGlow = softGlow(uv, tipDrip, 0.0035, burstFade * exp(-dAge * 0.9) * shellEnergy * 0.9);
          col += willowColor(warmth, 0.0, burstAge + 4.0) * dripGlow;
        }

        // Silver micro-sparkle along strand (treble)
        if (treble > 0.3) {
          let micro = softGlow(uv, wPos, 0.003, treble * burstFade * 0.8);
          col += vec3<f32>(0.75, 0.88, 1.0) * micro * jSeed;
        }
      }

      // Soft smoke following trails
      let smoke = fbm(uv * 1.5 + burstCenter + vec2<f32>(time * 0.01, -burstAge * 0.05), 2);
      col += vec3<f32>(0.04, 0.035, 0.05) * smoke * burstFade * 0.06 * shellEnergy;
    }
  }

  // Mouse willow shell
  if (mouseDown > 0.5) {
    let mAge = fract(time * 0.7) * 4.5;
    let mBurst = 1.2;
    if (mAge > mBurst && mAge < 7.0) {
      let mbAge = mAge - mBurst;
      let mCenter = mouseUV + vec2<f32>(0.0, 0.12);
      let mFade = smoothstep(6.0, 0.3, mbAge);
      let mEnergy = (1.2 + bass * 0.8);

      col += vec3<f32>(1.0, 0.92, 0.7) * exp(-mbAge * 5.0) * mEnergy * softGlow(uv, mCenter, 0.08, 1.8);

      let mStrands = i32(40.0);
      for (var m = 0; m < mStrands; m = m + 1) {
        let mf = f32(m);
        let ms = hash1(mf * 3.7 + 1.0);
        let ang = (mf / f32(mStrands)) * TAU;
        let mVel = vec2<f32>(cos(ang) * 0.4, 0.5 + ms * 0.4) * mEnergy;
        let mPos = willowPos(mCenter, mVel, mbAge, droopAmt * 1.1, windAmt * 1.5);
        let burn = charcoalBurn(mbAge, ms, 0.0);
        let braid = willowBraid(mbAge, ms, windAmt);
        let mg = softGlow(uv, mPos, 0.006, mFade * mEnergy * burn);
        let splitGlow = softGlow(uv, mPos + braid, 0.003, mFade * mEnergy * burn * 0.35)
          + softGlow(uv, mPos - braid, 0.003, mFade * mEnergy * burn * 0.35);
        col += mix(vec3<f32>(0.6, 0.16, 0.025), willowColor(warmth, ms, mbAge), burn) * (mg + splitGlow);
      }
    }
  }

  // Advected HDR willow trails.
  // Rescue (2026-12-14): A keeps the firework light as linear HDR (not tone-mapped, not vignetted). This frame's light and the decayed history
  // (advected as before) are combined by max, so a spark's trail fades at trailLen per frame instead of piling up.
  let histCoord = clamp(pixel - vec2<i32>(vec2<f32>(windAmt * 8.0, -2.0 - droopAmt)),
                        vec2<i32>(0), vec2<i32>(i32(res.x) - 1, i32(res.y) - 1));
  let prevHist = textureLoad(dataTextureC, histCoord, 0).rgb;
  let light = max(col - sky, vec3<f32>(0.0));
  let hist = clamp(max(light, prevHist * trailLen), vec3<f32>(0.0), vec3<f32>(5.5));
  col = sky + hist;

  // Treble dust
  let dust = step(0.987 - treble * 0.03, hash2(uv * 200.0 + time * 10.0));
  col += vec3<f32>(0.7, 0.82, 1.0) * dust * treble * 0.5;

  let vig = 1.0 - dot(uv * 0.7, uv * 0.7);
  col *= clamp(vig, 0.18, 1.0) * (0.75 + depth * 0.5);

  col = acesToneMap(col * 1.08);
  let luminance = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = 0.15 + 0.81 * (1.0 - exp(-luminance * 2.5));
  let genDepth = clamp(1.0 - length(col) * 0.2, 0.05, 0.98);

  textureStore(dataTextureA, pixel, vec4<f32>(hist, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(genDepth, 0.0, 0.0, 0.0));
}
