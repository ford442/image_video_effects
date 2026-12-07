# BRIEFS f5 — chunk 6: gen-chronos-crystal-labyrinth, gen-celestial-yggdrasil-matrix

## gen-chronos-crystal-labyrinth (A.a band (-93,-92])

**Frame graph.**
- A stores `final_col`: ACES display RGB plus a coverage alpha of 0.04–1.0.
- Nothing reads A. The shader is in no registry entry and no nextShader chain (`grep` on shader_definitions and multipassRegistry: 0).
- Depth is 1 − t/20 on a hit, or the source depth on a miss. Generative.
- At HEAD, C is that display colour, unread.

**HEAD motion.**
- The camera flies forward at 0.5 u/s through a folded octahedron lattice, so walls stream outward from the centre.
- Frame N vs N−1 is 12.9% px at the 60 fps step and 38.2% at the 10 fps step.
- The hour lines (0.12 periods/s), fault seams (0.035/s) and zoning (0.02/s) are too slow to leave any visible deficit.
- The crystal walls themselves move fast.

**Idea 7: chrono-echo of the receding walls (THE READ).**
- **Subject.** A "time" labyrinth keeps an echo of where its walls just stood.
- **Hold.** The held wall nearness N = max(near, N_prev·exp(−dt/0.3 s)), with near = (1 − t/20) on a hit and 0 on a void, in real time.
- **Draw.** Where a wall just slid off a pixel (nearness dropped), the deficit draws a translucent violet echo wall that fades. It is added in display space after ACES, on writeTexture only, and is strongest over the dark void diamonds.
- **A packing.** A becomes state: (N, clock = t mod 8 s, 0, tag −92.5). writeTexture is unchanged: display RGB and HEAD alpha.
- **Fallback.** A zero or foreign C (tag outside (−93,−92]) or a stale clock (dt > 0.5 s) gives N = near: no echo and no fade-in.
- **Safety.** Gain < 1 and max() can't darken. A static camera would hold N = near, so nothing would draw.

**Idea 8: chlorite phantom shell.**
- Phantom quartz: an earlier, smaller growth surface coated in chlorite stays visible inside the crystal as a ghost octahedron.
- At the hit, step 0.35 along the refracted ray (n = 1.45), apply the same two folds as `map`, and draw a thin green-grey line where the octahedron distance at scale 0.8 crosses 0.
- Parallax makes it read as inside the facet. It adds no map calls.

**§12.1.**
- Domain: crystallography and time.
- Neither idea uses a SATURATED formula (`upgrades:idea-usage`): a hold/deficit form and an SDF line.

## gen-celestial-yggdrasil-matrix (A.a band (-94,-93])

**Frame graph.**
- A stores `out`: ACES display RGB plus a body-luminance alpha. Nothing reads A, and there is no registry or chain.
- Depth is 1 − d/100.
- The camera orbits at 0.1 rad/s, and the KIFS branches rotate with time.

**HEAD motion.**
- The counterflowing sap pulses (Idea 2) are narrow `sin^10` / `sin^12` peaks moving at 2.7 and 2.0 rad/s along the vascular phase. They take about 0.3 s to pass a point.
- Frame N vs N−1 is 3.5% px at 60 fps and 24.6% at 10 fps.

**Idea 9: sap phosphorescence (THE READ).**
- **Subject.** The tree's sap is luminous plasma. A vessel a pulse just passed keeps glowing and fades: cyan behind the rising pulse, amber behind the falling one.
- **Hold.** Same-texel `textureLoad`. The held pulses are U = max(sap_up, U_prev·k) and D = max(sap_down, D_prev·k), with k = exp(−dt/0.35 s), in real time.
- **Same-surface gate.** The hit distance is stored in the A.a band, and C is accepted only if |d − d_prev| < 3% of d. The orbiting camera and the rotating branches then can't drag glow across silhouettes.
- **Draw.** Only the deficits (U − up, D − down) glow, after ACES, on writeTexture only. They scale with Glow Intensity and mids, like HEAD's sap.
- **A packing.** A becomes state: (U, D, clock, −93 − 0.99·d/20). A miss writes −93.999, which is in band with no hold.
- **Safety.** Zero or foreign C, a stale clock, or another surface gives no glow and no fade-in.

**Idea 10: amber resin beads.**
- Resin weeps from the bark furrows (Idea 5) and beads up: one hashed bead per furrow cell, with a small specular spark.
- It sits only in the furrows, on the trunk/sphere. It adds no extra texture fetches.

**§12.1.**
- Domain: arboreal and bioluminescent.
- Neither idea uses a SATURATED formula.
