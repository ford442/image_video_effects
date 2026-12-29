# App Structure — Foundation Wave 2 + frame split (#965, #1043)

Module map after the App.tsx strangler and WebGPU frame-seam extraction.

## Line counts (2026-08-01)

| Module | LOC | Epic target |
|--------|-----|-------------|
| [`src/App.tsx`](src/App.tsx) | ~692 | < 800 |
| [`src/components/controls/ControlsContainer.tsx`](src/components/controls/ControlsContainer.tsx) | ~400 | < 500 |
| [`src/components/app/AppShell.tsx`](src/components/app/AppShell.tsx) | ~442 | layout shell |
| [`src/components/app/AppOverlays.tsx`](src/components/app/AppOverlays.tsx) | ~294 | modals + overlays |
| [`src/renderer/WebGPURenderer.ts`](src/renderer/WebGPURenderer.ts) | ~470 | thin facade (IRenderer) |

**WebGPU modules** (`src/renderer/webgpu/`, see [`src/renderer/README.md`](../src/renderer/README.md)):

| Module | LOC | Mirrors |
|--------|-----|---------|
| `device.ts` | ~274 | `device.cpp` |
| `resources.ts` | ~332 | `resources.cpp` |
| `pipeline.ts` | ~470 | `pipeline.cpp` |
| `frame.ts` | **~194** | thin `frame.cpp` facade |
| `frameState.ts` | ~380 | renderer-owned state adapter |
| `present.ts` | ~167 | scale copy + present portion of `frame.cpp` |
| `slotDispatch.ts` | ~316 | slot/graph dispatch portion of `frame.cpp` |
| `audioDepth.ts` | ~104 | `audio_depth.cpp` |
| `WebGPUTiming.ts` | ~388 | `timing.cpp` |
| `WebGPUMediaInput.ts` | ~326 | (image/video in `audio_depth.cpp`) |

`frame.ts` owns RAF/media refresh, uniforms, the history-ring head, FPS, and top-level timing.
`slotDispatch.ts` owns parallel/chained ordering, the GraphRunner gate, quality pass caps,
compute timestamp phases, and feedback copies. The feedback contract is `dataB → dataC`
first and `dataA → dataC` last so primary simulation state wins. `present.ts` owns source
scale/copy, canvas texture acquisition, final pipeline selection, present timestamps, and submit.
The C++ side keeps `frame.cpp` as its facade until its presentation/dispatch sections grow again.

---

## App.tsx — hooks (all wired)

