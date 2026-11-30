# sonnet/batch-59 — coordinator review (2026-11-29)

Branch `sonnet/batch-59`, worktree `/root/iv-sonnet-batch-59`, from origin/main ab23d78c. All ten were 2nd+ pass.
All renders and timings are SwiftShader. **No real-GPU visual QA.**

## Verdicts
Renders HEAD vs new at 512x288: defaults at two times, and sliders at 85% with held pointer, loud audio and clicks.
meanL is the coordinator's default t=4 render. Cost is new / HEAD at 256², defaults, paired median, with a byte-identical
HEAD copy as control (control ran 0.97–1.08; load 8–19 because another session was also rendering).

| id | verdict | meanL HEAD → new | cost vs HEAD |
|---|---|---|---|
| conv-structure-tensor-flow | pass | .359 → .349 | 1.08 (control 1.07) |
| spec-cooperative-edge-linking | pass | .343 → .344 | 1.17 and 1.24 over two runs |
| complex-exponent-warp | pass | .352 → .353 | 1.30 · 1.10 · 1.28 · 1.25 |
| vortex | pass after review round | .478 → .480 | 1.02 |
| cosmic-web-structure | pass (loud default change, rescue) | .263 → .236 | 0.91 |
| mycelium-network | pass (loud default change, rescue) | .043 → .053 | 1.28 · 1.29 · 1.25 · 1.31 |
| gen-showcase-crystalline-pulse | pass (loud default change, rescue) | .106 → .105 | 1.00 |
| gen-quantum-resonance-lattice | pass (loud default change, rescue) | .191 → .196 | 1.08 |
| gen-fractal-neuro-mycelium-lattice | pass, **user call: picture is wholly different** | .563 → .224 | 1.01 |
| gen-quantum-mycelial-neural-web | pass after review round; **high-slider cost** | .050 → .104 | 1.11 defaults; 3.4–3.6 at 85%/max |

Quiet-machine re-time on the merged tree (load 1–6), paired median over two rounds, same 256² setup; this supersedes the
loaded-machine figures above for these four. All are under the 1.3× cap, mycelium closest (one neural-web round hit 1.31):
exponent warp 1.17 · 1.15, mycelium 1.29 · 1.22, neural web 1.15 · 1.31, edge linker 1.19 · 1.19.

## Review round (what was sent back)
- vortex: new funnel glints read as round white smudges → faint arcs along the funnel wall (peak 0.30–0.38 → 0.10–0.12).
- gen-quantum-mycelial-neural-web: bounding ball sliced growth tips into flat colour blocks → rounded caps; heavy pixel
  static at high density/entanglement (march overshoot) → shorter steps, up to 184 iterations at high sliders only.

## Open calls for the user
1. **Neuro lattice** (`gen-fractal-neuro-mycelium-lattice`): HEAD rendered as a flat cyan wash with stair-step bands
   (closed Voronoi-wall foam, camera inside geometry). The rescue rebuilds the geometry as fibres on the Voronoi edges,
   relights it, restyles the node spheres and lowers steps 100 → 64. It also removes an earlier `uv.y` negation that
   mirrored pointer and picture. Largest departure in the batch; revert this file if the old wash was wanted.
2. Other loud default changes from rescues: crystalline pulse (grey smears → faceted crystals), mycelium (flat slats →
   connected, greener network), neural web (three lone fibres → colony), resonance lattice (nodes no longer sliced, denser),
   exponent warp (colour split now covers the frame), vortex (visibly swirls).
3. `cosmic-web-structure`: smooth photo areas (sky) now go dark, because the old tint there was quantisation noise read as
   structure. Textured input keeps its brightness (.303 → .318 on the synthetic textured source). Lowering the
   gradient-energy gate brings back tint and banding.
4. Neural web at high sliders costs ~0.7–0.8 s per 256² frame here vs ~0.26 s at defaults. Capping iterations saves
   10–20% and raises grain from ~1.7% to ~2.6% of pixels.
5. `spec-cooperative-edge-linking`: the thread-race fix was shown with a CPU simulation only (SwiftShader runs the
   workgroup sequentially). Edges read as a paler two-tone seam; linking is still per 16×16 tile.
6. Left as HEAD: warp fog dims near pixels (probably authored for 1 = near); crystalline pulse `x-meta` defaults disagree
   with `params`; neural web JSON claims `subsurface-scattering` it lacks and passes input depth through on misses;
   resonance spacing slider is double-scaled; cosmic pointer pinwheel; neuro lattice very bright at Audio Reactivity 3
   with loud audio.

## Gates (tree merged with main 547abed1)
- `npm run verify:shaders`: 11/11 · `npm run build`: ok · `npm run verify:clean-tree`: ok ·
  `npm run verify:toolchain-foundation`: 13/13
- `npm run test:ci`: 233/233 files, 2125 passed, 1 skipped. An earlier run on the 676bb857 merge had two
  `RendererManager` device-loss failures (known load flake; 56/56 alone); the batch changes nothing under `src/`.
- Before the merge: coordinator extreme-input sweep, 40 renders (min/max sliders, held pointer, ripples, loud audio,
  t=0 / t=300, square size): 0 NaN, 0 validation errors. The ten WGSL files did not change in the merge.
- First merge (676bb857) conflicted only in `public/shader-search-index.json`: took main's copy, overlaid this batch's entries, regenerated
  (1419 entries, all embeddings reused). The second merge (547abed1) was clean.
- Saved `params` identical on all ten. No new writes to extraBuffer or dataTextureB. No new §12.2 row appears on more
  than one file.
- `upgrades:record --ids=…`: ten recorded. Thumbnails are stale until refreshed on a GPU machine.
