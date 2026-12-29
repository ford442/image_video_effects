# WGSL Authoring Guide

This doc is for anyone adding a new compute shader to Pixelocity. The goal is to
stay on the renderer's bind-group contract so we stop authoring bugs that later
require fix-swarms.

## Quick start

```bash
# 1. Scaffold a new canonical compute shader
python3 scripts/new_shader.py my-cool-effect --category generative

# 2. Edit public/shaders/my-cool-effect.wgsl

# 3. Validate locally before committing
python3 scripts/wgsl_precommit_gate.py --files public/shaders/my-cool-effect.wgsl
```

**A shader that makes sound:** run `python3 scripts/new_shader.py my-drone --sound` (without
`--category generative`: those are not offered in the slots, where sound comes from) and read
[`AUDIO_OUT.md`](AUDIO_OUT.md). It scaffolds a second entry point, `audio_main`, and sets
`audioOutput` in the definition; check the result with `npm run verify:shader-audio -- my-drone`.

## Canonical compute template

Copy from the template when hand-authoring:

```bash
cp public/shaders/_template_canonical_compute.wgsl public/shaders/my-effect.wgsl
```

The template contains the exact 13 bindings the renderer expects, the required
`Uniforms` struct, and a `(16, 16, 1)` workgroup size. Do not change binding
numbers or types unless you also update the renderer.

## Uniform semantics (read this before using `u.config`)

