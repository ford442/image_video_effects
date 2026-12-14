# Idea Card: gen-fireworks-willow-cascade (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), fifth round (the four fireworks shells). Card written with the edit.

```
SHADER: gen-fireworks-willow-cascade
IDENTITY (one sentence): six slow willow shells whose long gold strands hang and droop in a curtain, braided into paired filaments, burning out in
  travelling charcoal pockets, with a gold trunk, tip drips and advected HDR trails.
KEEP VERBATIM: the Ideas (braided filaments, traveling charcoal burnout), the Retained list (terminal hang, leeward lean, gold trunk, detached tip
  drips), the advected history direction, the four saved params.
ADD (3 native ideas):
  5. Curtain ripple: a lateral wave runs down the hanging strands (phase advances with time, so crests travel downward), like a drape in the breeze.
  6. Shell-break ring: a thin shock ring leaves the burst in its first 1.8 s, fast at first and slowing.
  7. Trunk shed: gold flecks peel off the lingering trunk, drift downwind and fall.
FORBID: a second pass, new buffers, changing the saved params' meaning, new flicker.
A PACKING: changes (rescue 1): A = HDR trail light (linear, not tone-mapped or vignetted), ACES and the vignette on writeTexture only.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. Tone-mapped feedback: A stored the ACES, vignetted colour and C was added back at trailLen, then tone-mapped again, so the trails piled up about
     13 times over and washed the sky to a flat grey haze (240 frames from t0 = 600 at the default params: HEAD meanL 0.564, stdL 0.062; new 0.31 / 0.165).
     The history is now HDR light, the brightest of this frame's light and the decayed, advected history, and the vignette applies only to the picture.
  2. The held pointer's shell was mirrored in y, and its y was not scaled by the aspect.
CHECKED, not changed: bass on the droop (an amplitude on the pull, the family idiom); the shell clocks (one clock, consistent: age = fract(time * 0.55 / cycle + seed) * cycle).
```
