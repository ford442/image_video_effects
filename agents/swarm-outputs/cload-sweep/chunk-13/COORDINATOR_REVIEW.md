# Coordinator review — opus/cload-sweep-13 (LIST rows 258–277, files 241–260 of 267)

HEAD is origin/main 51cabea (main has not moved, so there was nothing to merge). Triage: none of the 20 reads C (literal or helper), none is in multipassRegistry or a nextShader chain.

**Method.** Same as chunks 2–12: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any of the 40 renders). NEW frame 3 with vs without the magenta seed is 0.0% in all 20 files. Pointer-, click-, beat- and moving-source reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps; SRCMOVE for moving content); see NOTES-f1…f10. Chunk 12's lesson worked: 9 of 20 reads now show at defaults with a still pointer because they hold a quantity that moves on its own.

**Timing.** All 20 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control. The forks' numbers (load 15–25; up to 1.42) are superseded. Every file is ≤ 1.21 except rgb-ripple-waves at 1.30 / 1.31: HEAD is a very cheap pass and the extra cost is two single-texel state loads plus two ring distances, so there is nothing to trim without dropping the read. Accepted at budget, flagged (as mouse-chromatic-explosion in chunk 10).

| file | 256² | 384² |
|---|---|---|
| warp_drive | 1.10 (ctl 1.02) | 1.07 (ctl 0.98) |
| volumetric-god-rays | 1.02 (ctl 0.97) | 1.04 (ctl 1.02) |
| spec-spherical-harmonics-light | 1.12 (ctl 1.04) | 1.14 (ctl 1.07) |
| pixel-sort-radial | 1.14 (ctl 1.04) | 1.12 (ctl 0.98) |
| breathing-kaleidoscope | 1.14 (ctl 1.03) | 1.17 (ctl 1.07) |
| double-exposure-hdr | 1.07 (ctl 1.02) | 1.10 (ctl 0.99) |
| thermal-vision | 1.12 (ctl 1.00) | 1.15 (ctl 1.02) |
| sim-volumetric-fake | 1.06 (ctl 0.99) | 1.12 (ctl 0.99) |
| halftone-reveal | 1.14 (ctl 1.00) | 1.19 (ctl 1.01) |
| hyb-hex-voronoi-distort | 1.14 (ctl 1.04) | 1.11 (ctl 1.00) |
| engraving-stipple | 1.20 (ctl 1.05) | 1.13 (ctl 0.97) |
| pp-ssao | 1.05 (ctl 1.00) | 1.08 (ctl 1.03) |
| hybrid-noise-kaleidoscope | 1.07 (ctl 0.99) | 1.07 (ctl 1.02) |
| polka-wave | 1.11 (ctl 1.03) | 1.13 (ctl 1.00) |
| sonar-pulse | 1.21 (ctl 1.09) | 1.18 (ctl 0.99) |
| rotoscope-ink | 1.13 (ctl 1.01) | 1.14 (ctl 1.07) |
| nano-assembler | 1.21 (ctl 1.01) | 1.20 (ctl 0.99) |
| interactive-rgb-split-explosion | 1.20 (ctl 0.96) | 1.21 (ctl 1.01) |
| radiating-displacement | 1.15 (ctl 1.01) | 1.05 (ctl 1.01) |
| rgb-ripple-waves | 1.30 (ctl 0.98) | 1.31 (ctl 0.99) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fork fix | verdict |
|---|---|---|---|---|---|
| 258 | warp_drive | aurora packet afterglow: held packet emission (τ 0.06 s), own hue | — | fork: τ 0.1 / gain 0.22 washed 72% px at 60 fps | PASS. Shows at defaults (rings travel); faint inner echo ring at a 10 fps step |
| 259 | volumetric-god-rays | mote glint afterglow: held glint (τ 0.3 s), warm white | drifting dust motes | fork: slow twinkle showed 0% → sharp flash spikes | PASS. Read modest (~2% px, sparse motes) |
| 260 | spec-spherical-harmonics-light | SH probe hysteresis: held SH lighting (rise instantly, fall τ 0.35 s), multiplies the live photo | — | fork: dent-recovery idea dropped (HEAD press is inert) | PASS. Held lighting enters before ACES but is a bounded 0..4 multiplier, not colour. Needs moving content |
| 261 | pixel-sort-radial | sorted-run relaxation: held sort pressure (τ 0.3 s), live colours re-sampled | — (HEAD has four) | fork: τ 0.2 showed 0% → 0.3 | PASS. Shows while the breathing rim shrinks; weak at 10 fps |
| 262 | breathing-kaleidoscope | midrib persistence-of-vision streak: held rib/spark emission, τ = ¼ wedge sweep | — | fork: fixed τ 0.1 washed 79.6% px | PASS. Shows at defaults (wheel spins); broad gentle warming at 60 fps (48% px, meanAbs 0.018) |
| 263 | double-exposure-hdr | plate-drag light trail: held light emission (τ 0.2 s), warm streak | — | none | PASS. Pointer-driven; weak at 10 fps |
| 264 | thermal-vision | bolometer thermal lag: held scene signal (τ 0.12 s), noise added after the lag | spot-meter reticle | fork: lagging the noise changed 51% on a still photo → noise after lag | PASS. Needs moving content (65.6% px at 60 fps on SRCMOVE) |
| 265 | sim-volumetric-fake | mote glint persistence: brightest glints (top ~5%) held, τ 0.12 s | — (HEAD has four) | fork: threshold added (unthresholded = 44% haze) | PASS. Shows at defaults (17.6% px at 60 fps); softens HEAD's per-frame mote strobe |
| 266 | halftone-reveal | drying-ink wake: held reveal coverage (τ 0.2 s) in the halftone/photo blend | black-plate misregistration | none | PASS. Pointer-driven; misregistration 2.6% px |
| 267 | hyb-hex-voronoi-distort | cooling crack embers: held seam heat (τ 0.18 s), dull red | hex grout line | none | PASS. Shows at defaults (seams drift); grout 8.4% px, meanAbs 0.003 |
| 268 | engraving-stipple | fresh-cut copper gleam: held burin cut (τ 0.18 s), copper deficit | — | none | PASS. Shows at defaults (tool packets move): 9.7% px |
| 269 | pp-ssao | temporal kernel accumulation: AO estimate accumulated (τ 0.3 s) with depth-change rejection | — | none | PASS. AO state, never colour. Weak at defaults (0.2% px >4/255; smooth synthetic depth) |
| 270 | hybrid-noise-kaleidoscope | glint comet tail: held seam glint (τ 0.18 s), warm white | seam glint runner | fork: seam core widened (read showed 0.1–0.2%) | PASS. Runner 5.7% px at frame 1 |
| 271 | polka-wave | wet ink set-off: per-channel held ink absorption (τ 0.15 s) | — (HEAD has four) | none | PASS. Shows at defaults (wave runs); modest (meanAbs 0.0013) |
| 272 | sonar-pulse | PPI phosphor afterglow: held pulse energy (τ 0.15 s), sonar green | — | none | PASS. Shows at defaults: 27.4% px |
| 273 | rotoscope-ink | light-table onion skin: held traced line (τ 0.15 s), blue pencil | — | none | PASS. Weak on smooth photos (0.2–0.5% px); 11.6% on textured content |
| 274 | nano-assembler | re-assembly lag: held mouse scatter, τ from Rebuild Speed (0.45→0.12 s) | — | fork: weld-seam idea dropped (0.1% px) | PASS. Pointer-driven; 0.1% on a slow drag at 10 fps |
| 275 | interactive-rgb-split-explosion | dispersive pointer lag: R/B prism centres in C (0,0) trail the pointer (0.05 / 0.12 s) | — | none | PASS. Pointer-driven; broad under fast drags (67% px), settles to HEAD |
| 276 | radiating-displacement | viscous ring-down: held displacement (τ 0.25 s), state only | bow push of a moving source (previous pointer in C (0,0)) | fork: ring-down alone showed 0% (HEAD inert on the stock photo) | PASS. HEAD itself is inert on low-saturation photos; additions show only with a moving pointer over saturated colour |
| 277 | rgb-ripple-waves | dispersive source lag: R/G/B ring centres in C (0,0)/(1,0), τ ∝ (550/λ)² | — | fork: direction maths simplified | PASS at budget (1.30 / 1.31). Pointer-driven; broad when moving (80–86% px) |

