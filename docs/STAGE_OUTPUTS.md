# Stage outputs: projector windows and corner pin

First slice of the "leave the tab" plan: **output graph (Part A) + four-corner pin (the
corner-pin part of Part B)**. A stage is a second browser window, fullscreen on a
projector or LED wall, showing the program picture with a per-output corner pin,
colour trim and calibration test patterns. It renders from the **same `GPUDevice`**
as the control window: no second device, no readback.

```
 control window                                      stage window (?mode=stage&output=stage-1)
 ┌──────────────────────────────┐   postMessage      ┌────────────────────────────┐
 │ 📽 Stage panel               │ ◄── hello ───────── │ <canvas> (no React)        │
 │  StageController             │ ── request-canvas ►│ transferControlToOffscreen │
 │                              │ ◄── canvas ──────── │  (OffscreenCanvas moved)   │
 │  RendererManager             │ ◄── resize / key ── │ F: fullscreen · keys       │
 │   └ attachOutput(canvas) ────┼──► render worker (or the page) owns the device   │
 └──────────────────────────────┘      frame: …slots → blitReadTex → main present  │
                                              → one corner-pin pass per output ───►┘
```

## Using it

1. Header → **📽 Stage** → **Open stage window**. With the Window Management API
   (Chromium, permission prompt) **Find displays** lists the screens and the window
   opens on the one you pick. Without it, drag the window to the projector.
2. In the stage window press **F** (or double-click) for fullscreen.
3. Drag the four corners in the panel, or calibrate from the stage itself:
   **1–4 / Tab** select a corner, **arrows** move it one output pixel (**Shift** ×10,
   **Alt** ×¼), **T** cycles test patterns (grid, crosshatch, bars, white), **O** toggles
   the outline. **Identify** flashes the output's name on its stage.
4. Gain / gamma / black level trim each output. Calibrations can be saved by name and
   loaded into any output.

The output layout lives in the **project file** (schema v6, below). The last layout is also
cached in `localStorage` (`pixelocity.stageOutputs.v1`) so a reload brings it back even
without a project; the project file wins when one is loaded. Named calibrations live under
`pixelocity.outputCalibrations.v1` and are not part of the project.

## Program crop

Each output shows a rectangle of the program (**Program crop** in the panel: X, Y, W, H as
fractions of the picture; default `0, 0, 1, 1`, the whole program). The rectangle fills the
pinned surface. Coordinates go one way, per output pixel:

```
output pixel → inverse corner pin → surface UV (0..1) → crop → program UV → generative Y flip → sample
```

So the crop is in the picture as the operator sees it (Y down), for image, video and generative
input alike. Test patterns are drawn in **program** UV, after the crop: two projectors with
overlapping crops draw the same grid line at the same spot on the wall, which is how you line
them up. The outline marks the surface edge, which is the crop edge.

The crop changes which pixels of the program an output samples, not the program's resolution:
half the width of a 2048-pixel program is 1024 pixels, stretched over the projector.

## Project file (schema v6)

`project.outputs[]` (`src/contracts/project_file.json`, validated in
`src/services/project/validate.ts`) stores, per output:

