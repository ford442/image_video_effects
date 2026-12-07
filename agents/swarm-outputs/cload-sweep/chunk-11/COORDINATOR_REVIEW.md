# Coordinator review — opus/cload-sweep-11 (LIST rows 217–237, files 201–220 of 267)

Row 224 (photon-bins-march) was excluded at the freeze as an intermediate pass. HEAD is origin/main 51cabea (main has not moved since chunk 9, so there was nothing to merge). Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain.

**Method.** Same as chunks 2–10: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any of the 40 renders). Twelve files showed a seeded frame 3 above zero-C frame 1; NEW frame 3 with vs without the seed is 0.0% in all twelve. HEAD-static files stay static on NEW except gen-stardust-nebula (2.6% px from the flare-star idea, by design). Pointer-, click-, beat- and moving-source reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps); see NOTES-f1…f10.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The forks' numbers (load 10–25; up to 1.45) are superseded; every file is ≤ 1.26, so no trims were needed. Highest: quantum-superposition and magnetic-rgb 1.26 at 384².

| file | 256² | 384² |
|---|---|---|
| wave-halftone | 1.15 (ctl 1.02) | 1.14 (ctl 1.02) |
| interactive-voronoi-web | 1.09 (ctl 1.01) | 1.08 (ctl 1.03) |
| reactive-glass-grid | 1.12 (ctl 0.98) | 1.15 (ctl 1.03) |
| phase-shift | 1.14 (ctl 1.00) | 1.10 (ctl 0.98) |
| cross-stitch | 1.21 (ctl 1.02) | 1.25 (ctl 0.95) |
| halftone | 1.20 (ctl 1.01) | 1.17 (ctl 1.01) |
| quantum-superposition | 1.15 (ctl 1.08) | 1.26 (ctl 1.01) |
| gen-stardust-nebula | 1.05 (ctl 1.01) | 1.02 (ctl 1.00) |
| voronoi | 1.10 (ctl 0.96) | 1.07 (ctl 0.98) |
| magnetic-rgb | 1.18 (ctl 1.04) | 1.26 (ctl 1.00) |
| hybrid-spectral-sorting | 1.17 (ctl 1.01) | 1.13 (ctl 0.97) |
| gamma-ray-burst | 1.16 (ctl 1.02) | 1.24 (ctl 1.00) |
| flux-core | 1.16 (ctl 1.02) | 1.11 (ctl 1.00) |
| digital-compression | 1.23 (ctl 1.01) | 1.17 (ctl 0.98) |
| data-stream | 1.24 (ctl 0.99) | 1.20 (ctl 1.03) |
| ring_slicer | 1.22 (ctl 1.06) | 1.21 (ctl 1.01) |
| gen-symbiotic-neuro-lattice | 1.02 (ctl 1.01) | 0.96 (ctl 1.01) |
| bayer-dither-interactive | 1.16 (ctl 1.00) | 1.12 (ctl 0.98) |
| x-ray-reveal | 1.16 (ctl 1.04) | 1.14 (ctl 0.96) |
| rain | 1.23 (ctl 0.99) | 1.22 (ctl 1.01) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 217 | wave-halftone | wet-ink residue: held dot coverage (τ 0.2 s), deficit in the cell colour | ink squash rim | none | PASS. Read 3.1% px at 10 fps; HEAD picture very dark (meanL 0.014) |
| 218 | interactive-voronoi-web | calcium-indicator afterglow: held strand firing (τ 0.25 s), green deficit | — (HEAD already has four ideas) | none | PASS. Read shows at defaults (pulses run constantly): 15.6% px |
| 219 | reactive-glass-grid | pane relaxation: held pointer/shock influence (τ 0.3 s) on bump + normal (state only) | residual-stress photoelastic fringes | **RESCUE** (see below) | PASS after rescue. Pointer-driven |
| 220 | phase-shift | chromatic group delay: R/G/B rotation centres in C (0,0)/(1,0) trail the pointer (0.05 / 0.10 / 0.17 s) | layer parallax lag | none | PASS. Geometry only; still pointer = HEAD; strong under fast drags, converges after stop |
| 221 | cross-stitch | unravel wake: re-stitch needle at texel (0,0) trails the pointer (τ 0.6 s), feeds HEAD's jitter | — (cells ~5 px at defaults) | fork: per-texel hold → single texel (cost) | PASS. Pointer-driven; still pointer = HEAD |
| 222 | halftone | wet-ink ghosting: held ink coverage (τ 0.15 s), darkening deficit | plate hickeys | fork: τ/gain trimmed (lens darkened −0.02) | PASS. Pointer-driven; hickeys 0.3% px |
| 223 | quantum-superposition | quantum Zeno trail: held observation (τ 0.35 s) keeps the just-left area clean (state only) | interference cross-term | none | PASS. Cross-term 31–33% px >4/255 at defaults (inside glitch blocks) |
| 225 | gen-stardust-nebula | recombination afterglow: held ionization (τ 0.5 s), Hα-crimson deficit | flare stars | none | PASS. HEAD static; read needs flares, bass or a pressed drag |
| 226 | voronoi | ridge glint afterglow: treble sparkle fades (τ 0.15 s) instead of blinking | triple-junction nodes | none | PASS |
| 227 | magnetic-rgb | remanent filing trail: held filing intensity (τ 0.25 s), cold-iron deficit | painted pole ends | none | PASS. JSON had no description; one added |
| 228 | hybrid-spectral-sorting | peak-hold band caps: per-row held peak, falls 0.08/s (one texel per row) | Hann-window bin profile | fork: exp decay (0% visible) → constant fall | PASS. Hann tint 22.7% px >4/255 at defaults, meanAbs 0.007 |
| 229 | gamma-ray-burst | GRB afterglow: held burst (τ 0.45 s), warm-white → red deficit | counter-jet de-boosting | none | PASS. Read shows on the rotating wings with a still pointer |
| 230 | flux-core | ionized channel afterglow: held arc (τ 0.1 s), violet deficit | dart-leader restrike (threshold follows held channel) | fork: τ/gain trimmed (wash +0.02) | PASS. Soft halos beside moving bolts |
| 231 | digital-compression | progressive refinement lag: held crush (τ 0.35 s), gated to the window edge | DCT basis ringing | **RESCUE** (see below) | PASS after rescue |
| 232 | data-stream | phosphor glyph decay: held green emission (τ 0.15 s) | white-hot lead glyph | none | PASS. Read modest (~1% px) |
| 233 | ring_slicer | cooling kerf: held seam heat (τ 0.12 s), ember deficit | turned-groove sheen | fork: τ 0.25 / gain 0.4 washed 54% on a drag; pow → squaring | PASS. Pointer-driven |
| 234 | gen-symbiotic-neuro-lattice | synaptic afterglow: held firing (τ 0.12 s), cyan deficit | refractory undershoot | fork: τ/gain trimmed (+0.017 meanL) | PASS. Undershoot 19.8% px >4/255, meanAbs 0.005 |
| 235 | bayer-dither-interactive | lens resolution settle: held lens influence (τ 0.15 s) drives scale / diffusion / fringe (state only) | — | fork: 0.05 cutoff (HEAD quirk left blobs) | PASS. Pointer-driven; 0% at 10 fps on a slow drag |
| 236 | x-ray-reveal | image-intensifier lag: held field (τ 0.2 s) re-shows the plate where the lens was | recursive-filter mottle settling (A.g dwell) | none | PASS. Mottle flicker drops 5.9% → 0.1% px |
| 237 | rain | drying wet track: held film (τ 0.35 s), fetched only along wet drops | beaded drop head | fork: fetch gated (1.40 → 1.23) | PASS |

