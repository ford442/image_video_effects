// ═══════════════════════════════════════════════════════════════════
//  Fan Shell Spread
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-07-05
//  Upgraded: 2026-10-27, 2026-12-14
//  Ideas: sector color handoff; falling silver fan fringe; fan frame (the two guard ribs are drawn as gold sticks from the hub, on a gold rivet); ignition front (each ray flares white-hot as the unfolding sweep lights it); pendant tassel (a gold cord hangs from the hub and sways beneath the open fan)
//  Retained: peacock eyes; two-row palmette; unfolding sweep; gold guard ribs
//  A packing: HDR afterglow history (linear light, not tone-mapped); ACES on writeTexture only
//  Rescue (2026-12-14): (1) the tone-mapped colour was stored in A and mixed back through C, then tone-mapped again: the iteration has a stable fixed point near
//       0.5, so any lit pixel froze there and never faded (with the light off after 3 s, 38 % of pixels were still above 0.1 five seconds later); the afterglow is now
//       kept as HDR light and the sky is added on top, so the camera term no longer ghosts.
//       (2) the held pointer's fan was mirrored in y (pointer y is top-down, shader rows are bottom-up).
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
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}
fn softGlow(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = length(uv - c);
  return (exp(-d*d/(r*r*0.5)) + 0.3*exp(-d/(r*3.0)))*i;
}
// Ballistic arc with linear drag: a = -k*v + g_down. k -> 0 recovers ideal arc.
fn sparkPos(o: vec2<f32>, v: vec2<f32>, age: f32, g: f32, k: f32) -> vec2<f32> {
  let kk = max(k, 0.001);
  let ek = (1.0 - exp(-kk * age)) / kk;
  let gy = g * (age - ek) / kk;
  return o + v * ek - vec2<f32>(0.0, gy);
}
// Temporal-coherent shell wind: smoothly evolving 2D gust per burst center.
fn shellWind(center: vec2<f32>, time: f32, seed: f32) -> vec2<f32> {
  let q = center * 2.7 + vec2<f32>(seed * 13.7, seed * 7.1);
  let wx = valueNoise(q + vec2<f32>(time * 0.23, 0.0)) - 0.5;
  let wy = valueNoise(q + vec2<f32>(5.2, 1.3) - vec2<f32>(0.0, time * 0.17)) - 0.5;
  return vec2<f32>(wx, wy);
}
// Per-spark flutter: tiny coherent wobble so trails are not ruler-straight.
fn flutter(seed: f32, age: f32) -> vec2<f32> {
  let p = vec2<f32>(seed * 31.4, age * 1.9);
  return vec2<f32>(valueNoise(p), valueNoise(p + vec2<f32>(9.3, 4.7))) - vec2<f32>(0.5);
}
fn palette(t: f32) -> vec3<f32> {
  let h = fract(t);
  let r = abs(h*6.0 - 3.0) - 1.0;
  let g = abs(h*6.0 - 2.0) - 1.0;
  let b = abs(h*6.0 - 4.0) - 1.0;
  return clamp(vec3<f32>(r, g, b), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn starField(uv: vec2<f32>, time: f32) -> vec3<f32> {
  let id = floor(uv*160.0);
  let h = hash2(id);
  let twinkle = 0.55 + 0.45 * sin(time * (1.5 + h * 2.5) + h * TAU * 7.0);
  return vec3<f32>(0.8, 0.9, 1.0)*step(0.992, h)*0.35*twinkle;
}
fn hexBokeh(uv: vec2<f32>, c: vec2<f32>, r: f32, i: f32) -> f32 {
  let d = uv - c;
  let q = vec2<f32>(d.x*1.2 + d.y*0.6, d.y);
  return softGlow(uv, c, r, i)*(0.7 + 0.3*smoothstep(r*0.5, r*1.5, length(q)));
}

fn fanColor(baseHue: f32, fanT: f32, age: f32) -> vec3<f32> {
  let handoff = smoothstep(fanT + 0.5, fanT + 0.85, age * 0.65);
  return mix(palette(baseHue), palette(baseHue + 0.18 + fanT * 0.12), handoff * 0.35);
}

fn silverFringe(uv: vec2<f32>, tip: vec2<f32>, age: f32, seed: f32) -> f32 {
  let shed = smoothstep(0.3, 0.7, age) * (1.0 - smoothstep(1.4, 2.5, age));
  let offset = vec2<f32>((seed - 0.5) * 0.012, -0.02 - 0.035 * age);
  return softGlow(uv, tip + offset, 0.0025, shed)
    + softGlow(uv, tip + offset * 1.8, 0.002, shed * 0.5);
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
  let mouseUV = vec2<f32>(u.zoom_config.y - 0.5, 0.5 - u.zoom_config.z) * res / min(res.x, res.y); // pointer y is top-down, shader rows are bottom-up

  // ---- parameters & audio ----
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let fanAngle = mix(0.35, 1.55, u.zoom_params.x);
  let power = mix(0.45, 1.5, u.zoom_params.y);
  let density = mix(0.35, 1.1, u.zoom_params.z);
  let hueCycle = u.zoom_params.w;

  // ---- previous frame inputs (single sample each) ----
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0);

  // ---- night sky base ----
  var col = vec3<f32>(0.01, 0.008, 0.024);
  col += starField(uv, time);
  col += camera.rgb * camera.a * 0.04;
  let sky = col; // the base sky; everything added after it is firework light

  var heat: f32 = 0.0;  // accumulated spark energy -> generated depth

  // ---- fan shell bursts ----
  for (var s: i32 = 0; s < 7; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si * 31.0 + 3.0);
    let cycle = 6.0 + 2.1 * (0.85 + seed * 0.35);
    let age = fract(time * 0.7 / cycle + seed) * cycle;
    if (age < 0.0 || age > 6.0) { continue; }

    let bx = (seed - 0.5) * 1.55;
    let by = -0.78;
    let bDelay = 1.1 + seed * 0.45;
    let bAge = max(0.0, age - bDelay);
    let energy = power * (0.7 + bass * 0.6);
    if (energy < 0.01) { continue; }

    // ascending rocket trail
    if (age < bDelay) {
      let y = mix(by, by + 1.2, (age / bDelay) * (age / bDelay));
      let rocketGlow = softGlow(uv, vec2<f32>(bx, y), 0.009, energy * 2.0);
      col += vec3<f32>(1.0, 0.88, 0.55) * rocketGlow;
      heat += rocketGlow * 0.4;
    }

    // fan burst
    if (bAge > 0.0 && bAge < 5.5) {
      let center = vec2<f32>(bx, by + 1.22);
      let fade = smoothstep(5.0, 0.3, bAge);
      let halfFan = fanAngle * (0.5 + mids * 0.3);
      let wind = shellWind(center, time, seed);
      let windGain = 0.10 + mids * 0.06;

      // Idea 5 (cont.): the rivet the sticks turn on
      col += vec3<f32>(1.0, 0.8, 0.38) * softGlow(uv, center, 0.011, exp(-bAge * 0.6) * fade * energy * 1.3);
      // Idea 7: pendant tassel — a gold cord of beads hangs from the hub once the fan is open, sways at a constant rate, and ends in a splayed tuft
      let tlen = 0.22 * smoothstep(0.3, 1.6, bAge);
      for (var tk: i32 = 0; tk < 6; tk = tk + 1) {
        let tkf = f32(tk) / 5.0;
        let tsway = sin(time * 1.7 + seed * 6.0 + tkf * 2.4) * 0.012 * tkf;
        let tpos = center + vec2<f32>(tsway, -0.02 - tlen * tkf);
        col += vec3<f32>(1.0, 0.78, 0.34) * softGlow(uv, tpos, 0.007 - 0.002 * tkf, fade * energy * (1.5 - 0.6 * tkf) * smoothstep(0.3, 1.0, bAge));
      }
      for (var tf: i32 = -1; tf <= 1; tf = tf + 1) {
        let tuft = center + vec2<f32>(sin(time * 1.7 + seed * 6.0 + 2.4) * 0.012 + f32(tf) * 0.012, -0.02 - tlen - 0.018);
        col += vec3<f32>(1.0, 0.7, 0.28) * softGlow(uv, tuft, 0.0045, fade * energy * 1.0 * smoothstep(0.5, 1.4, bAge));
      }

      // core flash
      let flash = exp(-bAge * 10.0) * energy * hexBokeh(uv, center, 0.065, 1.5);
      col += vec3<f32>(1.0) * flash;
      heat += flash * 0.8;

      let n = i32(30.0 + density * 60.0);
      for (var j: i32 = 0; j < n; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si * 67.0 + jf * 3.1);
        let fanT = jf / f32(n) - 0.5;
        // Idea 3 — unfolding sweep: rays light edge to edge, direction alternates per shell
        let unfoldSweep = select(fanT + 0.5, 0.5 - fanT, (s % 2) == 1) * (0.25 + 0.2 * fanAngle);
        let rAge = bAge - unfoldSweep;
        if (rAge <= 0.0) { continue; }
        let ang = fanT * halfFan * PI + (js - 0.5) * 0.15;
        // Idea 2 — two-row palmette: even j = outer long ray, odd j = inner short
        let palmette = select(0.55, 1.0, (j % 2) == 0);
        // Idea 4 — guard-stick ribs: the two outermost rays are heavy gold frame sticks
        let guardRib = j == 0 || j == n - 1;
        let spd = (0.4 + js * 0.35) * energy * select(palmette, 1.1, guardRib);
        let vel = vec2<f32>(sin(ang) * spd, cos(ang) * spd * 0.7 + 0.15);
        // drag varies per spark: heavy sparks push through, light ones hang
        let dragK = select(0.08 + js * 0.30, 0.05, guardRib);
        var sp = sparkPos(center, vel, rAge, GRAVITY, dragK);
        // temporal-coherent wind advection grows with age^2 (gust integration)
        sp += wind * windGain * rAge * rAge;
        sp += flutter(js, rAge) * 0.012 * (0.3 + rAge * 0.4);

        if (guardRib) {
          let ribCol = vec3<f32>(1.0, 0.78, 0.32);
          for (var k: i32 = 0; k < 6; k = k + 1) {
            let kAge = max(0.0, rAge - f32(k) * 0.06);
            var rp = sparkPos(center, vel, kAge, GRAVITY, dragK);
            rp += wind * windGain * kAge * kAge;
            let ribGlow = softGlow(uv, rp, 0.006, fade * energy * (1.2 - f32(k) * 0.16));
            col += ribCol * ribGlow;
            heat += ribGlow * 0.3;
          }
          // ── Idea 5: fan frame — the guard rib is also a stick: a gold line from the hub to the spark, fading as the fan opens out
          let stick = sp - center;
          let toPx = uv - center;
          let hRaw = dot(toPx, stick) / max(dot(stick, stick), 1e-5);
          let hh = clamp(hRaw, 0.0, 0.85);
          let dStick = length(toPx - stick * hh);
          col += ribCol * exp(-dStick * 110.0) * (0.35 + 0.65 * hh) * (1.0 - smoothstep(0.55, 0.85, hRaw)) * smoothstep(0.0, 0.25, rAge) * exp(-rAge * 0.65) * fade * energy * 0.9;
        }

        // main spark
        let h = fract(js + hueCycle + time * 0.02);
        let sc = fanColor(h, fanT, rAge) * (0.85 + treble * 0.25);
        let glow = softGlow(uv, sp, 0.005 + js * 0.004, fade * energy * (0.85 + treble * 0.4));
        col += sc * glow;
        // Idea 6: ignition front — a ray flares white-hot the moment the unfolding sweep lights it, so a bright front runs edge to edge
        if (rAge < 0.7) {
          col += vec3<f32>(1.0, 0.95, 0.85) * softGlow(uv, sp, 0.009, fade * energy * 2.6 * exp(-rAge * 8.0));
        }
        heat += glow * 0.35;
        let fringe = silverFringe(uv, sp, rAge, js) * fade * energy * (0.4 + treble * 0.2);
        col += vec3<f32>(0.82, 0.9, 1.0) * fringe;
        heat += fringe * 0.25;

        // Idea 1 — peacock eye (ocellus): even rays, cooler node at mid-age
        let eyeGate = select(0.0, 1.0, (j % 2) == 0) * exp(-abs(rAge - 1.8) * 3.0);
        let eyeCol = mix(sc, vec3<f32>(0.32, 0.52, 0.95), 0.7);
        let eyeGlow = softGlow(uv, sp, 0.016, fade * energy * eyeGate * 0.85);
        col += eyeCol * eyeGlow;
        heat += eyeGlow * 0.25;

        // faint trailing echo, domain-warped by the same flutter field
        let echoAge = max(0.0, rAge - 0.08);
        var echo = sparkPos(center, vel, echoAge, GRAVITY, dragK);
        echo += wind * windGain * echoAge * echoAge;
        echo += flutter(js, echoAge) * 0.012 * (0.3 + echoAge * 0.4);
        col += sc * softGlow(uv, echo, 0.007, glow * 0.35);
      }
    }
  }

  // ---- mouse-triggered personal fan ----
  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time * 1.0) * 3.2;
    if (mAge > 0.6) {
      let mb = mAge - 0.6;
      let halfF = fanAngle * 0.6;
      let mFade = smoothstep(2.5, 0.1, mb);
      let mWind = shellWind(mouseUV, time, 0.77);
      for (var k: i32 = 0; k < 35; k = k + 1) {
        let fanT = f32(k) / 35.0 - 0.5;
        let ang = fanT * halfF * PI;
        let palmette = select(0.55, 1.0, (k % 2) == 0);
        let vel = vec2<f32>(sin(ang), cos(ang) * 0.6 + 0.2) * power * 0.5 * palmette;
        var sp = sparkPos(mouseUV, vel, mb, GRAVITY, 0.18);
        sp += mWind * 0.08 * mb * mb;
        let h = fract(f32(k) * 0.1 + hueCycle);
        let mGlow = softGlow(uv, sp, 0.006, mFade * power);
        let sc = fanColor(h, fanT, mb);
        col += sc * mGlow;
        heat += mGlow * 0.3;
        let fringe = silverFringe(uv, sp, mb, hash1(f32(k))) * mFade * power * (0.4 + treble * 0.2);
        col += vec3<f32>(0.82, 0.9, 1.0) * fringe;
        heat += fringe * 0.25;
        let eyeGate = select(0.0, 1.0, (k % 2) == 0) * exp(-abs(mb - 1.4) * 3.0);
        col += mix(sc, vec3<f32>(0.32, 0.52, 0.95), 0.7) * softGlow(uv, sp, 0.014, mFade * power * eyeGate * 0.7);
      }
    }
  }

  // ---- temporal blend & tone map ----
  // Rescue (2026-12-14): A keeps the firework light as linear HDR (decaying by 0.92 per frame), and the sky is added on top.
  let light = max(col - sky, vec3<f32>(0.0));
  let hist = clamp(max(light * 0.6, prev * 0.92), vec3<f32>(0.0), vec3<f32>(8.0));
  col = acesToneMap((sky + hist) * 1.1);

  let alpha = clamp(length(col) * 1.2 + 0.1, 0.12, 0.96);
  // generated depth: bright burst cores are near, empty sky is far
  let depth = clamp(1.0 - exp(-heat * 1.5), 0.0, 1.0) * 0.85;
  textureStore(dataTextureA, pixel, vec4<f32>(hist, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
