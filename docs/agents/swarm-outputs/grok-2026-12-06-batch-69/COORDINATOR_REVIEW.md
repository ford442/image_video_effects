# Coordinator review — cursor/batch-69

Cards were written in `BRIEFS.md` after the HEAD renders and before the WGSL edits. Each numbered idea has a `// ── Idea` comment in the shader.

| Shader | Verdict | Why |
|---|---|---|
| dimension-slicer-guided | pass | Variance-adaptive epsilon and the occlusion lip sit on the existing cut and guided window. The lip is the dark face of the bright edge. Params unchanged. |
| mouse-neural-dreamscape | pass | Saltatory nodes and the refractory wake use `sAlong` and the packet the file already had. Hebbian trace still lands after the wake. A stays raw sim. ACES is display-only. |
| chroma-shift-grid | pass | Phase sweep, rim-weighted split, and grout are the existing grid. Cauchy split kept, not extended. Lens Distortion was dead (0.1%) and now bows in cell units (35%). |
| mouse-voronoi-mosaic | pass | Facet relief and the green thick edge use the cell id and the distance to the came. Lead, bow, and patina stay. |
| interactive-pixel-wind-structure | pass | Specks and the cross-gust use coherence and the flow vector the LIC already follows. A is pre-ACES so the trail does not compound. |
| mouse-fluid-coupling | pass | Confinement and the film rim use the velocity and density the solver already stores. Pointer state moved out of extraBuffer into the free C.z channel, which is what makes the old street and the new rim show up. |
| gen-harmonic-ferrofluid-kinetics | pass | Labyrinth is gated to the troughs, so the pinched spikes stay. Tip transmission is an extra term on Subsurface Intensity, not a replacement of the fresnel subsurface. No new AO. |
| perspective-tilt | pass | Mount is the plane hit just outside the print. Bow is zero when the pointer is centered. The plane intersection is unchanged. |

Formula names: vorticity confinement on fluid only. No other new §12.2 row. No row is on more than one file in this batch.

Saved `params` were not renamed or re-defaulted. `upgraded-rgba` was added only on neural and wind, which gained ACES on the display.

Slider sweeps (min vs max, percent of pixels, threshold 12/255 per RGB sum) are in `NOTES.md`. Nothing is under 1%. The thinnest are neural pulse (2.2%, a thin packet), fluid viscosity (2.2%), and fluid color absorption (2.4%, the trail).

Real-GPU visual QA was not run. This VM has no GPU.
