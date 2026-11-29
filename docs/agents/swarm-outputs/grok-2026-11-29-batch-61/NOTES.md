# Notes — cursor/batch-61 (grok, 2026-11-29)

Nanite nebula, infinite zoom, fractal compositor, voronoi. Idea cards were written in `BRIEFS.md` before the WGSL. Each file kept its kernel, materials, and saved slider roles. Two native ideas were added in the existing main path. No spring, shockwave, or shared palette.

The only new §12.2 row is the orbit trap on `infinite-zoom`. Nothing else in the batch takes a row, so no row is shared.

## Per shader

### gen-celestial-nanite-swarm-nebula
- Kept: F1/F2 Voronoi, lattice docking, Kuramoto blink, shepherd lanes, quorum amber, Beer-Lambert face dust, HG beacon, flash relay. Params: Swarm Density, Constellation Link, Wind Speed, Geometric Order.
- Added: wind bow and lee around the cursor clump (Wind Speed scales both); a nanite corona shell at F1 = 0.12, brighter on that nanite's blink, scaled by Swarm Density. The shell is wide enough that a march step cannot skip it.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### infinite-zoom
- Kept: Möbius iteration (mouse owns coefficient c), hyperbolic step, log-polar wrap, hex lattice etch, pole-proximity R/B split, aerial haze by wrap level. Params: Zoom Speed, Distortion, Rotation, Max Iterations.
- Added: orbit trap (§12.2E) — a dark filament where the orbit passed near 0, stronger with more iterations; a log branch cut, a cool tear along arg = ±π with a warm lip on the positive side.
- A packing: ACES display RGBA. C is not read.
- Formula: orbit trap (§12.2E). Only file in the batch.

### multi-fractal-compositor
- Kept: five staggered octaves, exp2 zoom, sin² windows, R/B zoom dispersion, Droste twist, annulus weights, domain-warp noise, fog from Fractal Blend. Params: Zoom Level, Iteration Count, Domain Warp, Fractal Blend.
- Added: a Droste frame per octave, the rectangle of half-width 0.5/zoom around the zoom centre (the copy's border; the integer edge of the photo falls off-screen once zoom > 1, so the frame is measured in screen space); octave parallax, the layer's own depth shifting its colour taps.
- A packing: ACES display RGBA now written to A. C is not read. The store is the floor; the picture path was already ACES on writeTexture.
- Formula: none from §12.2.

### neural-raymarcher
- Kept: five-shell march, mids vortex, bass chroma, local-depth rim, action-potential spike, firing-shell portal, 3-tap depth AO, marched in-scatter. Network Depth and Activation Visualization stay the two layer speeds. Glow Intensity stays the glow. Camera Rotation stays the fog density the main path already uses.
- Added: a refractory trough just behind the spike, gated by the same membrane mask; a saltatory hop — even depth shells fire fully, odd shells keep a dim axon.
- A packing: ACES display RGBA now written to A. C is not read.
- Formula: none new. Step-count AO (§12.2E) stays the earlier pass and is not repeated elsewhere in this batch.

### hybrid-spectral-decomposed
- Kept: 8×3 Gaussian taps, DoG packing in A, sort runs, four sort axes, palette tints, hue shift, audio EQ gains. Params: Sort Sensitivity, Spectral Bands, Spectral Displacement, Hue Shift.
- Added: crossover mud — where |midLow| and |midHigh| are similar, the recomposed colour desaturates; a sort comet, one sample past the run mixed back along the sort axis.
- A packing: A stays signed DoG band lumas. ACES on writeTexture only.
- Formula: none from §12.2.

### gen-chrono-kinetic-fractal-engine
- Kept: toothed tori, octahedra, backlash, pallet escapement, torsion shafts, governor spokes, amber haze, dilation ring. Params: Complexity, Warp Strength, Iridescence, Kinetic Speed.
- Added: a dark oil bead where the torus and octahedron distances match, only on the surface; ruby points on the octahedron vertices. Oil and jewels are captured at the hit, before the normal taps overwrite the map.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### voronoi-dynamics
- Kept: centroid search, mouse cell, ripple sites, F2−F1 edge, repulsion inflation, attraction merge, Plateau junction, border-oriented hue. Params: Bubble Count, Repulsion, Attraction, Edge Width.
- Added: Young-Laplace specular — highlight tightness scales with the inverse of the two nearest sites' spacing; a Newton black band just inside the border. Edge Width still shapes that border.
- A packing: raw sim (centroidPos, nearestDist, nearestIdx). ACES on writeTexture only.
- Formula: none from §12.2.

### gen-quantum-mycelium
- Kept: folded cylinders, septa, clamp hooks, fusion bridges, streaming granules, wound rim, compartment pulse, spore fog. Params: Network Density, Growth Chaos, Pulse Speed, Edge Softness.
- Added: an apical vesicle cluster fused onto the bridge tip; a tan hyphal sheath accumulated from near-miss march steps.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-prismatic-quantum-glass-chrysalis-engine
- Kept: octahedron/prism shell, Voronoi cuts, chamber ribs, IOR refraction, plasma core, thin film, TIR caustics, helical fissure, crack sparks, dichroic aurora. Params: Refraction Index, Plasma Intensity, Core Rotation Speed, Chromatic Dispersion.
- Added: inter-rib windows — between ribs the glass thins and the plasma shows through; photoelastic colour along the surface cracks, following the crack and Fresnel, scaled by Chromatic Dispersion. The thin film is unchanged.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### audio-voronoi-gabor
- Kept: shared-tap Gabor bank, audio wander, seed-angle rigid slide, grain-lit membranes, per-cell hash tint. Params: Cell Count, Audio Reactivity, Displacement Strength, Texture Influence.
- Added: a membrane tear fringe — R and B split along the wall normal only where the ridge is high, widened by Displacement Strength; an orientation-shear hatch where the pixel's Gabor angle disagrees with the plate's seed angle, gated by Texture Influence.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

## Gates

- `wgsl_precommit_gate.py --files` the ten: 10/10 naga, bindgroup OK, extraBuffer 0, pasted headers 0.
- `npm run verify:shaders:fix`: all 11 shader gates pass. Full-catalog naga 1476 valid, 2 known invalid, 0 new. Dead sliders 0 new. extraBuffer 0 new.
- `npm run test:ci`: 2024 passed, 1 skipped, 21 failed. Twenty were load timeouts or races (device-loss, schema parse, sidebar, graph-lab naga, direct-present) and passed on re-run once the suite was not sharing the machine with the build. `physicsLabSet2` `sph_fluid.py` still hits its 240s timeout; that model is not in this batch.
- `npm run build` succeeded.
- Saved `params` not edited. Ledger records the ten ids. Real-GPU visual QA is external.
