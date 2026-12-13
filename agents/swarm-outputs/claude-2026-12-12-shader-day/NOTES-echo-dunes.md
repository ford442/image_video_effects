# Notes: gen-echo-dunes re-upgrade (2026-12-13)

Card: `BRIEFS-echo-dunes.md`.

## Kept verbatim
The warped ridge sum, SDF ridge shadows, the six earlier ideas, sunset palette, mirage, echo rings, persistence mix, the four saved params
(byte-exact; the JSON only gained words in `description`), ACES, A = HDR display RGBA.

## Ideas in the diff (header numbering 7 to 10 in the code comments)
- 7, rolling skyline: `skylineY` feeds `horizon` (two sines plus a low-frequency `noise2`).
- 8, sky-lit shadows: `shade` from the SDF shadow and the slipface; the shaded colour is multiplied by a cool tint and gains a little sky colour.
- 9, spindrift plumes: `downwind` (distance in wavelengths from the crest, from `ridgePhase`), `plumeBody`, `plumeStreak` (moving at a constant rate), `gust`.
- 10, echo returns: `echoField * (crest * 5 + cornice * 3)` in warm white.

## Rescues in the diff
- R1: `mouse` and the click `center` use row `1 - y`. Proof (256 px, a click ripple at age 0.4 s; its centroid in screen-top fraction): a click at 0.2 lands at 0.796 on HEAD and
  0.202 now; a click at 0.8 lands at 0.200 on HEAD and 0.796 now.
- R2: `ridgeHeight`, `ridgeA`, `ridgePhase` use `time * windSpeed + bass * 2` and the echo ring `time * 2 - mids * 8`. Share of pixels that move more than 2 % when steady audio goes 0 to 0.1:
  HEAD 37.9 % at t = 4 and 43.6 % at t = 600 (it grows with the session's age); edit 23.6 % and 24.7 % (flat, and lower: what remains is treble and mids driving their own terms).
  Silent audio is bit-identical to HEAD by construction (the added terms are zero).

## Sliders (JSON min to max, 192 px, 4 frames, % of pixels moving more than 2 %)
duneScale 50.3, windSpeed 51.8, mirage 99.2, echoRings 16.1.

## Footprints against the rescue-only baseline (400 px, t = 3, % of pixels changed by more than 2 %)
rolling skyline 20.5, sky-lit shadows 19.5, spindrift plumes 13.7, echo returns 2.3 at the default pointer (3.1 with the pointer over the dunes; local to ring crossings).

## Cost
Interleaved SwiftShader timing at 384 px, 5 rounds, median per-round ratio 0.93 (HEAD frames swing 35 to 59 ms, the edit sits at 40 to 41): call it about 1.0 x HEAD.

## Tried and changed
- Two hazy far-dune silhouettes replaced the horizon band's indigo with a lavender wash: dropped for the rolling skyline.
- Interdune lag gravel was nearly invisible on the soft sand: dropped.
- Shade and plumes were first too faint to see at 800 px; gains were raised until each had a clear footprint.

## Proof limits
SwiftShader only, 400 px and 800 px stills at t = 3. nan = 0 at t = 600 with audio and a held pointer, at all sliders 1 with audio 1, at all 0, and with two clicks. Real-GPU look not checked.
Plumes move, which a still cannot show.

## Open, not changed
See the card: the world is upside down in the app (sand on top, sky at the bottom); `time * windSpeed` jumps with the slider; the crests creep toward -x against the +x wind the shader's other ideas assume;
`smoothBass` reads `extraBuffer[133]` (not verified here).
