# Notes — cursor/batch-63 (2026-11-30)

Creature, crystal, glass, and pour. Idea cards were written in `BRIEFS.md` before the WGSL. Each file kept its kernel and saved slider roles. Two native ideas were added in the existing main path. No new spring, shockwave, or shared palette. No new §12.2 row.

## Per shader

### gen-prismatic-cyber-auroral-manta-swarm
- Kept: five-manta orbit, chordwise wave, countershading, gill arches and rakers, centreline wake, barrel roll, cephalic lobes, aurora volume. Params: Scale, Intensity, Speed, Detail.
- Added: a dorsal fin on the midline just ahead of the tail; helical vortices at the swept tips, trailing in the same direction as the centreline wake.
- A packing: ACES display RGBA in A. C is not read.
- Formula: none from §12.2.

### gen-cybernetic-plasma-orchid-nexus
- Kept: core, polar petals, labellum, column, pollinia and caudicles, dorsal sepal, freckles, callus keels, meniscus, veins, serrated corona. Params: Petal Complexity, Plasma Intensity, Distortion Strength, Bloom Spread.
- Added: two lateral sepals flanking the lip and sitting behind the ring; a nectar spur hanging back from the throat, shaded with the nectar colour.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-vitreous-quantum-lotus-singularity
- Kept: petal fold and chirality, quantum core, stamens, dew, redshift, carpel pits, TIR piping, photon-sphere arcs. Params: Petal Complexity, Singularity Mass, Refraction Index, Audio Pulse Glow.
- Added: a pale seed in the centre of each existing carpel pit; a wine-red margin where the piping-leak rim is already high. Flat glass faces stay clear.
- A packing: raw normal/material fields in A. Unchanged. ACES on writeTexture only.
- Formula: none from §12.2. The existing Snell piping and golden-angle pits stay.

### gen-brutalist-monument
- Kept: pillars, floor reveals, board-form, tie holes, drip stains, pour joints, aggregate, step AO, sun haze, Rayleigh distance, occupied bays. Params: Sun Angle, Fog Density, Artifact Scale, Structure Complexity.
- Added: a rust ring around each existing tie hole; a darker cooler band and a tide mark at the base, stronger with Fog Density.
- A packing: pre-ACES display RGBA in A; ACES on writeTexture. Unchanged.
- Formula: none from §12.2. The existing Henyey-Greenstein haze and Rayleigh distance stay.

### gen-prismatic-cyber-chrono-void-tortoise
- Kept: body, flippers, head, tail, KIFS shell, annuli, mottling, sutures, clock sweep, eyes, bubbles, plankton, flipper wake. Params: Time, Audio Reactivity, Brightness, Evolution Speed.
- Added: a hooked keratin beak on the snout, flesh only, ahead of the eyes; a pale plastron on the belly with one hinge and two seams.
- A packing: ACES display RGBA in A. C is not read.
- Formula: none from §12.2.

### gen-symbiotic-bismuth-crystal-dragon-core
- Kept: fold loop, oxide terraces, lumen, bolus, ichor seep, furnace light, Schlick rim, semilunar valve, artery reflection. Params: Zoom, Complexity, Breathing Speed, Iridescence Shift.
- Added: ichor beads on downward-facing crystal where the seam already is, brighter as the bolus passes; overlapping scale rows around the sinew.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2. The existing fold-count terraces and Schlick rim stay.

### gen-chromodynamic-glass-labyrinth
- Kept: cell fold, counter-rotation, Beer-Lambert interior, Cauchy split, Fresnel, one-bounce reflection, flux tubes, curvature bevel. Params: Structural Density, Refraction Index, Dispersion, Chromatic Phase.
- Added: isochromatic fringes across the cell, spaced by Dispersion; a seed bubble in the hashed half of the cells, drawn where the green interior ray skims it.
- A packing: ACES display RGBA, alpha = transmission coverage. Unchanged.
- Formula: none new. Cauchy, Fresnel, and curvature were already in the file and were not copied onto the rest of the batch.

### gen-aethereal-ferrofluid-chrono-core
- Kept: sphere, Voronoi needles, tip bulbs, clock ticks, escapement lobe, pinch-off droplet, seam glow, current sheet, softbox. Params: Viscosity, Spike Density, Magnetic Strength, Bioluminescence.
- Added: the Voronoi seams displace the surface up between the needles, scaled by Magnetic Strength; a dark wetting line with a thin bright climb where each tick mask is half on.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-ethereal-cyber-aurora-mantis-shrine
- Kept: thorax, head, folded forelegs, lotus, heart, filaments, aurora, chrome reflection, heartbeat ring, dew, hem-lit mist. Params: Mantis Scale, Lotus Complexity, Mist Density, Core Pulse Intensity.
- Added: four spines along each tibial foreleg; facets on the head ellipsoid and three ocelli on the brow.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-sentient-quantum-chrono-leviathan-moth
- Kept: armor grooves, proboscis, wing box, lamellae, imbricated scales, Beer-Lambert transmission, antenna arcs, feather wake, Marey ghosts. Params: Wing Span, Plasma Intensity, Chrono Distortion, Nebular Density.
- Added: an eyespot outboard in the wing-local frame the scales already use; a hair fringe on the outer edge of the wing box.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. The existing Beer-Lambert membrane stays on this file only.

## Gates

- `wgsl_precommit_gate.py --files` the ten: 10/10 naga, bindgroup OK, extraBuffer 0, pasted headers 0.
- Dead sliders on these ten: 0 new.
- Full-catalog naga: 1476 valid, 2 known invalid (`optical-flow-advect`, `optical-flow-grade`), 0 new.
- extraBuffer 0 new. Dead sliders (catalog) 0 new. Schema, catalog drift, and workgroup limits passed.
- `npm run verify:shaders:fix`: 9 of 11 gates. The two failures are this branch sitting 15 commits behind `origin/main`, not these ten. `gen-koch-snowflake-storm` still pastes a binding header here and was migrated on main, so a diff against `origin/main` treats that old file as an edit. None of the ten shaders are in those 15 commits.
- `npm run test:ci`: 2117 passed, 1 skipped, 8 failed on a loaded machine (timeouts, plus `ShaderValidator.naga.test.tsx` matching "Broken Shader" twice). Re-run of the timed-out files: schema, ModMatrix, beat grid, sidebar, and the WGSL editor passed. `ShaderValidator.naga.test.tsx` still fails on a duplicate text query after naga has already reported the fixture error. `sph_fluid.py` was not re-run; it is a numpy sim with a 240s cap and does not read these shaders.
- `npm run build` succeeded.
- Saved `params` not edited. Ledger records only these ten ids. Real-GPU visual QA is external. This VM has no GPU adapter, so the pictures were not looked at.