**Two rescues change behaviour; both were races in extraBuffer[133..], which the engine zeroes every frame while thread (0,0) rewrote it mid-dispatch.**
- **reactive-glass-grid:** two identical HEAD runs differ on 21.4% px (15.1% >4/255) with a still pointer, and HEAD flickers 12% px >4/255 frame to frame in workgroup tiles. The spring now lives in C texel (0,0) (clock and tag in (1,0)); NEW runs are bit-identical and frame-to-frame flicker drops to 1.0%. HEAD's explicit Euler spring step also diverged at a 0.1 s step (the lens flew off-screen at 10 fps); since the spring had to move anyway it now uses an exact critically-damped step. NEW vs HEAD at defaults (11.3% px >4/255) equals the race: NEW matches a race-free HEAD run exactly.
- **digital-compression:** three identical HEAD runs with a still pointer differ 15.5–20.7% px >4/255 with a torn seam. The focus spring now lives in C texels (0,0)/(1,0); NEW runs are bit-identical.
Other files keep dead but deterministic extraBuffer spring state; listed as open calls.

No coordinator code fixes this chunk.

## Open calls (listed, not fixed)
- Dead (deterministic) extraBuffer spring: gamma-ray-burst. digital-compression keeps HEAD's spring dt clamp (≤ 0.05 s), so the window glides slower at low frame rates. data-stream's JSON still lists "spring-cursor" although HEAD removed the spring.
- Pointer-, press- or beat-only reads (0% with a still pointer at defaults): reactive-glass-grid, phase-shift, cross-stitch, halftone, quantum-superposition, magnetic-rgb (0.8% faint tail on the flowing filings), ring_slicer, bayer-dither-interactive (0% at a 10 fps step on a slow drag), x-ray-reveal; gen-stardust-nebula needs flares, bass or a pressed drag. reactive-glass-grid relaxation behind click rings is untested (fixed ripple age in the harness). data-stream's read is modest (~1% px).
- Broad gentle changes and other ideas above 3% px >4/255 at defaults: quantum-superposition cross-term 31–33% (meanAbs 0.016), hybrid-spectral-sorting Hann tint 22.7% (meanAbs 0.007), gen-symbiotic-neuro-lattice refractory undershoot 19.8% (meanAbs 0.005), interactive-voronoi-web read 15.6% (pulses always run), phase-shift up to 88% px on fast drags (geometry only, converges after the pointer stops).
- Double tone map on HEAD: quantum-superposition, gen-stardust-nebula (very pale picture that also mutes both new ideas).
- `time*slider` phase jumps on HEAD: wave-halftone (Wave Speed, which also drives the chromatic shift), interactive-voronoi-web (Pulse Speed), phase-shift, quantum-superposition (`floor(time*chaosSpeed)`), gen-symbiotic-neuro-lattice (camera = time × Speed). flux-core: whole-frame `sin(time*10)` flicker.
- Very dark default pictures on HEAD: wave-halftone (meanL 0.014), halftone (0.15), bayer-dither-interactive (0.09 — pixel scale is exactly 1 outside the pointer zone, so the dot mask is 0 there; its blue-noise threshold also shimmers with time).
- Slider issues on HEAD: cross-stitch "Unravel Chaos" drives only alpha/depth (0% RGB); halftone Screen Angle endpoints coincide (π period); voronoi Palette Shift is inert in the harness; magnetic-rgb `hasMouse` is always true in-canvas; hybrid-spectral-sorting Sort Sensitivity is weak on HEAD too. halftone numbers "Idea 1" twice.
- Own-format seeds with a matching clock are accepted by design and clear within ~1 s (hybrid-spectral-sorting, gamma-ray-burst, phase-shift, digital-compression, bayer-dither-interactive, rain).
- Fork timings were taken at load 10–25; superseded by the table above.
