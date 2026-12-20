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
   **Alt** ×¼), **T** cycles test patterns (grid, crosshatch, bars, white, align), **O** toggles
   the outline, **M** switches to mesh points (below). **Identify** flashes the output's name on its stage.
4. Gain / gamma / black level trim each output. Calibrations (corners, crop, blend, mesh and
   trim) can be saved by name and loaded into any output.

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

## Edge blending

Where two projectors overlap, each ramps its light down across the shared strip so the two add
up to one. Per output (**Edge blend** in the panel):

| Setting | Meaning | Default |
|---|---|---|
| Left / Right / Top / Bottom | ramp width from that edge, as a fraction of the **surface** (0 = hard edge). The panel shows the same number as a fraction of the program | 0 |
| Curve | ramp shape, 1 (straight) to 4; `w(t) = ½(2t)^p` below the middle, mirrored above, so `w(t) + w(1 − t) = 1` for every value | 2 |
| Blend gamma | the projector's display gamma; the weight becomes `w^(2.2/γ)`. 2.2 keeps the sum exact | 2.2 |
| Black lift | signal level that matches one projector's black floor (below) | 0 |

The ramp is measured in surface UV (before the crop) and multiplies **linear** light, after the
gain and clamp and before the sRGB encode. Code: `src/output/edgeBlend.ts`; the shader does the
same arithmetic.

**Black-level compensation.** A projector's black is not dark, and in an overlap two blacks add,
so the strip shows as a grey band on a black picture. The black inside the strip cannot be
lowered; the rest is raised to match. Black lift adds light wherever fewer projectors overlap
than in this output's most overlapped spot: one floor's worth outside a single overlap, three in
the middle of a 2 × 2 array. It costs contrast, so use the smallest value that hides the band.

### Setting up two projectors

A wide picture across two projectors, side by side, sharing a quarter of the program:

1. Open two stage windows, one per projector (**Find displays**, or drag), and press **F** in each.
2. Crop: left output `X 0, W 0.625`; right output `X 0.375, W 0.625`. They share `0.25` of the
   program. In general, `crop width = (1 + overlap) / 2`. For undistorted shapes set `H` too (below).
3. Blend: left output **Right** `0.4`; right output **Left** `0.4` (`overlap ÷ crop width`). The
   panel should read `0.250 of the program` on both.
4. Select the **align** test pattern on both. Each shows the program grid, the shared strip in
   green, its crop edge in orange and the inner end of its ramp in cyan. Drag the corners (or
   the mesh) until the two grids lie on top of each other and each cyan line sits on the other
   output's orange one.
5. Select **white** on both. The strip should match the rest. Brighter or darker in the middle
   of the strip: adjust **Blend gamma** on both (brighter → lower, darker → higher).
6. Select **none** and show something black. Raise **Black lift** on both until the band
   disappears.
7. Save the project: crop and blend travel with the corner pins.

Each crop is stretched to fill its surface. To keep shapes undistorted, give the crop the
projector's aspect: `H = W × program aspect ÷ projector aspect` (program pixels, with `Y`
chosen to centre the band). Two 16:9 projectors sharing a quarter of the picture as above form a 2.84:1 wall, so
with a 16:9 program use `W 0.625, H 0.625` (and `Y 0.1875` on both).

### Limits

- **Matching outputs only.** The sum is uniform when the two ramps cover the same strip of
  wall, with the same curve, and the two pictures line up there. Misalignment shows as a
  doubled image, not as a brightness error.
- **Per-output colour breaks it.** A gain or gamma trim on one side of an overlap changes its
  share (gamma is applied to the encoded signal, after the ramp), and black level lifts the
  ramp's dark end. Trim with the blend set, then check the white pattern again.
- **Black floors add.** No shader can make the overlap darker than two projectors' black.
  Black lift only raises the rest, inside the surface; the area outside a corner-pinned surface
  stays black signal and keeps its single floor.
- **Projector gamma is one exponent.** A projector in a "dynamic" picture mode, with auto-iris
  or frame interpolation, will not blend evenly; turn those off.
- **Opposite ramps on one output must not cross** (left + right ≤ 1).
- Colour matching between two projectors (white point, primaries) is not handled.

## Warp mesh (curved surfaces)

