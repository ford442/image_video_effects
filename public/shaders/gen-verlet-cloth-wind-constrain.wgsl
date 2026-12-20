// ═══════════════════════════════════════════════════════════════════
//  Verlet Cloth Wind — constraints
//  Category: generative
//  Features: mouse-driven, multi-pass, simulation, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-14
//  A packing: cloth lattice, see the layout block below
// ═══════════════════════════════════════════════════════════════════
//  One Jacobi relaxation of the distance constraints (structural, shear
//  and bend links). Repeated by the graph. A held pointer can tear an
//  overstretched link; a torn link re-knits once its ends meet again.

#include "_prelude.wgsl"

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

fn linkCorr(p: vec3<f32>, q: vec3<f32>, rest: f32) -> vec3<f32> {
  let d = q - p;
  let len = length(d);
  if (len < 1e-6) { return vec3<f32>(0.0); }
  return d * (0.5 * (len - rest) / len);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let i = i32(gid.x);
  let j = i32(gid.y);
  if (i >= N || j >= N) { return; }
  let me = pPos(i, j);
  let prev = pPrev(i, j);
  var flags = flagsOf(i, j);
  let l = restLen();
  let ld = length(l);
  let stiff = mix(0.1, 0.8, u.zoom_params.z);

  // Tearing (only while the pointer is held), self-mending once released.
  // Tearing only near the held pointer, and only for badly overstretched links.
  let held = pointerHeld() && length(me.xy - pointerWorld()) < 0.3;
  if (i < N - 1) {
    let len = length(pPos(i + 1, j).xyz - me.xyz);
    if (held && len > l.x * 3.0) { flags = flags | 1u; }
    if (!pointerHeld() && len < l.x * 1.15) { flags = flags & ~1u; }
  }
  if (j < N - 1) {
    let len = length(pPos(i, j + 1).xyz - me.xyz);
    if (held && len > l.y * 3.0) { flags = flags | 2u; }
    if (!pointerHeld() && len < l.y * 1.15) { flags = flags & ~2u; }
  }

  if (isPinned(i, j)) {
    textureStore(dataTextureA, vec2<i32>(i, j), me);
    textureStore(dataTextureA, vec2<i32>(i + N, j), vec4<f32>(prev.xyz, f32(flags)));
    return;
  }

  var corr = vec3<f32>(0.0);
  var cnt = 0.0;
  let p = me.xyz;
  // Structural links (skip torn ones; a link's flag lives on its left/top end).
  if (i < N - 1 && (flags & 1u) == 0u) { corr += linkCorr(p, pPos(i + 1, j).xyz, l.x); cnt += 1.0; }
  if (i > 0 && (flagsOf(i - 1, j) & 1u) == 0u) { corr += linkCorr(p, pPos(i - 1, j).xyz, l.x); cnt += 1.0; }
  if (j < N - 1 && (flags & 2u) == 0u) { corr += linkCorr(p, pPos(i, j + 1).xyz, l.y); cnt += 1.0; }
  if (j > 0 && (flagsOf(i, j - 1) & 2u) == 0u) { corr += linkCorr(p, pPos(i, j - 1).xyz, l.y); cnt += 1.0; }
  // Shear and bend links, only while this particle's own links are whole.
  if (flags == 0u) {
    for (var k = 0; k < 4; k++) {
      let o = vec2<i32>(select(-1, 1, (k & 1) == 1), select(-1, 1, k >= 2));
      let q = vec2<i32>(i, j) + o;
      if (all(q >= vec2<i32>(0)) && all(q < vec2<i32>(N)) && flagsOf(q.x, q.y) == 0u) {
        corr += linkCorr(p, pPos(q.x, q.y).xyz, ld) * 0.7; cnt += 0.7;
      }
    }
    if (i > 1 && i < N - 2) {
      corr += (linkCorr(p, pPos(i + 2, j).xyz, 2.0 * l.x) + linkCorr(p, pPos(i - 2, j).xyz, 2.0 * l.x)) * stiff;
      cnt += 2.0 * stiff;
    }
    if (j > 1 && j < N - 2) {
      corr += (linkCorr(p, pPos(i, j + 2).xyz, 2.0 * l.y) + linkCorr(p, pPos(i, j - 2).xyz, 2.0 * l.y)) * stiff;
      cnt += 2.0 * stiff;
    }
  }
  // Jacobi PBD: average the per-link half corrections, over-relaxed 1.5x.
  let np = p + corr * (1.5 / max(cnt, 1.0));
  textureStore(dataTextureA, vec2<i32>(i, j), vec4<f32>(np, 1.0));
  textureStore(dataTextureA, vec2<i32>(i + N, j), vec4<f32>(prev.xyz, f32(flags)));
}
