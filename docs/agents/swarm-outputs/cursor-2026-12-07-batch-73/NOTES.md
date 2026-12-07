# NOTES — cursor/batch-73 (2026-12-07)

Third pass. Existing Ideas lines and saved slider names/defaults stayed. Two subject-native adds each. No new saturated formula. No JSON edits, so shader lists were not regenerated for this batch.

SwiftShader only (`SRC=img`, 160², JSON defaults, audio 0). Not real-GPU QA. `nan=0` on every render, including `T0=600`.

## Kept and packing

| Shader | Kept | A packing |
|---|---|---|
| particle-dreams-hdr | layer rates, eye, parallax, energy-conserving bloom, pupil rim, knee 0.88 | raw HDR rgb + exposure. C unread |
| edge-glow-mouse-em | soft core, filings, flux, leading edge, pointer track in A (0,0)/(1,0) | ACES display; those two texels stay the track |
| circuit-breaker-explosion | prism, voltage drop, latch thresholds, arc, fuse, sine jitter | A.rgb ACES; A.a latch |
| hyb-kaleidoscope-pulse | integer wedges, fold tint, twist at 0.462, groove pulse, circular stop | none. A still not written |
| ink_dispersion_alpha | dots, ring, wick, fringe, back-run, fibre stretch | pre-ACES ink in A. Cockle sheen on writeTexture only |
| chroma-shift-grid | Cauchy split, cell-unit bow, phase offset, grout | ACES display |
| chromatic-folds-gemini | three octaves, prism, branch cut, crease lamp, fibre, scuff, feedback 0.875 | pre-ACES RGB in A |
| dimension-slicer-guided | snap, rift-normal aberration, adaptive epsilon, occlusion lip, filter window | ACES display |
| mouse-fluid-coupling | thinning deposit 0.07, street, confinement, rim, pointer packed in C.z | raw vel.xy, packed pointer, density |
| mouse-voronoi-mosaic | bow, lead, patina-needs-a-click, relief, bottle-green edge | ACES display |

## What the renders showed

HEAD was never blank. Edit vs HEAD, percent of RGB pixels moved (tol 8/255 on the left panel):

- particle-dreams-hdr 3.8% — motes read as small dashes outside the pupil
- edge-glow-mouse-em 24% — equipotential rings around the core, filings still radial
- circuit-breaker-explosion 10.5% — scorch and arc roots sit on the existing grid
- hyb-kaleidoscope-pulse 11% — tube, grooves, and stop still the picture
- ink_dispersion_alpha 36% — drip foot on the dots; sheen is not stored
- chroma-shift-grid 58% — ribs across the cells; still a grouted grid
- chromatic-folds-gemini 4.5% — valley and tooth only where the crease already is
- dimension-slicer-guided 20% — the band is still the cut; haze is the middle, not the lip
- mouse-fluid-coupling 1.6% parked, 12% once the pointer drags (a wake behind the stroke)
- mouse-voronoi-mosaic 28% — reamy streaks on the single no-click pane; pontil at the corner

`T0=600` stayed structured. Folds settled darker (meanL 0.20 vs 0.30 near t=0) and was not flat. No non-finite pixels.

## Sliders

Min vs max moved the picture on every slider, with two input conditions:

- Fluid Vortex Strength is 0% with a parked pointer (no street, no draft) and 10% along a drag. Viscosity is 1.6% parked and 3.3% on a drag. The decay is still the 0.92–0.99 range.
- Mosaic Edge Thickness is 0% with no clicks (one pane, no lead) and 29% with three ripples.

Color Cycle on edge-glow moves about 5%. That hue shift is the slider's whole job.

## Gates

Naga precommit 10/10, extraBuffer violations 0, pasted headers 0. Dead-slider audit on these ten: 0 new dead. That run rewrote `reports/dead_sliders_audit.json` and `.md` down to 10 definitions; both files were restored from HEAD.
