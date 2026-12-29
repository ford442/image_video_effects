# Colour pipeline

What the numbers in the working textures mean, and what happens to them between an input and an
8-bit screen. TypeScript WebGPU renderer (the WASM backend is frozen and keeps its own present).

```
still / video / generator → sourceTex → [input downscale] → readTexture → slots → writeTexture
                                                                                      │
     canvas (8 bit)   ← dither ← encode ← upscale ────────────────────────────────────┤
     canvas (HDR)     ← encode ← tone map ← upscale ──────────────────────────────────┤
     stage outputs    ← dither ← colour trim ← encode ← edge blend ← upscale + pin ───┤
     direct present   ← dither ← encode ──────────────── (no upscale: same size) ─────┤
     live thumbnails  ← encode on the CPU ← downsample ───────────────────────────────┘
```

## The contract

| Texture | Holds |
|---|---|
| `readTexture`, first slot, image / video / webcam / live input | The **sRGB-encoded** values of the media, `0..1` (code / 255). Nothing decodes them (see below). |
| `readTexture`, first slot, generative input | What the generator wrote. |
| `readTexture`, later slots | What the slot before wrote. |
| `writeTexture` | Colour the present treats as **linear light**: 0 is black, 1 is SDR white. Values above 1 are clipped on an 8-bit canvas and shown as highlights on an HDR one. Alpha is ignored by the present, but the next slot reads it. |

A shader writes `writeTexture` **without** a display encode. The present does it once, for every
path. A second encode inside a shader is a defect (`docs/SHADER_UPGRADE_BATCH.md`).

### Encode and decode, by place

| Step | Where | Transfer |
|---|---|---|
| Still upload | `webgpu/WebGPUMediaInput.ts` (`copyExternalImageToTexture`, `colorSpaceConversion: 'none'`) | none: stored as decoded |
| Video ingest | `VIDEO_COPY_WGSL` (`importExternalTexture`) | none |
| Input downscale | `SCALE_COPY_WGSL` | none: averages the stored values |
| Present, SDR canvas | `makeBlitWGSL` in `src/renderer/ShaderTemplates.ts` | `pow(clamp(c, 0, 1), 1/2.2)` |
| Present, HDR canvas | the same, HDR variant | tone map, then `pow(c, 1/2.2)`, extended past 1 |
| Direct present | `webgpu/directPresent.ts` | the SDR encode |
| Stage outputs | `public/shaders/_output/corner_pin.wgsl` | the SDR encode, after the edge blend |
| Offline render | `WebGPURenderer.renderFrameAt` | the SDR present itself: same passes, same settings |
| Thumbnails, live capture (`captureThumbnailPng`) | `src/gpuChores/pngEncode.ts` | the same curve on the CPU, from the working texture (no present pass) |
| Thumbnails, `--deterministic` / GPU pass | `src/dev/offlineHarness.ts` | an offline render: the SDR present, dither included |

`pow(c, 1/2.2)` is an approximation of the sRGB curve. It differs most in the shadows, where sRGB has
a linear toe.

### Known deviation: media is encoded twice

Media enters encoded and is encoded again on the way out, so an untouched still is **not** shown as it
is. Measured with a grey ramp through a pass-through shader (`tests/present-quality.swiftshader.spec.ts`):

| Code in the still | 0 | 16 | 32 | 64 | 96 | 128 | 160 | 192 | 224 | 255 |
|---|---|---|---|---|---|---|---|---|---|---|
| Presented | 0 | 72 | 99 | 136 | 164 | 186 | 206 | 224 | 240 | 255 |

The canvas and the thumbnail path agree with `(code / 255) ^ (1 / 2.2)` within one code.

The image-input shaders of the catalog were authored against this. Decoding on input changes the look of
every one of them, so it lands on its own, behind `?color=v2`, with the
thumbnails compared before the default flips. Until then:

- **Do not compensate in a shader**, neither with a decode on `readTexture` nor by leaving out contrast.
  That would be wrong twice once the host decodes.
- `npm run thumbs:stale` will not notice the change: `source_hash` covers the shader and its includes, not
  the host. Recapture with `--force`, or compare two builds.
- The spec above asserts today's behaviour. The change replaces its `contract()` with the identity
  (within 1/255), and moves the encode from γ 2.2 to the exact sRGB curve in the places listed above.

## Input downscale

