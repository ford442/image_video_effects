/**
 * ShaderTemplates.ts
 *
 * Built-in WGSL shader templates used by the WebGPU renderer.
 * These are used for internal operations like blitting and video import.
 */

import { PRESENT_ENCODE_WGSL, PRESENT_SAMPLE_WGSL } from './presentWgsl';

/**
 * Video copy shader
 * Copies from external video texture to rgba32float compute texture.
 * Used for zero-copy video import (importExternalTexture → sourceTex).
 */
export const VIDEO_COPY_WGSL = /* wgsl */ `
struct VSOut {
  @builtin(position) pos : vec4f,
  @location(0)       uv  : vec2f,
}

@vertex
fn vs_main(@builtin(vertex_index) vi : u32) -> VSOut {
  // Full-screen triangle
  var pos = array<vec2f, 3>(
    vec2f(-1.0, -1.0),
    vec2f( 3.0, -1.0),
    vec2f(-1.0,  3.0)
  );
  var uv = array<vec2f, 3>(
    vec2f(0.0, 1.0),
    vec2f(2.0, 1.0),
    vec2f(0.0, -1.0)
  );
  return VSOut(vec4f(pos[vi], 0.0, 1.0), uv[vi]);
}

@group(0) @binding(0) var videoTex: texture_external;
@group(0) @binding(1) var videoSampler: sampler;

@fragment
fn fs_main(in: VSOut) -> @location(0) vec4f {
  // Sample from external video texture (handles YUV conversion automatically)
  let color = textureSampleBaseClampToEdge(videoTex, videoSampler, in.uv);
  return color;
}
`;

/**
 * Source→read downscale: the working texture is smaller than the canvas-sized
 * source below resolution scale 1 and wherever the working size is capped.
 * An area (box) filter: every output pixel is the mean of the source texels it
 * covers, weighted by coverage, so 2:1 averages 4 texels, 4:1 averages 16 and a
 * fractional ratio (0.75×) weights the shared ones. Nothing is skipped, so fine
 * detail turns into its mean instead of aliasing.
 *
 * textureLoad only (no filterable-float requirement); the values and the
 * orientation are those of copyTextureToTexture at scale = 1. The footprint is
 * computed in integers, so the weights are exact and always sum to 1. Binding 1
 * is the target size (a fragment shader cannot ask for it).
 */
export const SCALE_COPY_WGSL = /* wgsl */ `
@vertex
fn vs(@builtin(vertex_index) idx: u32) -> @builtin(position) vec4f {
  var p = array<vec2f,3>(
    vec2f(-1.0, -1.0),
    vec2f( 3.0, -1.0),
    vec2f(-1.0,  3.0),
  );
  return vec4f(p[idx], 0.0, 1.0);
}

@group(0) @binding(0) var src: texture_2d<f32>;
// xy: size of the render target
@group(0) @binding(1) var<uniform> scaleParams: vec4u;

@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
  let srcDim = textureDimensions(src);
  let dstDim = max(scaleParams.xy, vec2u(1u));
  // This pixel's footprint [lo, hi) in units of 1/dstDim source texels.
  let lo    = min(vec2u(pos.xy), dstDim - vec2u(1u)) * srcDim;
  let hi    = lo + srcDim;
  let first = lo / dstDim;
  let last  = (hi - vec2u(1u)) / dstDim;
  var sum = vec4f(0.0);
  for (var y = first.y; y <= last.y; y++) {
    var row = vec4f(0.0);
    for (var x = first.x; x <= last.x; x++) {
      let covered = min((x + 1u) * dstDim.x, hi.x) - max(x * dstDim.x, lo.x);
      row += f32(covered) * textureLoad(src, vec2u(x, y), 0);
    }
    sum += f32(min((y + 1u) * dstDim.y, hi.y) - max(y * dstDim.y, lo.y)) * row;
  }
  return sum / (f32(srcDim.x) * f32(srcDim.y));
}
`;