| Hook | File |
|------|------|
| `useDepthEstimation` | `src/hooks/useDepthEstimation.ts` |
| `useAudioReactiveParams` | `src/hooks/useAudioReactiveParams.ts` (with `useAudioSources`; [audio bus](BINDING_CONTRACT.md#the-audio-bus-1950)) |
| `useShareChain` | `src/hooks/useShareChain.ts` |
| `useContentManifest` | `src/hooks/useContentManifest.ts` |
| `useShaderCatalogLoad` | `src/hooks/useShaderCatalogLoad.ts` |
| `useShaderBoot` | `src/hooks/useShaderBoot.ts` |
| `useImageLoading` | `src/hooks/useImageLoading.ts` |
| `useAiVjHandlers` | `src/hooks/useAiVjHandlers.ts` |
| `useWebcam` | `src/hooks/useWebcam.ts` |
| `useB3hdMode` | `src/hooks/useB3hdMode.ts` |
| `useRoulette` | `src/hooks/useRoulette.ts` |
| `useGenerativeShowcase` | `src/hooks/useGenerativeShowcase.ts` |
| `useGeneratorSource` | `src/hooks/useGeneratorSource.ts` ([GENERATIVE_SOURCE.md](GENERATIVE_SOURCE.md)) |
| `useRecording` | `src/hooks/useRecording.ts` |
| `useRemoteSync` | `src/hooks/useRemoteSync.ts` |
| `useTestHarness` | `src/hooks/useTestHarness.ts` |
| `useRendererBackend` | `src/hooks/useRendererBackend.ts` |
| `useShaderMode` | `src/hooks/useShaderMode.ts` |

Constants: [`src/app/constants/`](src/app/constants/) (`shaderDefaults`, `shaderCatalogUtils`, `defaultSlotParams`, `fallbackContent`).

**Intentional split (no monolithic facades):**

| Original proposal | Actual modules |
|-------------------|----------------|
| `useInputSourceLifecycle` | `useImageLoading`, `useWebcam`, `useB3hdMode`, `useShaderBoot`, `useShaderMode` |
| `useRendererLifecycle` | `useRendererBackend`, `useRecording`, `useTestHarness` |

**Render quality prop path:** `App.tsx` → `AppShell` → `Controls` (`renderQualityMode`, `onRenderQualityChange`, `performanceHud`, `maxActiveSlots`).

**Pure helpers + tests:** `shaderDefaults.ts` (`getShaderDefaults`), `shaderCatalogUtils.ts` (`determineCategory`).

---

## Controls — panels (#914)

Directory: `src/components/controls/panels/` — see prior doc; `ControlsContainer` at ~400 LOC meets stretch target.

---

## Media upload + recording (GPU timeline)

**Stills (TS):** `WebGPUMediaInput.loadImage` letterboxes via `createImageBitmap(img, { colorSpaceConversion: 'none', resizeWidth/Height })` and `queue.copyExternalImageToTexture` straight into `sourceTex` (+ `readTex` when unscaled). The bitmap is retained in `mediaState.still` so `restoreSourceFromOffscreen` re-copies it after texture recreation. The 2D offscreen is still drawn (no `getImageData`) for CPU consumers (`gpuChores.ingestOffscreen`, `getCpuInputBitmap`). Fallback when the API is missing or the copy throws (tainted source): the old 2D `getImageData` → `rgba8ToFloat32` → `writeTexture` path. `loadImageFromElement` copies from the offscreen canvas the same way.

**Stills (WASM):** `WASMRenderer.loadImageFromElement` → `WasmBridge.uploadImageSource` parks the `HTMLImageElement` / canvas on `Module.pixelocityPendingImage` and calls `loadImageExternal`; C++ `LoadImageExternal` (`audio_depth.cpp`) runs the `JS_CopyExternalImageToTexture` EM_JS, i.e. `queue.copyExternalImageToTexture` into `readTexture_` (which carries `RENDER_ATTACHMENT` for this). Geometry matches the CPU path exactly: top-left, clipped to the canvas, `ClearReadTexture()` first so the rest is black. No `getImageData` when WebGPU is up. Fallback when the export is missing or the copy throws: 2D `getImageData` → `uploadImageData` → `UploadRGBA8ToReadTexture`. Video frames still use the CPU path (follow-up).

**Recording** (`src/hooks/useRecording.ts`, Controls → Recording panel):

| Backend | Mode | When | Pipeline |
|---------|------|------|----------|
| TS | MediaRecorder (**default**) | GPU encode off, or GPU encode can't start | `canvas.captureStream` → `MediaRecorder` |
| TS | Shader sound included (#1952; *Include shader sound*, on by default, shown while shader sound plays) | shader sound is on and playing when the take starts | GPU encode adds an Opus track; otherwise `MediaRecorder` on the canvas track plus a `MediaStreamAudioDestinationNode` (`src/recording/liveSound.ts`). Without it both rows are exactly as above and below |
| TS | GPU encode (opt-in checkbox, persisted in `localStorage['pixelocity.recording.gpuEncode']`) | `VideoEncoder` + `VideoFrame` exist and the boot probe's `canvasCopySrc` is true | WebCodecs `VideoEncoder` (VP9 → AV1 → VP8) + `webm-muxer` → `.webm` |
| WASM | WebCodecs (**default**, checkbox not consulted) | `VideoEncoder` + `VideoFrame` exist | `WASMRenderer.startRecording` injects `startGpuEncodeSession` into `WasmBridge.startRecording` |
| WASM | MediaRecorder (**logged fallback**) | no `VideoEncoder`, no WebM codec, the session failed to start, or `?record=mediarecorder` | readback → `putImageData` pump → `MediaRecorder`; `console.warn('[WASM Recording] fallback to MediaRecorder: <reason>')` |
| TS | **Offline render** (VJ Studio → 🎞 Render, #1401) | a recorded / imported set, `VideoEncoder`, TS WebGPU (page or worker) | `TimelinePlayer.stateAt(t)` → `renderFrameAt(t)` on a stepped clock (no rAF) → `VideoEncoder` (`latencyMode: 'quality'`, bitrate ladder) → `mp4-muxer` (H.264 → HEVC → AV1 → VP9) or `webm-muxer` (VP9 → AV1 → VP8) → File System Access stream or Blob. Exactly `round(duration × fps)` frames, frame n stamped n / fps |

Both backends share `startGpuEncodeSession` (`gpuEncodeSupport.ts`). Frame sources, in order: the canvas itself after `setCanvasCopySrc(true)` reconfigures the swapchain with `COPY_SRC` (TS `WebGPURenderer`, or C++ `SetCanvasCopySrc` via `_setCanvasCopySrc`; only when that backend's probe flag is true; restored to render-only on stop, on a null recorder and on a throw); then, WASM only, the `captureFrame()` RGBA readback (`beginFrameCapture` → `readCapturedFrame(ptr, maxBytes)`) wrapped as an `RGBA` `VideoFrame`. Otherwise TS falls back to MediaRecorder. `recording.ts` creates a 2D context only inside the fallback pump (Jest static gate in `WASMBridge.recording.test.ts`). A TS `writeTex` → rgba8 readback source for browsers that refuse canvas `COPY_SRC` is a follow-up. No encoder in C++. Live recording stays WebM (no H.264); offline render writes `.mp4` too (see [VJ_STUDIO.md → Render](VJ_STUDIO.md#render-offline-export)).

**Sound in live takes (#1952):** both recorders tap the shader sound before its volume and before the visuals' gain (`listenToShaderAudio` in `audioGraph.ts`). What is heard belongs to the picture of `AUDIO_LEAD_MS` (80 ms) ago, so both keep listening that much longer and move the sound back. GPU encode collects samples through `soundCapture.worklet.ts`, places them on the page's clock and encodes the stretch of its pictures at `stop()`. MediaRecorder's file is patched in place (`webmSoundSync.ts`), which also takes out Chromium's own 40–50 ms audio lag; a file it does not understand is left alone with a console warning. If the browser has no Opus encoder, GPU encode hands over to MediaRecorder. The WASM renderer has no shader sound. Sync is measured by `tests/shader-sound-export.swiftshader.spec.ts` (flash and click; `PX_SYNC_SECONDS=60` for minute-long files).

**Bundle:** the encoder + muxers live in the lazy `gpu-encode` chunk (`src/recording/gpuEncoder.ts`, loaded by `loadGpuEncoder()` in `gpuEncodeSupport.ts`); `verify:bundle-size` fails if it becomes an entrypoint. `webm-muxer` serves live recording; `mp4-muxer` (same author) joined it for offline render (#1401). Both ride in `gpu-encode` (≈20 KiB gzip with the offline job), so the page bundle is unchanged. The page side of offline render is `src/recording/offlineExportPlan.ts` (presets, codec levels, bitrate ladder, size estimate) and `src/hooks/useOfflineRender.ts`; the job (`offlineRenderJob.ts`), encoder (`offlineEncoder.ts`) and seekable video source (`offlineVideoSource.ts`) are in the chunk.

---

## Binding + device policy SoT

- [`docs/BINDING_CONTRACT.md`](BINDING_CONTRACT.md)
- [`src/renderer/webgpuDevicePolicy.ts`](../src/renderer/webgpuDevicePolicy.ts) ↔ [`wasm_renderer/device.cpp`](../wasm_renderer/device.cpp)
- CI: `npm run verify:device-policy`

---

## Shader catalog generation

| Artifact | Generator |
|----------|-----------|
| `public/shader-lists/*.json` | `scripts/generate_shader_lists.js` (from `shader_definitions/`) |
| `public/shader-manifest-unified.json` | `npm run build:manifest` (`scripts/build-unified-manifest.ts`) |
| `public/shader-id-aliases.json` | `scripts/generate-shader-id-aliases.mjs` (runs after list generation) |
| `public/shader_coordinates.json` | `scripts/generate_shader_coordinates.mjs` (runs after list generation; keeps existing coordinates, fetched at runtime; CI: `verify:shader-coordinates`) |
| `public/image_themes.json` (gitignored) | `scripts/generate_image_themes.mjs` (from `docs/image-suggestions/image_suggestions.md`) |
| `README.md` catalog totals | `scripts/sync-readme-catalog-counts.mjs` (runs after `build:manifest`) |
| `public/shader-search-index.json` | `npm run build:search-index` (`scripts/build-shader-search-index.mjs`; needs the CLIP model for new or edited shaders) |

`npm run gen` runs all of them. Every file above except the two gitignored ones is **bot-owned** (`scripts/lib/botOwnedFiles.mjs`): a PR does not commit it (`npm run generated:restore`), and `regenerate-generated-files.yml` rebuilds it on `main` after each merge. CI's `verify:clean-tree` fails when a build changes any *other* committed file.

**URL policy:** committed lists use relative `shaders/...` paths for local dev and CI.
Set `SHADER_LIST_BASE_URL` (or legacy `SHADER_BASE_URL`) only when building a deploy artifact
that should reference CDN-hosted WGSL. `npm start` / `prebuild` do **not** inject `--base-url`.

Verify: `npm run verify:shader-list-urls` and `npm run verify:catalog-counts` (both run inside `verify:toolchain-foundation` after build).

---

## Multipass graph (Tier C)

- [`docs/MULTIPASS_GRAPH.md`](MULTIPASS_GRAPH.md)
- [`src/renderer/multipassGraph.ts`](../src/renderer/multipassGraph.ts)
- [`src/renderer/GraphRunner.ts`](../src/renderer/GraphRunner.ts) — invoked by `webgpu/slotDispatch.ts` for registered graph roots (same-frame handoff)

---

## Compute tiers (FX vs analysis)

| Tier | Meaning | Owner |
|------|---------|-------|
| **4a** | Domain FX compute (catalog shaders, GraphRunner) | `public/shaders/`, `webgpu/slotDispatch.ts` |
| **4b** | gpu-chores analysis / pre-FX (histogram, reduce, LUT, downsample, opt-in source gain) | [`src/gpuChores/`](../src/gpuChores/) — see [`GPU_CHORES.md`](GPU_CHORES.md) |

Chores **adopt** the renderer `GPUDevice`. Kill switch: `?no_gpu_compute`.

---

## Required status checks

Main went red on three different ratchet gates in six days because shader-batch PRs merged while these jobs were failing. Branch protection on `main` should require all of:

| Job (workflow) | What it guards |
| --- | --- |
| `wgsl-precommit-gate` (`ci.yml`) | `#include "_prelude.wgsl"` (no pasted 13-binding headers), naga validation, workgroup convention, extraBuffer reserved zone, dead sliders |
| `test` (`ci.yml`) | generated-file sync, Vitest, production build, catalog counts, bundle budget + dependency boundaries (`verify:toolchain-foundation`) |
| `catalog-consistency-audit` (`ci.yml`) | workgroup-size audit and defs ↔ WGSL ↔ list drift (baseline may only shrink) |
| `lint` (`ci.yml`) | ESLint, regenerated lists + unified manifest, JSON manifest validation |
| `wasm` (`wasm.yml`) | WASM renderer build/validate; **do not** make it unconditionally required — the workflow is path-filtered (`wasm_renderer/**`, `public/wasm/**`, `tests/wasm-*`) and a required check that never runs blocks every other PR |

**Ratchet gates.** A ratchet lists known-bad ids so legacy debt does not block unrelated work, but the list may only shrink:

- *Prelude migration* (`scripts/check_prelude_migration.py`, `src/contracts/prelude_migration.json` `pending`): when a pending shader no longer pastes the header (or a changed shader is still pending as `eligible`) the gate fails until you delete the id from `pending` (or run `python3 scripts/migrate_to_prelude.py --files public/shaders/<id>.wgsl`); adding an id to `pending` is rejected.
- *naga knownFailures* (`scripts/verify-naga-wasm.mjs`, `src/contracts/wgsl_validation.json`): when a listed shader starts validating the gate fails — run `node scripts/verify-naga-wasm.mjs --all --fix` (or `npm run verify:shaders:fix`) to drop its id from `knownFailures.ids`. The ratchet is the list length; there is no separate count.
- *Dead sliders* (`scripts/audit_dead_sliders.py`, `reports/dead_sliders_audit_baseline.json`) and *extraBuffer reserved zone* (`scripts/audit_extrabuffer.py`, `reports/extrabuffer_write_audit_baseline.json`): only a violation **not** in the baseline fails the job; fixing a baselined shader leaves a stale entry that is harmless, and `--write-baseline` re-triages (review the diff — it must only remove entries).

---

## Testing

```bash
npm run test:ci
npm run verify:device-policy
npm run build
```

Thumbnails (requires GPU): see [`docs/THUMBNAIL_PIPELINE.md`](THUMBNAIL_PIPELINE.md) · `npm run thumbs:generate -- --missing` · status: `npm run thumbs:status`
