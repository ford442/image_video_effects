// Ring Shell — circular halo/donut burst fireworks
// Upgraded: 2026-10-25, 2026-12-14
// Ideas: Saturn tilt (inclined ellipse); empty core (no inner jewels); per-shell roll of the ring axis; far-side dimming of the back half; Cassini division; ring spokes; shepherd moons; inner ghost ring
// A packing: ACES display RGBA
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
  return (exp(-d*d/(r*r*0.45)) + 0.3*exp(-d/(r*2.5)))*i;
}
fn sparkPos(o: vec2<f32>, v: vec2<f32>, age: f32, g: f32) -> vec2<f32> {
  return o + v*age - vec2<f32>(0.0, g)*age*age*0.5;
}
fn palette(t: f32) -> vec3<f32> {
  let h = fract(t);
  let r = abs(h*6.0 - 3.0) - 1.0;
  let g = abs(h*6.0 - 2.0) - 1.0;
  let b = abs(h*6.0 - 4.0) - 1.0;
  return clamp(vec3<f32>(r, g, b), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn starField(uv: vec2<f32>) -> vec3<f32> {
  let id = floor(uv*160.0);
  let h = hash2(id);
  return vec3<f32>(0.8, 0.9, 1.0)*step(0.992, h)*0.35;
}
fn hexBokeh(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = uv - c;
  let q = vec2<f32>(d.x*1.2 + d.y*0.6, d.y);
  return softGlow(uv, c, r, i)*(0.7 + 0.3*smoothstep(r*0.5, r*1.5, length(q)));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  // ---- screen setup ----
  let pixel = vec2<i32>(gid.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel) - res*0.5) / min(res.x, res.y);
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  // zoom_config.yz is 0-1 canvas uv (y=0 top) — map into centered aspect space
  let mouseUV = (u.zoom_config.yz - vec2<f32>(0.5)) * res / min(res.x, res.y);

  // ---- parameters & audio ----
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let ringR = mix(0.2, 0.55, u.zoom_params.x);
  let thick = mix(0.02, 0.12, u.zoom_params.y);
  let count = mix(0.4, 1.2, u.zoom_params.z);
  let colorC = u.zoom_params.w;

  // ---- previous frame inputs (single sample each) ----
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;

  // ---- night sky base ----
  var col = vec3<f32>(0.01, 0.008, 0.025);
  col += starField(uv);
  col += camera * 0.04;
  col += vec3<f32>(0.8)*step(0.993, hash2(floor(uv*130.0)))*0.5;

  var heat: f32 = 0.0;  // accumulated spark energy -> generated depth

  // ---- ring shell bursts ----
  for (var s: i32 = 0; s < 7; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si*31.0 + 2.0);
    let cycle = 2.0 * (0.85 + seed * 0.35);
    // Repeat the opening 15s so the burn cannot walk past 6.5s and stay dark.
    // Bass shifts the launch phase; it does not scale the clock.
    let showTime = fract(time / 15.0) * 15.0;
    let birth = floor((showTime * 0.7 + bass * 0.9 + seed * 1.5) / cycle) * cycle - seed * 1.5;
    let age = showTime - birth;
    if (age < 0.0 || age > 6.5) { continue; }

    let bx = (seed - 0.5) * 1.6;
    let by = -0.78;
    let bDelay = 1.1 + seed * 0.5;
    let bAge = max(0.0, age - bDelay);
    let energy = (0.7 + bass * 0.6) * (1.0 + count * 0.3);
    if (energy < 0.01) { continue; }

    // ascending rocket trail
    if (age < bDelay) {
      let y = mix(by, by + 1.2, (age / bDelay) * (age / bDelay));
      col += vec3<f32>(1.0, 0.9, 0.6) * softGlow(uv, vec2<f32>(bx, y), 0.009, energy * 2.0);
      heat += softGlow(uv, vec2<f32>(bx, y), 0.03, energy) * 0.4;
    }

    // ring burst
    if (bAge > 0.0 && bAge < 5.5) {
      let center = vec2<f32>(bx, by + 1.25);
      let fade = smoothstep(5.0, 0.3, bAge);
      let expand = ringR * energy * (0.5 + bAge * 0.5);

      // HDR core flash: white-hot overbright center (values >1.0 pre-tonemap)
      let flash = exp(-bAge * 12.0) * energy * hexBokeh(uv, center, 0.06, 2.2 + bass);
      col += vec3<f32>(1.0, 0.97, 0.9) * flash;
      heat += flash * 0.8;

      // atmospheric burst haze: ambient halo tinted by this shell's hue
      let hazeHue = palette(colorC + si*0.13 + time*0.01);
      let haze = exp(-length(uv - center) * 2.6) * fade * energy;
      col += hazeHue * haze * (0.12 + mids*0.08);
      heat += haze * 0.12;

      // Idea 3 — per-shell roll: each ring's tilt axis is rotated its own way.
      let ringRoll = (hash1(si*13.0 + 5.0) - 0.5) * 1.5;
      let rollC = cos(ringRoll);
      let rollS = sin(ringRoll);
      let tilt = 0.48;
      let n = i32(40.0 + count * 50.0);
      for (var j: i32 = 0; j < n; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si*67.0 + jf*3.1);
        let ang = jf / f32(n) * TAU + (js - 0.5)*thick*3.0;
        // Saturn tilt: ring is an inclined ellipse, not a face-on circle.
        let flat = vec2<f32>(cos(ang), sin(ang) * tilt);
        let radial = vec2<f32>(flat.x * rollC - flat.y * rollS, flat.x * rollS + flat.y * rollC);
        // ── Idea: Cassini division — Thickness opens a dark gap between two ringlets ──
        let ringlet = select(1.0 - thick * 1.7, 1.0 + thick * 1.7, js > 0.5);
        let ringPos = center + radial * expand * ringlet;
        let vel = radial*(0.15 + js*0.1) + vec2<f32>(0.0, -0.05);
        let sp = sparkPos(ringPos, vel, bAge*0.3, 0.7 + bAge*0.2);

        // Empty core: only sparks on the halo (inside ringR-thick is dark).
        let coreR = max(expand - thick * 1.8, expand * 0.55);
        let onHalo = step(coreR, length(sp - center));

        // Idea 4 — far side: the back half of the inclined ring is dimmer and smaller.
        let farSide = smoothstep(-0.25, 0.45, sin(ang));
        // ── Idea: ring spokes — slow dark lanes rotating around this shell ──
        let spokeWave = clamp(0.5 + 0.5 * sin(ang * 5.0 + time * 0.35 + si), 0.0, 1.0);
        let spoke = spokeWave * spokeWave * spokeWave;
        let sideGain = mix(1.25, 0.45, farSide) * mix(0.42, 1.0, spoke);

        // main ring spark (Thickness also widens the glow kernel)
        let onRing = softGlow(uv, sp, (0.005 + js*0.003) * (0.75 + thick*3.0) * mix(1.0, 0.7, farSide), fade*energy*1.4*sideGain) * onHalo;
        col += palette(js + colorC + time*0.02) * onRing;
        // white-hot HDR spark core: quadratic falloff pushes brights >1.0
        col += vec3<f32>(1.0, 0.96, 0.88) * onRing * onRing * (1.1 + treble*0.5);
        heat += onRing * mix(0.5, 0.15, farSide);

        // faint secondary halo (outside only)
        let halo = softGlow(uv, center + radial*expand*1.25, 0.008, fade*energy*0.25) * onHalo;
        col += palette(js + colorC + 0.66) * halo;
        heat += halo * 0.15;
      }

      // Shepherd moons — two brighter sparks just outside the outer ringlet.
      for (var moon = 0; moon < 2; moon = moon + 1) {
        let moonf = f32(moon);
        let moonAng = hash1(si * 19.0 + moonf * 4.7) * TAU;
        let moonFlat = vec2<f32>(cos(moonAng), sin(moonAng) * tilt);
        let moonRad = vec2<f32>(
          moonFlat.x * rollC - moonFlat.y * rollS,
          moonFlat.x * rollS + moonFlat.y * rollC);
        let moonPos = center + moonRad * expand * (1.0 + thick * 1.7) * 1.06;
        let moonGlow = hexBokeh(uv, moonPos, 0.012, fade * energy * 1.7);
        col += vec3<f32>(1.0, 0.95, 0.78) * moonGlow;
        heat += moonGlow * 0.35;
      }

      // Inner ghost ring — a dim ellipse inside the inner ringlet, not a third spark loop.
      let rel = uv - center;
      let unrolled = vec2<f32>(rel.x * rollC + rel.y * rollS, -rel.x * rollS + rel.y * rollC);
      let plane = vec2<f32>(unrolled.x, unrolled.y / tilt);
      let ghostR = expand * (1.0 - thick * 1.7) * 0.78;
      let ghostBand = exp(-abs(length(plane) - ghostR) * 42.0);
      col += palette(colorC + si * 0.13 + 0.08) * ghostBand * fade * energy * 0.26;
      heat += ghostBand * fade * 0.05;
    }
  }

  // ---- mouse-triggered halo ----
  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time * 0.9) * 3.5;
    if (mAge > 0.8) {
      let mb = mAge - 0.8;
      let mFade = smoothstep(3.5, 0.2, mb);
      let n = i32(50.0);
      for (var k: i32 = 0; k < n; k = k + 1) {
        let ang = f32(k) / f32(n) * TAU;
        let r = ringR * (0.4 + mb * 0.6);
        let rp = mouseUV + vec2<f32>(cos(ang), sin(ang)*0.48)*r;
        let sp = sparkPos(rp, vec2<f32>(0.0, -0.1), mb, 0.5);
        let mGlow = softGlow(uv, sp, 0.006, mFade);
        col += palette(hash1(f32(k)) + colorC) * mGlow;
        heat += mGlow * 0.3;
      }
    }
  }

  // ---- temporal blend, atmosphere, color temperature & tone map ----
  col = mix(prev * 0.92, col, 0.32);

  // generated depth: bright burst cores are near, empty sky is far
  let depth = clamp(1.0 - exp(-heat * 1.5), 0.0, 1.0) * 0.85;
  // depth fog: cool atmospheric haze settles where no burst heat reaches
  col += vec3<f32>(0.010, 0.013, 0.030) * (1.0 - depth);
  // audio-reactive color temperature: bass warms, treble cools
  let warmth = clamp(bass*0.5 - treble*0.35, -1.0, 1.0);
  col *= vec3<f32>(1.0 + 0.09*warmth, 1.0 + 0.015*warmth, 1.0 - 0.09*warmth);
  col = acesToneMap(col * 1.12);

  let alpha = clamp(length(col) * 1.2 + 0.1, 0.12, 0.96);
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