The `Uniforms` struct is documented field-by-field in
[`docs/BINDING_CONTRACT.md`](../docs/BINDING_CONTRACT.md#uniforms-struct-binding-3), generated from
`src/contracts/uniforms_layout.json` and verified against the engine by `npm run verify:uniforms`
(runs in CI). The three that get authored wrong most often:

- `u.config.x` — time in seconds. **There is no delta-time uniform.** Older briefs claimed
  `config.y = delta_time`; that was never true on either backend.
- `u.config.y` — **rippleCount** (0–50). Guard ripple loops with `min(u32(u.config.y), 50u)`.
  Never use it for audio, click count or animation speed.
- Audio lives in `plasmaBuffer[0].xyz` (bass/mids/treble) and `extraBuffer[5..132]` (FFT bins),
  never in `config`.
- `u.zoom_config.yz` — mouse UV, **y = 0 at the top**. An image-input effect uses it as is; a `gen-*`
  shader takes `genPointerUv()` / `genRippleUv(i)` from `_gen_pointer.wgsl` instead. The rule is
  [Pointer and ripple orientation](BINDING_CONTRACT.md#pointer-and-ripple-orientation).
  `u.zoom_config.w > 0.5` means pressed.

To find shaders that already read `config.y` as something else, run
`npm run audit:config-y` (report-only, writes `reports/config_y_misuse.md`).

If you change the packing in `src/renderer/UniformBuffer.ts` or
`wasm_renderer/frame.cpp`, update `src/contracts/uniforms_layout.json` in the same commit —
CI fails otherwise.

## Colour in and out

`readTexture` holds a still or a video frame as it was stored: sRGB-encoded, not decoded.
`writeTexture` is presented as linear light. The host encodes, dithers and upscales it once, for the
canvas, stage outputs and exports, so a shader does none of that for the display.
[`COLOR_PIPELINE.md`](COLOR_PIPELINE.md) has the full contract and its known deviation.

## `new_shader.py`

Usage:

```bash
python3 scripts/new_shader.py "My Cool Effect" --category generative
```

- Emits `public/shaders/my-cool-effect.wgsl` starting with
  `#include "_prelude.wgsl"` — do not paste your own binding header. CI
  (`npm run verify:prelude-migration`, `wgsl_precommit_gate.py`) rejects a pasted
  copy; `python3 scripts/migrate_to_prelude.py --files <file>` swaps one for the
  include and proves the rest of the file unchanged.
- The prelude is generated from `scripts/bindgroup_checker.py` so it cannot
  drift from the source of truth. See
  [`docs/SHADER_TEMPLATES.md`](../docs/SHADER_TEMPLATES.md).
- Refuses to overwrite an existing file.
- `--dry-run` prints the file instead of writing it.
- `--sound` starts from `_template_sound.wgsl` instead: a shader that makes sound. See
  [`AUDIO_OUT.md`](AUDIO_OUT.md).

## `verify-naga-wasm.mjs`

Owns naga validation. Runs the naga WGSL front-end and validator from a committed
wasm artifact (`public/wasm/naga_wasm.wasm`, built from `tools/naga_wasm`) — no
`naga` binary, no Rust toolchain, no GPU.

```bash
npm run verify:naga-wasm                       # files changed vs origin/main
npm run verify:naga-wasm:all                   # whole catalog, ~7s
node scripts/verify-naga-wasm.mjs --files public/shaders/my-effect.wgsl
```

It is ratcheted against `src/contracts/wgsl_validation.json`. 40 shaders already
on `main` fail naga (they predate full-catalog validation) and are listed there;
the gate fails if an unlisted shader breaks, **and** if a listed one starts
passing without being removed. Fixing one means deleting its id and lowering
`ratchet` — the count only goes down.

See [`tools/naga_wasm/README.md`](../tools/naga_wasm/README.md).

## `wgsl_precommit_gate.py`

Fast validation. Runs the bindgroup checker, the workgroup-size convention check
and the extraBuffer reserved-zone scan on changed `.wgsl` files, or a full-tree
scan with `--full-tree`.

It still shells out to a local `naga` binary when one is installed, but CI passes
`--skip-naga`: naga is owned by `verify:naga-wasm` above, which runs the same
naga minor in-process.

Usage:

```bash
# Against origin/main (default) — changed files only
python3 scripts/wgsl_precommit_gate.py

# Full-tree convention scan (CI; skips naga for speed)
python3 scripts/wgsl_precommit_gate.py --full-tree

# Against a different base
python3 scripts/wgsl_precommit_gate.py --base develop

# Explicit files
python3 scripts/wgsl_precommit_gate.py --files public/shaders/my-effect.wgsl

# JSON output
python3 scripts/wgsl_precommit_gate.py --json
```

It exits non-zero if any compute shader fails naga, bindgroup checks, or
workgroup-size convention checks.

### `@workgroup_size` convention (3 explicit dimensions — **blocking**)

Pixelocity requires **three explicit workgroup dimensions** on compute entry points
(e.g. `@workgroup_size(16, 16, 1)`). WGSL allows shorter forms; naga accepts
them, but the gate **fails** any compute shader with fewer than 3 args.

| Form | Gate |
|------|------|
| `@workgroup_size(16, 16, 1)` | pass |
| `@workgroup_size(8, 8)` | **blocking** (2-arg) |
| `@workgroup_size(block_width)` (override) | **blocking** (1-arg) |

Grandfathered paths may be listed in `reports/workgroup_grace_allowlist.json`
(shrink over time as shaders are fixed).

The check counts comma-separated arguments after stripping comments.

Local auto-fix (literal `(int, int)` only):

```bash
python3 scripts/wgsl_precommit_gate.py --files public/shaders/my-effect.wgsl --fix
```

**Changed-files gate** (`--base origin/main`): naga + bindgroup + workgroup on
diff only. **Full-tree scan** (`--full-tree`): bindgroup + workgroup on all
`public/shaders/*.wgsl` (no naga).

Never auto-fixes override or single-arg forms.

### Orphan shader definition audit

Offline report for `shader_definitions/**/*.json` entries missing local WGSL:

```bash
python3 scripts/audit_orphan_shader_defs.py --ci-gate
python3 scripts/audit_orphan_shader_defs.py --base origin/main
```

Writes `reports/orphan_shader_defs.{json,md}`. Audits **both directions** (full tree).

**CI gate** (`--ci-gate`): exits 1 when any full-tree definition is
`likely-broken` or `parse-error` and its id is not in
`reports/orphan_baseline.json`. `local`, `storage-only`, and `allowlisted` always pass.

**Forward-only enforcement** (with `--base`): exits 1 only when a **changed**
definition JSON is `likely-broken` or `parse-error`. Use for local pre-commit hooks.

Use `--no-fail` for report-only runs. `--fail-all` restores legacy full-tree
failure (includes orphan WGSL files).

Templates (`_*.wgsl`) and multipass secondaries are excluded — see
`docs/SHADER_TEMPLATES.md`.

Backfill legacy orphan WGSL:

```bash
python3 scripts/seed_orphan_shader_defs.py --write
node scripts/generate_shader_lists.js
```

## Swarm guardrail audits

Two offline auditors catch recurring generative-swarm regressions. Both use a
**forward-only triage baseline** — legacy violations are grandfathered in
`reports/*_baseline.json`; only **new** violations fail CI.

### `audit_extrabuffer.py` — FFT-zone footgun (blocking in CI)

Index map (`docs/agents/WGSL_BUILTINS_GENERATIVE.md`):

| Range | Owner |
|-------|-------|
| `[0..4]` | Engine-reserved (CPU-written) |
| `[5..132]` | Engine FFT bins — **stomped every audio frame** |
| `[133..255]` | Not engine data, safe to write, but **zeroed every frame** by `writeExtraBuffer` — nothing persists here ([`SHADER_UPGRADE_BATCH.md` §3b](SHADER_UPGRADE_BATCH.md)) |

```bash
npm run audit:extrabuffer
python3 scripts/audit_extrabuffer.py --files public/shaders/my-effect.wgsl
```

Fails on any WGSL **write** to `extraBuffer[i]` for `i` in `0..132` not in the
triage baseline. Reads are allowed. Dynamic-index writes are reported as
warnings (use `--strict` to fail).

The pre-commit gate (`wgsl_precommit_gate.py`) also runs this check on changed
compute shaders (baseline-aware).

### `audit_dead_sliders.py` — JSON params never read in WGSL

Compares `params` / `controls` uniform mappings against WGSL reads of
`u.zoom_params.x/y/z/w` (including alias and index forms).

```bash
npm run audit:dead-sliders
npm run audit:dead-sliders:generative   # faster swarm loop
python3 scripts/audit_dead_sliders.py --files my-shader-id
```

Writes `reports/dead_sliders_audit.{json,md}`. CI runs this in a **grace
period** (non-blocking) until the generative `x-meta.upgrade.params` pool is closed;
then flip to blocking.

### Generative batch completion checklist

Live upgrade law: [`docs/SHADER_UPGRADE_BATCH.md`](../docs/SHADER_UPGRADE_BATCH.md).
Each shader needs an Idea Card (2–4 native visual additions) **before** WGSL
edits. Bindings / ACES / sliders / naga are the floor, not the upgrade.

After each 8-shader upgrade batch:

1. `python3 scripts/wgsl_precommit_gate.py --files public/shaders/<batch>.wgsl`
   and `node scripts/verify-naga-wasm.mjs --files public/shaders/<batch>.wgsl`
2. `npm run audit:extrabuffer` (or `--files` on batch WGSL)
3. `npm run audit:dead-sliders -- --files <id1> <id2> …`
4. `node scripts/generate_shader_lists.js` + duplicate check
5. `npm run test:ci`

## Local pre-commit hook

Save this as `.git/hooks/pre-commit` (and `chmod +x .git/hooks/pre-commit`):

```bash
#!/bin/bash
set -e

# Run the WGSL gate against the merge base for the current branch.
BASE="origin/main"
python3 scripts/wgsl_precommit_gate.py --base "$BASE"
python3 scripts/audit_orphan_shader_defs.py --base "$BASE"
```

To use against `main` when on a feature branch:

```bash
BASE=$(git merge-base origin/main HEAD)
python3 scripts/wgsl_precommit_gate.py --base "$BASE"
```

## Shader definitions

`shader_definitions/<category>/<id>.json` must satisfy `src/contracts/shader_definition.schema.json` (`npm run verify:shader-definitions`, blocking in CI). Sliders are a single `params` array; swarm and provenance data live under `x-meta` (`x-meta.upgrade.params` is what used to be `updatedParams`). Batch PRs opened before the schema landed run `python3 scripts/migrate_shader_definitions.py --write` once after rebasing; it is idempotent and keeps each file's formatting. Format reference: [`docs/SHADER_TEMPLATES.md`](SHADER_TEMPLATES.md#definition-format).

## Source of truth

The immutable bind-group contract lives in:

- `scripts/bindgroup_checker.py` -> `EXPECTED_BINDINGS`
- `public/shaders/_template_canonical_compute.wgsl`
- `src/contracts/uniforms_layout.json` (Uniforms struct field meanings; gate: `npm run verify:uniforms`)

If a new renderer feature needs a different layout, update the checker and the
template together, then re-run the gate over the whole library.
