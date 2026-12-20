// ═══════════════════════════════════════════════════════════════════
//  Roman Candle
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-01, 2026-12-14
//  Ideas: muzzle flash at the tube mouth; per-tube color sequence on starCol; interstitial gold fountain between shots; burnout gutter flicker; candle tube; apex report; colour-change stars (a star turns the next colour in the sequence just before the apex, with a white swell); shed sparks (every third star flicks gold sparks off on the way up); crossette split (every fourth apex spark forks in two)
//  A packing: ACES display RGBA
//  Rescue (2026-12-14): (1) the held pointer's candle and every click's candle were mirrored in y (pointer and ripple y are top-down, shader rows are bottom-up).
//       (2) the star's sway phase was age * (3 + 1.5 * mids), so every mids change shifted the sway of every star in flight (time x audio); the rate is fixed and mids already widens the sway.
//  Cost note (2026-12-14): starCol is now a branchless select chain with the same five colours and index (the colour change looks a second colour up per star).
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x*(2.51*x+0.03))/(x*(2.43*x+0.59)+0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn hash1(n: f32) -> f32 { return fract(sin(n*127.1)*43758.5453); }
fn softGlow(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = length(uv-c); return (exp(-d*d/(r*r*0.5))+0.35*exp(-d/(r*3.0)))*i;
}
// The same five colours and the same index as before, as branchless selects: the colour-change idea looks a second colour up per star, and a
// dynamically indexed local array is costly (SwiftShader spills it to memory).
fn starCol(i: f32) -> vec3<f32> {
  let k = i32(i*4.99) % 5;
  var c = vec3<f32>(1.0,0.5,0.9);
  c = select(c, vec3<f32>(0.3,1.0,0.5), k == 3);
  c = select(c, vec3<f32>(1.0,0.85,0.3), k == 2);
  c = select(c, vec3<f32>(0.2,0.75,1.0), k == 1);
  c = select(c, vec3<f32>(1.0,0.2,0.15), k == 0);
  return c;
}
// Mouse and ripple positions arrive as normalized canvas UVs. Convert them to
// this shader's centered, min-resolution coordinate space before launching.
fn normToCentered(p: vec2<f32>, res: vec2<f32>) -> vec2<f32> {
  return (p * res - res * 0.5) / min(res.x, res.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy); let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel)-res*0.5)/min(res.x,res.y);
  let time = u.config.x;
  let mouseUV = normToCentered(vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z), res); // pointer y is top-down, shader rows are bottom-up
  let fireRate = mix(0.3, 1.2, u.zoom_params.x);
  let starSize = mix(0.004, 0.014, u.zoom_params.y);
  let tubeSpread = mix(0.3, 1.0, u.zoom_params.z);
  let trailLen = mix(0.88, 0.96, u.zoom_params.w);
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let trebleDetail = clamp(treble, 0.0, 1.5);
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  var col = vec3<f32>(0.01, 0.008, 0.022);

  let numTubes = 6;
  for (var t = 0; t < numTubes; t = t + 1) {
    let tf = f32(t); let seed = hash1(tf*19.0+1.0);
    let tubeX = (seed-0.5)*1.8*tubeSpread;
    let tubeY = -0.82;
    let shotInterval = 0.35/fireRate;
    let numShots = i32(8.0+fireRate*10.0);
    for (var shot = 0; shot < numShots; shot = shot + 1) {
      let sf = f32(shot);
      let shotTime = sf*shotInterval + seed*0.5;
      let cycle = f32(numShots)*shotInterval + 1.5;
      let birth = floor(time/cycle)*cycle + shotTime;
      let age = time - birth;
      if (age < 0.0 || age > 3.5) { continue; }
      let energy = (0.7+bass*0.5)*(1.0+seed*0.2);
      let starY = tubeY + age*1.8*energy;
      let starPos = vec2<f32>(tubeX + sin(age*3.0+seed*10.0)*0.02*(1.0+mids), starY);
      // Idea 4 — burnout gutter: late stars flicker and shrink before they die.
      let gutter = smoothstep(1.8, 2.9, age + hash1(sf * 7.3 + seed) * 0.4);
      let gutterFlick = 0.5 + 0.5 * sin(age * (38.0 + seed * 20.0) + sf * 3.1);
      let fade = smoothstep(3.0, 0.1, age) * (1.0 - gutter * (1.0 - gutterFlick * gutterFlick));
      let sz = starSize*(1.0+bass*0.2)*(1.0 - 0.5 * gutter);
      // Per-tube color sequence: shot 0,1,2 cycle the existing starCol set.
      let seq = f32((shot + i32(seed * 4.0)) % 5) / 4.99;
      // ── Idea 7: colour-change star — it burns its first colour, blinks, and turns the next colour in the sequence before the apex
      let tChg = 1.05 + 0.2 * fract(sf * 0.7548 + seed * 3.1);
      let seq2 = f32((shot + i32(seed * 4.0) + 2) % 5) / 4.99;
      let sc = starCol(select(seq, seq2, age > tChg));       // the first colour before the change, the second after; the white flash below hides the switch
      // the change flash is the star's own glow swelling and whitening for a moment (no extra glow to evaluate)
      let flash = exp(-(age - tChg) * (age - tChg) * 60.0);
      col += mix(sc, vec3<f32>(1.0), 0.75 * flash) * softGlow(uv, starPos, sz * (1.0 + 3.0 * flash), fade*energy*(2.0 + 5.0 * flash));
      // Muzzle flash at the tube mouth on each shot.
      col += sc*softGlow(uv, vec2<f32>(tubeX, tubeY), sz*2.2, exp(-age*26.0)*energy*2.8);
      // Comet trail
      let trailSamples = 4 + i32(trebleDetail * 3.0);
      for (var tr = 1; tr <= trailSamples; tr = tr + 1) {
        let trf = f32(tr)*0.08;
        let trailPos = vec2<f32>(starPos.x, starY - trf*0.15);
        col += sc*softGlow(uv, trailPos, sz*0.6, fade*energy*(1.0-trf*0.8)*0.7);
      }
      // ── Idea 8: shed sparks — every third star flicks a gold spark off every 0.2 s on its way up; it arcs away, falls and dies before the next.
      // The star choice is per shot, not per pixel, so no pixels diverge; the hash has no sine in it.
      if (shot % 3 == 0 && age < 1.4) {
        let ev = floor(age / 0.2);
        let dtS = age - ev * 0.2;
        let tEv = ev * 0.2;
        let h2 = fract(ev * 0.6180 + sf * 0.3819 + tf * 0.137);
        let p0 = vec2<f32>(tubeX + sin(tEv * 3.0 + seed * 10.0) * 0.02 * (1.0 + mids), tubeY + tEv * 1.8 * energy);
        let shedP = p0 + vec2<f32>((h2 - 0.5) * 0.5 * dtS, (h2 * 0.1 - 0.05) * dtS - 1.2 * dtS * dtS);
        col += vec3<f32>(1.0, 0.75, 0.3) * softGlow(uv, shedP, starSize * 0.75, exp(-dtS * 11.0) * fade * energy * (3.0 + trebleDetail * 0.5) * step(0.1, tEv));
      }
      // Mini burst at apex
      if (age > 1.2 && age < 2.5) {
        let bAge = age-1.2;
        let burstY = tubeY + 1.2*energy;
        let burstC = vec2<f32>(tubeX, burstY);
        // ── Idea 2: apex report — a white pop ahead of the colored sparks
        col += vec3<f32>(1.0, 0.97, 0.9) * softGlow(uv, burstC, sz * 3.2, exp(-bAge * 16.0) * energy * 1.6);
        let burstSparks = 10 + i32(trebleDetail * 8.0);
        for (var sp = 0; sp < burstSparks; sp = sp + 1) {
          let ang = f32(sp)/f32(burstSparks)*TAU;
          let bp = burstC + vec2<f32>(cos(ang), sin(ang))*bAge*0.25*energy;
          col += sc*softGlow(uv, bp, sz*0.8, fade*exp(-bAge*2.0)*energy*0.8);
        }
        // ── Idea 9: crossette split — at 0.5 s every fourth apex spark forks: two children leave it at ±0.75 rad and the ring grows stars
        let split = bAge - 0.5;
        if (split > 0.0) {
          let cfade = fade * exp(-bAge * 2.0) * energy * 1.8;
          for (var sp = 0; sp < burstSparks; sp = sp + 4) {
            let ang = f32(sp)/f32(burstSparks)*TAU;
            let radial = vec2<f32>(cos(ang), sin(ang));
            let origin2 = burstC + radial * 0.5 * 0.25 * energy;
            let d1 = vec2<f32>(0.7317 * radial.x - 0.6816 * radial.y, 0.6816 * radial.x + 0.7317 * radial.y); // radial turned by +0.75 rad
            let d2 = vec2<f32>(0.7317 * radial.x + 0.6816 * radial.y, 0.7317 * radial.y - 0.6816 * radial.x); // and by -0.75 rad
            col += sc * softGlow(uv, origin2 + d1 * split * 0.2 * energy, sz * 0.7, cfade);
            col += sc * softGlow(uv, origin2 + d2 * split * 0.2 * energy, sz * 0.7, cfade);
          }
        }
      }
    }
    // Idea 3 — interstitial fountain: gold comp sparks between star ejections.
    let firing = fract(time / (f32(numShots)*shotInterval + 1.5)) * (f32(numShots)*shotInterval + 1.5) - seed*0.5;
    let shotPhase = fract(firing / shotInterval);
    let fountain = smoothstep(0.15, 0.3, shotPhase) * smoothstep(0.95, 0.8, shotPhase)
      * step(0.0, firing) * step(firing, f32(numShots)*shotInterval);
    if (fountain > 0.0) {
      for (var fk = 0; fk < 8; fk = fk + 1) {
        let fkf = f32(fk);
        let fh = hash1(tf*13.0 + fkf*7.7);
        let fAge = fract(time*2.6 + fh) * 0.3;
        let fAng = (fh - 0.5) * 0.7;
        let fv = vec2<f32>(sin(fAng), cos(fAng)) * (0.7 + fh*0.5) * (0.8 + bass*0.3);
        let fp = vec2<f32>(tubeX, tubeY) + fv*fAge - vec2<f32>(0.0, 1.6*fAge*fAge);
        col += vec3<f32>(1.0,0.72,0.28)*softGlow(uv, fp, starSize*0.35, fountain*(1.0 - fAge*3.0)*0.9);
      }
    }
    // ── Idea 1: candle tube — dark case behind the mouth, bright lip on the rim
    let tubeMask = exp(-abs(uv.x - tubeX) * 110.0)
      * smoothstep(tubeY - 0.16, tubeY - 0.03, uv.y)
      * smoothstep(tubeY + 0.008, tubeY - 0.004, uv.y);
    col = mix(col, vec3<f32>(0.015, 0.012, 0.01), tubeMask * 0.8);
    let lip = exp(-abs(uv.x - tubeX) * 95.0) * exp(-abs(uv.y - (tubeY + 0.012)) * 140.0);
    col += vec3<f32>(1.0, 0.78, 0.4) * lip * (0.45 + bass * 0.2);
    // Tube glow at base
    col += vec3<f32>(0.8,0.4,0.1)*softGlow(uv, vec2<f32>(tubeX, tubeY), 0.012, 0.4+treble*0.3);
  }
  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time*1.5);
    let shots = i32(5.0+fireRate*5.0);
    for (var s = 0; s < shots; s = s + 1) {
      let sa = f32(s)*0.15;
      if (mAge < sa || mAge > sa+0.4) { continue; }
      let localAge = mAge-sa;
      let sp = mouseUV + vec2<f32>(0.0, localAge*1.5);
      col += starCol(f32(s % 5) / 4.99)*softGlow(uv, sp, starSize*1.5, (1.0-localAge*2.5)*(0.8+bass));
      col += starCol(f32(s % 5) / 4.99)*softGlow(uv, mouseUV, starSize*2.0, exp(-localAge*22.0)*(0.8+bass));
    }
  }

  // Every click is a discrete personal Roman candle. Ripple timestamps make
  // the launch one-shot, unlike the held-fire cadence above.
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let clickAge = time - rp.z;
    if (clickAge < 0.0 || clickAge > 2.8) { continue; }
    let origin = normToCentered(vec2<f32>(rp.x, 1.0 - rp.y), res); // ripple y is top-down too
    let clickSeed = hash1(f32(ri) * 23.0 + rp.x * 71.0 + rp.y * 37.0);
    let clickShots = 4 + i32(fireRate * 3.0 + trebleDetail * 2.0);
    for (var cs = 0; cs < clickShots; cs = cs + 1) {
      let localAge = clickAge - f32(cs) * 0.10;
      if (localAge < 0.0 || localAge > 1.7) { continue; }
      let jitter = hash1(clickSeed * 91.0 + f32(cs) * 17.0) - 0.5;
      let energy = 0.85 + bass * 0.45 + trebleDetail * 0.12;
      let launch = origin + vec2<f32>(jitter * 0.08, localAge * 0.75 * energy);
      let clickFade = smoothstep(1.7, 0.05, localAge);
      let clickColor = starCol(f32((cs + i32(clickSeed * 4.0)) % 5) / 4.99);
      col += clickColor * softGlow(uv, launch, starSize * 1.2, clickFade * energy * 1.4);
      col += clickColor * softGlow(uv, origin, starSize * 2.0, exp(-localAge * 24.0) * energy * 2.2);
      let glitterCount = 3 + i32(trebleDetail * 4.0);
      for (var gs = 0; gs < glitterCount; gs = gs + 1) {
        let ga = hash1(f32(gs) * 31.0 + clickSeed) * TAU;
        let gp = launch + vec2<f32>(cos(ga), sin(ga)) * localAge * 0.035;
        col += clickColor * softGlow(uv, gp, starSize * 0.45,
          clickFade * (0.2 + trebleDetail * 0.25));
      }
    }
  }
  col = mix(prev*trailLen, col, 0.35);
  let dust = step(0.987-treble*0.03, hash1(dot(uv, vec2<f32>(127.1,311.7))+time*8.0));
  col += vec3<f32>(0.7,0.85,1.0)*dust*treble*0.5;
  col = acesToneMap(col*1.08);
  let alpha = clamp(length(col)*1.1+0.14, 0.14, 0.96);
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  let depthOut = clamp(dot(col, vec3<f32>(0.299, 0.587, 0.114)) * 0.95, 0.0, 1.0);
  textureStore(writeDepthTexture, pixel, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
}
