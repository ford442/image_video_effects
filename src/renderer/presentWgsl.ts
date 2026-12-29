/**
 * presentWgsl.ts
 *
 * WGSL shared by every pass that puts the working texture on an 8-bit screen: the
 * present blit (ShaderTemplates.ts), the direct-to-swapchain variant
 * (webgpu/directPresent.ts) and the stage outputs
 * (public/shaders/_output/corner_pin.wgsl). One source, so the paths cannot drift
 * apart: the blit and the direct variant must write the same bytes for the same
 * colour at the same pixel. See docs/COLOR_PIPELINE.md.
 *
 * corner_pin.wgsl is a stand-alone module (it is compiled as is by tests), so it
 * carries a verbatim copy of both blocks; presentWgsl.test.ts fails when they differ.
 */

/**
 * Encode + dither.
 *
 * The noise is interleaved gradient noise (Jimenez 2014) in 0.32 fixed point.
 * Integer maths on purpose: a fragment shader and a compute shader then get the
 * same bits for the same pixel, whatever the compiler does with fused multiplies.
 * It is a function of the pixel only (no time), so a still picture stays still, an
 * offline render repeats exactly and a video encoder sees no moving noise.
 */
export const PRESENT_ENCODE_WGSL = /* wgsl */ `// Linear → display encode (γ = 2.2 approximation of the sRGB curve).
fn px_present_encode(c: vec3<f32>) -> vec3<f32> {
  return pow(clamp(c, vec3<f32>(0.0), vec3<f32>(1.0)), vec3<f32>(1.0 / 2.2));
}

// Interleaved gradient noise, fract(52.9829189 * fract(0.06711056 x + 0.00583715 y)).
fn px_present_noise(p: vec2<u32>) -> f32 {
  let inner = p.x * 288237660u + p.y * 25070368u;
  return f32((inner >> 16u) * 3472289u) / 4294967296.0;
}

// Triangular-PDF dither of ±1 code of an 8-bit target, added after the encode. The noise
// fades out within one code of 0 and 255, so black and white stay clean and nothing clips.
fn px_present_dither(encoded: vec3<f32>, pixel: vec2<u32>, amount: f32) -> vec3<f32> {
  let noise = vec3<f32>(
    px_present_noise(pixel),
    px_present_noise(pixel + vec2<u32>(47u, 17u)),
    px_present_noise(pixel + vec2<u32>(94u, 34u)),
  ) * 2.0 - 1.0;
  let tri  = sign(noise) * (1.0 - sqrt(max(1.0 - abs(noise), vec3<f32>(0.0))));
  let code = encoded * 255.0;
  let room = clamp(min(code, 255.0 - code), vec3<f32>(0.0), vec3<f32>(1.0));
  return encoded + tri * room * (amount / 255.0);
}
`;

/**
 * Reconstruction of the working texture `src` (a module-scope texture_2d<f32>) at a
 * larger size: bilinear, or Catmull-Rom with a light contrast-adaptive sharpen.
 *
 * textureLoad only: rgba32float is unfilterable without an optional feature, so the
 * usual "9 bilinear taps" form of Catmull-Rom is not available. The 4×4 kernel is
 * read directly, without its four corners (weights below 0.6 %): 12 loads against
 * bilinear's 4.
 */
