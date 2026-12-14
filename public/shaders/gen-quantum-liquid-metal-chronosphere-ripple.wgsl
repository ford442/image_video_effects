// ═══════════════════════════════════════════════════════════════════
//  Quantum Liquid-Metal Chronosphere: capillary skin step pass
//  Category: generative
//  Complexity: Medium
//  Ideas: persistent capillary-wave skin (wave-equation height field)
//  A packing: rgb = previous display (echo carry), a = h,hPrev 12-bit pair
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn unpackH(v: f32) -> vec2<f32> {
  if (v <= 0.0) { return vec2<f32>(0.0); } // cleared texture = flat skin
  let q = v;
  let hi = floor(q / 4096.0);
  let lo = q - hi * 4096.0;
  return vec2<f32>(lo, hi) / 4095.0 * 2.0 - 1.0;
}

fn packH(h: f32, hp: f32) -> f32 {
  let a = round(clamp(h * 0.5 + 0.5, 0.0, 1.0) * 4095.0);
  let b = round(clamp(hp * 0.5 + 0.5, 0.0, 1.0) * 4095.0);
  return a + b * 4096.0;
}

fn hAt(c: vec2<i32>, res: vec2<i32>) -> f32 {
  // Solid rim: reflect at the frame edge.
  let cc = clamp(c, vec2<i32>(0), res - vec2<i32>(1));
  return unpackH(textureLoad(dataTextureC, cc, 0).a).x;
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let res = vec2<i32>(u.config.zw);
  let c = vec2<i32>(id.xy);
  if (c.x >= res.x || c.y >= res.y) { return; }
  let resF = vec2<f32>(res);
  let time = u.config.x;
  let tension = u.zoom_params.y;
  let flow = u.zoom_params.z;
  let audio = plasmaBuffer[0].xyz;

  let prev = textureLoad(dataTextureC, c, 0);
  let hh = unpackH(prev.a);
  // Wave speed grows with surface tension (capillary dispersion), damping with density.
  let k = mix(0.12, 0.42, clamp((tension - 0.1) / 1.9, 0.0, 1.0));
  let lap = hAt(c + vec2<i32>(1, 0), res) + hAt(c - vec2<i32>(1, 0), res)
          + hAt(c + vec2<i32>(0, 1), res) + hAt(c - vec2<i32>(0, 1), res) - 4.0 * hh.x;
  let damp = 0.985 - u.zoom_params.x * 0.02;
  var hn = (2.0 * hh.x - hh.y + k * lap) * damp;

  let p = vec2<f32>(c) + 0.5;
  let rad = max(resF.y * 0.018, 2.0);

  // Pointer drag (gen rows: storage row 0 is the bottom, pointer is y-down).
  if (u.zoom_config.y >= 0.0 && u.zoom_config.z >= 0.0) {
    let m = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z) * resF;
    let dm = length(p - m);
    let press = select(0.08, 0.35, u.zoom_config.w > 0.0);
    hn -= press * exp(-dm * dm / (rad * rad));
  }

  // Clicks drop a stone once, while fresh.
  for (var i = 0; i < 50; i = i + 1) {
    if (f32(i) >= u.config.y) { break; }
    let r = u.ripples[i];
    let age = time - r.z;
    if (age < 0.0 || age > 0.12) { continue; }
    let rc = vec2<f32>(r.x, 1.0 - r.y) * resF;
    let dr = length(p - rc);
    hn -= 0.9 * exp(-dr * dr / (rad * rad * 2.0));
  }

  // Bass rain: drops land on the sphere's face at a beat-gated rate.
  let slot = floor(time * (2.0 + flow * 2.0));
  let dropUv = vec2<f32>(hash21(vec2<f32>(slot, 1.7)), hash21(vec2<f32>(slot, 9.3)));
  let ctr = 0.5 * resF + (dropUv - 0.5) * resF.y * 0.55;
  let dd = length(p - ctr);
  let fresh = fract(time * (2.0 + flow * 2.0));
  hn -= (0.03 + audio.x * 0.3) * step(fresh, 0.25) * exp(-dd * dd / (rad * rad));

  hn = clamp(hn, -1.0, 1.0);
  textureStore(dataTextureA, c, vec4<f32>(prev.rgb, packH(hn, hh.x)));
}
