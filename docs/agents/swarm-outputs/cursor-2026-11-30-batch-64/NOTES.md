# Notes — cursor/batch-64 (2026-11-30)

Remaining redos. Each file already carried a 2026-11-29 (or earlier) idea set. This pass adds two more in the existing main path. Saved params were not edited. No new spring, shockwave, or shared palette.

The only new §12.2 row is the real-axis orbit trap on `spec-quaternion-julia`. `infinite-zoom` already had an orbit trap; this pass does not add another one there. No other file takes a row.

## Per shader

### gen-cyber-organic-void-mycelium-pulsar
- Kept: domain-repeated tubes, anastomosis, root fan, nodes, spore beads, action potential, dipole beams, Fresnel obsidian, Rayleigh fog. Params: Density, Spore Glow, Twist, Fog.
- Added: septal plates with an open pore, on the same twist the tubes use; spore-fall columns under each node, scaled by Spore Glow.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Prior Fresnel–Schlick and Rayleigh stay.

### gen-magnetic-storm
- Kept: curl field lines, Alfvén kinks, oval, chorus, plasmapause, X-flares, drift belt, Shue boundary, substorm. Params: Field Scale, Flow Speed, Line Density, Storm Power.
- Added: Birkeland curtains on the poleward and equatorward edges of the oval, brighter on the night side; a thin unrayed SAR arc between the oval and the plasmapause. Storm Power scales both.
- A packing: ACES display RGBA.
- Formula: none.

### crystal-illuminator
- Kept: Voronoi facets, Snell, Cauchy, TIR, pavilion mains, arris, click flash. Params: Crystal Size, Refractive Index, Light Intensity, Crystal Purity.
- Added: a culet pin where the pavilion mains meet; rutile silk needles, denser as Crystal Purity falls.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Prior Snell and Cauchy stay.

### gen-chrono-kinetic-fractal-engine
- Kept: fold loop, teeth, backlash, pallet, oil bead, ruby tips, shafts, governor, amber haze, dilation ring. Params: Complexity, Warp Strength, Iridescence, Kinetic Speed.
- Added: a dark setting cup just outside each ruby; a hairspring in the gear plane (local xz), with more turns as Kinetic Speed rises. Both masks are captured with the oil and the jewels, before the normal taps.
- A packing: ACES display RGBA. C is not read.
- Formula: none.

### spec-quaternion-julia
- Kept: quaternion multiply, the DE formula, w0 slice, cone shadow, five-tap AO, equipotential shells, IQ trap colour. Params: Fractal Zoom, Morph Speed, Color Cycles, Detail Level.
- Added: an orbit trap to the real axis inside the existing DE loop (§12.2E), read from one extra DE at the hit; a neighbouring-slice ghost on miss rays, one DE at the perigee with w0 shifted by 0.08.
- A packing: raw HDR colour in A. ACES on writeTexture. C is not read.
- Formula: orbit trap (§12.2E). Only new row in the batch.

### gen-celestial-nanite-swarm-nebula
- Kept: F1/F2 Voronoi, lattice docking, Kuramoto blink, shepherd lanes, quorum, Beer-Lambert dust, beacon, flash relay, wind bow and lee, corona. Params: Swarm Density, Constellation Link, Wind Speed, Geometric Order.
- Added: a docking weld where a face sheet meets a nanite core, scaled by Geometric Order; an ion wake behind each nanite, opposite the existing drift, scaled by Wind Speed.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Prior Beer-Lambert and Henyey–Greenstein stay.

### multi-fractal-compositor
- Kept: five staggered octaves, exp2 zoom, sin² windows, R/B dispersion, Droste twist, annulus weights, fold crease, depth parallax, domain-warp noise. Params: Zoom Level, Iteration Count, Domain Warp, Fractal Blend.
- Added: plate misregistration — each octave's picture slips off its own frame, and the frame stays put; ink bleed just outside that frame.
- A packing: ACES display RGBA. C is not read.
- Formula: none.

### crystal-mosaic
- Kept: rhombus tiles, chamfer refraction, cursor lamp, tilt and gold flash, facet crease, lead came, andamento joint. Params: Tile Density, Rotation Amount, Chromatic Edge, Mouse Influence.
- Added: one off-centre seed bubble per tessera, with a catchlight; a mortar lip just inside the came.
- A packing: ACES display RGBA. C is not read.
- Formula: none.

### infinite-zoom
- Kept: Möbius iteration (the pointer owns c), hyperbolic step, log-polar wrap, hex etch, pole split, aerial haze, orbit trap, angular branch cut. Params: Zoom Speed, Distortion, Rotation, Max Iterations.
- Added: the isometric circle |c·z0+d| = 1, brightened by Distortion; the circular seam of the log-polar annulus (wrapped radius 1 and 4).
- A packing: ACES display RGBA. C is not read.
- Formula: none new. The existing orbit trap (§12.2E) was not extended.

### crystal-refraction
- Kept: round stone, octagonal table, kite / star / upper-girdle slopes, fire with spill, click strike, pavilion arrows, frosted girdle, thickness absorption. Params: Facet Count, IOR / Dispersion, Refraction Strength, Crystal Thickness.
- Added: one dark heart per main facet, beside the arrow shaft, filled by the same click strike; a culet octagon in the table, deepened by Crystal Thickness.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Prior energy-conserving fire stays.

## Gates

- `wgsl_precommit_gate.py --files` the ten: 10/10 naga, bindgroup OK, extraBuffer 0, pasted headers 0.
- Dead sliders on these ten: 0 new.
- `npm run verify:shaders:fix`: all 11 shader gates pass. Full-catalog naga 1476 valid, 2 known invalid, 0 new. extraBuffer 0 new. Dead sliders 0 new.
- `npm run test:ci`: 2123 passed, 1 skipped, 2 failed. Both failures were in `RendererManager.test.ts` device-loss recovery (slot replay under load) and passed on a re-run of that file, 56/56. They do not touch these shaders.
- `npm run build` succeeded.
- Saved params were not edited. The ledger records these ten ids. Real-GPU visual QA is external.