export const PRESENT_SAMPLE_WGSL = /* wgsl */ `// 0: bilinear. Above 0: Catmull-Rom with a sharpen of that strength. A pipeline constant, not a
// uniform, so a bilinear pipeline carries none of the filter's code or texel loads.
override px_sharpness: f32 = 0.0;

fn px_tap(p: vec2<i32>, maxP: vec2<i32>) -> vec4<f32> {
  return textureLoad(src, clamp(p, vec2<i32>(0), maxP), 0);
}

// The working texture at uv. Bilinear by hand (textureLoad, so unfilterable rgba32float works
// too); at equal sizes uv lands on texel centres and this is exact. The sharp filter replaces
// it where the picture is magnified: texelsPerPixel is the footprint of one output pixel, and
// the filter fades in from 1 (no scaling, plain bilinear) to 0.75 and below.
fn px_sample(uv: vec2<f32>, texelsPerPixel: vec2<f32>) -> vec4<f32> {
  let dim  = vec2<i32>(textureDimensions(src));
  let p    = uv * vec2<f32>(dim) - 0.5;
  let base = floor(p);
  let f    = p - base;
  let p0   = vec2<i32>(base);
  let maxP = dim - vec2<i32>(1);
  let c00  = px_tap(p0, maxP);
  let c10  = px_tap(p0 + vec2<i32>(1, 0), maxP);
  let c01  = px_tap(p0 + vec2<i32>(0, 1), maxP);
  let c11  = px_tap(p0 + vec2<i32>(1, 1), maxP);
  let bilinear = mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
  if (px_sharpness <= 0.0) {
    return bilinear;
  }

  // 0.99, not 1: a footprint measured with fwidth() is not exact at equal sizes.
  let magnified = clamp((0.99 - min(texelsPerPixel.x, texelsPerPixel.y)) * 4.0, 0.0, 1.0);
  if (magnified <= 0.0) {
    return bilinear;
  }

  let n0 = px_tap(p0 + vec2<i32>(0, -1), maxP);
  let n1 = px_tap(p0 + vec2<i32>(1, -1), maxP);
  let w0 = px_tap(p0 + vec2<i32>(-1, 0), maxP);
  let e0 = px_tap(p0 + vec2<i32>(2, 0), maxP);
  let w1 = px_tap(p0 + vec2<i32>(-1, 1), maxP);
  let e1 = px_tap(p0 + vec2<i32>(2, 1), maxP);
  let s0 = px_tap(p0 + vec2<i32>(0, 2), maxP);
  let s1 = px_tap(p0 + vec2<i32>(1, 2), maxP);

  // Catmull-Rom weights, and the cubic B-spline (a blur) over the same taps.
  let g  = 1.0 - f;
  let k0 = -0.5 * f * g * g;
  let k1 = 1.0 + f * f * (1.5 * f - 2.5);
  let k2 = 1.0 + g * g * (1.5 * g - 2.5);
  let k3 = -0.5 * g * f * f;
  let b0 = g * g * g / 6.0;
  let b1 = 2.0 / 3.0 - f * f * (1.0 - 0.5 * f);
  let b2 = 2.0 / 3.0 - g * g * (1.0 - 0.5 * g);
  let b3 = f * f * f / 6.0;
  let cubic = (k0.y * (k1.x * n0 + k2.x * n1)
    + k1.y * (k0.x * w0 + k1.x * c00 + k2.x * c10 + k3.x * e0)
    + k2.y * (k0.x * w1 + k1.x * c01 + k2.x * c11 + k3.x * e1)
    + k3.y * (k1.x * s0 + k2.x * s1)) / (1.0 - (k0.x + k3.x) * (k0.y + k3.y));
  let blur = (b0.y * (b1.x * n0 + b2.x * n1)
    + b1.y * (b0.x * w0 + b1.x * c00 + b2.x * c10 + b3.x * e0)
    + b2.y * (b0.x * w1 + b1.x * c01 + b2.x * c11 + b3.x * e1)
    + b3.y * (b1.x * s0 + b2.x * s1)) / (1.0 - (b0.x + b3.x) * (b0.y + b3.y));

  // Contrast-adaptive amount (as AMD CAS): full in flat mid-tones, none where the
  // neighbourhood already spans black to white (or goes past 1.0 on an HDR canvas).
  let lo = min(min(min(c00, c10), min(c01, c11)), min(min(min(n0, n1), min(s0, s1)), min(min(w0, w1), min(e0, e1))));
  let hi = max(max(max(c00, c10), max(c01, c11)), max(max(max(n0, n1), max(s0, s1)), max(max(w0, w1), max(e0, e1))));
  let room   = clamp(min(lo, 1.0 - hi) / max(hi, vec4<f32>(1e-5)), vec4<f32>(0.0), vec4<f32>(1.0));
  let detail = (cubic - blur) * sqrt(room) * px_sharpness;
  // Never outside the taps: no halo, no negative light.
  return mix(bilinear, clamp(cubic + detail, lo, hi), magnified);
}
`;