const makeBlitWGSL = (flipY: boolean, hdr = false, holdMix = false) => /* wgsl */ `
struct VSOut {
  @builtin(position) pos : vec4f,
  @location(0)       uv  : vec2f,
}

@vertex
fn vs(@builtin(vertex_index) idx: u32) -> VSOut {
  // Full-screen triangle
  var p = array<vec2f,3>(
    vec2f(-1.0, -1.0),
    vec2f( 3.0, -1.0),
    vec2f(-1.0,  3.0),
  );
  var out: VSOut;
  out.pos = vec4f(p[idx], 0.0, 1.0);
  out.uv  = p[idx] * vec2f(0.5, ${flipY ? '-0.5' : '0.5'}) + vec2f(0.5);
  return out;
}

@group(0) @binding(0) var src: texture_2d<f32>;
// x exposure (paper white / SDR white), y headroom (peak / SDR white): hdrOutput.ts, HDR only
// z dither amount (0 / 1), SDR only: presentQuality.ts; w unused
@group(0) @binding(1) var<uniform> presentParams: vec4f;
${PRESENT_SAMPLE_WGSL}
${hdr ? `
// Identity up to 1.0 (SDR white), then a soft shoulder that approaches the
// display headroom asymptotically with slope 1 at the knee.
fn shoulder(x: f32, headroom: f32) -> f32 {
  if (x <= 1.0 || headroom <= 1.0) { return min(x, max(headroom, 1.0)); }
  let r = headroom - 1.0;
  return 1.0 + r * (1.0 - exp(-(x - 1.0) / r));
}
` : PRESENT_ENCODE_WGSL}
${holdMix ? `
// Present-only crossfade (webgpu/presentHold.ts). Group 1 is the frozen previous
// picture (already gamma-encoded, canvas-sized, canvas orientation) and the mix factor.
struct HoldMix {
  amount : f32, // 0 = the new frame, 1 = the hold
  pad0   : f32,
  pad1   : f32,
  pad2   : f32,
}
@group(1) @binding(0) var holdTex: texture_2d<f32>;
@group(1) @binding(1) var<uniform> holdMix: HoldMix;
` : ''}
@fragment
fn fs(in: VSOut) -> @location(0) vec4f {
  // The working texture is often smaller than the canvas (resolution scale, 1024 working cap).
  let texelsPerPixel = fwidth(in.uv) * vec2f(textureDimensions(src));
  let c = px_sample(in.uv, texelsPerPixel);
${hdr ? `  // HDR canvas (rgba16float, extended tone mapping): canvas 1.0 is SDR white and
  // values above it are highlights. Tonemap on the max channel (keeps hue), then
  // the same γ = 2.2 encode as SDR, extended past 1.0.
  let lin   = max(c.rgb, vec3f(0.0)) * presentParams.x;
  let peak  = max(lin.r, max(lin.g, lin.b));
  let toned = select(lin, lin * (shoulder(peak, presentParams.y) / peak), peak > 1.0);
  let rgb   = pow(toned, vec3f(1.0 / 2.2));` : `  // Encode, then dither the 8-bit quantisation. The direct-present variant does exactly this.
  let rgb = px_present_dither(px_present_encode(c.rgb), vec2u(in.pos.xy), presentParams.z);`}
${holdMix ? `  // The hold is the canvas as last presented: same size, same pixel, no flip.
  let hdim = vec2i(textureDimensions(holdTex));
  let held = textureLoad(holdTex, clamp(vec2i(in.pos.xy), vec2i(0), hdim - vec2i(1)), 0).rgb;
  return vec4f(mix(rgb, held, clamp(holdMix.amount, 0.0, 1.0)), 1.0);` : '  return vec4f(rgb, 1.0);'}
}
`;

/**
 * Full-screen blit shader for sampled media and shader outputs that already
 * match texture-space Y-down coordinates.
 */
export const BLIT_WGSL = makeBlitWGSL(true);

/**
 * Full-screen blit shader for procedural/generative output that is authored in
 * screen-space Y-up coordinates and should not be vertically flipped at present.
 */
export const GENERATIVE_BLIT_WGSL = makeBlitWGSL(false);

/**
 * HDR present (#1512): the blit for an rgba16float / extended-tone-mapping
 * canvas. Same sampling and orientation as BLIT_WGSL / GENERATIVE_BLIT_WGSL, but
 * keeps values above 1.0 and applies the paper-white / peak tonemap.
 */
export const HDR_BLIT_WGSL = makeBlitWGSL(true, true);
export const HDR_GENERATIVE_BLIT_WGSL = makeBlitWGSL(false, true);

/**
 * The blit with the crossfade hold mixed in after the gamma encode: the standard
 * and Y-up variants are chosen exactly as before (selectPresentPipeline), then the
 * frozen previous picture is mixed over the result. Present-only; never a catalog
 * shader and never part of the compute `Uniforms` struct. HDR_* variants mix after
 * the HDR tonemap, into an rgba16float hold.
 */
export const BLIT_MIX_WGSL = makeBlitWGSL(true, false, true);
export const GENERATIVE_BLIT_MIX_WGSL = makeBlitWGSL(false, false, true);
export const HDR_BLIT_MIX_WGSL = makeBlitWGSL(true, true, true);
export const HDR_GENERATIVE_BLIT_MIX_WGSL = makeBlitWGSL(false, true, true);
