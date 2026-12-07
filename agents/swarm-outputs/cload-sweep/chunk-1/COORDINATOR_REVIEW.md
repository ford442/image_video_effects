# COORDINATOR REVIEW — opus/cload-sweep-1 (dataTextureC sweep, chunk 1: LIST rows 11–30, files 1–20 of 267)

All 20 now read C with an exact `textureLoad(dataTextureC, …)` inside one named, subject-native idea, plus 1 more native
idea each (2 new in total per file). Saved params byte-exact; JSON diffs = one description sentence + `temporal` (vhs-chroma-bleed
and hive-julia already had it). Forks: f1–f10 (2 files each), briefs/notes in this folder. SwiftShader only — no real-GPU QA.

Coordinator review per file (own renders, 256², defaults, 40 frames, tEnd 4 s; `coord/review.sh`): HEAD vs NEW panel looked at,
frame N vs N-1 (39 vs 40 frames at identical times), zero-C start (1 frame), foreign C (`SEEDC=1,0,1,1`, 3 frames), T0=600 with
audio 1,1,1 + pointer down (no NaN in any file, no runaway), plus extra 60 fps-step renders where the 0.1 s harness step misleads.

## Review
| file | C-read idea | other idea(s) | rescue | verdict |
|---|---|---|---|---|
| gen-aethereal-ferrofluid-chrono-core | strike-ember trail (warm C luma, ×0.9, only on the droplet flight line) | magnetic remanence (old hour's needles relax) | — | PASS (ember weak, ~0.2 % px: lives on the droplet path only; square harness crops the droplet at some hours) |
| fabric-zipper | shutter drag on the swinging tab/slider (metal in C.a, one frame, 45 %) | frayed weft whiskers | — | PASS (pointer-led: 0 % with a still pointer, 0.8 % px while dragging — coordinator MPATH render) |
| complex-exponent-warp | iterated-map echo (C at the mapped coordinate = z^(w²), per-sheet) | domain-colouring phase hue near z = 0 | — | PASS (coordinator panel: identity kept; echo is faint, 80 % px > 4/255 but low amplitude) |
| gen-cyber-organic-void-mycelium-pulsar | pulsar sweep phosphor (per-channel lag on cyan/green) | Spitzenkörper tip glow | — | PASS |
| gen-photonic-crystal-brain | persistent-phosphor afterglow streaks (flight-reprojected C) | nodal regeneration flash | — | PASS (foreign C: 87 % px at frame 3 but meanAbs 0.026, back to normal afterglow diff by frame 5) |
| gen-crystalline-nebula-weaver-forge | thermoluminescent afterglow on facets | Bok-globule dust silhouettes | — | PASS |
| gen-astral-plasma-accretion-forge | orbital cooling tails (Keplerian-reprojected C, reddening) | ISCO hot-spot | — | PASS (small at defaults: disk is dim, 1.2 % px total) |
| gen-stellar-plasma-ouroboros | annealing-glass afterglow (amber history + lead gate) | coronal loops | — | PASS |
| soft-vignette-bloom | highlight lag comet tails (near-clip history, max) | veiling glare (shadow lift from whole-frame light) | — | PASS (still photo: read is a no-op; glare lifts the black corners to ~0.01 linear — open call 5) |
| crystalline-shatter | fractoluminescent afterglow of crack light (cools blue) | Hertzian cone crack ring | — | PASS |
| gen-magnetic-storm | westward-surge afterglow (aurora-hue gated, per-channel lag) | transpolar theta arc | — | PASS (afterglow weak at defaults 0.4 %, 1.6 % with Flow/Storm/audio) |
| vhs-chroma-bleed | recursive chroma noise reducer (CbCr-only recursion, motion-masked) | luma streaking after highlights | — | PASS after coordinator trim (was 1.32–1.36× at 384²) |
| gen-fractal-neuro-mycelium-lattice | looming spike afterglow (C pulled toward the flight centre) | volley field-potential haze | — | PASS (salmon shards in the 0.1 s-step render are harness step; at 60 fps step only thin streaks) |
| tornado-vortex | lofted-debris wake (C read below = updraft) | wall-cloud base | coordinator strengthened the read (see below) | PASS (weak, honest: 0.2 % px defaults, 1.1 % at Debris 1) |
| neural-raymarcher-gabor | axonal calcium tail (trace in A.a < 0, conducting contours only) | integrate-and-fire somata (4 C taps) | — | PASS (A.a now carries −trace−1e-4; writeTexture alpha unchanged — open call 6) |
| poincare-tile | isometry wake of the {p,q} net (wake in A.a < 0) | tile-generation steps (darker/cooler per fold) | — | PASS (60 fps-step render: soft blue-grey wake; low-fps stepping — open call 7) |
| gen-singularity-forge-blackbody | synchrotron-cooling jet outflow (C read 2 px upstream in the jet) | Doppler-boosted photon ring | — | PASS |
| gen-radiant-quantum-crystalline-forge | cooling spall streaks (fire-hued C behind the strike) | temper-colour bands | — | PASS |
| gen-biomechanical-hive-julia | luciferin afterglow (camera-reprojected C, core only, re-tinted) | haemolymph feed lines | coordinator added an alpha validity gate on C | PASS |
| spec-cooperative-edge-linking | event-camera contour events (C read as the edge field: on = warm, off = cool ghost) | junction nodes | — | PASS (still photo: 0 % — fires only when contours move) |

### Coordinator changes on top of the forks
- **vhs-chroma-bleed**: over the 1.3× cap at 384² (1.32–1.36×). Luma-streak line mean cut from 4 taps (3..24 px) to 2 (5, 15 px):
  1.17–1.20×; picture vs the fork version 0.4 % px > 4/255.
- **tornado-vortex**: the fork's wake moved 0.1 % px at defaults (dust only marginally warm: r−b ≤ 0.1). Widened the warm gate to the
  dust's real colour, updraft step ~1.5 rows/frame (two rows averaged — a whole-row step combed into interlace stripes), ±1-texel
  swirl sway, height-tapered feathered region (the hard box gave cut-out edges), and a **lead gate** (history > 0.08–0.16 luma above
  this frame is dropped: a warm foreign C latched at 46 % px after 20 frames without it; now 0.8 % at frame 3, 0 by frame 20).
  A stronger hold turned the plumes into solid brown blocks, so it stays weak. Timing 1.10×.
- **gen-biomechanical-hive-julia**: C history only counts when C.a is a hive-hit alpha (0.3–0.96); zero C (a=0) and an opaque foreign
  picture (a=1) are rejected outright. (The 90 % px "foreign-C" diff at frame 3 turned out to be the file's own afterglow of the
  opening core flash — seeded and unseeded NEW renders are identical — so this is belt-and-braces, not a bug fix.)

## Timing (coordinator, `agents/mr_ab_sweep.mjs`, 256², 12 rounds × 4 frames, HEAD / HEAD-copy / NEW interleaved, quiet box)
| file | NEW / HEAD paired median | HEAD-copy control |
|---|---|---|
| gen-aethereal-ferrofluid-chrono-core | 1.00 | 0.99 |
| fabric-zipper | 1.20 | 1.01 |
| complex-exponent-warp | 1.15 | 1.01 |
| gen-cyber-organic-void-mycelium-pulsar | 1.05 | 1.00 |
| gen-photonic-crystal-brain | 1.13 | 1.00 |
| gen-crystalline-nebula-weaver-forge | 1.02 | 1.03 |
| gen-astral-plasma-accretion-forge | 1.18 | 1.01 |
| gen-stellar-plasma-ouroboros | 1.07 | 1.01 |
| soft-vignette-bloom | 1.02 | 0.97 |
| crystalline-shatter | 1.07 | 0.99 |
| gen-magnetic-storm | 1.07 | 1.00 |
| vhs-chroma-bleed | 1.30 at 256² → 1.32–1.36 at 384² (over cap) → **1.17–1.20 at 384² after coordinator trim** | 1.00–1.01 |
| gen-fractal-neuro-mycelium-lattice | 0.99 | 1.02 |
| tornado-vortex | 1.10 (after coord fix; fork version 1.07) | 1.02 |
| neural-raymarcher-gabor | 1.02 | 1.03 |
| poincare-tile | 1.03 | 1.00 |
| gen-singularity-forge-blackbody | 1.03 | 1.01 |
| gen-radiant-quantum-crystalline-forge | 1.14 | 1.00 |
| gen-biomechanical-hive-julia | 1.03 | 1.05 |
| spec-cooperative-edge-linking | 1.04 | 1.02 |

## Open calls for Noah (not fixed — per the sweep rules)
1. Frame-rate-dependent decay: every afterglow/hold added here decays per frame (no delta-time uniform), so trail length scales with fps.
2. Inverted depth (1 = near) in gen-fractal-neuro-mycelium-lattice, gen-photonic-crystal-brain, gen-crystalline-nebula-weaver-forge,
   gen-cyber-organic-void-mycelium-pulsar — HEAD behaviour, left.
3. `time × slider` jumps: gen-stellar-plasma-ouroboros (Time Warp), gen-singularity-forge-blackbody (Time Dilation) — saved-slider roles, left.
4. gen-biomechanical-hive-julia: pitch from pointer y is not flipped for generative mode (unverified, HEAD behaviour); its reprojection assumes 60 fps.
5. soft-vignette-bloom: the new veiling glare lifts the pure-black vignette corners to ~0.01 linear (~12 % grey after the present gamma).
   Physically right for a lens; say if you want the corners kept black.
6. neural-raymarcher-gabor and poincare-tile now store a negative trace in A.a (A.a ≠ writeTexture alpha). Documented in `A packing:`.
7. poincare-tile: at very low frame rates the wake shows as stepped copies of the net (hatching) instead of a smooth smear.
8. tornado-vortex: Lightning slider moves 0 % px in sampled frames (random flash) — HEAD behaviour.
