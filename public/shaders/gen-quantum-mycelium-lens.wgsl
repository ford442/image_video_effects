// ═══════════════════════════════════════════════════════════════════
//  Quantum Mycelium — lens
//  Category: generative
//  Features: mouse-driven, audio-reactive, multi-pass, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-13
//  Upgraded: 2026-12-28
//  Ideas: microscope focus pull — depth of field focused at the depth under
//         the pointer (centre when it is off the canvas); depth-aware bloom
//         of the signal pulses that does not leak across depth edges;
//         screen-space occlusion darkening crevices between hyphae
//  Ideas (2026-12-28): dust motes on the slide (treble) — specks far out of focus, each a soft
//         disc with a brighter edge, drifting slowly in front of everything and lit by the picture
//         behind them
//  A packing: reads the march G-buffer in C (HDR rgb, depth 0..1, 1 = miss)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const GOLDEN: f32 = 2.39996323;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn moteHash(p: vec2<f32>) -> vec3<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yxz + 33.33);
  return fract((p3.xxy + p3.yzz) * p3.zyx);
}

fn loadG(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<i32>(textureDimensions(writeTexture));
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dims)) { return; }
  let maxC = dims - vec2<i32>(1);
  let res = vec2<f32>(dims);
  let px = res.y / 360.0;             // kernels scale with the working size
  let bass = plasmaBuffer[0].x;

  let g = loadG(coord, maxC);
  let dz = g.a;

  // ── Idea: microscope focus pull ────────────────────────────────────
  // Focus on the depth under the pointer (generative rows are y-up), or the
  // centre when the pointer is parked off the canvas.
  var fuv = vec2<f32>(0.5, 0.5);
  let m = u.zoom_config.yz;
  if (all(m >= vec2<f32>(0.0)) && all(m <= vec2<f32>(1.0))) {
    fuv = vec2<f32>(m.x, 1.0 - m.y);
  }
  let fp = vec2<i32>(fuv * res);
  var focus = 0.0;
  for (var k = 0; k < 5; k++) {
    let o = vec2<i32>(select(0, 3, k == 1) - select(0, 3, k == 2), select(0, 3, k == 3) - select(0, 3, k == 4));
    focus += loadG(fp + o, maxC).a;
  }
  focus /= 5.0;
  let aperture = 26.0 * px * (1.0 + bass * 0.25);
  let coc = clamp(abs(dz - focus) * aperture, 0.0, 9.0 * px);

  var acc = g.rgb;
  var wsum = 1.0;
  var bloom = vec3<f32>(0.0);
  var occl = 0.0;
  for (var i = 0; i < 16; i++) {
    let fi = f32(i) + 0.5;
    let ang = fi * GOLDEN;
    let dir = vec2<f32>(cos(ang), sin(ang));
    // Depth-of-field disc.
    let r = coc * sqrt(fi / 16.0);
    let s = loadG(coord + vec2<i32>(round(dir * r)), maxC);
    let sCoc = clamp(abs(s.a - focus) * aperture, 0.0, 9.0 * px);
    // A sharp in-focus tap behind us must not bleed over a blurred one.
    let w = smoothstep(0.0, 1.0, sCoc - r + 1.0) * select(1.0, 0.0, coc < 0.5);
    acc += s.rgb * w;
    wsum += w;

    // ── Idea: depth-aware signal bloom ───────────────────────────────
    let rb = (3.0 + 11.0 * fi / 16.0) * px;
    let b = loadG(coord + vec2<i32>(round(dir * rb)), maxC);
    let hot = max(b.rgb - vec3<f32>(0.9), vec3<f32>(0.0));
    bloom += hot * exp(-abs(b.a - dz) * 10.0) * (1.0 - fi / 20.0);

    // ── Idea: screen-space occlusion between hyphae ───────────────────
    let ro = (2.0 + 6.0 * fract(fi * 0.618)) * px;
    let o = loadG(coord + vec2<i32>(round(dir * ro)), maxC);
    let closer = dz - o.a;
    occl += smoothstep(0.002, 0.03, closer) * (1.0 - smoothstep(0.08, 0.2, closer));
  }
  var col = acc / wsum;
  let ao = 1.0 - 0.55 * occl / 16.0 * step(dz, 0.999);
  col = col * ao + bloom * (0.12 + bass * 0.05);

  // ── Idea (2026-12-28): dust motes (lens pass only) ────────────────────
  // Dust on the cover slip is far from the focal plane, so a speck is a disc of confusion: flat
  // inside, a little brighter at the edge. One speck in some cells of a coarse grid that drifts
  // slowly; the disc widens with the aperture. A mote has no light of its own: it scatters the
  // blurred picture behind it, so it shows over the signal light and is lost over dark.
  let moteGate = smoothstep(0.0, 0.3, plasmaBuffer[0].z);
  var mote = 0.0;
  if (moteGate > 0.0) {
    let time = u.config.x;
    let mp = (vec2<f32>(coord) + 0.5) / res.y * 5.0 + vec2<f32>(time * 0.021, time * 0.013);
    let mc = floor(mp);
    for (var j = -1; j <= 1; j++) {
      for (var i = -1; i <= 1; i++) {
        let c = mc + vec2<f32>(f32(i), f32(j));
        let h = moteHash(c);
        if (h.z < 0.45) {
          let ctr = c + 0.5 + (h.xy - 0.5) * 0.8 + 0.06 * vec2<f32>(sin(time * 0.3 + h.x * 40.0), cos(time * 0.23 + h.y * 40.0));
          let rad = (0.10 + 0.22 * h.z) * (1.0 + bass * 0.25);
          let dm = length(mp - ctr) / rad;
          mote = max(mote, (1.0 - smoothstep(0.9, 1.0, dm)) * (0.45 + 0.55 * smoothstep(0.55, 0.95, dm)) * (0.5 + h.y));
        }
      }
    }
    let behind = max(col, bloom * 0.5) + vec3<f32>(0.015, 0.012, 0.02);
    col += min(behind * vec3<f32>(1.0, 0.96, 0.88) * mote * moteGate * 0.8, vec3<f32>(1.5));
  }

  let display = acesToneMap(col);
  let lum = dot(display, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(select(0.35 + 0.65 * lum, lum * 0.8, dz >= 0.999) + mote * moteGate * 0.1, 0.04, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(1.0 - dz, 0.0, 0.0, 0.0));
}
