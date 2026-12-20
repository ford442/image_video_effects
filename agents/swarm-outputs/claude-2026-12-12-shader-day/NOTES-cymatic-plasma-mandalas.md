# Notes: gen-cymatic-plasma-mandalas re-upgrade (2026-12-13)

Card: `BRIEFS-cymatic-plasma-mandalas.md`.

## Kept verbatim
The fold, the plasma petal SDF and chromatic aberration, all six earlier ideas, the four saved params
(byte-exact; the JSON only gained words in `description`), held swirl, ripples, the depth write, ACES, A/C display RGBA.

## Ideas in the diff
- Idea 7, Chladni plate figure: `uvPlate` (the pre-swirl uv, so the plate is rigid), `plateUv` (mirror-folded sector, seamless),
  `plateN` / `plateM` (the mode, set by Cymatic Frequency with a slow bounded `sin(t * 0.4)` wander, never time times a slider),
  `plate`, `plateEdge`, `plateLine`, `plateEnv`. Cream sand lines tinted by the local palette.
- Idea 8, film iridescence: `filmColor` shifts the palette by `waveSum * 0.34`, mixed into the antinode belly term only
  (weight kept at HEAD's 0.4), so crests and troughs of the belly bands carry opposite hues and the petals keep their colour.

## Rescues in the diff
- R1: the swirl cursor `mY` uses `1 - y` (after the spring).
- R2: ripple centres use `(ripple.x, 1 - ripple.y)`.
Proof (256 px, click vs no-click diff centroid in screen-top fraction; a screen-top click at 0.15 should land in the top half):
HEAD 0.631 (bottom half), edit 0.351 (top half); a click at 0.85 mirrors it (0.370 / 0.649).

## Sliders (JSON min to max, 192 px, 6 frames, % of pixels moving more than 2 %)
symmetry_order 71.3, plasma_density 100.0, cymatic_frequency 54.4, swirl_chaos 60.3.

## Cost
Interleaved SwiftShader timing, median per-round ratio: 1.18 (256 px, 4 rounds) and 0.93 (512 px, 6 rounds). Noise is larger than
the difference; the edit adds about 12 trig calls and one atan2. Call it about 1.0 x HEAD.

## Tried and changed
- First plate used the swirled uv: the lines warped into spirals and lost the Chladni geometry. It is rigid now.
- Film as a global hue shift on `colorBase` recoloured the default petals (pink to orange) and was invisible at t = 9. Keying it to
  the bellies gave the amber crest band and blue trough band without touching the petals.
- Plate line weight and envelope were lowered after the first render drowned the petals.

## Proof limits
SwiftShader only, 400 px renders at t = 3 and t = 9, order 4 / 5 / 6 / 8 across freq 4 / 10 / 16 / 22. nan = 0 at t = 600 with audio and
a held pointer, at order 1 and 12 with density 5, freq 30, swirl 3, and with two clicks. Real-GPU look not checked.

## Open, not changed
The `extraBuffer[133..138]` spring is dead (the buffer does not persist, so `mouseUv` is the raw pointer every frame): cleanup, not an upgrade.
