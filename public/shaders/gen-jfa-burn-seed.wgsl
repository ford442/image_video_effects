// ═══════════════════════════════════════════════════════════════════════════════
//  gen-jfa-burn-front — seed
//
//  Places the ignition points the flood will spread. Eight anchors stay on
//  the border so a front always exists. Kindling adds interior sparks on a
//  stable grid (bright source pixels, or parchment fibers when no picture
//  is bound). The pointer and clicks drop more.
//
//  Drawn fuse: while the pointer is held, the thin core of its ignition disc
//  is stamped with its birth time (id = 2 + seconds). Those pixels find
//  themselves in last frame's field (C: dist² == 0, id >= 2) and stay lit
//  until the 10 s segment ends, so a drag leaves a burning line.
//
//  With no picture bound the generator stage shows storage row 0 at the
//  bottom, so the pointer and clicks are flipped to storage uv in that mode.
//
//  Upgraded: 2026-12-21
//  A packing: (seed uv, dist², id). Empty seeds are xy < 0. Ids below 2 are
//  plain seeds; id >= 2 is a fuse born at (id - 2) seconds.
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
  let mouseRaw = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var s = 0; s < 5; s = s + 1) {
    let o = vec2<f32>(0.2 + 0.15 * f32(s), 0.3 + 0.1 * f32(s));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let blank = srcSum < 0.02;
  // Pointer in storage uv: flipped when the generator stage presents row 0 at the bottom.
  let mouse = vec2<f32>(mouseRaw.x, select(mouseRaw.y, 1.0 - mouseRaw.y, blank));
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

  // Drawn fuse: a fuse pixel from last frame's field re-seeds itself while
  // its birth time is inside the current segment.
  let was = textureLoad(dataTextureC, pixel, 0);
  let born = was.w - 2.0;
  if (was.x >= 0.0 && was.z == 0.0 && was.w >= 2.0 && born <= time && floor(born / 10.0) == floor(time / 10.0)) {
    lit = true;
    seed = was.xy;
    sid = was.w;
  }

  if (down && length(uv - mouse) < 0.03) {
    lit = true;
    seed = mouse;
    // The core of the disc is the fuse; the rest is HEAD's transient seed.
    sid = select(0.5, 2.0 + time, length(uv - mouse) < 0.008);
  }

  let nRip = min(u32(u.config.y), 50u);
  for (var k = 0u; k < nRip; k = k + 1u) {
    let rp = u.ripples[k];
    let age = time - rp.z;
    let rpos = vec2<f32>(rp.x, select(rp.y, 1.0 - rp.y, blank));
    if (rp.z > 0.0 && age >= 0.0 && age < 1.2 && length(uv - rpos) < 0.028) {
      lit = true;
      seed = rpos;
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
