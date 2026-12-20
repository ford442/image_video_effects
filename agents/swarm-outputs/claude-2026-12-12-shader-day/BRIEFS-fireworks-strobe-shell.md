# Idea Card: gen-fireworks-strobe-shell (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), fifth round (the four fireworks shells). Card written with the edit: the lifecycle defect below was found while reading the file, before any idea was drawn.

```
SHADER: gen-fireworks-strobe-shell
IDENTITY (one sentence): seven shells that rise, burst and then blink: every spark strobes on its own phase with a true dark interval, a dotted
  path of past flashes, a sky veil, an ember afterglow and a finite blink budget.
KEEP VERBATIM: the six Ideas in the header (per-spark flash phase, true dark interval, dotted path, sky strobe veil, blink budget, white-core
  fringe), the blink rate 4 to 16 Hz at the slider's ends (the identity: this shader strobes; no new flicker is added), the four saved params.
ADD (3 native ideas):
  7. Chase shells: roughly half the shells blink as a rotating pinwheel instead of at random: the flash phase follows each spark's angle (three
     arms), so the blinks sweep round the burst. The dotted path follows the same phase.
  8. Pulse rings: every core flash sends a ring out through the sky (the last three peaks, slowing as it spreads), so the burst's tempo is
     drawn in space as well as in time.
  9. Click strobe volley: a click (the shader never read ripples) fires a personal pinwheel burst of 24 sparks with a core flash.
FORBID: more flicker than HEAD (nothing new pulses faster; the rings and volley ride the existing pulse), a second pass, new buffers.
A PACKING: changes (see rescue 3): A = HDR afterglow light (linear), ACES on writeTexture only.
RESCUES (HEAD defects, listed apart from the ideas; all four verified on HEAD first):
  1. Dead after 19 s: `birth` was floored on time * 0.65 but subtracted from time, so a shell's age grew by 0.35 s per second and passed its 6.5 s life;
     from about t = 19 no shell ever draws (HEAD frame 43 ms at t0 = 19, 40 and 600 against 510 to 746 ms at t0 = 2 and 6; meanL 0.008, the starfield).
     Shells now run on one clock with a cycle of 6.8 to 9.2 s, so the designed 6.5 s life (fade, embers, blink budget) is reachable.
  2. Time x audio: bass was added to the strobe frequency, so every bass change moved every flash's phase by age * 4 * d(bass) cycles. Rate fixed.
  3. Tone-mapped feedback: A stored the ACES colour and C was mixed back through it and tone-mapped again; the iteration has a stable fixed point near
     0.5, so any lit pixel froze there. With the light switched off after 3 s, 57.8 % of pixels were still above 0.1 five seconds later (55 % above 0.4).
     The afterglow is now kept as HDR light (max of this frame's light and the decayed history) and the sky is added on top, so the camera term no longer ghosts.
  4. The held pointer's burst was mirrored in y (pointer y is top-down, shader rows are bottom-up).
CHECKED, not changed: bass lengthening the flight (an amplitude, the family idiom), pow bases, the 4 to 16 Hz blink rate (flagged in the PR).
```
