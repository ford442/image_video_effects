# Renderer module map

TypeScript WebGPU renderer split mirrors the C++ WASM layout (#965).

## TS ↔ C++ parity

| TypeScript | C++ | Responsibility |
|------------|-----|----------------|
| [`webgpu/device.ts`](webgpu/device.ts) | `wasm_renderer/device.cpp` | Adapter/device init, device-lost |
| [`webgpu/resources.ts`](webgpu/resources.ts) | `wasm_renderer/resources.cpp` | Textures, buffers, samplers, resize |
| [`webgpu/pipeline.ts`](webgpu/pipeline.ts) | `wasm_renderer/pipeline.cpp` | Bind groups, blit/compute pipelines, shader cache |
| [`webgpu/frame.ts`](webgpu/frame.ts) | `wasm_renderer/frame.cpp` | Thin RAF/uniform/history/timing facade |
| [`webgpu/present.ts`](webgpu/present.ts) | `wasm_renderer/frame.cpp` (present section) | Scale copy, canvas acquire, final blit + submit |
| [`webgpu/slotDispatch.ts`](webgpu/slotDispatch.ts) | `wasm_renderer/frame.cpp` (dispatch section) | Parallel/chained + GraphRunner dispatch and feedback |
| [`webgpu/audioDepth.ts`](webgpu/audioDepth.ts) | `wasm_renderer/audio_depth.cpp` | FFT bins, depth upload, extraBuffer |
| [`WebGPURenderer.ts`](WebGPURenderer.ts) | `wasm_renderer/renderer.cpp` | Thin `IRenderer` facade |

## Supporting modules

| Module | Role |
|--------|------|
| [`webgpu/WebGPUTiming.ts`](webgpu/WebGPUTiming.ts) | GPU timestamp queries (`timing.cpp`) |
| [`webgpu/WebGPUMediaInput.ts`](webgpu/WebGPUMediaInput.ts) | Image/video upload |
| [`webgpu/webgpuConstants.ts`](webgpu/webgpuConstants.ts) | Shared constants and slot types |
| [`webgpu/frameState.ts`](webgpu/frameState.ts) | Renderer-owned state adapter for frame modules |
| [`webgpu/audioOutPass.ts`](webgpu/audioOutPass.ts) | Shader audio (`@group(2)`, TS only): voices, mix and block submits; `audioOutScheduler.ts` decides when, `audioOutPipelines.ts` compiles `audio_main`; `audioReadback.ts` reads blocks back |
| [`audioChannel/`](audioChannel/) | Shader-audio samples to the AudioWorklet: `SharedArrayBuffer` ring or `MessagePort`, one interface. Played by [`services/shaderSound/`](../services/shaderSound/) |
| [`presentWgsl.ts`](presentWgsl.ts) | Encode, dither and upscale filter shared by the blit, direct present and stage outputs ([`docs/COLOR_PIPELINE.md`](../../docs/COLOR_PIPELINE.md)) |
| [`webgpu/presentHold.ts`](webgpu/presentHold.ts) | Cue crossfade: one frozen `rgba8unorm` picture mixed in by the present pass (TS only — the C++ present path keeps hard cuts) |
| [`crossfadeArm.ts`](crossfadeArm.ts) | Page-side policy: a cue arms, then fires once on the first shader-identity change |
| [`webgpuDevicePolicy.ts`](webgpuDevicePolicy.ts) | Adapter contract (shared with C++) |
| [`../gpuChores/`](../gpuChores/) | Tier 4b pre-FX analysis (histogram / reduce / LUT / downsample); adopts this device |

## Pure dependencies (unchanged)

- [`slotOrchestrator.ts`](slotOrchestrator.ts)
- [`UniformBuffer.ts`](UniformBuffer.ts)
- [`ShaderCompilation.ts`](ShaderCompilation.ts)
- [`GraphRunner.ts`](GraphRunner.ts) — Tier-C multipass graphs ([`docs/MULTIPASS_GRAPH.md`](../docs/MULTIPASS_GRAPH.md), wired from `webgpu/slotDispatch.ts`)

## Tests

```bash
npx vitest run src/renderer/webgpu/
```
