# Notes: gen-fireworks-roman-candle re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-roman-candle.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Pointer and click y. A held pointer at screen-top 0.20: the diff centroid of the candle is at y 0.696 from the top on HEAD (launched from the mirrored point) and 0.161 on new (rising above the pointer). A click at (0.30, 0.25): HEAD's candle centroid (0.313, 0.373), new (0.308, 0.055).
2. Sway phase. Share of pixels changing when mids steps 0.10 to 0.14, 192 px: with the HEAD phase 1.3 % at t0 = 4 and 1.9 % at t0 = 600; with the fixed rate 0.9 % and 0.9 % (the rest is the amplitude's own (1 + mids)). A small defect (the sway is 0.02 wide) but a real one.

## Checked, no change
The tone-mapped feedback (A = ACES display) does not burn in here: light off after t = 3, 96 px, 240 frames, state at t = 8: 0 % of pixels above 0.1 (the history is mixed at about 0.65 and the stars are small), unlike the other three shells today.

## Ideas
- 7, colour-change star: change time `1.05 + 0.2 fract(0.7548 shot + 3.1 seed)`, a hard switch to the next colour in the sequence (the apex burst then takes the second colour), hidden under the star's own glow swelling and whitening for about 0.2 s (`exp(-60 dt^2)`, radius x(1 + 3 flash), gain 2 + 5 flash). It reuses the star's glow, so it costs no extra glow.
- 8, shed sparks: every third shot (`shot % 3 == 0`, per shot, not per pixel) while age < 1.4: one gold spark every 0.2 s from the star's position at that moment, `exp(-11 dt)`, sideways 0.25 dt, falling 1.2 dt^2.
- 9, crossette split: from 0.5 s after the apex, every fourth ring spark gets two children at plus and minus 0.75 rad from the spark's radial direction (the ring's own spark carries on).

## Proof (192 px, defaults 0.55 / 0.6 / 0.5 / 0.5, audio 0.3 / 0.3 / 0.2, 24 frames, baseline = HEAD plus the two rescues; % changed by more than 2 % / more than 10 %)
- t0 = 7: flash 8.6 / 2.7, shed 14.5 / 5.1, crossette 6.6 / 1.5, all 35.6 / 10.5 (1.09x brightness). t0 = 20: flash 7.1 / 4.4, shed 6.1 / 2.2, crossette 7.2 / 2.0, all 20.6 / 8.1 (1.11x). The hard colour switch alone is 7.5 / 0.2 and 5.0 / 0.1 and is inside these numbers.
- Sliders (min to max, 128 px, 20 frames, % of pixels moving more than 2 %): fire rate 57.8, star size 76.3, tube spread 71.0, trail length 53.4.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, three live clicks, a parked pointer.

## Cost (SwiftShader, interleaved, 192 px, 5 rounds, vs HEAD)
1.25x at t0 = 3, 1.42x at t0 = 7, 1.33x at t0 = 20; with a click live (3 rounds, before the final flash retune) 1.30x. That is at or just over the 1.3x cap. How it got there, because it is not what I expected:
- The first version was 2.2x: two palette lookups through a local array per star, a shed loop of three sparks per star, and split children as extra glows beside every spark.
- Per-pixel culls made it slower, not faster: a distance test inside `softGlow` (1.25x against 1.18x without it), and bounding boxes around each star's glow and shed sparks (the ratio did not move, the colour-change base rose). A branch inside a per-star loop costs more here than the glow it skips.
- Cheaper: the palette as a branchless select chain (same five colours and index, output identical: max difference 0.0 of 255); a hard colour switch instead of a blended one (the blend branch alone cost 20 %); the change flash folded into the star's own glow instead of a second glow; the shed on every third star, one spark alive at a time, only while the star is rising; the children in their own loop over every fourth spark.
- Per idea, removed one at a time: shed 1.04x, crossette 1.13x, flash and switch about 1.0x.

## Proof limits
SwiftShader only, stills; frame times are CPU-rendered and not a real-GPU reference (a bounding test that loses here may well win on a GPU, where neighbouring pixels branch together). The picture is hazy at the defaults (HEAD's design, the history keeps about 0.65 of every frame), so the ideas read subtly against it. Real-GPU look not checked.

## Open, not changed
`tubeY = -0.82` is below the bottom of a landscape frame (uv.y spans -0.5 to 0.5), so the tube, its lip and the muzzle flash are never seen there, only the stars as they rise into the frame; on a taller frame they show. Moving the tubes is the owner's call.
