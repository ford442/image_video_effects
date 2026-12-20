# Idea Card: gen-fireworks-fan-shell (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), fifth round (the four fireworks shells). Card written with the edit.

```
SHADER: gen-fireworks-fan-shell
IDENTITY (one sentence): seven fan-shaped shells that unfold edge to edge as peacock-eyed, two-row sprays framed by gold guard ribs, with a
  sector colour handoff, silver fringe, shell wind and flutter.
KEEP VERBATIM: the six Ideas (sector colour handoff, silver fan fringe, peacock eyes, two-row palmette, unfolding sweep, gold guard ribs), the
  shell wind and flutter, the cycle and ballistic model, the four saved params.
ADD (3 native ideas on the fan as an object):
  5. Fan frame: the two guard ribs are also sticks: a gold line from the hub to the rib's spark (the inner 85 %), on a gold rivet at the hub.
  6. Ignition front: each ray flares white-hot for about 0.3 s as the unfolding sweep lights it, so a bright front runs edge to edge.
  7. Pendant tassel: a gold cord of six beads and a splayed tuft hangs from the hub once the fan is open and sways at a constant rate.
FORBID: a second pass, new buffers, changing the saved params' meaning, new flicker.
A PACKING: changes (rescue 1): A = HDR afterglow light (linear), ACES on writeTexture only.
RESCUES (HEAD defects, listed apart from the ideas):
  1. Tone-mapped feedback: A stored the ACES colour and C was mixed back through it and tone-mapped again; the iteration has a stable fixed point
     near 0.5, so any lit pixel froze there. With the light switched off after 3 s, 38.1 % of pixels were still above 0.1 five seconds later.
     Afterglow now kept as HDR light (max of this frame's light and the decayed history) with the sky added on top (the camera term ghosted too).
  2. The held pointer's fan was mirrored in y (pointer y is top-down, shader rows are bottom-up).
CHECKED, not changed: bass and mids as amplitudes on the burst (the family idiom); the cycle and age clocks (one clock, consistent); pow bases.
```
