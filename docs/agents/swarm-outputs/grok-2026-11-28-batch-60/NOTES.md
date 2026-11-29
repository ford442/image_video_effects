# Notes — cursor/batch-60 (grok, 2026-11-28)

Generative plasma, flora, and ouroboros fields. Idea cards were written in `BRIEFS.md` before the WGSL. Each file kept its kernel, materials, and saved slider roles. Two native ideas were added in the existing main path. No spring, shockwave, or shared palette. No new §12.2 row (the formulae already on these files stay; nothing in this pass is a second copy of a row).

`gen-kimi-nebula` is `public/shaders/gen_kimi_nebula.wgsl`.

## Per shader

### gen-prismatic-cyber-auroral-manta-swarm
- Kept: manta SDF (body, swept wing, tail), chordwise wave, countershading, gill arches, wake ribbons, barrel-roll, aurora volume and dorsal dapple. Params: Scale, Intensity, Speed, Detail.
- Added: cephalic lobes in `sdf_manta` (open with `audio_react`) and a pale skin mask in the same local frame; gill rakers, a high-frequency comb on the existing arch mask, tightened by Detail, lit by treble.
- A packing: ACES display RGBA in A. C is not read.
- Formula: none from §12.2.

### gen-cybernetic-plasma-orchid-nexus
- Kept: plasma core, polar petals, labellum, column, pollinia pull, freckles, serrated corona, anther whiskers. Params: Petal Complexity, Plasma Intensity, Distortion Strength, Bloom Spread.
- Added: callus keels (`cos` ridges along `lc.y` on the lip); nectar meniscus (specular disc at `lc.x = LIP_START`, breathing with mids).
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-ethereal-cyber-aurora-mantis-shrine
- Kept: mist / mantis / lotus / heart materials, aurora curtains, chrome environment, heartbeat ring. Params: Mantis Scale, Lotus Complexity, Mist Density, Core Pulse Intensity.
- Added: dew beads on lotus material (hashed cells, weighted by the petal specular); hem-lit mist (`auroraSky` at hem altitude along the view azimuth, multiplied by the existing mist integral).
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-sentient-quantum-chrono-leviathan-moth
- Kept: armored capsule, wing box, lamellae, electroreceptor arcs, Beer–Lambert membrane (§12.2F, already present), Marey ghosts, feather wake. Params: Wing Span, Plasma Intensity, Chrono Distortion, Nebular Density.
- Added: imbricated scales (chordwise `fract` rows in `wingLocal`, dark trailing edge over the lamellae); proboscis (thin tube unioned ahead of the snout in moth frame, gold with annular ribs).
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Beer–Lambert stays the earlier pass.

### gen-sentient-aether-plasma-nebula-moth
- Kept: body ellipsoid, antenna cones, wing membrane, venation, eyespots, cilia, flap-reversal wake. Params: Wing Flutter Frequency, Quantum Storm Intensity, Aether-Plasma Glow, Time Rift Distortion.
- Added: pectinate rami (`g_rami` along the existing antenna shaft, read after the hit-point `map()`); hemolymph bead (one pulse along `wingVeinDistance`'s span, masked by the vein).
- A packing: ACES display RGBA. C is not read.
- Formula: none from §12.2.

### gen-alien-flora-ecosystem
- Kept: terrain, stem / cap / primordia, species tint, hygrophanous front, allelopathy ring, ecosystem state. Params: Vegetation Density, Sway Speed, Glow Intensity, Color Shift.
- Added: guttation droplets at cap relative radius 0.92, only where `capWet` is high; mycorrhizal spokes from the cell centre, scaled by `resourceLevel`.
- A packing: pre-ACES display RGBA in A; ACES on `writeTexture`. C is not read.
- Formula: none from §12.2.

### gen-kimi-nebula
- Kept: fbm gas, Stromgren stratification, dust extinction and bright rims, PDR, EGGs, blackbody stars, Airy PSF. Params: Intensity, Speed, Scale, Detail.
- Added: dust-scattered blue continuum on star-facing dust outside the ionized volume (same facing term as the warm rim, gated by `1 - ionized`); bow shock, a thin arc whose radius is `1.45 * Rs` and whose centre drifts slowly off the mouse star.
- A packing: ACES display RGBA in A. C is not read.
- Formula: none new. Rayleigh/blackbody and Airy stay the earlier pass.

### gen-stellar-plasma-ouroboros
- Kept: cylinder shell, hex plates, bolus hinge, seam light, sputter, magnetotail, Fresnel glass, corona. Params: Scale Density, Plasma Intensity, Anomaly Gravity, Time Warp.
- Added: scale circuli (`sin` of radius in the hex frame `q`, stronger where Fresnel is low); counter-propagating Alfvén ripple on the existing `tail` mask, opposite the streamer's time sign, weighted by mids.
- A packing: ACES display RGBA. C is not read.
- Formula: none new. Fresnel–Schlick, Beer–Lambert, and HG stay the earlier pass.

### chromatic-phase-inversion
- Kept: per-channel oscillators, solar fold, Mackie lines, pointer lock, depth parallax ghosts, depth-sweep front, phase isolines. Params: phase speed, ghost offset, inversion depth, coherence.
- Added: latent image — `textureLoad` of C, which is last frame's `(phR, phG, phB, lockW)`. This frame's phase chases it with lag 0.34; a held lock sets lag to 0. Print-out warmth — reversed regions (mean phase) shift toward warm silver.
- A packing: A is the phase state and is now read. `writeTexture` stays ACES display RGBA.
- Formula: none from §12.2. Tactic 6 (history the file already stored).

### gen-photonic-crystal-brain
- Kept: lattice SDF, Bragg colour, saltatory packets, myelin, opal grains, cavities, avalanches. Params: Intensity, Speed, Scale, Mouse Influence.
- Added: refractory wake (`g_refr` is the rod behind the packet; the surface darkens by it). The packet profile is `exp(-d*d)` so the half of the rod where `dir < phase` stays finite. Slow light: the Bragg peak wavelength is recomputed and the structural colour is boosted where it sits near 650 nm or 430 nm.
- A packing: ACES display RGBA in A. C is not read.
- Formula: none from §12.2.

## Gates
- `wgsl_precommit_gate.py --files` the ten: 10/10 naga, bindgroup OK, extraBuffer 0, pasted headers 0.
- `npm run verify:shaders:fix`: all 11 shader gates pass. Full-catalog naga 1476 valid, 2 known invalid, 0 new. Dead sliders 0 new. extraBuffer 0 new.
- `npm run test:ci`: 2033 passed, 1 skipped, 7 failed. Six were 5s timeouts (schema parse, sidebar, graph-lab naga, direct-present catalog validate) and passed on re-run. `physicsLabSet2` still expects the pre-satiation physarum store; that shader is not in this batch.
- `npm run build` succeeded.
- Saved `params` not edited. Ledger records the ten ids. Real-GPU visual QA is external.
