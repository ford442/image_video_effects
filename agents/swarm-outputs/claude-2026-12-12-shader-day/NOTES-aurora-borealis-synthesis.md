# Notes: gen-aurora-borealis-synthesis re-upgrade (2026-12-13)

Card: `BRIEFS-aurora-borealis-synthesis.md`.

## Kept verbatim
The 20-step march and noise, `emissionAltitude`, pleats and parallax, pulsating columns, lower-border rim, substorm arcs,
the A-excludes-the-base-image packing, ACES, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff
- Idea 7, flaming aurora: `flamePhase`, `flameG`, `flame`, folded into `rays` inside the march (smooth x phase from a `noise3`, per-ray hash jitter,
  `time * 0.18` constant rate, `bass * 0.3` bounded offset).
- Idea 8, fold-edge brightening: `foldArg`, `foldEdge = cos^2(foldArg)`, `fade *= 0.55 + 0.9 * foldEdge` (mean 1, so it redistributes light, it does not add it).
- Idea 9, starlight through the veil: `starCell` .. `starLight` (7 px cells, 2 % of cells hold a star, extinguished by the aurora's own luma), added to the
  display colour only, so A stays the aurora glow layer.

## Rescue in the diff
- R1: the arc loop uses `uvTop = (u, 1 - v)`. Measured (160 px, click at screen-top 0.75, arc diff centroid in screen-top fraction at ages 0.6 / 1.6 / 2.6 s):
  HEAD 0.351 / 0.472 / 0.593 (mirrored, and descending 0.12 per second); edit 0.647 / 0.527 / 0.408 (at the click, climbing 0.12 per second).

## Sliders (JSON min to max, 160 px, 4 frames, % of pixels moving more than 2 %)
intensity 100.0, speed 99.7, scale 100.0, mouse_influence 99.7.

## Flame front, measured
Row-profile cross-correlation of flame/HEAD over 13 frames 0.5 s apart: the fronts climb 5.4 rows per 0.5 s at 160 px (design 6), toward high rows (screen up).
Modulation: 5th to 95th percentile of flame / HEAD brightness is 0.67 to 1.28.

## Cost
Interleaved SwiftShader timing at 160 px, 5 rounds, median per-round ratio 1.14 x HEAD.

## Tried and changed
- First flame was a post-march multiply with a global x phase: it drew hard diagonal sheets across the rays. It is per-ray inside the march now.
- A per-column random phase alone read as fine dither, not fronts; the smooth x phase makes patches flare together.
- Fold-edge at 0.5 x (1 + edge) brightened the whole frame by 25 %; at 0.75 + 0.5 x it was invisible; 0.55 + 0.9 x redistributes visibly.
- Stars first sat over bright curtains; the veil is now stricter (luma 0 to 0.1) and the density lower.

## Proof limits
SwiftShader, 400 px stills at t = 4 and t = 20 plus the measurements above. nan = 0 at t = 600 with audio and a held pointer, at all sliders 1 with audio 1, and at all zero.
Flame is a motion effect: it was verified by measurement and by stills, not by watching it. Real-GPU look not checked.

## Open, not changed
- `motion_offset` multiplies absolute time by the Speed slider and the pointer position (`storm * time`), so moving either teleports the sky, more the longer
  the page has run. A fix needs an integrated state; a dt-free fix cannot keep the drift.
- `applyGenerativePrimaryControls` reuses the same four sliders a second time (intensity, speed, scale, mouse): plumbing from before this pass.
