# NOTES — fork C

## boids-rgba-ecosystem
- Idea 3 murmuration agitation wave: travelling iso-bands of the smoothed predator field (5 exact taps of s2 at r=5px)
  darken/brighten flocker colour where predator:flocker ratio is high. Bass deepens banking (amplitude only, phase fixed rate).
- Idea 4 grazed-meadow relief: resource field lit as heightfield from existing 3x3 taps.
- Per-idea at defaults (120f, 384²): Idea 3 25.3% px, Idea 4 96.1% px. vs HEAD 93.6%; meanL 0.165 -> 0.155.
  audio (0.8,.3,.3) vs silent 24.4% px. T0=600: no NaN.
- A packing unchanged raw (s1,s2,resourceVal,toxin). Timing 1.0-1.36 min ratio, p25 1.04-1.26 (after trimming 4 bilinear
  samples to exact loads); HEAD-copy control 1.04/1.18.
- Open call (not rescued): at defaults HEAD's flock diffuses to a uniform haze (s1≈0.09, s2≈0.01 by 120 frames) — no
  discrete flocks form; flocking only visible after mouse/ripple seeding.

## cyber-organic-ecosystem
- Idea 4 phosphor afterglow: exp decay of reveal behind scanPos (wrapped); bass lengthens 0.07->0.20 and brightens.
- Idea 5 quantised sensor readout: in scan-only reveal, 4-level posterise + odd-row dim (gid.y parity); treble deepens raster.
- vs HEAD 10.9% px; Idea 4 10.9%, Idea 5 1.5% (before bump to 4 levels / 0.62 dim). audio vs silent 39.6%. meanL 0.425->0.426.
- A packing unchanged raw. Timing ratio min 1.02-1.09 (control 1.07).
Gates: precommit, naga-wasm, dead-sliders, extrabuffer — pass for both. JSON: description appended, `audio-reactive` feature added.
