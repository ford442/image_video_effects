// ═══════════════════════════════════════════════════════════════════════════════
//  gen-jfa-burn-front — seed
//
//  Places the ignition points the flood will spread. Eight anchors stay on
//  the border so a front always exists. Kindling adds interior sparks on a
//  stable grid (bright source pixels, or parchment fibers when no picture
//  is bound). The pointer and clicks drop more.
//
//  A packing: (seed uv, dist², id). Empty seeds are xy < 0.
//  (0,0) restarts the flood jump counter in extraBuffer[133], same handoff
//  as jfa-aurora-seed. The counter only has to survive the passes of this
//  frame; the engine clears extraBuffer at the next frame.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  let h = q.x * (q.y + 33.33) + q.y * (q.x + 33.33);
  return fract(h);
}

fn perimeter(i: i32) -> vec2<f32> {
  let s = fract(f32(i) * 0.125 + 0.04) * 4.0;
  if (s < 1.0) { return vec2<f32>(s, 0.03); }
  if (s < 2.0) { return vec2<f32>(0.97, s - 1.0); }
  if (s < 3.0) { return vec2<f32>(1.0 - (s - 2.0), 0.97); }
  return vec2<f32>(0.03, 1.0 - (s - 3.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let pixel = vec2<i32>(gid.xy);
  let res = vec2<f32>(u.config.zw);
  let resI = vec2<i32>(res);
  if (pixel.x >= resI.x || pixel.y >= resI.y) { return; }

  let uv = (vec2<f32>(pixel) + 0.5) / res;
  let time = u.config.x;
  let kindling = u.zoom_params.y;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var s = 0; s < 5; s = s + 1) {
    let o = vec2<f32>(0.2 + 0.15 * f32(s), 0.3 + 0.1 * f32(s));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let blank = srcSum < 0.02;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let luma = dot(src, vec3<f32>(0.2126, 0.7152, 0.0722));

  var seed = vec2<f32>(-1.0, -1.0);
  var sid = -1.0;
  var lit = false;

  for (var i = 0; i < 8; i = i + 1) {
    let a = perimeter(i);
    if (length(uv - a) < 0.022) {
      lit = true;
      seed = a;
      sid = f32(i) / 8.0;
    }
  }

  // A few extra sparks. On a picture they sit on bright kindling; on parchment, a sparse scatter.
  let cells = mix(6.0, 16.0, kindling);
  let g = floor(uv * cells);
  let h = hash21(g + vec2<f32>(2.0, 5.0));
  let center = (g + 0.5) / cells;
  let want = select(luma > 0.62, true, blank);
  if (!lit && length(uv - center) < 0.02 && h < kindling * 0.12 && want) {
    lit = true;
    seed = center;
    sid = h;
  }

  if (down && length(uv - mouse) < 0.03) {
    lit = true;
    seed = mouse;
    sid = 0.5;
  }

  let nRip = min(u32(u.config.y), 50u);
  for (var k = 0u; k < nRip; k = k + 1u) {
    let rp = u.ripples[k];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.2 && length(uv - rp.xy) < 0.028) {
      lit = true;
      seed = rp.xy;
      sid = f32(k) / 50.0;
    }
  }

  let dist2 = select(1e6, 0.0, lit);
  let packed = select(vec2<f32>(-1.0, -1.0), seed, lit);
  textureStore(dataTextureA, pixel, vec4<f32>(packed, dist2, sid));

  if (gid.x == 0u && gid.y == 0u) {
    extraBuffer[133] = 0.0;
  }
}
