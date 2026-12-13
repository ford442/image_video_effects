# Idea Card: gen-hyper-labyrinth (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), the four single-file re-upgrades (hyper-labyrinth, cosmic-web-filament,
alien-flora, celestial-forge). Written before the WGSL edit.

```
SHADER: gen-hyper-labyrinth
IDENTITY (one sentence): a gyroid 4D maze rotating through the XW plane, dark metal walls
  with cyan/magenta neon veins on a near-black void, seen from an orbiting camera.
KEEP VERBATIM: the map() field and its four saved params, noclip start, ACES on display,
  A = persisted pre-ACES neon RGB + coverage alpha, and all six header ideas (maze midline,
  W-slice tint, cul-de-sac chambers, floor treads, W-modulated wall thickness, corridor
  step-count AO).
ADD (2 native ideas):
  7. Vein-cell neon rims: the soft vein discs (|pattern| > 0.35) get a hot, thin outline at
     the threshold where a cell begins, like glass tubing bent round each cell. Belongs here
     because it extends the vein field the shader already draws; no new motif.
  8. Wall advance/recede sheen: d|val|/dt at the hit from the XW + YZ rotation says whether
     a wall is closing over a surface point (amber) or opening away from it (ice). It reads
     the 4D motion off the 3D slice, reusing the gradient the cul-de-sac idea builds.
FORBID on this file: springs, extra ripple overlays, new palettes, anything that changes the
  maze topology or the saved sliders.
A PACKING: unchanged, persisted pre-ACES neon RGB + alpha.
RESCUES (kept apart from the ideas):
  R1. The click front used pow((length - radius) * 28, 2.0): the base is negative inside the
      ring, and pow of a negative base is undefined in WGSL (NaN on GPUs that compute
      exp2(y * log2(x))). Squared directly: identical wherever it was defined.
  R2. Click centres and the held-pointer warp were mirrored in y: generative input presents
      storage row 0 at the screen bottom, so the pointer sits at shader row 1 - y.
NOT TAKEN, noted for Noah: the camera's vertical term is subtracted (rd = ... - up * uv.y)
  while the generator stage shows storage row 0 at the bottom, so the maze may be upside
  down in the app (the 2026-11-08 rescue judged "right-side-up" from a harness PNG, which is
  unflipped). It is a mirror, not a rotation, so it is hard to see on a gyroid; check on a
  real GPU before anyone changes it.
```
