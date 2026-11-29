# COORDINATOR REVIEW — sonnet/batch-61 (2026-11-29)

Branch `sonnet/batch-61` from origin/main 2cc2164c, worktree `/root/iv-sonnet-batch-61`. Five forks (A optics, B chroma/shatter,
C julia/depth zoom, D singularity pair, E koch) + coordinator (optical-flow-tracer) + one review round (D) + two coordinator touches.
All numbers are SwiftShader. No real-GPU visual QA.

## Verdict per file

| file | verdict | new ideas (§12.2 row) | default look vs HEAD | cost vs HEAD |
|---|---|---|---|---|
| radial-rgb | pass | axial colour fringing; back-element ghost (§12.2F Lens-flare ghosts) | 25% px (half-texel rescue is 16%) | ~1.0-1.2x |
| anamorphic-flare | pass | front-element dirt; cylinder-element striae | ~half the px (rescue alone 28%) | ~1.0x |
| magnetic-chroma | pass | dipole flux lines; colour-purity error | 32% px | ~1.1x |
| crystalline-shatter | pass | chamfered shard edges; impact star | 61% px, loud | ~1.0-1.1x |
| hyperbolic-dreamweaver-julia | pass, rim speckle open | warp-and-weft orbit-trap threads (§12.2E); closest-approach halo | framing rescue: body ~7x larger | ~1.0-1.2x |
| volumetric-depth-zoom | pass | purple/green fringes on defocused slices; focus breathing | 60% px (stripe rescue) | ~1.2x (min ratio 1.4) |
| gen-singularity-forge-blackbody | pass | lensed far-side disk arc; Keplerian-sheared lanes | wholly new (whiteout rescue) | ~0.75x |
| gen-luminescent-singularity-loom | pass, faint dither open | spun-yarn ply twist; singularity key light (§12.2F soft inverse-square) | large; far threads dimmer, meanA .56 -> .44 | p25 1.1-1.6x, paired median 1.10-1.45x |
| optical-flow-tracer | hygiene | none (ACES only, as asked) | every px tone-mapped, meanL .31 -> .43 | ~1.0x |
| gen-koch-snowflake-storm | pass | Koch frost etch; parhelia | wholly new (restore of batch-27 text) | ~1.2x paired median (one loaded run read 1.6x) |

Saved params byte-exact on all ten; every earlier `Ideas:` item kept; A packing unchanged; no B store; no extraBuffer writes.

## Coordinator touches after the forks
- anamorphic-flare: dirt falloffs tightened (exp(-3.2d)->exp(-6d), streak -9->-18, gain .42->.36); the motes read as rain. They now move ~1.9% px
  (>2/255, 768x448) instead of fork A's 3.6%.
- optical-flow-tracer: see NOTES.md.
- Tried compressing julia's step-count hue to calm rim speckle: no visible change, reverted. Likely the RGB-split refraction on noisy rim normals (not proven).

## Regression found (fork E, confirmed by coordinator)
`9b5cd56e` (google-labs-jules[bot], 2026-11-09, merged via #1658) rolled 22 shader files from opus/batch-27 + sonnet/batch-28 back to
older text and deleted their notes. 16 are unchanged since: cyber-lattice-bilateral, dimension-slicer, gen-fractal-clockwork,
gen-koch-snowflake-storm, gen-prismatic-mobius-helix, interactive-fisheye, interactive-origami-coupled, multi-fractal-compositor-lens,
murmuration-flock, murmuration-render, page-curl-interactive, quantum-fractal, spec-bicubic-crystal, voronoi-chaos,
voronoi-faceted-glass, vortex-prism. 6 were edited later: echo-trace, generative-psy-swirls, prismatic-3d-compositor,
prismatic-feedback-loop, spatio-temporal-3d-conv, temporal-frequency-decomposition (whether the lost work came back: not checked).
Only koch is restored here. The commit title mentions rotate/float errors, so check each file compiles before restoring others.

## Open calls for the user
- Loud default changes: forge, koch, julia, shatter, depth zoom; optical-flow-tracer brightens every photo (that is what ACES does).
- optical-flow-tracer: `upgraded-rgba` drop of 2026-11-22 reversed; ~0.6 pt more false-motion alpha on frozen scenes (1.6 pt at 160 frames);
  Blend 0 is permanently black (pre-existing).
- Loom and depth zoom sit near or over the 1.3x cap on some metrics. Shared box; timings are noisy (HEAD-copy controls 0.8-1.3x).
- julia rim speckle; loom faint far-field dither; depth zoom clock rings dominate (HEAD look); anamorphic spiral ray web dominates (HEAD);
  radial-rgb radial terms are elliptical on 16:9 (HEAD); koch snow flakes read large and blobby (restored batch-27 content).
- crystalline-shatter alpha is 1 despite its `semantic-alpha` tag; bass scales the cell grid from the top-left.
- `textureLoad(readDepthTexture, coord)` with a canvas-sized depth texture (resources.ts) reads a crop below render scale 1; fixed in
  crystalline-shatter only. Fork B's grep says ~240 other shaders match the pattern (not audited).

## Gates (final tree, uncommitted)
- verify:shaders:fix 11/11 (removed koch from prelude_migration pending)
- npm run build ok; test:ci 233 files, 2125 passed + 1 skipped; verify:toolchain-foundation 13/13
- upgrades:record: 9 upgraded; optical-flow-tracer recorded as hygiene
- NOT run: verify:clean-tree (needs a committed tree) -> run `npm run build && npm run verify:clean-tree` after committing, before push
- Final renders (t=4, t=17, 10 files): NaN 0, no validation errors
