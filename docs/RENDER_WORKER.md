# Render worker (#1314)

The TS WebGPU renderer runs **off the main thread** by default. React, pointer
events, sliders, the shader gallery and audio analysis stay on the page; the
renderer, its only `GPUDevice`, the frame loop, Tier C graphs, gpu-chores and
the timestamp profiler live in a dedicated worker that owns the canvas through
`transferControlToOffscreen()`.

| URL | Where the TS backend renders |
|-----|------------------------------|
| *(default)* / `?renderer=webgpu` | Render worker when the browser supports it (Worker + OffscreenCanvas + canvas transfer + WebGPU, then WebGPU confirmed inside the worker); otherwise the page |
| `?renderer=worker` | Render worker (no automatic fallback to the page after the worker took the canvas, except the one retry below) |
| `?renderer=main` | The page (escape hatch; deterministic pixel diffs; ShaderValidator-style tooling) |
| `?renderer=wasm` / `?renderer=js` | Unchanged; never in the worker |

## Pieces

- `src/renderer/worker/protocol.ts` — typed messages: `RenderCommand` (fire-and-forget), `RenderRpc` (request/reply with `requestId`), `RenderEvent` (worker → page). The `*_TYPES` lists are checked against the unions at compile time and against the host's handler tables in `renderWorker.test.ts`.
- `src/renderer/worker/renderWorkerHost.ts` — worker side. Runs the boot probe on the transferred canvas, owns `WebGPURenderer`, applies commands, answers RPCs, posts a state snapshot ~4×/s, forwards `reportError` and uncaptured GPU errors.
- `src/renderer/worker/render.worker.ts` — the worker entry (chunk `render-worker`, lazy; `scripts/check-bundle-size.mjs` keeps it out of `main.js`). Relative fetches resolve against the app root.
- `src/renderer/worker/WorkerWebGPUBackend.ts` — page side. Same surface as `WebGPURenderer` (`WebGPUBackendApi`), so `RendererManager`, hooks and `App` are unchanged.

## Data flow

