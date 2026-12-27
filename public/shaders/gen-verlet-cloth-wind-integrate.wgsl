// ═══════════════════════════════════════════════════════════════════
//  Verlet Cloth Wind — integrate
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-14
//  Upgraded: 2026-12-27
//  Ideas (2026-12-27): dust off a hard gust or a click; wind shadow behind
//         deep folds; see the display pass for the full list
//  A packing: cloth lattice, see the layout block below; dust puffs in rows
//             48-50: (pos.xyz, life) | (vel.xyz, seed) | texel 0 = (live, 0, 0, marker)
// ═══════════════════════════════════════════════════════════════════
//  Verlet step: x' = x + (x - x_prev)·damping + a, with gravity, the
//  gust-front wind, bass gusts and the pointer grab. Constraints follow.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), u2.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), u2.x), u2.y);
}

// ── Cloth lattice in A (shared layout, copied into each pass) ─────────
//  Particle (i, j), i = column, j = row (row 0 = top rail):
//    A(i, j)      = (pos.xyz, 1)          pos in world units, w = init marker
//    A(i + N, j)  = (prev.xyz, linkFlags) bit 0 = link to (i+1, j) torn,
//                                         bit 1 = link to (i, j+1) torn
//  World: x right (aspect-scaled), y up (generative rows are y-up), z toward viewer.
const N: i32 = 48;

fn clothW() -> f32 { return 1.8 * (u.config.z / u.config.w); }
const CLOTH_H: f32 = 1.72;
const RAIL_Y: f32 = 0.88;

fn restLen() -> vec2<f32> {
  return vec2<f32>(clothW() / f32(N - 1), CLOTH_H / f32(N - 1));
}

fn restPos(i: i32, j: i32) -> vec3<f32> {
  let l = restLen();
  return vec3<f32>(-0.5 * clothW() + f32(i) * l.x, RAIL_Y - f32(j) * l.y, 0.0);
}

// Curtain rings: only every fourth particle of the top row hangs on the rail.
fn isPinned(i: i32, j: i32) -> bool {
  return j == 0 && (i % 4 == 0 || i == N - 1);
}

fn pPos(i: i32, j: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(clamp(i, 0, N - 1), clamp(j, 0, N - 1)), 0);
}

fn pPrev(i: i32, j: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(clamp(i, 0, N - 1) + N, clamp(j, 0, N - 1)), 0);
}

fn flagsOf(i: i32, j: i32) -> u32 {
  return u32(max(pPrev(i, j).w, 0.0) + 0.5);
}

// Pointer in world space (generative rows are y-up, the pointer is y-down).
fn pointerWorld() -> vec2<f32> {
  let m = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  return (m * 2.0 - 1.0) * vec2<f32>(u.config.z / u.config.w, 1.0);
}

fn pointerHeld() -> bool {
  return u.zoom_config.w > 0.5 && all(u.zoom_config.yz >= vec2<f32>(0.0));
}

// ── Idea: dust off a hard gust ────────────────────────────────────────
// Puff k: A(k, 48) = (pos.xyz, life 1..0), A(k, 49) = (vel.xyz, seed).
// A(0, 50) = (live puffs, 0, 0, marker); without the marker the rows hold
// something else (another shader ran before) and start again from zero.
const DUST: i32 = 32;
const DUST_MARK: f32 = 512.0;

fn clickWorld(r: u32) -> vec2<f32> {
  return (genRippleUv(r) * 2.0 - 1.0) * vec2<f32>(u.config.z / u.config.w, 1.0);
}

// Where the cloth throws a puff: position and outward velocity.
fn throwFrom(ci: i32, cj: i32, seed: f32) -> array<vec3<f32>, 2> {
  let a = clamp(ci, 1, N - 2);
  let b = clamp(cj, 1, N - 2);
  let p = pPos(a, b).xyz;
  let du = pPos(a + 1, b).xyz - pPos(a - 1, b).xyz;
  let dv = pPos(a, b + 1).xyz - pPos(a, b - 1).xyz;
  let c = cross(du, -dv);
  var n = c / max(length(c), 1e-6);
  n = n * select(-1.0, 1.0, n.z >= 0.0);
  let moving = clamp(p - pPrev(a, b).xyz, vec3<f32>(-0.03), vec3<f32>(0.03));
  let kick = n * (0.003 + 0.005 * seed) + vec3<f32>((fract(seed * 17.0) - 0.5) * 0.008, 0.002 + 0.003 * fract(seed * 7.0), 0.0);
  return array<vec3<f32>, 2>(p + n * 0.02, moving * 0.5 + kick);
}

