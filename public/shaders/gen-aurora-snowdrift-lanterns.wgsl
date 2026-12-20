// ═══════════════════════════════════════════════════════════════════
//  Aurora Snowdrift Lanterns
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: multi-curtain northern lights (three folded curtains with ray striations,
//         green at the lower hem and violet above, swaying on bass); warm paper
//         lanterns (ribbed paper bodies with a hot core and a soft halo, bobbing at
//         three depths over the drifts, flickering with the treble); subsurface glow
//         (each lantern lights the snow below it from the inside, warm at the crest and
//         reddening deeper in); sculpted drifts (four wind-cut ridges, sky-lit crests,
//         blue hollows, frost glints); bokeh snow (three layers of defocused motes
//         drifting down, tinted by the lanterns they pass); the hero lantern (hold to
//         drag it, it springs after the pointer and floats where you let go); ember
//         lanterns (each click releases a small lantern that rises and fades).
//  A packing: texel (0,0) = hero lantern state (position x + 1, position y + 1,
//             velocity x, velocity y) in screen uv; 0 = not yet placed. Every other
//             texel holds the displayed colour and is never read back.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Lanterns  how many lanterns float and how bright they burn
//    p2 Aurora    curtain brightness and height
//    p3 Snowfall  bokeh snow density
//    p4 Glow      how far the lantern light spreads inside the snow
//  Pointer: hold to drag the hero lantern; click to release a rising ember lantern.
//  Audio: bass sways the curtains (a bounded phase offset), mids brighten them,
//  treble flickers the lantern flames.
//
//  Screen space is `scr` (y = 0 at the top). The generator stage shows storage row
//  0 at the bottom, so scr flips storage y; pointer and click uv are already in scr.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const SNOW_TAU: f32 = 6.2831853;
const SNOW_LANTERNS: i32 = 7;
const SNOW_EMBERS: u32 = 8u;
const SNOW_LAYERS: i32 = 4;
const PAPER = vec3<f32>(1.0, 0.42, 0.12);
const FLAME = vec3<f32>(1.0, 0.78, 0.38);

fn snowAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn snowLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn snowHash(p: vec2<f32>) -> f32 {
  // Integer avalanche hash on the float bits: no lattice period, same on every GPU.
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn snowNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = snowHash(i);
  let b = snowHash(i + vec2<f32>(1.0, 0.0));
  let c = snowHash(i + vec2<f32>(0.0, 1.0));
  let d = snowHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn snowFbm(p: vec2<f32>) -> f32 {
  return 0.55 * snowNoise(p) + 0.3 * snowNoise(p * 2.03 + vec2<f32>(3.1, 1.7)) + 0.15 * snowNoise(p * 4.07 + vec2<f32>(7.3, 5.9));
}

// Crest height (scr y) of drift layer j at x. Layer 0 is farthest.
fn snowCrest(x: f32, j: i32) -> f32 {
  let jf = f32(j);
  return 0.6 + 0.085 * jf
    + 0.03 * sin(x * (2.2 + 1.1 * jf) * SNOW_TAU * 0.5 + jf * 2.1)
    + 0.045 * (snowFbm(vec2<f32>(x * (1.6 + 0.7 * jf) + jf * 5.3, jf)) - 0.5);
}

// Ambient lantern i: (x, y, size, depth layer) in scr, before bobbing.
fn snowLanternBase(i: i32, t: f32) -> vec4<f32> {
  let fi = f32(i);
  let h1 = snowHash(vec2<f32>(fi, 1.3));
  let h2 = snowHash(vec2<f32>(fi, 7.9));
  let layer = f32(i % 3);
  let x = fract(0.08 + fi * 0.618 + 0.025 * sin(t * 0.11 + fi * 1.7));
  let y = 0.4 + 0.12 * h1 + 0.06 * layer;
  let size = (0.034 + 0.014 * h2) * (0.6 + 0.3 * layer);
  return vec4<f32>(x, y, size, layer);
}

// A paper lantern at `c` (scr) of height `size`. Returns (emissive rgb, coverage).
fn snowLantern(scr: vec2<f32>, c: vec2<f32>, size: f32, aspect: f32, flick: f32, warmth: f32) -> vec4<f32> {
  let q = (scr - c) * vec2<f32>(aspect, 1.0) / max(size, 1e-4);
  let body = length(q / vec2<f32>(0.62, 0.78));
  var emit = vec3<f32>(0.0);
  var cover = 0.0;
  if (body < 1.0) {
    // Ribbed paper: horizontal ribs, bright core, deeper red toward the rim.
    let ribs = 0.82 + 0.18 * smoothstep(0.0, 0.25, abs(fract(q.y * 3.2) - 0.5));
    let core = 1.0 - body * body;
    let paperCol = mix(PAPER * 0.7, FLAME, core * core);
    emit = paperCol * (0.45 + 1.5 * core) * ribs * flick * warmth;
    cover = 1.0 - smoothstep(0.9, 1.0, body);
  }
  // Dark caps top and bottom.
  let cap = step(abs(q.x), 0.32) * (step(abs(q.y - 0.8), 0.06) + step(abs(q.y + 0.8), 0.06));
  if (cap > 0.0) {
    emit = vec3<f32>(0.05, 0.025, 0.015);
    cover = 1.0;
  }
  // Soft halo in the air around it.
  let halo = exp(-max(body - 0.9, 0.0) * 2.4) * 0.22 * (1.0 - cover);
  emit += PAPER * halo * flick * warmth;
  return vec4<f32>(emit, cover);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let t = u.config.x;

  let lanternAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let auroraAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let snowAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let glowAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // ── Hero lantern: a spring after the pointer while held, adrift otherwise.
  let hs = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var heroPos = vec2<f32>(0.5, 0.46);
  var heroVel = vec2<f32>(0.0);
  if (hs.x > 0.5) {
    heroPos = hs.xy - vec2<f32>(1.0);
    heroVel = hs.zw;
  }
  if (down) {
    heroVel = heroVel * 0.82 + (mouse - heroPos) * 0.06;
  } else {
    heroVel = heroVel * 0.9;
  }
  heroPos = clamp(heroPos + heroVel, vec2<f32>(0.02, 0.05), vec2<f32>(0.98, 0.95));

  // ── Sky and stars.
  let horizon = 0.6;
  var sky = mix(vec3<f32>(0.004, 0.008, 0.03), vec3<f32>(0.02, 0.06, 0.1), smoothstep(0.0, horizon + 0.1, scr.y));
  let starCell = floor(scr * vec2<f32>(aspect, 1.0) * 140.0);
  let sh = snowHash(starCell);
  let star = step(0.992, sh) * (0.5 + 0.5 * sin(t * 1.3 + sh * 40.0)) * (1.0 - smoothstep(0.3, horizon, scr.y));
  sky += vec3<f32>(0.7, 0.8, 1.0) * star * 0.6;

  // ── Aurora: three folded curtains. Bass sways them as a bounded phase offset.
  var aurora = vec3<f32>(0.0);
  let swayBass = 0.25 * min(bass, 1.6);
  for (var i = 0; i < 3; i++) {
    let fi = f32(i);
    let sway = 0.6 * sin(t * (0.09 + 0.03 * fi) + fi * 2.0) + swayBass * sin(fi * 1.7 + scr.x * 2.0);
    let fold = scr.x + 0.06 * sin(scr.x * (5.0 + fi * 2.0) + sway * 2.0 + t * 0.07) + 0.03 * sin(scr.x * 13.0 - t * 0.11 + fi);
    let hem = 0.2 + 0.09 * fi + 0.07 * (snowFbm(vec2<f32>(fold * 1.8 + fi * 4.1 + sway * 0.4, fi * 3.0)) - 0.5)
            + 0.03 * sin(fold * 4.0 + sway);
    let above = hem - scr.y;
    let tall = mix(0.08, 0.2, auroraAmt) * (1.0 + 0.3 * fi);
    let curtain = select(exp(above / 0.012), exp(-above / tall), above > 0.0);
    let rays = 0.45 + 0.55 * snowNoise(vec2<f32>(fold * (70.0 + 20.0 * fi), t * 0.25 + fi * 9.0));
    let tint = mix(vec3<f32>(0.15, 1.0, 0.45), vec3<f32>(0.55, 0.25, 1.0), smoothstep(0.0, tall * 1.6, above));
    let pink = vec3<f32>(1.0, 0.25, 0.5) * smoothstep(0.004, -0.01, above) * 0.5;
    let fade = smoothstep(0.0, 0.3, scr.x) * smoothstep(1.0, 0.7, scr.x) * 0.6 + 0.4;
    aurora += (tint + pink) * curtain * rays * fade * (0.55 - 0.12 * fi);
  }
  aurora *= mix(0.25, 1.1, auroraAmt) * (0.8 + 0.25 * min(mids, 1.6)) * (1.0 - smoothstep(horizon - 0.08, horizon, scr.y));

  // ── Drifts: the frontmost layer whose crest is above this pixel.
  var layer = -1;
  var crest = 0.0;
  for (var j = 0; j < SNOW_LAYERS; j++) {
    let cj = snowCrest(scr.x, j);
    if (scr.y > cj) {
      layer = j;
      crest = cj;
    }
  }
  let isSnow = layer >= 0;

  // ── Lanterns: ambient ones, the hero, and rising embers.
  let count = i32(round(mix(3.0, f32(SNOW_LANTERNS), lanternAmt)));
  let burn = mix(0.5, 1.3, lanternAmt);
  var lanternEmit = vec3<f32>(0.0);
  var lanternCover = 0.0;
  var subsurface = vec3<f32>(0.0);
  var nearest = 1e3;
  for (var i = 0; i < SNOW_LANTERNS; i++) {
    if (i >= count) {
      break;
    }
    let b = snowLanternBase(i, t);
    let fi = f32(i);
    let c = vec2<f32>(b.x, b.y + 0.012 * sin(t * 0.8 + fi * 1.7));
    let flick = 0.88 + 0.12 * snowNoise(vec2<f32>(t * 2.5, fi * 5.0)) + 0.12 * min(treble, 1.5) * snowNoise(vec2<f32>(t * 6.0, fi));
    // Hidden behind a nearer drift.
    let hidden = isSnow && f32(layer) > b.w + 0.5;
    if (!hidden) {
      let l = snowLantern(scr, c, b.z, aspect, flick, burn);
      lanternEmit = lanternEmit * (1.0 - l.w) + l.xyz;
      lanternCover = max(lanternCover, l.w);
    }
    let d = length((scr - c) * vec2<f32>(aspect, 1.0));
    nearest = min(nearest, d);
    subsurface += PAPER * flick * burn * b.z * 12.0 * exp(-d / mix(0.04, 0.14, glowAmt));
  }
  // Hero lantern, nearest of all and a little larger.
  let heroC = vec2<f32>(heroPos.x, heroPos.y + 0.01 * sin(t * 0.9));
  let heroFlick = 0.9 + 0.1 * snowNoise(vec2<f32>(t * 2.2, 31.0)) + 0.15 * min(treble, 1.5) * snowNoise(vec2<f32>(t * 5.0, 3.0));
  let hero = snowLantern(scr, heroC, 0.075, aspect, heroFlick, burn * 1.15);
  lanternEmit = lanternEmit * (1.0 - hero.w) + hero.xyz;
  lanternCover = max(lanternCover, hero.w);
  let heroD = length((scr - heroC) * vec2<f32>(aspect, 1.0));
  subsurface += PAPER * heroFlick * burn * 1.0 * exp(-heroD / mix(0.05, 0.16, glowAmt));
  // Ember lanterns from clicks: rise, drift and fade over about twelve seconds.
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, SNOW_EMBERS); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 14.0) {
      continue;
    }
    // Seed from the click itself, so older embers keep their path when a new one is added.
    let fk = snowHash(vec2<f32>(rip.z, rip.x + rip.y)) * 17.0;
    let rise = age * 0.05 + age * age * 0.0015;
    let c = rip.xy + vec2<f32>(0.03 * sin(age * 0.8 + fk * 2.3), -rise);
    let size = 0.032 * (1.0 - 0.035 * age);
    let life = smoothstep(0.0, 0.4, age) * (1.0 - smoothstep(9.0, 14.0, age));
    let l = snowLantern(scr, c, size, aspect, 0.9 + 0.1 * sin(age * 7.0 + fk), burn);
    lanternEmit = lanternEmit * (1.0 - l.w * life) + l.xyz * life;
    lanternCover = max(lanternCover, l.w * life);
    let d = length((scr - c) * vec2<f32>(aspect, 1.0));
    subsurface += PAPER * burn * life * 0.5 * exp(-d / mix(0.035, 0.1, glowAmt));
  }

  // ── Snow shading.
  var col = sky + aurora;
  if (isSnow) {
    let e = 0.004;
    let slope = (snowCrest(scr.x + e, layer) - snowCrest(scr.x - e, layer)) / (2.0 * e) / aspect;
    let below = scr.y - crest;
    let crestLit = exp(-below * 25.0);
    let skyLight = clamp(0.55 - slope * 1.6, 0.1, 1.0);
    var snow = mix(vec3<f32>(0.012, 0.022, 0.06), vec3<f32>(0.16, 0.22, 0.34), skyLight * (0.35 + 0.65 * crestLit));
    // Wind-cut ridges (sastrugi) and the aurora's green on the crests.
    let ridges = snowNoise(vec2<f32>(scr.x * 40.0 * aspect, below * 220.0 + scr.x * 30.0));
    snow *= 0.88 + 0.12 * ridges;
    snow += vec3<f32>(0.05, 0.3, 0.15) * crestLit * mix(0.25, 1.0, auroraAmt) * 0.35;
    // Farther layers sit in more haze.
    snow = mix(snow, vec3<f32>(0.03, 0.05, 0.09), (3.0 - f32(layer)) * 0.14);
    // Subsurface: lantern light enters the snow and reddens with depth below the crest.
    let depthIn = clamp(below * 9.0, 0.0, 1.0);
    let ssTint = mix(vec3<f32>(1.0, 0.75, 0.45), vec3<f32>(0.9, 0.25, 0.08), depthIn);
    snow += subsurface * ssTint * mix(0.15, 0.6, glowAmt) * (0.25 + 0.75 * exp(-below * 8.0));
    // Frost glints on the crests.
    let gl = snowHash(floor(scr * dimsF / 2.0));
    let glint = step(0.996, gl) * (0.5 + 0.5 * sin(t * 2.0 + gl * 50.0)) * crestLit;
    snow += vec3<f32>(0.8, 0.9, 1.0) * glint * 0.8;
    col = snow;
  } else {
    // Lantern light scattering in the night air above the drifts.
    col += PAPER * subsurface * 0.035 * mix(0.4, 1.0, glowAmt);
  }

  // ── Bokeh snow: three layers of defocused motes drifting down.
  var bokeh = 0.0;
  for (var m = 0; m < 3; m++) {
    let mf = f32(m);
    let scale = 4.0 + 5.0 * mf;
    let g = scr * vec2<f32>(aspect, 1.0) * scale + vec2<f32>(0.4 * sin(t * 0.15 + mf * 2.0), -t * (0.18 + 0.12 * mf));
    let id = floor(g);
    let f = fract(g) - 0.5;
    let rnd = snowHash(id + vec2<f32>(mf * 13.0, 1.0));
    let off = vec2<f32>(snowHash(id + vec2<f32>(2.7, mf)), snowHash(id + vec2<f32>(mf, 6.1))) - 0.5;
    let rad = 0.12 + 0.12 * snowHash(id + vec2<f32>(9.1, mf));
    let dd = length(f - off * 0.5);
    let disc = (1.0 - smoothstep(rad * 0.85, rad, dd)) * (0.55 + 0.45 * smoothstep(rad * 0.4, rad, dd));
    let density = mix(0.12, 0.6, snowAmt);
    bokeh += disc * step(1.0 - density, rnd) * (0.16 - 0.035 * mf);
  }
  let bokehTint = vec3<f32>(0.65, 0.75, 0.9) + PAPER * min(subsurface * 0.06, vec3<f32>(0.6));
  let bokehCol = bokehTint * bokeh;

  // ── Compose: base scene, then lanterns and motes as clamped emissive through ACES.
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  var emissive = lanternEmit + bokehCol;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = snowAces(emissive);
  let under = base * (1.0 - lanternCover);
  let outRgb = under + light * (vec3<f32>(1.0) - under);

  // Alpha: lanterns, motes and lit snow are solid; the night sky is see-through.
  let alpha = clamp(max(max(lanternCover, select(0.0, 1.0, isSnow)), snowLuma(light) + snowLuma(aurora) * 1.5 + 0.15), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let depth = select(0.1, 0.35 + 0.15 * f32(layer), isSnow) * (1.0 - lanternCover) + lanternCover * 0.75;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(outRgb, alpha);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(heroPos + vec2<f32>(1.0), heroVel);
  }
  textureStore(dataTextureA, coord, stored);
}
