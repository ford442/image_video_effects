# BRIEFS — f8 (chunk 10)

## gen-liquid-metal-chrono-flora — band (-179,-178]
Frame graph: raymarch → shade (chrome, veins, chrono energy at 1−ao) → ACES → **C read (held crease)** → + deficit glow → pollen (bg) → writeTexture; A ← (held crease, clock, 0, −178.5).
Idea Card:
- Idea 3 *chrono-crease afterglow* (C read, exact `textureLoad(dataTextureC, coord, 0)`, per-texel; packing = state in A, deficit drawn in display space after ACES): folds the metal just left keep the violet charge, τ 0.25 s real-time decay, tag/dt validity gating.
- Idea 4 *drifting pollen*: sparse hash grains in polar cells that stream outward with Bloom Speed and twinkle; background only.
- HEAD A was ACES display outCol, read by nothing → now state.

## pixel-focus — band (-180,-179]
Frame graph: focus mask (pointer pool + click rings) → **C read (held focus mask)** → mosaic (CFA zipper, Cauchy CA) → screen-door → mix(pixel, clear, focus) → rim → ACES → writeTexture; A ← (held focus, clock, 0, −179.5).
Idea Card:
- Idea 3 *re-binning lag* (C read, exact `textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0)`; packing = state mask in A): cells the pool/ring just left stay sharp and re-bin over τ 0.3 s. History is a mask, colour is always live → no smear; still pointer = HEAD.
- Idea 4 *screen-door cell gaps*: dark 1-px fill-factor gaps between mosaic cells, faded in by cell size (3→6 px) so small cells never alias.
- HEAD A stored pre-ACES finalColor, read by nothing → now state.