fn dustStep(k: i32, row: i32, time: f32, bass: f32) -> vec4<f32> {
  let head = textureLoad(dataTextureC, vec2<i32>(0, N + 2), 0);
  let fresh = abs(head.w - DUST_MARK) > 0.5 || time < 0.1;
  if (row == 2) {
    if (k > 0) { return vec4<f32>(0.0); }
    var live = 0.0;
    if (!fresh) {
      for (var q = 0; q < DUST; q++) { live += step(1e-4, textureLoad(dataTextureC, vec2<i32>(q, N), 0).w); }
    }
    return vec4<f32>(live, 0.0, 0.0, DUST_MARK);
  }
  if (fresh || k >= DUST) { return vec4<f32>(0.0); }
  let a = textureLoad(dataTextureC, vec2<i32>(k, N), 0);
  let b = textureLoad(dataTextureC, vec2<i32>(k, N + 1), 0);
  if (a.w > 0.0) {
    // Drag stops a puff within a few hand-widths; then it wanders and sinks.
    let air = vec2<f32>(noise(a.xy * 2.5 + vec2<f32>(0.0, time * 0.4)), noise(a.yx * 2.5 + vec2<f32>(40.0, time * 0.35))) - 0.5;
    let vel = b.xyz * 0.95 + vec3<f32>(air.x * 0.00022 + 0.00004, air.y * 0.00016 - 0.00003, 0.0);
    let life = a.w - 1.0 / 160.0;
    if (life <= 0.0) { return vec4<f32>(0.0); }
    return select(vec4<f32>(vel, b.w), vec4<f32>(a.xyz + vel, life), row == 0);
  }
  let tick = floor(fract(time / 97.0) * 97.0 * 60.0);
  let r1 = hash12(vec2<f32>(f32(k) * 3.7 + 1.0, tick));
  let r2 = hash12(vec2<f32>(f32(k) * 5.3 + 9.0, tick + 31.0));
  let r3 = hash12(vec2<f32>(f32(k) * 2.9 + 23.0, tick + 77.0));
  var born = false;
  var src = vec2<i32>(0);
  // A gust hard enough to beat dust out, at the rows its front is crossing.
  let up = fract(time * 0.5) * 8.0 / 6.0;
  if (bass > 0.35 && up < 1.0 && r3 < 0.03) {
    born = true;
    src = vec2<i32>(i32(r1 * f32(N)), i32((1.0 - up) * f32(N - 1) + (r2 - 0.5) * 6.0));
  }
  // A click beats the curtain at one spot.
  let clicks = min(u32(u.config.y), 50u);
  for (var c: u32 = 0u; c < clicks; c = c + 1u) {
    let age = time - u.ripples[c].z;
    if (age <= 0.0 || age > 0.16 || r3 > 0.14) { continue; }
    let m = clickWorld(c);
    var best = 0.16;
    for (var q = 0; q < 144; q++) {
      let n = vec2<i32>(q % 12, q / 12) * 4 + vec2<i32>(2);
      let d = length(pPos(n.x, n.y).xy - m);
      if (d < best) { best = d; born = true; src = n + vec2<i32>(i32(r1 * 5.0) - 2, i32(r2 * 7.0) - 3); }
    }
  }
  if (!born) { return vec4<f32>(0.0); }
  let t = throwFrom(src.x, src.y, r2);
  return select(vec4<f32>(t[1], r1), vec4<f32>(t[0], 1.0), row == 0);
}

