# NOTES — fork C (interactive_neural_swarm, gen-vitreous-quantum-lotus-singularity)

All renders are SwiftShader (`agents/mr_wide.mjs` / `mrb.mjs` / `mr_ab.mjs`); no real-GPU visual QA.
Evidence images are in `<scratch>/c/`. Harness PNGs are storage-row order; Generative mode
presents them bottom-up, so flip vertically to see what the user sees.

## interactive_neural_swarm

Ideas (domain-native, no §12.2 row)
- Idea 4, synaptic summation + Dale's principle: each soma sums the spikes arriving on its
  afferents; one neuron in five (index hash) is inhibitory, with cyan terminals, and
  subtracts. Net excitation: widening membrane ring. Net inhibition: soma dims, blue ring.
- Idea 5, refractory wake: the two nodes of Ranvier behind the lit hop cool to blue-violet.

KEEP VERBATIM (held): hash placement constants, N 20..40, CONNECTION_RADIUS,
`connectionStrength` (uv-space topology), threshold gate, four slider roles,
`activationColor` ramp (saturation clamp only), signal ring, click wavefronts, ideas 1–3.

A packing (unchanged): ACES display RGB + max activation in A.a; C unread.

Rescues (all change the default picture)
- R1 drift differenced a white-noise hash: neurons teleported between frames 33 ms apart
  (`swarm_head_pair.png`). Now the analytic curl of smooth value noise on the same hash.
- R2 signal pulse had no distance gate: full-screen stripes (same image).
- R3 activation read `plasmaBuffer[1..8]` (never uploaded). Now FFT bins
  `extraBuffer[7 + (i%8)*12]`.
- R4 spring state lived in `extraBuffer[133..137]`, zeroed every frame (code + engine fact;
  not separately imaged). Removed; raw pointer.
- R5 distances in raw uv drew ellipses. Pixel distances now aspect-corrected.
- R6 soma half-max sat at glowRadius/10 (~1 px). Now glowRadius/3, zero past ~2.3 radii.
- R7 saturation > 1 fed negative channels to ACES. Clamped.
- R8 pointer and click y were mirrored in the app's generative present
  (`stress_sheet.png`, top row, flipped: HEAD's rings sit at the bottom for a pointer near
  the top). Now `1 - y` for both.
- Portability only (not reproduced): `pow(negative, 2)` in the ripple loop.

Tuning, not a rescue: signal-ring gain `0.4 + 0.6*bass` → `0.25 + 0.4*bass`.

## gen-vitreous-quantum-lotus-singularity

Ideas
- Idea 7, receptacle carpel pits: 21 pits on a golden-angle spiral (§12.2E Golden-angle
  layout), lit lips firing in turn with the bass. Lip gain falls off above coreR 0.8 so a
  mass-5 core does not smear them into cream patches (default unchanged).
- Idea 8, light piping (§12.2F Snell): trapped fraction from the critical angle
  (squared for a stronger slider response), leaking at rims/seams and lit dew beads
  (frustrated TIR) in pulses running out from the core.
- Change from the brief: idea 2 there ("singularity seen through the petals", closest
  approach of the refracted ray) was replaced by light piping; the former was judged to
  read as a plain radial glow that barely answers the index slider.

KEEP VERBATIM (held): warp, polar fold, petal box iteration and chirality torsion, slider
roles, thin-film, 3-point rig, veins, dew beads, redshift, photon arcs, quantum core, ACES
+ gamma, HEAD's uv flip and mouse mapping.

A packing (unchanged): raw normal*0.5+0.5, matId*0.25.

Rescues (L1–L3 change the default picture)
- L1 stamen SDF was non-negative, zero only on lines inside the core: 0 stamen pixels. Now
  28 filament + anther capsules with their own shading branch (matId 3 was shaded as core).
- L2 photon arcs were 0 on every core pixel. Now evaluated in the core's warped space.
- L3 veins, cell colour, dew beads and redshift radius used world position: screen-fixed
  while the flower turned (vein pattern identical t=4 vs t=7; silhouette moved 8040 px).
  Now the flower frame.
- L4 `normalize(0)` wrote NaN normals into A (3 px at t=4, 21 px at t=14, 768x448).
- Portability only: `pow(negative, 2)` in the arc band.

Pointer: already correct for the generative present (pointer at app top moves the bloom to
high storage rows, centroid row 126 vs 104 of 224). Not touched.

Cost: ring-box bound for stamens, small-angle sector forms, frame-constant rotations built
once per invocation. Against a slow reference march, 0.32% of pixels differ by > 16.

Not changed / open
- `calcAO` is defined and never called; the JSON description still claims ambient occlusion.
- A one-row horizontal line near t≈0 is present on HEAD too.
- At mass 5 the quantum-core speckle is HEAD behaviour; pit lips show there as soft tan patches.

## Measurements

Standard config: 384x224, 30 frames, t=4, defaults, mouse 0.5,0.5 up, audio 0.3,0.2,0.1.

| shader | diff px>8 / >24 | meanL | meanA | cost vs HEAD |
|---|---|---|---|---|
| swarm | 37.3% / 25.0% | .082 → .079 | .471 → .565 | min 0.77, p25 0.81, paired median 0.78 (256², 16 cycles) |
| lotus | 10.8% / 6.3% | .183 → .187 | .218 → .220 | p25 1.13–1.37 over 8 rounds (median 1.24), see below |

Swarm HEAD meanA itself jumps between .251 and .536 from frame to frame (R1).

Lotus cost: borderline against the ≤ ~1.3 cap on a shared box (load 5–10). p25 by round:
256² 1.23, 1.21, 1.13; 384² 1.31, 1.29, 1.37, 1.25, 1.14. `min` ratios: median ~1.29. One
earlier 384² run read 1.63 min / 1.45 p25. The cost is the stamen march (without stamens
about 0.92–1.07). The final bound-skip is pixel-identical and shows no measurable gain.
Please re-time on a quiet box.

New-idea ablations (768x448, % of pixels changing by > 8; t=4 / t=9.4)
- swarm idea 4: 0.44 / 0.63. Idea 5: 0.32 / 0.47.
- lotus idea 7: 0.24 / 0.21 (max delta 219). Idea 8: 2.07 / 2.43; at index 1.0: 0.24,
  at 2.5: 3.40.

Swarm FFT path (`mrb.mjs`, 256², bins 0 vs 0.9): HEAD 0.01% of pixels > 8, new 63.3%,
meanL .114 → .177.

Gates, both files 4/4: precommit, naga-wasm, dead sliders, extrabuffer audit. No NaN at
default, slider extremes, loud audio, held pointer, t=600.

Coordinator flip correction: swarm pointer and click y now `1 - y` (generative present).
The standard blit (image/video input mode, selected by `inputSource`) does not flip, so
there the swarm pointer is now mirrored where HEAD was right. Lotus untouched.

Shared files: the gate scripts rewrite `reports/{dead_sliders,extrabuffer_write}_audit.*`
and `reports/wgsl_precommit_report.json`; left for the coordinator.
