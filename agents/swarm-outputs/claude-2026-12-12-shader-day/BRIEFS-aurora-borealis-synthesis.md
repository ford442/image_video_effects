# Idea Card: gen-aurora-borealis-synthesis (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), second pass of the first-round Sonnet list. Written before the WGSL edit.

```
SHADER: gen-aurora-borealis-synthesis
IDENTITY (one sentence): a 20-step volumetric march through draped, ray-streaked aurora curtains with an
  altitude palette (blue-magenta edge, 557 nm green, 630 nm red) and click-launched substorm arcs.
KEEP VERBATIM: the march and noise, emissionAltitude, pleats and parallax, pulsating columns, lower-border
  rim, substorm arcs, the A-excludes-the-base-image packing, the four saved params, ACES.
ADD (3 native ideas, all cheap: one noise3 + one hash3 + one cos per step, one hash per pixel):
  7. Flaming aurora: brightness fronts that climb the rays, a quick leading (upper) edge with a long
     decaying tail below, phase-shifted smoothly across x so patches of rays flare together and the fronts lean,
     plus a per-ray jitter. Constant rate; bass nudges the phase by a bounded offset, never the clock rate.
  8. Fold-edge brightening: where a curtain's pleat leans most it is seen nearly edge-on and the line of sight
     crosses more emitting gas, so the steep part of each fold glows. Reuses the pleat's own phase (cos of
     the arg that feeds sin for the fold).
  9. Starlight through the veil: a sparse twinkling star field that shows through the dark gaps between curtains
     and is extinguished where the aurora is bright. Not part of the aurora glow layer (A stays aurora only).
FORBID on this file: new march passes, a new palette, changing the saved params' meaning, springs.
A PACKING: unchanged (A = linear aurora glow + coverage alpha; writeTexture = ACES display).
RESCUES (kept apart from the ideas):
  R1. Substorm arcs took the pointer in top-down coordinates against y-up storage coordinates: an arc was placed
      at the mirrored row and its front, written to rise poleward (screen up), descended. The arc loop uses
      uvTop = (u, 1 - v) so it matches the pointer and rises.
CHECKED, not changed: pow / log bases, NaN risk, hash precision at t = 600.
NOT TAKEN, noted for Noah: (a) motion_offset multiplies absolute time by the Speed slider and the pointer
  position (storm * time), so moving either teleports the sky and more the longer the page has run; a fix needs
  an integrated state (a dt-free fix cannot keep the drift). (b) applyGenerativePrimaryControls feeds the same four
  sliders a second time (intensity, speed, scale, mouse), plumbing that predates this pass.
```
