# Notes: gen-alien-flora re-upgrade (2026-12-13)

Card: `BRIEFS-alien-flora.md`.

## Kept verbatim
`map()`, the SDFs, all four earlier ideas, the four saved params (byte-exact; JSON only gained
words in `description`), subsurface, fog, alpha, depth, A packing.

## Ideas in the diff
- Idea 7, signal pulses: in the `mat == 1.0` ground block, `beat`, `frontD`, `signal`,
  `veinLit` (replaces the old `vein * reach` term; identical when `signal` is 0).
- Idea 8, spore print: `capRg`, `printMask`, `spokes` right after, using `ang0` (the polar
  angle the veins already computed; `gang` is now `ang0 + offset`, unchanged).

## Rescue in the diff
- R1: `lift` in `map()` and the `pulse` in the margin-bioluminescence block. Proof: with both
  ideas switched off, the edit is bit-identical to HEAD when silent (max abs diff 0.00000 at
  t = 4 and t = 600). At t = 600 an audio change of 0 to 0.1 moves 1.63 % of pixels more than
  5 % on HEAD and 0.89 % after the fix; what is left is the audio terms that were never a
  clock multiplier (spore size, lift height, rim brightness).

## Sliders (JSON min to max, 224 px, 8 frames, % of pixels moving more than 2 %)
vegetation_density 97.0, sway_speed 6.4 (it only moves the plants), glow_intensity 43.5,
color_shift 0.0 at 0 to 1 because 0 and 1 are the same hue (`fract(hue + shift)`); 0 to 0.5
moves 18.6 %, so it is live.

## Cost
Interleaved SwiftShader timing at 256 px, 4 rounds, median per-round ratio 1.05 x HEAD.
Both ideas run only on ground hits and reuse the polar angle the veins computed.

## Proof limits
SwiftShader at 384 px, 24 frames, t = 6; plus t = 600 with audio, a click-free held-pointer
run: nan = 0. Real-GPU look at full size is still needed. The ideas are quiet at the default
camera, where the mushrooms are small; they read at the stem roots.

## Open, not changed
- The world is upside down in the app (see the card). One line: delete `uv.y = -uv.y;`.
  The camera `right` vector is also `cross(up, forward)`, a mirror of the true right; harmless on a
  procedural forest, left alone.
