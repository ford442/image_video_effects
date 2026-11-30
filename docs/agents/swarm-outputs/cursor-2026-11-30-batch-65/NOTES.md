# Notes — cursor/batch-65 (2026-11-30)

Second pass on the eight shaders last deepened on 2026-11-29, plus `galaxy-sim` and `alucinate-hdr`. Idea cards were written in `BRIEFS.md` before the WGSL. Each file kept its kernel and saved slider roles. Two native ideas were added in the existing main path. No new spring, shockwave, or shared palette.

## Per shader

### gen-quantum-mycelium
- Kept: fold/repeat lattice, septa, clamp hooks, fusion bridges, apical vesicles, granule flow, compartment pulse, sheath, pointer carve. Params: Network Density, Growth Chaos, Pulse Speed, Edge Softness.
- Added: a short lateral capsule leaving the bridge behind the vesicle cluster; a Woronin bead on the septum flank that swells and darkens when the carve sphere is near.
- A packing: ACES display RGBA. C is unused.
- Formula: none from §12.2.

### tesseract-fold
- Kept: 4D XW/YW rotation and perspective divide, kaleidoscope fold, crease-trap cames, fold-count absorption, far-cell lattice, solder beads, chromatic sample, click shells. Params: 4D Rotation Speed, Projection Scale, Edge Glow Width, Face Opacity.
- Added: a seed bubble in panes the existing pane hash selects; a yellow silver stain on odd fold-count faces.
- A packing: display RGBA, post-ACES and gamma-encoded. No history is read.
- Formula: none new. The existing orbit-trap cames and fold-count thickness stay.

### hybrid-spectral-decomposed
- Kept: Gaussian taps, DoG bands, per-band sort runs and comet, audio EQ gains, crossover mud, hue shift, displacement. Slider roles unchanged.
- Added: a one-step trail of the high band along its own sort axis; high-band energy past the sort threshold folded back into a darker base.
- A packing: signed DoG band lumas in A. ACES on writeTexture only.
- Formula: none from §12.2.

### neural-raymarcher
- Kept: five-layer ping-pong march, chroma split, depth-gradient rim, action potential, saltatory hop, refractory trough, portal, three-tap AO, in-scatter fog. Slider roles unchanged.
- Added: transmittance spent by each shell so deeper shells contribute less; a cool Fresnel sheen on internodes, from the normal the rim already uses.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. The existing step-count AO stays.

### temporal-frequency-decomposition
- Kept: Hann window, DC detrend, Parseval gate, phase-to-hue, per-channel tint, lens dead-zone, click pings, FFT voices, drive ceiling. Params: target frequency, glow brightness, glow hue, base blend.
- Added: a second-harmonic coefficient on the same history taps, cooling the glow where the octave is strong and fading as that octave reaches Nyquist; a white tick where the phase sits on the axis crossing. The tick is a 0.12 add under the existing drive ceiling.
- A packing: display RGBA. A matches writeTexture. The ring holds this shader's outputs.
- Formula: none from §12.2.

### audio-voronoi-gabor
- Kept: shared-tap Gabor bank, F1/F2 Voronoi, rigid seed-angle displacement, membrane lighting, tear fringe, orientation hatch. Params: cell count, audio react, displacement, Gabor influence.
- Added: a dark pit at the cell anchor; a faint fringe one Gabor wavelength off the membrane, gated by the grain strength the lighting already uses.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-prismatic-quantum-glass-chrysalis-engine
- Kept: octahedron/prism shell, Voronoi cut, chamber ribs, refraction sample, thin film, caustics, fissure, crack sparks, inter-rib windows, photoelastic term. Params: Refraction Index, Plasma Intensity, Core Rotation Speed, Chromatic Dispersion.
- Added: a two-sphere keratin hook at the posterior pole, unioned into the map; amber fluid in the ventral half of the interior sample, with a bright meniscus.
- A packing: ACES display RGBA.
- Formula: none from §12.2.

### voronoi-dynamics
- Kept: centroid search, pointer bubble, pointer-ward merge, border angle, Young-Laplace highlight, Newton black band, Plateau junction. Params: Centroid Count, Repulsion, Attraction, Edge Width.
- Added: the black film darkens further on the upward side of each cell; a coloured ring just inward of the black band, using the border hue.
- A packing: raw sim state (centroidPos, nearestDist, nearestIdx). ACES on writeTexture only.
- Formula: none from §12.2.

### galaxy-sim
- Kept: integer arm count, spiral, Beer-Lambert dust, arm-born stars, HII knots, diffraction spikes, silence reverse. Params: Opacity, Arm Count, Rotation Speed, Arm Spread.
- Added: a round orange bulge with no arm term, still extincted by the dust lanes; a phase-shifted spur past mid-radius where the arm has fallen off.
- A packing: (density, armDensity, starBright, alpha) raw fields. ACES on display RGB only. The stored fields were not given a new meaning.
- Formula: none new. The existing Beer-Lambert dust stays. File is `public/shaders/galaxy.wgsl`.

### alucinate-hdr
- Kept: warp and RGB split, 16-tap bloom, soft-knee glow fraction, exposure, six LED ladders, red clip segments, beat-locked warp. Params: Atmosphere Bloom, Bloom Intensity, Tone Map Exposure, Glyph Prominence.
- Added: the core loses a fraction of the glow it contributed before the halo is added; clipped segments throw a red halo wider than the bar.
- A packing: raw HDR (pre-tonemap, including the conserved bloom) in A, alpha = overexposure. Display stays premultiplied.
- Formula: energy-conserving bloom (§12.2F). The only new §12.2 row in the batch.

## Floor

Bindings stay on `#include "_prelude.wgsl"`. Workgroup 16×16. Saved `params` were not renamed or re-defaulted. Descriptions gained one sentence. No new extraBuffer writer. The temporal lens spring at [133..137] was left as it was.

## Gates

- Naga: 10/10 (`verify-naga-wasm` and `wgsl_precommit_gate.py`). extraBuffer violations 0. Pasted headers 0.
- Dead sliders on these ten: 0 new.
- Vitest: 2125 passed, 1 skipped (233 files).
- `npm run build` succeeded. `verify:shaders:fix` passed all 11 gates.
- `upgrades:record` marked these ten upgraded. Real-GPU visual QA is external.
