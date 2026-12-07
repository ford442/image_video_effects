# cload-sweep — STATE (resume from here)

Resume recipe: read this + LIST.md; `git fetch origin`; list PRs with head `opus/cload-sweep-*` (`gh api 'repos/ford442/image_video_effects/pulls?state=all&per_page=100'`);
resume at the first LIST row not "PR open"/"merged"/"deferred"/"excluded". Never redo a file in an open or merged PR.
Tools (gitignored, recreate if lost): agents/mr_render.mjs (= scripts/shader-minirender.mjs with executablePath
/opt/pw-browsers/chromium_headless_shell + repo playwright), agents/mr_ab_sweep.mjs (interleaved paired timing), agents/mr_cdiff.py.
Scratch: /tmp/claude-0/s/348013241724/scratchpad (headsrc/ = HEAD copies of the current chunk).

## Current
- chunk: 1 (LIST rows 11–30, files 1–20 of 267)
- branch: opus/cload-sweep-1 from origin/main 2c8ea00
- last gate results: (none yet)
- next action: forks f1–f10 running; then coordinator review of each file

## Chunk 1 per-file status
| file | fork | status |
|---|---|---|
| gen-aethereal-ferrofluid-chrono-core.wgsl | f1 | forked |
| fabric-zipper.wgsl | f1 | forked |
| complex-exponent-warp.wgsl | f2 | forked |
| gen-cyber-organic-void-mycelium-pulsar.wgsl | f2 | forked |
| gen-photonic-crystal-brain.wgsl | f3 | forked |
| gen-crystalline-nebula-weaver-forge.wgsl | f3 | forked |
| gen-astral-plasma-accretion-forge.wgsl | f4 | forked |
| gen-stellar-plasma-ouroboros.wgsl | f4 | forked |
| soft-vignette-bloom.wgsl | f5 | forked |
| crystalline-shatter.wgsl | f5 | forked |
| gen-magnetic-storm.wgsl | f6 | forked |
| vhs-chroma-bleed.wgsl | f6 | forked |
| gen-fractal-neuro-mycelium-lattice.wgsl | f7 | forked |
| tornado-vortex.wgsl | f7 | forked |
| neural-raymarcher-gabor.wgsl | f8 | forked |
| poincare-tile.wgsl | f8 | forked |
| gen-singularity-forge-blackbody.wgsl | f9 | forked |
| gen-radiant-quantum-crystalline-forge.wgsl | f9 | forked |
| gen-biomechanical-hive-julia.wgsl | f10 | forked |
| spec-cooperative-edge-linking.wgsl | f10 | forked |
