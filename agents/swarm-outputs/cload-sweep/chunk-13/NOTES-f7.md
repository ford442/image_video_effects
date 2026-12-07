# NOTES — chunk 13, fork f7 (256², defaults, mouse .5,.5, audio .3,.2,.1; diffs px >1/255 (px >4/255))

## hybrid-noise-kaleidoscope (0.5,0.4,0.3,0.5; generative, no input texture) — band (-237,-236]
- C read: Idea 5 "glint comet tail" — same-texel `textureLoad(dataTextureC, clamp(coord), 0)`; A.r = held glint emission (0..1),
  A.g = clock (t mod 8), A.a = −236 − 0.99·fract(t/8). Valid only in band and 0 < dt ≤ 0.5 s; decay exp(−dt/0.18 s).
  Only held − now is added after ACES, warm white × 0.5, on writeTexture only. State only (no colour reused).
- Other idea: Idea 4 "seam glint runner" — a glint blob runs outward along each mirror joint at its own phase (HDR, before ACES).
  Alone (frame 1, zero C): 7.2% (5.7%), meanL 0.442 → 0.451.
- Rescues: none (no extraBuffer; deterministic). A packing was ACES display RGBA read by nothing; now state.
- HEAD vs NEW @40 (t 4.0): 7.3% (4.3%), meanL 0.442 → 0.448.
- Read alone (NOFB vs FB): 60 fps step 5.8% (2.9%); 10 fps step 4.6% (2.1%). Short white tails along the seams, no stepped copies.
- Frame N vs N−1: HEAD 78.5% (4.6%) (hue rotation), NEW 79.0% (5.1%). No strobe.
- Zero C: frame 1 differs only by the runner. Seeds @f3 (magenta 1,0,1,1; warm 0.8,0.4,0.1,1; own band 1,0.1,0,−236.5): 0.0%.
- T0=600, audio 1,1,1, mouse down, ripple: no NaN; meanL 0.453 vs HEAD 0.448.
- Sliders (min→max, >4/255): 94.4 / 91.5 / 99.3 / 98.2%; no NaN; dead-slider audit PASS.
- Timing (load ~23, noisy): 1.20 @256 (ctl 1.00), 1.02 @384 (ctl 1.12). HEAD is a heavy fbm stack; one load is small.
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.
- Open calls: header says "Category: generative" but JSON category is hybrid and the defs list it as an image effect (it reads
  no input texture); geometry is static at defaults (only hue moves) on HEAD.

## polka-wave (0.5,0.5,0.5,0.5; SRC=img) — band (-238,-237]
- C read: Idea 5 "wet ink set-off" — same-texel `textureLoad(dataTextureC, coord, 0)`; A.rgb = held per-channel ink absorption
  (dotAccum after the rosette eye, clamp 0..1), A.a = −237 − 0.99·fract(t/8) (tag + clock). Valid in band, 0 < dt ≤ 0.5 s;
  decay exp(−dt/0.15 s). Only the deficit is drawn after ACES: display × (1 − 0.35·(held − now)). State only.
- Other idea: none (HEAD already has four; HEAD does 5 texture samples, keep cost down).
- Rescues: none (no extraBuffer; deterministic). A packing was ACES display RGBA read by nothing; now state. Alpha and depth = HEAD.
- HEAD vs NEW @40: 7.3% (3.3%), meanL 0.398 → 0.398 — all from the read (NOFB = HEAD). Frame 1: 0.0%.
- Read alone: 60 fps step 9.7% (4.8%), meanAbs 0.0013; 10 fps step 7.3% (3.3%). Faint ink-coloured tint trailing the crest.
  Modest by design (gain 0.35); shows at defaults because the wave runs on its own.
- Frame N vs N−1: HEAD 60.4% (35.8%), NEW 62.4% (36.8%).
- Seeds @f3 (magenta, warm, own band stale 1,1,1,−237.5): 0.0%.
- T0=600, audio 1,1,1, mouse down, ripple: no NaN; meanL 0.568 vs HEAD 0.579 (wet ink darkens the busy loud picture slightly; bounded).
- Sliders: 81.0 / 82.0 / 60.2 / 70.0% (>4/255); no NaN.
- Timing (load ~23, noisy): 1.13 @256 (ctl 1.15), 1.21 @384 (ctl 1.04).
- Gates: 4/4. rg count 1.
- Open calls (HEAD): the K plate's ink colour is (0,0,0), so black ink subtracts nothing; `time*speed` phase jumps when Wave
  Speed moves.
