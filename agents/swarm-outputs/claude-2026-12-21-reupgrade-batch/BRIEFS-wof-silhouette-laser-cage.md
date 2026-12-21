# Idea Card: gen-wof-silhouette-laser-cage (2026-12-21, written before the WGSL edit)

HEAD render (3-pass graph seed → flood ×9 → render, 256 px, 30 frames to t = 4, defaults, guard off, silent): meanL 0.295 stand-in / 0.535 over the synthetic photo + depth, nan 0, no validation error. Red contour rings at three offsets and normal spokes around the two dancers; healthy. §3b check: `length(dv)` guarded by `hasSeed`; snap is a closed form of time / click stamps; face guard default off. RESCUES: none.

```
SHADER: gen-wof-silhouette-laser-cage
IDENTITY (one sentence): a red laser cage of three contour rings and normal spokes follows the cast's silhouette at a distance read from a jump-flood field, builds over a 10 s segment and snaps shut white-hot on the drop.
KEEP VERBATIM: 4 saved params and roles (Cage, Threshold, Decay, Face Radius default 0 = off); seed + flood passes untouched (A packing seed uv, inside, pass count); the three-ring + spoke cage, build/snap envelope, hug flash, haze; `_wof.wgsl` face guard (held pointer moves it); procedural dancers fallback.
MECHANISM INTERROGATION:
  tactic 3 (promote an intermediate): the flood field holds the nearest seed per pixel — how fast that seed moves as the pixel moves (|Δseed| / |Δpixel|) is 1 along a straight edge and ~0 in the fan outside a convex corner. That is a corner detector for free.
  tactic 2 (the real thing): laser light diffracts and disperses at sharp edges; a club cage pulses per band; a hand on the bars pinches them; a strobe drop flares anamorphically in the lens.
ADD (4 native ideas):
  1. Harmonic iso-contour cage — ring k = 1/2/3 pulses with bass / mids / treble (plasmaBuffer[0].xyz): each ring's width, brightness and a small radial breathing follow its own band, so the cage reads as a three-band meter wrapped around the cast. Zero change in silence.
  2. Chromatic laser diffraction at sharp silhouette corners — two extra flood reads give the corner factor; in corner fans the three ring distances split per channel (R/G/B at slightly different radii) into rainbow fringes plus a faint white diffraction core. Straight edges stay pure red.
  3. Pointer cage pinch — while the pointer is held, rings within ~0.18 of it are pulled in toward the silhouette (local cageR shrink, Gaussian falloff) and glow hotter, as if a hand squeezes the bars; the existing held-pointer face-guard move is kept.
  4. Drop lock-and-flare — on the snap envelope the ring crossings throw anamorphic horizontal flare streaks (6 extra flood taps along x accumulate ring intensity, falloff with distance), so the drop flashes lens-wide.
FORBID on this file: touching the seed / flood passes, springs / extraBuffer state, IQ palettes, a second distance field, new params, changing the cage geometry at rest, anything inside the face guard.
A PACKING: unchanged (render writes the flood texel through).
PARAMS: no new params. 1 rides audio, 2 is ambient but only at corners (small default-look change), 3 rides the held pointer, 4 rides the existing snap envelope (clicks / bass / segment drop).
```
