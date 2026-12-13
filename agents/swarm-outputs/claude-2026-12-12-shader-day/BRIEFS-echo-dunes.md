# Idea Card: gen-echo-dunes (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), second pass of the first-round Sonnet list. Written before the WGSL edit (the ideas were prototyped as scratch variants first; the set below is the one that survived rendering).

```
SHADER: gen-echo-dunes
IDENTITY (one sentence): soft wind-carved sand ridges under a sunset sky, with heat-mirage distortion and
  cursor-centred acoustic echo rings.
KEEP VERBATIM: the domain-warped ridge sum, the SDF ridge shadows, all six earlier ideas (leeward slipface, wind streaks,
  crest saltation, avalanche tongue, stoss ripples, cornice lip), the sunset palette, mirage, echo rings, the persistence
  mix, the four saved params, ACES, A = HDR display RGBA.
ADD (4 native ideas, none needs a new pass; about 3 noise2 + 2 sin per pixel):
  7. Rolling skyline: the distant dunes undulate the sky / sand boundary instead of a straight band (the horizon blend is
     evaluated on a long-wavelength skyline offset).
  8. Sky-lit shadows: the shaded side of a dune is lit by the sky, not by nothing, so shadowed sand and slipfaces go
     cool instead of just darker (the blue shadows of desert photographs).
  9. Spindrift plumes: wind lifts sand off each crest and streams it downwind in thin streamers that fade with distance
     from the crest, gusting slowly. Anchored to the same ridge phase as the drawn crests.
 10. Echo returns: an acoustic ring flares warm-white where it crosses a crest or cornice lip, as an echo returns off a
     ridge. Local to ring crossings (a small footprint at the default pointer, larger with the pointer over the dunes).
FORBID on this file: a second ridge sum, new passes, a sun disc (the existing light direction comes from the sand side, so a
  sun in the sky would contradict it), changing which side is sky.
A PACKING: unchanged (HDR display RGBA).
RESCUES (kept apart from the ideas):
  R1. The cursor echo rings and click ripples took the pointer without the generative y flip (storage row 0 is the screen
      bottom): both are placed at row 1 - y now.
  R2. The ridge phase (ridgeA, ridgePhase, and ridgeHeight in the shadow march) multiplied absolute time by (1 + bass),
      and the echo ring multiplied it by (2 + mids * 8): the dunes and rings jumped by hundreds of radians with the music
      late in a session. Audio is a bounded phase offset now (bass * 2, mids * 8); silent audio is bit-identical.
TRIED AND DROPPED: two hazy far-dune silhouettes (washed out the indigo horizon band, a large identity change); interdune lag
  gravel (nearly invisible on this soft sand).
NOT TAKEN, noted for Noah: (a) the world is upside down in the app: sand at the top, sky at the bottom (horizon blends on
  p.y, which grows toward the screen top); an orientation call, like alien-flora. (b) windSpeed multiplies absolute time
  (time * windSpeed), so moving the slider jumps the ridges; a dt-free fix needs state. (c) crests travel toward -x
  (sin(k x + w t)) while the slipface, streaks and plumes treat +x as downwind, so the dunes creep upwind. (d) smoothBass
  reads extraBuffer[133] (the project notes list that range as not persisting); not verified here.
```
