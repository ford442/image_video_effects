# BRIEFS — chunk 9, fork f10

## refractive-bubbles (band (-163,-162], tag -162.5)
Frame graph: single pass, image source. HEAD A = ACES display RGBA (same as writeTexture); nothing read A/C. Alpha = transmission inside a bubble, edge proximity outside. Depth = passthrough. Not in multipassRegistry or any nextShader chain.
Idea Card:
- **Idea 4 — glint streak persistence (C read).** Per-texel `textureLoad(dataTextureC, coord, 0)`. A now holds state (held specular glint, clock = time mod 8 s, 0, tag). held = max(now, prev·exp(−dt/0.12 s)), valid only with tag in band and dt ≤ 0.5 s. Deficit drawn after ACES as cool white ×0.7. A still glint adds nothing; a fast-orbiting bubble's highlight leaves a short streak.
- **Idea 5 — ball-lens caustic.** A glass sphere focuses the upper-left light ~1.5 radii past its shadow side; a Gaussian spot (radius 0.32·size) brightens the scene outside the glass, gain scaled by Refraction Index. Pre-ACES, like the rest of the scene light.
§12.1: subject-native (bubbles are moving glass spheres with glints and lenses); no params added; idea-usage: neither idea SATURATED.

## gen-aetherial-chromatic-tesseract (band (-164,-163], tag -163.5)
Frame graph: single-pass raymarch, generative (y flipped in storage — state is per texel, same coords in A and C). HEAD A = ACES display RGBA; nothing read A/C. Alpha semantic (hit/glow), depth = dO/20.
Idea Card:
- **Idea 4 — edge phosphor trace (C read).** Per-texel read; A holds (held box-edge light, clock, 0, tag). τ 0.15 s real time; deficit after ACES, warm ×0.4. The wireframe edges sweep as the folds rotate, like a vector-display 4D projection.
- **Idea 5 — mirror-fold seam.** Thin cool line where the hit surface crosses the first fold's mirror plane x = 0.
§12.1: native to a folded-box tesseract; no params; not SATURATED.