| Field | Meaning |
|---|---|
| `id` | `stage-1`… (also the window's `?output=`) |
| `name` | operator-facing name |
| `enabled` | "Reopen outputs" brings it up; **Close** parks it (`false`) |
| `corners` | the four corner-pin points (output UV, TL/TR/BR/BL); the homography is derived from them |
| `crop` | v6: `{ x, y, width, height }` of the program; absent = the whole program |
| `colour` | gain / gamma / black level |
| `pacingMaster` | opt-in pacing master (see below); at most one output |
| `display` | optional hint `{ label, left, top, width, height }` of where it was shown |

Test patterns and the outline are **not** saved: a grid must never come back on a projector
at show start.

- **v4 → v5** (`migrateV4ToV5`) adds `outputs: []`. A file from before v5 never said
  anything about outputs, so importing it **leaves the session's layout alone**; a v5 or v6
  file, even with `outputs: []`, replaces it (the file wins; the localStorage cache is
  rewritten to match).
- **v5 → v6** (`migrateV5ToV6`) only bumps the version: the new mapping fields are optional
  and their absence means what v5 showed.
- **Degrades per output, never blocks the load.** A bad corner, crop, colour, name or display is
  repaired to its default with a warning; an entry without a valid id, a duplicate id, an
  entry past the 8-output cap or a second pacing master is dropped / demoted with a warning;
  an `outputs` that is not an array, or missing, is "no outputs". Warnings show in the
  import result.
- **Loading never opens windows** (popups need a user gesture). The stage panel lists the
  saved outputs and **Reopen outputs** opens every `enabled` one, each on its saved display
  when the Window Management API lists it (label, then exact geometry). A display that is
  not found, or placement being unavailable, opens that one output on a plain window with a
  note; the others are unaffected. A window that is open when a project loads takes the
  file's calibration, and stays in the show even if the file did not name it.
- Code: `src/output/outputLayout.ts` (entry type, lenient sanitiser, display matching),
  `src/output/outputLayoutStore.ts` (session layout in the main bundle: project export /
  import use it without loading the stage chunk; write-through to the cache).

## Stage as pacing master (opt-in)

By default every output presents from the renderer's own frame loop, which follows the main
canvas. An output can opt in (**Pace the renderer from this output** in the panel; saved as
`pacingMaster`, at most one output) so the *stage window's* `requestAnimationFrame` drives
the loop instead: the projector's vsync, not the control window's.

- The stage sends a `tick` per rAF over the stage protocol; the controller relays it to the
  renderer (`pacingTick` command to the render worker, or the thread-local pacer for
  `?renderer=main`). Nothing else changes: same device, no readback.
- **Fallback is automatic.** The loop goes back to the main-canvas schedule when the stage
  closes (`stage-closed`, straight away) or stops ticking for more than 500 ms
  (`stalled`: hidden window, hung page). A stalled master takes the loop back again after
  five ticks within 100 ms, so a hiccup does not flap. The panel shows who is pacing and why
  it fell back (`Pacing status`).
- Ticks hop through the control window's main thread, which adds some jitter; a direct
  stage → worker `MessagePort` is the follow-up. Bursts closer than 4 ms are coalesced.
- Code: `src/output/framePacer.ts` (pure scheduler over an injected clock; `frame.ts`
  `scheduleFrame` asks it), `setPacingMaster` / `pacingTick` in `protocol.ts`.

## Output capture and warp goldens

`captureOutputFrame(id, { width?, height? })` (worker RPC, `StageController.captureOutput`)
re-runs the output's own pass **once**, off-screen, into an RGBA8 texture at the requested
size (up to 4096) and reads it back: the same pipeline, uniform and program texture, so it
shows what the projector shows (corner pin, trim, patterns) without touching the swapchain.
The reply is `{ ok: true, width, height, rgba }` (the buffer is transferred, not copied) or
`{ ok: false, error }`. On demand only; the frame loop never reads back.

Goldens: `src/output/homography.test.ts` pins the keystone matrix by hand and checks it
against an independent 8×8 solver; `tests/stage-output-b2.swiftshader.spec.ts` renders the
bars pattern through a known corner pin on a standalone device and compares it with a model
built from `homography.ts` (the unwarped model must *not* match, so the check can fail), and
repeats the comparison through the real renderer path (`captureOutputFrame`, both render
threads) plus a colour-trim check. Some software-WebGPU Chromium builds cannot `mapAsync` on
the renderer's presenting device at all (a plain `mapAsync` there fails with "A valid
external Instance reference no longer exists", also on a tree without this change); the
renderer-path checks then skip with that reason and the standalone golden still runs.

## Pieces

| File | Role |
|---|---|
| `src/output/homography.ts` | Square → quad projective map (Heckbert), inverse, convexity check |
| `src/output/outputConfig.ts` | `OutputConfig` (corners, test pattern, outline, colour), sanitiser, uniform packing |
| `public/shaders/_output/corner_pin.wgsl` | Present pass per output: inverse pin, manual bilinear (rgba32float is unfilterable), patterns in program space, colour, sRGB encode |
| `src/renderer/webgpu/outputs.ts` | `OutputPresenter`: one `GPUCanvasContext` per output on the renderer's device, one pipeline per swapchain format, cached bind group, dirty-only uniform writes |
| `src/renderer/WebGPURenderer.ts` | `attachOutput / detachOutput / setOutputConfig / setOutputSize / getOutputStatus`; frame hook `encodeOutputs` |
| `src/renderer/worker/protocol.ts` | `attachOutput` RPC (transfers the canvas), `detachOutput` / `setOutputConfig` / `setOutputSize` commands, `snapshot.outputs` |
| `src/output/stageProtocol.ts` | Control ↔ stage window messages and their parsers |
| `src/output/stagePage.ts` | The stage window (mounted by `index.tsx` for `?mode=stage`) |
| `src/output/framePacer.ts` | Opt-in pacing master: scheduler with 500 ms stall fallback (injected clock) |
| `src/output/outputLayout.ts`, `outputLayoutStore.ts` | Project-file layout entries, lenient sanitiser, session store |
| `src/output/stageController.ts` | Opens / places stages, attaches canvases, forwards edits, re-attaches after backend switches |
| `src/components/output/StageOutputPanel.tsx` | Calibration UI (lazy chunk `stage-outputs`) |

## Frame plan

The program is rendered once. After the main canvas present, `frame.ts` calls
`state.encodeOutputs(encoder)`: every attached output acquires its own swapchain texture
and runs one full-screen pass that reads `blitReadTex` (the texture the main blit reads).
It is in the frame's single encoder and single submit. Direct present (#1512) is off while
any output is attached (`directPresentBlocker` → `'outputs'`), because then the slot writes
the swapchain and `blitReadTex` is not the final picture.

Outputs are SDR sRGB, `alphaMode: 'opaque'`, in `navigator.gpu.getPreferredCanvasFormat()`.
The control window's Display P3 / HDR negotiation is unaffected.

## Lifecycle

- **Attach.** The stage sends `hello`; the controller answers `request-canvas`; the stage
  makes a fresh `<canvas>` at its device-pixel size, transfers it and sends `canvas`; the
  controller calls `attachOutput` on the current backend (worker: the canvas is
  transferred again, into the worker).
- **Backend switch / device-loss recovery.** A transferred canvas belongs to the thread it
  went to, and a recovered worker is a new thread. `RendererManager.onBackendReady` fires
  after every successful switch (after the session replay); the controller asks every open
  stage for a fresh canvas. The calibration lives in the control window, so it comes back
  unchanged.
- **Close.** The stage sends `bye` on `pagehide`; the controller also polls `win.closed`.
  Either detaches the output (unconfigure).

## Verified

- Unit: homography round-trips, uniform layout vs. the WGSL struct, naga validation of
  `corner_pin.wgsl`, presenter (passes per output, caching, detach, caps), worker protocol
  (attach RPC transfers the canvas, commands reach the renderer), controller (attach,
  resize, keys, bye, re-attach, popup blocked, foreign origin ignored), stage page.
- SwiftShader (`tests/stage-output.swiftshader.spec.ts`, `npm run test:engine2`, also
  under `PX_ISOLATED=1`): a real popup's canvas crosses windows, is configured on the
  render worker's device (and on the page's with `?renderer=main`) and presents every
  frame; calibration keys from the stage reach the renderer; closing the stage detaches
  it; after a simulated device loss the stage re-attaches to the new device with its
  calibration and one live device. Compositor screenshots of WebGPU canvases are blank on
  SwiftShader, so this checks the renderer's output status, not pixels.

## Not yet (follow-ups from the plan)

- **Renderer-path pixel goldens on a real GPU.** They are written (above) but skip on
  SwiftShader builds whose renderer device cannot map buffers.
- **Direct stage → worker pacing port.** Ticks currently hop through the control window.
- **Low-res control preview as an output**, mesh warp, edge blending, masks, slot →
  surface routing, live thumbnails in the calibration UI.
- **Window Management fullscreen from the control window** (`requestFullscreen({ screen })`
  needs a gesture in the stage); the stage is placed on the chosen display and F there
  makes it fullscreen.
- WebRTC / WHIP out (Part C), the audio worklet and beat clock (Part D) and the timeline
  (Part E) are separate slices.