The source texture is canvas-sized; the working texture is smaller at a resolution scale below 1 and
wherever the working size is capped (1024 on everything but a large discrete GPU). `SCALE_COPY_WGSL` is an area
filter: every working texel is the mean of the source texels it covers, weighted by coverage. 2:1 averages
4 texels, 4:1 averages 16, and a fractional scale (0.75) weights the shared ones. The footprint is
computed in integers from the target size (`scaleParams`, a uniform owned by `webgpu/present.ts`), and
texels are read with `textureLoad`, so nothing depends on filterable float textures.

At equal sizes the pass is skipped and the texture is copied.

## Upscale

The picture is enlarged when the working size is below the canvas or the stage output. Render quality →
**Upscale**:

- `bilinear`: 4 texel loads.
- `sharp`: Catmull-Rom over 12 texels plus a light contrast-adaptive sharpen (in the manner of AMD CAS),
  clamped to the range of those texels, so it adds no halo and no negative light. It only acts where the
  picture is magnified, and fades in between a scale of 1 and 1.33. At equal size the result is the
  bilinear one, which is the texel itself.

Unless the user chose one, it is `sharp` on a discrete adapter and `bilinear` elsewhere.
`rgba32float` is unfilterable without an optional feature, so the common "9 bilinear taps" form of
Catmull-Rom is not available, and the filter costs three times the loads of bilinear. The choice is
a pipeline constant (`px_sharpness`), not a uniform: a bilinear pipeline carries none of the filter's
code, and changing the setting builds the present pipelines again.

The canvas and the stage outputs use the same function (`px_sample`).

## Dither

A slow gradient needs more than 256 steps. The present adds noise of ±1 code with a triangular
distribution **after** the encode, right before the 8-bit store rounds, so the mean of a region keeps the
fraction that rounding would drop. Render quality → **Dither**, on by default.

- The noise is interleaved gradient noise, in integer maths, a function of the pixel only: the blit
  and the direct-present variant give the same bytes, a still picture stays still, and an offline render
  repeats exactly.
- It fades out within one code of 0 and 255. Black and white stay clean.
- Each channel uses its own offset into the pattern.
- An HDR canvas (`rgba16float`) never dithers: it has no 8-bit step to hide.
- Stage test patterns are exact and are not dithered.
- During a cue crossfade the held picture was dithered when it was first presented. It is mixed in after
  the live picture's dither, so a full hold is exactly the frame that was frozen.

## Where the code is

| File | Role |
|---|---|
| `src/renderer/presentWgsl.ts` | The shared WGSL: `px_present_encode`, `px_present_dither`, `px_sample` |
| `src/renderer/ShaderTemplates.ts` | Input downscale, the present blits |
| `src/renderer/webgpu/directPresent.ts` | Appends the same encode and dither to a direct-present variant |
| `public/shaders/_output/corner_pin.wgsl` | Stage outputs; carries a verbatim copy of the shared WGSL (`presentWgsl.test.ts` compares them) |
| `src/services/presentQuality.ts` | The two settings: defaults, storage (`px_present_quality`), uniforms |
| `src/hooks/usePresentQuality.ts` | Panel ↔ renderer |

`presentParams` (blit binding 1) holds `x` exposure and `y` headroom (HDR only) and `z` dither; `w` is
unused. Direct present has no room for a uniform, so its variants compile the dither in; flipping the
switch compiles them again, and frames use the blit meanwhile.

## Checking

- `npx vitest run src/renderer/presentWgsl.test.ts src/renderer/ShaderTemplates.test.ts src/renderer/webgpu`
- `npm run build && npm run test:engine2 -- present-quality`: the passes against models of them on a
  software device, then the running app (canvas, thumbnail path and offline render).
- Cost, on a machine with a GPU and `timestamp-query` (SwiftShader is not a reference). Open the app with
  `?testMode=1`, load a shader, and run in the console:

```js
const api = window.__pixelocity__;
for (const upscale of ['bilinear', 'sharp']) {
  for (const dither of [false, true]) {
    api.renderer.setPresentQuality({ dither, upscale });
    const { passTimings, hasRealGpuTimings } = await api.runBenchmark(180);
    const present = passTimings.find((p) => p.kind === 'present');
    console.log(upscale, dither ? 'dither' : 'plain', present?.gpuMs.toFixed(3), 'ms', { hasRealGpuTimings });
  }
}
```
