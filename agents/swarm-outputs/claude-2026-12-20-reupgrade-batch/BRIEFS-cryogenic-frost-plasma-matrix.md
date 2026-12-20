# Idea Card: gen-cryogenic-frost-plasma-matrix (2026-12-20, written before the WGSL edit)

```
SHADER: gen-cryogenic-frost-plasma-matrix
IDENTITY (one sentence): a Sierpinski-fold ice fractal orbiting a magenta plasma core, facets in crossed-polar grain colours, hoarfrost, rime terraces and plasma tongues, in cold fog.
KEEP VERBATIM: kIFS folds + fold signature, map()/smin ice-plasma composition, raymarch + 16-step fog, Ideas 1-6, camera/pointer/held/click shock, 4 saved params, HDR-in-A packing.
ADD (3 native ideas):
  7. Crystalline growth front — a bright freezing front sweeps outward through the ice shell on a 14 s cycle; hoarfrost behind it is thickened and the front itself is a cold glint band. Belongs: the dendrites (Idea 1) are static; a front is how frost actually grows.
  8. Thermal-shock filaments — ridged-noise crack filaments on the ice where it meets the plasma, glowing white-orange at the core and cooling to cyan; driven by the existing click shock, bass and fracture. Belongs: the effect already has fracture + a hot/cold seam; this makes the thermal shock visible as cracks.
  9. 22° ice halo (cryogenic refraction) — a dispersive halo ring at 22° around the plasma core, seen through the fog's ice crystals (hexagonal-prism minimum deviation, red inside, blue outside), weighted by Fog Thickness and treble. Belongs: the fog is ice fog around a light source; the halo is its native optical signature and reuses the Idea 6 Cauchy constants.
FORBID on this file: spring cursors, IQ palettes, new ripple overlays, replacing the KIFS, new extraBuffer state.
A PACKING: existing documented — HDR pre-ACES colour in A, C feedback mixes pre-ACES; ACES only on writeTexture.
RESCUES: none planned (emissive clamp before ACES added as floor).
PARAMS: no new params — the uniform exposes only zoom_params.xyzw and all four are saved; ideas are slaved to existing sliders (fracture, plasma heat, fog) so they scale to zero with them.
```
