# NOTES — sonnet/batch-65 (index)

Ten second/third-pass shaders, five forks. Read in this order:

1. `COORDINATOR_REVIEW.md` — what the coordinator re-checked, per-shader table, open calls, findings outside the batch.
2. `COMMON.md` — the shared brief every fork worked from (rules changed since batch 64, saturated formula rows, verify commands).
3. `BRIEFS-forkA.md` .. `BRIEFS-forkE.md` — Idea Cards written before any WGSL edit, §12.1 interrogation, formula admission.
4. `NOTES-forkA.md` .. `NOTES-forkE.md` — per-file results: pixel % per idea alone, slider sweeps, timing, gates.

| fork | files |
|---|---|
| A | gen-bioluminescent-mycelial-nexus, gen-quasicrystal-iridescence |
| B | conv-fractal-kernel, spec-importance-sampled-bokeh |
| C | mirror-dimension, audio-voronoi-displacement |
| D | neon-edge-glow, luma-topography |
| E | pixel-tornado, chroma-vortex |

Batch closeout on the working tree (nothing committed): `wgsl_precommit_gate.py --files` 10/10, `verify-naga-wasm.mjs --files` 10/10,
`audit_dead_sliders.py` full run 0 new, `npm run build` exit 0 (regenerates `public/shader-search-index.json`), `npm run test:ci`
238 files / 2215 passed / 1 skipped, ledger recorded with `--ids=` for exactly the ten ids, `generate_shader_lists.js` run.
Still to do at commit time: `npm run build && npm run verify:clean-tree` on the COMMITTED tree (the search index must be committed).
