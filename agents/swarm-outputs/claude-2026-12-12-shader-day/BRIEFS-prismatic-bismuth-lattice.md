# Idea Card: gen-prismatic-bismuth-lattice (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), third round of single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-prismatic-bismuth-lattice
IDENTITY (one sentence): a raymarched, endlessly folding skeletal bismuth hopper-crystal expanse, shaded with thin-film
  iridescence and a Bi2O3 oxide film, orbiting on a slow camera, with click-launched oxidation fronts.
KEEP VERBATIM: the six Ideas in the header (hopper terrace ledges, oxide tarnish-order film with click fronts, screw-dislocation
  spirals, Kikuchi bands, hollow hopper pit, spectral rim glint), the fold DE, the camera and its held-orbit, the temporal history
  with its acesInverse decode, the alpha rule, the four saved params.
ADD (3 native ideas, all shading-side; the 110-step march is untouched):
  7. Metallic Fresnel reflection: bismuth is a metal (silver with a pink cast, F0 ~ 0.7) and the description promises "metallic
     Fresnel reflection", but the shading was diffuse + a specular lobe, so the crystals read as pastel plastic. Schlick Fresnel
     with a metal F0 reflects a procedural studio (cool sky gradient, a warm key softbox, a horizon strip), tinted by the film
     colour, so edges and glancing faces go silver.
  8. Cleavage-facet flash: bismuth cleaves into mirror-like facets. Each terrace ring on each box face gets its own small hashed normal
     tilt and glints (a tight specular lobe) when the camera orbit or the pointer-steered key light sweeps across it, so terraces flash
     in turn instead of the whole face lighting at once.
  9. Tarnish creep: the oxide thickness breathes in slow waves running across the terrace levels (period ~18 s, constant rate), so the
     film colours move at silence (only mids moved them before, and the camera orbit).
  (A distance-field crevice occlusion was tried as idea 8 and dropped: the fold's step rounding makes the DE inexact, so it darkened every
   face by ~10% and amplified HEAD's vertical marching hairlines. It is not in the diff.)
FORBID on this file: new geometry in the DE, a second march, new passes, changing the saved params' meaning.
A PACKING: unchanged (ACES display RGBA in A).
RESCUES (kept apart from the ideas):
  R1. The click oxidation front was mirrored in y: dlt = (uvFull - r.xy) compares uvFull (row 0 at the screen bottom in generative
      mode) with r.xy (from the screen top). Measured on HEAD: a click at screen-top 0.2 puts the front's diff centroid at 0.629 and
      one at 0.8 at 0.370. The click is now placed at (r.x, 1 - r.y).
  R2. Time x audio in the screw spirals: screwPhase = ... - time * (1 + bass * 1.2) jumps the phase of every spiral whenever bass changes
      (at t = 600 a 0.1 change in bass is a ~72 rad phase step). Now time + bass * 1.5: a constant rate plus a bounded offset. Silent
      audio is bit-identical.
CHECKED, not changed: the camera is right-side-up in generative (rd = uv.x * right + uv.y * up, uv.y up on screen), the key light follows the
  pointer on screen (pointer at the top lights from higher), the acesInverse decode of the trail (the bass boost still compounds ~1.12 -> ~1.22
  in the steady-state trail at full bass; note only).
NOT TAKEN, noted for Noah: (a) holding the pointer jumps the camera (theta += (mouse.x - 0.5) * 1.5 pi, zoom * 0.85) with no easing, since there is
  no state to ease with. (b) The bass boost on the display is read back into the trail (see above).
```
