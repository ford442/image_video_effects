// ═══════════════════════════════════════════════════════════════════
//  Crossette Split
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Upgraded: 2026-11-01, 2026-12-14
//  Ideas: parent star then four-way fork at splitDelay; split-instant X flash; parent comet sheath; split stagger; broken core; axis ghost; pistil at the fork; charcoal stem behind each parent star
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
fn armColor(arm: f32, hue: f32) -> vec3<f32> {
  let cols = array<vec3<f32>, 4>(
    vec3<f32>(1.0,0.2,0.15), vec3<f32>(0.2,0.8,1.0),
    vec3<f32>(1.0,0.85,0.3), vec3<f32>(0.3,1.0,0.5));
  let i = i32(arm) % 4;
  return mix(cols[i], cols[(i+1)%4], hue);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel)-res*0.5)/min(res.x,res.y);
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let mouseUV = (u.zoom_config.yz-vec2<f32>(0.5))*res/min(res.x,res.y);
  let power = mix(0.45, 1.5, u.zoom_params.x);
  let splitDly = mix(0.15, 0.7, u.zoom_params.y);
  let armSpread = mix(0.2, 0.55, u.zoom_params.z);
  let hueShift = u.zoom_params.w;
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
    let seed = hash1(si*41.0+5.0);
    let cycle = 2.3*(0.8+seed*0.4);
    let birth = floor((time*0.65+seed*1.8)/cycle)*cycle-seed*1.8;
    let age = time-birth;
    if (age < 0.0 || age > 7.0) { continue; }
    let bx = (seed-0.5)*1.55;
    let by = -0.78;
    let bDelay = 1.2+seed*0.4;
    let bAge = max(0.0, age-bDelay);
    let energy = power*(0.75+bass*0.65);
    if (energy < 0.01) { continue; }

    if (age < bDelay) {
      let y = mix(by, by+1.2, (age/bDelay)*(age/bDelay));
      col += vec3<f32>(1.0,0.88,0.55)*softGlow(uv, vec2<f32>(bx,y), 0.009, energy*2.0);
    }
    if (bAge > 0.0 && bAge < 6.0) {
      let center = vec2<f32>(bx, by+1.22);
      let fade = smoothstep(5.5, 0.3, bAge);
      col += vec3<f32>(1.0)*exp(-bAge*11.0)*energy*2.0*hexBokeh(uv, center, 0.065, 1.0);

      let splitBase = splitDly*(0.7+mids*0.3);
      for (var a = 0; a < 4; a = a + 1) {
        let af = f32(a);
        // Split stagger — each cardinal arm forks a few milliseconds later.
        let splitT = splitBase + af * 0.05 * (0.65 + seed * 0.5);
        let armAge = max(0.0, bAge - splitT);
        let armAng = af*PI*0.5 + seed*0.2;
        let armDir = vec2<f32>(cos(armAng), sin(armAng));
        let parentVel = armDir * armSpread * energy * 1.15;
        let parentAge = min(bAge, splitT);
        let parentPos = sparkPos(center, parentVel, parentAge, GRAVITY);
        // ── Idea 1: broken core — the parent star goes dark once this arm forks
        let broken = exp(-armAge * 9.0);
        col += armColor(af, hueShift)*hexBokeh(uv, parentPos, 0.008, fade*energy*1.4*exp(-parentAge*1.2)*broken);
        // Parent comet sheath — stretch the traveling star back along its velocity.
        let cometTail = parentPos - armDir * min(parentAge, 0.22) * 0.42 * energy;
        col += armColor(af, hueShift)*hexBokeh(uv, mix(cometTail, parentPos, 0.35), 0.006, fade*energy*0.65*broken);
        col += armColor(af, hueShift)*hexBokeh(uv, mix(cometTail, parentPos, 0.7), 0.007, fade*energy*0.9*broken);
        // ── Charcoal stem: what the parent leaves once it goes dark.
        let stem = parentPos - armDir * 0.045 * energy;
        col += vec3<f32>(0.28, 0.16, 0.08) * hexBokeh(uv, stem, 0.006, fade * energy * 0.4 * (1.0 - broken));
        // ── Idea 2: axis ghost — the cross stays as a thin line after the fork
        let axisPerp = abs(dot(uv - center, vec2<f32>(-armDir.y, armDir.x)));
        let axisAlong = dot(uv - center, armDir);
        let axisGhost = exp(-axisPerp * 70.0) * exp(-max(axisAlong, 0.0) * 2.4) * step(0.0, axisAlong) * step(axisAlong, 0.55) * step(0.02, armAge);
        col += armColor(af, hueShift) * axisGhost * fade * 0.22;

        if (armAge > 0.0) {
          let fork = sparkPos(center, parentVel, splitT, GRAVITY);
          // Split-instant X flash at the fork.
          let xFlash = exp(-armAge * 22.0) * energy;
          let xArm = armDir * 0.045;
          let xPerp = vec2<f32>(-armDir.y, armDir.x) * 0.045;
          col += vec3<f32>(1.0, 0.97, 0.9) * xFlash * (
            hexBokeh(uv, fork, 0.035, 1.6) +
            hexBokeh(uv, fork + xArm, 0.012, 1.0) +
            hexBokeh(uv, fork - xArm, 0.012, 1.0) +
            hexBokeh(uv, fork + xPerp, 0.012, 1.0) +
            hexBokeh(uv, fork - xPerp, 0.012, 1.0)
          );
          let n = i32(18.0+power*20.0);
          for (var j = 0; j < n; j = j + 1) {
            let jf = f32(j);
            let js = hash1(si*53.0+af*17.0+jf*2.3);
            let subAng = armAng + (jf/f32(n)-0.5)*1.2;
            let spd = (0.3+js*0.4)*energy;
            let sp = sparkPos(fork, vec2<f32>(cos(subAng),sin(subAng))*spd, armAge, GRAVITY);
            col += armColor(af, hueShift+js*0.2)*hexBokeh(uv, sp, 0.005+js*0.003, fade*energy*(0.85+treble*0.4));
          }
        }
      }
      // ── Pistil: a tight, slower burst of a second colour at the heart of the cross.
      let pistilAge = max(0.0, bAge - splitBase);
      if (pistilAge > 0.0) {
        for (var p = 0; p < 8; p = p + 1) {
          let ps = hash1(si * 19.0 + f32(p) * 3.1);
          let pang = ps * TAU;
          let pistil = sparkPos(center, vec2<f32>(cos(pang), sin(pang)) * 0.14 * energy, pistilAge, GRAVITY * 0.35);
          col += vec3<f32>(1.0, 0.42, 0.72) * hexBokeh(uv, pistil, 0.0045, fade * energy * 0.5);
        }
      }
    }
  }

  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time*0.85)*3.8;
    if (mAge > 0.7) {
      let mb = mAge-0.7;
      let mSplitBase = splitDly*(0.7+mids*0.3);
      for (var a = 0; a < 4; a = a + 1) {
        let af = f32(a);
        let mSplit = mSplitBase + af * 0.05;
        let mArmAge = max(0.0, mb - mSplit);
        let dir = vec2<f32>(cos(af*PI*0.5), sin(af*PI*0.5));
        let parentVel = dir * armSpread * power * 1.15;
        let parentAge = min(mb, mSplit);
        let parentPos = sparkPos(mouseUV, parentVel, parentAge, GRAVITY);
        let broken = exp(-mArmAge * 9.0);
        col += armColor(af, hueShift)*hexBokeh(uv, parentPos, 0.008, smoothstep(3.0,0.2,mb)*power*broken);
        let cometTail = parentPos - dir * min(parentAge, 0.22) * 0.42 * power;
        col += armColor(af, hueShift)*hexBokeh(uv, mix(cometTail, parentPos, 0.55), 0.006, smoothstep(3.0,0.2,mb)*power*0.7*broken);
        let mPerp = abs(dot(uv - mouseUV, vec2<f32>(-dir.y, dir.x)));
        let mAlong = dot(uv - mouseUV, dir);
        let axisGhost = exp(-mPerp * 70.0) * exp(-max(mAlong, 0.0) * 2.4) * step(0.0, mAlong) * step(mAlong, 0.55) * step(0.02, mArmAge);
        col += armColor(af, hueShift) * axisGhost * smoothstep(3.0, 0.2, mb) * 0.22;
        if (mArmAge > 0.0) {
          let fork = sparkPos(mouseUV, parentVel, mSplit, GRAVITY);
          col += vec3<f32>(1.0)*exp(-mArmAge*22.0)*power*hexBokeh(uv, fork, 0.03, 1.4);
          for (var j = 0; j < 20; j = j + 1) {
            let ang = f32(a)*PI*0.5 + (f32(j)/20.0-0.5)*1.0;
            let sp = sparkPos(fork, vec2<f32>(cos(ang),sin(ang))*0.5*power, mArmAge, GRAVITY);
            col += armColor(af, hueShift)*hexBokeh(uv, sp, 0.006, smoothstep(3.0,0.2,mb)*power);
          }
        }
      }
    }
  }

  col = mix(prev*0.925, col, 0.32);
  col = acesToneMap(col*1.1);
  let alpha = clamp(length(col)*1.2+0.1, 0.12, 0.96);
  let depth = clamp((alpha-0.12)/0.84, 0.0, 1.0)*0.85;
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
