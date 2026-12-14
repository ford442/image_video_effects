// ═══════════════════════════════════════════════════════════════════
//  Strobe Blink Shell
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Upgraded: 2026-11-01, 2026-12-14
//  Ideas: per-spark flash phase; true dark interval (pulse can hit 0); stroboscopic dotted path of past flashes; sky strobe veil; blink budget; white-core fringe; chase shells (some shells blink as a rotating pinwheel, the flash phase following each spark's angle); pulse rings (every core flash sends a ring out through the sky); click strobe volley (a click fires a personal pinwheel burst)
//  A packing: HDR afterglow history (linear light, not tone-mapped); ACES on writeTexture only
//  Rescue (2026-12-14): (1) shells stopped spawning for good after about 19 s: the birth time was floored on time * 0.65 but subtracted from time, so a shell's age grew by 0.35 s per second and passed its 6.5 s life; shells now run on one clock.
//       (2) bass was added to the strobe frequency, so every bass change shifted the phase of every flash by age * 4 * d(bass) cycles (time x audio); the rate is fixed and bass already brightens the shell.
//       (3) the tone-mapped colour was stored in A and mixed back through C, then tone-mapped again: past a threshold any lit pixel froze at about half grey and never faded; the afterglow is now kept as HDR light and the sky is added on top.
//       (4) the held pointer's burst was mirrored in y (pointer y is top-down, shader rows are bottom-up).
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
  let d = length(uv-c);
  return (exp(-d*d/(r*r*0.45))+0.3*exp(-d/(r*2.8)))*i;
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
  let id = floor(uv*160.0);
  return vec3<f32>(0.8, 0.9, 1.0)*step(0.992, hash2(id))*0.35;
}
fn strobePulse(age: f32, rate: f32, phase: f32) -> f32 {
  let freq = 4.0 + rate * 12.0;
  let wave = sin(age * freq * TAU + phase) * 0.5 + 0.5;
  // True dark interval: most of the cycle is off. No floor(time) hash.
  return pow(wave, 10.0);
}
fn flashColor(t: f32, colorAmt: f32, white: f32) -> vec3<f32> {
  let h = fract(t);
  let rgb = clamp(vec3<f32>(abs(h*6.0-3.0)-1.0, abs(h*6.0-2.0)-1.0, abs(h*6.0-4.0)-1.0), vec3<f32>(0.0), vec3<f32>(1.0));
  return mix(vec3<f32>(1.0,0.97,0.92), rgb, colorAmt) * white;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel)-res*0.5)/min(res.x,res.y);
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let flashRate = mix(0.2, 1.0, u.zoom_params.x);
  let pulsePow = mix(0.45, 1.6, u.zoom_params.y);
  let afterglow = mix(0.85, 0.96, u.zoom_params.z);
  let colorFlash = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
  var col = vec3<f32>(0.01, 0.008, 0.022);
  col += starField(uv);
  col += camera * 0.04;
  let sky = col; // the base sky; everything added after it is firework light

  for (var s: i32 = 0; s < 7; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si*47.0+7.0);
    // Rescue (2026-12-14): one clock. HEAD floored time * 0.65 but subtracted from time, so age = 0.35 * time + ... and passed 6.5 s at t = 19.
    let cycle = 8.0*(0.85+seed*0.3);
    let age = fract(time/cycle+seed)*cycle;
    if (age < 0.0 || age > 6.5) { continue; }
    let bx = (seed-0.5)*1.55;
    let by = -0.78;
    let bDelay = 1.15+seed*0.5;
    let bAge = max(0.0, age-bDelay);
    let energy = pulsePow*(0.7+bass*0.65);
    if (energy < 0.01) { continue; }

    if (age < bDelay) {
      let y = mix(by, by+1.2, (age/bDelay)*(age/bDelay));
      col += vec3<f32>(1.0,0.88,0.55)*softGlow(uv, vec2<f32>(bx,y), 0.009, energy*2.0);
    }
    if (bAge > 0.0 && bAge < 6.0) {
      let center = vec2<f32>(bx, by+1.22);
      let fade = smoothstep(5.5, 0.3, bAge);
      let strobeFreq = 4.0 + flashRate * 12.0;
      // ── Idea 1: blink budget — the live strobe cuts out; the path and embers stay
      let blinkBudget = 5.0 + flashRate * 8.0;
      let blinkAlive = 1.0 - smoothstep(blinkBudget, blinkBudget + 2.0, bAge * strobeFreq);
      let pulse = strobePulse(bAge, flashRate, 0.0) * blinkAlive;
      let flash = pulse * energy * (1.0 + treble * 0.5);
      col += flashColor(seed, colorFlash, flash) * hexBokeh(uv, center, 0.05 + pulse * 0.04, 2.0);
      // ── Idea 2: white magnesium core inside the colored fringe
      col += vec3<f32>(1.0, 0.98, 0.94) * hexBokeh(uv, center, 0.016, flash * 2.2);
      // Idea 4 — sky strobe: the shell pulse lights a wide veil of sky around it.
      let skyStrobe = pulse * fade * energy * exp(-length(uv - center) * 3.2) * 0.14;
      col += flashColor(seed, colorFlash * 0.5, 1.0) * skyStrobe;

      let chase = hash1(si * 13.0 + 2.0) > 0.55;
      // ── Idea 8: pulse rings — each core flash sends a ring out through the sky (the last three peaks), slowing as it spreads
      let corePeak = floor(bAge * strobeFreq - 0.25);
      let dC = length(uv - center);
      for (var rm: i32 = 0; rm < 3; rm = rm + 1) {
        let tr = (corePeak - f32(rm) + 0.25) / strobeFreq;
        if (tr <= 0.0) { continue; }
        let ra = bAge - tr;
        let rr = 0.32 * energy * ra / (1.0 + ra * 1.2);
        let alive = 1.0 - smoothstep(blinkBudget, blinkBudget + 2.0, tr * strobeFreq);
        let wid = 0.006 + 0.012 * ra;
        col += flashColor(seed, colorFlash * 0.6, 1.0) * exp(-(dC - rr) * (dC - rr) / (wid * wid)) * exp(-ra * 2.6) * fade * alive * 0.8;
      }

      let n = i32(22.0 + energy * 28.0 + mids * 10.0);
      for (var j: i32 = 0; j < n; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si*83.0+jf*3.7);
        let ang = jf/f32(n)*TAU + (js-0.5)*0.5;
        // Idea 7: chase shells. On a chase shell the flash phase follows the spark's angle (three arms), so the blinks sweep round as a pinwheel.
        let phF = select(js, fract(ang * (3.0 / TAU)), chase);
        let spd = (0.35+js*0.45)*energy;
        let vel = vec2<f32>(cos(ang),sin(ang))*spd;
        let sp = sparkPos(center, vel, bAge, GRAVITY);
        let sparkFlash = strobePulse(bAge, flashRate, phF * TAU) * blinkAlive;
        col += flashColor(js+time*0.05, colorFlash, sparkFlash) * hexBokeh(uv, sp, 0.005+js*0.003, fade*energy);

        // Idea 3 — stroboscopic dotted path: faint dots where the last flashes fired.
        let lastPeak = floor(bAge * strobeFreq + phF - 0.25);
        for (var m: i32 = 1; m <= 3; m = m + 1) {
          let tk = (lastPeak - f32(m) + 1.25 - phF) / strobeFreq;
          if (tk <= 0.0) { continue; }
          let dotAge = bAge - tk;
          let strobeDots = fade * energy * exp(-dotAge * 2.2) * (0.45 - f32(m) * 0.1);
          col += flashColor(js+time*0.05, colorFlash, 1.0) * softGlow(uv, sparkPos(center, vel, tk, GRAVITY), 0.003+js*0.002, strobeDots);
        }
      }

      if (bAge > 1.5) {
        let glowAge = bAge - 1.5;
        let glowFade = smoothstep(4.0, 0.0, glowAge) * afterglow;
        let embers = i32(8.0 + afterglow * 10.0);
        for (var e = 0; e < embers; e = e + 1) {
          let es = hash1(si*29.0+f32(e)*5.1);
          let epos = sparkPos(center, vec2<f32>((es-0.5)*0.4, -0.2-es*0.2), glowAge, 0.6);
          col += flashColor(es, colorFlash*0.7, glowFade) * softGlow(uv, epos, 0.004, glowFade*energy*0.6);
        }
      }
    }
  }

  // ── Idea 9: click strobe volley — each click fires a personal pinwheel burst: 24 sparks whose flash phase follows their angle
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let ca = time - rp.z;
    if (ca <= 0.0 || ca > 3.0) { continue; }
    let origin = vec2<f32>(rp.x - 0.5, 0.5 - rp.y) * res / min(res.x, res.y); // pointer y is top-down, shader rows are bottom-up
    let cFade = smoothstep(3.0, 0.2, ca);
    col += flashColor(hash1(f32(ri) * 7.7), colorFlash, strobePulse(ca, flashRate, 0.0) * pulsePow) * hexBokeh(uv, origin, 0.05, 2.0 * cFade);
    for (var ck: i32 = 0; ck < 24; ck = ck + 1) {
      let cang = f32(ck) / 24.0 * TAU;
      let cs = sparkPos(origin, vec2<f32>(cos(cang), sin(cang)) * 0.36 * pulsePow, ca, GRAVITY);
      let cFlash = strobePulse(ca, flashRate, fract(cang * (3.0 / TAU)) * TAU);
      col += flashColor(f32(ck) * 0.1 + hash1(f32(ri) * 7.7), colorFlash, cFlash) * hexBokeh(uv, cs, 0.009, pulsePow * cFade * 1.8 * (1.0 + treble * 0.4));
    }
  }

  if (u.zoom_config.w > 0.5) {
    let mUV = vec2<f32>(u.zoom_config.y - 0.5, 0.5 - u.zoom_config.z)*res/min(res.x,res.y); // pointer y is top-down, shader rows are bottom-up
    let mAge = fract(time*1.1)*3.5;
    if (mAge > 0.5) {
      let mb = mAge-0.5;
      let pulse = strobePulse(mb, flashRate, 0.0);
      col += flashColor(time*0.1, colorFlash, pulse*pulsePow) * hexBokeh(uv, mUV, 0.06+pulse*0.05, 2.0);
      for (var k = 0; k < 25; k = k + 1) {
        let ang = f32(k)/25.0*TAU;
        let sp = sparkPos(mUV, vec2<f32>(cos(ang),sin(ang))*0.4*pulsePow, mb, GRAVITY);
        let sparkFlash = strobePulse(mb, flashRate, f32(k) * 0.251327 * TAU);
        col += flashColor(f32(k)*0.1, colorFlash, sparkFlash) * hexBokeh(uv, sp, 0.005, pulsePow);
      }
    }
  }

  // Rescue (2026-12-14): A keeps the firework light as linear HDR (the afterglow decays by `afterglow` per frame), and the sky is added on top.
  let light = max(col - sky, vec3<f32>(0.0));
  let hist = clamp(max(light * 0.6, prev * afterglow), vec3<f32>(0.0), vec3<f32>(8.0));
  col = acesToneMap((sky + hist) * 1.1);
  let alpha = clamp(length(col)*1.2+0.1, 0.12, 0.97);
  textureStore(dataTextureA, pixel, vec4<f32>(hist, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  let depthOut = clamp(dot(col, vec3<f32>(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
  textureStore(writeDepthTexture, pixel, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
}
