# Idea Card: gen-luminescent-quantum-glass-phoenix-egg (Christmas + Weeks on Fire shader day, 2026-12-14)

Batch: Claude (Sonnet 5.5), sixth round (origami, moth swarm, silk weaver, glass phoenix egg). Card written with the edit.

```
SHADER: gen-luminescent-quantum-glass-phoenix-egg
IDENTITY (one sentence): an iridescent glass egg with a volumetric ember core, twisted chalaza cords, voronoi shell cracks, caustic threads, a hatching pip and an
  ember afterglow, orbited by the pointer.
KEEP VERBATIM: the seven Ideas (cracks, caustics, afterglow via exact C, hatching pip, feather barbs, HG embryo scattering and chalaza cords, 5-tap AO and
  air-cell meniscus), the egg and core SDFs, the shell and core marches, the HDR clamp + ACES on the write only, the four saved params, the raw A packing and the
  depth (already 0 = near).
ADD (3 native ideas on the egg as an object):
  5. Embryo heartbeat: a lub-dub at a constant 1.0 s period swells the core (0.05), lifts its glow (+80 %) and makes the crack seams throb (+60 %). Never driven by
     audio or by a slider.
  6. Tap ring: a click taps the glass. Its camera ray is met with the egg's bounding sphere and walked onto the real shell; a ring of light runs outward over the
     shell from that point at 1.7 rad/s and sets the crack seams alight as it crosses them (up to four live clicks, 3.5 s).
  7. Pip fracture arms: six jagged arms radiate from the hatching pip (a periodic jitter, so there is no seam), thinning with distance; their reach grows with Core
     Activity and bass, the shell is knocked out along them and the core burns through.
FORBID: a second pass, new buffers, changing the saved params, new fbm taps (the 64-step core march is the cost), moving the egg's shape.
A PACKING: unchanged. A = raw ember heat, core density, fog accum, alpha.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The core noise ran at time * Core Activity: moving the slider at a large t slid the noise by t * delta and re-randomised the whole core. It runs at the fixed
     rate 0.5 now (HEAD's rate at the default) and the slider scales the turbulence amplitude (0.4 * (0.5 + activity); 0.4 at the default).
  2. A pointer that has left the canvas parks at (-1,-1), which the orbit read as m = (-3,-3): the camera spun nearly a full turn and the egg flipped to its back. A
     parked pointer is read as the centre (m = 0), the same as an idle one.
CHECKED, not changed: depth (t * 0.1, already 0 = near); hue (periodic: 0 and 1 are the same colour, 0 to 0.5 moves 44 % of pixels); the afterglow (heat is a max with
  the decayed C, no ACES in the history); the orbit's direction (pointer right = camera right, pointer up = see more of the top: natural, and not a position effect).
```
