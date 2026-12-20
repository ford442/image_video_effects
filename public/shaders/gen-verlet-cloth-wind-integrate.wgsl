// ═══════════════════════════════════════════════════════════════════
//  Verlet Cloth Wind — integrate
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-14
//  A packing: cloth lattice, see the layout block below
// ═══════════════════════════════════════════════════════════════════
//  Verlet step: x' = x + (x - x_prev)·damping + a, with gravity, the
//  gust-front wind, bass gusts and the pointer grab. Constraints follow.

#include "_prelude.wgsl"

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

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let i = i32(gid.x);
  let j = i32(gid.y);
  if (i >= N || j >= N) { return; }
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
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
  acc.z = acc.z + bass * wave * 0.0016;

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
