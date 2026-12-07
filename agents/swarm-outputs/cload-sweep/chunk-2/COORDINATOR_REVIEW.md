# Coordinator review — opus/cload-sweep-2 (LIST rows 31–50, files 21–40 of 267)

**Method.** Every file was rendered at HEAD and at NEW (SwiftShader, 256²) with `agents/mr_render.mjs`, using the saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1:
- frames 40 vs 39 at a 0.1 s step;
- frame 1 with zero C;
- a magenta foreign seed in C at frame 3;
- T0 = 600 with loud audio (1,1,1), mouse down.

Every flagged file was also checked with the read isolated (NOFB=1 keeps C zero), at a 60 fps step (40 frames, tEnd 0.66) and at the harness's 10 fps step.

**Timing.** `agents/mr_ab_sweep.mjs` is interleaved, 10–16 rounds × 4 frames, and reports the paired median against HEAD. A byte-identical HEAD copy serves as the noise control: it reads 0.96–1.10.

Panels are in the scratchpad and not committed.

## Verdicts

| # | file | C-read idea | other ideas | rescue | verdict |
|---|------|-------------|-------------|--------|---------|
| 21 | gen-neon-lotus | bead glint wake: rolling beads drag a short glint comet | receptacle thermogenesis | none | PASS |
| 22 | gen-quantum-resonance-lattice | radiative-decay afterglow: looming-reprojected, §12.9 I per-channel lag | spontaneous-emission flashes | none | PASS (brighter, see open call 2) |
| 23 | hyb-chromatic-circuit | RC discharge tail behind each packet | thermal-relief spokes | none | PASS |
| 24 | gen-chrono-kinetic-fractal-engine | pallet-strike afterglow: struck steel cools red | perlage graining | none | PASS |
| 25 | tensor-flow-sculpting | viscoplastic creep: released dents creep back, read from the stored warp field | craze whitening | none | PASS (weak at defaults) |
| 26 | spec-quaternion-julia | chronophotographic slice echo | fourth-dimension contour lines | none | PASS (weak, dark scene) |
| 27 | crystal-illuminator | phosphorescence after the lamp: excitation kept in A.a | birefringent doubling | none | PASS |
| 28 | gen-sentient-holographic-neuro-lace-matrix | Hebbian potentiation trace: bead excitation in A.a, camera-reprojected | rainbow-hologram highlights | none | PASS after coordinator fixes |
| 29 | cosmic-web-structure | shock-heated wake behind the accretion fronts | intracluster-medium X-ray halo | none | PASS |
| 30 | gen-celestial-nanite-swarm-nebula | sync-flash afterimage: per-channel lag | beacon-star occultation | none | PASS |
| 31 | vortex | dye-trace wake: C read one step upstream | entrained air bubbles | none | PASS |
| 32 | multi-fractal-compositor | monitor-feedback zoom trails: one zoom step toward the centre, motion-masked | inner-frame drop shadow | none | PASS |
| 33 | gen-phyllotaxis-galaxy-spiral | supernova decline tail: co-rotating, reddening, §12.9 I | stellar bar at its own pattern speed | none | PASS after coordinator fix |
| 34 | crystal-refraction | scintillation: glints only where the picture changed, §12.9 I motion mask | pinpoint inclusions and a feather | none (HEAD's earlier "Rescued:" kept verbatim) | PASS after coordinator trims |
| 35 | crystal-mosaic | lingering glints | came shadows under the cursor lamp | none | PASS |
| 36 | gen-koch-snowflake-storm | spindrift plumes: wind strips ice off the flake edges | tumbling-plate glints | none | PASS |
| 37 | temporal-frequency-decomposition | analyser peak-hold: tone level in A.a, held ×0.92 | isochrone contours | none | PASS (checked with the ring harness) |
| 38 | conv-structure-tensor-flow | IBFV dye advection: van Wijk, 1.5 px along the contour tangent | Shi–Tomasi corner pins | none | PASS (see open call 6) |
| — | fractal-image-surf | — | — | — | **excluded — no native read**. The fork found no subject-native temporal idea; the file is restored to HEAD. |
| — | gen-quantum-mycelium | — | — | rescue needed | **deferred**. HEAD renders flat or broken geometry. Fixing it (fbm noise, a coherent march) costs about 1.98x HEAD on its own, and the read adds nothing (1.00x over the rescue). The work is saved in `deferred-gen-quantum-mycelium.patch`. **Decision requested:** accept a ~2x rescue, or ask for a cheaper one. |

## Coordinator fixes

### gen-sentient-holographic-neuro-lace-matrix

**Problem.** At the 10 fps step the isolated read changed 36% of pixels (>4/255) and smeared tan blocks in the top-right lace. The cause: the reprojection assumes one 60 fps step, so at low fps the excitation chain advected E onto the wrong strands. Each wrong strand then passed the brightness gate, because its own gold had raised its brightness.

**Fix.**
- A now keeps the trace-free colour; the gold goes to writeTexture only.
- The surface gate is tighter: |log L ratio| 0.15–0.4. It now uses a max/min ratio instead of `log()`.
- Decay is ×0.8 per frame instead of ×0.9.
- The trace gain is raised to keep it visible at 60 fps.

**Result.** At 10 fps the isolated read changes 8.3% of pixels, with no blocks. At 60 fps it changes 0.8%.

**Cost.**
- The reprojection now runs at the hit, so only a pixel coordinate stays live.
- The history load is skipped on strands that are half lost in the fog.
- The spectrum uses two linear ramps (no `exp`/`pow`).
- Final cost is 1.28–1.35 across runs, with the HEAD copy at 0.97–1.07. That is the "~1.3" edge.
- Bisect: the history load is about +0.15–0.2 of it under SwiftShader. HEAD reads no textures, so the first texture fetch dominates.
- Flagged as open call 8.

### gen-phyllotaxis-galaxy-spiral

**Problem.** The hold was ×(0.992, 0.984, 0.955) from L > 0.12. At 10 fps every giant star smeared into orange dashes, because the co-rotation reprojection assumes 60 fps.

**Fix.** The hold is now ×(0.975, 0.95, 0.90) from L > 0.15–0.35. At 10 fps only short warm tails remain (2.7% px); at 60 fps flares still leave the tail.

### crystal-refraction

**Problem.** It cost 1.34x at 256².

**Fix.** The 7-pinpoint `exp` loop over every stone pixel is replaced by a hashed grid: one hash and one `exp` per pixel, with about 1 cell in 16 holding a crystal. It now costs 1.20x / 1.23x.

## Timing (paired median vs HEAD; columns are HEAD, HEAD-copy, NEW)

| file | 256² | 384² |
|---|---|---|
| gen-neon-lotus | 1.00 1.02 1.04 | 1.00 0.99 1.02 |
| gen-quantum-resonance-lattice | 1.00 1.03 1.06 | 1.00 1.04 1.06 |
| hyb-chromatic-circuit | 1.00 1.00 1.22 | 1.00 1.10 1.29 |
| gen-chrono-kinetic-fractal-engine | 1.00 1.04 1.06 | 1.00 1.04 1.10 |
| tensor-flow-sculpting | 1.00 1.02 1.24 | 1.00 1.00 1.28 |
| spec-quaternion-julia | 1.00 1.02 1.08 | 1.00 1.01 1.06 |
| crystal-illuminator | 1.00 1.02 1.07 | 1.00 1.03 1.11 |
| gen-sentient-holographic-neuro-lace-matrix | 1.00 0.99 1.31 | 1.00 1.02 1.28 |
| cosmic-web-structure | 1.00 0.96 1.05 | 1.00 1.03 1.00 |
| gen-celestial-nanite-swarm-nebula | 1.00 1.02 1.00 | 1.00 1.00 1.01 |
| vortex | 1.00 1.01 1.18 | 1.00 0.96 1.08 |
| multi-fractal-compositor | 1.00 1.01 1.11 | 1.00 0.98 1.11 |
| gen-phyllotaxis-galaxy-spiral | 1.00 1.01 1.03 | 1.00 1.02 1.03 |
| crystal-refraction | 1.00 1.04 1.20 | 1.00 1.02 1.23 |
| crystal-mosaic | 1.00 1.04 1.08 | 1.00 1.00 1.13 |
| gen-koch-snowflake-storm | 1.00 1.00 1.11 | 1.00 1.00 1.11 |
| temporal-frequency-decomposition | 1.00 1.00 1.12 | 1.00 0.99 1.08 |
| conv-structure-tensor-flow | 1.00 1.03 1.02 | 1.00 1.02 1.04 |

## Review measurements (HEAD vs NEW, 256²)

Each pixel figure is the share of pixels that differ by more than 4/255.

| file | @40 | N-1 vs N (HEAD → NEW) | frame 1 | foreign seed f3 | T600 loud meanL (HEAD → NEW) |
|---|---|---|---|---|---|
| gen-neon-lotus | 3.3% | 8.2 → 8.3 | 4.1% | 4.1% | 0.183 → 0.183 |
| gen-quantum-resonance-lattice | 15.0% | 99.6 → 99.6 | 5.0% | 7.9% | 0.495 → 0.551 |
| hyb-chromatic-circuit | 14.0% | 12.8 → 11.5 | 5.8% | 6.9% | 0.560 → 0.567 |
| gen-chrono-kinetic-fractal-engine | 28.6% | 100 → 100 | 47.4% (perlage) | 56.2% | 0.475 → 0.484 |
| tensor-flow-sculpting | 1.8% | 0.1 → 0.1 | 1.4% | 1.6% | 0.462 → 0.465 |
| spec-quaternion-julia | 0.6% | 2.0 → 2.1 | 0.6% | 0.6% | 0.019 → 0.019 |
| crystal-illuminator | 2.1% | 17.9 → 17.9 | 2.3% | 2.4% | 0.420 → 0.420 |
| gen-sentient-holographic-neuro-lace-matrix | (refixed) isolated read 0.8% @60 fps, 8.3% @10 fps | — | 3.3% | seed = no seed (0.0%) | 0.230 → 0.239 |
| cosmic-web-structure | 36.1% | 18.8 → 19.1 | 43.9% (X-ray halo) | 44.1% | 0.413 → 0.435 |
| gen-celestial-nanite-swarm-nebula | 23.3% | 80.1 → 66.0 | 0.2% | seed = no seed (0.0–0.1%) | 0.739 → 0.741 |
| vortex | 3.0% | 2.9 → 4.8 | 1.2% | 25.8% (×0.55/frame) | 0.566 → 0.567 |
| multi-fractal-compositor | 35.8% | 67.4 → 62.8 | 5.9% | 27.4% | 0.632 → 0.624 |
| gen-phyllotaxis-galaxy-spiral | (refixed) isolated read 2.7% @10 fps | — | 1.0% | 2.5% | 0.060 → 0.071 (pre-fix) |
| crystal-refraction | 0.5% | 0.0 → 0.0 | 0.5% | 0.8% | 0.429 → 0.430 |
| crystal-mosaic | 9.4% | 0.3 → 0.3 | 9.4% (came shadows) | 9.4% | 0.530 → 0.523 |
| gen-koch-snowflake-storm | 25.4% | 42.1 → 42.0 | 5.4% | 8.3% | 0.645 → 0.657 |
| temporal-frequency-decomposition | 0.0% (needs a history ring) | 0 → 0 | 0.0% | 0.0% | 0.327 → 0.327 |
| conv-structure-tensor-flow | 61.2% | 13.9 → 14.7 | 0.0% | 67.3% | 0.474 → 0.474 |

**temporal-frequency-decomposition with the 8-layer ring harness** (`agents/mr_render_c2f10.mjs`, FLICK 0.1625 cyc/frame, STOP 40, 60 fps):
- f50 (10 frames after the flicker stops): HEAD vs NEW 15.7%; the isolated read 15.7%.
- f70: 0.0%.
- So the peak-hold releases within about 0.5 s.

## Open calls (not fixed here, per LAW)

1. **Frame-rate-dependent decay and reprojection.** Every hold decays per frame, and three reads reproject for an assumed 60 fps step: neuro-lace, quantum-resonance-lattice and phyllotaxis. The uniforms carry no delta time. At low fps, tails get shorter in time and reprojection lands off target. The two worst cases were tuned here; neither smears now.
2. **quantum-resonance-lattice is brighter.** At T600 with loud audio meanL goes 0.495 → 0.551. That is the spontaneous-emission flashes plus the afterglow max-hold (×0.86 / 0.80 / 0.70, bounded).
3. **Weak at defaults:**
   - spec-quaternion-julia: the scene is nearly black (meanL 0.02).
   - tensor-flow-sculpting: creep needs pointer dents.
   - crystal-refraction: scintillation needs the stone or pointer to move.
4. **Foreign C lingers for a few frames after a slot switch.** vortex fades ×0.55 per frame (about 0.1 s at 60 fps). multi-fractal-compositor is a feedback zoom, which echoes the previous picture by design.
5. **A.a key collision.** spec-quaternion-julia and gen-koch-snowflake-storm both tag C.a in (−5, −4]. Switching directly between those two shaders would accept the other one's history for a frame or two.
6. **conv-structure-tensor-flow restyles still photos.** IBFV dye advection keeps carrying the picture along contours, so a still photo settles into a LIC-like steady state. That is the visualisation, not drift, but it does change the still frame (61% px at frame 40).
7. **HEAD behaviour, unchanged:**
   - gen-chrono-kinetic-fractal-engine goes flat pink at t ≈ 3.9.
   - multi-fractal-compositor uses extraBuffer[10] as a click flag.
8. **neuro-lace cost sits at about 1.3x** (1.28–1.35). See the coordinator fixes above.
9. **Thumbnails are stale** for all 18 files: `npm run thumbs:generate -- --stale`.
