# Coordinator review — opus/cload-sweep-12 (LIST rows 238–257, files 221–240 of 267)

HEAD is origin/main 51cabea (main has not moved, so there was nothing to merge). Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain.

**Method.** Same as chunks 2–11: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any of the 40 renders). Seven files showed a seeded frame 3 above zero-C frame 1; NEW frame 3 with vs without the seed is 0.0% in all seven. HEAD-static files (pp-bloom, conv-guided-filter-depth, parallax-shift, origami-fold, tilt-shift, cross-spec-alpha-spectral-bloom) stay static on NEW. Pointer-, click-, beat- and moving-source reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps; SRCMOVE for moving content); see NOTES-f1…f10. The zipper-reveal tab was checked in a 2× crop.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The forks' numbers (load 12–48; up to 1.61) are superseded; every file is ≤ 1.28, so no trims were needed. Highest: zipper-reveal 1.28 at 384².

| file | 256² | 384² |
|---|---|---|
| neon-contour-drag | 1.15 (ctl 1.01) | 1.07 (ctl 1.01) |
| dynamic-halftone | 1.09 (ctl 1.04) | 1.05 (ctl 0.97) |
| pp-bloom | 1.00 (ctl 1.01) | 1.02 (ctl 1.01) |
| chroma-threads-gabor | 1.00 (ctl 1.00) | 1.03 (ctl 1.10) |
| velvet-vortex | 1.16 (ctl 0.98) | 1.12 (ctl 1.02) |
| posterize-neon-edges | 1.17 (ctl 1.00) | 1.24 (ctl 1.01) |
| conv-guided-filter-depth | 1.06 (ctl 1.02) | 1.01 (ctl 0.96) |
| parallax-shift | 1.19 (ctl 1.03) | 1.09 (ctl 0.97) |
| origami-fold | 1.11 (ctl 1.00) | 1.23 (ctl 1.03) |
| fractal-noise-dissolve-nlm | 1.03 (ctl 1.02) | 1.01 (ctl 1.01) |
| spec-blue-noise-stipple | 1.23 (ctl 1.01) | 1.14 (ctl 0.96) |
| plastic-bricks | 1.25 (ctl 1.07) | 1.13 (ctl 0.97) |
| hyb-iridescent-fbm-glow | 1.09 (ctl 1.00) | 1.10 (ctl 1.00) |
| tilt-shift | 1.07 (ctl 1.06) | 1.06 (ctl 1.05) |
| zipper-reveal | 1.27 (ctl 0.99) | 1.28 (ctl 0.98) |
| quantum-cursor | 1.21 (ctl 1.03) | 1.15 (ctl 1.01) |
| interactive-ripple | 1.18 (ctl 1.01) | 1.23 (ctl 0.99) |
| cross-spec-alpha-spectral-bloom | 0.99 (ctl 1.01) | 1.03 (ctl 0.98) |
| entropy-grid | 1.08 (ctl 1.00) | 1.08 (ctl 1.00) |
| spectral-mesh | 1.16 (ctl 0.99) | 1.14 (ctl 1.02) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 238 | neon-contour-drag | neon gas afterglow wake: per-channel held tube light (τ 0.15 s), deficit after ACES | — (HEAD has six) | fork: per-channel hold (scalar showed 0%: display saturated) | PASS. Runner tails with a still pointer; wake when moving |
| 239 | dynamic-halftone | blanket recovery wake: lagged pointer in C (0,0) (τ 0.25 s) keeps swollen dots fat behind it | — | none | PASS. Pointer-driven; still pointer = HEAD |
| 240 | pp-bloom | vidicon comet-tail lag: held display-space bloom (τ 0.18 s) | — | fork: gain 0.55 → 0.35 | PASS. Needs a moving / dimming source; still photo = HEAD |
| 241 | chroma-threads-gabor | string ring-down: per-row held vibration amplitude (τ 0.3 s), one texel per row | — | none | PASS. Pointer-driven; 0.1% at 10 fps on a slow drag |
| 242 | velvet-vortex | crushed-pile track: held pile crush (τ 0.3 s), laid-pile tint | — | fork: reuse HEAD's duplicate depth fetch (1.31 → 1.14) | PASS. Pointer-driven; 0% on a slow drag at 10 fps |
| 243 | posterize-neon-edges | neon tube afterglow: held edge emission + hue (τ 0.1 s) | — | fork: τ/gain trimmed (56% px striped streaks) | PASS. Needs moving content (video); still photo = HEAD |
| 244 | conv-guided-filter-depth | rack-focus pull with focus breathing: focus point in C (0,0), τ 0.15 s | focus peaking | fork: per-texel held aperture showed 0% → replaced | PASS. Read weak where depth is flat; peaking 0.5% px on the photo, 32.7% on textured content |
| 245 | parallax-shift | viewpoint inertia: viewpoint in C (0,0), τ 0.12 s | motion-parallax streak | none | PASS. Pointer-driven; still pointer = HEAD |
| 246 | origami-fold | crease memory: held crease mask (τ 0.15 s), faint score line | — (HEAD has four) | fork: τ 0.35 / gain 0.3 washed 43.8% on a drag | PASS. Pointer-driven; 0% on a slow drag at 10 fps |
| 247 | fractal-noise-dissolve-nlm | cooling char embers: held burn heat (τ 0.25 s), orange→red flecks | scorch halo | fork: flat sheet → noise-sited flecks | PASS. Scorch 13.7% px >4/255 at defaults, meanAbs 0.004 |
| 248 | spec-blue-noise-stipple | wet-ink bleed: held dot coverage (τ 0.2 s), deficit toward the ink colour | coffee-ring rim | fork: rim 30.7% → 8.4% px | PASS. Read modest (~2% px); rim 8.4% px |
| 249 | plastic-bricks | re-assembly lag: held `deconstruct` (τ 0.3 s) widens the seam while bricks re-seat (state only) | stud cast shadow | fork: darkening-only version showed 0% at 10 fps | PASS. Pointer-driven; shadow 5.9% px |
| 250 | hyb-iridescent-fbm-glow | soap-film glow persistence: per-channel held film light (τ 0.4 s, deficit capped 0.12) | gravity drainage bands | fork: drainage 70 → 24 nm (40% → 4.1% px) | PASS. Read 8–10% px on a still photo (the film drifts); holds HEAD's large-t flicker peaks (+0.02 meanL at T0=600, bounded) |
| 251 | tilt-shift | focus-ring rack lag: focal centre + tilt in C (0,0), τ 0.15 s | focus breathing (±3% while racking) | none | PASS. Pointer-driven; still pointer = HEAD |
| 252 | zipper-reveal | pull-tab pendulum swing: tab angle/speed in C (1,0), pointer history in C (0,0) | — | fork: work gated (1.55 → 1.27) | PASS. Small by area (0.2–0.4% px) but clearly visible; tab 0.3% px at defaults |
| 253 | quantum-cursor | lagging re-collapse wake: held field weight (τ 0.2 s), mosaic recomputed from the live photo | tunnelling blocks | none | PASS. Pointer-driven; tunnelling 2.8% px |
| 254 | interactive-ripple | whitecap foam persistence: held crest foam (τ 0.3 s), laced white deficit | capillary ripples ahead of the ring front | none | PASS. Read modest (0.5–3.5% px) |
| 255 | cross-spec-alpha-spectral-bloom | sensor glare lag: held exposed bloom rgb (τ 0.18 s) | — (diffraction spikes dropped: flat lift) | none | PASS. Needs moving highlights; still photo = HEAD |
| 256 | entropy-grid | entropy relaxation wake: held disorder drives warp / lock / cracks (state only) | staggered re-crystallisation | none | PASS. Pointer-driven; 0.2% on a slow drag at 10 fps |
| 257 | spectral-mesh | wire phosphor persistence: held wire emission (τ 0.12 s), spectral deficit | strain-tuned grating redshift | fork: τ/gain trimmed (washed the mesh) | PASS. Redshift 3.2% px |

