// ═══════════════════════════════════════════════════════════════════
//  Aurora Snowdrift Lanterns
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-25
//  Ideas (2026-12-25): aurora skylight (mids: the wind-packed faces mirror the curtains at
//         a grazing angle, so the rays overhead run down the windward crests, green at the
//         lip and violet below, and give way where a lantern warms the snow); washi fibres
//         and flame (treble or a drag: the paper shows its long fibres and the flame behind
//         it, which flickers and lags as the hero moves); lantern wake (a dragged hero sheds
//         vortices from alternate sides, which bend the falling motes and lift powder off
//         the crests); wish-lantern burst (a click also lights a handful of small sky
//         lanterns one after another; they fan out, climb and swell on the bass).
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
//             velocity x, velocity y) in screen uv; 0 = not yet placed. Texel (1,0) =
//             (1 + vortex phase, wake activity, washi amount, skylight amount). Every
//             other texel is raw wake state: rg = air velocity (screen heights per frame,
//             y down), b = stirred powder 0..1, a = 0; all 0 until the hero is dragged.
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
//  0 at the bottom, so scr = genFlipY(storage uv). Pointer and clicks come from
//  _gen_pointer.wgsl in storage uv and go through the same flip.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const SNOW_TAU: f32 = 6.2831853;
const SNOW_LANTERNS: i32 = 7;
const SNOW_EMBERS: u32 = 8u;
const SNOW_LAYERS: i32 = 4;
const SNOW_BURSTS: u32 = 4u;
const SNOW_WISHES: i32 = 7;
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

// Last frame's wake at storage texel i: (velocity, powder, 0). The two state texels read as still air.
fn snowAir(i: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  let q = clamp(i, vec2<i32>(0), dims - 1);
  return textureLoad(dataTextureC, q, 0) * select(1.0, 0.0, q.y == 0 && q.x < 2);
}

