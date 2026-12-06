# NOTES — coordinator: impasto-swirl

Card: `BRIEFS-coordinator.md` (with the amendment). Renders: SwiftShader, 384x224, `SRC=img` thumbnail scene, JSON defaults
`0.5, 0.8, 0.1, 0.2`; HEAD copies in `<S>/headsrc/`, probes and PNGs in `<S>/d/`.

## Ideas in the diff (Idea 1 / 2 = the two earlier ones, unnumbered in the file: lip bead, knife ridge; unchanged)
- Idea 3, linen weave through thin paint. `weaveRate`, `threadRise`, `weaveShows`; the Canvas Texture slider (`paintLoad`) sets the amplitude.
  Toggled off at defaults: 88 % of pixels move, by at most 0.008 (a grain, not a pattern). Slider sweep: Canvas Texture 0 -> 1 moves 11 % -> 92 % of pixels.
- Idea 4, cast shadow of raised paint. `shStep`, `hNear`, `hFar`, `shadow`. Toggled off on a pointer path: 2.27 % of pixels move, 2.24 % by more
  than 0.02, max 0.127 (the stroke outline, a soft band under the lower rim).
- Idea 5, Kubelka-Munk pigment mix (§12.9 H row, used by 0 other files). `kmAbsorb` / `kmReflect` in the smudge branch, clamp round-trip subtracted.
  Toggled off on a pointer path: 1.17 % of pixels move, 0.42 % by more than 0.02, max 0.21 (the swirl head). Quiet at default because the photo
  is smooth where it is stirred; stronger on contrasting colours.
- TRIED AND DROPPED: "thick paint dries last" (dry rate x0.3 above thickness 0.7): 1.17 % of pixels, at most 0.027. Replaced by Idea 4.

## Rescues (apart from ideas)
- R1 stored paint was display-graded and fed back through C: neon primaries by about 300 frames. Fixed: A.rgb is the paint before every display step.
  THE DEFAULT PICTURE CHANGES after the first second (HEAD washes out and then saturates; the edit stays the photo). meanL at 40 / 300 / 900 frames:
  HEAD .689 / .648 / .338 (stdL .152 / .196 / .054); edit .434 / .432 / .429 (stdL .186 / .185 / .184). HEAD's frame 1 is not changed by R1.
- R2 swirl in aspect-corrected space. On wide frames the stir stops shearing horizontally. OPEN CALL (look change on 16:9 frames; revert is the three
  `dAsp` / `swirl` lines).
- R3 texel centre.
- R4 the Canvas Texture label is now true (Idea 3); its deposit role is kept.

## A packing
A.rgb = linear paint colour, ungraded; A.a = thickness. C is read exactly (`loadC`). Saved `params` untouched; JSON `description` extended; `features` unchanged.

## Slider sweeps (path across the frame, 240 frames; % of pixels moved by more than 0.01 against the default run)
Brush Size 0 / 1: 10.7 % / 12.4 %. Smudge 0 / 1: 0.90 % / 0.56 % (HEAD is the same by construction: the stir only acts inside the brush disc over a smooth
photo; not changed). Dry Speed 0 / 1: 7.8 % / 29.8 %. Canvas Texture 0 / 1: 11.0 % / 91.9 %. T0 = 600 vs the default run: 0.00 % moved. NaN 0 everywhere.

## Cost
Edit adds two exact C loads (shadow), two `sin`, two K-M conversions and a round. `mr_ab` on a shared box (3 forks rendering): paired median edit / HEAD
1.41, 1.16, 1.34, 1.19 over four alternating rounds, HEAD-copy control 1.01, 0.80, 1.16, 0.89: not resolved. Re-timed on a quiet box: see COORDINATOR_REVIEW.md.

## Gates
naga OK, `wgsl_precommit_gate` 1/1, `audit_dead_sliders` pass (0 new). extraBuffer untouched.
