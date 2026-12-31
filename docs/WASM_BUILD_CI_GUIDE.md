# WASM Renderer: Build & CI Documentation

## The Blessed Build Path

### Full production build (`npm run build`)

Vite copies `public/` into `build/`, so WASM artifacts must exist **before** that step. WASM is frozen R&D (#1080, #1329), so the
`prebuild` hook (`wasm_renderer/prebuild.sh`) does **not** need emcc by default:

```
prebuild.sh (sync JS bridge; use committed public/wasm/*) → gen → vite build
```

Set `BUILD_WASM=1` to recompile instead (`prebuild.sh` then runs `wasm_renderer/build.sh` once):

```bash
npm run build               # no emcc needed: committed public/wasm/* artifacts
BUILD_WASM=1 npm run build  # recompile WASM first (requires emsdk)
```

`SKIP_WASM_BUILD=1 npm run wasm:build` is a legacy alias (bridge sync only, no emcc). Nothing in CI sets it any more.

### WASM-only compile (`npm run wasm:build`)

The canonical way to rebuild the C++ WASM renderer alone is:

```bash
npm run wasm:build
```

This script:
1. Sources the Emscripten SDK environment
2. Compiles the C++ renderer (`wasm_renderer/main.cpp` + `wasm_renderer/renderer.cpp`) with Emscripten + emdawnwebgpu
3. Generates JavaScript glue code (`pixelocity_wasm.js`)
4. Produces the WebAssembly binary (`pixelocity_wasm.wasm`)
5. Copies the artifacts to `public/wasm/` for inclusion in the app bundle

## Requirements

To build the WASM renderer locally, you must have the **Emscripten SDK** installed:

```bash
# See https://emscripten.org/docs/getting_started/downloads.html
# Standard setup:
git clone https://github.com/emscripten-core/emsdk.git
cd emsdk
./emsdk install 7.0.5    # pinned — see src/contracts/wasm_compile_flags.json
./emsdk activate 7.0.5
source ./emsdk_env.sh

# Then in the image_video_effects repo:
npm run wasm:build
```

## Toolchain pin (2026-09)

The Emscripten version is **pinned**, not `latest` — a moving emsdk silently changes the
ABI of `public/wasm/pixelocity_wasm.{js,wasm}`.

- **Pin:** `emsdkVersion` in [`src/contracts/wasm_compile_flags.json`](../src/contracts/wasm_compile_flags.json) (currently **7.0.5**). The same file holds `std`, `opt`, `usePort`, `sFlags`, `jsOutputName` — `build.sh` (the only build) reads it via `scripts/format-wasm-compile-flags.js`.
- **CI:** `setup-emsdk` `version:` must equal the pin; `npm run verify:wasm-invariants` fails on drift or on `-s` flags hardcoded in `build.sh`.

### IDE indexing: `compile_commands.json`

`npm run wasm:compdb` (alias `wasm:compile-commands`) writes `wasm_renderer/compile_commands.json` (**gitignored**). It needs `em++` on PATH. Each entry is `em++ --cflags` plus the release ASYNCIFY flag list. `wasm_renderer/.clangd` strips the `-s` / `--use-port` settings before indexing. `verify:wasm-invariants` checks that database shape against the contract.

There is no CMake build. A release `npm run wasm:build` writes both `public/wasm/pixelocity_wasm` (ASYNCIFY) and `public/wasm/pixelocity_wasm_jspi`.
- **Local gate:** `build.sh` runs `scripts/emcc-version-gate.sh`; a mismatched emcc fails the build. Emscripten 6.x glue does not embed its version, so `wasm:validate` can only check the pin exists (and would fail if a future glue embeds a mismatched version).
- **Finding emsdk:** an `emcc` already on `PATH` (CI's `setup-emsdk`, or a shell that sourced `emsdk_env.sh`) is used as is. Otherwise `wasm_renderer/emsdk_env_locate.sh` sources the first of `$EMSDK_ENV`, `$EMSDK/emsdk_env.sh`, `<repo>/emsdk`, `~/emsdk`, `/usr/local/emsdk`. With several emsdks installed, point `EMSDK_ENV` at the one you want; the gate refuses any version but the pin.
- **Cache:** `EM_CACHE` defaults to `/tmp/emscripten_cache`; set it to keep per-emsdk caches apart, and export it *after* sourcing `emsdk_env.sh`, which unsets it.
- **Cloud VMs / Jules:** plain `npm run build` (no `BUILD_WASM`). Do not compile with 3.1.x.
- **Bumping:** edit the JSON + `.github/workflows/wasm.yml` together, rebuild, commit artifacts in the same PR, note size deltas in `wasm_renderer/BUILD_FLAG_EXPERIMENTS.md`.

## Build profiles (2026-10)

`build.sh` builds the **release** profile by default; that is the only build that writes
`public/wasm/`. The profiles live in `wasm_compile_flags.json` (`profiles`).

| Command | Profile | Output |
|---------|---------|--------|
| `npm run wasm:build` | release (`-O2 -flto`) | `wasm_renderer/build/` → copied to `public/wasm/` |
| `npm run wasm:build:debug` | debug: `-O0 -g -gsource-map -sASSERTIONS=2 -sSAFE_HEAP=1`, no LTO | `wasm_renderer/build/debug/` only |
| `npm run wasm:build:asan` | debug + `-fsanitize=address` | `wasm_renderer/build/debug/` only |

To debug a build in the browser, copy `build/debug/pixelocity_wasm.{js,wasm,wasm.map}` over `public/wasm/`
(Chrome DevTools then steps through the C++ with the C/C++ DevTools extension), and run
`git checkout public/wasm` afterwards: a debug module must never be committed. The CI staleness
check compares `public/wasm/pixelocity_wasm.wasm` with a fresh **release** build, so it would catch it.

## Build Failures: CI vs Local

**CI — `wasm` job (`wasm.yml`):** installs emsdk, runs `npm run wasm:build` **once**, then
`npm run wasm:validate`, WASM Vitest smoke tests, and uploads artifacts.

**CI — `test-wasm-e2e` job (`wasm.yml`):** downloads the `wasm` job's artifacts, then
runs `npm run build`. `prebuild` does not recompile without `BUILD_WASM=1`; the
downloaded `public/wasm/` is copied into `build/` by Vite.

**CI — `test` job (`ci.yml`, every PR):** builds against the
**committed** `public/wasm/` artifacts and runs `npm run wasm:validate` on them. It does not
compile WASM: it validates the committed artifacts and their **source hash** (below).

### Source-hash freshness gate

`public/wasm/source-hash.json` records a SHA-256 over the files that define the emcc build
(`wasm_renderer/*.cpp|*.h`, `wasm_renderer/build.sh`, `emsdk_env_locate.sh`,
`src/contracts/wasm_compile_flags.json`, `wasm_exports.json`, the header contracts
`bind_group0.json` / `canvas_configure.json` / `webgpu_limits.json`,
`scripts/format-wasm-compile-flags.js`, `format-wasm-exports.js`, `emcc-version-gate.sh`,
`gen-*-header.js`). It hashes sources, not the binary, so emsdk nondeterminism cannot
cause a false failure. The JS bridge is not hashed (it does not feed the binary;
`verify:wasm-bridge-sync` covers it).

```bash
node scripts/wasm-source-hash.mjs           # print the current hash
node scripts/wasm-source-hash.mjs --check   # what wasm:validate runs
node scripts/wasm-source-hash.mjs --write   # build.sh runs this after a release compile
```

`npm run wasm:validate` (and so `ci.yml`'s `test` job) fails when the recorded hash differs from
the tree, so a PR that edits a WASM input without rebuilding no longer merges green. The hash was
first committed with the 7.0.5 rebuild (2026-12-31), so the check is **blocking**. Take a fresh one
from a pinned-emsdk build or from `wasm.yml`'s `wasm-artifacts` upload. `wasm.yml` still compares the fresh binary to the committed one and warns when the
committed hash is missing or stale.

**Local:** `npm run build` needs no emcc. `npm run wasm:build` / `BUILD_WASM=1 npm run build`
(`wasm_renderer/build.sh`) **fail (exit 1) when `emcc` is missing**. Install emsdk to rebuild.

### When `wasm:validate` runs

| Context | Command |
|---------|---------|
| After local C++ or bridge change | `npm run wasm:validate` |
| CI `wasm` job | immediately after `wasm:build` |
| CI `test` job | after `npm run build` (confirms artifacts survived the bundle) |
| Not run automatically | `npm start` / dev server (uses existing `public/wasm/`) |

Run `npm run wasm:validate` manually after any C++ or bridge change.

1. **No swallowed compile errors**: `package.json` no longer wraps `wasm:build` in
   `2>/dev/null || echo` — if `emcc` is present and compilation fails, the error
   propagates.

2. **CI Validation**: The GitHub Actions CI pipeline includes a dedicated `wasm` job that:
   - Installs the Emscripten SDK
   - Builds the WASM renderer
   - Validates that artifacts are:
     - Present and have reasonable file sizes (50–200 KB for `.wasm`, 10+ KB for `.js`)
     - Not stubs or corrupted (checks for WASM magic number `\0asm`)
     - Contain expected exported functions
   - Fails the build if artifacts are missing, stubs, or out of date with source files

## Artifact Validation

The validation script (`scripts/validate_wasm_artifacts.js`) checks:

```bash
node scripts/validate_wasm_artifacts.js
# or
npm run wasm:validate
```

This ensures:
- **File Existence**: All three required files exist in `public/wasm/`
  - `pixelocity_wasm.wasm` (WebAssembly binary)
  - `pixelocity_wasm.js` (Emscripten runtime glue)
  - `wasm_bridge.js` (JavaScript bridge to the C++ renderer)

- **Bridge sync**: generated `wasm_renderer/` and `public/wasm/` ESM copies must match
  each other; `wasm_bridge.d.ts` must match `src/wasm/wasm_bridge.d.ts`.
  `npm run verify:wasm-bridge-sync` fails if they drift from TypeScript emit.
  Edit `src/wasm/bridge/*.ts` only. **Never** edit `public/wasm/bridge/*.js`
  or `wasm_renderer/bridge/*.js` — those are emitted copies.

See [`wasm_renderer/ARTIFACTS.md`](../wasm_renderer/ARTIFACTS.md) for the full artifact layout.

- **File Sizes**: Reasonable and non-empty
  - `.wasm`: 50–200 KB (should be ~96 KB)
  - `.js` files: 10+ KB minimum

- **Content Integrity**:
  - WASM magic number (`\0asm`) is present and correct
  - Not a stub or placeholder (no `Promise.resolve({})`)
  - Expected exported functions are present

- **Freshness**: `public/wasm/source-hash.json` matches the build inputs (see *Source-hash freshness gate*)

## What Happens During CI

WASM is frozen R&D (#1080), so the `wasm` job lives in [`.github/workflows/wasm.yml`](../.github/workflows/wasm.yml) and runs only:

- on pull requests to `main` that touch `wasm_renderer/**`, `public/wasm/**`, `tests/wasm-*`, `wasm.yml` itself, or the files that define the build: `src/contracts/{wasm_compile_flags,wasm_exports,bind_group0,canvas_configure,webgpu_limits}.json`, `src/wasm/bridge/**`, `scripts/format-wasm-compile-flags.js`, `scripts/emcc-version-gate.sh`, `scripts/gen-*-header.js`, `scripts/emit-wasm-bridge.mjs`. A shader-only PR (`public/shaders/**`, `shader_definitions/**`) does not trigger it;
- weekly on `main` (Monday 06:17 UTC);
- on demand (`workflow_dispatch`).

Neither WASM job is a required check. Steps:

1. **Setup**: Node.js 24 + npm dependencies
2. **Emscripten**: emsdk (pinned to `emsdkVersion` in `wasm_compile_flags.json`) via `emscripten-core/setup-emsdk@v16`
3. **Build**: `npm run wasm:build` compiles from source (fails if emcc missing)
4. **Validation**: `npm run wasm:validate` — integrity, bridge sync, freshness
5. **Smoke**: Vitest tests matching `WASM` (bridge API surface)
6. **Artifacts**: Uploaded for the `test-wasm-e2e` job
7. **Status**: If any step fails, CI fails (no silent skips)

This ensures:
- WASM artifacts are **never out of sync** with source code
- Build failures are **visible and actionable**
- Commits to `main` always have valid, up-to-date WASM artifacts

## Troubleshooting

### Local build fails: "emcc not found"

Install and activate the Emscripten SDK:
```bash
git clone https://github.com/emscripten-core/emsdk.git ~/emsdk
cd ~/emsdk
./emsdk install 7.0.5
./emsdk activate 7.0.5
source ./emsdk_env.sh
```

Then try again:
```bash
npm run wasm:build
```

### CI job `wasm` is failing

Check the GitHub Actions logs for the specific error. Common causes:
- **Emscripten setup issue**: The emsdk action failed to install or activate the SDK. Check the setup step.
- **Compilation error**: A C++ change broke the build. Check the compilation output.
- **Validation failure**: Artifacts are missing, corrupted, or stubs. Check the validation output.

### Artifacts are too large / small

If file sizes are outside the expected range (50–200 KB for WASM), the build may be misconfigured:
- Check that optimization flags (`-O2`) are set in `wasm_renderer/build.sh`
- Ensure no debug symbols are included
- Verify emdawnwebgpu is being used correctly

## Current known reliability caveats (June 2026)

The C++ renderer has a **real compute + present pipeline** (`Render()` →
`PresentToSurface()` in `renderer.cpp`). The June 2026 reliability batch
([#799](https://github.com/ford442/image_video_effects/issues/799),
[roadmap comment](https://github.com/ford442/image_video_effects/issues/799#issuecomment-4678258584))
hardened init/format/limits ([#817](https://github.com/ford442/image_video_effects/issues/817)–[#822](https://github.com/ford442/image_video_effects/issues/822) ✅).

**Still open (not #817–#822):**

- App never calls `setInputSource` — generative mode unreachable for WASM *(partially addressed 2026-06-20)*
- Live-browser smoke on edge GPUs — informal only; promotion tracking in [`WASM_PROMOTION_TRACKING.md`](./WASM_PROMOTION_TRACKING.md)

Tracking table:
[`WASM_RENDERER_GAP_ANALYSIS.md`](./WASM_RENDERER_GAP_ANALYSIS.md#c-solidification-tracking-2026-06).

## Summary

- **Build command**: `npm run wasm:build` (requires emsdk; fails without it)
- **Validation**: `npm run wasm:validate`
- **CI** (`wasm.yml`, WASM-path PRs + weekly): `wasm` job builds + validates + Vitest smoke; `test-wasm-e2e` runs Playwright smoke
- **App build**: `npm run build` uses committed artifacts; `BUILD_WASM=1` opts into a rebuild
- **Artifact layout**: [`wasm_renderer/ARTIFACTS.md`](../wasm_renderer/ARTIFACTS.md)
- **Roadmap**: See [`WASM_RENDERER_GAP_ANALYSIS.md`](./WASM_RENDERER_GAP_ANALYSIS.md) and [#799 roadmap comment](https://github.com/ford442/image_video_effects/issues/799#issuecomment-4678258584)

### Known Workarounds

#### TextDecoder and Resizable ArrayBuffers
When compiling with recent Emscripten versions and enabling WebGPU (or certain `emcc` memory flags), the WebAssembly heap may be backed by a resizable `ArrayBuffer`.
Certain browser implementations of `TextDecoder.decode()` throw a `TypeError` if provided a view into a resizable `ArrayBuffer`. This causes an initialization failure in the JS glue code (specifically within Emscripten's `UTF8ToString` or `UTF8ArrayToString`).

**Solution:**
The `wasm_renderer/build.sh` script explicitly includes `-sGROWABLE_ARRAYBUFFERS=0` while preserving `-sALLOW_MEMORY_GROWTH=1`. This prevents the memory's underlying ArrayBuffer from being marked resizable, completely bypassing the browser's `TextDecoder` exceptions without requiring runtime JS monkey-patches.
