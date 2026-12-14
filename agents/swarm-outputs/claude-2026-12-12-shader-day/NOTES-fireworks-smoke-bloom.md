# Notes: gen-fireworks-smoke-bloom re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-smoke-bloom.md`.

## Kept verbatim
Every earlier idea, the mouse peony, the four saved params (byte-exact; JSON only gained words
in `description`), ACES, A packing.

## Ideas in the diff
- Idea 5: the `colTop` block after the ascent glow (`passT`, `passAge`, `column`, `fuseLit`,
  `burstLit`).
- Idea 6: `smokeHere` gathered from the column, burst puffs, trail puffs and the mouse puff;
  `scatter`, the eight-tap `wide` ring and `bloom = mix(tightBloom, wide, scatter * 0.6)`.

## Rescue in the diff
- R1: `sparkPos` uses `reach = 1 - exp(-(2.6 + drag 4) t)`.

## Sliders (edit, JSON min to max, 224 px, 8 frames at t = 604.5, % of pixels moving > 2 %)
Smoke Density 1.8, Bloom Strength 3.4, Burst Energy 5.4, Trail Decay 2.0. This window falls
between bursts, so the numbers are small; all four act on the bursts in the 12 s strips.

## Cost
lavapipe, 224 px: strip from t = 600, HEAD 99.6 ms, edit 103.0 ms; burst sequence at 320 px,
HEAD 105.4 ms, edit 102.3 ms. About the same.

## Open, not changed
- With a depth map loaded (readDepthTexture = 1), HEAD's feedback already saturates to a
  bright wash (`0.7 + depth * 0.55` lifts the loop gain past 1); the edit behaves the same
  (meanL 0.72 for both). In generative mode with no depth map the loop decays.
- The burst smoke at the default fills much of the frame with a milky wash; that is HEAD's
  look. The scattered bloom makes it a little smoother and brighter (meanL 0.24 vs 0.19 in
  the burst sequence).

## Proof limits
Software GPU only; nan = 0. Real-GPU look at full size still needed.