// ── Idea: wind shadow ─────────────────────────────────────────────────
// The gust front runs toward higher columns. A fold that stands out from the
// cloth takes the wind from the columns just behind it. 0 = open, 1 = lee.
fn shelter(i: i32, j: i32, z: f32) -> f32 {
  var crest = -1e3;
  for (var s = 2; s <= 8; s += 2) {
    if (i - s >= 0) { crest = max(crest, pPos(i - s, j).z - f32(s) * 0.006); }
  }
  return smoothstep(0.05, 0.17, crest - z);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let i = i32(gid.x);
  let j = i32(gid.y);
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  if (i < N && j >= N && j < N + 3) {
    textureStore(dataTextureA, vec2<i32>(i, j), dustStep(i, j - N, time, bass));
    return;
  }
  if (i >= N || j >= N) { return; }
  let windStr = mix(0.2, 2.0, u.zoom_params.x) * (1.0 + bass * 1.5);
  let weight = u.zoom_params.y;

  let rest = restPos(i, j);
  var pos = pPos(i, j);
  var prev = pPrev(i, j);
  if (pos.w < 0.5 || time < 0.1) {
    // Cold start: hang flat with a slight wave so the wind has a face to catch.
    let p0 = rest + vec3<f32>(0.0, 0.0, 0.04 * sin(f32(i) * 0.7));
    textureStore(dataTextureA, vec2<i32>(i, j), vec4<f32>(p0, 1.0));
    textureStore(dataTextureA, vec2<i32>(i + N, j), vec4<f32>(p0, 0.0));
    return;
  }

  var flags = flagsOf(i, j);
  if (isPinned(i, j)) {
    textureStore(dataTextureA, vec2<i32>(i, j), vec4<f32>(rest, 1.0));
    textureStore(dataTextureA, vec2<i32>(i + N, j), vec4<f32>(rest, f32(flags)));
    return;
  }

  let vel = (pos.xyz - prev.xyz) * mix(0.985, 0.97, weight);
  // Gravity: Fabric Weight (HEAD mapped it to the sag force too).
  var acc = vec3<f32>(0.0, -mix(0.00012, 0.0007, weight), 0.0);

  // HEAD's gust front: the wind field travels across the cloth column by column.
  let frontT = time * (0.5 + windStr * 0.5) - f32(i) * 0.06;
  let windX = noise(vec2<f32>(f32(i) * 0.1, frontT * 0.5)) * 2.0 - 1.0;
  let windY = noise(vec2<f32>(f32(j) * 0.1 + 50.0, frontT * 0.3)) * 2.0 - 1.0;
  let wind2 = noise(vec2<f32>(f32(i) * 0.3 + 100.0, frontT * 1.2)) * 2.0 - 1.0;
  let gust = (windX * 0.3 + windY * 0.1 + wind2 * 0.15) * windStr;
  // Wind presses on the cloth's face (z) and drags it sideways; the free hem
  // catches more of it (HEAD's hem lead).
  let hem = f32(j) / f32(N - 1);
  acc = acc + vec3<f32>(gust * 0.00012, 0.0, (gust + 0.25 * windStr) * 0.0006 * (0.4 + hem));

  // Idea — bass gust wave: a pressure front rolls up the cloth from the hem.
  let wave = exp(-pow((1.0 - hem) * 6.0 - fract(time * 0.5) * 8.0, 2.0));
  // The wind shadow of a deep fold takes most of the gust off the lee side.
  var open = 1.0;
  if (bass > 0.0) { open = 1.0 - 0.8 * shelter(i, j, pos.z); }
  acc.z = acc.z + bass * wave * 0.0016 * open;

  // A click beats the cloth: a short push that dents it. The dent then runs
  // out through the threads by itself.
  let clicks = min(u32(u.config.y), 50u);
  for (var c: u32 = 0u; c < clicks; c = c + 1u) {
    let age = time - u.ripples[c].z;
    if (age > 0.0 && age < 0.1) {
      let d = length(pos.xy - clickWorld(c));
      acc.z = acc.z - 0.0024 * exp(-d * d / 0.012);
    }
  }

  var np = pos.xyz + vel + acc;

  // Idea — grab: the held pointer drags the nearest fabric with it.
  if (pointerHeld()) {
    let m = pointerWorld();
    let d = length(pos.xy - m);
    let grab = smoothstep(0.16, 0.03, d);
    np = mix(np, vec3<f32>(m, pos.z + 0.02), grab * 0.2);
  }
  np.y = max(np.y, -2.5);
  textureStore(dataTextureA, vec2<i32>(i, j), vec4<f32>(np, 1.0));
  textureStore(dataTextureA, vec2<i32>(i + N, j), vec4<f32>(pos.xyz, f32(flags)));
}
