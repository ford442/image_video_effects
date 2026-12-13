// ═══════════════════════════════════════════════════════════════════
//  Quantum Mycelium — lens
//  Category: generative
//  Features: mouse-driven, audio-reactive, multi-pass, upgraded-rgba
//  Complexity: Medium
//  Created: 2026-12-13
//  Ideas: microscope focus pull — depth of field focused at the depth under
//         the pointer (centre when it is off the canvas); depth-aware bloom
//         of the signal pulses that does not leak across depth edges;
//         screen-space occlusion darkening crevices between hyphae
//  A packing: reads the march G-buffer in C (HDR rgb, depth 0..1, 1 = miss)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const GOLDEN: f32 = 2.39996323;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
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

  let display = acesToneMap(col);
  let lum = dot(display, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(select(0.35 + 0.65 * lum, lum * 0.8, dz >= 0.999), 0.04, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(1.0 - dz, 0.0, 0.0, 0.0));
}