No rescues this chunk (every HEAD rendered identically twice; radiating-displacement's fork called its change a rescue, but HEAD has no race — it is listed as a weak read instead). No coordinator code fixes.

## Open calls (listed, not fixed)
- Weak or conditional reads: radiating-displacement (HEAD inert on low-saturation photos; shows only with a moving pointer over saturated colour), pp-ssao (smooth synthetic depth), rotoscope-ink (smooth photos), volumetric-god-rays (sparse motes), polka-wave (modest). Pointer-only: halftone-reveal, double-exposure-hdr (click-flash trails untested: fixed ripple age), nano-assembler, interactive-rgb-split-explosion, rgb-ripple-waves; moving content only: thermal-vision, spec-spherical-harmonics-light; pixel-sort-radial shows while the rim shrinks. Several are weak at a 10 fps step on slow drags.
- Broad changes: breathing-kaleidoscope warming at 60 fps (48% px, meanAbs 0.018); interactive-rgb-split-explosion (67%) and rgb-ripple-waves (80–86%) under fast drags (geometry only, settle to HEAD). Other ideas above 3% px >4/255 at defaults: hyb-hex-voronoi-distort grout 8.4%, hybrid-noise-kaleidoscope seam runner 5.7%.
- spec-spherical-harmonics-light: the held lighting enters before ACES; accepted because it is a bounded 0..4 multiplier on the live photo, not stored colour (same rule as film-cross-process in chunk 9).
- warp_drive shows a faint inner echo ring at a 10 fps step.
- Stale JSON text (JSON diff is limited to description + `temporal`): warp_drive ("Diagnostic A packing preserved."), nano-assembler `feedbackPacking`.
- HEAD issues: spec-spherical-harmonics-light pointer press inert, Normal Scale / Specular weak on smooth depth; pixel-sort-radial per-frame jitter hash, relaxing runs point at the current pointer; sim-volumetric-fake motes re-roll every frame (glint softens, does not remove, the strobe); breathing-kaleidoscope Segments maps mix(3,14,p) so the default gives ~69 wedges, `time*rotationSpeed` jumps; sonar-pulse phase = time × (speed incl. bass) jumps; polka-wave K plate ink is (0,0,0), `time*speed` jumps; hybrid-noise-kaleidoscope header says generative but it is filed under hybrid, static at defaults except hue; rotoscope-ink Edge Threshold / Ink Density weak on the photo; thermal-vision Thermal Blur weak; engraving-stipple Light Rotation endpoints coincide; pp-ssao Quality steps are discrete; interactive-rgb-split-explosion Ripple Strength inert without clicks; volumetric-god-rays shaft very faint at defaults; rgb-ripple-waves default picture very dark (meanL ~0.12); halftone-reveal numbers Idea 1/2 twice.
- Own-format seeds with a matching clock are accepted by design and clear within ~1.5 s (hyb-hex-voronoi-distort, engraving-stipple, pp-ssao, double-exposure-hdr, spec-spherical-harmonics-light, pixel-sort-radial, radiating-displacement, rgb-ripple-waves).
- Fork timings were taken at load 15–25; superseded by the table above.
