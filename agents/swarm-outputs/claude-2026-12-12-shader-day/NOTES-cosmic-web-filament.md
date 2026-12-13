# Notes: gen-cosmic-web-filament re-upgrade (2026-12-13)

Card: `BRIEFS-cosmic-web-filament.md`.

## Kept verbatim
Every field term, the six earlier ideas, all four saved params (byte-exact; JSON only gained
words in `description`), held / click / audio behaviour, ACES, alpha, depth, A packing.

## Ideas in the diff
- Idea 7, Doppler tint: `voronoiNodes3D` now returns a `vec4` (`.w` = `flowZ`, from `r1`, `r2`
  tracked in the existing loop); call site `vN` / `flowLos`; `doppler`, `dopTint` after the
  strand body; the grade after `acesToneMap`; the knot colour in idea 6 takes `doppler`.
- Idea 8, sub-void tendrils: `vT`, `tendrilGap`, `inVoid`, `tendril`, after the walls term.

## Sliders (JSON min to max, 224 px, 8 frames, % of pixels moving more than 2 %)
warp_strength 95.1, filament_density 90.6, evolution_speed 96.6, void_pull 91.9.

## Cost
Interleaved SwiftShader timing at 192 px, 4 rounds, median per-round ratio 1.08 x HEAD
(the tendril lattice pass; the Doppler flow adds two selects to a loop that already ran).

## Tried and changed
The Doppler tint first multiplied the pre-ACES colour. It changed 1/255 on average, because the
strand cores clip to white before tone mapping. Applying it after ACES as a luma-preserving
grade on the strand mask makes it readable (a 6x crop shows clean blue-to-orange transitions
along single strands, no split ribbons).

## Proof limits
SwiftShader at 384 px, 24 frames, t = 4; plus t = 600 and a held + click + audio run, all
with nan = 0. Real-GPU look at full size is still needed.