fn snowAirLerp(q: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let b = floor(q);
  let f = q - b;
  let i = vec2<i32>(b);
  return mix(mix(snowAir(i, dims), snowAir(i + vec2<i32>(1, 0), dims), f.x),
             mix(snowAir(i + vec2<i32>(0, 1), dims), snowAir(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

// Washi in front of a flame, q in lantern units (y down), `lag` = how far the flame leans.
// The fibres are thin contour lines of noise stretched in three directions.
fn snowWashi(q: vec2<f32>, ribs: f32, lag: f32, t: f32, seed: f32) -> vec3<f32> {
  var fibre = 0.0;
  for (var k = 0; k < 3; k++) {
    let a = 0.35 + 1.05 * f32(k) + seed;
    let rq = vec2<f32>(q.x * cos(a) + q.y * sin(a), q.y * cos(a) - q.x * sin(a));
    let n = snowNoise(rq * vec2<f32>(1.3, 9.0) + vec2<f32>(seed * 31.0, f32(k) * 7.0));
    fibre = max(fibre, 1.0 - smoothstep(0.0, 0.09, abs(n - 0.5)));
  }
  // Flame: base at q.y = 0.42, tip 0.62 higher. It sways, and a moving lantern leaves it behind.
  let up = (0.42 - q.y) / 0.62;
  let bend = (lag + 0.1 * (snowNoise(vec2<f32>(t * 5.0, seed * 9.0)) - 0.5)) * max(up, 0.0) * max(up, 0.0);
  let half = 0.15 * sqrt(max(up, 0.0)) * max(1.0 - up, 0.0) * 1.9 + 0.012;
  let fx = (q.x - bend) / half;
  let flame = exp(-fx * fx * 1.6) * smoothstep(-0.04, 0.1, up) * smoothstep(1.08, 0.75, up);
  let fd = length(vec2<f32>(q.x - bend * 0.5, (q.y - 0.12) * 0.8));
  let glow = 1.0 / (1.0 + 7.0 * fd * fd);
  let sheet = mix(vec3<f32>(1.0, 0.36, 0.09), vec3<f32>(1.0, 0.66, 0.26), glow) * (0.3 + 0.75 * glow) * ribs;
  return sheet * (1.0 - 0.42 * fibre) + vec3<f32>(1.0, 0.88, 0.62) * flame * (2.2 - 0.5 * fibre);
}

// A small sky lantern: a paper cup, open below, lit by the burner at its mouth.
fn snowWish(q: vec2<f32>, pulse: f32) -> vec4<f32> {
  let dome = 0.66 * sqrt(max(1.0 - pow(min(q.y + 0.2, 0.0) / 0.8, 2.0), 0.0));
  let w = select(mix(0.66, 0.44, clamp((q.y + 0.2) / 1.1, 0.0, 1.0)), dome, q.y < -0.2);
  let inside = smoothstep(w, w - 0.12, abs(q.x)) * smoothstep(-1.02, -0.9, q.y) * smoothstep(0.92, 0.84, q.y);
  let fd = length(q - vec2<f32>(0.0, 0.8));
  let glow = exp(-fd * 1.15);
  let paper = mix(PAPER * 0.6, FLAME, glow) * (0.25 + 1.5 * glow) * inside;
  let burner = FLAME * exp(-dot(q - vec2<f32>(0.0, 0.86), q - vec2<f32>(0.0, 0.86)) * 22.0) * 2.0;
  let halo = PAPER * exp(-max(length(q) - 0.8, 0.0) * 1.7) * 0.2 * (1.0 - inside);
  return vec4<f32>((paper + burner + halo) * pulse, inside * 0.95);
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
  let scr = genFlipY(suv);
  let t = u.config.x;

  let lanternAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let auroraAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let snowAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let glowAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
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

  // ── Slow state for the added light and the wake. The amounts ease after the audio, so
  // nothing flickers, and settle at exactly 0. The hero sheds 0.2 vortices per diameter travelled.
  let ws = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let heroAir = heroVel * vec2<f32>(aspect, 1.0);
  let heroSpeed = length(heroAir);
  let dragging = smoothstep(0.0003, 0.002, heroSpeed);
  let shed = fract(select(0.0, ws.x - 1.0, ws.x > 0.5) + heroSpeed * 0.2 / 0.093);
  let stir = max(max(ws.y - 0.006, 0.0), dragging);
  let washiGoal = smoothstep(0.05, 0.7, treble);
  let washi = max(ws.z + (washiGoal - ws.z) * select(0.03, 0.15, washiGoal > ws.z) - 5e-4, 0.0);
  let skyGoal = smoothstep(0.05, 0.9, mids);
  let skylight = max(ws.w + (skyGoal - ws.w) * select(0.04, 0.12, skyGoal > ws.w) - 5e-4, 0.0);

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

  // ── Idea 3: the lantern's wake. A small velocity field that carries itself, pushed by the hero
  // and by the vortices it sheds; where it brushes a crest it picks up powder, which settles.
  let heroC = vec2<f32>(heroPos.x, heroPos.y + 0.01 * sin(t * 0.9));
  var air = vec4<f32>(0.0);
  if (stir > 0.0) {
    let dimsI = vec2<i32>(dims);
    let old = snowAir(coord, dimsI);
    let back = vec2<f32>(coord) - vec2<f32>(old.x, -old.y - 0.0006) * dimsF.y;
    let wide = max(i32(round(dimsF.y / 240.0)), 1);
    let around = snowAir(coord + vec2<i32>(wide, 0), dimsI) + snowAir(coord - vec2<i32>(wide, 0), dimsI)
               + snowAir(coord + vec2<i32>(0, wide), dimsI) + snowAir(coord - vec2<i32>(0, wide), dimsI);
    air = mix(snowAirLerp(back, dimsI), around * 0.25, 0.12);
    let dh = (scr - heroC) * vec2<f32>(aspect, 1.0);
    let push = exp(-dot(dh, dh) / 0.0022);
    var vel = air.xy * 0.968 + heroAir * push * 0.3;
    if (dragging > 0.0) {
      let along = heroAir / max(heroSpeed, 1e-6);
      let across = vec2<f32>(-along.y, along.x);
      let spin = sin(shed * SNOW_TAU);
      let core = dh + along * 0.05 - across * 0.04 * sign(spin);
      vel += vec2<f32>(-core.y, core.x) * spin * exp(-dot(core, core) / 0.0011) * heroSpeed * 9.0;
    }
    vel = clamp(vel, vec2<f32>(-0.02), vec2<f32>(0.02));
    vel = select(vel, vec2<f32>(0.0), dot(vel, vel) < 4e-10);
    // Powder comes off the top of a drift and hangs in the air just over the far crest.
    let off = select((snowCrest(scr.x, 0) - scr.y) * 28.0, (scr.y - crest) * 45.0, isSnow);
    let brush = smoothstep(0.0006, 0.005, length(vel)) * exp(-off);
    let powder = clamp(air.z * 0.985 - 3e-4 + 0.12 * brush + push * min(heroSpeed * 9.0, 0.12), 0.0, 1.0);
    air = vec4<f32>(vel, powder, 0.0);
  }

  // ── Lanterns: ambient ones, the hero, and rising embers.
  let count = i32(round(mix(3.0, f32(SNOW_LANTERNS), lanternAmt)));
  let burn = mix(0.5, 1.3, lanternAmt);
  var lanternEmit = vec3<f32>(0.0);
  var lanternCover = 0.0;
  var subsurface = vec3<f32>(0.0);
  var nearest = 1e3;
  // The frontmost paper body over this pixel, for idea 2: (point in lantern units, seed, light).
  var paper = vec4<f32>(0.0);
  var paperLag = 0.0;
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
      let pq = (scr - c) * vec2<f32>(aspect, 1.0) / b.z;
      if (length(pq / vec2<f32>(0.62, 0.78)) < 1.0) {
        paper = vec4<f32>(pq, fi * 0.7, flick * burn);
      }
    }
    let d = length((scr - c) * vec2<f32>(aspect, 1.0));
    nearest = min(nearest, d);
    subsurface += PAPER * flick * burn * b.z * 12.0 * exp(-d / mix(0.04, 0.14, glowAmt));
  }
  // Hero lantern, nearest of all and a little larger.
  let heroFlick = 0.9 + 0.1 * snowNoise(vec2<f32>(t * 2.2, 31.0)) + 0.15 * min(treble, 1.5) * snowNoise(vec2<f32>(t * 5.0, 3.0));
  let hero = snowLantern(scr, heroC, 0.075, aspect, heroFlick, burn * 1.15);
  lanternEmit = lanternEmit * (1.0 - hero.w) + hero.xyz;
  lanternCover = max(lanternCover, hero.w);
  let heroQ = (scr - heroC) * vec2<f32>(aspect, 1.0) / 0.075;
  var washiHere = washi;
  if (length(heroQ / vec2<f32>(0.62, 0.78)) < 1.0) {
    paper = vec4<f32>(heroQ, 5.3, heroFlick * burn * 1.15);
    paperLag = clamp(-heroAir.x * 45.0, -0.4, 0.4);
    washiHere = max(washi, dragging);
  }
  let heroD = length((scr - heroC) * vec2<f32>(aspect, 1.0));
  subsurface += PAPER * heroFlick * burn * 1.0 * exp(-heroD / mix(0.05, 0.16, glowAmt));
  // ── Idea 2: the paper body in front, seen as washi with its flame behind it.
  if (washiHere > 0.0 && paper.w > 0.0) {
    let ribs = 0.82 + 0.18 * smoothstep(0.0, 0.25, abs(fract(paper.y * 3.2) - 0.5));
    lanternEmit = mix(lanternEmit, snowWashi(paper.xy, ribs, paperLag, t, paper.z) * paper.w, washiHere);
  }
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
    let c = genFlipY(genRippleUv(n - 1u - k)) + vec2<f32>(0.03 * sin(age * 0.8 + fk * 2.3), -rise);
    let size = 0.032 * (1.0 - 0.035 * age);
    let life = smoothstep(0.0, 0.4, age) * (1.0 - smoothstep(9.0, 14.0, age));
    let l = snowLantern(scr, c, size, aspect, 0.9 + 0.1 * sin(age * 7.0 + fk), burn);
    lanternEmit = lanternEmit * (1.0 - l.w * life) + l.xyz * life;
    lanternCover = max(lanternCover, l.w * life);
    let d = length((scr - c) * vec2<f32>(aspect, 1.0));
    subsurface += PAPER * burn * life * 0.5 * exp(-d / mix(0.035, 0.1, glowAmt));
  }

  // ── Idea 4: the wish-lantern burst. Small sky lanterns light one after another from the click,
  // fan out on the golden angle and climb; their burners swell on the bass.
  for (var k = 0u; k < min(n, SNOW_BURSTS); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 13.0) {
      continue;
    }
    let seed = snowHash(vec2<f32>(rip.z, rip.x - rip.y));
    let at = genFlipY(genRippleUv(n - 1u - k));
    let lifted = age * 0.048 + age * age * 0.0012;
    let toBurst = (scr - at + vec2<f32>(0.0, lifted)) * vec2<f32>(aspect, 1.0);
    let pulse = 0.8 + 0.75 * min(bass, 1.5);
    let crowd = smoothstep(0.2, 1.2, age) * (1.0 - smoothstep(8.0, 12.0, age));
    subsurface += PAPER * burn * crowd * pulse * 0.45 * exp(-length(toBurst) / mix(0.05, 0.13, glowAmt));
    if (abs(toBurst.x) > 0.27 || abs(toBurst.y) > 0.16 + 0.03 * age) {
      continue;
    }
    for (var j = 0; j < SNOW_WISHES; j++) {
      let fj = f32(j);
      let hj = snowHash(vec2<f32>(fj + 3.0, seed * 97.0));
      let lit = age - 0.12 - 0.14 * fj;
      if (lit <= 0.0) {
        break;
      }
      let phi = fj * 2.39996 + seed * SNOW_TAU;
      let fan = 0.07 * sqrt(fj + 0.6) * (1.0 - exp(-lit * 0.8));
      let climb = lit * (0.038 + 0.022 * hj) + lit * lit * 0.0012;
      let c = at + vec2<f32>((cos(phi) * fan + 0.014 * sin(lit * 0.7 + hj * 6.0)) / aspect, sin(phi) * fan * 0.55 - climb);
      let q = (scr - c) * vec2<f32>(aspect, 1.0) / (0.016 + 0.007 * hj);
      if (dot(q, q) > 14.0) {
        continue;
      }
      let life = smoothstep(0.0, 0.35, lit) * (1.0 - smoothstep(7.5, 11.5, lit));
      let l = snowWish(q, burn * pulse * (0.88 + 0.12 * sin(lit * 5.0 + hj * 20.0))) * life;
      lanternEmit = lanternEmit * (1.0 - l.w) + l.xyz * smoothstep(14.0, 8.0, dot(q, q));
      lanternCover = max(lanternCover, l.w);
    }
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
    // ── Idea 1: skylight. The windward faces mirror the curtains overhead at a grazing angle:
    // the farther below the lip, the higher in the sky they look. Warm snow drowns it out.
    if (skylight > 0.0) {
      let windward = smoothstep(-0.03, 0.2, -slope);
      let lookX = scr.x - slope * 0.3;
      let lookUp = below * 3.4 + 0.02;
      var mirrored = vec3<f32>(0.0);
      for (var i = 0; i < 3; i++) {
        let fi = f32(i);
        let sway = 0.6 * sin(t * (0.09 + 0.03 * fi) + fi * 2.0) + swayBass * sin(fi * 1.7 + lookX * 2.0);
        let fold = lookX + 0.06 * sin(lookX * (5.0 + fi * 2.0) + sway * 2.0 + t * 0.07) + 0.03 * sin(lookX * 13.0 - t * 0.11 + fi);
        let ray = snowNoise(vec2<f32>(fold * (70.0 + 20.0 * fi) * 0.6, t * 0.25 + fi * 9.0));
        mirrored += mix(vec3<f32>(0.1, 1.0, 0.55), vec3<f32>(0.42, 0.3, 1.0), smoothstep(0.03, 0.26, lookUp + 0.05 * fi))
                  * ray * ray * (1.0 - 0.2 * fi);
      }
      let cool = 1.0 / (1.0 + 2.5 * snowLuma(subsurface));
      snow += mirrored * windward * (exp(-below * 26.0) + 0.5 * exp(-below * 9.0)) * (0.3 + 0.7 * ridges * ridges)
            * cool * mix(0.25, 0.8, auroraAmt) * skylight * 0.55;
    }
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
    let g = scr * vec2<f32>(aspect, 1.0) * scale + vec2<f32>(0.4 * sin(t * 0.15 + mf * 2.0), -t * (0.18 + 0.12 * mf))
          - air.xy * 11.0 * scale;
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
  var bokehCol = bokehTint * bokeh;
  // Idea 3: the powder it lifted, a haze with fine crystals turning in it.
  if (air.z > 0.004) {
    let crystalLight = vec3<f32>(0.6, 0.75, 1.0) * 0.5 + PAPER * min(subsurface * 0.9, vec3<f32>(2.0));
    var glitter = 0.0;
    for (var m = 0; m < 2; m++) {
      let mf = f32(m);
      let g = (scr * vec2<f32>(aspect, 1.0) - air.xy * 9.0) * (55.0 + 40.0 * mf) + vec2<f32>(0.5 * sin(t * 0.4 + mf), -t * (0.5 + 0.3 * mf));
      let id = floor(g);
      let h = snowHash(id + vec2<f32>(mf * 19.0, 4.0));
      let f = fract(g) - 0.5 - 0.75 * (vec2<f32>(snowHash(id + vec2<f32>(1.9, mf)), snowHash(id + vec2<f32>(mf, 8.3))) - 0.5);
      let on = smoothstep(h, h + 0.15, air.z * 1.1);
      glitter += on * smoothstep(0.2, 0.05, length(f)) * (0.4 + 0.6 * fract(h * 37.0)) * (0.35 + 0.65 * pow(0.5 + 0.5 * sin(t * 2.6 + h * 60.0), 4.0));
    }
    bokehCol += crystalLight * (glitter * 0.9 + air.z * 0.1);
  }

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

  var stored = air;
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(heroPos + vec2<f32>(1.0), heroVel);
  } else if (coord.x == 1 && coord.y == 0) {
    stored = vec4<f32>(1.0 + shed, stir, washi, skylight);
  }
  textureStore(dataTextureA, coord, stored);
}
