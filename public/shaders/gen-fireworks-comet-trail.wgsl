// ═══════════════════════════════════════════════════════════════════
//  Comet Trail Shell
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-07-05
//  Upgraded: 2026-11-01, 2026-12-14
//  Ideas: ion tail along -velocity vs dust gravity-sag trail; coma halo around the head; disconnection kink; nucleus jets; bow shock; dust-tail sag; sodium tail between ion and dust; dust-tail striae
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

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
  return vec3<f32>(0.8, 0.9, 1.0)*step(0.992, hash2(floor(uv*160.0)))*0.35;
}
fn cometColor(t: f32, shift: f32) -> vec3<f32> {
  let h = fract(t+shift);
  return clamp(vec3<f32>(abs(h*6.0-3.0)-1.0, abs(h*6.0-2.0)-1.0, abs(h*6.0-4.0)-1.0), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel)-res*0.5)/min(res.x,res.y);
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let speed = mix(0.4, 1.4, u.zoom_params.x);
  let trailLen = mix(0.3, 0.95, u.zoom_params.y);
  let headBright = mix(0.5, 1.8, u.zoom_params.z);
  let colorShift = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;
  var col = vec3<f32>(0.01, 0.008, 0.022);
  col += starField(uv);
  col += camera * 0.04;

  for (var s: i32 = 0; s < 7; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si*43.0+5.0);
    let cycle = 2.0*(0.8+seed*0.4);
    // Silence keeps time * 0.7. Bass is a phase, not a faster clock.
    let birth = floor((time * 0.7 + bass * 0.4 + seed * 1.6) / cycle) * cycle - seed * 1.6;
    let age = time-birth;
    if (age < 0.0 || age > 5.5) { continue; }
    let bx = (seed-0.5)*1.6;
    let energy = speed*(0.7+bass*0.5)*headBright;
    if (energy < 0.01) { continue; }
    let angle = seed*TAU*0.3 + 0.2;
    let vel = vec2<f32>(sin(angle)*0.15, 1.0)*energy;
    let headPos = sparkPos(vec2<f32>(bx, -0.75), vel, age, 0.12);
    let fade = smoothstep(5.0, 0.2, age);
    let velLen = max(length(vel), 0.001);
    let ionDir = vel / velLen;

    col += vec3<f32>(1.0,0.95,0.85)*hexBokeh(uv, headPos, 0.012+energy*0.006, fade*energy*2.5);
    col += cometColor(seed, colorShift)*hexBokeh(uv, headPos, 0.008, fade*energy*1.2);
    // Idea 2 — coma halo, wider and dimmer than the hex core
    col += cometColor(seed, colorShift) * softGlow(uv, headPos, 0.048 + energy * 0.018, fade * energy * 0.32) * (0.7 + mids * 0.4);

    // Idea 1 — ion tail: straight anti-velocity streak (no gravity sag)
    let dHead = uv - headPos;
    let alongIon = dot(dHead, -ionDir);
    let perpIon = abs(dot(dHead, vec2<f32>(-ionDir.y, ionDir.x)));
    let ionLen = 0.18 + trailLen * 0.22;
    // Disconnection kink — the ion tail breaks and shifts along its length.
    let kink = step(0.62, fract(age * 0.37 + seed)) * 0.07;
    let alongK = alongIon - kink * step(0.08, alongIon);
    let ionTail = exp(-perpIon * 95.0) * exp(-abs(alongK - ionLen * 0.45) * 9.0) * step(0.0, alongK) * fade * energy;
    let gap = exp(-abs(alongIon - 0.08) * 40.0) * exp(-perpIon * 80.0);
    col += vec3<f32>(0.45, 0.78, 1.0) * ionTail * 0.55 * (1.0 - gap * kink * 8.0);
    // Nucleus jets — short spikes on the sunward side of the head.
    let jetAlong = dot(dHead, ionDir);
    let jet = exp(-abs(jetAlong - 0.035) * 55.0) * exp(-perpIon * 80.0) * step(0.0, jetAlong) * step(jetAlong, 0.07);
    col += vec3<f32>(1.0, 0.72, 0.32) * jet * fade * energy * 0.8;
    // ── Idea 1: bow shock — a thin arc ahead of the head, wider than the jets
    let ahead = dot(dHead, ionDir);
    let bowR = length(dHead - ionDir * 0.055);
    let bow = exp(-abs(bowR - 0.048) * 55.0) * smoothstep(0.12, 0.02, abs(ahead - 0.055)) * step(0.0, ahead);
    col += vec3<f32>(0.72, 0.86, 1.0) * bow * fade * energy * 0.42;
    // ── Sodium tail: a short yellow streak between the straight ion tail and straight down.
    let sodiumDir = normalize(-ionDir + vec2<f32>(0.0, -0.55));
    let alongNa = dot(dHead, sodiumDir);
    let perpNa = abs(dot(dHead, vec2<f32>(-sodiumDir.y, sodiumDir.x)));
    let sodium = exp(-perpNa * 70.0) * exp(-abs(alongNa - 0.09) * 14.0) * step(0.0, alongNa) * step(alongNa, 0.2);
    col += vec3<f32>(1.0, 0.82, 0.22) * sodium * fade * energy * 0.4;

    let trailSteps = i32(8.0 + trailLen*14.0);
    for (var t = 0; t < trailSteps; t = t + 1) {
      let tf = f32(t)/f32(trailSteps);
      let trailAge = max(0.0, age - tf*1.5);
      // ── Idea 2: dust-tail sag — older samples fall harder than the head
      let tPos = sparkPos(vec2<f32>(bx, -0.75), vel, trailAge, 0.12 + tf * 0.7);
      let tFade = fade*(1.0-tf)*(0.6+hash1(si+f32(t))*0.4);
      col += cometColor(seed+tf*0.3, colorShift) * hexBokeh(uv, tPos, 0.005+tf*0.004, tFade*energy*1.4);
      // ── Dust striae: synchronic bands beside the dust trail.
      let dustPerp = vec2<f32>(-ionDir.y, ionDir.x);
      let stria = tPos + dustPerp * sin(tf * 14.0 + seed * 6.0) * 0.014;
      col += cometColor(seed + tf * 0.3, colorShift) * hexBokeh(uv, stria, 0.003, tFade * energy * 0.22);
    }

    if (age > 0.5 && age < 4.0) {
      let n = i32(8.0 + treble*12.0);
      for (var j = 0; j < n; j = j + 1) {
        let js = hash1(si*61.0+f32(j)*4.1);
        let peelAge = max(0.0, age - 0.5 - js*0.8);
        let peelAng = js*TAU;
        let peelPos = headPos + vec2<f32>(cos(peelAng), sin(peelAng))*peelAge*0.2 - vec2<f32>(0.0, peelAge*peelAge*0.3);
        col += cometColor(js, colorShift)*hexBokeh(uv, peelPos, 0.004, fade*treble*0.7);
      }
    }

    if (age > 1.8 && age < 3.5) {
      let bAge = age-1.8;
      for (var b = 0; b < 14; b = b + 1) {
        let ang = f32(b)/14.0*TAU;
        let bp = headPos + vec2<f32>(cos(ang), sin(ang))*bAge*0.35*energy;
        col += cometColor(seed+f32(b)*0.05, colorShift)*hexBokeh(uv, bp, 0.005, exp(-bAge*2.0)*energy);
      }
    }
  }

  if (u.zoom_config.w > 0.5) {
    let mUV = (u.zoom_config.yz-vec2<f32>(0.5))*res/min(res.x,res.y);
    let mAge = fract(time*1.2)*3.0;
    let mVel = vec2<f32>(0.0, 1.0)*speed*headBright;
    let head = mUV + mVel*mAge;
    col += vec3<f32>(1.0)*hexBokeh(uv, head, 0.015, (1.0-mAge*0.4)*headBright);
    col += cometColor(0.2, colorShift) * softGlow(uv, head, 0.05, (1.0-mAge*0.4)*headBright*0.28);
    let mDir = vec2<f32>(0.0, 1.0);
    let mAlong = dot(uv - head, -mDir);
    let mPerp = abs((uv - head).x);
    col += vec3<f32>(0.45, 0.78, 1.0) * exp(-mPerp * 90.0) * exp(-abs(mAlong - 0.2) * 8.0) * step(0.0, mAlong) * (1.0 - mAge * 0.3) * 0.4;
    for (var t = 0; t < 10; t = t + 1) {
      let tf = f32(t)*0.12;
      col += cometColor(tf, colorShift)*hexBokeh(uv, head-mVel*tf, 0.006, (1.0-tf*3.0)*headBright);
    }
  }

  col = mix(prev*mix(0.88, 0.95, trailLen), col, 0.32);
  col = acesToneMap(col*1.08);
  let alpha = clamp(length(col)*1.2+0.1, 0.12, 0.96);
  let depth = clamp((alpha-0.12)/0.84, 0.0, 1.0)*0.85;
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
