# Notes — cursor/batch-59 (2026-11-28)

Idea Cards were written first in `BRIEFS.md`. Saved `params` on the eight definitions that already had a top-level array were not renamed or re-defaulted. Flora symphony and the astro-axolotl only named their sliders under `x-meta`. A top-level `params` array was added by copying those names, ranges, and defaults (`value` on the flora block, `default` on the axolotl block).

No shared spring, shockwave, or IQ palette. The only new §12.2 row is Beer-Lambert fog on `nebula-gyroid`. Coral already had Beer-Lambert from an earlier pass; this batch did not add it again. Every file now `textureLoad`s `dataTextureC`. Eight files gained `fn aces` (the flora already tone-maps with `acesToneMap`, the axolotl already had `fn aces`).

## Per shader

### stella-orbit

- Kept: stella lattice, orbit lines, bead pulse, glow, the four slider roles, breathing gamma.
- Added: soft limb occultation on the orbit test; phosphor trail from exact C, gated to last frame's line alpha. ACES before the gamma.
- A packing: ACES display RGBA.

### gen-chronos-biomechanical-void-leviathan

- Kept: body, ribs, fin flutter, KIFS wake, wear, AO, ampullae, slider roles.
- Added: ray comb on the pectoral fin; misses keep a 0.72 decay of last frame so shed light stays behind the body.
- A packing: ACES display RGBA.

### gen-luminescent-aether-plasma-astro-axolotl

- Kept: body, eyes, gills, regen front, capillary, iridophores, thin film, neuromasts.
- Added: magenta scar on generations the regen front has passed; misses sample C upstream of Current Warp.
- A packing: ACES display RGBA. Named params: Gill Expansion, Current Warp, Nebula Density, Bioluminescence.

### gen-quantum-coral-reef

- Kept: orbit-trap ridges, curvature crowns, Beer-Lambert column, the four slider roles.
- Added: brown silt in the existing concave mask; open water keeps a decaying copy of last frame.
- A packing: ACES display RGBA.

### gen-art-deco-sky-prismatic

- Kept: tower CSG, gold band, Cauchy fringes, searchlights, gold sheen, the four slider roles, gamma after ACES.
- Added: the hero tower's plan steps in toward the top of each floor; bright pixels of last frame linger, mostly in open sky.
- A packing: ACES display RGBA.

### audio_geometric_pulse

- Kept: three SDFs, nodes, bevel, click rings, band rings, echo zoom, the four slider roles.
- Added: crest-hold on the radius sine; a rib on each kaleidoscope fold. The echo now uses `textureLoad`. Reinhard replaced with ACES.
- A packing: ACES display RGBA, echo included.

### wolfram-data-demo

- Kept: four modes, blackbody, Airy, golden tiling, parastichy, Rayleigh twin, slider roles.
- Added: mode 1 discs cool toward the limb; A stores the trailed pattern and the photo is mixed only on `writeTexture`.
- A packing: A is the ACES pattern. Display mixes it with the photo.

### gen-luminescent-quantum-flora-symphony

- Kept: stem, core, petals, florets, veins, dew, sap, aura, slider roles.
- Added: C.a decays and adds this frame's spore integral; innermost florets take a gold nectar bead. The `extraBuffer` FFT read is gone; treble already drives the spores.
- A packing: ACES display on `writeTexture`. A.a is the spore field. Named params: Petal Complexity, Gravity Twist, Spore Density, Core Intensity.

### nebula-gyroid

- Kept: five zoom strata, gyroid warp, strata tint, vortex, chromatic split, slider reads.
- Added: Beer-Lambert fog (§12.2F); sheet veil from exact C of the linear picture.
- A packing: A is linear pre-ACES. `writeTexture` is ACES. `upgraded-rgba` added to the definition.

### tensor-flow-morphological

- Kept: eigen warp, signed morphology, fringes, bass radius, the four slider roles.
- Added: taps off the positive eigenvector drop out as Tensor Mode rises (the disc is unchanged at the default 0); mix toward last frame by `(1 − Detail Preserve)`.
- A packing: ACES display RGBA.

## Gates

- Naga 10/10. Precommit 10/10. extraBuffer 0 new. Dead sliders 0 new. Definitions valid (1432). Ledger recorded for all 10.
- Vitest: 2037 passed, 1 skipped. Two `RendererManager` device-loss tests failed once and passed 56/56 on re-run. `physicsLabSet2` expects the pre-satiation `physarum-agents-step` store; that shader was not in this batch.
- Real-GPU visual QA: external.
