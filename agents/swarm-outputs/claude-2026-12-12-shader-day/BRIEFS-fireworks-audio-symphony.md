# Idea Card: gen-fireworks-audio-symphony (fireworks re-upgrade, 2026-12-14)

Batch: Claude, the four fireworks re-upgrades Noah asked for. Written before the WGSL edit.

```
SHADER: gen-fireworks-audio-symphony
IDENTITY (one sentence): a fireworks display conducted by the music, where bass onsets size the
  shells, mids layer secondary voices and treble crackles, with energy and hue latched at burst.
KEEP VERBATIM: onset primary, band-tinted stars, energy/centroid latch, wavefront-lit stars,
  antiphonal secondary voices, treble staccato chains, mouse shell, the four saved params,
  ACES display, A packing of the existing latch texels.
ADD (2 native ideas, both from the spectrum the app already writes to extraBuffer[5..132]):
  1. Spectral silhouette bursts: while the mortar climbs, its shell latches an 8-octave average
     of the FFT (two state texels per shell, frozen at burst like the energy latch). Primary
     star speed is scaled by the latched band for its direction, bass at the bottom of the
     shell and air at the top, so a bass-heavy moment bursts bottom-heavy and a bright one
     opens upward. A flat or silent spectrum gives the round shell of HEAD.
  2. Overtone pistil rings: inside the primary, two small rings at 1/2 and 1/3 of its reach
     (the 2nd and 3rd harmonics) burn a little longer, lit by the latched mid octaves and
     upper octaves respectively, in hues half a turn and a third of a turn away.
FORBID on this file: live-audio popping after burst, new sliders, new state outside row 0.
A PACKING: ACES display RGBA; row 0 state texels gain (7..8,0) for shells 6..7 and
  (10..25,0) for the spectral latches.
RESCUES (kept apart from the ideas):
  R1. sparkPos put each star at o + v * exp(-drag t): every star sat at full radius on the
      first frame of a burst, then shrank back toward the centre. Stars now travel out and
      slow down to the same final radius.
  R2. Launch Density divided absolute time (time / (2.4 / density)), so moving the slider
      jumped every shell's phase by t * d(1/cycle): hundreds of cycles at t = 600. It now sets
      how many shells fly (4.4 to 7, six at the default) on a fixed clock, with a soft gate.
```
