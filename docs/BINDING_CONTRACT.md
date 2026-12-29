# Binding Contract — TypeScript + C++ WASM

Single source of truth for the Pixelocity compute bind group layout and device policy.

**Cross-references:**
- TypeScript layout: [`src/renderer/webgpu/pipeline.ts`](../src/renderer/webgpu/pipeline.ts) (`createComputeBindGroupLayout`)
- TypeScript resources: [`src/renderer/webgpu/resources.ts`](../src/renderer/webgpu/resources.ts) (`historyTex`, buffers)
- **Layout contract:** [`src/contracts/bind_group0.json`](../src/contracts/bind_group0.json) — TS builds its entries from it; C++ reads the generated [`wasm_renderer/bind_group0.h`](../wasm_renderer/bind_group0.h) (`npm run gen:bind-group0`; `verify:device-policy` fails when stale)
- C++ layout: [`wasm_renderer/pipeline.cpp`](../wasm_renderer/pipeline.cpp) (`CreateBindGroupLayout`)
- Device limits: [`src/contracts/webgpu_limits.json`](../src/contracts/webgpu_limits.json) ↔ [`src/renderer/webgpuDevicePolicy.ts`](../src/renderer/webgpuDevicePolicy.ts) ↔ [`wasm_renderer/device.cpp`](../wasm_renderer/device.cpp)
- Optional features: [`src/contracts/webgpu_optional_features.json`](../src/contracts/webgpu_optional_features.json) ↔ [`collectOptionalDeviceFeatures`](../src/renderer/webgpu/device.ts) ↔ `device.cpp` `requiredFeatures[3]`
- WASM exports: [`src/contracts/wasm_exports.json`](../src/contracts/wasm_exports.json) — export lists for build.sh, plus per-export signatures and suspension policy (`exports`) that generate [`wasm_renderer/wasm_exports.h`](../wasm_renderer/wasm_exports.h) and the typed bridge wrappers [`src/wasm/bridge/_generated.ts`](../src/wasm/bridge/_generated.ts) (`npm run gen:wasm-exports`; see [wasm_renderer/README.md](../wasm_renderer/README.md#export-contract-wasm_exportsjson--wasm_exportsh--bridge_generatedts))
- WGSL authoring: [`docs/agents/WGSL_BUILTINS_GENERATIVE.md`](agents/WGSL_BUILTINS_GENERATIVE.md)
- Shader **upgrades** (ideas, not hygiene): [`docs/SHADER_UPGRADE_BATCH.md`](SHADER_UPGRADE_BATCH.md)
- Uniforms layout: [`src/contracts/uniforms_layout.json`](../src/contracts/uniforms_layout.json) ↔ [`src/renderer/UniformBuffer.ts`](../src/renderer/UniformBuffer.ts) ↔ [`wasm_renderer/renderer.h`](../wasm_renderer/renderer.h)
- CI sync checks: `npm run verify:device-policy`, `npm run verify:uniforms`
- Colour of `readTexture` / `writeTexture`, encode, dither, upscale: [`docs/COLOR_PIPELINE.md`](COLOR_PIPELINE.md)
- Pre-FX analysis (not this bind group): [`docs/GPU_CHORES.md`](GPU_CHORES.md) — Tier 4b gpu-chores on the **same** `GPUDevice`
- Boot probe / hard-fail (WebGPU required, no WebGL fallback): [`docs/WEBGPU_BOOT_PROBE.md`](WEBGPU_BOOT_PROBE.md)

**One renderer `GPUDevice`:** the boot probe owns the sole `requestAdapter`/`requestDevice` for catalog rendering, gpu-chores, ShaderValidator, and ShaderScanner. Lazy depth (`@huggingface/transformers`) prefers WASM/CPU while that device is live — Transformers may still allocate internally when `device:'webgpu'` is selected.

**Device owner registry (#1395):** [`src/renderer/deviceRegistry.ts`](../src/renderer/deviceRegistry.ts) records which backend owns the live device. The page `WebGPURenderer` publishes the device it *ended up with* after setup — after any OOM retry, never the probe handoff it may have destroyed. The render-worker proxy publishes `{ device: null, thread: 'worker' }`. The owner clears the entry on device loss, worker crash and teardown, and only the current owner can clear it. Every publish and clear bumps `generation`. Consumers read or subscribe and never cache a device across a generation change:
- `RendererManager.getDevice()` / `isGpuDeviceActive()`
- `shaderCompileService` (ShaderScanner resolves it per shader and retries once when the generation changed mid-compile)
- depth estimation (through `isGpuDeviceActive()`, which also stays true while a lost device is being rebuilt)

The standalone `?validator` page has no renderer, so its probe device stays local to the run and is destroyed afterwards. `getDiagnostics().liveGpuDevices` counts every device the boot probe created whose `lost` has not settled, on the page plus in the current render worker. It is 1 while rendering, including after a recovery.

## Naming

| Term | Meaning |
|------|---------|
| **Core contract** | Bindings **0–12** (13 WGSL declarations) — required by all shaders |
| **Extension** | Binding **13** (`historyTexture` 2d-array) — opt-in temporal shaders (~11 shaders) |
| **Layout size** | **14** bind-group entries (0–13); `maxBindingsPerBindGroup` must be **≥ 14** |

## Bind group layout (group 0)

Sample types (from `bind_group0.json`, identical in TS and C++):

- Colour bindings 1 / 9 / 13 are `float` for `rgba16float`, and for `rgba32float` only with
  `float32-filterable`; otherwise `unfilterable-float`. The format policy therefore prefers
  `rgba16float` on devices without the feature (most shaders sample `readTexture` with `u_sampler`).
- Depth binding 4 (`r32float`) is **always** `unfilterable-float`: sample it with the
  non-filtering sampler (binding 5) or `textureLoad`, never `u_sampler`. `verify:naga-wasm`
  blocks the pairing (naga-reflect check, resolved by binding number).

| Binding | WGSL name | Type | Access |
|---------|-----------|------|--------|
| 0 | `readSampler` | sampler | filtering |
| 1 | `readTexture` | texture_2d\<f32\> | sample |
| 2 | `writeTexture` | texture_storage rgba32float (ultra) / rgba16float (balanced+) | write |
| 3 | `uniforms` | uniform `Uniforms` | read |
| 4 | `readDepthTexture` | texture_2d\<f32\> | sample |
| 5 | `nearestSampler` | sampler | non-filtering |
| 6 | `writeDepthTexture` | texture_storage r32float | write |
| 7 | `dataTextureA` | texture_storage rgba32float (ultra) / rgba16float (balanced+) | write (primary feedback state) |
| 8 | `dataTextureB` | texture_storage rgba32float (ultra) / rgba16float (balanced+) | write (secondary / detail) |
| 9 | `dataTextureC` | texture_2d\<f32\> | sample (previous frame) |

### Feedback copy order (host)

After each chained slot (and after parallel slots as a group), when any enabled shader
samples `dataTextureC`, the host copies storage → sample:

1. **`dataB → dataC`** (if the slot wrote B)
2. **`dataA → dataC`** (if the slot wrote A) — **last**, so A wins when both are written

Shaders that store sim state in A and aux/debug in B therefore read correct state next frame.
Do **not** reverse this order. (Audit 2026-07-21: prior A-then-B order clobbered BZ / liquid-touch / acid-lissajous.)
| 10 | `extraBuffer` | storage array\<f32\> | read_write |
| 11 | `comparisonSampler` | sampler_comparison | compare |
| 12 | `plasmaBuffer` | storage read-only | read |
| 13 | `historyTexture` | texture_2d_array\<f32\> | sample (**opt-in**) |

## Uniforms struct (binding 3)

**Authoritative.** Engine truth lives in [`src/contracts/uniforms_layout.json`](../src/contracts/uniforms_layout.json), mirrored by
[`src/renderer/UniformBuffer.ts`](../src/renderer/UniformBuffer.ts) (`UNIFORM_OFFSETS`) + [`src/renderer/webgpu/frame.ts`](../src/renderer/webgpu/frame.ts) (`writeUniforms`)
and [`wasm_renderer/renderer.h`](../wasm_renderer/renderer.h) + [`wasm_renderer/frame.cpp`](../wasm_renderer/frame.cpp) (`UpdateUniformBuffer`).
Drift is a CI failure: `npm run verify:uniforms`.

```wgsl
struct Uniforms {
  config: vec4<f32>,       // .x = time (seconds), .y = rippleCount (0-50 active ripples), .zw = resolution (width, height)
  zoom_config: vec4<f32>,  // .x = time, .yz = mouse_uv (0-1 canvas: y=0 top), .w = mouse_down (>0.5 = pressed)
  zoom_params: vec4<f32>,  // .xyzw = user params p1..p4 (mapped from UI sliders)
  ripples: array<vec4<f32>, 50>,  // .xy = ripple uv, .z = startTime (seconds), .w = padding (0)
};
```

Total size **848 bytes** (212 floats) — matches `UNIFORM_BUFFER_LAYOUT.TOTAL_SIZE` and `maxUniformBufferBindingSize`.

| Field | Byte offset | Meaning | Range / units |
|-------|-------------|---------|---------------|
| `config.x` | 0 | **time** | Seconds since renderer start; monotonic, never resets |
| `config.y` | 4 | **rippleCount** | Number of active ripples, `0..50` as f32 |
| `config.z` | 8 | **resolutionWidth** | Render-target width in pixels (post scaling) |
| `config.w` | 12 | **resolutionHeight** | Render-target height in pixels (post scaling) |
| `zoom_config.x` | 16 | **time** | Same value as `config.x` |
| `zoom_config.y` | 20 | **mouseX** | Canvas UV `0..1`, 0 = left |
| `zoom_config.z` | 24 | **mouseY** | Canvas UV `0..1`, **0 = top** |
| `zoom_config.w` | 28 | **mouseDown** | `1.0` pressed / `0.0` released — test with `> 0.5` |
| `zoom_params.x` | 32 | **p1** | User slider 1 (range per shader JSON `controls`) |
| `zoom_params.y` | 36 | **p2** | User slider 2 |
| `zoom_params.z` | 40 | **p3** | User slider 3 |
| `zoom_params.w` | 44 | **p4** | User slider 4 |
| `ripples[i].x` | 48 + 16·i | ripple UV x | `0..1` |
| `ripples[i].y` | 52 + 16·i | ripple UV y | `0..1`, 0 = top |
| `ripples[i].z` | 56 + 16·i | **startTime** | Seconds, same clock as `config.x` — `age = u.config.x - r.z` |
| `ripples[i].w` | 60 + 16·i | **padding** | Always `0.0` — reserved, *not* a strength value |

### Do-not-reintroduce list

- **`config.y` is `rippleCount`, not delta time.** No per-frame `dt` is uploaded on either backend; drive
  motion from absolute `config.x`. Guard ripple loops with `min(u32(u.config.y), 50u)`.
- **`config.y/z/w` is not audio.** Audio comes from `plasmaBuffer[0].xyz` (bass/mids/treble) and the FFT bins
  in `extraBuffer[5..132]`. Reading audio out of `config` is the recurring dead-audio bug (batches 15–19).
- **`config.y` is not a click count.** Legacy briefs called it `MouseClickCount` / `Generic1`; those were
  already wrong when written. Use `zoom_config.w` for mouse-down state.
- **Mouse Y is top-down** (fixed 2026-07-19): the engine uploads it unflipped, and an effect on image input
  uses it as is. A `gen-*` shader does need the flip to storage space; see
  [Pointer and ripple orientation](#pointer-and-ripple-orientation).
- **Ripple slots past `rippleCount` are fully zeroed** — a zero `startTime` means "empty", not "created at t=0".

## Pointer and ripple orientation

**This is the one rule.** Other docs link here instead of restating it. If you change it, change it here.

**What the shader receives.** `u.zoom_config.yz` (pointer) and `u.ripples[i].xy` (clicks) are canvas uv,
`0..1`, **y = 0 at the top of the screen**, in every input mode and every pass. The engine applies no flip
(`src/components/WebGPUCanvas.tsx` → `UniformBuffer.setZoomConfig`).

**Where storage row 0 is shown.** The present pass is chosen by the input source
(`src/renderer/webgpu/present.ts` `selectPresentPipeline`, blits in `src/renderer/ShaderTemplates.ts`):

| Input source | Present blit | Storage row 0 on screen | The pixel under the pointer, in storage uv |
|---|---|---|---|
| Image, video, webcam, live | `BLIT_WGSL` (flips) | top | `u.zoom_config.yz` as it is |
| Generative | `GENERATIVE_BLIT_WGSL` (no flip) | **bottom** | `(x, 1 - y)` |

What the same passes do to the colour is in [`COLOR_PIPELINE.md`](COLOR_PIPELINE.md).

**So:**

1. **`gen-*` shaders** (the generator stage, `docs/GENERATIVE_SOURCE.md`) take pointer and click positions from
   [`_gen_pointer.wgsl`](../public/shaders/_gen_pointer.wgsl): `genPointerUv()` and `genRippleUv(i)` return storage
   uv, to compare with `uv = (vec2<f32>(pixel) + 0.5) / resolution`. Comparing the raw `u.zoom_config.yz` or
   `u.ripples[i].xy` with storage uv reacts at the vertically mirrored spot. That is the bug fixed by hand in
   2df6f0da, 314b6399, 3a45ac00 and #1904.
   The library is bundled into the app (`scripts/generate_shader_libs.py` `BUNDLED_HAND_WRITTEN`), so the include
   resolves on every host. A file that already writes the flip by hand (`vec2<f32>(m.x, 1.0 - m.y)` for
   `m = u.zoom_config.yz`) is right too; move it to the helpers when the file is next touched.
2. A shader that builds its own screen-space or y-up coordinates (for example `scr = vec2(uv.x, 1.0 - uv.y)`)
   converts the pointer into the same space once. Flip either the pixel or the pointer, never both.
3. **Image-input effects** use `u.zoom_config.yz` and `u.ripples[i].xy` as they are. Do not add a flip.
4. "Up" in a `gen-*` file is high row numbers: gravity, rising smoke and a horizon follow the same table.

**Known gaps, not covered by this rule yet:**

- An image effect in a slot **after a generator** (Generative input with slots filled) is presented by the
  generative blit too, so its raw pointer is mirrored there. Fixing that needs the engine to flip pointer and
  ripple y for every pass while the input source is generative; that change would then make `genFlipY` the
  identity and migrate the hand-written flips in the same commit.
- The frozen WASM backend has no generator stage and was not checked for orientation.

**Checking a shader.** `node scripts/pointer-orientation-probe.mjs <id>` renders it with the pointer near the top
and near the bottom and reports `correct`, `mirrored`, `no local response` or `inconclusive`, for the pointer and
for one click. `--calibrate` re-checks the probe against the known fixes. A `mirrored` verdict on a file that
already has flip-like lines needs a code read before anyone changes it: a pointer that scatters things can push
the change to the far side.

## extraBuffer packing (binding 10)

| Index | Field |
|-------|-------|
| 0 | bass (0–1) |
| 1 | mid (0–1) |
| 2 | treble (0–1) |
| 3 | reserved |
| 4 | **historyHead** — ring write pointer (u32 as f32); written only when history ring is active |
| 5..132 | FFT bins (128), normalized 0–1 |

## History ring (binding 13)

- **Depth:** 8 layers (`HISTORY_DEPTH`) is the **maximum**. Runtime may allocate 8, 4, or 1 after a `historyTex` VRAM probe (#1204). Bind-group `arrayLayerCount` must match the allocated texture. At 1 layer the ring copy is skipped (fail-soft graph history).
- **VRAM:** Default working size is **1024**. 2048² × 8 × rgba32float is ~512 MiB — Pascal/Chrome D3D12 often OOMs, so 2048 is an upgrade only after a discrete + `maxBufferSize >= 1 GiB` + non-Pascal gate and a full-pool allocate. The device requests the adapter's `maxBufferSize` (`bufferSizeLimits`), and discrete / Pascal come from `adapter.info` — see [FORMAT_TIERS.md](./FORMAT_TIERS.md#what-the-2048-gate-reads-1395). On `GPUOutOfMemoryError` stay at 1024 and **do not retry 2048** this tab. JS→WASM must `device.destroy()` and **await** `device.lost` before the next `requestDevice`.
- **Catalog metadata:** `requiresHistoryRing: true` in shader JSON for temporal effects
- **CPU:** `historyHead` written to `extraBuffer[4]` when any enabled shader uses binding 13
- **GPU:** after each frame, copy presented color into `historyTexture[historyHead]`, then `historyHead = (historyHead + 1) % 8`
- Shaders that sample `@binding(13) var historyTexture` must declare the binding; others omit it
- Copy is gated by static analysis (`analyzeShaderBindings` in `src/wasm/bridge/wgslAnalysis.ts`, shared by both backends; WASM receives it as `loadShader` usageBits from `bind_group0.json` `shaderUsageFlags`) — skipped when no shader references binding 13

## Sim ring (opt-in `@group(1)`, TS renderer only)

Group 0 is at the contract ceiling (bindings 0–13, 2 storage buffers, 4 storage textures), so indexable agents (particles, walkers, photons) live in an opt-in second bind group. Source of truth: [`src/contracts/bind_group1.json`](../src/contracts/bind_group1.json); TS: `src/renderer/webgpu/simRing.ts`.

| Binding | Name | Type |
|--------:|------|------|
| 0 | `simState` | `var<storage, read_write> simState: array<vec4<f32>>` |
| 1 | `simIndex` | `var<storage, read> simIndex: array<u32>` — snapshot of simState (4 words / element, `bitcast<vec4<f32>>` to read) |
| 2 | `simParams` | `var<uniform> simParams: SimParams` — `{ stateCount, indexCount, frame, truncated }`, all `u32` |

- **Opt-in:** a shader that never writes `@group(1)` compiles against the single-layout pipeline exactly as before. Declaring any group-1 binding selects the `[group0, group1]` layout; a shader may declare a subset (e.g. only `simParams`).
- **Barrier:** a graph node that reads `simIndex` after a `simState` write (or first in the frame) gets `copyBufferToBuffer(simState → simIndex)` — the buffer twin of `dataA → dataC`. `simIndex` is never a write role.
- **Dispatch:** graph nodes take `"dispatch": "pixels"` (default) or `"simState"` (`ceil(stateCount / 64) × 1 × 1`, `@workgroup_size(64, 1, 1)`).
- **Limits:** group-1 pipelines need `maxStorageBuffersPerShaderStage ≥ 4`, `maxUniformBuffersPerShaderStage ≥ 2`, `maxBindGroups ≥ 2` — all within the WebGPU base limits (8 / 12 / 4). They are checked against `device.limits` when the first group-1 pipeline compiles and are **never** added to catalog-wide `requiredLimits`.
- **VRAM / OOM:** default 65536 elements (1 MiB state + 1 MiB snapshot). OOM ladder `65536 → 32768 → 16384 → 4096`; each failed rung writes the next rung to sessionStorage `px_simring_oom_cap`, same discipline as `px_history_oom_cap`. `simParams.truncated = 1` when the ladder stepped down. `simParams.frame` restarts at 0 when a slot switches to a sim shader, so shaders seed on `frame == 0u`.
- **Catalog metadata:** `"simRing": { "stateCount": N }` in shader JSON; at least one graph node must `dispatch` over `simState` (checked by `verify:device-policy`).
- **WASM:** feature freeze — `pipeline.cpp` keeps `bindGroupLayoutCount = 1` and `src/wasm/bridge/shader.ts` refuses group-1 WGSL before `LoadShader` (logged skip).
- **Never** park persistent agents in `extraBuffer[0..]` or steal group-0 bindings.

Flagships: `dla-crystals` (`dla-walkers` over simState → `dla-render` over pixels) and `physarum-agents` (diffuse over pixels → agents over simState → render; the agents' deposit writes the same value per texel, so its last-writer race has one outcome).

### Spatial hash (`simHash`, optional binding 3)

Agents that have to find *other agents* (flocking, photon binning) cannot scan 65,536 `vec4`s per invocation, and a texture grid is the wrong structure for them. `bind_group1.json` v2 adds one optional binding, off unless the shader definition asks (`"simRing": { "stateCount": 65536, "spatialHash": true }`):

| Binding | Name | Type |
|--------:|------|------|
| 3 | `simHash` | `var<storage, read_write> simHash: array<atomic<u32>>` — `HASH_CELLS` (16384) cell heads, then one `next` link per agent |

- **Layout:** shaders that declare binding 3 get a second group-1 layout (4 bindings). Every other group-1 shader keeps today's three, and a ring that nobody asked a hash of (DLA) never allocates it. `simParams` stays 16 bytes: the grid width is the contract constant `HASH_GRID = 128`, not a field.
- **Grid:** fixed 128 × 128 cells over the working-size domain (`u.config.zw`, the pixel space DLA already uses). `cell = floor(xy / resolution * 128)`, id `= cy * 128 + cx`. An empty head is `0xFFFFFFFFu`. An agent is hashed iff its `simState.xy` is finite and inside `[0, resolution)`: **park dead agents at `xy < 0`**.
- **Build:** the planner (not the author) inserts it, only when some graph node reads the `simHash` role: a `copyBufferToBuffer` of a pre-filled `0xFFFFFFFF` buffer over the heads (`clearBuffer` can only zero-fill), then one `@workgroup_size(64)` scatter, `next[i] = atomicExchange(head[cell], i)`. It runs once per frame before the first reader and again only after a later `simState` write makes the chain stale. The scatter is a compute pass: it counts toward `maxPassesPerFrame`, the frame pass budget and the timestamp profile.
- **Reading:** `simIndex` is the snapshot of `simState` (the existing barrier); the hash is not a copy. Read neighbour positions from `simIndex` and walk a cell by following `next` from its head, **with a hard visit cap** (8 or 16) so a crowded cell cannot hang the frame. `public/shaders/_sim_hash.wgsl` carries the constants and `hashCell` / `hashCellId` / `hashWrap` / `hashCellSize`; `verify:device-policy` keeps them equal to the contract.

```wgsl
#include "_prelude.wgsl"
#include "_sim_hash.wgsl"
// ... SimParams, then the four @group(1) declarations (see the header of _sim_hash.wgsl)

let cell = hashCell(pos, res);
for (var dy = -1; dy <= 1; dy = dy + 1) {
  for (var dx = -1; dx <= 1; dx = dx + 1) {
    var j = atomicLoad(&simHash[hashCellId(hashWrap(cell + vec2<i32>(dx, dy)))]);
    for (var k = 0u; k < 8u && j != HASH_EMPTY; k = k + 1u) {
      let q = bitcast<vec4<f32>>(vec4<u32>(simIndex[j * 4u], simIndex[j * 4u + 1u], simIndex[j * 4u + 2u], simIndex[j * 4u + 3u]));
      // ... q.xy is the neighbour's position ...
      j = atomicLoad(&simHash[HASH_NEXT + j]);
    }
  }
}
```

- **Limits:** a hash shader sees the two group-0 storage buffers plus `simState`, `simIndex` and `simHash` = 5, under the WebGPU base limit of 8. `spatialHash.group1RequiredLimits` in the contract carries it; it is checked against `device.limits` when the first hash pipeline compiles. `MINIMUM_COMPUTE_LIMITS` and the catalog-wide device request are untouched.
- **OOM:** the hash is part of each ladder rung (heads fixed, links scale with `stateCount`), so a step-down rebuilds it at the smaller count. There is no separate ladder.
- **Gates:** a definition that sets `spatialHash` must have a graph node that reads `simHash` in an entry that declares binding 3, and a graph that reads or declares it without the flag fails `npm run verify:device-policy`.
- **WASM:** unchanged. The bridge refuses `@group(1)` WGSL before `LoadShader`; `pipeline.cpp` is not touched.

Flagships: `murmuration` (steering through the hash), `photon-bins` (wavelength-binned photons gathered per pixel) and `sph-fluid` (SPH neighbour sums with stride-2 records).

#### Stride-2 records and the parked sentinel

An agent that needs more than one `vec4` can own consecutive elements, as long as only one of them is ever hashed. `sph-fluid` (stride 2) is the reference:

| Element | Contents | Hashed? |
|--------:|----------|---------|
| `2p` | `(pos.xy px, vel.xy px / frame)` | yes: a live agent |
| `2p + 1` | `(-1, -1, density, vorticity)` | no: parked |

- The `(-1, -1)` sentinel *is* the existing alive rule (`xy` outside `[0, resolution)`), so the scatter skips aux records with no contract change and no `simParams` field. Write **both** components negative, every time: a reader or tool that checks only one axis still sees a parked record.
- A hash neighbour `j` is therefore always an even element; its aux record is `j + 1` (read it from `simIndex` like the position).
- `stateCount` counts elements, so a 65,536-element ring holds 32,768 stride-2 agents, and each OOM rung halves that. Dispatch over `simState` and return early for `gid.x >= stateCount / 2` (agent `p` = `gid.x`).
- A pass that writes only aux records moves no hashed position, so its graph node may set `keepsHash` ([`MULTIPASS_GRAPH.md`](MULTIPASS_GRAPH.md#sim-roles-and-the-spatial-hash)): the planner then reuses the hash for the next reader and only refreshes the `simIndex` snapshot. Frame 0 is the exception, because the seed moves every agent: the reader after a seeding `keepsHash` pass must skip `simParams.frame == 0u` (the hash is rebuilt next frame).
- Document the layout in the definition's `simRing.packing`.

## Audio output (opt-in `@group(2)`, TS renderer only)

A shader can make sound by adding a second compute entry point, `audio_main`, next to its visual `main`. Source of truth: [`src/contracts/bind_group2.json`](../src/contracts/bind_group2.json); TS: `src/renderer/webgpu/audioOutBuild.ts` (layouts, limits) and `audioOutWgsl.ts` (WGSL rules, shared with `verify:device-policy`).

> **Status:** the contract (#1946), the compute pass (#1947), the channel to the audio thread (#1948) and the player (#1949, all below) are in place. Sound is off until the user turns on **Shader sound** in the sidebar's Output group, which appears while a slot holds an `audioOutput` shader. Only slots make sound: a sound shader used as the Generative *source* is silent.

| Binding | Name | Type |
|--------:|------|------|
| 0 | `audioOut` | `var<storage, read_write> audioOut: array<vec2<f32>>`: one block of stereo samples, nominally -1..1 |
| 1 | `audioState` | `var<storage, read_write> audioState: array<vec4<f32>>`: state for the next block (4096 elements) |
| 2 | `audioStatePrev` | `var<storage, read> audioStatePrev: array<vec4<f32>>`: snapshot of `audioState` from before this block |
| 3 | `audioParams` | `var<uniform> audioParams: AudioParams`: `{ sampleRate, blockFrames, startFrame, reset }`, all `u32` |

```wgsl
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let step = 440.0 / f32(audioParams.sampleRate);
  let phase = audioStatePrev[0].x;
  audioOut[gid.x] = vec2<f32>(0.2 * sin(6.2831853 * fract(phase + step * f32(gid.x))));
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(fract(phase + step * f32(audioParams.blockFrames)), 0.0, 0.0, 0.0);
  }
}
```

**Writing one? Start with [`AUDIO_OUT.md`](AUDIO_OUT.md)**; this section is the reference behind it. The catalog's smallest example is [`oscilloscope-tone.wgsl`](../public/shaders/oscilloscope-tone.wgsl), and the renderer's own test fixture is [`scripts/fixtures/audio_out/tone.wgsl`](../scripts/fixtures/audio_out/tone.wgsl).

- **Opt-in:** set `"audioOutput": true` in the definition and include `_audio_out.wgsl`. `verify:device-policy` fails when the flag and the WGSL disagree, in either direction. `audioReactive` is unrelated: it is about audio *input*.
- **`main` is unchanged.** It compiles on the usual layout, so it must not touch the group-2 bindings, directly or through a helper.
- **State:** samples of a block run in parallel. Read `audioStatePrev`, write `audioState`, and write each element from one invocation only. Elements nobody writes keep their value. On the first block (`reset == 1`) everything is zero.
- **Never compute a phase from time in seconds.** `sin(TAU * freq * seconds)` in `f32` drifts out of tune and turns noisy within minutes, and `f32(startFrame)` has the same problem. Carry a wrapped 0..1 phase in state, as above.
- **Recursive filters** need the previous sample, so use `@workgroup_size(1, 1, 1)` and loop over `blockFrames` in one invocation. No other workgroup size is allowed.
- **Group 0** is bound as for `main`, so the pass can read the image, sliders and audio input. It must not `textureStore` or write `extraBuffer`.
- **Group 1** is the base sim ring when the shader declares one, otherwise an empty layout. `simHash` is not available.
- **Limits:** 5 storage buffers, or 7 with the sim ring, under the base limit of 8. Checked when the first audio pipeline is built; **never** added to catalog-wide `requiredLimits`.
- **WASM:** refused before `LoadShader`, like `@group(1)`.

### How blocks are scheduled (#1947)

`AudioOut` (`src/renderer/webgpu/audioOutPass.ts`, its own chunk) runs `audio_main`. It is idle, with no buffers, timer or GPU work, until a consumer is attached (`WebGPURenderer.setAudioOutConsumer`) **and** a slot holds a sound shader. The compiled `audio_main` pipeline is cached with the visual one; if it fails to compile, the picture still runs and the error is reported.

- **Lead, not frames.** Every 10 ms `AudioBlockScheduler` (`audioOutScheduler.ts`) compares the next block with the consumer's played position and generates 512-frame blocks until the lead is 80 ms, at most 4 per tick. These are starting values, not yet tuned on real hardware.
- **`startFrame`** only moves forward, by whole blocks. Blocks are contiguous unless playback overtakes generation; then the scheduler skips to half a lead ahead of playback instead of working through the backlog.
- **Own submits.** Each block is its own `queue.submit`, the one exception to one submit per frame, so a late frame does not hold sound back on the CPU side. On the GPU a block still waits behind work already queued: the lead has to cover the longest normal frame. `getAudioOutStatus()` reports `maxGpuLatencyMs`, `minLeadMs` and `stalls` for measuring that. While sound plays, `submitsLastFrame` counts the blocks too.
- **Voices.** Each slot has its own `audioState` and its own copy of `Uniforms` with that slot's (modulated) `zoom_params`; the rest of `Uniforms` is the last frame's. A new shader in a slot is a new voice: zeroed state and `reset = 1`.
- **Mix.** Voices are summed with the slot's layer opacity as gain (1 on a `replace` layer, where opacity does nothing), ramped over each block. Swaps fade over 30 ms, or along the picture's curve while a cue crossfade runs. A colour-format change or losing the sim ring cuts the voice without a fade, because its bind groups no longer exist. NaN and infinity become 0 in the mix; clamping is left to the consumer.
- **Hidden tabs.** Measured in Chromium: a worker timer keeps its 10 ms rate in a hidden tab, so the default render worker keeps generating (with the last frame's uniforms). On the page (`?renderer=main`) the timer drops to 1 Hz; after two late ticks in a row the scheduler stops generating, and the sound runs out once instead of stuttering. Over a `port` channel the player's messages also drive the scheduler (`pumpAudioOut()`); shared memory sends none.
- **Timing panel.** Kind `audio`, one entry per slot, GPU ms **per block** rather than per frame.

### In an offline export (#1952)

`OfflineAudioOut` (`src/renderer/webgpu/offlineAudioOut.ts`) runs the same voices, fades and mix without a timer or a lead: `renderAudioAt` asks for the samples of one video frame, generated as full blocks and one shorter rest, and waits for the readback. Fades run on the job's stepped clock, so a render does not depend on how long it took. `audio_main` sees the frame's time and sliders, the previous frame's audio input and the textures the previous frame left.

### From the GPU to the audio thread (#1948)

`RendererManager.setAudioOutSink({ sampleRate, connect })` starts the stream; `null` stops it. The renderer creates a channel and keeps one end; `connect(end)` receives the other, to post into the AudioWorklet, where `createAudioChannelReader(end)` (`src/renderer/audioChannel/transports.ts`) reads it. `connect` is called again with a new channel for every rebuilt backend.

| | `sab` | `port` |
|---|---|---|
| When | page and renderer thread are cross-origin isolated | otherwise (Safari, hosts without the headers) |
| Samples | `ring.ts`: interleaved stereo `f32` ring in a `SharedArrayBuffer`, 32,768 frames | `port.ts`: one transferred `ArrayBuffer` per block over a `MessagePort`, sent back for reuse |
| Demand signal | the ring's read cursor | the played position in each returned message |

- **Readback.** `AudioReadback` (`src/renderer/webgpu/audioReadback.ts`) copies each block into one of 16 `MAP_READ` staging buffers and maps it without anyone waiting. When all are in use the block is generated on a later tick (`deferred`). Maps may resolve in any order; blocks are delivered in `startFrame` order. A failed map is played as silence (`droppedBlocks`), so stream position and `startFrame` never diverge.
- **The page's thread carries no samples**, except with `?renderer=main`, where it is the renderer's thread.
- **Clean samples.** NaN and infinity become 0. Values up to ±8 (more than six full-scale slots summed) are clamped to ±1; anything larger is garbage and becomes 0, because clamping it would make full-scale noise. `replacedSamples` counts all of them.
- **Running dry.** The reader pads with silence and playback position stands still, so the stream resumes where it stopped. Each gap counts as one underrun, unless the stream had ended (last sound shader gone, stopped, device lost). Ramping in and out is the player's job (below).
- **Device loss or worker crash.** The player drains what it has and falls silent. The recovered renderer's channel starts a new stream at frame 0.
- **Diagnostics.** `getDiagnostics().webgpu.audioOut`: `leadMs` counts everything generated but not played, `transport.bufferedMs` only what has reached the player; `transport` also has `channel`, `sampleRate`, `underruns`, `droppedBlocks` and `replacedSamples`.

### Playing it (#1949)

`src/services/shaderSound/` is the player; `useShaderSound` (hook) and `ShaderSoundPanel` are its controls. Chain: `worklet → volume → limiter → trim → destination`, on the shared context of `src/services/audioGraph.ts`, with a tap before the volume that feeds the [audio bus](#the-audio-bus-1950).

- **Worklet.** `shaderSound.worklet.ts` is imported as `?worker&url`, so Vite bundles it into one file of its own whose URL is relative to the importing chunk (dev, build, any base path). `StreamPlayer` (`streamPlayer.ts`) holds the logic.
- **No clicks.** It starts reading once 60 ms are buffered and fades in over 10 ms. When it runs dry it ramps the last sample to zero over 5 ms, then waits for 60 ms again; no block is ever repeated. Switching off fades 20 ms of real samples first. What is left of a stream that ended is dropped if it is shorter than those 60 ms.
- **Limiter.** A `DynamicsCompressorNode` at -3 dB, 20:1. Its built-in make-up gain is undone by the trim, so quiet sound is unchanged and no peak exceeds full scale.
- **Sample rate** is always the context's own; the renderer gets it through the sink. If it changes with the output device, the stream restarts at the new rate.
- **Suspended or lost device.** The player resumes the context itself, or on the next click if the browser insists. A context that stays dead after a device change is replaced (the audio bus moves along), unless the source video plays through it.
- **On is never remembered** and nothing but the switch sets it: no shader, share link, attract mode or Auto-DJ starts sound. The volume is stored. Once on, it stays on across shader changes. `isMuted` is the source video and unrelated.
- **Catalog.** The storage API keeps tags but no flags, so `sync_shaders_to_storage.py` adds the tag `audio-output` and the app accepts either.
- **No `AudioWorklet`** (old browser, or a page that is not https): the panel says so; there is no fallback.
- **Tests.** `tests/shader-sound.swiftshader.spec.ts` measures pitch, level and steps at the destination at 44.1 and 48 kHz. Dropouts need a real GPU: watch `transport.underruns` in the diagnostics.

### The audio bus (#1950)

`src/services/audioGraph.ts` holds the page's only `AudioContext` and one bus on it. `plasmaBuffer[0].xyz`, `extraBuffer[0..2]` and `extraBuffer[5..132]` are the bus's analysis, so an audio-reactive shader follows shader sound, the microphone or the video without knowing which.

```
shader sound (before its volume) ─ gain ─┐
microphone ─────────────────────── gain ─┼─ taps
source video ─┬─────────────────── gain ─┘
              └─ mute ─ speakers
```

- **Taps.** `openAudioTap(kind)` gives its owner an analyser of its own, and `setSources()` what it listens to. `'spectrum'` is FFT 256 with the default smoothing (0.8) and range (-100..-30 dB), for the shaders. `'beat'` is a 120 Hz low-pass, FFT 1024 and smoothing 0.6, for Auto-DJ. Stereo is mixed to mono, so opposite channels cancel.
- **Shaders and sliders are separate.** `useAudioReactiveParams` feeds the buffers while any source is live. "Audio-Reactive" (key A) only adds the slider movement. When the last source goes, the buffers are set to 0 once.
- **What drives the visuals** (`useAudioSources`, "Audio Input" panel). Shader sound is ticked by default and counts while it is switched on. The microphone and the video count when ticked. Nothing is stored, so loading a page never asks for the microphone.
- **Microphone.** Open only while a tap listens to it. "Audio-Reactive" with nothing else to listen to uses it, as before; shader sound then takes over while it plays, because the microphone would hear the speakers. Ticking the microphone unticks shader sound. Tick shader sound again to use both; the panel then warns about the speakers.
- **Source video.** `createMediaElementSource` takes an element off the speakers for good and works once per element, so the bus does it on first use, connects it back to the speakers and keeps the route. It waits for a running context, because a suspended one stops the video. A muted element is silent in the graph too, so once routed, "Mute Audio" acts on the speaker branch: a muted video still drives the visuals.
- **Bins.** Bin *k* is centred on *k* · sampleRate / 256 (187.5 Hz apart at 48 kHz). Bass is the mean of bins 0–11, mid 12–63, treble 64–127, so a single tone moves its band only a little: 0.25 for a loud 750 Hz sine, about 0.05 at 6 or 15 kHz.
- **A shader that hears itself.** `audio_main` may read these buffers. What it reads is its own sound about 100 ms ago: the 80 ms lead plus the delay below. Every value is within 0..1 whatever the gain, so a loop cannot run away, and the dB scale damps it: a level that follows the bass settles, either way round. A threshold ("loud → stop") makes it pulse. A shader whose level is only a multiple of its input never starts. Untick shader sound in "Audio Input" to break the loop. Tests: `audioFeedback.test.ts`, and the browser test below.

**Delay**, from sound entering the bus to the values reaching the renderer (Chromium 60 fps page, headless Linux, 25 onsets, three runs): **median 10–12 ms, maximum 19–22 ms**. It is the wait for the next page frame plus the audio callback. The picture that uses the values is the renderer's next frame, 17 ms at 60 fps, plus the display. The speakers have their own output latency (40 ms on that machine), so sound and picture arrive close together. These figures are not from a real GPU: when frames take longer, the delay grows with them. After a loud sound stops, the analyser's smoothing needs up to 0.5 s to fall to 0.

`tests/audio-bus.swiftshader.spec.ts` checks all of this in a browser and prints the delay.

### Runtime format tiers (#1008)

WGSL sources remain authored as **rgba32float** canonical. At pipeline compile the host rewrites bindings 2/7/8 for non-ultra tiers. See [`docs/FORMAT_TIERS.md`](FORMAT_TIERS.md).

## Device policy

Both backends validate adapter limits before device creation and request explicit `requiredLimits`.

**Error scopes (#1395).** A GPU call whose failure we act on runs through `withErrorScope` / `withValidationScope` / `withOutOfMemoryScope` ([`src/renderer/webgpu/validationScope.ts`](../src/renderer/webgpu/validationScope.ts)), never a hand-rolled `pushErrorScope` block. The scope covers only the callback's synchronous part and is popped before any returned promise is awaited, so frame-loop errors are never captured or hidden. Async creates (`createComputePipelineAsync`) report through their own rejection. Shader compile checks (renderer `compileCheck`, ShaderScanner, ShaderValidator) all go through `compileCheckWgsl` ([`compileCheck.ts`](../src/renderer/webgpu/compileCheck.ts)): the module is scoped, and with the renderer's pipeline layout a shader that compiles but does not fit the bind group is reported too. Nothing in these paths should reach `uncapturederror`; `tests/engine2-validation-scope.swiftshader.spec.ts` checks that.

### Limits tiers (TS, #1512)

The TS renderer no longer requests limits that only restate the spec defaults. `webgpu_limits.json` `limitsTiers` defines three cumulative tiers; the boot probe validates `base` on every adapter (the compatibility rung included), requests a base limit only where it is above the spec default for the adapter's feature level (`specDefaults.core` / `.compatibility`), and requests the deep-workgroup and buffer-size limits when offered. The probed tier is `window.webgpuProbe.limitsTier`.

| Tier | Limits (beyond the previous tier) | Gates |
|------|-----------------------------------|-------|
| `base` | 4096 texture floor (fixed, never canvas-scaled); 14 bindings: 4 storage textures, 4 sampled, 3 samplers, 2 storage buffers, 1 uniform of `sizeof(Uniforms)`; 16×16 / 256 invocations | Device creation |
| `deep-workgroup` | 32×32 / 1024 invocations | `requiresDeepWorkgroup` shaders |
| `big-buffer` | `maxBufferSize` ≥ 1 GiB | The 2048 working size (`vramBudget.ts`) |

`resolveLimitsTier()` and `buildRequiredLimits()` live in [`webgpuDevicePolicy.ts`](../src/renderer/webgpuDevicePolicy.ts). The tiers are TS-only (`cppMirror.limitsTiers: false`).

### Limits table (C++ mirror)

This is `minimumComputeLimits`, which the frozen C++ backend still checks (`CheckLimit`) and requests through the generated `webgpu_limits.h`. Changing it changes the WASM binary, so it stays as is; the TS renderer validates the tiers above instead.

| Limit | Required | Notes |
|-------|----------|-------|
| `maxTextureDimension2D` | **8192** | Comfortable floor (`webgpu_limits.json`). Never canvas max(w,h), maxBufferSize, pixel count, or a mis-ordered init pointer. |
| `maxBindingsPerBindGroup` | 14 | 14-entry layout (0–13) |
| `maxSampledTexturesPerShaderStage` | 3 | readTexture, dataTextureC, historyTexture |
| `maxSamplersPerShaderStage` | 3 | filtering, non-filtering, comparison |
| `maxStorageTexturesPerShaderStage` | 4 | write, depth write, data A/B |
| `maxStorageBuffersPerShaderStage` | 2 | extraBuffer, plasmaBuffer |
| `maxUniformBuffersPerShaderStage` | 1 | Uniforms |
| `maxUniformBufferBindingSize` | sizeof(Uniforms) | TS: `UNIFORM_BUFFER_LAYOUT.TOTAL_SIZE` |
| `maxComputeWorkgroupSizeX` | 16 | Standard workgroup |
| `maxComputeWorkgroupSizeY` | 16 | Standard workgroup |
| `maxComputeInvocationsPerWorkgroup` | 256 | Deep-workgroup shaders need ≥ 1024 at runtime |

### Canonical dispatch

The engine's standard 2D compute dispatch is **16×16×1**. When a shader's `@workgroup_size` cannot be parsed, both backends fall back to **16×16**: the one parser is `src/wasm/bridge/wgslAnalysis.ts` (TS renderer via `parseWorkgroupSize`, WASM via `loadShader` workgroupX/Y; C++ reads the fallback from generated `wasm_contracts.h`, `npm run gen:wasm-contracts`) — see [`src/contracts/workgroup_dispatch.json`](../src/contracts/workgroup_dispatch.json). The same contract's `emptyPlaceholder` is **r32float**, **4 bytes/row** for the 1×1 unused-slot texture (TS `emptyTex` / C++ `emptyTexture_`). CI enforces both via `npm run verify:device-policy`.

Documented exceptions in that contract:

- **1D helper kernels** — `@workgroup_size(64, 1, 1)` or `(256, 1, 1)` on non-`main` entry points (e.g. `update_boids` before `main`)
- **Deep-workgroup shaders** — `(16, 16, 4)` with `requiresDeepWorkgroup: true`
- **`src/gpuChores/`** — 8×8 downsample kernels are exempt (not catalog FX)

### Symbol cross-reference

| Concern | TypeScript | C++ WASM |
|---------|------------|----------|
| Adapter ladder | `ADAPTER_ATTEMPT_LADDER` (consumed by `runWebGpuBootProbe`) | `ADAPTER_ATTEMPT_LADDER` in `device.cpp` |
| Limit validation | `assertAdapterMeetsContract` | `CheckLimit` table in `device.cpp` |
| Device limits | `buildRequiredLimits` | `requiredLimits` on `wgpuAdapterRequestDevice` |
| Buffer-size limits (`bufferSizeLimits`) | `buildRequiredLimits` requests the adapter value | not mirrored (`cppMirror: false`, WASM R&D freeze) |
| Feature logging | `logAdapterFeatures` | adapter feature `printf` block |

### Optional features

See [DEVICE_FEATURES.md](./DEVICE_FEATURES.md) for canvas configure and timestamp-honesty details.

| Feature | TypeScript | C++ WASM | Purpose |
|---------|------------|----------|---------|
| `float32-filterable` | Requested when adapter supports | Requested when adapter supports | rgba32float texture sampling on bindings 1/9/13 |
| `timestamp-query` | Requested when adapter supports; ring-buffered readback in `WebGPUTiming.ts` / `frame.ts` | Requested when available | GPU timing — `available`/`gpu-timestamp` only after valid readback (`hasRealGpuTimings`) |
| `subgroups` | Requested when available (for WGSL `enable subgroups` shaders) | N/A | **Not used** — `-sg.wgsl` file variants were removed 2026-07-26 |

### WASM surface notes

- `compatibleSurface=nullptr` on adapter request is intentional — surface is created separately via `JS_CreateSurfaceFromCanvas` after device creation.
- Canvas format: `navigator.gpu.getPreferredCanvasFormat()` + `alphaMode: opaque` + explicit `usage: GPUTextureUsage.RENDER_ATTACHMENT` on both TS (`buildCanvasConfigureOptions`) and WASM (`JS_CreateSurfaceFromCanvas`) paths (#818).

## Parity checklist

- [x] TS layout entries 0–13
- [x] C++ layout entries 0–13 (Foundation Wave 2)
- [x] `maxBindingsPerBindGroup: 14` in TS + C++
- [x] `historyHead` in `extraBuffer[4]` on both paths
- [x] History/dataTex copies gated by shader binding usage (TS + C++)
