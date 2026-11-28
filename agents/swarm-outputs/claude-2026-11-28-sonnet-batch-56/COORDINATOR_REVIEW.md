# sonnet/batch-56 — coordinator review (self-review, single agent)

## Gap list vs HEAD
- No dataTextureC load: confirmed 10/10; all ten now have a native use.
- No ACES: 3 of the claimed 5 (lens, abyssal, alucinate). neon-edges applied it inline.
- Fewer than 4 params: confirmed 5.
- synthwave no pointer code: confirmed.

## Needs a human call
1. New params default to 0.5, which is what the app fed these shaders, not the authored x-meta
   defaults (kryonic 1.5/.5/1/.2, supernova .7/.6/.5/1, silica 2/.8/1/1.5, mycelium 3/2/.5/.5).
2. Large default-look changes: magmatic, abyssal (upright, full sea), neon (less whiteout), lens
   (round rings, shadow), supernova (beams, afterglow).
3. synthwave and silica cost (see NOTES timing).

## Known limits
- Neon still reads near-white on busy photos; the normalisation reduces it only.
- Idle centred pointer now disturbs abyssal scales; a hovering pointer dents synthwave.
- Memory decays are per frame, so they run faster at higher frame rates.
- Slot mode does not clear C on a shader switch: expect a brief flash of foreign memory
  (synthwave and neon guard against it).
- Mycelium Density, Temporal Warp and Mouse Influence have small visible effect.
- Real-GPU visual QA outstanding; thumbnails for the ten are stale.