- **Input.** Mouse, mouse-down, slot params, audio bands + FFT bins and ripples are coalesced into **one `frameInput` message per page animation frame**. Ripple start times are stamped by the worker's clock.
- **Video.** A `VideoFramePump` (WebCodecs, `requestVideoFrameCallback`) on the page's single hidden `<video>` produces `VideoFrame`s that are **transferred** to the worker. The worker keeps the newest (drop-oldest, depth 2), imports it as an external texture inside the frame's single submit, and closes it after submit. File, webcam, HLS and Bilibili all play through that element.
- **Images.** Decoded on the page and transferred as `ImageBitmap`s.
- **Getters.** Synchronous getters (`getFPS`, `getGPUTimings`, pass timings, frame stats, video stats, node scales, …) read the latest snapshot; slot state and params come from an optimistic local shadow.
- **Capture.** The page cannot read a transferred canvas. `refreshFrameImage` / screenshots / `__pixelocity__.captureCanvasStats` use the `captureFrame` RPC: the worker takes a `VideoFrame` of the next presented frame **in the same task as its submit** (no COPY_SRC needed) and returns a PNG.
- **Cue crossfade.** One `startCrossfade { durationMs }` command. The worker copies the picture it last presented into a canvas-sized `rgba8unorm` hold on its own device and mixes it in the present pass for `durationMs`; the page reads no pixels back and never ramps the mix itself. The page arms a cue and fires the command with the first shader-identity change (`RendererManager.armCrossfade`). See `docs/VJ_STUDIO.md` (Cue crossfade) and `src/renderer/webgpu/presentHold.ts`.
- **Display P3.** The `setDisplayP3` RPC (`{enabled, isHdr}`) re-negotiates the canvas color space on the worker's own device and returns what was applied (`DisplayP3Result`). The page evaluates `(dynamic-range: high)` and passes it as `isHdr`; the worker cannot. The snapshot's `canvasColor` feeds `getDiagnostics().webgpu.canvas`. See `docs/DEVICE_FEATURES.md`.
- **Recording.** GPU encode (WebCodecs) uses a `worker` frame source: each tick asks the worker for the next presented frame (`grabVideoFrame`) and encodes the transferred `VideoFrame` on the page. MediaRecorder still records `canvas.captureStream()` of the placeholder canvas.
- **Offline render (#1401).** Four RPCs, no rAF in between: `beginOfflineRender { options: { width, height, fps } }` stops the worker's loop, switches the renderer to a stepped `RenderClock` and resizes the render target (answer: `OfflineRenderInfo`); `renderFrameAt { timeSec, input: FrameInputSnapshot }` renders exactly that frame and answers its presented `VideoFrame`, transferred like `grabVideoFrame` (a snapshot's `videoFrame`, the seeked source frame, is transferred in); `renderAudioAt { timeSec, input, request }`, optional and sent before `renderFrameAt` of the same frame, answers exactly the shader sound that belongs to it as a transferred `Float32Array` (#1952; requests must be contiguous); `endOfflineRender` restores the live size, clock and loop. While a job runs the host drops `frameInput` and closes pumped `videoFrame`s, the renderer skips the SAB ring drain and ignores live ripples, and `grabVideoFrame` answers null, so nothing live reaches a render frame. The snapshot's `offlineRender` flag says a job owns the renderer. The page side (`RendererManager`) also holds live stack / source calls until the job ends. See `docs/VJ_STUDIO.md` (Render).
- **Thumbnails.** The `captureThumbnail` RPC (gpu-chores downsample of the presented texture).
- **Stage outputs.** The `attachOutput` RPC transfers a stage window's `OffscreenCanvas` into the worker, which configures it on its own device and presents the program to it after the main present, in the same submit. `detachOutput` / `setOutputConfig` / `setOutputSize` are commands; `snapshot.outputs` feeds `getOutputStatus()`. See [STAGE_OUTPUTS.md](STAGE_OUTPUTS.md).
- **Shader audio (#1948).** `startAudioOut { channel, sampleRate }` gives the worker one end of a sample channel whose other end is in the AudioWorklet, so samples go from the worker to the audio thread without touching the page; `stopAudioOut` ends it. `snapshot.audioOut` feeds `getDiagnostics().webgpu.audioOut`. See [BINDING_CONTRACT.md](BINDING_CONTRACT.md#from-the-gpu-to-the-audio-thread-1948).
- **Dev tools.** `ShaderScanner` compiles through `utils/shaderCompileService.ts`: the page device, or the worker's device over the `compileCheck` RPC.

## Backend switches

A canvas is bound to its first context type, and a transferred canvas belongs to the worker for good. `WebGPUCanvas` therefore offers `acquireFreshCanvas()` (a keyed remount of `<canvas>`), and `RendererManager.switchRenderer` starts on a fresh canvas whenever the backend **type** changes or the current canvas was transferred. Worker → Canvas2D → WebGPU → WASM → WebGPU is covered by `tests/engine2.swiftshader.spec.ts`.

## Device loss

A runtime `GPUDevice` loss is recovered without a page reload. The flow is the same on the page and in the worker.

1. **Detect.** `attachDeviceLostHandler` (`webgpu/device.ts`) ignores every `'destroyed'` loss without touching the context: only the owner destroys, and its teardown already unconfigured. On a real loss it reports `device-lost` with `recoverable: true`. `WebGPURenderer` stops its frame loop, detaches gpu-chores and calls its fatal handler once with `DeviceLossInfo`.
2. **Worker.** The host posts a final snapshot (`initialized: false`), then a `deviceLost` event, and stops its snapshot timer. After that it drops commands, renderer RPCs return empty results (`compileCheck` rejects with `render device lost`), and only `dispose` reaches the lost renderer. A second `init` in the same worker is refused. The page proxy (`WorkerWebGPUBackend`) stops sending input and video frames. A late snapshot cannot set `initialized` back to true, and once the client is shut down every event from the old worker is ignored.
3. **Recover.** The lost backend has already cleared the device registry (`deviceRegistry.ts`). `DeviceRecoveryController` (`deviceRecovery.ts`) moves `lost → recovering` and runs one automatic attempt. The attempt is `switchRenderer('webgpu', { restoreOnFailure: false })`:
   - The dead backend is released. In worker mode that means `dispose` + terminate, then a fresh `<canvas>` and a **new worker**.
   - The new backend's `init` reruns the boot probe, then publishes its device (a new registry generation).
   - The page's runtime graphs (the Graph Lab draft, `runtimeGraphs.ts`) are re-sent to the new backend **before** the stack is replayed. The page overlay survives a backend switch, but a new worker's realm starts empty, and a slot holding `graphlab-draft` only compiles when its graph is registered.
   - The lost backend's own slot state is replayed (shader per slot, enabled, chained/parallel), for all `PHYSICAL_SLOT_LIMIT` (6) slots, with each shader loaded from the URL it was originally loaded from. Slot params come from the host's `getSessionState()`, and the manager's last input source is reused. So is the CPU-side still (read *before* the release) or else the last image URL. The `<video>` element re-attaches on the next page frame.
4. **Fail.** If the attempt fails, the state goes to `failed`. `WebGPUCanvas` shows `WebGpuProbeFailureOverlay` with the new probe diagnostics and a **Retry** button (`recoverFromDeviceLoss()`). A second loss within 30 s of a recovery skips the automatic attempt and goes straight to `failed`.

Also replayed (#1512): each slot's compositor layer ([COMPOSITOR.md](COMPOSITOR.md)), the last depth map, source auto-exposure, the HDR paper white / peak, the dither and upscale setting, graph node scales, and ripples younger than `RIPPLE_REPLAY_MAX_AGE_S` (10 s) with their ages kept. `RendererManager` mirrors the page-side state and replays it after every successful backend switch, so a worker crash, which cannot be asked anything, restores it too. Quality, resolution scale and pass budgets come back through the manager's performance policy, as on any backend switch.

A worker **crash** recovers the same way (#1395). An `error` event on the Worker after the handshake marks the client dead: pending RPCs reject and sends are dropped. `renderWorkerClient` then notifies `onDied`. `WorkerWebGPUBackend` stops like a loss (`initialized = false`, registry cleared, compile service unregistered) and fires the fatal handler once with `kind: 'worker-died'`. `RendererManager` hands that to the same `DeviceRecoveryController`, so the new worker replays the page-side slot shadow. Nothing is asked of the dead worker. `messageerror` is not treated as a crash.

Status is reported in `getDiagnostics().deviceRecovery` and `__pixelocity__.getDeviceRecoveryStatus()`. `getDiagnostics().liveGpuDevices` (page + current worker) is back to 1 after a recovery. Test-mode hooks:
- `__pixelocity__.simulateDeviceLoss()` destroys the live device and reports it as a loss (`reason: 'simulated'`).
- `__pixelocity__.simulateWorkerCrash()` (worker mode) throws an uncaught error in the worker.

**Device generations.** Each `WorkerWebGPUBackend` claims a generation (`claimDeviceGeneration()` in `deviceRegistry.ts`, monotonic per page). The proxy sends it in the `init` RPC and `renderWorkerClient` stamps it as `gen` on every later message. Once `init` bound the worker to a generation, `renderWorkerHost` drops any message whose `gen` differs or is missing (closing transferred frames and answering a stale RPC with `stale device generation`), so a superseded proxy can never drive the renderer of a newer device. An `init` without a generation disables the check.

`tests/engine2-device-loss.swiftshader.spec.ts` runs the loss in both threads, a full six-slot stack, the Graph Lab draft, the worker crash, and a failed attempt followed by Retry.

## Not in the worker

- `?renderer=wasm` (C++ / emdawnwebgpu; frozen, see `WASM_BACKEND_POLICY.md`) and `?renderer=js`.
- Depth estimation (transformers) stays on the page. `RendererManager.isGpuDeviceActive()` reports the worker's device through the registry (and stays true while a lost one is rebuilt), so it keeps using the CPU/WASM backend instead of creating a second `GPUDevice`.

## Cross-origin isolation and the SharedArrayBuffer ring

Production (`tools/deploy/build.sh` → `.htaccess`), `npm start` (`vite.config.ts` `server.headers`) and `scripts/serve-isolated.mjs` send:

```
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: credentialless
```

`credentialless` rather than `require-corp` keeps no-cors cross-origin images (gallery thumbnails on storage.noahcohn.com, test.1ink.us, Shadertoy) loading without CORP headers on those hosts. `storage_manager` also sends `Cross-Origin-Resource-Policy: cross-origin` for pages that use `require-corp`.

When both the page and the worker report `crossOriginIsolated`, input bypasses messages. `src/renderer/worker/inputRing.ts` is a 4 KiB `SharedArrayBuffer` with one writer (the page) and one reader (the worker's frame loop, drained right before each frame is encoded):

- **State block** (mouse, mouse-down, audio, 128 FFT bins, 6 × slot params) behind a seqlock. A torn read retries 3× and otherwise keeps last frame's input; dirty slots are retried next frame.
- **Slot params** carry a dirty bitmask (`Atomics.or` / `Atomics.exchange`), so only changed slots are applied.
- **Ripples** use an SPSC ring of 64. When full, new ripples are dropped. A clear generation discards ripples queued before the clear.

Otherwise (Safari, which ignores `credentialless`; hosts without the headers) input is coalesced into one `frameInput` message per animation frame. Diagnostics report `inputChannel: 'sab' | 'postMessage'` and `crossOriginIsolated`.

Side effects of isolation:
- `window.open('?mode=remote')` is same-origin, so it keeps its opener.
- There are no iframes.
- Media already loads with CORS.
- ONNX Runtime (depth model, CLIP search) is pinned to `numThreads = 1` so isolation does not silently switch it to the threaded wasm build.

## Testing

- Vitest: `src/renderer/worker/renderWorker.test.ts` (protocol contract, host ↔ client over an in-memory port with a fake renderer, proxy coalescing and getters, device loss, stale worker messages and stale device generations). Recovery sequencing: `src/renderer/deviceRecovery.test.ts`, `src/__tests__/RendererManager.test.ts`.
- Golden frames (#1401): `tests/golden-frames.swiftshader.spec.ts` renders frames 0 / 30 / 120 of the six Physics Lab flagships and ten catalog shaders through `renderFrameAt` (256², 30 fps, fixed input) and compares them with `tests/golden-frames/` (exact hash, else DSSIM + mean ΔE). It also checks two renders hash the same, an edited shader fails, and an exported MP4 / WebM has exactly duration × fps frames (ffprobe). `UPDATE_GOLDENS=1` regenerates the goldens; the GPU_REQUIRED workflow's `golden-frames-swiftshader` suite does it on a hosted runner.
- Real (software) device: `npm run test:engine2` (`swiftshader` Playwright project; `tests/cue-crossfade.swiftshader.spec.ts` reads the presented frames back through the worker to check the hold is not a black frame and the mix ramps). The core tests run with `?renderer=main` and with `?renderer=worker`. `npm run test:engine2:isolated` runs the same suite cross-origin isolated (SAB channel). `tests/engine2-isolation.swiftshader.spec.ts` checks the SAB path end to end. `npm run test:engine2:smoke` runs the renderer smoke + layer-chain specs on SwiftShader in both modes (`PX_RENDER_THREAD=main|worker`).
- Real-GPU gate (not runnable on the Cloud VM): main-thread idle trace during a 6-slot 1080p stack, 4K30 HLS throughput, hardware pixel diffs.
