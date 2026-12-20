# Idea Card: gen-cymatic-plasma-mandalas (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), second pass of the first-round Sonnet list (cymatic, aurora, echo-dunes, cyber-terminal). Written before the WGSL edit.

```
SHADER: gen-cymatic-plasma-mandalas
IDENTITY (one sentence): a rotation-folded kaleidoscope of glowing plasma petals whose rings, sand and
  spokes are the nodes of audio-keyed standing waves.
KEEP VERBATIM: the fold, the plasma petal SDF and chromatic aberration, all six earlier ideas (three-band
  interference, standing-wave sand speckle, antinode bellies, circular nodal rings, angular Chladni
  spokes, belly evacuation), the four saved params, held swirl, ripples, depth write, ACES, A/C = display RGBA.
ADD (2 native ideas, shading-only, no new passes):
  7. Chladni plate figure: the square-plate nodal pattern P = cos(n pi x)cos(m pi y) - cos(m pi x)cos(n pi y)
     drawn as fine sand lines on a mirror-folded plate (the mirror makes the figure seamless across sector
     boundaries). The Cymatic Frequency slider (plus the mids and a slow bounded wander) selects the mode, so
     sweeping the frequency retunes the figure the way a function generator does on a real plate.
  8. Film iridescence: the liquid film's thickness is the summed wave, so the plasma hue is keyed to surface
     height (crests and troughs carry opposite hues), the thin-film look of a vibrating soap or oil surface.
FORBID on this file: new geometry in the petal SDF, a second fold, new passes, springs.
A PACKING: unchanged, ACES display RGBA.
RESCUES (kept apart from the ideas):
  R1. The swirl's cursor centre took the pointer without the generative y flip (storage row 0 is the screen
      bottom), so the swirl sat mirrored from the pointer. Flipped after the spring.
  R2. Click ripples used uv01 - ripple.xy with the same missing flip; ripple centres use row 1 - y.
CHECKED, not changed: seams (all angular multipliers are integers after round()), pow / exp bases, NaN risk.
NOT TAKEN: the extraBuffer[133..138] spring is dead (the buffer does not persist; mouseUv = rawMouse every
  frame). Removing it is dead-code cleanup, not an upgrade.
```
