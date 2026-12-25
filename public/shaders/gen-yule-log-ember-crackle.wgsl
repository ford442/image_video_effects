// ═══════════════════════════════════════════════════════════════════
//  Yule Log Ember Crackle
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas: the fire is a cell simulation, not a noise: heat spreads to its neighbours, wood
//         above its flash point burns its own fuel, burnt cells cool under ash until
//         fresh wood is bared, so glowing fronts creep along the cracks and die behind
//         themselves; heat runs along char fissures and air feeds it there; the flames
//         stand where the log below them is hot; resin pockets pop, scar the wood with
//         heat and throw sparks on ballistic paths; pale ash flakes lift off glowing wood
//         and flutter up the convection column; a resin pop or a treble hit sends short
//         blue-violet gas flames out of the cracks; the held bellows raise a column of
//         hot air that bends the bricks and flames behind it; a click on the log tears
//         a white-hot split along the grain that spills embers down onto the bed
//  A packing: raw (heat 0..1.6, fuel 0..1, ash 0..1, smoothed glow 0..1.6) from row 1 up.
//         Row 0 = state: 0 = (fract time, magic, eased pointer x, y in 0..1, y up),
//         1 = (eased bass, mids, treble, held), 2 = (next pop slot, wait, 0, 0),
//         3..6 = resin pop i (age in s, x in screen heights, y, seed 0..1).
// ═══════════════════════════════════════════════════════════════════
//  Drawing space is storage space: y up on screen, x in screen heights.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const YL_TAU: f32 = 6.28318530718;
const YL_MAGIC: f32 = 0.6640625;
const YL_POPS: i32 = 4;
const YL_CLICKS: u32 = 3u;
const YL_R: f32 = 0.150;             // log radius
const YL_BED: f32 = 0.250;           // top of the ember bed
const YL_POP_LIFE: f32 = 1.7;

fn ylAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ylHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn ylNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = ylHash(i);
  let b = ylHash(i + vec2<f32>(1.0, 0.0));
  let c = ylHash(i + vec2<f32>(0.0, 1.0));
  let d = ylHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn ylFbm(p: vec2<f32>) -> f32 {
  return 0.55 * ylNoise(p) + 0.29 * ylNoise(p * 2.03 + 7.1) + 0.16 * ylNoise(p * 4.1 + 19.0);
}

// Cracked cells. x = distance to the nearest crack, y = cell hash, zw = offset from the cell's middle.
fn ylCells(p: vec2<f32>, seed: f32) -> vec4<f32> {
  let g = floor(p);
  let f = fract(p);
  var near = vec2<f32>(0.0);
  var nearId = vec2<f32>(0.0);
  var best = 9.0;
  for (var j = -1; j <= 1; j++) {
    for (var i = -1; i <= 1; i++) {
      let o = vec2<f32>(f32(i), f32(j));
      let id = g + o;
      let c = o + 0.15 + 0.70 * vec2<f32>(ylHash(id + seed), ylHash(id + vec2<f32>(seed + 5.0, 9.0))) - f;
      let d = dot(c, c);
      if (d < best) {
        best = d;
        near = c;
        nearId = id;
      }
    }
  }
  var edge = 9.0;
  for (var j = -1; j <= 1; j++) {
    for (var i = -1; i <= 1; i++) {
      let id = floor(p + near) + vec2<f32>(f32(i), f32(j));
      let c = id - g + 0.15 + 0.70 * vec2<f32>(ylHash(id + seed), ylHash(id + vec2<f32>(seed + 5.0, 9.0))) - f;
      let dv = c - near;
      if (dot(dv, dv) > 1e-4) {
        edge = min(edge, dot(0.5 * (c + near), normalize(dv)));
      }
    }
  }
  return vec4<f32>(edge, ylHash(nearId + seed + 2.0), near);
}

// Heat as light: dull red, orange, straw, white.
fn ylGlow(h: f32) -> vec3<f32> {
  let x = max(h, 0.0);
  return vec3<f32>(3.1 * pow(x, 1.7), 1.15 * pow(x, 3.0), 0.42 * pow(x, 5.0));
}

struct Wood {
  log1: f32,           // cover of the log's round side
  cut: f32,            // cover of its sawn end
  bed: f32,            // cover of the coals
  crack: f32,          // 0..1 open fissure
  split: f32,          // 0..1 inside the long split
  air: f32,            // draught that reaches the cell
  relief: f32,
  id: f32,
  v: f32,              // -1..1 across the log
  tilt: vec2<f32>,
}

fn ylAxis(x: f32) -> f32 {
  return 0.368 + 0.020 * sin(x * 2.1 + 0.6) + 0.018 * x;
}

