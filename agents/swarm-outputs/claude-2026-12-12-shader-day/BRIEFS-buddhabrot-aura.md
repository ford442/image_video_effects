# Idea Card: gen-buddhabrot-aura (fractals round, 2026-12-14)

Batch: Claude (Sonnet 5.5), seventh round (the fractals: buddhabrot aura, mandelbulb raymarcher, neural fractal, crystal growth). Card written with the edit.

```
SHADER: gen-buddhabrot-aura
IDENTITY (one sentence): a Mandelbrot-plane view (four jittered samples per pixel, smooth escape time, orbit traps) coloured as a nebulabrot, with limb curves, an
  interior dust, a click kick and a leaky temporal trail.
KEEP VERBATIM: the nine Ideas in the header, the 4-sample escape loop and its colour terms, the analytic cardioid / period-2 / period-3 limbs, the ACES curve, the
  0.25 / 0.96 temporal blend, the four saved params (all read raw, none dead), the alpha and depth writes.
ADD (3 native ideas on the plane as an object):
  5. Probe orbit: the actual trajectory z_n of one c is drawn in the plane as a polyline with beads (20 steps, cosine-palette by step, fading). It is the point under
     the cursor when a pointer is live, else a probe wandering over the set (a literal Buddhabrot path: where an orbit goes before it escapes).
  6. Boundary filament: the exterior distance estimate 0.5 |z| ln|z| / |dz| lights the edge of the set as a thin glow that stays a few pixels wide at any zoom.
  7. Interior period tint: orbits that never escape take six more steps and the first lag that returns to the start is the period of the cycle they settle into;
     gold (1, the main cardioid) / blue (2) / violet (3) like the limb curves, then teal / rose / lime.
FORBID: a second pass, new buffers, changing the saved params, a real Buddhabrot accumulation (the pixel loop is the identity), new tonemapping.
A PACKING: unchanged. A = ACES display RGBA after the trail blend.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. The view pan was mirrored in y: uv.y is +1 at the screen top but the pointer y is top-down, so a pointer up looked down the plane.
  2. The click kick sat at the mirror image of the click (ripple y is top-down, uv01 y is up).
  3. A pointer that has left the canvas parks at (-1,-1) and panned the view by (-1.65, -1.65) at the default Mouse Zoom.
CHECKED, not changed: the "depth" (smoothstep of u.config.w / resolution.y, u.config.w is the resolution so it is the constant 1: caStr and the alpha factor are
  constants); the 0.72 + 0.25 trail (a static image settles to 0.89 of its colour); Mouse Zoom (a larger value zooms OUT: scale = 2 + 2 zoom, although the description says
  the mouse zooms in).
```
