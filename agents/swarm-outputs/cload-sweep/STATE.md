# cload-sweep — STATE (resume from here)

Resume recipe: read this + LIST.md; `git fetch origin`; list PRs with head `opus/cload-sweep-*` (`gh api 'repos/ford442/image_video_effects/pulls?state=all&per_page=100'`);
resume at the first LIST row not "PR open"/"merged"/"deferred"/"excluded". Never redo a file in an open or merged PR.
Tools (gitignored, recreate if lost): agents/mr_render.mjs (= scripts/shader-minirender.mjs with executablePath
/opt/pw-browsers/chromium_headless_shell + repo playwright), agents/mr_ab_sweep.mjs (interleaved paired timing), agents/mr_cdiff.py.
Scratch: /tmp/claude-0/s/348013241724/scratchpad (headsrc/ = HEAD copies of the current chunk).

## Current
- chunk 1: PR #1786 open (opus/cload-sweep-1) — all 20 gated; coordinator review in chunk-1/COORDINATOR_REVIEW.md
- last gate results (chunk 1): rg 20/20 ≥1; precommit 20/20; naga-wasm 20/20; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11;
  vitest 238/238; typecheck 0; lint 0 err / 100 warn; build OK; timing all ≤1.20x (vhs trimmed from 1.36x)
- NOTE: upgrades:record MUST use --ids=<chunk ids> (without it, it credits every unrecorded catalog change to the sweep)
- A.a negative-key registry (history marker ranges in use; new forks pick a free band): (-1,0) neural-raymarcher-gabor, poincare-tile, hyb-chromatic-circuit, chrono-kinetic(heat); (-3,-2] crystal-mosaic; (-5,-4] koch-snowflake + spec-quaternion-julia; -7-E crystal-illuminator; -12-E neuro-lace; temporal-frequency-decomposition A.a<=0 (check)
- NOTE: LIST.md/STATE.md also live on each later chunk branch (branched from main); on conflict take the newer copy
- chunk 2: branch opus/cload-sweep-2 from origin/main acb0cb2 (LIST rows 31–50); forks c2f1–c2f10 launched
- all chunk-2 forks reported: 18 done, 1 excluded (fractal-image-surf), 1 deferred (gen-quantum-mycelium)
- chunk 2: PR #1787 open (opus/cload-sweep-2) — 18 gated; coordinator review in chunk-2/COORDINATOR_REVIEW.md
  gates: rg 18/18 ≥1; precommit 18/18; naga-wasm PASS; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11;
  vitest 238/238 (2215); typecheck 0; lint 0 err / 100 warn; build OK; timing ≤1.29 except neuro-lace ~1.3 (1.28–1.35)
- LESSON (chunk 2): reprojected / long holds smear at the harness's 10 fps step — always run the NOFB-isolated read at
  BOTH 60 fps (tEnd 0.66) and 10 fps (tEnd 4.0) steps; holds ≥0.98/frame are too long; keep the trace out of A when a
  brightness gate compares C with the current frame (crystal-refraction / neuro-lace pattern)
- chunk 3: branch opus/cload-sweep-3 from origin/main acb0cb2 (LIST rows 51–70); COMMON in chunk-3/; HEAD copies in <S>/headsrc3/;
  forks c3f1–c3f10 launched (2 files each, A.a free bands per fork listed in chunk-3/COMMON.md)
- chunk 3: PR #1788 open (opus/cload-sweep-3) — 20 gated; review in chunk-3/COORDINATOR_REVIEW.md; timing all ≤1.26
  coordinator fixes: hyperbolic-dreamweaver-julia read rewritten (generic body mix -> dream-thread afterimage); pixel-explode band -> (-41,-40]
- A.a bands used in chunk 3: (-21,-20] f1 (tesseract -20..-20.49, neon -20.5..-20.99), (-23,-22] f2, (-25,-24] f3, (-27,-26] f4,
  (-29,-28] f5 loom, (-31,-30] f6, (-33,-32] f7 dispersion, (-35,-34] f8, (-37,-36] f9 bismuth (A.w), (-39,-38] particle_dreams, (-41,-40] pixel-explode
  -> chunk 4 forks: use (-43,-42] .. (-61,-60] (two per fork pair: fork N gets (-41-2N, -40-2N]) or split a band in halves per file