fn ylWood(p: vec2<f32>, aspect: f32, spread: f32, px: f32) -> Wood {
  var w = Wood(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, vec2<f32>(0.0));
  let endX = 0.845 * aspect;
  let yc = ylAxis(p.x);
  let rough = 0.010 * (ylNoise(vec2<f32>(p.x * 16.0, 3.0)) - 0.5) + 0.006 * (ylNoise(vec2<f32>(p.x * 60.0, step(yc, p.y) * 9.0)) - 0.5);
  let rad = YL_R + rough;
  let v = (p.y - yc) / rad;
  w.v = clamp(v, -1.0, 1.0);
  // The far end tapers off into the dark; the near end is sawn square.
  let ec = vec2<f32>(endX, ylAxis(endX));
  let e = (p - ec) / vec2<f32>(0.058, YL_R * 0.985);
  let er = length(e);
  w.cut = smoothstep(1.0 + px * 9.0, 1.0 - px * 9.0, er);
  let side = smoothstep(px, -px, abs(p.y - yc) - rad) * smoothstep(px, -px, p.x - endX) * smoothstep(-px, px, p.x - 0.075 * aspect - 0.030 * sin(v * 2.0 + 1.0) - 0.05 * (ylNoise(vec2<f32>(p.y * 34.0, 1.0)) - 0.5));
  w.log1 = side * (1.0 - w.cut);
  let bedTop = YL_BED + 0.020 * sin(p.x * 5.0) + 0.030 * (ylNoise(vec2<f32>(p.x * 11.0, 5.0)) - 0.5);
  w.bed = smoothstep(px, -px, p.y - bedTop) * (1.0 - max(w.log1, w.cut));

  if (w.cut > 0.0) {
    // End grain: rings round an off-centre heart, and drying checks that run out from it.
    let hq = e - vec2<f32>(0.10, -0.12);
    let hr = length(hq);
    let ha = select(atan2(hq.y, hq.x), 0.0, hr < 1e-4);
    let ring = 0.5 + 0.5 * sin((hr + 0.05 * sin(ha * 3.0)) * 46.0 + 1.5 * ylNoise(hq * 5.0));
    let ck = abs(sin(ha * 3.5 + 0.8 + 0.5 * sin(hr * 9.0)));
    let check = smoothstep(0.10 + 0.10 * spread, 0.0, ck * hr) * smoothstep(0.98, 0.5, hr) * step(0.04, hr);
    w.crack = max(w.crack, check * w.cut);
    w.relief = mix(w.relief, 0.35 + 0.30 * ring, w.cut);
    w.air = max(w.air, w.cut * (0.10 + 0.75 * check));
    w.id = 0.5;
  }
  if (w.log1 > 0.0) {
    let sv = asin(w.v) * YL_R;
    let sp = vec2<f32>(p.x, sv);
    // The split: a torn gash along the grain, open where the log was wedged.
    let mid = 0.030 + 0.030 * sin(p.x * 3.3 + 1.0) + 0.016 * sin(p.x * 11.0);
    let open = 0.056 * smoothstep(0.10 * aspect, 0.30 * aspect, p.x) * (0.62 + 0.38 * sin(p.x * 2.6 + 0.5)) + 0.012;
    let jag = 0.018 * (ylNoise(vec2<f32>(p.x * 30.0, 11.0 + step(mid, sv))) - 0.5) + 0.010 * (ylNoise(vec2<f32>(p.x * 95.0, 21.0)) - 0.5);
    let sd = abs(sv - mid) - open - jag;
    w.split = smoothstep(0.004, -0.004, sd);
    // Bark plates are long and wedge-shaped; the bared wood chars into small blocks.
    let warp = vec2<f32>(ylNoise(sp * 9.0), ylNoise(sp * 9.0 + 31.0)) - 0.5;
    let bark = ylCells(vec2<f32>(sp.x * 6.4, sp.y * 25.0) + warp * vec2<f32>(0.8, 1.7), 3.0);
    let coal = ylCells(vec2<f32>(sp.x * 24.0, sp.y * 30.0) + warp * 0.9, 17.0);
    let c = mix(bark, coal, step(0.5, w.split));
    // Some cracks gape, most are hairlines.
    let gap = mix(0.030, 0.13, spread) * mix(1.0, 1.25, w.split) * (0.35 + 1.45 * smoothstep(0.30, 0.72, ylNoise(sp * vec2<f32>(7.0, 13.0) + 51.0)));
    let lip = smoothstep(0.010, 0.0, abs(sd));
    let crack = max(smoothstep(gap, gap * 0.15, c.x), lip * 0.7);
    w.crack = max(w.crack, crack * w.log1);
    let grain = 0.6 * ylNoise(vec2<f32>(sp.x * 21.0, sp.y * 190.0 + 14.0 * warp.y)) + 0.4 * ylNoise(vec2<f32>(sp.x * 70.0, sp.y * 330.0));
    let ridge = smoothstep(0.0, 0.34, c.x);
    w.relief = mix(w.relief, ridge * (0.25 + 0.95 * grain) * mix(1.0, 0.65, w.split), w.log1);
    w.air = max(w.air, w.log1 * clamp(0.05 + 0.95 * crack + 0.34 * w.split, 0.0, 1.0));
    w.id = c.y;
    w.tilt = c.zw;
  }
  if (w.bed > 0.0) {
    // Coals: bigger toward the viewer.
    let k = clamp(p.y / YL_BED, 0.0, 1.2);
    let bw = vec2<f32>(ylNoise(p * 13.0), ylNoise(p * 13.0 + 21.0)) - 0.5;
    let c = ylCells(vec2<f32>((p.x - 0.5 * aspect) * mix(11.0, 19.0, k), p.y * mix(17.0, 34.0, k)) + bw * 1.3, 41.0);
    // Each coal takes the draught in its own way: some glow through, some sit grey.
    let gapB = smoothstep(0.20 + 0.25 * bw.x, 0.02, c.x);
    w.crack = max(w.crack, gapB * w.bed);
    w.relief = mix(w.relief, smoothstep(0.0, 0.42, c.x) * (0.45 + 0.65 * ylNoise(p * vec2<f32>(60.0, 90.0))), w.bed);
    w.air = max(w.air, w.bed * (0.10 + 0.62 * c.y * c.y + 0.42 * gapB * ylNoise(p * 9.0 + 3.0)));
    w.id = mix(w.id, c.y, step(0.5, w.bed));
    w.tilt = mix(w.tilt, c.zw, w.bed);
  }
  return w;
}