No rescues this chunk (every HEAD rendered identically twice, still off-centre and moving pointer). No coordinator code fixes.

## Open calls (listed, not fixed)
- Weak or conditional reads: the read is 0% on a still photo at defaults in dynamic-halftone, pp-bloom, chroma-threads-gabor, velvet-vortex, posterize-neon-edges, parallax-shift, origami-fold, plastic-bricks, tilt-shift, quantum-cursor, cross-spec-alpha-spectral-bloom and entropy-grid. pp-bloom, posterize-neon-edges and cross-spec-alpha-spectral-bloom need moving content (video); the others need a moving pointer, and several show ~0% on a slow drag at a 10 fps step. conv-guided-filter-depth is weak where depth is flat. zipper-reveal's tab is small by area. data-light reads: spec-blue-noise-stipple (~2%), interactive-ripple (0.5–3.5%).
- Other ideas above 3% px >4/255 at defaults: fractal-noise-dissolve-nlm scorch halo 13.7% (meanAbs 0.004), spec-blue-noise-stipple coffee-ring rim 8.4%, plastic-bricks stud shadow 5.9%, hyb-iridescent-fbm-glow drainage 4.0% (and its read 8–10% on a still photo, since the film itself drifts), spectral-mesh redshift 3.2%; conv-guided-filter-depth focus peaking is 32.7% on textured content.
- Dead (deterministic) extraBuffer spring: velvet-vortex (its speed-thinned radius idea never engages).
- Stale JSON packing notes: origami-fold and dynamic-halftone JSONs keep `feedbackPacking` text from HEAD (the JSON diff is limited to description + `temporal`).
- HEAD issues: hyb-iridescent-fbm-glow film thickness grows with time × Color Shift Speed without bound (flicker at large t, jumps on slider moves); spectral-mesh wobble phase is time × audio level; fractal-noise-dissolve-nlm front jitters every frame; dynamic-halftone dark default (meanL 0.13) with per-frame grain/dither shimmer; zipper-reveal under-fabric tint covers the upper half and the V closes at y 0.55, not at the slider; plastic-bricks `assemblyWave`/`assemblyMask` unused (JSON promises bass assembly), tints re-hash every whole second, Relief drives only depth/alpha; parallax-shift Edge Zoom drives only alpha; origami-fold alpha sits at its 0.2 floor; spec-blue-noise-stipple dots stretched by aspect; conv-guided-filter-depth aperture nearly inert on smooth photos and bass pops the kernel radius in integer steps; interactive-ripple Damping inert without clicks.
- Hue sliders whose endpoints coincide (full turn), on HEAD too: neon-contour-drag Color Shift, posterize-neon-edges Hue Shift, spectral-mesh Color Shift.
- Own-format seeds with a matching clock are accepted by design and clear within ~0.5 s (velvet-vortex, posterize-neon-edges, origami-fold).
- Fork timings were taken at load 12–48; superseded by the table above.
