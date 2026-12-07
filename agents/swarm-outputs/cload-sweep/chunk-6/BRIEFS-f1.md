# BRIEFS f1 — chunk 6: honey-melt, gen-abyssal-geode-matrix

## honey-melt (image; A.a band (-85,-84], tag -84.5)

**Frame graph.**
- A stores per texel: ACES display RGBA (`display`), the same as writeTexture. Alpha = honey opacity (0.35–0.92 + bead/drip/cap). Depth = pass-through of readDepthTexture.
- Chains: none. `grep honey-melt` finds only its own JSON; `honey-melt-blackbody` is a different id with its own file. Nothing reads this A.
- C = previous frame's A, same slot. HEAD never reads it.

**Idea Card — Idea 5 (THE READ): set-back hysteresis (honey re-sets slowly).**
- *Subject:* warmed honey liquefies quickly but stiffens back slowly as it cools; a comb cell the heat just left stays runny for a moment.
- *Mechanism:* hold the per-cell melt M = max(melt_now, M_prev·exp(−dt/0.55 s)), with dt taken from a frame clock in A.g. M replaces `melt` for every melt-driven term (meltHeld, partial wick, meniscus front, cap break).
- *A:* state, not colour: (M, clock = time mod 8 s, 0, −84.5).
- *Validity:* history is accepted only when C.a is in (−85, −84] and dt ≤ 0.5 s; otherwise M = melt_now. Frame 1 is HEAD; there is no fade-in.
- *Visibility:* the read is pointer-driven (melt is a function of the pointer only), so it is 0% with a still pointer by design. It is measured with MPATH.

**Idea Card — Idea 6: granulation on re-setting cells.**
- Honey that cools out of the melt starts to crystallise: a pale, opaque, grainy sugar haze where the held melt exceeds the live melt (cooling = M − melt_now).
- Per-pixel hashed grain, a mix toward pale wax-gold before ACES, at up to 0.45.
- It shows only during set-back, so it is tied to the read.

**Possible third idea:** none; two ideas are enough for this file.

**§12.1:** the idea is native to the subject (honey rheology), its cost is one texture load, it is bounded (gain < 1, M ≤ 1), and it cannot smear because no colour is reused.

**Formula admission:** max-hold plus real-time exponential decay (from earlier chunks); hashed grain. No SATURATED family is used.

## gen-abyssal-geode-matrix (generative; A.a band (-86,-85], tag -85.5)

**Frame graph.**
- A stores per texel: ACES display RGBA `outCol`, with alpha = coverage + glow (semantic). Depth = coverage·exp(−0.12·dO).
- Chains: none. Nothing reads this A; the header says so.
- C = previous frame's A, same slot.

**Idea Card — Idea 6 (THE READ): fluorite phosphorescence of the veins.**
- *Subject:* the amber veins are mineral inclusions; fluorite and calcite in geodes phosphoresce, glowing blue-green after the excitation moves on.
- *Mechanism:* the vein excitation E = vein·(0.55 + 0.9·treble) is held as H = max(E, H_prev·exp(−dt/0.35 s)). Only the deficit (H − E) is drawn, as a cool blue-green glow added after ACES, to writeTexture only.
- *Same-surface gate:* A.g stores the hit distance dO. History is accepted only if |dO_prev − dO| < 0.15 + 0.6·dt (the camera flies at 0.5 u/s), on hits only. Misses store H = 0.
- *A:* state: (H, dO, clock = time mod 8 s, −85.5). writeTexture alpha and depth are unchanged.
- *Validity:* tag in band and dt ≤ 0.5 s, otherwise H = E. Frame 1 is HEAD.

**Idea Card — Idea 7: marine snow.**
- Drifting organic flecks in the abyss water: two screen-space layers of hashed soft points that sink slowly. They are faint, tinted by the in-scatter teal and the bioluminescent glow, and dimmer where the water is deep (seen in front of everything, so they are scaled by (1 − exp(−dO·0.15)) to read as water-borne).
- No texture fetches.

**§12.1:** both ideas are native to the subject (a mineral geode in deep water) and cheap: one load on hits plus about 20 ALU for the snow. The read is bounded (H ≤ 1.45, decay < 1).

**Formula admission:** orbit-trap and step-AO are HEAD's and SATURATED, but they are not touched. The new ideas use a max-hold with deficit and hashed points. No SATURATED family is added.
