# NOTES — chunk 9, fork f5

All renders SwiftShader 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1. "Read alone" = NEW vs NEW with NOFB=1.
Moving pointer path: MPATH [[0.25,0.35,0],[0.75,0.65,0]]; 60 fps step = 40 frames / 0.66 s, 10 fps step = 40 frames / 4.0 s.

## velvet-scatter-bloom (band (-153,-152], tag -152.5) — rg 1
- HEAD vs NEW defaults: 35.3 % / 3.2 % px (>1/255 / >4/255), meanAbs 0.0037, meanL 0.625 → 0.625 (fibre glints only).
- Read alone: static pointer 0.0 %; moving 60 fps 10.8 % / 8.4 %; moving 10 fps 5.6 % / 2.5 %. Smooth track, no stepped copies.
- Frame N vs N−1: NEW 9.1 % = HEAD 9.1 % (HEAD grain). Frame 1 = HEAD + fibre glints (no fade-in).
- Seeds at frame 3 (NEW with vs without): magenta 0.0 %, warm 0.0 %, neighbour band −153.5 0.0 %. A contrived seed in this file's own band with a fresh clock is accepted as own state and decays (τ 0.9 s); only this shader writes the band.
- T0=600 + loud audio + pressed moving pointer: no NaN, bounded.
- Sliders min→max: 52 / 0.7 / 69 / 0 % px. Light Angle 0 and 1 are both a full turn (same picture), as on HEAD; Edge Bloom is weak on the smooth source, as on HEAD. Dead-slider gate PASS.
- Timing (load 13–24, noisy): 256² 1.03 (ctl 1.04), 1.18 (ctl 1.16); 384² 1.29 (ctl 1.06), 0.91 (ctl 0.93).

## vaporwave-horizon (band (-154,-153], tag -153.5) — rg 1
- HEAD vs NEW defaults: 19.3 % / 12.1 % px, meanAbs 0.0053, meanL 0.488 → 0.493. Frame 1 (glitter only): 14.2 % / 7.5 %.
- Read alone at defaults (grid scrolls): 60 fps 5.5 % / 3.5 %; 10 fps 8.6 % / 5.9 % — short trails behind the magenta latitude lines.
- Read alone, moving pointer (the horizon moves with pointer y, so the whole floor shifts): 60 fps 32.6 % / 31.6 %, meanL +0.033; 10 fps 17.3 % / 12.9 %.
- Frame N vs N−1: NEW 39.9 % vs HEAD 39.3 % (grid scroll).
- Seeds at frame 3: magenta, warm, neighbour band 0.0 %. Own-band contrived seed accepted and decays (τ 0.1 s).
- T0=600 + loud audio: no NaN.
- Sliders: 44 / 93 / 47 / 0 % px. Curve Strength is inert with the pointer at x = 0.5 (curve = (x−0.5)·4·w), as on HEAD. Dead-slider gate PASS.
- Glitter first version drew diagonal hatching across the floor; reshaped into horizontal dashes in a narrower column.
- Timing: first version 1.37–1.68 (ctl ~1.0–1.15). Trimmed: glitter computed only inside its column, C read only on the floor, pow(·,16) → squaring. Now 1.19–1.26 (ctl 0.95–1.10) at load ~23 — coordinator please re-time.

## Gates (both)
precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS. JSON: one appended description sentence + "temporal"; params byte-exact.

## Open calls (not fixed)
- velvet: the brushed track shows only with pointer motion (hover ×0.5, held ×1).
- vaporwave: pointer-y moves the horizon, so a vertical pointer move leaves a floor-wide phosphor flash (+0.03 meanL, ~0.2 s).
- vaporwave: Curve Strength inert at pointer x = 0.5 (HEAD).
