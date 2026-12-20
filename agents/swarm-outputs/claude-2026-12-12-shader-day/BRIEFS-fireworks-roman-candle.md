# Idea Card: gen-fireworks-roman-candle (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), fifth round (the four fireworks shells). Card written with the edit.

```
SHADER: gen-fireworks-roman-candle
IDENTITY (one sentence): six launch tubes spit rapid single stars that rise with a comet trail and open into a small ring at the apex, with a muzzle flash,
  per-tube colour sequence, gold fountain between shots, burnout flicker, a tube with a lip, an apex report, held-pointer fire and click candles.
KEEP VERBATIM: the six Ideas (muzzle flash, per-tube colour sequence, interstitial gold fountain, burnout gutter flicker, candle tube, apex report),
  the shot clock and cycle, the four saved params, the ACES display RGBA packing and its feedback (it does not burn in; see below).
ADD (3 native ideas on the star as an object):
  7. Colour-change star: just before the apex (1.05 to 1.25 s) the star turns the next colour in the sequence, with a white swell as it does.
  8. Shed sparks: every third star flicks a gold spark off every 0.2 s on its way up; it arcs away, falls and dies before the next.
  9. Crossette split: 0.5 s after the apex every fourth ring spark forks in two; the children leave at plus and minus 0.75 rad and the ring grows stars.
FORBID: a second pass, new buffers, changing the saved params' meaning, new flicker, per-pixel branches for culling (they were slower, see the notes).
A PACKING: unchanged. A = ACES display RGBA. Checked, not changed: with new light switched off after 3 s, 0 % of pixels stay above 0.1 five
  seconds later (loop gain about 0.65), so the tone-mapped feedback does not burn in here and no HDR-history change was made.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The held pointer's candle and every click's candle were mirrored in y (pointer and ripple y are top-down, shader rows are bottom-up).
  2. The star's sway phase was age * (3 + 1.5 * mids): every mids step shifted the sway of every star in flight (time x audio). Fixed rate 3; the amplitude
     keeps its (1 + mids).
CHECKED, not changed: the shot clock (one clock); the tube at y -0.82 is below the bottom of a landscape frame (see the notes).
```
