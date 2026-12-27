// ═══════════════════════════════════════════════════════════════════
//  Verlet Cloth Wind
//  Category: generative
//  Features: generative, audio-reactive, mouse-driven, temporal, depth-aware,
//            upgraded-rgba, aces-tone-map, chromatic-aberration
//  Complexity: High
//  Created: 2026-05-30
//  Upgraded: 2026-06-06, 2026-09-15, 2026-09-27, 2026-10-25, 2026-12-14, 2026-12-27
//  Ideas (2026-12-27): dust shaken off a hard gust (bass) or beaten out by a
//         click, which also dents the cloth; stitched panel seams (mids); wind
//         shadow in the lee of a deep fold (bass). All zero in silence with no
//         click.
//  Ideas (2026-12-14, multipass): a real Verlet cloth (48x48 particles,
//         structural/shear/bend links) hung from curtain rings, so it
//         scallops between rings and billows in 3D; grab-and-tear with the
//         pointer, and torn links re-knit when their ends meet; bass gust
//         wave rolling up from the hem
//  Ideas (earlier): gust-front propagation sweeping wind across the lattice; thread-tension sheen along warp/weft; hem lead on the free edge; fold occlusion in concave valleys; selvage stiffness; slack drape
//  Graph: integrate (…-integrate) -> constrain (…-constrain, repeat 10) -> this pass
//  A packing: cloth lattice (pos, 1 | prev, link flags) in a 96x48 corner;
//             dust puffs in rows 48-50 (layout in the integrate pass);
//             this pass copies them through and writes ACES only to writeTexture
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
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

const DUST: i32 = 32;
const DUST_MARK: f32 = 512.0;

fn bilin(g: vec2<f32>) -> vec3<f32> {
  let c = clamp(vec2<i32>(floor(g)), vec2<i32>(0), vec2<i32>(N - 2));
  let f = g - vec2<f32>(c);
  let p00 = pPos(c.x, c.y).xyz;
  let p10 = pPos(c.x + 1, c.y).xyz;
  let p01 = pPos(c.x, c.y + 1).xyz;
  let p11 = pPos(c.x + 1, c.y + 1).xyz;
  return mix(mix(p00, p10, f.x), mix(p01, p11, f.x), f.y);
}

// Mild perspective: nearer cloth (z > 0) spreads out on screen.
fn proj(p: vec3<f32>) -> vec2<f32> {
  return p.xy / (1.0 - p.z * 0.25);
}