- LESSON (chunk 3): the loom's real-time decay (frame clock in a spare A channel) beats per-frame k when a channel is free
- chunk 4: branch opus/cload-sweep-4 from origin/main acb0cb2 (LIST rows 71–90: 17 files; 72/83/87 excluded at freeze);
  COMMON in chunk-4/; HEAD copies in <S>/headsrc4/; forks c4f1–c4f9 launched (bands per file in chunk-4/COMMON.md)
- chunk 4: all 9 forks done; all 17 files committed+pushed (last b3cc3e2); main has no overlap (checked vs acb0cb2..origin/main)
- chunks 1–3 (#1786, #1787, #1788): merged into main 2026-12-07
- chunk 4: PR open #1790 (opus/cload-sweep-4); gates: rg 17/17 ≥1; precommit 17/17; naga-wasm 17/17; dead sliders PASS; extraBuffer PASS; verify:shaders:fix 11/11; ledger 17; vitest 2215; tc 0; lint 0/100; build OK
  coordinator fixes: origami real-time fade (A.b clock); temporal-rgb-ghost halo 4->2 taps (1.33/1.36 -> 1.24)
- chunk 4 MISSED rows 91–93 (frozen as chunk 4): gen-radiant-chrono-glass-nautilus, ink-dispersion-guided, scan-distort-gpt52.
  Added to #1790 (branch merged origin/main 74a15b1 first). Forks c4f10 (nautilus, ink; bands (-61,-60]/(-62,-61]) and
  c4f11 (scan-distort; (-63,-62]) launched; addendum in chunk-4/COMMON.md; defs <S>/chunk4x-defs.txt; HEAD copies in headsrc4.
  After they report: commit, coordinator review (coord4x), gates, PR retitle to files 61–80 of 267, LIST rows 91–93.
- chunk 5 prepared (rows 94–114, 20 files, files 81–100): <S>/chunk5.txt, chunk5-defs.txt (galaxy → galaxy-sim.json),
  headsrc5/ from origin/main 74a15b1, <S>/COMMON5.md draft (bands (-65,-64]..(-84,-83]). Branch opus/cload-sweep-5 not yet created.
- next action: finish chunk-4 extras, then branch opus/cload-sweep-5 from fresh origin/main, copy COMMON5 → chunk-5/COMMON.md, launch c5f1–c5f10

## Chunk 1 per-file status
| file | fork | status |
|---|---|---|
| gen-aethereal-ferrofluid-chrono-core.wgsl | f1 | PR #1786 |
| fabric-zipper.wgsl | f1 | PR #1786 |
| complex-exponent-warp.wgsl | f2 | PR #1786 |
| gen-cyber-organic-void-mycelium-pulsar.wgsl | f2 | PR #1786 |
| gen-photonic-crystal-brain.wgsl | f3 | PR #1786 |
| gen-crystalline-nebula-weaver-forge.wgsl | f3 | PR #1786 |
| gen-astral-plasma-accretion-forge.wgsl | f4 | PR #1786 |
| gen-stellar-plasma-ouroboros.wgsl | f4 | PR #1786 |
| soft-vignette-bloom.wgsl | f5 | PR #1786 |
| crystalline-shatter.wgsl | f5 | PR #1786 |
| gen-magnetic-storm.wgsl | f6 | PR #1786 |
| vhs-chroma-bleed.wgsl | f6 | PR #1786 |
| gen-fractal-neuro-mycelium-lattice.wgsl | f7 | PR #1786 |
| tornado-vortex.wgsl | f7 | PR #1786 |
| neural-raymarcher-gabor.wgsl | f8 | PR #1786 |
| poincare-tile.wgsl | f8 | PR #1786 |
| gen-singularity-forge-blackbody.wgsl | f9 | PR #1786 |
| gen-radiant-quantum-crystalline-forge.wgsl | f9 | PR #1786 |
| gen-biomechanical-hive-julia.wgsl | f10 | PR #1786 |
| spec-cooperative-edge-linking.wgsl | f10 | PR #1786 |

## Chunk 2 per-file status
| file | fork | status |
|---|---|---|
| gen-neon-lotus.wgsl | f1 | fork done (bead glint wake; receptacle thermogenesis) — CHECK: white foreign C lingers 12.9% px at f6; read 0% at defaults (static scene) |
| gen-quantum-resonance-lattice.wgsl | f1 | fork done (spontaneous-emission flashes; radiative-decay afterglow) — CHECK brightness (+0.04 meanL, T600 +0.06) + re-time |
| hyb-chromatic-circuit.wgsl | f2 | fork done (RC discharge tail, charge in A.a<0; thermal-relief spokes) — awaiting coord review |
| gen-chrono-kinetic-fractal-engine.wgsl | f2 | fork done (pallet-strike afterglow, heat in A.a<0; perlage) — awaiting coord review; HEAD flat-pink camera-in-geometry at t≈3.9 (open call) |
| tensor-flow-sculpting.wgsl | f3 | fork done (viscoplastic creep, warp field in A; craze whitening) — read weak on stills (video-visible); TIMING borderline 1.22–1.33: re-time/trim |
| spec-quaternion-julia.wgsl | f3 | fork done (chronophotographic slice echo, A.a band [-5,-4] = koch band; 4D contour lines) — read weak |
| crystal-illuminator.wgsl | f4 | fork done (phosphorescence after the lamp, A.a=-7-E; birefringent doubling) — CHECK read strength w/ moving lamp (51.9% px, +0.03 L) |
| gen-sentient-holographic-neuro-lace-matrix.wgsl | f4 | fork done (Hebbian potentiation trace, A.a=-12-E; rainbow-hologram highlights) — re-time |
| cosmic-web-structure.wgsl | f5 | fork done (shock-heated wake; ICM X-ray halo) — read weak (0.5% px) |
| fractal-image-surf.wgsl | f5 | excluded — no native read (foam-lace hold never wins on a still photo: 0% px at all settings) |
| gen-celestial-nanite-swarm-nebula.wgsl | f6 | fork done (sync-flash afterimage; beacon-star occultation) — awaiting coord review |
| gen-quantum-mycelium.wgsl | f6 | deferred — HEAD needs 2 rescues (white-noise fbm speckle; camera inside threads) that cost 1.98x HEAD and repaint 100% px; fork work saved as chunk-2/deferred-gen-quantum-mycelium.patch; Noah call |
| vortex.wgsl | f7 | fork done (dye-trace wake, upstream C read; entrained air bubbles) — awaiting coord review |
| multi-fractal-compositor.wgsl | f7 | fork done (monitor-feedback zoom trails; inner-frame drop shadow) — awaiting coord review + re-time |
| gen-phyllotaxis-galaxy-spiral.wgsl | f8 | fork done (supernova decline tail, A.a=alpha+2 tag; stellar bar) — awaiting coord review |
| crystal-refraction.wgsl | f8 | fork done (scintillation; pinpoint inclusions + feather) — RE-TIME (1.24–1.28) |
| crystal-mosaic.wgsl | f9 | fork done (lingering glints, state A.a in (-3,-2]; came shadows) — awaiting coord review |
| gen-koch-snowflake-storm.wgsl | f9 | fork done (spindrift plumes, A.a in (-5,-4]; tumbling-plate glints) — awaiting coord review + RE-TIME (near cap) |
| temporal-frequency-decomposition.wgsl | f10 | fork done (analyser peak-hold, A.a<0; isochrone contours) — awaiting coord review |
| conv-structure-tensor-flow.wgsl | f10 | fork done (IBFV dye advection; Shi–Tomasi corner pins) — CHECK still-photo smear (read 69% px; fine texture −5%) |
