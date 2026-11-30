# NOTES — fork E (gen-koch-snowflake-storm)

Files: `public/shaders/gen-koch-snowflake-storm.wgsl`, `shader_definitions/generative/gen-koch-snowflake-storm.json`
(description only; params byte-exact).

## Regression found
`9b5cd56e` (google-labs-jules[bot], 2026-11-09, merged via PR #1658) put this file back to its pre-batch-27 text.
It touched 22 shader files from opus/batch-27 + sonnet/batch-28 and deleted their notes; 16 of them have not been
edited since (cyber-lattice-bilateral, dimension-slicer, gen-fractal-clockwork, gen-koch-snowflake-storm,
gen-prismatic-mobius-helix, interactive-fisheye, interactive-origami-coupled, multi-fractal-compositor-lens,
murmuration-flock, murmuration-render, page-curl-interactive, quantum-fractal, spec-bicubic-crystal, voronoi-chaos,
voronoi-faceted-glass, vortex-prism). Only koch was inspected diff by diff and restored here.

## Rescues
- R0 restored `001c634d`: storm sky, parallax snowfall, rime feathers, thundersnow, prelude include.
  HEAD meanL .886 / std .027 → .262 / .214.
- R1 glow cut-outs: `edge` = |min over shapes of d/size| (continuous). HEAD and the restored file both showed
  straight-edged wedges where a child won over its parent.
- R2 pointer/click y mirrored: HEAD with held mouse at top (y .1) put flakes at storage row 93/224, at bottom (y .9)
  at row 180 (row 0 = screen bottom). Now 178 / 91. Ripple at uv (.3,.2) now centres in the upper screen.
- R3 `pow(negative, 2.0)` in `iceHalo` → multiply (SwiftShader gave no NaN; WGSL leaves it indeterminate).
- R4 thunder flicker: full-frame meanL .38↔.59 at ~5.9 Hz (bass .9) → `0.8 + 0.2*sin(9t)` (1.4 Hz).
- R5 alpha includes snow coverage (meanA .074 → .087 together with idea 7).

## Ideas
6. Koch generator frost etch — `kochEtch()` + loop block. Groove + lit lip, generations 2→4 by Recursion Depth
   (3 at default). Alone moves 1.6 % of pixels (>2/255) at 768x448, max delta .51: small area, clearly legible.
7. Parhelia — loop block after the halo. Alone moves 4.3 % rgb (3.0 % >8/255), 2.1 % alpha, max delta .66.

A packing: ACES display RGBA (unchanged); C not read. Saved params unchanged.

## Measurements (SwiftShader, no visual-QA claim)
- vs HEAD: 99.3 % pixels move (the restore); vs `001c634d`: 15.6 %. meanL .886 → .272, meanA .074 → .087.
- Sliders 0→1 (% pixels >2/255, 384x224): Turbulence 56, Recursion Depth 9.1 (def→1 only 2.6: gen 4 is near
  pixel size here), Snowflake Count 44, Dispersion 96.
- NaN 0 and no validation errors across defaults, all-0, all-1, pointer corners, ripple, t=600.
- Loud audio (1,1,1): thundersnow brightens the sky to meanL .67 (existing idea); flakes stay legible.
- Timing (mr_ab, load average 32-48): final, 150 cycles @192: paired median 1.32x HEAD (HEAD copy 1.05,
  `001c634d` 1.05); p25 1.47x (control 1.06, `001c634d` 1.13). So about 1.25x over the restored file and at or
  over the 1.3x cap against HEAD. Re-time on a quiet box.
- Gates: precommit 1/1, naga-wasm 1/1, dead sliders 1 def scanned / 0 new, extrabuffer PASS.

## For the coordinator
- `src/contracts/prelude_migration.json` still lists the id as pending (the revert re-added it) →
  `npm run verify:shaders:fix`.
- `upgrades:record --ids=gen-koch-snowflake-storm`.
