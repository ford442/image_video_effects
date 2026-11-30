# Notes — cursor/batch-62 (grok, 2026-11-29)

Molten core, temporal tracers, chrono flora, hypercube. Idea cards were written in `BRIEFS.md` before the WGSL. Each file kept its kernel and saved slider roles. Two native ideas were added in the existing main path. No new spring, shockwave, or shared palette. No new §12.2 row.

The three history-ring shaders had dropped ACES because the ring copies presented color. ACES now grades the live photo once, including the zoom tracer's exposure-meter taps. The composite is not graded again.

## Per shader

### gen-molten-planetary-core
- Kept: convection cells, Busse columns, plumes, coronae, seismic rings, sinking-column shadow, plume-heated seams, blackbody ramp. Params: Convection, Plume Intensity, Crust Thickness, Glow.
- Added: a cool belt where the tangent cylinder meets the surface, darkened by Crust Thickness; afterslip warmth inside a click front, after the ring has passed.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### temporal-rgb-ghost
- Kept: per-channel ages, fractional G crossfade, highlight-weighted blue tail, leading red, luma disagreement fringe, motion gate, discharge leak, held-pointer lens. Params: G-delay, B-delay, Blend, Displace.
- Added: a second green sample further along the existing displacement, mixed by G-delay and the motion gate; a capped spark where the oldest blue tap is brighter than the live pixel, scaled by B-delay.
- ACES: live `readTexture` samples only. History stays the previous presented frame.
- A packing: display RGBA. C is not read.
- Formula: none from §12.2.

### temporal-feedback-zoom-tracer
- Kept: affine zoom, keystone, FBM jitter, chromatic trail, field lag, hue drift, cos⁴ falloff, auto-exposure, nested bezels. Params: Zoom, Rotation, Persistence, Blend.
- Added: a rolling-shutter shear along the rotation tangent, proportional to Rotation's offset from centre; even rows (the older field) darkened into an interlace gap.
- ACES: live photo and the meter's source taps, once. The tunnel is not graded again.
- A packing: display RGBA. C is not read.
- Formula: none from §12.2.

### gen-radiant-chrono-glass-nautilus
- Kept: log spiral, septa, siphuncle, tide, scallops, nacre, escapement, ratchet teeth, cameral meniscus, Fresnel. Params: Spiral Tightness, Plasma Bloom, Glass Refraction, Audio Reactivity.
- Added: a septal neck, the wall thickening where the siphuncle pierces it, coloured warm; a body chamber past radius 1.2–2.2 where the septum opens and the plasma tide dims.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### temporal-decay-multiresolution
- Kept: exponential windows, scale-coupled taps, cascade leak, stationary mute, onset glint, click timescale swap, the existing pointer spring. Params: Fast Decay, Medium Decay, Slow Decay, Original Blend.
- Added: under the pointer the fast window collapses onto the newest age; the positive fast-minus-medium residual, taken before the leak, is added back onto R and still max-held against the live frame.
- ACES: live photo once. A.a stays ultra-slow luminance.
- A packing: display RGBA; A.a is ultra-slow luminance. C is not read.
- Formula: none from §12.2.

### gen-ethereal-chrono-flora-loom
- Kept: petal fold, orb, warp helices, pluck, clock, gear teeth, shuttle, shuttle lamp, weft arc. Params: Density, Flow Speed, Glow Intensity, Color Shift.
- Added: the two warp helices split in radius around the shuttle; a brass heddle ring at the unsplit radius in the shuttle's plane.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2. The existing shuttle lamp stays the only §12.2F term.

### scan-distort-gpt52
- Kept: barrel, warped FBM, scan pitch, three-band jitter, seam ghost, phosphor wake, split-tone, audio palette. Params: Scan Intensity, Band Split, FBM Scale, Chromatic Mix.
- Added: a short dark gap where each scanline's phase restarts, scaled by Scan Intensity; vertical aperture slots on the lit crest only, scaled by Chromatic Mix.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-symbiotic-cyber-mycelium
- Kept: three-axis cylinders, nodes, packets, quarantine rim, refractory firing, in-scatter halo. Params: Data Speed, Network Density, Growth Twist, Infection Bloom.
- Added: a warm scar where two axis distances match near the fibre, brighter with Network Density; dark septa along the stored axis, skipped on nodes.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### spec-hypercube-projection
- Kept: 16 vertices, three 4D rotations, 32 edges, 24 glass faces, W tint, edge photo, vertex glints, W refraction. Params: XW Rotation, YZ Rotation, Edge Glow, Face Opacity.
- Added: the closest edge dashes as its mean w goes far; each covering face's diagonal darkens, and Face Opacity takes that crease to nothing at zero.
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### emergent-calligraphic-weave
- Kept: curl advection, streamline ribbons, tamari pool, nijimi wick, dry-brush, sparkle, coherence. Params: Field Complexity, Stroke Persistence, Pattern Coherence, Field Chaos.
- Added: a pale nib slit down the ribbon centre, mild always and stronger while the pointer is down; a light meniscus on the display at the pool's moderate gradient. The meniscus is not written into the ink field.
- A packing: raw sim (stroke, angle, ink concentration, density). ACES on writeTexture only.
- Formula: none from §12.2.

## Gates

- `wgsl_precommit_gate.py --files` the ten: 10/10 naga, bindgroup OK, extraBuffer 0, pasted headers 0.
- `npm run verify:shaders:fix`: all 11 shader gates pass. Full-catalog naga 1476 valid, 2 known invalid, 0 new. Dead sliders 0 new. extraBuffer 0 new.
- `npm run test:ci`: 2124 passed, 1 skipped, 1 failed. The failure was `ModMatrix.test.tsx` waiting on the modulation dialog. It passed on re-run (2/2). That test is not in this batch.
- `npm run build` succeeded.
- Saved `params` not edited. Ledger records the ten ids. Real-GPU visual QA is external.
