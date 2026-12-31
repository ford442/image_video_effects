# WASM WebGPU Renderer (C++)

A high-performance C++ WebGPU rendering backend using Emscripten and Dawn/emdawnwebgpu.
Provides an alternative to the JavaScript WebGPU renderer with potential performance benefits.

## Current Status (July 2026)

**Tier B — experimental opt-in.** TypeScript WebGPU is the production default.

| Area | Status |
|------|--------|
| Compute + present pipeline | ✅ Implemented |
| Init/format/limits (#817–#822) | ✅ Closed |
| Integration glue (#886–#887) | ✅ In tree |
| Playwright + benchmarks (#889) | ✅ See `WASM_TEST_SUITE.md` |
| Promotion to Tier A | ⬜ Open — [`WASM_PROMOTION_TRACKING.md`](../docs/WASM_PROMOTION_TRACKING.md) |

Full snapshot: [`STATUS.md`](./STATUS.md) · gaps: [`WASM_RENDERER_GAP_ANALYSIS.md`](../docs/WASM_RENDERER_GAP_ANALYSIS.md)

⚠️ **Do not describe WASM as production-ready** until promotion gates pass.

## Architecture

### Source file map (modular layout, July 2026)

| File | Responsibility |
|------|----------------|
| `main.cpp` | `EMSCRIPTEN_KEEPALIVE` exports, render loop glue |
| `renderer.h` | `WebGPURenderer` class declaration, RAII handles, types |
| `renderer.cpp` | Lifecycle facade: `Initialize`/`Shutdown`, slot API, mouse/zoom/ripples |
| `device.cpp` | Instance/adapter/device ladder, limits, surface, `PresentToSurface` |
| `resources.cpp` | Textures, buffers, samplers, `ResizeCanvas` / `RecreateTextures` |
| `pipeline.cpp` | Shader load/reload, compute + blit pipelines, bind groups |
| `frame.cpp` | Multi-slot `Render()`, uniforms flush, async frame capture |
| `timing.cpp` | GPU timestamp queries: one begin/end pair per slot compute pass, resolve/readback, `getGPUTimings` phases + `getPassTimingsJson` (#1314 D) |
| `audio_depth.cpp` | Image/video upload, depth map, audio FFT bins |
| `wasm_internal.cpp/h` | Shared helpers (`CheckLimit`, `ContainsWgslIncludeDirective`, …). Dispatch size + usage bits arrive through `loadShader` from `src/wasm/bridge/wgslAnalysis.ts`; constants in generated `wasm_contracts.h` |
| `canvas_configure.h` | **Generated** canvas configure constants (usage, alphaMode, presentMode) from `canvas_configure.json` |
| `wasm_exports.h` | **Generated** `extern "C"` prototypes of every export, from `wasm_exports.json` `exports`; `main.cpp` includes it |
| `src/wasm/bridge/*.ts` | **Hand-edited TypeScript glue** (edit here; webpack compiles `src/wasm/wasm_bridge.ts`) |
| `wasm_bridge.js` (generated) | ESM copies in `wasm_renderer/` + `public/wasm/` — do not edit |
| `build.sh` | **The only build** — single-pass `emcc` + emdawnwebgpu. Flags from `src/contracts/wasm_compile_flags.json`, exports from `wasm_exports.json`. A release build writes both `pixelocity_wasm` (ASYNCIFY) and `pixelocity_wasm_jspi`. |

There is no CMake build (removed 2026-10; it was never used by CI and guessed the emdawn
include dir). For clangd/IDE indexing, run `npm run wasm:compdb`. It writes the gitignored
`wasm_renderer/compile_commands.json` from the same flag contract `build.sh` uses
(`src/contracts/wasm_compile_flags.json`); see [ARTIFACTS.md](ARTIFACTS.md#c-ide-index-clangd).

`canvas_configure.h` is generated from `src/contracts/canvas_configure.json` by
`npm run gen:canvas-configure`, the same capabilities object the TS renderer reads. Don't
edit it by hand: `build.sh` and `verify:device-policy` fail when it is stale. See
[DEVICE_FEATURES.md](../docs/DEVICE_FEATURES.md#canvas-configure-contract).

### Export contract (`wasm_exports.json` → `wasm_exports.h` + `bridge/_generated.ts`)

`src/contracts/wasm_exports.json` `exports` holds one entry per C export: its C signature
(`returns`, `args` as `name:type`) and how the bridge treats it while another call is
suspended in `wgpuInstanceWaitAny`. `npm run gen:wasm-exports`
(`scripts/gen-wasm-exports-header.js`) turns that one entry into both sides:

- `wasm_renderer/wasm_exports.h`: the `extern "C"` prototypes. `main.cpp` includes it
  before it defines the exports, so a definition whose types drift is a compile error
  (conflicting declaration of a C function).
- `src/wasm/bridge/_generated.ts`: one typed wrapper per export (`cpp.loadShader(mod, idPtr,
  codePtr): Promise<number>`, `cpp.getFPS(mod): number`, …). No other bridge file calls
  `ccall`; the wrappers go through the call seam in `src/wasm/bridge/call.ts`.

Each export is either `async: true` (its call graph reaches WaitAny; the set must equal
`wasm_compile_flags.json` `jspi.jspiExports`) or has a `whileSuspended` policy:

| policy | while an async export of the same module is in flight |
|--------|--------------------------------------------------------|
| `async` | awaited with `{ async: true }` under both builds; async calls run one at a time |
| `call` | runs now (plain CPU state) |
| `queue` | runs after the in-flight work, in call order, before that call's awaiting caller resumes (must return `void`, no pointer args) |
| `skip` | dropped (per-frame work the next frame redoes) |

`optional: true` marks exports older artifacts lack; the wrapper feature-tests and returns
`null`. One-shot uploads whose export is `skip` (still image, depth map, frame capture) use
`runWhenIdle` on a copy of the data instead of being dropped. The seam is per module, so an
init abandoned while still suspended never blocks its replacement.

`npm run gen:wasm-exports -- --check` (also run by `build.sh` and `verify:device-policy`)
fails when either output is stale or when a `main.cpp` `EMSCRIPTEN_KEEPALIVE` signature
differs from the contract; it parses the C++ types itself, so the drift is caught without emcc.

Cross-reference: TypeScript device policy lives in `src/renderer/webgpuDevicePolicy.ts`
(must stay in sync with `device.cpp` `CreateDevice()` limits table).

```
┌─────────────────────────────────────────────────────────────┐
│                    JavaScript/TypeScript                    │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  src/wasm/wasm_bridge.ts (SoT) + generated public/wasm/wasm_bridge.js │
│  │  - initWasmRenderer()                               │   │
│  │  - loadShader(id, wgslCode)                         │   │
│  │  - updateUniforms({time, mouse, ...})               │   │
│  └─────────────────────────────────────────────────────┘   │
│                           │                                  │
│                           ▼                                  │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  Emscripten JS Glue (pixelocity_wasm.js)            │   │
│  └─────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                      C++ WASM Module                        │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  main.cpp                                           │   │
│  │  - EMSCRIPTEN_KEEPALIVE exports                     │   │
│  │  - render loop                                      │   │
│  └─────────────────────────────────────────────────────┘   │
│                           │                                  │
│                           ▼                                  │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  renderer.h/cpp                                     │   │
│  │  - WebGPURenderer class                             │   │
│  │  - Device/Resource management                       │   │
│  │  - Compute pipeline execution                       │   │
│  └─────────────────────────────────────────────────────┘   │
│                           │                                  │
│                           ▼                                  │
│  ┌─────────────────────────────────────────────────────┐   │
│  │  WebGPU (emdawnwebgpu)                              │   │
│  │  - WGPUDevice, WGPUQueue                            │   │
│  │  - Textures, Buffers, Pipelines                     │   │
│  └─────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

## Shader Bindings Reference

All 587+ shaders use this universal bind group layout:

| Binding | Type | Usage |
|---------|------|-------|
| 0 | sampler | Filtering sampler (linear) |
| 1 | texture_2d<f32> | readTexture (input image) |
| 2 | storage_texture | writeTexture (output) |
| 3 | uniform | Uniforms struct |
| 4 | texture_2d<f32> | readDepthTexture |
| 5 | sampler | Non-filtering sampler (nearest) |
| 6 | storage_texture | writeDepthTexture |
| 7 | storage_texture | dataTextureA |
| 8 | storage_texture | dataTextureB |
| 9 | texture_2d<f32> | dataTextureC |
| 10 | storage | extraBuffer (256 floats) |
| 11 | sampler_comparison | comparisonSampler |
| 12 | storage (read-only) | plasmaBuffer |

## Uniforms Structure

```wgsl
struct Uniforms {
  config: vec4<f32>,       // time, rippleCount, resolutionX, resolutionY
  zoom_config: vec4<f32>,  // time, mouseX, mouseY, mouseDown
  zoom_params: vec4<f32>,  // param1, param2, param3, param4
  ripples: array<vec4<f32>, 50>,  // x, y, startTime, unused
};
```

## Build Instructions

### Prerequisites

1. **Emscripten SDK** (emsdk)
   ```bash
   # Install if not already available
   git clone https://github.com/emscripten-core/emsdk.git
   cd emsdk
   ./emsdk install 7.0.5    # the pin: src/contracts/wasm_compile_flags.json
   ./emsdk activate 7.0.5
   source ./emsdk_env.sh
   ```

2. **CMake** (3.20+)

### Build

**Canonical path:** `build.sh` (single-pass `emcc`). CMake is optional/IDE-only.

```bash
cd wasm_renderer
./build.sh
```

`build.sh` needs `emcc`. The app build (`npm run build`) does not call it unless `BUILD_WASM=1`; it ships the committed `public/wasm/` artifacts.

#### Compile flags (reviewed July 2026)

| Flag | Rationale |
|------|-----------|
| `-sASYNCIFY` | Required for `wgpuInstanceWaitAny` during adapter/device request callbacks. **~38 KiB wasm** (+43%) vs no-ASYNCIFY build; keep until emdawn offers sync WaitAny path. See [build flag experiments](./BUILD_FLAG_EXPERIMENTS.md). |
| `-O2` | Default balance; evaluate `-O3` per-shader if profiling shows benefit. |
| `-sALLOW_MEMORY_GROWTH=1` | Large 2048² rgba32f texture stacks. |
| `-sINITIAL_MEMORY=67108864` | **Not adopted** (experiment 2026-07-19): zero `.wasm` size delta vs default; reserves 64 MiB heap up front vs 16 MiB default — prefer lower baseline memory. Revisit if first-frame growth profiling shows thrash on discrete GPUs. |
| `-sMODULARIZE=1` | `PixelocityWASM` factory for `wasm_bridge.js` |
| `compatibleSurface=nullptr` | Surface created post-device via `importJsSurface` — see `device.cpp` |

**CI build path:** `npm run wasm:build` → `wasm_renderer/build.sh` only (not CMake). After any C++ or bridge change, run `npm run wasm:validate`.

Re-run flag measurements: `./measure_wasm_build_flags.sh` (requires emsdk).

Bridge copy + `scripts/validate_wasm_artifacts.js` remain the source-of-truth guards after build.

Or manually (CMake fallback — may be fragile with two-step emdawn):

```bash
cd wasm_renderer
mkdir -p build && cd build
emcmake cmake .. -DCMAKE_BUILD_TYPE=Release
emmake make -j$(nproc)

# Copy outputs
mkdir -p ../../public/wasm
cp pixelocity_wasm.js pixelocity_wasm.wasm ../../public/wasm/
cp ../wasm_bridge.js ../../public/wasm/
```

### Output Files

- `public/wasm/pixelocity_wasm.js` - Emscripten-generated JS glue
- `public/wasm/pixelocity_wasm.wasm` - Compiled WASM binary
- `public/wasm/wasm_bridge.js` - Generated ESM bridge. Edit `src/wasm/bridge/*.ts`; **never** edit `public/wasm/bridge/*.js` or `wasm_renderer/bridge/*.js` (those are emitted).

## JavaScript API

```javascript
import wasmRenderer from './wasm/wasm_bridge.js';

// Initialize
const canvas = document.getElementById('canvas');
await wasmRenderer.initWasmRenderer(canvas);

// Load a shader
const response = await fetch('shaders/liquid.wgsl');
const wgslCode = await response.text();
await wasmRenderer.loadShader('liquid', wgslCode);

// Set as active
wasmRenderer.setActiveShader('liquid');

// Update uniforms (called each frame)
wasmRenderer.updateUniforms({
  time: performance.now() / 1000,
  mouseX: 0.5,
  mouseY: 0.5,
  mouseDown: false,
  zoomParams: [0.5, 0.5, 0.5, 0.5]
});

// Add ripple effect
wasmRenderer.addRipple(0.5, 0.5);

// Get FPS
console.log('FPS:', wasmRenderer.getFPS());
```

## TypeScript Integration

```typescript
import wasmRenderer, { WasmRenderer } from './wasm/wasm_bridge';

// Type-safe usage
const renderer: WasmRenderer = wasmRenderer;
await renderer.initWasmRenderer(canvas);
```

## Differences from JS Renderer

| Feature | JS Renderer | WASM Renderer |
|---------|-------------|---------------|
| Shader compilation | Chrome's WebGPU | Dawn/emdawnwebgpu |
| Uniform updates | JS → GPUBuffer | C++ memory → GPUBuffer |
| Ping-pong textures | JS-managed | C++-managed |
| Texture copies | JS API | C++ API |
| Render loop | requestAnimationFrame | emscripten_set_main_loop |

## Performance Considerations

- **Initialization**: WASM has higher startup cost (module download + compilation)
- **Shader compilation**: May be faster in C++ (Dawn compiler)
- **Uniform updates**: Direct memory writes (no JS→WASM boundary crossing)
- **Texture operations**: Native C++ WebGPU calls

## Error Visibility & Diagnostics (Phase 2)

The WASM renderer now provides detailed diagnostic information to help troubleshoot issues:

### Browser Console Diagnostics

**Check overall renderer status:**
```js
window.__rendererManager?.getDiagnostics()
```

**Output (example):**
```json
{
  "rendererType": "wasm",
  "wasm": {
    "initialized": true,
    "failedStage": 8,
    "failedStageName": "Ready",
    "lastInitError": "",
    "lastLoadError": null,
    "adapterInfo": "vendor=...",
    "loadErrorCount": 0,
    "initTime": "125ms",
    "fps": 60,
    "hasModule": true
  }
}
```

On failure: `failedStageName` names the C++ stage (`Adapter`, `Surface`, etc.);
`lastLoadError` includes `[StageName] message` from the bridge.

### WASM Bridge Diagnostics

The `wasm_bridge.js` module tracks:
- Module initialization time
- Load error count and details
- Last error message
- Canvas resolution
- Whether the Emscripten `ccall` interface is available (indicates real binary vs. stub)

**Access via:**
```js
// Internal diagnostic API (development only)
// Check wasm_renderer/wasm_bridge.js getDiagnostics() function
```

### Error Types

The enhanced error handling reports:
- `wasm-unavailable` — WASM binary missing or not buildable
- `wasm-init` — Device creation or initialization failed
- `wasm-device-lost` — GPU device was lost (driver crash, tab backgrounded, etc.)

### Console Output Examples

#### Successful initialization:
```
🔧 WASM renderer explicitly requested via ?renderer=wasm
[WASM] Loading from: http://localhost:3000/wasm/pixelocity_wasm.js
[WASM] Canvas size: 2048x2048
[WASM] Creating module from factory...
[WASM] Calling initWasmRenderer( 2048 , 2048 )
[WASM] ✅ Initialization complete in 125ms
✅ Using C++ WASM renderer (forced via ?renderer=wasm)
```

#### Stub module detected:
```
[WASM] Loading from: http://localhost:3000/wasm/pixelocity_wasm.js
[WASM] PixelocityWASM found on window after script load (stub module?)
⚠️ WASM renderer requested but failed to initialize — falling back to TypeScript WebGPU
```

#### Build missing:
```
[WASM] Failed to load WASM script: 404 Not Found
⚠️ WASM renderer requested but failed to initialize — falling back to TypeScript WebGPU
```

### Runtime Switching for Testing

You can dynamically test the WASM path without rebuilding:

```js
// Switch to WASM (will fail gracefully if not built)
const success = await window.__rendererManager?.switchRenderer('wasm');
console.log('WASM switch result:', success);

// Get the active renderer type
window.__rendererManager?.getActiveRendererType();  // 'wasm' | 'webgpu' | 'js'

// Check for errors
const diagnostics = window.__rendererManager?.getDiagnostics();
if (diagnostics.wasm?.errorCount > 0) {
  console.log('WASM errors:', diagnostics.wasm.lastLoadError);
}
```

### Testing Checklist

See [`../WASM_TESTING.md`](../docs/WASM_TESTING.md) for comprehensive testing procedures.

Quick smoke test:
1. Open `http://localhost:3000/?renderer=wasm`
2. Check console for `✅ Using C++ WASM renderer`
3. Run: `window.__rendererManager?.getDiagnostics()`
4. Verify `fps > 0` and `errorCount === 0`
5. Select a shader and verify it renders

## Troubleshooting

### "WebGPU not available"
- Ensure browser supports WebGPU (Chrome 113+, Edge 113+)
- Check `chrome://gpu` for WebGPU status

### "Failed to create WebGPU device"
- May require secure context (HTTPS or localhost)
- Check browser console for detailed error

### Build errors
- Ensure Emscripten environment is sourced: `source /opt/emsdk/emsdk_env.sh`
- Verify CMake version: `cmake --version` (need 3.20+)

## Current known reliability caveats (June 2026)

The compute + present pipeline is real (`Render()` → `PresentToSurface()` in
`renderer.cpp:1725`; acquire/render-pass/blit at `:924-1000`). The June 2026
C++ reliability pass ([#799](https://github.com/ford442/image_video_effects/issues/799),
[roadmap comment](https://github.com/ford442/image_video_effects/issues/799#issuecomment-4678258584))
hardened the init/format/limits handshake:

| Issue | Status | What it fixed |
|-------|--------|---------------|
| [#821](https://github.com/ford442/image_video_effects/issues/821) | ✅ | Bridge sync — generated copies; SoT is now `src/wasm/bridge/*.ts` |
| [#818](https://github.com/ford442/image_video_effects/issues/818) | ✅ | `getPreferredCanvasFormat()` instead of hardcoded BGRA |
| [#820](https://github.com/ford442/image_video_effects/issues/820) | ✅ | Fatal surface-creation failure |
| [#817](https://github.com/ford442/image_video_effects/issues/817) | ✅ | Adapter info/limits query + logging |
| [#819](https://github.com/ford442/image_video_effects/issues/819) | ✅ | Explicit `requiredLimits` + early validation |
| [#822](https://github.com/ford442/image_video_effects/issues/822) | ✅ | Unified init errors, RAII cleanup, `getLastInitErrorStage`/`Message` → JS |

**July 2026 — integration + tests closed in tree (#886–#889). Still open for Tier A promotion:**

- Promotion gates — [`WASM_PROMOTION_TRACKING.md`](../docs/WASM_PROMOTION_TRACKING.md)
- Edge-GPU manual verification
- Visual pixel-diff automation
- `build.sh` requires `emcc`; `npm run build` does not call it unless `BUILD_WASM=1` (see [`ARTIFACTS.md`](./ARTIFACTS.md))

Full tracking: [`WASM_RENDERER_GAP_ANALYSIS.md`](../docs/WASM_RENDERER_GAP_ANALYSIS.md) · [`STATUS.md`](./STATUS.md)

## Roadmap

- [x] WebGPU device initialization
- [x] Universal bind group layout
- [x] Texture resource management
- [x] Uniform buffer management
- [x] Shader loading and caching
- [x] Compute pipeline execution
- [x] Ping-pong texture copying
- [x] Surface/render pass to canvas
- [x] Image upload from JS
- [x] Video texture support
- [x] Multiple compute passes (multi-slot pipeline)
- [x] Audio input support
- [x] Depth map support
- [x] Frame capture / screenshot
- [x] Video recording
- [x] RAII resource management
- [x] Error handling and validation
- [x] Init/format/limits handshake (#817–#820: adapter, limits, format, fatal surface)
- [x] Unified init error paths + structured diagnostics (#822)
- [x] Bridge sync `src/wasm/` ↔ `wasm_renderer/` (#821)
- [ ] Formal performance benchmarks vs JS renderer
- [ ] Full automated test suite
- [ ] Live-browser smoke test of June 2026 reliability fixes (`build.sh` doesn't run in this sandbox)

See [`STATUS.md`](STATUS.md) for the authoritative current-state document.

## License

Same as parent project

### Emscripten Build Notes & TextDecoder
The WASM build script (`build.sh`) utilizes the `-sGROWABLE_ARRAYBUFFERS=0` compiler flag. This suppresses a critical runtime error where `TextDecoder` fails when interacting with WebAssembly resizable `ArrayBuffer` instances in Chromium/Edge. See `WASM_BUILD_CI_GUIDE.md` for details.
