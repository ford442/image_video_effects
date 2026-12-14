// ═══════════════════════════════════════════════════════════════════
//  Fireworks Nocturne
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-05
//  Upgraded: 2026-12-14 (prev 2026-10-27)
//  Ideas: river reflection under the display; flash-lit night haze
//  Retained: muzzle flash; round/droop habits; aerial perspective; color-changing stars;
//            cooling ballistic wakes; delayed ember scintillation
//  Rescues: treble glitter twinkles in place instead of re-rolling every frame
//           (no more salt-like veil); Tempo sets how many shells fly instead of scaling absolute time
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.141592653589793;
const TAU: f32 = 6.283185307179586;

// Canonical ACES
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Hashes & noise (canonical forms)
fn hash1(n: f32) -> f32 {
  return fract(sin(n * 127.1) * 43758.5453123);
}
fn hash2(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash2(i), hash2(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash2(i + vec2<f32>(0.0, 1.0)), hash2(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var f = 1.0;
  for (var i = 0; i < oct; i = i + 1) {
    v += a * vnoise(p * f);
    f *= 2.02;
    a *= 0.5;
  }
  return v;
}

// Soft circular glow (cheap, nice falloff)
fn softGlow(uv: vec2<f32>, center: vec2<f32>, radius: f32, intensity: f32) -> f32 {
  let d = length(uv - center);
  let core = exp(-d * d / (radius * radius * 0.6));
  let halo = exp(-d / (radius * 3.5)) * 0.35;
  return (core + halo) * intensity;
}

// Simple star twinkle
fn starField(uv: vec2<f32>, time: f32, density: f32) -> f32 {
  let grid = floor(uv * 140.0);
  let rnd = hash2(grid);
  if (rnd > density) { return 0.0; }
  let flicker = 0.6 + 0.4 * sin(time * 6.0 + rnd * 40.0);
  return smoothstep(0.92, 1.0, rnd) * flicker * 0.9;
}

// Jewel + metal palette (shiftable)
fn fireworkColor(hue: f32, temp: f32) -> vec3<f32> {
  // 0=gold, 1=crimson, 2=electric blue, 3=emerald, 4=magenta/silver mix
  let g = vec3<f32>(1.00, 0.85, 0.35);
  let c = vec3<f32>(1.00, 0.25, 0.15);
  let b = vec3<f32>(0.30, 0.75, 1.00);
  let e = vec3<f32>(0.20, 0.95, 0.55);
  let m = vec3<f32>(0.95, 0.35, 0.85);

  var col = g;
  if (hue < 0.22) { col = mix(g, c, hue / 0.22); }
  else if (hue < 0.42) { col = mix(c, b, (hue - 0.22) / 0.20); }
  else if (hue < 0.62) { col = mix(b, e, (hue - 0.42) / 0.20); }
  else if (hue < 0.82) { col = mix(e, m, (hue - 0.62) / 0.20); }
  else { col = mix(m, vec3<f32>(0.95, 0.92, 1.0), (hue - 0.82) / 0.18); }

  // Hot white core boost
  col = mix(col, vec3<f32>(1.0), temp * 0.6);
  return col;
}

// Gravity + drag physics position for a spark
fn sparkPos(origin: vec2<f32>, vel: vec2<f32>, age: f32, g: f32, drag: f32) -> vec2<f32> {
  let t = age;
  let dragFactor = exp(-drag * t);
  let vx = vel.x * dragFactor;
  let vy = vel.y * dragFactor - g * t * 0.5;  // integrate gravity
  return origin + vec2<f32>(vx, vy) * t;
}

fn coolingWake(uv: vec2<f32>, tail: vec2<f32>, head: vec2<f32>, width: f32, color: vec3<f32>) -> vec3<f32> {
  let axis = head - tail;
  let along = clamp(dot(uv - tail, axis) / max(dot(axis, axis), 0.000001), 0.0, 1.0);
  let d = uv - mix(tail, head, along);
  let coverage = exp(-dot(d, d) / max(width * width, 0.000001));
  return mix(color * vec3<f32>(0.8, 0.4, 0.18), color, along) * coverage * (0.25 + 0.75 * along);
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

  // Params
  let energy = mix(0.4, 1.6, u.zoom_params.x);
  // Rescue: HEAD ran each shell clock at time * tempo, so any move of the Tempo slider threw
  // every shell to a new point in its life (worse the longer the app had run). The clock now
  // runs at the default rate and Tempo sets how many shells fly: launches per second still
  // scale with the slider (about 5 to 14 shells; 9 at the 0.45 default, as before), the last
  // one fading in so the slider stays smooth.
  let tempo = mix(0.6, 1.7, u.zoom_params.y);
  let shellCount = 9.0 * tempo / 1.095;
  let density = mix(0.4, 1.35, u.zoom_params.z);
  let colorDrift = u.zoom_params.w;

  // Audio
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Depth tint (subtle)
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, vec2<f32>(pixel) / res, 0.0).r;
  let depthBoost = 0.7 + depth * 0.6;

  var col = vec3<f32>(0.0);

  // ── Night sky base + starfield ──
  let sky = vec3<f32>(0.015, 0.012, 0.035);
  col += sky;
  let stars = starField(uv * 1.0 + vec2<f32>(time * 0.003, -time * 0.001), time, 0.012 + bass * 0.003);
  col += vec3<f32>(0.85, 0.9, 1.0) * stars * 0.85;

  // Subtle nebular haze
  let hazeField = fbm(uv * 1.8 + vec2<f32>(time * 0.008, time * 0.012), 3);
  let haze = hazeField * 0.035;
  col += vec3<f32>(0.04, 0.03, 0.07) * haze;
  // Idea 2 — flash-lit night haze: each burst lights the drifting haze around it in its own
  // colour for a moment, thicker haze glowing more (the smoky gold of a painted nocturne).
  let hazeLit = smoothstep(0.3, 0.75, hazeField);

  // Idea 1 — river reflection: below the waterline the display shows in still water, as the
  // fireworks over the Thames do in Whistler's nocturnes. The water reads last frame's sky
  // mirrored about the waterline, smeared downward and broken by slow ripples.
  let waterY = -0.36;
  let inWater = uv.y < waterY;

  // ── Firework shells (8 primary + some variation) ──
  let numShells = select(14, 0, inWater);
  let basePeriod = 1.85;

  for (var s: i32 = 0; s < numShells; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 17.3 + 11.0);
    let seed2 = hash1(si * 29.7 + 7.0);
    let shellGate = clamp(shellCount - si, 0.0, 1.0);

    // Staggered launch timing (constant rate: 1.095 is the default Tempo)
    let cycle = 7.5 + basePeriod * (0.85 + seed2 * 0.35);
    let age = fract(time * 1.095 / cycle + seed) * cycle;

    if (shellGate <= 0.0 || age < 0.0 || age > 7.5) { continue; }

    // Launch base position (bottom third, spread)
    let baseX = (seed - 0.5) * 1.85 + sin(si * 1.7 + time * 0.1) * 0.08;
    let baseY = -0.82 + seed2 * 0.04;
    let launchPos = vec2<f32>(baseX, baseY);

    let burstDelay = 1.35 + seed * 0.9;          // time to apex
    let burstAge = max(0.0, age - burstDelay);

    // Energy from bass + global param
    let shellEnergy = energy * (0.75 + bass * 0.9) * shellGate;
    // Idea 2 — even shells stay round; odd shells droop
    let droopHabit = (s % 2) == 1;
    // Idea 3 — aerial perspective: 0 = near shell, 1 = far shell
    let aerialDepth = hash1(si * 7.7 + 1.0);
    let farScale = mix(1.0, 0.58, aerialDepth);
    let farDim = mix(1.0, 0.5, aerialDepth);
    let farHaze = vec3<f32>(0.42, 0.5, 0.78);
    // Idea 4 — color-changing stars: burst hue jumps at a per-shell age
    let changeAge = 1.0 + seed2 * 0.9;

    // Idea 1 — muzzle flash at the mortar mouth
    if (age < 0.12) {
      let muzzle = exp(-age * 18.0) * shellEnergy;
      col += vec3<f32>(1.0, 0.72, 0.32) * softGlow(uv, launchPos, 0.024, muzzle * 2.6);
    }

    // Ascent comet phase
    if (age < burstDelay + 0.15) {
      let ascendT = age / burstDelay;
      let curY = mix(baseY, baseY + 1.35, ascendT * ascendT * (3.0 - 2.0 * ascendT)); // ease
      let cometPos = vec2<f32>(baseX, curY);

      // Ascent streak
      let streakLen = 0.035 + bass * 0.01;
      for (var k = 0; k < 4; k = k + 1) {
        let kF = f32(k) * 0.22;
        let past = cometPos - vec2<f32>(0.0, kF * streakLen);
        let g = softGlow(uv, past, 0.009 + kF * 0.004, (1.0 - kF * 1.4) * shellEnergy * 1.6);
        let cAsc = mix(vec3<f32>(1.0, 0.95, 0.7), vec3<f32>(1.0, 0.75, 0.4), kF);
        col += cAsc * g;
      }
      // Bright head
      col += vec3<f32>(1.0, 0.97, 0.85) * softGlow(uv, cometPos, 0.011, shellEnergy * 3.2);
    }

    let burstCenter = vec2<f32>(baseX + (seed2 - 0.5) * 0.04, baseY + 1.32);

    // Burst + falling phase
    if (burstAge > 0.0 && burstAge < 5.5) {
      // Primary radial burst
      let numSparks = i32(38.0 + density * 48.0 + mids * 12.0);
      let burstHueBase = fract(seed * 1.7 + colorDrift * 0.6 + time * 0.015);

      for (var j: i32 = 0; j < numSparks; j = j + 1) {
        let jf = f32(j);
        let jSeed = hash1(si * 91.0 + jf * 3.7);
        let jSeed2 = hash1(si * 13.0 + jf * 7.1 + 50.0);

        let angle = (jf / f32(numSparks)) * TAU + (jSeed - 0.5) * 0.7;
        let speed = (0.55 + jSeed2 * 0.65) * (0.9 + shellEnergy * 0.35);
        let vyScale = select(1.0, 0.55, droopHabit);
        let gravBoost = select(0.0, 0.45, droopHabit);

        let vel = vec2<f32>(cos(angle), sin(angle) * vyScale) * speed * farScale;
        let grav = (1.15 + shellEnergy * 0.15 + gravBoost) * farScale;   // gravity strength
        let drag = 0.18;

        let sp = sparkPos(burstCenter, vel, burstAge, grav, drag);

        // Lifetime fade + distance fade
        let lifeFade = smoothstep(4.8, 0.6, burstAge) * (0.6 + jSeed * 0.4);
        let size = (0.0065 + jSeed2 * 0.005) * (1.0 + bass * 0.2) * (1.0 - burstAge * 0.07) * farScale;

        let glow = softGlow(uv, sp, size, lifeFade * shellEnergy * 1.8 * farDim);

        let colorChange = smoothstep(changeAge, changeAge + 0.12, burstAge);
        let hue = fract(burstHueBase + jSeed * 0.35 + colorDrift + colorChange * 0.45);
        let temp = smoothstep(0.0, 0.6, 1.0 - burstAge * 0.18); // hot at birth
        let changeFlash = exp(-abs(burstAge - changeAge - 0.06) * 30.0) * 0.5;
        let sparkCol = mix(fireworkColor(hue, temp + changeFlash), farHaze, aerialDepth * 0.35);

        col += sparkCol * glow * (0.85 + treble * 0.6);
        let tail = sparkPos(burstCenter, vel, max(0.0, burstAge - 0.12), grav, drag);
        col += coolingWake(uv, tail, sp, size * 0.5, sparkCol)
          * lifeFade * shellEnergy * farDim * 0.55 * smoothstep(0.0, 0.12, burstAge);
      }

      // Secondary crackle / micro bursts (treble driven)
      let burstFade = smoothstep(4.8, 0.6, burstAge);
      let crackles = i32(6.0 + treble * 14.0);
      for (var c = 0; c < crackles; c = c + 1) {
        let cf = f32(c);
        let cSeed = hash1(si * 44.0 + cf * 19.0);
        let cAngle = cSeed * TAU;
        let cSpeed = 0.35 + cSeed * 0.4;
        let cVel = vec2<f32>(cos(cAngle), sin(cAngle)) * cSpeed;
        let cPos = sparkPos(burstCenter, cVel, burstAge * 0.6, 0.9, 0.35);

        let cGlow = softGlow(uv, cPos, 0.0045, (0.4 + treble * 0.8) * burstFade * shellEnergy);
        col += vec3<f32>(0.95, 0.98, 1.0) * cGlow * 1.4;
      }

      // Core flash ring (brief)
      let ring = exp(-abs(burstAge - 0.12) * 11.0) * shellEnergy * 1.4;
      col += vec3<f32>(1.0, 0.95, 0.8) * ring * softGlow(uv, burstCenter, 0.09, 1.0);

      // Idea 2 — the flash lights the haze: wide falloff (wider for far shells, whose light
      // reaches us through more air), fading over about a second.
      let hd = uv - burstCenter;
      let reachR = mix(0.32, 0.45, aerialDepth) * (0.8 + shellEnergy * 0.25);
      let hazeGlow = exp(-burstAge * 2.2) * exp(-dot(hd, hd) / (reachR * reachR)) * hazeLit;
      col += mix(fireworkColor(burstHueBase, 0.35), vec3<f32>(1.0, 0.82, 0.5), 0.3)
        * hazeGlow * shellEnergy * farDim * 0.32;
    }

    // Long-lived falling embers (willow / peony style)
    if (burstAge > 0.8 && burstAge < 6.8) {
      let emberCount = i32(11.0 + density * 9.0);
      for (var e = 0; e < emberCount; e = e + 1) {
        let ef = f32(e);
        let eSeed = hash1(si * 63.0 + ef * 5.3);
        let eAngle = eSeed * TAU + (eSeed - 0.5) * 1.6;
        let eVel = vec2<f32>(cos(eAngle), sin(eAngle) * select(0.6, 0.32, droopHabit)) * (0.28 + eSeed * 0.25) * farScale;
        let emberGrav = select(0.72, 1.05, droopHabit) * farScale;
        let emberPos = sparkPos(burstCenter, eVel, burstAge * 0.9, emberGrav, 0.05);

        let eAge = burstAge - 0.7;
        let eFade = smoothstep(5.8, 1.2, eAge);
        let eg = softGlow(uv, emberPos, 0.0055 * farScale, eFade * 0.9 * shellEnergy * 0.7 * farDim);

        let emberCol = mix(mix(vec3<f32>(1.0, 0.55, 0.15), vec3<f32>(0.9, 0.3, 0.1), eAge * 0.12), farHaze, aerialDepth * 0.35);
        col += emberCol * eg;
        let ignition = 0.9 + eSeed * 1.4;
        let scintillation = pow(0.5 + 0.5 * sin(eAge * (9.0 + eSeed * 6.0) + ef), 8.0)
          * smoothstep(ignition, ignition + 0.2, eAge);
        col += mix(emberCol, vec3<f32>(1.0, 0.9, 0.6), 0.65) * eg * scintillation * (0.8 + treble * 0.4);
      }
    }
  }

  // ── User / mouse command shell (big special burst) ──
  if (mouseDown > 0.5 && !inWater) {
    let mAge = fract(time * 0.9) * 3.8;  // cycling personal bursts when held
    let mBurstT = 1.1;
    let mCenter = mouseUV + vec2<f32>(0.0, 0.1); // slight lift

    if (mAge > mBurstT - 0.6 && mAge < 5.0) {
      let mBurstAge = max(0.0, mAge - mBurstT);
      let mEnergy = energy * (1.6 + bass * 0.8);

      // Fast bright ascent from mouse toward top when held
      if (mBurstAge < 0.9) {
        let asc = mix(mCenter.y, mCenter.y + 0.9, smoothstep(0.0, 0.9, mBurstAge));
        let head = vec2<f32>(mCenter.x, asc);
        col += vec3<f32>(1.0, 0.92, 0.6) * softGlow(uv, head, 0.018, mEnergy * 2.8);
      }

      // Massive colorful burst
      let mSparks = i32(55.0 + density * 55.0);
      for (var ms = 0; ms < mSparks; ms = ms + 1) {
        let msf = f32(ms);
        let msSeed = hash1(msf * 9.1 + 3.0);
        let ang = msf / f32(mSparks) * TAU + (msSeed - 0.5) * 1.1;
        let mVel = vec2<f32>(cos(ang), sin(ang)) * (0.7 + msSeed * 0.8);
        let mPos = sparkPos(mCenter, mVel, mBurstAge, 1.05, 0.22);

        let mFade = smoothstep(4.2, 0.4, mBurstAge);
        let mSz = 0.007 + msSeed * 0.006;
        let mg = softGlow(uv, mPos, mSz, mFade * mEnergy * 1.5);

        let mh = fract(msSeed * 1.6 + colorDrift + time * 0.03);
        let mc = fireworkColor(mh, 0.6 - mBurstAge * 0.1);
        col += mc * mg * (1.0 + treble * 0.5);
        let mTail = sparkPos(mCenter, mVel, max(0.0, mBurstAge - 0.12), 1.05, 0.22);
        col += coolingWake(uv, mTail, mPos, mSz * 0.5, mc) * mFade * mEnergy * 0.55
          * smoothstep(0.0, 0.12, mBurstAge);
      }
    }
  }

  // Idea 1 — the water. Mirror row about the waterline (storage rows run with uv.y), a vertical
  // smear that lengthens with distance below the line, slow horizontal ripples, and a darker,
  // cooler reflectance that brightens toward the horizon (grazing angle).
  if (inWater) {
    let below = waterY - uv.y;
    let minRes = min(res.x, res.y);
    let ripple = sin(uv.y * 210.0 + time * 1.6 + vnoise(vec2<f32>(uv.x * 9.0, uv.y * 40.0 - time * 0.4)) * 6.0)
      * (0.0015 + below * 0.03);
    let mx = clamp(i32((uv.x + ripple) * minRes + res.x * 0.5), 0, i32(res.x) - 1);
    var refl = vec3<f32>(0.0);
    for (var k = 0; k < 3; k = k + 1) {
      let my = (waterY + below * (1.0 + f32(k) * 0.12)) * minRes + res.y * 0.5;
      refl += textureLoad(dataTextureC, vec2<i32>(mx, clamp(i32(my), 0, i32(res.y) - 1)), 0).rgb;
    }
    refl = refl / 3.0;
    let grazing = mix(0.62, 0.3, smoothstep(0.0, 0.14, below));
    col = vec3<f32>(0.006, 0.009, 0.022) + refl * vec3<f32>(0.82, 0.9, 1.0) * grazing;
    // a faint mist line where the water meets the sky
    col += vec3<f32>(0.05, 0.045, 0.06) * exp(-below * 160.0);
  }

  // ── Soft smoke / lingering glow from dataTextureC (temporal) ──
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let smoke = fbm(uv * 2.4 + vec2<f32>(time * 0.02, -time * 0.015), 2) * 0.035;
  let decay = 0.935 - bass * 0.015;  // bass can keep glow hotter
  col = mix(prev * decay + smoke, col, 0.28);

  // Extra sparkle layer driven by treble (global dust).
  // Rescue: HEAD re-rolled the dust hash with time * 12 every frame, so ~1 % of all pixels
  // flashed white each frame even in silence, and the flashes went into the trail history as a
  // salt-and-pepper veil. The same cells now hold still and twinkle (under 2 Hz each), treble
  // still widens the field. A fixed cell's short afterglow in the trail is harmless.
  let dustCell = floor(uv * 190.0);
  let dustRnd = hash2(dustCell);
  let dustPhase = hash2(dustCell + vec2<f32>(17.0, 41.0));
  let twinkle = pow(0.5 + 0.5 * sin(time * (5.0 + dustPhase * 7.0) + dustPhase * TAU), 6.0);
  let sparkDust = step(0.988 - treble * 0.035, dustRnd) * twinkle;
  let dustCol = vec3<f32>(0.7, 0.85, 1.0) * sparkDust * (0.6 + treble) * select(1.0, 0.3, inWater);

  // Vignette + slight cinematic lift
  let vig = clamp(1.0 - dot(uv * 0.72, uv * 0.72), 0.15, 1.0) * 1.25 * depthBoost;
  col = (col + dustCol) * vig;

  // Chromatic pop on very bright areas (subtle)
  let br = length(col);
  let ca = 0.0018 * saturate((br - 1.0) * 0.7);
  col = vec3<f32>(col.r + ca, col.g, col.b - ca * 0.6);

  // ACES + final
  col = acesToneMap(col * 1.05);

  // Semantic alpha (bright = more opaque)
  let alpha = clamp(br * 1.15 + 0.15, 0.15, 0.98);

  // Persist state for trails/smoke
  let generatedDepth = clamp(1.0 - exp(-br * 0.8), 0.0, 1.0) * 0.85;
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));

  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(generatedDepth, 0.0, 0.0, 0.0));
}