// Newton on the lattice: the cloth point that projects to tgt.
fn solveFrom(g0: vec2<f32>, tgt: vec2<f32>) -> vec3<f32> {
  var g = g0;
  var res = 1e9;
  for (var it = 0; it < 8; it++) {
    let c = clamp(vec2<i32>(floor(g)), vec2<i32>(0), vec2<i32>(N - 2));
    let f = g - vec2<f32>(c);
    let p00 = pPos(c.x, c.y).xyz;
    let p10 = pPos(c.x + 1, c.y).xyz;
    let p01 = pPos(c.x, c.y + 1).xyz;
    let p11 = pPos(c.x + 1, c.y + 1).xyz;
    let P = mix(mix(p00, p10, f.x), mix(p01, p11, f.x), f.y);
    let Pu = proj(mix(p10 - p00, p11 - p01, f.y) + P) - proj(P);
    let Pv = proj(mix(p01 - p00, p11 - p10, f.x) + P) - proj(P);
    let r = tgt - proj(P);
    res = length(r);
    let det = Pu.x * Pv.y - Pu.y * Pv.x;
    if (abs(det) < 1e-9) { break; }
    var step = vec2<f32>(r.x * Pv.y - r.y * Pv.x, Pu.x * r.y - Pu.y * r.x) / det;
    let sl = length(step);
    if (sl > 4.0) { step = step * (4.0 / sl); }
    g = clamp(g + step, vec2<f32>(0.0), vec2<f32>(f32(N - 1)));
  }
  return vec3<f32>(g, res);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(gid.xy);
  // Carry the lattice through (this pass writes A).
  if (coord.x < 2 * N && coord.y < N + 3) {
    textureStore(dataTextureA, coord, textureLoad(dataTextureC, coord, 0));
  }
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let windStr = mix(0.2, 2.0, u.zoom_params.x) * (1.0 + bass * 1.5);
  let sheen = u.zoom_params.w;

  // ── Find the cloth point under this pixel (Newton on the lattice) ──
  let aspect = resolution.x / resolution.y;
  let tgt = (uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  let l = restLen();
  // Coarse search: the two nearest of a 7x7 set of lattice nodes seed
  // Newton, so folded or blown-aside cloth is still found.
  var g1 = vec2<f32>(0.0);
  var g2 = vec2<f32>(0.0);
  var b1 = 1e9;
  var b2 = 1e9;
  for (var cj = 0; cj < 7; cj++) {
    for (var ci = 0; ci < 7; ci++) {
      let n = vec2<i32>(ci * (N - 1) / 6, cj * (N - 1) / 6);
      let d = length(proj(pPos(n.x, n.y).xyz) - tgt);
      if (d < b1) { b2 = b1; g2 = g1; b1 = d; g1 = vec2<f32>(n); }
      else if (d < b2) { b2 = d; g2 = vec2<f32>(n); }
    }
  }
  var sol = solveFrom(g1, tgt);
  if (sol.z > min(l.x, l.y) * 0.5) {
    let sol2 = solveFrom(g2, tgt);
    if (sol2.z < sol.z) { sol = sol2; }
  }
  let g = sol.xy;
  let res = sol.z;
  let cell = clamp(vec2<i32>(floor(g)), vec2<i32>(0), vec2<i32>(N - 2));
  let torn = ((flagsOf(cell.x, cell.y) | flagsOf(cell.x, cell.y + 1)) & 1u) != 0u
          || ((flagsOf(cell.x, cell.y) | flagsOf(cell.x + 1, cell.y)) & 2u) != 0u;
  let hit = res < min(l.x, l.y) * 0.6 && !torn;

  // Backdrop: dark room, with the cloth's soft shadow behind it.
  let vignetteUV = uv * (1.0 - uv);
  let vignette = clamp(vignetteUV.x * vignetteUV.y * 15.0, 0.0, 1.0);
  var color = vec3<f32>(0.035, 0.015, 0.05) * (0.6 + 0.4 * uv.y) * vignette;
  var alpha = 0.35;
  var outDepth = depth * 0.5;
  var clothZ = -1e3;

  if (hit) {
    let c = cell;
    let f = g - vec2<f32>(c);
    let p00 = pPos(c.x, c.y).xyz;
    let p10 = pPos(c.x + 1, c.y).xyz;
    let p01 = pPos(c.x, c.y + 1).xyz;
    let p11 = pPos(c.x + 1, c.y + 1).xyz;
    let P = mix(mix(p00, p10, f.x), mix(p01, p11, f.x), f.y);
    let du = mix(p10 - p00, p11 - p01, f.y);
    let dv = mix(p01 - p00, p11 - p10, f.x);
    // v runs down the cloth, so -dv points up; front face is +z.
    var normal = normalize(cross(du, -dv));
    let backFace = normal.z < 0.0;
    normal = normal * select(1.0, -1.0, backFace);
    let h = P.z;
    clothZ = h;
    let stretch = max(length(du) / l.x - 1.0, 0.0) + max(length(dv) / l.y - 1.0, 0.0);

    // ── HEAD shading, fed by the 3D cloth ──
    let light = normalize(vec3<f32>(0.5, 0.8, 0.6));
    let diff = max(dot(normal, light), 0.0);
    let backLight = normalize(vec3<f32>(-0.3, -0.5, 0.4));
    let backDiff = max(dot(normal, backLight), 0.0) * 0.25;
    let halfDir = normalize(light + vec3<f32>(0.0, 0.0, 1.0));
    let spec = pow(max(dot(normal, halfDir), 0.0), 80.0) * sheen * (1.0 + bass * 2.0);
    var fabric = mix(vec3<f32>(0.15, 0.05, 0.25), vec3<f32>(0.6, 0.2, 0.5), diff);
    // The reverse of the fabric is the duller lining.
    fabric = fabric * select(1.0, 0.6, backFace);
    color = fabric + vec3<f32>(0.9, 0.85, 1.0) * spec;
    color = color + fabric * backDiff;
    let sss = max(0.0, -dot(normal, light)) * 0.15;
    color = color + vec3<f32>(0.4, 0.1, 0.3) * sss;
    color = color + vec3<f32>(0.3, 0.1, 0.4) * abs(h) * windStr * 0.5;
    // Thread-tension sheen along warp/weft, now from the real link strain.
    let warpHi = pow(1.0 - abs(fract(g.x) - 0.5) * 2.0, 8.0) * stretch * 1.5;
    let weftHi = pow(1.0 - abs(fract(g.y) - 0.5) * 2.0, 8.0) * stretch * 1.5;
    color = color + vec3<f32>(0.5, 0.65, 0.9) * (warpHi + weftHi) * (0.6 + bass * 0.8);
    // Fold occlusion: cloth behind its neighbours sits in a valley.
    let gi = vec2<i32>(round(g));
    let nAvg = (pPos(gi.x + 2, gi.y).z + pPos(gi.x - 2, gi.y).z + pPos(gi.x, gi.y + 2).z + pPos(gi.x, gi.y - 2).z) * 0.25;
    let fold = clamp((nAvg - h) * 6.0, 0.0, 1.0);
    color = color * (1.0 - fold * 0.5);
    // Slack drape: unstrained cloth hangs a little darker than taut panels.
    let slack = exp(-stretch * 22.0);
    color = color * (1.0 - slack * (1.0 - fold) * 0.18);

    // ── Idea: wind shadow ──
    // The lee of a deep fold is out of the gust: a cool, quiet strip on the
    // downwind side only (the integrate pass also takes the push off it).
    if (bass > 0.0) {
      var crest = -1e3;
      for (var s = 2; s <= 8; s += 2) {
        if (g.x - f32(s) >= 0.0) { crest = max(crest, bilin(vec2<f32>(g.x - f32(s), g.y)).z - f32(s) * 0.006); }
      }
      let lee = smoothstep(0.05, 0.17, crest - h) * clamp(bass * 1.4, 0.0, 1.0);
      color = color * mix(vec3<f32>(1.0), vec3<f32>(0.44, 0.5, 0.68), lee);
    }

    // ── Idea: stitched seams ──
    // Three panels, joined under the rings of columns 16 and 32. Twin rows of
    // topstitching beside each join; a thread shines only where it lies
    // across the light, and the silk puckers between stitches.
    if (mids > 0.0) {
      let sx = min(abs(g.x - 16.0), abs(g.x - 32.0));
      if (sx < 2.0) {
        let m = clamp(mids * 1.5, 0.0, 1.0);
        let cellPx = l.x * resolution.y * 0.5;
        let half = max(0.075, 0.7 / cellPx);
        let along = fract(g.y * 0.8);
        let thread = exp(-pow((sx - 0.36) / half, 2.0)) * smoothstep(0.0, 0.12, along) * smoothstep(0.7, 0.58, along);
        let T = dv / max(length(dv), 1e-6);
        let th = dot(T, halfDir);
        let glint = pow(clamp(1.0 - th * th, 0.0, 1.0), 7.0);
        let join = exp(-pow(sx / half, 2.0));
        let pucker = cos(TAU * (along - 0.35)) * exp(-sx * sx * 1.6);
        color = color * (1.0 - m * (join * 0.45 + pucker * 0.13));
        color = mix(color, vec3<f32>(0.5, 0.4, 0.55) + vec3<f32>(1.5, 1.35, 1.6) * glint, thread * m * 0.85);
      }
    }
    let weave = hash12(uv * 300.0) * 0.05;
    color = color * (1.0 + weave) * mix(0.55, 1.0, vignette);
    let density = smoothstep(-0.5, 0.5, diff);
    alpha = clamp(density * (1.0 + abs(h) * 0.3) * (0.5 + depth * 0.5) + 0.35, 0.0, 1.0);
    outDepth = clamp(0.6 + h * 0.8, 0.0, 1.0);
  }

  // ── Idea: dust off a hard gust ──
  // Puffs thrown by the integrate pass, lit from the window side: a soft haze
  // that spreads and thins, with a few motes that catch the light.
  let dustHead = textureLoad(dataTextureC, vec2<i32>(0, N + 2), 0);
  if (dustHead.x > 0.5 && abs(dustHead.w - DUST_MARK) < 0.5) {
    var haze = 0.0;
    var motes = 0.0;
    let pxW = 2.0 / resolution.y * max(1.0, resolution.y / 540.0);
    for (var k = 0; k < DUST; k++) {
      let a = textureLoad(dataTextureC, vec2<i32>(k, N), 0);
      if (a.w <= 0.0 || a.z < clothZ - 0.03) { continue; }
      let d = tgt - proj(a.xyz);
      if (dot(d, d) > 0.09) { continue; }
      let seed = textureLoad(dataTextureC, vec2<i32>(k, N + 1), 0).w;
      let radius = 0.02 + (0.06 + 0.07 * seed) * (1.0 - a.w * a.w);
      // Torn edges: the puff is a scrap of cloud, not a ball.
      let cloud = noise(d * 26.0 + seed * 61.0) * 0.65 + noise(d * 58.0 + seed * 23.0) * 0.35;
      let d2 = dot(d, d) / (radius * radius) + (cloud - 0.5) * 1.6;
      let fade = smoothstep(1.0, 0.94, a.w) * smoothstep(0.0, 0.55, a.w);
      haze += exp(-max(d2, 0.0) * 1.3) * smoothstep(0.2, 0.75, cloud) * fade * 0.42;
      for (var q = 0; q < 6; q++) {
        let o = vec2<f32>(hash12(vec2<f32>(seed * 91.0 + f32(q), 3.0)), hash12(vec2<f32>(seed * 57.0 + f32(q), 8.0))) * 2.0 - 1.0;
        let e = (d - o * radius * 1.35) / pxW;
        motes += exp(-dot(e, e) * 1.2) * fade * (0.4 + 0.6 * hash12(vec2<f32>(seed * 23.0, f32(q))));
      }
    }
    haze = min(haze, 0.7);
    motes = min(motes, 1.2);
    color = color * (1.0 - haze * 0.55) + vec3<f32>(0.6, 0.49, 0.42) * haze + vec3<f32>(1.0, 0.86, 0.7) * motes * 0.8;
    alpha = clamp(max(alpha, haze + motes * 0.7), 0.0, 1.0);
  }

  color = acesToneMap(color * 1.1);
  textureStore(writeTexture, coord, vec4<f32>(color, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
