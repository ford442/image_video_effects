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
- 2026-12-07: first launch of forks f1–f10 all died on an API billing error (HTTP 403 oauth_org_not_allowed) before any edit; tree clean.
- next action: probe retry of f1 running; if it works relaunch f2–f10, else stop and report the billing block

## Chunk 1 per-file status
| file | fork | status |
|---|---|---|
| gen-aethereal-ferrofluid-chrono-core.wgsl | f1 | forked (retry) |
| fabric-zipper.wgsl | f1 | forked (retry) |
| complex-exponent-warp.wgsl | f2 | todo (fork died: API error) |
| gen-cyber-organic-void-mycelium-pulsar.wgsl | f2 | todo (fork died: API error) |
| gen-photonic-crystal-brain.wgsl | f3 | todo (fork died: API error) |
| gen-crystalline-nebula-weaver-forge.wgsl | f3 | todo (fork died: API error) |
| gen-astral-plasma-accretion-forge.wgsl | f4 | todo (fork died: API error) |
| gen-stellar-plasma-ouroboros.wgsl | f4 | todo (fork died: API error) |
| soft-vignette-bloom.wgsl | f5 | todo (fork died: API error) |
| crystalline-shatter.wgsl | f5 | todo (fork died: API error) |
| gen-magnetic-storm.wgsl | f6 | todo (fork died: API error) |
| vhs-chroma-bleed.wgsl | f6 | todo (fork died: API error) |
| gen-fractal-neuro-mycelium-lattice.wgsl | f7 | todo (fork died: API error) |
| tornado-vortex.wgsl | f7 | todo (fork died: API error) |
| neural-raymarcher-gabor.wgsl | f8 | todo (fork died: API error) |
| poincare-tile.wgsl | f8 | todo (fork died: API error) |
| gen-singularity-forge-blackbody.wgsl | f9 | todo (fork died: API error) |
| gen-radiant-quantum-crystalline-forge.wgsl | f9 | todo (fork died: API error) |
| gen-biomechanical-hive-julia.wgsl | f10 | todo (fork died: API error) |
| spec-cooperative-edge-linking.wgsl | f10 | todo (fork died: API error) |
