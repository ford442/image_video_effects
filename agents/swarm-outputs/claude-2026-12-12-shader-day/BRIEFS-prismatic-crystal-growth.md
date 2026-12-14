# Idea Card: gen-prismatic-crystal-growth (fractals round, 2026-12-14)

Batch: Claude (Sonnet 5.5), seventh round (the fractals). Card written with the edit.

```
SHADER: gen-prismatic-crystal-growth
IDENTITY (one sentence): an endless lattice of octahedral / dodecahedral crystals over a dark ground, raymarched from a gliding camera, each growing from a seed
  with Cauchy-fire facets, growth-zone shells, hopper recesses, twin notches, cleavage-edge glints and Beer-Lambert absorption over a caustic carpet.
KEEP VERBATIM: the six Ideas in the header and their code, the SDF lattice and its octahedron / dodecahedron split, the camera, the Cauchy / Fresnel / Beer-Lambert
  shading, the ground caustic carpet, the four saved params (all raw 0..1, all live), alpha and depth (t / 30, already near = 0).
ADD (3 native ideas; numbered 7 to 9 because the file already carries 1, 2, 5 and 6):
  7. Ostwald breathing: each fully grown crystal dissolves and regrows by up to 16 % of its size on its own phase (period about 17 s), fading in as growth passes 0.3
     to 0.9. It keeps the lattice alive after growth has saturated (at about 57 s at the default rate). One shared crystalSize() used by the lattice and the zoning,
     so the shells follow the surface.
  8. Pleochroism: the hue of a crystal turns by up to 0.22 round the wheel with |dot(view, the crystal's own optic axis)|; the axis is read from the crystal's rotation, so it
     turns with the crystal. A hue rotation, not a blend (a blend of two near-complementary hues greyed the crystals; I tried it first).
  9. Inclusion flecks: small bright dots on a 6-per-unit grid in the crystal's own frame (about three cells in ten), inside the octahedral norm, twinkling at their own rates,
     lit by treble.
FORBID: a second pass, new buffers, changing the saved params, extra march steps.
A PACKING: unchanged. A = display RGBA.
RESCUES (HEAD defects, listed apart from the ideas, verified on HEAD):
  1. About one crystal in ten rendered as ground: the ground returned material 0.0 and the test was `mat < 0.1`, but the crystals return their random value (uniform 0..1), so a
     crystal under 0.1 took the dark ground branch with the caustic carpet. The ground returns -1 and the test is `mat < 0.0` now.
  2. The click seed was mirrored in y and an ellipse (ripple y is top-down and uv.y is up; uv spans 0..1 on both axes).
  3. The pointer parks at (-1,-1) off the canvas and swung the light to a grazing angle from the left; read as the centre.
  4. growth = t * rate * (1 + 0.5 bass) multiplied time by audio: the size jumped on every bass change (by an amount that grows with t) and from about 45 s growth sat clamped at 1
     so the audio did nothing at all. It is the monotone t * rate with a bounded 6 % bass swell on top (0.94 + 0.06), so the audio works at any time.
  5. The click seed's falloff was smoothstep(0.1, 0.0, d), a reversed-edge call that WGSL leaves undefined; now 1 - smoothstep(0.0, 0.1, d), the same curve.
CHECKED, not changed: the camera glides in a circle with a fixed +z view (an infinite lattice, so there is no wrong way up); the sky gradient is brighter at the bottom;
  depth t / 30 is near = 0; the ACES-on-display history is safe.
```
