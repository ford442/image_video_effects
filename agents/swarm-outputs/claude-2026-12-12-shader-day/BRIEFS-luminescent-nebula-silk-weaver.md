# Idea Card: gen-luminescent-nebula-silk-weaver (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), sixth round (origami, moth swarm, silk weaver, glass phoenix egg). Card written with the edit.

```
SHADER: gen-luminescent-nebula-silk-weaver
IDENTITY (one sentence): a raymarched web of silk threads with plucked standing waves, dew beads, a vibrating-string envelope, nebula-core gossamer backlighting
  and a silk afterglow, with a held-pointer vortex.
KEEP VERBATIM: the five Ideas (plucked threads, dew beads, afterglow via exact C, gossamer backlighting, vibrating-string envelope), the map() lattice, the
  march and its accumulation, the HG backlight, the four saved params, the linear HDR A packing (max history, no ACES).
ADD (3 native ideas on the threads as objects):
  5. Shuttle pulses: short bright runs of light travel up each thread at a constant rate, each thread on its own phase; treble brightens, never speeds.
  6. Bead lens glints: a dew bead is a tiny lens; with the nebula core behind it the bead throws a hot spot toward the eye.
  7. Click ripple: a ring of light leaves each click and sweeps through the web as a wavefront (2.4 units/s) that fades with age (up to four live clicks).
FORBID: a second pass, new buffers, changing the saved params, extra map() calls (map is 18 snoise taps and is called 5 times per shell sample), new flicker.
A PACKING: unchanged. A = linear HDR composite + density.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The held pointer's vortex was placed at (mouse.x * 3, -mouse.y * 3, 0), ignoring the camera. The camera basis cu = cross(cw, up) points to world -x, and
     uv.y is +1 at storage row 0 (the screen bottom), so the vortex landed at the point reflection of the cursor. It is now where the pointer's own camera
     ray meets the z = 0 plane.
  2. Depth was written near = 1 with a miss = 0 (nearest); the app's depth is 0 = near, 1 = far.
CHECKED, not changed: audio (gPluck and the emission are amplitudes; the standing wave runs at a fixed rate); the linear A history (a max, no ACES, no burn-in).
```
