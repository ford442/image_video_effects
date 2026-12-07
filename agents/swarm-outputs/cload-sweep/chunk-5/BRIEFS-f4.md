# BRIEFS f4 — chunk 5: gen-bioluminescent-mycelial-nexus, volumetric-rainbow-clouds

Written before any WGSL. `upgrades:idea-usage` checked: no SATURATED formula used (beer-lambert / thin-film / step-ao avoided).

## gen-bioluminescent-mycelial-nexus (band (-71,-70])

**Frame graph.** Single-pass generative raymarcher (no registry entry, no nextShader, nothing chains in or out).
- A (HEAD): ACES display RGBA = writeTexture copy; alpha = hit coverage (0.62 / 0.04, fog-faded). Nobody reads A; C never read.
- depth = t/20 on hits, 1 on misses (0 = near). Kept.
- Camera flies forward 1 unit/s (ro.z = time·2 with time = t·0.5) and sways; so any history must be REPROJECTED.

**Idea 7 — luciferin afterglow (THE READ).** The treble-driven hypha-axis pulse (Idea 3) is a chemical flash: luciferin
keeps glowing for a fraction of a second after the excitation passes. Hold the pulse emission E on the hypha surface:
E_held = max(E_now, E_prev·exp(−dt/0.25 s)), real time (frame clock). E_prev is fetched by reprojecting this frame's hit
point into the previous camera (time − dt) → `textureLoad(dataTextureC, prevPix, 0)`, with a depth-consistency gate
(stored hit distance vs the point's distance from the previous camera, 10 %). Only the deficit (E_held − E_now) is drawn,
teal-green, after ACES, on writeTexture only. A = (E_held, t_hit, clock, −70.5): state, not colour. A same-texel load first
gives the clock (dt); invalid tag / dt > 0.5 s / miss → no history (frame 1 = HEAD, no fade-in).
- Audio-driven: in the stock harness treble = 0.1, so the read is faint; test with loud treble too.

**Idea 8 — drifting spore dust.** Fruiting mycelium sheds spores: faint pale motes hanging in the dark void, two hashed
screen layers with parallax tied to the camera's own motion (ro), depth-faded behind surfaces (only where the ray missed
or the hit is far). Visible at defaults on the dark background.

## volumetric-rainbow-clouds (band (-72,-71])

**Frame graph.** Header says "PASS 1 of 2 → prismatic-3d-compositor", but there is no registry entry / nextShader:
it is a standalone pass. HEAD writes NO dataTextureA (A packing: none). writeTexture = ACES(ACES(fogged)) display RGBA
(HEAD double tone map, open call), alpha = 1 − exp(−τ). depth = (depth, τ, 0, alpha). Kept.

**Idea 7 — evaporation hysteresis (THE READ).** Cloud condenses fast but evaporates slowly: where the cloud density
falls (wind shear slides slabs, the noise boils), the cloud lingers as a thinning wisp. Hold the column density D:
D_held = max(D_now, D_prev·exp(−dt/τ)), real time (clock in A), same-texel `textureLoad(dataTextureC, gid, 0)` (the
clouds are screen-anchored; the wind moves them a few px/s). Only the deficit is drawn: a pale lavender-white haze added
after ACES on writeTexture only. A = (D_held, clock, 0, −71.5) (A was unused). Zero / foreign C → no history.

**Idea 8 — cloud glory.** Seen with the light behind the viewer, thin cloud shows concentric coloured rings around the
antisolar point (droplet backscatter). Antisolar point = the mouse light mirrored through the centre; rings by distance,
weighted by the existing thin-cloud term and Light Intensity. Cheap, no fetches.
