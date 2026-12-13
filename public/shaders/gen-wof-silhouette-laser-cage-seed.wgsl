// ═══════════════════════════════════════════════════════════════════
//  WoF Silhouette Laser Cage — seed
//  Category: generative
//  Features: audio-reactive, multi-pass, upgraded-rgba
//  Created: 2026-12-13
//  A packing: (seed uv.x, seed uv.y, inside flag, flood pass count)
// ═══════════════════════════════════════════════════════════════════
//  Marks the cast's silhouette: near depth or, when the depth map is flat,
//  dark shapes. Pixels on the inner edge of the silhouette become jump-flood
//  seeds. With no picture bound, two dancers stand on the procedural stage.

#include "_prelude.wgsl"

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn capsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

// Signed distance of one dancer, in y-up space (aspect-corrected x).
fn dancer(p: vec2<f32>, c: vec2<f32>, t: f32, ph: f32) -> f32 {
  let sway = sin(t * 2.1 + ph);
  let hip = c + vec2<f32>(0.02 * sway, 0.0);
  let neck = hip + vec2<f32>(0.015 * sway, 0.2);
  var d = capsule(p, hip, neck, 0.045);
  d = min(d, length(p - (neck + vec2<f32>(0.0, 0.07))) - 0.05);
  let armL = neck + vec2<f32>(-0.12, 0.05 + 0.09 * sin(t * 2.7 + ph));
  let armR = neck + vec2<f32>(0.12, 0.05 + 0.09 * sin(t * 2.7 + ph + 2.4));
  d = min(d, capsule(p, neck, armL, 0.018));
  d = min(d, capsule(p, neck, armR, 0.018));
  d = min(d, capsule(p, hip, hip + vec2<f32>(-0.06 - 0.03 * sway, -0.26), 0.022));
  d = min(d, capsule(p, hip, hip + vec2<f32>(0.06 - 0.03 * sway, -0.26), 0.022));
  return d;
}

fn stageMask(up: vec2<f32>, aspect: f32, t: f32) -> bool {
  let p = vec2<f32>(up.x * aspect, up.y);
  let d = min(dancer(p, vec2<f32>(aspect * 0.36, 0.38), t, 0.0),
              dancer(p, vec2<f32>(aspect * 0.64, 0.36), t, 1.7));
  return d < 0.0;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let pixel = vec2<i32>(gid.xy);
  if (any(pixel >= dimsI)) { return; }
  let res = vec2<f32>(dims);
  let t = u.config.x;

  var srcSum = 0.0;
  var dMin = 1.0;
  var dMax = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
    let dz = textureSampleLevel(readDepthTexture, non_filtering_sampler, o, 0.0).r;
    dMin = min(dMin, dz);
    dMax = max(dMax, dz);
  }
  let hasSource = srcSum > 0.02;
  let useDepth = dMax - dMin > 0.08;
  // Silhouette threshold: Threshold slider, nudged by the key the source offers.
  let thr = mix(0.25, 0.85, u.zoom_params.y);

  var inside: array<bool, 5>;
  let offs = array<vec2<i32>, 5>(vec2<i32>(0, 0), vec2<i32>(1, 0), vec2<i32>(-1, 0), vec2<i32>(0, 1), vec2<i32>(0, -1));
  for (var k = 0; k < 5; k++) {
    let q = clamp(pixel + offs[k], vec2<i32>(0), dimsI - vec2<i32>(1));
    let quv = (vec2<f32>(q) + 0.5) / res;
    if (hasSource) {
      var key: f32;
      if (useDepth) {
        key = 1.0 - textureLoad(readDepthTexture, q, 0).r;
      } else {
        key = 1.0 - luma(textureLoad(readTexture, q, 0).rgb);
      }
      inside[k] = key > thr;
    } else {
      inside[k] = stageMask(quv, res.x / res.y, t);
    }
  }

  let edge = inside[0] && !(inside[1] && inside[2] && inside[3] && inside[4]);
  let uv = (vec2<f32>(pixel) + 0.5) / res;
  var seed = vec2<f32>(-1.0, -1.0);
  if (edge) { seed = uv; }
  textureStore(dataTextureA, pixel, vec4<f32>(seed, select(0.0, 1.0, inside[0]), 0.0));
}
