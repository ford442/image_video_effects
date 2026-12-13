# Idea Card: gen-celestial-forge (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), the four single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-celestial-forge
IDENTITY (one sentence): contra-rotating greebled rings hammered at speed around a plasma
  core, with strike shockwaves, a cursor halo and a held forge surge.
KEEP VERBATIM: map() and the ring frames, all six header ideas (temper gradient, hammer
  flats, hammer scale, quench collar, Damascus lamination, strike heat along the blackbody
  locus), the four saved params, held / click behaviour, ACES, A = display RGBA.
ADD (2 native ideas, both shading-only: the 96-step march is already the cost):
  7. Stellar photosphere on the core: limb darkening (I = 1 - 0.65 * (1 - mu)) and
     convective granulation, bright cell interiors with dark intergranular lanes from a
     27-cell Worley field on the sphere that boils slowly. The flat peach disc becomes a
     star. Core pixels only.
  8. Corona streamers: on rays that missed everything, a radial falloff from the core's
     projected silhouette with integer-harmonic streamers that rotate slowly, scaled by Core
     Intensity. Costs only the pixels that already missed.
FORBID on this file: extra map() calls, new geometry, a new palette, springs.
A PACKING: unchanged, ACES display RGBA.
RESCUES (kept apart from the ideas):
  R1. Strike fronts and the cursor halo took the pointer without the generative y flip
      (storage row 0 is the screen bottom), so a click at the screen top fired its front in the
      lower half. They use row 1 - y now; the camera orbit keeps the raw pointer (a control, not
      a position).
CHECKED, not changed: rays that run out of steps and are shaded as hits are 0.6 % of pixels at
  the defaults (1.2 % at full complexity), but they sit on the grazing silhouettes of the thin
  rings as lines, not as speckle in empty space, and shading them is what keeps the edges whole.
NOT TAKEN, noted for Noah: (a) rd = ... - uv.y * vv ("negate so world-up is screen-up") has the
  same generative-flip issue as the other shaders; the forge is nearly symmetric, so the
  upside-down view is hard to see. (b) ringRot() multiplies absolute time by the Rotation
  Speed slider, so moving that slider jumps the rings (SHADER_UPGRADE_BATCH 3b time rule); a
  dt-free fix needs state.
```
