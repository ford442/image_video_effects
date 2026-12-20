# Idea Card: gen-quantum-fluorescent-aether-moth-swarm (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), sixth round (origami, moth swarm, silk weaver, glass phoenix egg). Card written with the edit.

```
SHADER: gen-quantum-fluorescent-aether-moth-swarm
IDENTITY (one sentence): a dense curl-flow swarm of cyan / magenta fluorescent moth blobs with wingbeat flutter, ocelli, shed scale dust, a pointer lantern the
  moths orbit, and an idle roost mandala, drawn into an HDR trail.
KEEP VERBATIM: the six Ideas (wingbeat flutter, flight-aligned smear, lantern orbit, idle roost mandala, ocelli, shed scale dust), the 4-tap curl flow, the
  HDR trail chain (A = HDR, ACES on writeTexture only), the four saved params, the depth and alpha.
ADD (3 native ideas on the swarm as a whole):
  7. Wisp lantern: a moon-lamp drifts on a slow Lissajous path; the swarm circles it (pull + swirl + lure + cool halo), so the swarm has a centre with no pointer.
  8. Click flush: a click startles a ring of moths outward (1.3 uv/s): the ring flings the trail away from the click and raises extra, brighter moths in its band.
  9. Heading dichroism: wing colour turns with flight direction, cyan <-> magenta with gold glints at the turning points, strongest on fast moths.
FORBID: a second pass, new buffers, changing the saved params, new noise taps (the 4-tap curl is the cost), new flicker.
A PACKING: unchanged. A = HDR RGB + semantic alpha.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The pointer was mirrored in y: uv.y is +1 at the screen top (storage row 0 is the bottom) while the pointer y is top-down, so the lantern, its lure and the
     mouse-down scatter sat at the mirror image of the cursor.
CHECKED, not changed: time x audio (bass is an amplitude: a 0.10 -> 0.14 step changes 24.6 % of pixels at t0 = 4 and 30.9 % at 600, no phase term); the flow z =
  time * 0.2 * Curl Intensity (a 0.05 slider step gives image correlation 0.52 to 0.55 at t0 = 4 and 600 alike, so the spawn field, not the flow, carries the picture);
  saturation (default 10.8 % of pixels above 0.9 at steady state, 52 % coloured); depth (dense = near = 0, correct); no ACES in the feedback.
```
