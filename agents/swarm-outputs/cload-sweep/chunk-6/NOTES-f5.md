# NOTES f5 — chunk 6: gen-chronos-crystal-labyrinth, gen-celestial-yggdrasil-matrix

All renders: 256², generative, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. "px" = share of pixels differing by more than 4/255. "Read alone" compares NEW against NEW with NOFB=1, both at 40 frames: tEnd 0.66 for the 60 fps step, tEnd 4.0 for the 10 fps step.

## gen-chronos-crystal-labyrinth (band (-93,-92], tag -92.5)

**Idea 7, chrono-echo of the receding walls (THE READ).**
- The read is a same-texel `textureLoad`.
- Held wall nearness N = max(near, N_prev·exp(−dt/0.3 s)), with near = 1 − t/20 on a hit and 0 on a void. The clock is in A.g.
- The deficit is smoothstep(0.03, 0.25, N − near). It is drawn as a violet echo, max(display, violet) at 0.5, after ACES, on writeTexture only.
- On screen it shows as soft violet ghosts on the trailing side of the void diamonds as the walls stream outward.

**Idea 8, chlorite phantom shell.**
- A thin green-grey ghost octahedron (scale 0.8) sits behind each facet.
- It is found 0.35 along the refracted ray, through map's two folds. It adds no map calls.

**A packing.** A = (N, clock, 0, −92.5), which is state. writeTexture is the ACES display colour plus HEAD's coverage alpha, unchanged. Depth is unchanged.

| check | result |
|---|---|
| read alone, 60 / 10 fps | 2.4% / 5.3% px (meanL 0.694→0.699 / 0.639→0.650), smooth with no stepped copies |
| HEAD vs NEW @10 fps step | 10.8% px, meanL 0.638 → 0.650; the phantom alone is 5.5% px (faint, meanAbs 0.0014) |
| N vs N−1 | 60 fps 12.9 → 13.6%; 10 fps 38.2 → 42.1% (walls stream; echo trails them) |
| zero C, frame 1 | read adds 0.0% |
| seeds f3 (magenta, warm, in-band tag with stale clock) | 0.0%; in-band seed at f10 0.0% |
| T600, audio 1,1,1, mouse down | NaN 0, meanL 0.121 (HEAD 0.121) |
| sliders min→max | 87.5 / 0.0 / 99.9 / 95.8% px, no NaN |
| timing 256 / 384, 10×4 (HEAD-copy control in brackets) | 1.27 (1.22) / 1.15 (0.75). Noisy (load 22); the change is one fetch and a few ALU ops on a 100-step march |

**Gates:** precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg 1.

## gen-celestial-yggdrasil-matrix (band (-94,-93])

**Idea 9, sap phosphorescence (THE READ).**
- The read is a same-texel `textureLoad`.
- U = max(sap_up, U_prev·k) and D = max(sap_down, D_prev·k), with k = exp(−dt/0.35 s) from the clock in A.b.
- **Same-surface gate:** the hit distance is stored as A.a = −93 − 0.99·d/20, and C is accepted only if |d − d_prev| < 3%·d.
- The deficits glow cyan (rising pulse) and amber (falling pulse) after ACES, on writeTexture only. Gain is (0.35 + 0.3·mids)·Glow.

**Idea 10, amber resin beads.**
- One hashed bead per furrow cell, inside the bark furrows only, with a small specular spark.
- Alone it changes 1.2% px.

**A packing.** A = (U, D, clock, −93 − 0.99·d/20). A miss stores (0, 0, clock, −93.999). writeTexture alpha and depth are unchanged.

| check | result |
|---|---|
| read alone, 60 / 10 fps | 11.1% / 7.2% px (meanL 0.130 → 0.133): soft cyan/amber bands behind the pulses on the trunk sphere and filaments |
| HEAD vs NEW @10 fps step | 8.1% px, meanL 0.131 → 0.133 |
| N vs N−1 | 60 fps 3.5 → 3.7%; 10 fps 24.6 → 25.2% |
| zero C, frame 1 | read adds 0.0% |
| seeds f3 | magenta and warm: 0.0%. A forged in-band seed (tag −93.2, clock 0) is accepted on pixels at d ≈ 4.04: 7.8% at f3, 1.3% at f10, so it decays and does not latch |
| T600, audio 1,1,1, mouse down | NaN 0, meanL 0.199 → 0.202 |
| sliders min→max | 43.5 / 33.2 / 40.0 / 33.7% px, no NaN |
| timing 256 / 384 (HEAD-copy control in brackets) | 1.16 (1.12) / 1.05 (1.32). Noisy |

**Gates:** precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg 1.

## JSON

Each file gets one appended description sentence plus `"temporal"` in features. Params are byte-exact.

## Open calls (HEAD behaviour, not fixed)

- chronos: Gravity Strength only acts with the mouse down (0% px at defaults).
- chronos: the T600 frame is very dark (meanL 0.121), because the camera flies on at 0.5 u/s forever.
- chronos: the phantom shell is faint on the washed-out pale facets.
- yggdrasil: the sap pulses use `u.config.x`, so they keep HEAD's rates.
