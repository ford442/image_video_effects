# BRIEFS — chunk 13, fork f3 (breathing-kaleidoscope, double-exposure-hdr)
(Written after the HEAD renders; the WGSL edits followed this plan.)

## Frame graph (both files)
- Single pass; `grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts` finds only the file's own JSON — no chain, not in multipassRegistry, no extraBuffer use.
- HEAD A = writeTexture = ACES display RGBA (alpha: HEAD's blend alpha). Nothing reads A/C. Depth: written from the source depth (+ small glow terms in the kaleidoscope).
- C = previous frame's A in the same slot. New A = pure state; writeTexture keeps HEAD's display colour + alpha, depth unchanged.
- HEAD determinism: two renders with a still off-centre pointer are identical (0.0 %) in both files.

## breathing-kaleidoscope — Idea 5 "midrib persistence-of-vision streak"
- Subject: a spinning toy kaleidoscope; its bright gold midribs + edge sparks are the emissive layer. At defaults the wheel rotates (Rotation Speed 0.5), so the read shows without a pointer.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held rib/spark emission (luma of HEAD's ribColor + sparkColor), real-time decay exp(-dt/τ), τ = ¼ of one wedge's sweep time (2π / (segments·spin)), clamped 0.03–0.12 s, so dense fast wedges streak instead of washing. Valid only for the band (-229,-228] tag with dt ≤ 0.5 s. Only the deficit × 0.3 is drawn in rib gold, after ACES, on writeTexture only. A frozen breath (mouse down) stops rotation → nothing drawn.
- No second idea (C read is the one new idea; HEAD already has four).
- Formula admission: persistence/afterimage (§12.9 I held-glow form), domain-native for a spinning optical toy.

## double-exposure-hdr — Idea 5 "plate-drag light trail"
- Subject: an enlarger double exposure; dragging the pinned second plate during the exposure smears its bright overlaps across the emulsion.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held light emission (luma of bloom + halation + pointer glow + click flash, ≤ 2), τ 0.2 s real time, band (-230,-229] tag, dt ≤ 0.5 s. Deficit drawn after ACES as a warm streak: (1 − exp(−1.2·deficit))·0.6. A still pivot adds nothing; no photo colour is stored, so nothing can smear.
- No second idea (HEAD is a heavy 24-tap pass; kept to the read).