For a surface four corners cannot describe (a cylinder, a dome section, a sagging screen), add a
**mesh** on top of the corner pin: 3×3 to 9×9 control points evenly spaced on the surface.

1. Set the corner pin first, so the four corners are right.
2. **Add mesh** in the panel (or press **M** in the stage window). Start with 3×3.
3. Drag the points in the panel, or stand at the projector: **M** toggles mesh editing, **Tab**
   steps through the points (**Shift+Tab** back), **arrows** move one (**Shift** ×10, **Alt**
   ×¼). A magenta dot shows the point being moved. **1–4** go back to the corners.
4. Need finer control? Raise **Columns** / **Rows**: the current shape is resampled onto the new
   grid (points are read off the curve, so going back down can lose detail).
5. **Flatten** zeroes the mesh; **Remove mesh** deletes it. Press **M** once more (or untick
   **Edit mesh points**) before the show, so the dot is gone. The dot is never saved.

Each point stores an **offset from where the corner pin puts it**, so an all-zero mesh is
exactly the corner-pinned picture, and moving a corner carries the mesh with it. Between points
the offsets follow a bicubic Catmull-Rom spline (piecewise Bezier patches that pass through the
points). The crop, the blend ramps and the test patterns all live in surface UV, so they bend
with the mesh.

**Why a vertex mesh and not a per-pixel inverse.** The pin has a closed-form inverse; a spline
on top of it does not. Inverting it in the fragment shader means a Newton solve per pixel per
projector per frame, which costs GPU time and can fail to converge on a strong bend. Instead the
CPU evaluates the warp forward on a grid of at least 64 × 64 cells, only when the config changes,
and the output draws those triangles. Vertices carry the homography's `w`, so the rasteriser
interpolates surface UV in perspective and a flat mesh matches the pin even under a strong
keystone. Across one small cell the spline is approximated by flat triangles. A flat mesh skips
all of this and uses the same full-screen pass as before. Code: `src/output/meshWarp.ts`,
`vs_mesh` / `fs_mesh` in the shader.

A mesh dragged over itself draws part of the picture twice; the panel says so.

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
| `blend` | v6: ramp widths, curve, blend gamma, black lift; absent = hard edges |
| `mesh` | v6: `{ cols, rows, offsets }`, offsets in output UV; absent = corner pin only |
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
- **Degrades per output, never blocks the load.** A bad corner, crop, blend, mesh, colour, name or display is
  repaired to its default with a warning (an unusable mesh grid is dropped); an entry without a valid id, a duplicate id, an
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
| `src/output/edgeBlend.ts` | Edge-blend ramps and black-level compensation (the maths the shader mirrors) |
| `src/output/meshGrid.ts`, `meshWarp.ts` | Warp mesh data and its repair (main bundle); spline, tessellation, fold check (lazy) |
| `src/output/outputConfig.ts` | `OutputConfig` (corners, crop, blend, mesh, colour, test pattern, outline), sanitiser, uniform packing |
| `public/shaders/_output/corner_pin.wgsl` | Present pass per output: inverse pin or warp mesh, crop, manual bilinear (rgba32float is unfilterable), patterns in program space, edge blend, colour, sRGB encode |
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

- Mapping (`tests/stage-output-mapping.swiftshader.spec.ts`): the product's `OutputPresenter` on
  a software device, against a model written in the spec. Crop, ramps, black lift and meshes
  (3×3, 6×4, 9×9) for image and generative input; two complementary outputs added in linear
  light match the uncropped program in the overlap within **2 levels of 255**, and do not with
  blending off; a flat mesh is byte-for-byte the corner pin. The same through the running app
  on both render threads. None of this has been checked on physical projectors.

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
- **Low-res control preview as an output**, several surfaces per output, masks, slot →
  surface routing, live thumbnails in the calibration UI.
- **Black-level compensation outside the pinned surface**, and colour matching between
  projectors.
- **Window Management fullscreen from the control window** (`requestFullscreen({ screen })`
  needs a gesture in the stage); the stage is placed on the chosen display and F there
  makes it fullscreen.
- WebRTC / WHIP out (Part C), the audio worklet and beat clock (Part D) and the timeline
  (Part E) are separate slices.