fn ylLoad(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return clamp(textureLoad(dataTextureC, clamp(c, vec2<i32>(0, 1), dims - 1), 0), vec4<f32>(0.0), vec4<f32>(2.0));
}

fn ylSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  let ba = b - a;
  let h = clamp(dot(p - a, ba) / max(dot(ba, ba), 1e-9), 0.0, 1.0);
  return vec2<f32>(length(p - a - ba * h), h);
}

// One spark at age s of a life of 1: a short hot streak with a cooler tail.
fn ylStreak(p: vec2<f32>, head: vec2<f32>, tail: vec2<f32>, hot: f32, px: f32) -> vec3<f32> {
  let s = ylSeg(p, tail, head);
  let w = 0.0015 + px * 0.5;
  let core = smoothstep(w * 1.9, w * 0.4, s.x) * (0.25 + 0.75 * s.y);
  let halo = exp(-s.x * 120.0) * 0.20;
  return ylGlow(0.45 + 0.75 * hot) * (core + halo) * smoothstep(0.0, 0.18, hot);
}

// Spark i of a burst from `at`, thrown up and out, slowed by the air, pulled down.
fn ylThrow(at: vec2<f32>, i: f32, seed: f32, age: f32) -> vec2<f32> {
  let h = ylHash(vec2<f32>(i, seed * 64.0));
  let h2 = ylHash(vec2<f32>(i + 0.5, seed * 64.0 + 7.0));
  let a = 1.5708 + (h - 0.5) * 2.5;
  let v = vec2<f32>(cos(a), sin(a)) * (0.22 + 0.62 * h2);
  let k = 1.9;
  let run = (1.0 - exp(-k * age)) / k;
  return at + v * run + vec2<f32>(0.012 * sin(age * 9.0 + h * 40.0), -0.19 * age * age + 0.05 * age);
}

