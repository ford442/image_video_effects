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
- billing fixed (user); f1 retry alive; f2–f10 relaunched.
- all 10 forks reported (20/20 files committed on branch, pending coordinator review).
- next action: coordinator review of all 20 (renders, N vs N-1, zero-C, re-time); strengthen-or-justify weak C reads: tornado-vortex, ferrofluid-chrono-core, fabric-zipper, (accretion-forge); then chunk gates + PR

## Chunk 1 per-file status
| file | fork | status |
|---|---|---|
| gen-aethereal-ferrofluid-chrono-core.wgsl | f1 | fork done (strike-ember trail; magnetic remanence) — C-read idea WEAK (0.1–0.2% px): coord review |
| fabric-zipper.wgsl | f1 | fork done (shutter drag; frayed weft whiskers) — C-read idea WEAK (0% px at still pointer, shows when dragging): coord review |
| complex-exponent-warp.wgsl | f2 | fork done (echo of iterated map; phase hue) — awaiting coord review |
| gen-cyber-organic-void-mycelium-pulsar.wgsl | f2 | fork done (sweep phosphor; tip glow) — awaiting coord review |
| gen-photonic-crystal-brain.wgsl | f3 | fork done (persistent-phosphor afterglow streaks, flight-reprojected; nodal regeneration flash) — awaiting coord review + re-time |
| gen-crystalline-nebula-weaver-forge.wgsl | f3 | fork done (thermoluminescent afterglow; Bok-globule dust) — awaiting coord review |
| gen-astral-plasma-accretion-forge.wgsl | f4 | fork done (orbital cooling tails, Keplerian reprojection; ISCO hot-spot) — tails small (0.6% px): coord review |
| gen-stellar-plasma-ouroboros.wgsl | f4 | fork done (annealing-glass afterglow; coronal loops) — awaiting coord review |
| soft-vignette-bloom.wgsl | f5 | fork done (highlight lag; veiling glare) — awaiting coord review |
| crystalline-shatter.wgsl | f5 | fork done (fractoluminescent afterglow; Hertzian cone) — awaiting coord review |
| gen-magnetic-storm.wgsl | f6 | fork done (westward-surge afterglow; theta arc) — awaiting coord review |
| vhs-chroma-bleed.wgsl | f6 | fork done (recursive chroma NR; luma streaking) — awaiting coord review |
| gen-fractal-neuro-mycelium-lattice.wgsl | f7 | fork done (looming spike afterglow; volley field-potential haze) — awaiting coord review + re-time |
| tornado-vortex.wgsl | f7 | fork done (wall-cloud base; lofted-debris wake) — C-read idea WEAK at defaults (0.1% px): coord review must strengthen or justify |
| neural-raymarcher-gabor.wgsl | f8 | fork done (axonal calcium tail; integrate-and-fire somata; trace in A.a<0) — awaiting coord review + re-time |
| poincare-tile.wgsl | f8 | fork done (isometry wake; tile-generation steps) — awaiting coord review |
| gen-singularity-forge-blackbody.wgsl | f9 | fork done (synchrotron-cooling jet outflow, upstream read; Doppler-boosted photon ring) — awaiting coord review |
| gen-radiant-quantum-crystalline-forge.wgsl | f9 | fork done (cooling spall streaks; temper-colour bands) — awaiting coord review + re-time |
| gen-biomechanical-hive-julia.wgsl | f10 | fork done (luciferin afterglow, reprojected; haemolymph feed lines) — awaiting coord review + re-time |
| spec-cooperative-edge-linking.wgsl | f10 | fork done (event-camera contour events; junction nodes) — awaiting coord review |
