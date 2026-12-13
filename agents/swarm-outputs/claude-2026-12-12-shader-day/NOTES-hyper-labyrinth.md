# Notes: gen-hyper-labyrinth re-upgrade (2026-12-13)

Card: `BRIEFS-hyper-labyrinth.md`.

## Kept verbatim
`map()` field and thickness law, the four saved params (byte-exact; JSON only gained words in
`description`), the camera, noclip start, all six earlier ideas, persistence and its packing,
ACES, alpha, depth.

## Ideas in the diff
- Idea 7, vein-cell neon rims: `rimR`, `veinRim`, in the hit block right after the vein term.
- Idea 8, advance/recede sheen: `sweep`, `dValDt`, `closing`, `qSpeed`, `wallRate`, `sheen`,
  `sheenCol`, right after the cul-de-sac idea (it reuses `gx..gw`, `hx..hw`, `gyroidVal`).
  The rate was checked against a finite difference of |val| at 2000 random points: max error
  3e-7, sign agrees on all 2000, and the Cauchy-Schwarz bound used to normalise holds.

## Rescues in the diff
- R1: `frontR * frontR` replaces `pow(..., 2.0)` in the click front. SwiftShader never shows
  the NaN (nan = 0 on HEAD with a click), so this is a spec fix, not a reproduced bug.
- R2: click centres and `mouseP` use `1 - y`. HEAD: a click at the screen top put the pulse
  centroid at storage row 67 of 320 (bottom half); at the screen bottom, row 246 (top half).
  Edit: row 246 and row 65 respectively, i.e. top click lands in the top half.

## Sliders (JSON min to max, 224 px, 8 frames, % of pixels moving more than 2 %)
labyrinth_scale 99.5, morph_speed 99.4, neon_glow 98.6, wall_thickness 99.8.

## Cost
Interleaved SwiftShader timing at 256 px, 4 rounds, median per-round ratio: 1.04 x HEAD.
Both ideas run once per hit pixel (a few dozen flops); nothing was added to the march.

## Tried and dropped
- Lookahead-slice ghost haze (the gyroid at w + a quarter period, by angle addition): at the
  default start the haze was invisible (mean luma 0.415 against HEAD's 0.415) and as a
  line integral it banded where the march lands near surfaces.
- W-section lines (thin contours of the 4th coordinate): the slice planes are seen edge-on
  from the default camera, so they read as straight vertical bars cutting the frame.

## Proof limits
SwiftShader renders at 384 px and 24 frames at t = 4 and t = 600 (no NaN, same mean alpha).
Real-GPU look at full size is still needed.

## Open, not changed
- The camera's vertical term is subtracted, which may mirror the maze in the app (see the card).
