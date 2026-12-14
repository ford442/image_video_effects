// ═══════════════════════════════════════════════════════════════════
//  Kamuro Gold
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Upgraded: 2026-11-01, 2026-12-14
//  Ideas: independent twinkle per glitter; hang plateau then resume fall; dross fission satellites at twinkle peaks; charcoal cooling after the plateau; cloud sag; fine-mesh hang; willow threads under the cloud; tumbling leaf flash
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
  let d = length(uv - c);
  return (exp(-d*d/(r*r*0.55)) + 0.35*exp(-d/(r*4.0)))*i;
}
fn sparkPos(o: vec2<f32>, v: vec2<f32>, age: f32, g: f32) -> vec2<f32> {
  return o + v*age - vec2<f32>(0.0, g)*age*age*0.5;
}
fn kamuroPos(o: vec2<f32>, v: vec2<f32>, age: f32, fall: f32, hang: f32) -> vec2<f32> {
  // Hang plateau: freeze after hang time, then resume fall.
  let plateauStart = hang * 1.15;
  let plateauDur = 0.55 + hang * 0.35;
  let inPlat = step(plateauStart, age) * (1.0 - step(plateauStart + plateauDur, age));
  let after = step(plateauStart + plateauDur, age);
  var t = mix(age, plateauStart, inPlat);
  t = mix(t, plateauStart + (age - plateauStart - plateauDur), after);
  let hover = exp(-t*0.4)*hang*0.15;
  let drag = exp(-t*0.05);
  return o + vec2<f32>(v.x*drag + t*0.012, v.y*drag - fall*t*t*0.35 + hover);
}
fn goldCol(gold: f32, seed: f32, temp: f32) -> vec3<f32> {
  // temp: audio color temperature, -1 = deep amber ... +1 = cool silver
  let goldC = vec3<f32>(1.0, 0.82, 0.3);
  let silver = vec3<f32>(0.85, 0.9, 1.0);
  let warm = vec3<f32>(1.0, 0.6, 0.15);
  let silverMix = clamp(seed + temp*0.4, 0.0, 1.0);
  return mix(mix(goldC, silver, silverMix), warm, (1.0 - gold) * (0.3 - temp*0.12));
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
  // audio color temperature: bass warms toward amber, treble cools toward silver
  let audioTemp = clamp(treble*0.4 - bass*0.25, -1.0, 1.0);
  let density = mix(0.3, 1.0, u.zoom_params.x);
  let fallSpd = mix(0.15, 0.7, u.zoom_params.y);
  let goldMix = u.zoom_params.z;
  let hang = mix(0.3, 1.2, u.zoom_params.w);

  // ---- previous frame inputs (single sample each) ----
  let prev = textureLoad(dataTextureC, pixel, 0).rgb;
  let camera = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;

  // ---- night sky base ----
  var col = vec3<f32>(0.008, 0.006, 0.02);
  col += starField(uv);
  col += camera * 0.04;
  col += vec3<f32>(0.75, 0.82, 1.0)*step(0.994, hash2(floor(uv*140.0)))*0.45;

  var heat: f32 = 0.0;  // accumulated glitter energy -> generated depth

  // ---- kamuro gold cloud bursts ----
  for (var s: i32 = 0; s < 5; s = s + 1) {
    let si = f32(s);
    let seed = hash1(si*37.0 + 3.0);
    let cycle = 3.2 * (0.9 + seed * 0.3);
    let birth = floor((time * 0.5 + seed * 2.5) / cycle) * cycle - seed * 2.5;
    let age = time - birth;
    if (age < 0.0 || age > 10.0) { continue; }

    let bx = (seed - 0.5) * 1.5;
    let by = -0.75;
    let bDelay = 1.4 + seed * 0.5;
    let bAge = max(0.0, age - bDelay);
    let energy = (0.6 + bass * 0.5) * density;
    if (energy < 0.01) { continue; }

    // ascending rocket trail
    if (age < bDelay) {
      let y = mix(by, by + 1.3, (age / bDelay) * (age / bDelay));
      col += vec3<f32>(1.0, 0.85, 0.4) * softGlow(uv, vec2<f32>(bx, y), 0.01, energy * 2.2);
      heat += softGlow(uv, vec2<f32>(bx, y), 0.035, energy) * 0.4;
    }

    // dense glitter cloud
    if (bAge > 0.0 && bAge < 9.0) {
      let center = vec2<f32>(bx, by + 1.3);
      let fade = smoothstep(8.5, 1.0, bAge);

      // HDR core glow: white-gold overbright center (values >1.0 pre-tonemap)
      let flash = exp(-bAge * 7.0) * energy * hexBokeh(uv, center, 0.08, 2.6 + bass);
      col += vec3<f32>(1.0, 0.93, 0.62) * flash;
      heat += flash * 0.8;

      // ── Idea 1: cloud sag — the haze drops with the glitter after the hang
      let sag = fallSpd * max(0.0, bAge - hang * 1.15) * 0.12;
      let hazeCenter = center - vec2<f32>(0.0, sag);
      let haze = exp(-length(uv - hazeCenter) * 2.2) * fade * energy;
      col += vec3<f32>(1.0, 0.78, 0.35) * haze * (0.12 + density*0.06 + mids*0.05);
      heat += haze * 0.12;

      // ── Willow threads: a few long strands, slower than the glitter.
      for (var w: i32 = 0; w < 8; w = w + 1) {
        let ws = hash1(si * 11.0 + f32(w) * 2.2);
        let threadAge = max(0.0, bAge - hang * 0.35);
        let threadTip = center + vec2<f32>((ws - 0.5) * 0.22 * energy, -0.03 - fallSpd * threadAge * threadAge * 0.2);
        let threadMid = mix(center, threadTip, 0.55);
        let threadGlow = softGlow(uv, threadMid, 0.005, fade * energy * 0.7) + softGlow(uv, threadTip, 0.004, fade * energy * 0.55);
        col += goldCol(goldMix, ws, audioTemp) * threadGlow;
        heat += threadGlow * 0.12;
      }

      let plateauEnd = hang * 1.15 + 0.55 + hang * 0.35;
      let n = i32(50.0 + density*80.0 + bass*20.0);
      for (var j: i32 = 0; j < n; j = j + 1) {
        let jf = f32(j);
        let js = hash1(si*89.0 + jf*2.7);
        let js2 = hash1(si*23.0 + jf*5.3);
        let ang = js * TAU;
        let spd = (0.2 + js2*0.35) * energy;
        let vel = vec2<f32>(cos(ang)*spd*0.5, js2*spd*0.8 + 0.1);
        let sp = kamuroPos(center, vel, bAge, fallSpd, hang);
        // Idea 4 — charcoal cooling: after the plateau, glitter cools to dull red and shrinks.
        let charcoalCool = smoothstep(plateauEnd, plateauEnd + 2.6 + js2, bAge);
        // ── Idea 2: fine-mesh hang — a longer hang is a smaller flake
        let mesh = mix(1.15, 0.42, clamp((hang - 0.3) / 0.9, 0.0, 1.0));
        let sz = (0.003 + js*0.003) * mesh * (1.0 - 0.45 * charcoalCool);

        // main glitter spark (audio temperature shifts gold <-> silver)
        let g = softGlow(uv, sp, sz, fade*energy*(0.7 + js2*0.5)*(1.0 - 0.55 * charcoalCool));
        // Independent twinkle per glitter (not one shell pulse).
        let tw = pow(max(0.5 + 0.5 * sin(bAge * mix(7.0, 18.0, js) + js * 17.3), 0.0), 8.0);
        let glitterCol = mix(goldCol(goldMix, js, audioTemp), vec3<f32>(0.85, 0.26, 0.05), charcoalCool);
        col += glitterCol * g * (0.28 + 0.72 * tw) * (0.8 + treble*0.5);
        // ── Leaf flash: a narrow tumble spike, sharper than the twinkle.
        let leaf = pow(clamp(sin(bAge * (1.8 + js * 2.0) + js * 9.0), 0.0, 1.0), 28.0);
        col += vec3<f32>(1.0, 0.95, 0.75) * g * leaf * (1.0 - charcoalCool) * 0.55;
        // white-hot HDR spark core: quadratic falloff pushes brights >1.0
        col += vec3<f32>(1.0, 0.96, 0.82) * g * g * 0.9 * (1.0 - charcoalCool);
        heat += g * 0.3;

        // Idea 3 — dross fission: each twinkle peak spits three satellite flitter sparks.
        if (tw > 0.35 && charcoalCool < 0.9) {
          let drossFission = (tw - 0.35) * fade * energy * (1.0 - charcoalCool);
          for (var d: i32 = 0; d < 3; d = d + 1) {
            let da = js2 * TAU + f32(d) * TAU / 3.0 + bAge * 1.7;
            let dp = sp + vec2<f32>(cos(da), sin(da)) * (0.006 + tw * 0.012);
            col += vec3<f32>(1.0, 0.92, 0.7) * softGlow(uv, dp, sz * 0.45, drossFission * 0.9);
          }
        }

        // micro glitter trail
        if (treble > 0.25) {
          let trail = kamuroPos(center, vel, max(0.0, bAge - 0.15), fallSpd, hang);
          col += vec3<f32>(0.9, 0.95, 1.0) * softGlow(uv, trail, sz*0.7, treble*fade*0.4);
        }
      }
    }
  }

  // ---- mouse-triggered kamuro shower ----
  if (u.zoom_config.w > 0.5) {
    let mAge = fract(time * 0.6) * 5.0;
    if (mAge > 0.8) {
      let mb = mAge - 0.8;
      let mFade = smoothstep(4.5, 0.5, mb);
      let n = i32(60.0 * density);
      for (var k: i32 = 0; k < n; k = k + 1) {
        let ks = hash1(f32(k)*1.9);
        let ang = ks * TAU;
        let vel = vec2<f32>(cos(ang), 0.3 + ks*0.4) * 0.3;
        let sp = kamuroPos(mouseUV, vel, mb, fallSpd, hang);
        let mGlow = softGlow(uv, sp, 0.004, mFade);
        col += goldCol(goldMix, ks, audioTemp) * mGlow;
        heat += mGlow * 0.3;
      }
    }
  }

  // ---- temporal blend, atmosphere, split-tone grade & tone map ----
  let trailDecay = mix(0.9, 0.97, hang);
  col = mix(prev * trailDecay, col, 0.25);

  // generated depth: dense glitter cores are near, empty sky is far
  let depth = clamp(1.0 - exp(-heat * 1.5), 0.0, 1.0) * 0.85;
  // depth fog: cool atmospheric haze settles where no glitter heat reaches
  col += vec3<f32>(0.008, 0.010, 0.026) * (1.0 - depth);
  // split-tone grade: cool night shadows, warm golden highlights
  let lum = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  col *= mix(vec3<f32>(1.0), vec3<f32>(1.06, 1.0, 0.9), clamp(lum, 0.0, 1.0) * (0.5 + bass*0.2));
  col = acesToneMap(col * 1.15);

  let alpha = clamp(length(col) * 1.2 + 0.1, 0.12, 0.97);
  textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
  textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