// A click's split in the bark: x = how much of the tear covers p, y = whether the click
// was on the log at all. The tear runs out both ways along the grain and tapers.
fn ylSplit(p: vec2<f32>, c: vec2<f32>, age: f32, aspect: f32) -> vec2<f32> {
  let onLog = step(abs(c.y - ylAxis(c.x)), YL_R * 0.92) * step(0.10 * aspect, c.x) * step(c.x, 0.83 * aspect);
  let len = 0.20 * (1.0 - exp(-age * 7.0)) + 0.004;
  let dx = p.x - c.x;
  let taper = clamp(1.0 - abs(dx) / len, 0.0, 1.0);
  let jag = (0.022 * (ylNoise(vec2<f32>(p.x * 16.0, c.x * 37.0)) - 0.5) + 0.010 * (ylNoise(vec2<f32>(p.x * 60.0, c.y * 90.0)) - 0.5)) * smoothstep(0.0, 0.03, abs(dx));
  let dy = p.y - c.y - (ylAxis(p.x) - ylAxis(c.x)) - jag;
  let w = 0.0012 + 0.0042 * sqrt(taper);
  return vec2<f32>(exp(-dy * dy / (w * w)) * smoothstep(0.0, 0.12, taper), onLog);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let px = 1.0 / max(dimsF.y, 1.0);
  let p = (vec2<f32>(coord) + 0.5) * px;
  let t = u.config.x;

  let heatP = clamp(u.zoom_params.x, 0.0, 1.0);
  let crackP = clamp(u.zoom_params.y, 0.0, 1.0);
  let sparkP = clamp(u.zoom_params.z, 0.0, 1.0);
  let flameP = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let down = u.zoom_config.w > 0.5;

  // ── State.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let live = abs(s0.y - YL_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.05), live);
  let s1 = select(vec4<f32>(0.0), clamp(textureLoad(dataTextureC, vec2<i32>(1, 0), 0), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let env = s1.xyz + (bands - s1.xyz) * (vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(2.2, 3.0, 6.0), vec3<f32>(7.0, 9.0, 18.0), bands > s1.xyz)));
  let held = clamp(s1.w + (select(0.0, 1.0, down) - s1.w) * (1.0 - exp(-dt * 6.0)), 0.0, 1.0);
  let ptrNow = clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrE = select(ptrNow, mix(clamp(s0.zw, vec2<f32>(0.0), vec2<f32>(1.0)), ptrNow, 1.0 - exp(-dt * 9.0)), live);
  let ptr = ptrE * vec2<f32>(aspect, 1.0);

  // Resin pops: a hit that outruns its own average sets one off, and now and then one
  // goes by itself. A short wait keeps a loud passage from popping on every frame.
  let s2 = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(2, 0), 0), live);
  let wait = max(clamp(s2.y, 0.0, 4.0) - dt, 0.0);
  let hit = max(bands.z - s1.z, 0.0) + 0.7 * max(bands.x - s1.x, 0.0) + 0.5 * max(bands.y - s1.y, 0.0);
  let tick = floor(fract(t / 64.0) * 640.0);
  let chance = ylHash(vec2<f32>(tick, 77.0)) < 0.010 + 0.045 * sparkP;
  let pop = live && wait <= 0.0 && (hit > 0.22 || chance);
  let slot = clamp(i32(round(s2.x)), 0, YL_POPS - 1);

  let wood = ylWood(p, aspect, crackP, px);
  let solidK = max(max(wood.log1, wood.cut), wood.bed);

  // ── Combustion. Cells about 1/270 of the screen apart talk to each other.
  let gap = max(i32(round(dimsF.y / 270.0)), 1);
  let me = ylLoad(coord, dimsI);
  let nR = ylLoad(coord + vec2<i32>(gap, 0), dimsI);
  let nL = ylLoad(coord - vec2<i32>(gap, 0), dimsI);
  let nU = ylLoad(coord + vec2<i32>(0, gap), dimsI);
  let nD = ylLoad(coord - vec2<i32>(0, gap), dimsI);
  let dA = ylLoad(coord + vec2<i32>(1, 1), dimsI);
  let dB = ylLoad(coord + vec2<i32>(-1, 1), dimsI);
  let dC = ylLoad(coord + vec2<i32>(1, -1), dimsI);
  let dD = ylLoad(coord + vec2<i32>(-1, -1), dimsI);
  let around = (nR + nL + nU + nD) * 0.15 + (dA + dB + dC + dD) * 0.10;

  // Slow draughts wander over the wood and decide where it wants to burn next.
  let draught = ylFbm(vec2<f32>(p.x * 3.1 + t * 0.045, p.y * 6.0 - t * 0.060));
  let start1 = smoothstep(0.42, 0.66, draught);
  var heat = solidK * wood.air * (0.25 + 1.0 * start1) * mix(0.55, 1.05, heatP);
  var fuel = 0.35 + 0.6 * ylNoise(p * 23.0);
  var ash = 0.35 * ylNoise(p * 31.0 + 9.0);
  if (live) {
    heat = me.x;
    fuel = min(me.y, 1.0);
    ash = min(me.z, 1.0);
  }
  // Heat runs along open cracks and seeps slowly through sound wood.
  let conduct = solidK * mix(0.22, 1.0, clamp(wood.crack + 0.5 * wood.bed + 0.35 * wood.split, 0.0, 1.0));
  heat = mix(heat, around.x, clamp(conduct * (1.0 - exp(-dt * 26.0)), 0.0, 0.9));
  let flash1 = smoothstep(0.24, 0.52, heat);
  let burn = flash1 * fuel * wood.air;
  var src = wood.air * (0.52 * start1 + 0.13) * mix(0.55, 1.6, heatP);
  // The bed below feeds the underside of the log, and the bass swells the bed.
  let under = smoothstep(-0.35, -0.95, wood.v) * wood.log1;
  src += (wood.bed * (0.50 + 1.9 * env.x) + under * (0.40 + 0.8 * env.x)) * wood.air * mix(0.6, 1.3, heatP);
  // Bellows: air at the pointer.
  let bd = p - ptr;
  let blow = exp(-dot(bd, bd) / mix(0.0060, 0.0135, held)) * mix(0.50, 1.0, held);
  src += blow * wood.air * mix(1.5, 5.2, held);
  // Pops and clicks scar the wood with heat.
  var scar = 0.0;
  for (var i = 0; i < YL_POPS; i++) {
    let s = textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0);
    if (!live || s.x > 0.22 || s.w <= 0.0) { continue; }
    let d = p - s.yz;
    scar += exp(-dot(d, d) * 900.0);
  }
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, YL_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 0.30) { continue; }
    let cc = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let d = p - cc;
    scar += 1.4 * exp(-dot(d, d) * 420.0);
    // The split feeds heat in along its whole length.
    let sp = ylSplit(p, cc, age, aspect);
    scar += 1.1 * sp.x * sp.y;
  }
  src += scar * solidK * (0.4 + wood.air) * 7.0;
  let cool = mix(2.1, 1.25, wood.air) * mix(1.18, 0.86, heatP) + 0.55 * ash;
  heat += dt * (burn * 3.3 + src - heat * cool - heat * heat * heat * 0.75);
  heat = clamp(mix(heat * exp(-dt * 9.0), heat, solidK), 0.0, 1.6);
  fuel = clamp(fuel + dt * ((1.0 - fuel) * (0.10 + 0.55 * blow) - burn * 0.75), 0.0, 1.0);
  ash = clamp(ash + dt * (burn * 0.34 - ash * (0.055 + 1.3 * blow + 1.2 * scar)), 0.0, 1.0);
  let glow1 = select(heat, me.w + (heat - me.w) * (1.0 - exp(-dt * 6.0)), live);

  // ── Fireback: soot-dark bricks that take their light from the log.
  let flick = 1.0 + 0.10 * sin(t * 5.3) * sin(t * 3.1 + 1.0) + 0.06 * sin(t * 8.7 + 2.0);
  let fire = (0.42 + 0.75 * heatP + 0.75 * env.x + 0.35 * held) * flick;
  // Held bellows: a column of hot air stands over the pointer and bends what is behind it.
  let hx = (p.x - ptr.x) / 0.11;
  let column = exp(-hx * hx) * smoothstep(ptr.y - 0.03, ptr.y + 0.10, p.y) * exp(-max(p.y - ptr.y, 0.0) * 1.5) * held;
  let shiver = (vec2<f32>(ylNoise(vec2<f32>(p.x * 38.0, p.y * 22.0 - t * 3.2)), ylNoise(vec2<f32>(p.x * 30.0 + 9.0, p.y * 26.0 - t * 2.7))) - 0.5) * 0.016 * column;
  let pb = p + shiver;
  let bq = vec2<f32>(pb.x * 6.2, pb.y * 13.5);
  let row = floor(bq.y);
  let bx = bq.x + 0.5 * (row - 2.0 * floor(row * 0.5));
  let bi = vec2<f32>(floor(bx), row);
  let be = min(min(fract(bx), 1.0 - fract(bx)) * 2.2, min(fract(bq.y), 1.0 - fract(bq.y)));
  let face = smoothstep(0.03, 0.12, be + 0.05 * (ylNoise(pb * 70.0) - 0.5));
  let brick = mix(vec3<f32>(0.020, 0.015, 0.013), mix(vec3<f32>(0.070, 0.028, 0.018), vec3<f32>(0.105, 0.045, 0.026), ylHash(bi)), face) * (0.55 + 0.7 * ylNoise(pb * 38.0));
  let lq = (p - vec2<f32>(0.47 * aspect, 0.42)) / vec2<f32>(aspect * 0.46, 0.44);
  let reach = exp(-dot(lq, lq) * 1.15);
  let soot = 0.35 + 0.65 * smoothstep(0.35, 0.75, ylFbm(p * vec2<f32>(3.0, 1.6) + 5.0) + 0.25 * abs(lq.x));
  var col = brick * vec3<f32>(1.0, 0.52, 0.24) * reach * soot * fire * 1.35 + brick * vec3<f32>(0.10, 0.12, 0.18) * 0.35;
  col += vec3<f32>(0.50, 0.22, 0.07) * column * (0.010 + 60.0 * dot(shiver, shiver) / max(column * column, 1e-4) * 0.02);

  // Resin gas: how near this pixel is to a pocket that has just burst, and how sharp the
  // treble's last rise was.
  var gas = 0.0;
  var jets = vec3<f32>(0.0);
  for (var i = 0; i < YL_POPS; i++) {
    let s = textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0);
    if (!live || s.w <= 0.0 || s.x >= 0.9) { continue; }
    let d = p - s.yz;
    let k1 = 1.0 - s.x / 0.9;
    gas += exp(-dot(d, d) * 150.0) * k1;
    // The jet itself: a thin wavering tongue, pale blue in the core, violet at the edge.
    let tall = 0.035 + 0.10 * sin(3.14159 * sqrt(min(s.x / 0.9, 1.0))) * (0.6 + 0.4 * s.w);
    let k = d.y / tall;
    if (k < 0.0 || k > 1.0 || abs(d.x) > 0.05) { continue; }
    let w = 0.0030 + 0.0085 * (1.0 - k) * (0.6 + 0.4 * k1);
    let x = d.x - 0.016 * k * sin(k * 9.0 - t * 15.0 + s.w * 30.0) - (s.w - 0.5) * 0.05 * k;
    let m = smoothstep(w, w * 0.25, abs(x)) * smoothstep(0.0, 0.10, k) * smoothstep(1.0, 0.55, k) * k1;
    let core = smoothstep(w * 0.55, 0.0, abs(x));
    jets += mix(vec3<f32>(0.42, 0.16, 1.25), vec3<f32>(0.50, 0.85, 1.45), core) * m * (0.7 + 0.5 * ylNoise(vec2<f32>(k * 14.0 - t * 9.0, s.w * 50.0)));
  }
  let snap = clamp((bands.z - s1.z) * 2.2 + 0.30 * env.z, 0.0, 1.0);

  // ── Flames: thin tongues that stand on whatever part of the log is hot.
  if (flameP > 0.0 && p.y > 0.30 && p.y < 0.98) {
    let base = ylAxis(p.x) + YL_R * 0.80;
    let k = p.y - base;
    let lift = max(k, 0.0);
    // Each tongue leans and wavers more the higher it gets.
    let sway = (ylFbm(vec2<f32>(p.x * 5.0, p.y * 4.0 - t * 1.25)) - 0.5) * (0.05 + 0.26 * lift);
    let xs = p.x + sway + 3.0 * shiver.x;
    var feed = 0.0;
    var fw = 0.0;
    for (var i = -3; i <= 3; i++) {
      let gx = xs + 0.012 * f32(i);
      let k1 = 4.0 - abs(f32(i));
      fw += k1;
      let yy = ylAxis(gx) + YL_R * 0.35;
      feed += k1 * (ylLoad(vec2<i32>(vec2<f32>(gx, yy) * dimsF.y), dimsI).w + 0.6 * ylLoad(vec2<i32>(vec2<f32>(gx, yy + YL_R * 0.35) * dimsF.y), dimsI).w);
    }
    feed = select(0.5, feed / fw * 1.15, live);
    let ends = smoothstep(0.09 * aspect, 0.20 * aspect, xs) * smoothstep(0.85 * aspect, 0.74 * aspect, xs);
    let puff = exp(-pow((xs - ptr.x) / 0.10, 2.0)) * held;
    let tall = (0.035 + 0.40 * clamp(feed, 0.0, 1.2)) * (0.35 + 1.15 * flameP) * (0.75 + 0.35 * env.x + 0.30 * env.y + 0.5 * puff) * ends;
    let lick = 0.45 + 1.0 * ylNoise(vec2<f32>(xs * 15.0 + 0.7 * sin(t * 0.9), t * 0.85 - lift * 1.5));
    let body = 1.0 - lift / max(tall * lick, 0.006);
    let rag = ylFbm(vec2<f32>(xs * 13.0, p.y * 6.5 - t * 2.1));
    let f = clamp(body * 1.25 + (rag - 0.52) * 1.5, 0.0, 1.0) * smoothstep(-0.05, 0.03, k) * smoothstep(0.0, 0.03, tall);
    // Hollow and blue-dark at the root, straw in the middle, red at the ragged tip.
    let warm = mix(vec3<f32>(1.10, 0.17, 0.018), vec3<f32>(1.35, 0.68, 0.17), smoothstep(0.15, 0.85, f));
    col += warm * f * (0.35 + 0.85 * f) * (0.55 + 0.45 * smoothstep(0.0, 0.05, lift)) * 1.05;
    col += vec3<f32>(0.030, 0.050, 0.140) * f * smoothstep(0.05, 0.0, lift);
  }

  // ── The wood.
  if (solidK > 0.0) {
    var nrm = vec3<f32>(0.0, 0.0, 1.0);
    if (wood.log1 >= max(wood.cut, wood.bed)) {
      nrm = normalize(vec3<f32>(-wood.tilt.x * 0.55, wood.v * 1.05 - wood.tilt.y * 0.45, sqrt(max(1.0 - wood.v * wood.v, 0.0)) + 0.25));
    } else if (wood.bed > wood.cut) {
      nrm = normalize(vec3<f32>(-wood.tilt * 1.5, 0.8));
    } else {
      nrm = normalize(vec3<f32>(0.75, 0.0, 0.65));
    }
    let char1 = clamp(0.30 + 0.65 * wood.split + 0.55 * (1.0 - fuel) + 0.25 * wood.bed, 0.0, 1.0);
    let barkTone = mix(vec3<f32>(0.075, 0.042, 0.026), vec3<f32>(0.155, 0.090, 0.055), wood.id) * (0.35 + 0.95 * wood.relief);
    let endTone = mix(vec3<f32>(0.075, 0.034, 0.014), vec3<f32>(0.25, 0.130, 0.055), wood.relief) * (0.55 + 0.6 * ylFbm(p * vec2<f32>(60.0, 24.0))) * (0.45 + 0.9 * smoothstep(0.24, 0.50, p.y));
    let coalTone = vec3<f32>(0.020, 0.016, 0.015) * (0.4 + 1.1 * wood.relief);
    var skin = mix(barkTone, endTone, wood.cut);
    skin = mix(skin, coalTone, char1 * mix(0.80, 0.42, wood.cut));
    // Grey ash settles on the faces, not in the cracks.
    let flour = clamp(ash * (0.30 + 0.9 * ylNoise(p * 120.0)) * (1.0 - wood.crack) * (0.55 + 0.6 * max(nrm.y, 0.0)) + 0.18 * wood.bed * (1.0 - wood.id) * 2.6 * smoothstep(0.35, 0.8, wood.relief), 0.0, 0.85);
    skin = mix(skin, vec3<f32>(0.24, 0.215, 0.20), flour);
    // Lit from the flames above, the coals below and a cool room in front.
    let above = clamp(0.35 + 0.75 * nrm.y, 0.0, 1.0) * (0.30 + 0.9 * flameP) * fire;
    let below = clamp(0.25 - 0.95 * nrm.y, 0.0, 1.0) * (0.65 + 1.1 * env.x) * fire;
    var c = skin * (vec3<f32>(1.0, 0.56, 0.25) * above * 1.5 + vec3<f32>(1.0, 0.30, 0.09) * below * 1.7 + vec3<f32>(0.20, 0.25, 0.36) * (0.18 + 0.35 * nrm.z));
    c *= mix(1.0, 0.18, wood.crack);
    // Glow: full in the cracks, dull and deep on the faces.
    let open = clamp(wood.crack * 1.05 + 0.10 + 0.16 * wood.split * (1.0 - wood.relief) + 0.34 * wood.bed * wood.id, 0.0, 1.0);
    let breathe = 0.90 + 0.20 * ylNoise(vec2<f32>(p.x * 19.0 + t * 0.7, p.y * 19.0 - t * 0.9));
    c += ylGlow(heat * breathe) * open * (1.0 - 0.75 * flour);
    // The glow of a crack spills on its lips.
    c += vec3<f32>(1.0, 0.27, 0.045) * glow1 * glow1 * (1.0 - wood.crack) * (0.10 + 0.14 * wood.air) * (1.0 - 0.5 * flour);
    // Fine grains of ember wink across hot faces.
    let gi = floor(p * 250.0);
    let gh = ylHash(gi + 5.0);
    let wink = pow(0.5 + 0.5 * sin(t * (1.5 + 3.0 * gh) + gh * 80.0), 8.0) * step(0.86, gh) * smoothstep(0.18, 0.6, glow1);
    c += vec3<f32>(1.0, 0.42, 0.10) * wink * (0.6 + 1.6 * env.z) * solidK;
    // Resin gas burns blue along the open cracks: round a fresh pop, and wherever the
    // wood is hot when the treble snaps.
    let lickN = ylNoise(vec2<f32>(p.x * 70.0, p.y * 55.0 - t * 7.0));
    let lick = (wood.crack * 0.9 + 0.25 * smoothstep(0.0, 0.5, wood.crack) * (1.0 - wood.crack)) * smoothstep(0.25, 0.80, lickN);
    c += mix(vec3<f32>(0.10, 0.24, 1.15), vec3<f32>(0.55, 0.18, 1.10), lickN) * lick * (1.7 * min(gas, 1.0) + 0.9 * snap * smoothstep(0.20, 0.60, glow1)) * solidK;
    col = mix(col, c, solidK);
  }
  // Warm haze over the bed and around the log.
  let haze = exp(-abs(p.y - 0.17) * 6.0) * exp(-lq.x * lq.x * 1.4);
  col += vec3<f32>(0.13, 0.036, 0.007) * haze * (0.45 + 1.7 * env.x) * (0.5 + 0.7 * heatP) * flick;
  col += vec3<f32>(0.85, 0.42, 0.13) * blow * held * (0.05 + 0.12 * wood.air);

  // ── Sparks. First the steady drift of pitch from the hot wood.
  var sparks = vec3<f32>(0.0);
  let count = i32(round(76.0 * sparkP * (0.6 + 0.4 * heatP)));
  for (var i = 0; i < count; i++) {
    let fi = f32(i);
    let life = 1.9 + 1.7 * ylHash(vec2<f32>(fi, 2.0));
    let cyc = t / life + ylHash(vec2<f32>(fi, 4.0));
    let deal = floor(cyc) - 512.0 * floor(cyc / 512.0);
    let s = fract(cyc);
    let h = ylHash(vec2<f32>(fi + 0.25, deal));
    let h2 = ylHash(vec2<f32>(fi + 0.75, deal));
    let x0 = (0.14 + 0.66 * h) * aspect;
    if (abs(p.x - x0) > 0.17) { continue; }
    let y0 = ylAxis(x0) + YL_R * 0.55;
    var at = array<vec2<f32>, 2>(vec2<f32>(0.0), vec2<f32>(0.0));
    for (var j = 0; j < 2; j++) {
      let q = max(s - 0.022 * f32(j), 0.0);
      let rise = (0.24 + 0.42 * h2) * (q * 1.5 - 0.5 * q * q);
      let curl = 0.060 * sin(q * (5.0 + 5.0 * h) + h2 * 20.0 + fi) * q + 0.018 * sin(q * 19.0 + h * 30.0) * q;
      at[j] = vec2<f32>(x0 + curl + 0.05 * (h2 - 0.5) * q, y0 + rise);
    }
    let hot = (1.0 - s) * smoothstep(0.0, 0.04, s) * (0.70 + 0.30 * sin(s * 40.0 + h * 30.0));
    sparks += ylStreak(p, at[0], at[1], hot, px);
  }
  // Then the resin pops, with a white flash where the pocket burst.
  for (var i = 0; i < YL_POPS; i++) {
    let s = textureLoad(dataTextureC, vec2<i32>(3 + i, 0), 0);
    if (!live || s.w <= 0.0 || s.x >= YL_POP_LIFE) { continue; }
    let d = p - s.yz;
    let dd = dot(d, d);
    if (dd > 0.40) { continue; }
    sparks += (vec3<f32>(1.0, 0.66, 0.28) * exp(-dd * 2600.0) * 3.0 + vec3<f32>(1.0, 0.34, 0.08) * exp(-dd * 160.0) * 0.45) * exp(-s.x * 11.0);
    for (var j = 0; j < 11; j++) {
      let fj = f32(j);
      let life = YL_POP_LIFE * (0.40 + 0.60 * ylHash(vec2<f32>(fj, s.w * 64.0 + 3.0)));
      if (s.x > life) { continue; }
      sparks += ylStreak(p, ylThrow(s.yz, fj, s.w, s.x), ylThrow(s.yz, fj, s.w, max(s.x - 0.032, 0.0)), 1.0 - s.x / life, px);
    }
  }
  // Clicks: a bigger, crackling shower.
  for (var i = 0u; i < min(n, YL_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.3) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let d = p - c;
    let dd = dot(d, d);
    if (dd > 0.80) { continue; }
    let seed = fract(start * 0.377) + 0.05;
    sparks += (vec3<f32>(1.0, 0.72, 0.34) * exp(-dd * 1300.0) * 3.4 + vec3<f32>(1.0, 0.36, 0.08) * exp(-dd * 70.0) * 0.55) * exp(-age * 8.0) * smoothstep(0.0, 0.03, age);
    for (var j = 0; j < 26; j++) {
      let fj = f32(j) + 40.0;
      let life = 2.2 * (0.35 + 0.65 * ylHash(vec2<f32>(fj, seed * 64.0 + 3.0)));
      if (age > life) { continue; }
      let head = ylThrow(c, fj, seed, age * 1.12);
      let hot = 1.0 - age / life;
      sparks += ylStreak(p, head, ylThrow(c, fj, seed, max(age * 1.12 - 0.036, 0.0)), hot, px);
      // Some sparks split with a tiny star on the way.
      let snap = (age - life * 0.62) * 9.0;
      if (snap > 0.0 && snap < 1.0 && (j & 1) == 0) {
        let q = p - ylThrow(c, fj, seed, life * 0.62 * 1.12);
        let ql = length(q);
        let ring = exp(-pow((ql - 0.020 * sqrt(snap)) * 330.0, 2.0)) * (0.5 + 0.5 * cos(select(atan2(q.y, q.x), 0.0, ql < 1e-5) * 7.0 + fj));
        sparks += vec3<f32>(1.0, 0.70, 0.32) * (ring + exp(-ql * 260.0)) * (1.0 - snap) * 1.5;
      }
    }
  }
  // The bark split: a dark tear with a white-hot seam that cools through orange, and
  // embers that spill out of it, tumble down the log and die on the bed.
  for (var i = 0u; i < min(n, YL_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 3.2) { continue; }
    let c = genRippleUv(ri) * vec2<f32>(aspect, 1.0);
    let sp = ylSplit(p, c, age, aspect);
    if (sp.y < 0.5 || abs(p.x - c.x) > 0.32) { continue; }
    let gone = 1.0 - smoothstep(2.4, 3.2, age);
    let onWood = max(wood.log1, 0.6 * wood.cut);
    col *= 1.0 - 0.55 * pow(sp.x, 0.35) * onWood * gone;
    sparks += ylGlow(1.45 * exp(-age * 1.15) + 0.20) * sp.x * onWood * gone * 1.6;
    let seed = fract(start * 0.377) + 0.05;
    for (var j = 0; j < 10; j++) {
      let fj = f32(j) + 80.0;
      let h = ylHash(vec2<f32>(fj, seed * 64.0));
      let h2 = ylHash(vec2<f32>(fj + 0.5, seed * 64.0 + 5.0));
      let h3 = ylHash(vec2<f32>(fj + 0.25, seed * 64.0 + 11.0));
      let a = age - 0.05 - 0.55 * h2;
      if (a < 0.0) { continue; }
      let x0 = c.x + (h - 0.5) * 0.34;
      let y0 = c.y + ylAxis(x0) - ylAxis(c.x);
      let rest = YL_BED * (0.50 + 0.42 * h3);
      // Falls, lands, takes one small hop and lies still.
      let fallT = sqrt(max(y0 - rest, 0.0) / 0.55);
      var at = vec2<f32>(x0 + (h3 - 0.5) * 0.10 * min(a, fallT + 0.3), y0 + 0.04 * a - 0.55 * a * a);
      if (a > fallT) {
        let b1 = a - fallT;
        at.y = rest + max(0.10 * b1 - 0.55 * b1 * b1, 0.0);
      }
      let d = p - at;
      let dd = dot(d, d);
      if (dd > 0.004) { continue; }
      let hot = exp(-a * 0.95) * gone;
      let r = 0.0030 + 0.0030 * h + px;
      sparks += ylGlow(0.40 + 0.85 * hot) * (smoothstep(r, r * 0.35, sqrt(dd)) + 0.22 * exp(-dd * 9000.0)) * smoothstep(0.0, 0.10, hot);
    }
  }
  col += min(sparks, vec3<f32>(5.0));
  col += min(jets, vec3<f32>(3.0));

  // ── Ash flakes: pale, unlit by themselves, lifted wherever the wood under them glows.
  for (var i = 0; i < 22; i++) {
    let fi = f32(i);
    let life = 4.5 + 3.5 * ylHash(vec2<f32>(fi, 102.0));
    let cyc = t / life + ylHash(vec2<f32>(fi, 104.0));
    let deal = floor(cyc) - 512.0 * floor(cyc / 512.0);
    let s = fract(cyc);
    let h = ylHash(vec2<f32>(fi + 0.25, deal + 100.0));
    let h2 = ylHash(vec2<f32>(fi + 0.75, deal + 100.0));
    let x0 = (0.16 + 0.62 * h) * aspect;
    if (abs(p.x - x0) > 0.22) { continue; }
    let y0 = ylAxis(x0) + YL_R * 0.60;
    let rise = (0.30 + 0.34 * h2) * s * (1.35 - 0.35 * s);
    let curl = 0.075 * sin(s * (3.0 + 3.0 * h) + h2 * 20.0 + fi) * s + 0.028 * sin(s * 11.0 + h * 30.0) * s;
    var at = vec2<f32>(x0 + curl + 0.08 * (h2 - 0.5) * s, y0 + rise);
    // The bellows scatter them.
    let away = at - ptr;
    at += away / max(length(away), 0.02) * 0.07 * held * exp(-dot(away, away) * 26.0);
    let d = p - at;
    if (dot(d, d) > 0.0004) { continue; }
    let lifted = select(0.5, smoothstep(0.12, 0.45, ylLoad(vec2<i32>(vec2<f32>(x0, ylAxis(x0) + YL_R * 0.35) * dimsF.y), dimsI).w), live);
    let ang = t * (0.9 + 1.4 * h) + fi * 2.4;
    let q = vec2<f32>(cos(ang) * d.x + sin(ang) * d.y, cos(ang) * d.y - sin(ang) * d.x);
    // A flake is flat: it shows its face, then its edge.
    let turn = abs(sin(t * (1.6 + 1.7 * h2) + fi * 3.1));
    let size = 0.0040 + 0.0050 * h2 + px;
    let m = smoothstep(1.0, 0.55, abs(q.x) / size + abs(q.y) / (size * (0.16 + 0.84 * turn)));
    let fade = smoothstep(0.0, 0.07, s) * smoothstep(1.0, 0.55, s) * lifted;
    let lit = vec3<f32>(1.0, 0.60, 0.32) * fire * exp(-rise * 2.2) * 0.95 + vec3<f32>(0.075, 0.085, 0.11);
    col = mix(col, vec3<f32>(0.62, 0.60, 0.58) * lit * (0.40 + 0.60 * turn), m * fade * 0.85);
  }

  // ── Display.
  let v = (p - vec2<f32>(0.5 * aspect, 0.46)) / vec2<f32>(aspect * 0.5, 0.5);
  col *= 1.0 - 0.45 * smoothstep(0.55, 1.9, dot(v, v));
  let hdr = clamp(col, vec3<f32>(0.0), vec3<f32>(6.0));
  let rgb = ylAces(hdr);
  // Wood is solid, fire as solid as it is bright, the dark hearth mostly clear.
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(solidK, 0.55 + 1.3 * lum), 0.0, 1.0);
  let depth = clamp(0.10 + 0.55 * max(wood.log1 * sqrt(max(1.0 - wood.v * wood.v, 0.0)), 0.8 * wood.cut) + 0.45 * wood.bed + 0.06 * wood.relief * solidK, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(heat, fuel, ash, glow1);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), YL_MAGIC, ptrE);
    } else if (coord.x == 1) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 2) {
      let next = (slot + 1) % YL_POPS;
      stored = vec4<f32>(f32(select(slot, next, pop)), select(wait, 0.20, pop), 0.0, 0.0);
    } else if (coord.x < 3 + YL_POPS) {
      let i = coord.x - 3;
      stored = select(vec4<f32>(9.0, 0.0, 0.0, 0.0), textureLoad(dataTextureC, coord, 0), live);
      stored.x = min(stored.x + dt, 9.0);
      if (pop && i == slot) {
        let key = vec2<f32>(tick, f32(slot) + 13.0);
        let x = (0.16 + 0.62 * ylHash(key)) * aspect;
        let y = ylAxis(x) + YL_R * (0.75 * ylHash(key + 3.0) - 0.10);
        stored = vec4<f32>(0.0, x, y, 0.02 + 0.95 * ylHash(key + 7.0));
      }
    }
  }
  textureStore(dataTextureA, coord, stored);
}
