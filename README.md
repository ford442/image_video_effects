# WebGPU Shader Effects & Visual Library

<!-- catalog-counts:intro:begin -->
A React + WebGPU app for real-time GPU shader effects — fluids, generative art, audio-reactive visuals, AI depth estimation, and a catalog of **1,490** compute shaders across 14 categories.
<!-- catalog-counts:intro:end -->

## Documentation map

| Doc | Purpose |
|-----|---------|
| [**Add a shader (5 min)**](#quick-start-add-a-shader-5-minutes) | Below — WGSL + JSON + manifest |
| [`WASM_BACKEND_POLICY.md`](docs/WASM_BACKEND_POLICY.md) | **Dual-renderer policy** — TS Tier A vs WASM Tier B |
| [`docs/SHADER_TEMPLATES.md`](docs/SHADER_TEMPLATES.md) | JSON/WGSL conventions, multipass, `-sg` variants |
| [`docs/SHADER_UPGRADE_BATCH.md`](docs/SHADER_UPGRADE_BATCH.md) | **Batch upgrades** — incremental ideas, not rewrites / not hygiene-only |
| [`docs/agents/WGSL_BUILTINS_GENERATIVE.md`](docs/agents/WGSL_BUILTINS_GENERATIVE.md) | Agent preamble — bindings, naga-safe builtins |
| [`docs/agents/`](docs/agents/) | Agent prompts, role templates, historical swarm plans |
| [`docs/AUTHORING.md`](docs/AUTHORING.md) | Shader scaffold, pre-commit gates, audits |
| [`docs/AUDIO_OUT.md`](docs/AUDIO_OUT.md) | Shaders that make sound: `audio_main`, state, levels, the audio test |
| [`docs/NAGA_README.md`](docs/NAGA_README.md) | naga WGSL validation tooling |
| [`docs/WASM_BUILD_CI_GUIDE.md`](docs/WASM_BUILD_CI_GUIDE.md) | WASM build + CI path |
| [`docs/CREATIVE_VISION.md`](docs/CREATIVE_VISION.md) | Artistic direction (psychedelic / beautiful / strange) |
| [`docs/APP_STRUCTURE.md`](docs/APP_STRUCTURE.md) | App, Controls panels, hook map |
| [`docs/STORAGE_API.md`](docs/STORAGE_API.md) | VPS storage client contract |
| [`AGENTS.md`](AGENTS.md) | AI agent workspace rules + canonical WGSL header |

## Renderers: TypeScript (Tier A) vs WASM (Tier B)

| Tier | Backend | Default? | Notes |
|------|---------|----------|-------|
| **A — Production** | TypeScript `WebGPURenderer` | ✅ Yes | Full Controls parity; recommended for all work |
| **B — Frozen R&D** | C++ WASM (`?renderer=wasm`) | URL only, no UI toggle | **Experimental (R&D)** badge; parity bugs only |
| Dev escape | Canvas2D `JSRenderer` (`?renderer=js`) | Explicit only | No GPU shaders; not auto-fallback |

WASM is **never** an automatic fallback. See [`WASM_BACKEND_POLICY.md`](docs/WASM_BACKEND_POLICY.md) for promotion gates, CI expectations, and engineering rules.

## Quick start: add a shader (5 minutes)

1. **Create WGSL** — `python3 scripts/new_shader.py "My Effect" --category image` writes `public/shaders/my-effect.wgsl`  
   starting with `#include "_prelude.wgsl"`, which declares the 13-binding compute header. Never paste the bindings yourself: CI rejects a pasted copy (see [`docs/SHADER_TEMPLATES.md`](docs/SHADER_TEMPLATES.md); generative helpers in [`docs/agents/WGSL_BUILTINS_GENERATIVE.md`](docs/agents/WGSL_BUILTINS_GENERATIVE.md)).

2. **Register JSON** — `shader_definitions/<category>/my-effect.json` (the file is named after the `id`; `new_shader.py` writes it for you). The format is defined by [`src/contracts/shader_definition.schema.json`](src/contracts/shader_definition.schema.json) (TypeScript type: generated `src/types/ShaderDefinition.ts`); sliders live in a single `params` key and authoring metadata goes under `x-meta`:

```json
{
  "id": "my-effect",
  "name": "My Effect",
  "url": "shaders/my-effect.wgsl",
  "description": "One sentence.",
  "tags": ["image"],
  "params": [
    { "id": "amount", "name": "Amount", "default": 0.5, "min": 0, "max": 1, "step": 0.01, "mapping": "zoom_params.x" }
  ]
}
```

`category` is optional (the folder is authoritative; if present it must match). Check it with `npm run verify:shader-definitions`. Definitions with pre-schema keys (`updatedParams`, `parameters`, `controls`, `advanced_params`, `_seeded_by`, …) are fixed by `python3 scripts/migrate_shader_definitions.py --write`.

Canonical categories: `advanced-hybrid`, `artistic`, `distortion`, `generative`, `geometric`, `hybrid`, `image`, `interactive-mouse`, `lighting-effects`, `liquid-effects`, `post-processing`, `retro-glitch`, `simulation`, `visual-effects`.

3. **Regenerate lists + manifest**:

```bash
node scripts/generate_shader_lists.js && npm run build:manifest
```

The generated registry, shader lists and alias maps are committed; CI fails if they differ from a fresh regeneration (`npm run verify:generated-sync`).

4. **Refresh** — `npm start` (or hard-refresh if already running). The shader appears in the picker. No TypeScript recompile needed (Universal BindGroup hot-swap).

More detail: [`docs/SHADER_TEMPLATES.md`](docs/SHADER_TEMPLATES.md) · [`scripts/new_shader.py`](scripts/new_shader.py) scaffolds JSON + WGSL pairs.

## Features

<!-- catalog-counts:features:begin -->
- **1,490 shader effects** — counts from `public/shader-manifest-unified.json` (regenerate: `npm run build:manifest`; gate: `npm run verify:catalog-counts`)
<!-- catalog-counts:features:end -->
- **Dual renderer** — TypeScript WebGPU (default) + experimental C++/WASM backend
- **Multipass & slot stacks** — chained/parallel layers, ping-pong feedback (`docs/PARALLEL_SLOTS.md`)
- **AI depth estimation** — DPT-Hybrid-MIDAS via `@huggingface/transformers`
- **VPS storage** — save/load shaders, configs, assets via typed `StorageClient`
- **Audio/MIDI reactivity** — generative param mapping, live control bindings
- **Portable VJ projects** — local `.pixelocity.json` export/import for recoverable session state

## Prerequisites

- **WebGPU browser** — Chrome 113+, Edge 113+, or Firefox Nightly with WebGPU enabled
- **Node.js 24+** and npm (`engines` in `package.json`)
- **Optional:** Emscripten (`emcc`) only to rebuild the frozen WASM renderer (`BUILD_WASM=1`); `npm run build` uses the committed `public/wasm/*`

## Installation

```bash
git clone <repository-url>
cd image_video_effects
npm install
npm start          # prestart regenerates shader lists + manifest
```

Opens at `http://localhost:3000`. Use `BROWSER=none npm start` in headless environments.

### Headless / Cloud VM contributors

Cursor Cloud and similar VMs **lack a GPU adapter** — the WebGPU boot probe fails and the canvas shows a **blocking failure overlay** with full attempt logs (`window.webgpuProbe`). There is no automatic Canvas2D fallback. Validate shader/renderer work via **Vitest** (`npm run test:ci`) and **build** (`npm run build`), not by eyeballing the canvas.

Outbound requests to `storage.noahcohn.com`, `storage.googleapis.com`, and Unsplash may be **network-blocked** — use local `public/` assets. See [`AGENTS.md`](AGENTS.md) Cloud VM section.

**Thumbnail batch capture** (`npm run thumbs:generate`) requires a real WebGPU GPU — cannot run in this VM. Use `npm run thumbs:status` to check coverage; run generation on a discrete-GPU workstation ([`docs/THUMBNAIL_PIPELINE.md`](docs/THUMBNAIL_PIPELINE.md)).

**Thumbnails require a real GPU.** Contributors adding shader definitions should
capture the corresponding PNG on a discrete-GPU workstation and commit it with
the catalog change; CI checks pull requests for coverage regressions.

Setup script for agent environments: `bash scripts/jules-setup.sh` (uses committed WASM artifacts).

## Storage: Local vs VPS

| Mode | When | Source |
|------|------|--------|
| **Local (default dev)** | `npm start` without VPS env overrides | `public/shaders/`, unified manifest |
| **VPS storage** | `REACT_APP_API_BASE_URL` → storage manager | REST + HMAC webhook writes |

- Client: `src/services/storage/` (`StorageClient`)
- Hook: `useStorage()` · UI: `StoragePanel`

Env vars in `src/config/appConfig.ts` · Contract: [`docs/STORAGE_API.md`](docs/STORAGE_API.md)

## Usage

1. Open in a WebGPU-compatible browser
2. **New Image** — load random image (or pick from storage)
3. **Load AI Model** — enable depth-based effects
4. Select effect modes from the shader picker / slot stack
5. Click/drag for interactive ripples; toggle audio/MIDI in Controls

## Shader catalog

Counts from `npm run build:manifest` → `public/shader-manifest-unified.json`:

<!-- catalog-counts:table:begin -->
| Category | Count | Description |
|----------|------:|-------------|
| **generative** | 586 | Procedural art, fractals, generative patterns |
| **interactive-mouse** | 239 | Mouse and touch-driven interactions |
| **advanced-hybrid** | 166 | Multi-technique / advanced hybrid stacks |
| **artistic** | 98 | Creative and artistic visual effects |
| **image** | 92 | Image processing and filtering |
| **distortion** | 62 | Spatial warping and distortion |
| **simulation** | 58 | Physics simulations, cellular automata |
| **visual-effects** | 48 | Post-processing and visual enhancements |
| **retro-glitch** | 34 | Retro aesthetics and glitch art |
| **liquid-effects** | 30 | Fluid and liquid simulations |
| **post-processing** | 28 | Color grading, bloom, composite passes |
| **hybrid** | 18 | Combined technique shaders |
| **geometric** | 16 | Geometric patterns and tessellations |
| **lighting-effects** | 15 | Volumetric lighting and glow |
| **Total** | **1,490** | 14 canonical categories |
<!-- catalog-counts:table:end -->

Legacy list files (`interactive.json`, `liquid.json`) were removed — use `interactive-mouse.json` and `liquid-effects.json`.

<!-- catalog-counts:legacy-ids:begin -->
**Legacy underscore ids:** 22 catalog ids use underscores (`aurora_borealis`, `kimi_flock_symphony`, …). New shaders must use hyphens. Share URLs with hyphens resolve via `public/shader-id-aliases.json` (`resolveShaderId` in the app).
<!-- catalog-counts:legacy-ids:end -->

## Project structure

```
image_video_effects/
├── public/
<!-- catalog-counts:structure:begin -->
│   ├── shaders/                    # WGSL compute shaders (1,490 catalog ids; more pass files on disk)
<!-- catalog-counts:structure:end -->
│   ├── shader-lists/               # Generated category JSON (14 files)
│   ├── shader-manifest-unified.json
│   └── wasm/                       # Committed WASM artifacts (emcc output)
├── shader_definitions/             # Source of truth — one JSON per shader
├── src/
│   ├── App.tsx                     # Main app shell
│   ├── components/
│   │   ├── controls/               # ControlsContainer + panels
│   │   ├── storage/                # StoragePanel, useStorage UI
│   │   └── WebGPUCanvas.tsx
│   ├── hooks/                      # useStorage, useDepthEstimation, useShareChain, …
│   ├── renderer/
│   │   ├── WebGPURenderer.ts       # Tier A — default production renderer
│   │   ├── WASMRenderer.ts         # Tier B — experimental C++ bridge
│   │   ├── JSRenderer.ts           # Canvas2D fallback
│   │   ├── RendererManager.ts      # Backend switcher
│   │   ├── multipass/              # Multipass chain resolver
│   │   └── webgpuDevicePolicy.ts   # Adapter/limits ladder
│   └── services/
│       ├── storage/                # StorageClient (shaders, ratings, assets)
│       └── shaderCatalog.ts        # Search + catalog helpers
├── wasm_renderer/                  # C++ WebGPU → Emscripten (Tier B)
│   ├── renderer.cpp                # Lifecycle facade
│   ├── device.cpp, frame.cpp, …    # Split modules
│   └── STATUS.md                   # Current WASM state (not *_ANALYSIS.md)
├── storage_manager/                # FastAPI VPS backend (Python)
├── scripts/                        # Manifest, audit, gate, thumbnail tools
├── tools/deploy/                   # SFTP deploy + shader sync (npm run deploy / sync:shaders)
├── docs/                           # Architecture, templates, plans, WASM_*.md policy docs
│   └── agents/                     # WGSL agent docs, swarm prompts (tracked)
├── shader_plans/                   # New-shader plan queue (queue.json, bot-maintained)
├── tests/                          # Playwright smoke / parity / bench
└── AGENTS.md                       # Agent workspace rules + canonical WGSL header

Local-only (gitignored): agent memory (`MEMORY.md`, `memory/`, `notes/`, …) and
swarm state (`agents/swarm-tasks/`, `agents/swarm-outputs/`).
```

See [`docs/APP_STRUCTURE.md`](docs/APP_STRUCTURE.md) for panel/hook detail.

## Scripts

### Toolchain commands

| Goal | Command |
|------|---------|
| Dev | `BROWSER=none npm start` |
| Prod build (no emcc) | `npm run build` |
| Unit tests (single run) | `npm run test:ci` |
| Lint | `npm run lint` |
| WASM artifacts | `npm run wasm:build` or `BUILD_WASM=1 npm run build` (needs `emcc` + emdawn) |
| Typecheck | `npm run typecheck` |
| Device policy sync | `npm run verify:device-policy` |
| Uniforms layout | `npm run verify:uniforms` |
| Foundation gates | `npm run verify:toolchain-foundation` |

See [`docs/TOOLCHAIN_DECISION.md`](docs/TOOLCHAIN_DECISION.md) for the Vite/Vitest toolchain rationale and dependency boundaries.

### Dev & build

| Command | Purpose |
|---------|---------|
| `npm start` | Dev server (prestart: shader lists + manifest, relative URLs) |
| `npm run build` | Production build (`prebuild`: bridge sync → lists → manifest → vite build; WASM recompiles only with `BUILD_WASM=1`; relative URLs unless `SHADER_LIST_BASE_URL` is set) |
| `npm run build:manifest` | Regenerate `shader-manifest-unified.json` from category lists |
| `npm run verify:toolchain-foundation` | Bundle budget, dependency boundaries, shader-list URL policy, catalog count SoT |
| `npm test` | Vitest unit tests (watch mode; `npm run test:ci` for a single run) |
| `bash scripts/jules-setup.sh` | Agent/headless setup (`npm ci`, skip WASM compile) |

Production path: `npm run build` needs no emcc and ships the committed `public/wasm/*`. `BUILD_WASM=1 npm run build` recompiles once in `prebuild`. Details: [`WASM_BUILD_CI_GUIDE.md`](docs/WASM_BUILD_CI_GUIDE.md). Deploy wrapper (adds `.htaccess`): `bash tools/deploy/build.sh`.

### Shader list URLs (local vs deploy)

`scripts/generate_shader_lists.js` writes `public/shader-lists/*.json` from `shader_definitions/`.
By default URLs stay **relative** (`shaders/foo.wgsl`) so `npm start` and local `npm run build`
serve WGSL from same-origin `public/shaders/`.

| Context | Shader `url` in lists |
|---------|----------------------|
| `npm start` / local `npm run build` | Relative (default) |
| Deploy / CDN publish | Absolute when `SHADER_LIST_BASE_URL` is set |

Env precedence for an absolute base: `--base-url=` → `SHADER_LIST_BASE_URL` →
`REACT_APP_SHADER_BASE_URL` → `SHADER_BASE_URL` (legacy).

```bash
# Local / CI (relative paths — default)
node scripts/generate_shader_lists.js

# Deploy bundle with CDN-hosted WGSL references
SHADER_LIST_BASE_URL=https://test.1ink.us/image_video_effects npm run build

# Or use the deploy helper (sets base URL before build)
npm run deploy:full
```

SFTP login reads gitignored `.env.deploy` (copy from `.env.deploy.example`) or
`DEPLOY_USER` / `DEPLOY_PASS`. `FTP_USER` / `FTP_PASS` work as aliases. The
scripts no longer prompt when that file is present. An authorized `DEPLOY_KEY`
(or `~/.ssh/id_ed25519`) is used when available.

The experimental WoF build uses `npm run build:wof` and writes `build-wof/`
with relative shader paths. It expects `public/wof/images.json`, `videos.json`,
and `songs.json`; those manifests and kiosk attract-mode behavior are not yet
available in this branch. `scripts/deploy-wof.sh --dry-run` checks the WoF
upload plan, and `scripts/deploy-wof.sh` uploads to the separate
`weeks-on-fire.1ink.us` directory using the same SFTP credentials. Deployment
refuses builds missing those manifests. Do not deploy until the kiosk is complete.

**Preview a deploy without connecting** — both deploy scripts accept `--dry-run`
(`--force` / `--fresh` behave as before and can be combined with it):

```bash
npm run build
python3 tools/deploy/deploy.py --dry-run            # full: everything in build/
python3 tools/deploy/deploy_app_only.py --dry-run   # app-only: build/ minus shaders/
```

The dry run opens no SFTP/network connection, never reads credentials or prompts, and does
not modify `build/`, the remote, or the committed `.deploy_manifest.json` /
`.deploy_app_manifest.json`. It walks `build/` against the manifest (honouring `ALWAYS_UPLOAD`)
and prints each file to upload with its size and reason (`new`, `hash-changed`, `always`),
the remote files a real run would delete, totals, and the destination root. It exits `0` when a
plan can be computed and non-zero (with a message) when `build/` is missing or fails the
integrity check. The plan is computed from the manifest only, so for `deploy.py` it is an upper
bound: a real run also skips a file whose remote size already matches. Tests:
`python3 -m pytest tools/deploy -q`.

CI enforces relative URLs via `npm run verify:shader-list-urls` (part of
`verify:toolchain-foundation`). `build:manifest` rejects absolute URLs unless a base-url env is set.

The production `main.js` budget is **320 KiB gzip**. `npm run verify:bundle-size` reads
`build/asset-manifest.json` (emitted in CRA's shape by `scripts/vite/assetManifestPlugin.ts`), measures only the main entry chunk, and separately asserts that
`auto-dj`, `transformers`, and `web-llm` remain lazy chunks. The current baseline is about
**252 KiB gzip**; AI chunks are deliberately excluded from that budget. Run the production
build before this check.

TypeScript is pinned to the 5.9 line (`~5.9.3`); CI runs `tsc --noEmit` for `src/`, `scripts/` and the
Playwright specs, then the Vite production build. Node 24 (`.nvmrc`) everywhere.

### WASM (Tier B)

| Command | Purpose |
|---------|---------|
| `npm run wasm:build` | Compile C++ → `public/wasm/` |
| `npm run wasm:validate` | Check committed artifacts |
| `npm run wasm:clean` | Remove build + public wasm |
| `npm run test:wasm:unit` | Vitest WASM bridge tests |
| `npm run test:wasm:e2e` | Playwright smoke (layer chain) |
| `npm run test:wasm:parity` | Renderer parity (needs GPU) |
| `npm run test:wasm:bench` | WASM benchmark (needs GPU) |
| `npm run test:wasm` | Unit + e2e smoke |
| `npm run test:wasm:full` | Unit + e2e + GPU parity/bench |

`public/wasm/` is the **only deployable WASM artifact source of truth**. C++ sources live under
`wasm_renderer/`; the hand-edited bridge is `src/wasm/bridge/*.ts`. `npm run wasm:build` compiles
C++ into `public/wasm/pixelocity_wasm.{js,wasm}` and emits ESM bridge copies into
`wasm_renderer/` and `public/wasm/`. Do not hand-edit generated `*/bridge/*.js` or
`public/wasm/wasm_bridge.js`.

### Thumbnails (GPU workstation)

| Command | Purpose |
|---------|---------|
| `npm run thumbs:status` | Coverage vs catalog (+ eligible % excl. skip list) |
| `npm run thumbs:generate -- --missing` | Batch capture via production renderer (needs GPU + build) |
| `npm run thumbs:generate:minimal` | Fast generative-only inline WebGPU path |
| `npm run thumbs:check-regression` | Fail newly eligible shaders that lack a healthy thumb or deferral |
| `bash scripts/run-thumbnail-waves.sh` | W1→W3 category waves (after `npm run build`) |
| `python3 scripts/audit_thumbnail_integrity.py` | Flag near-black/magenta committed PNGs |

See [`docs/THUMBNAIL_PIPELINE.md`](docs/THUMBNAIL_PIPELINE.md). CI: **Generate Thumbnails** (manual smoke) + **Thumbnail Coverage Status** (weekly issue comment).

### Storage, deploy, swarm

| Command | Purpose |
|---------|---------|
| `npm run bucket:sync` | Sync GCS bucket (simple watcher) |
| `npm run bucket:watch` | Watch mode |
| `npm run sync:shaders` | Push shaders to VPS storage (`tools/deploy/sync_shaders_to_storage.py`) |
| `npm run deploy` / `deploy:app` / `deploy:full` | Deploy scripts in `tools/deploy/` (SFTP; reads gitignored `.env.deploy`; add `-- --dry-run` to preview, e.g. `npm run deploy -- --dry-run`) |
| `npm run audit:shaders` | WGSL audit swarm |
| `npm run swarm:upgrade` | Shader upgrade swarm runner |

## Technical details

- **Rendering Pipeline**: Uses a ping-pong texture system where compute shaders read previous frame state and write new state
- **Depth Integration**: AI-generated depth maps enable parallax and depth-aware effects
- **Uniform Interface**: All compute shaders share a standardized `Uniforms` structure
- **Default renderer**: TypeScript WebGPU (Tier A production path)
- **gpu-chores (Tier 4b)**: histogram / reduce / LUT / downsample / opt-in source auto-exposure on the renderer device (`docs/GPU_CHORES.md`); kill switch `?no_gpu_compute`

## Experimental C++ WASM Renderer (Tier B)

An optional **C++ Emscripten** backend can be enabled for performance experiments. It is **not** the production default: it was frozen as R&D on 2026-09-27 (#1080) and is reachable only through the URL, where the status pill shows an **Experimental (R&D)** badge.

```
http://localhost:3000/?renderer=wasm
```

There is no Controls toggle (removed in #1329).

| Topic | Document |
|-------|----------|
| Policy & promotion gates | [`WASM_BACKEND_POLICY.md`](docs/WASM_BACKEND_POLICY.md) |
| Promotion checklist + evidence | [`WASM_PROMOTION_TRACKING.md`](docs/WASM_PROMOTION_TRACKING.md) |
| Gap analysis | [`WASM_RENDERER_GAP_ANALYSIS.md`](docs/WASM_RENDERER_GAP_ANALYSIS.md) |
| How to test | [`WASM_TESTING.md`](docs/WASM_TESTING.md), [`WASM_TEST_SUITE.md`](docs/WASM_TEST_SUITE.md) |
| Implementation status | [`wasm_renderer/STATUS.md`](./wasm_renderer/STATUS.md) |

**Limitations while Tier B:** best-effort parity with TS WebGPU; WASM GPU timings are wall-clock only; Playwright GPU tests require a real WebGPU adapter (`WASM_GPU_TESTS=1`). See policy doc before treating WASM as production-ready.

**Build WASM locally:** `npm run wasm:build` (requires [Emscripten](https://emscripten.org/)). Without emsdk, `npm run build` uses the committed artifacts in `public/wasm/`.
- **Pipeline:** Ping-pong textures; compute shaders read prior frame, write next
- **Uniforms:** Shared 13-binding compute contract, from `#include "_prelude.wgsl"` (see `docs/BINDING_CONTRACT.md`)
- **Depth:** AI depth maps drive parallax and depth-aware effects
- **Multipass:** Linear chains plus the multipass graph runner — [`docs/MULTIPASS_GRAPH.md`](docs/MULTIPASS_GRAPH.md)

## Browser support

- ✅ Chrome 113+
- ✅ Edge 113+
- ⚠️ Firefox Nightly (`dom.webgpu.enabled`)
- ❌ Safari (WebGPU in development)

## License

MIT License
