# NOTES — fork f9: crystal-mosaic, gen-koch-snowflake-storm

Header `Upgraded:` → 2026-12-07 on both; params byte-exact (JSON `params` asserted equal); JSON: one description
sentence + `"temporal"` feature each. Gates: precommit 2/2 pass (naga skipped locally), naga-wasm 2 valid,
dead sliders 0 new, extrabuffer PASS. `textureLoad(dataTextureC` count: crystal-mosaic 1, koch 4.

## Deviations from BRIEFS-f9.md (final code wins)
- State tags use **distinct negative A.a bands**, not −E−1e-4: crystal-mosaic A.a = −(2+glint) ∈ (−3,−2],
  koch A.a = −(4+drift) ∈ (−5,−4]. Accept only own band ⇒ zero C, foreign C, and chunk-1 shaders' (−1,0)
  states are all rejected. Coordinator: keep future bands disjoint (−1..0 / −3..−2 / −5..−4 now taken).
- crystal-mosaic glint hold gain 0.86 → **0.92** (0.86 moved only 0.4% px; 0.92 = 2.1%, 3.4% at MI 1).
- koch spindrift read is a **bilinear 4-tap** (not 2-tap) upwind fetch, to avoid combing on sub-pixel wind.

## crystal-mosaic (SRC=img, 256², 60 fps step, frames 40)
- Idea 10 lingering glints (C read): `max(flash·tileAmt, 0.92·held)`. Idea 11 came shadows (lamp-side away).
- HEAD vs NEW 9.4% px >4/255, meanL 0.500→0.494. Read alone (NOFB vs normal), moving lamp: 2.1%; still lamp: 0%
  (static photo never smears). Seeds magenta / a=−0.5 ⇒ 0% at f1/3/10; own band −2.5 decays 86→50% by f10.
- Sweep (% px >1/255 per slider): 99.7 / 65.7 / 55.7 / 72.4. Timing 384²: 0.93 (control 0.80).

## gen-koch-snowflake-storm (generative, y-flipped)
- Idea 8 spindrift plumes (C read, advected one wind step upwind, ×0.93, max with edge source; sky only).
  Idea 9 tumbling-plate glints (Gaussian in spin vs per-flake mirror angle, ~0.5 s, one flake at a time).
- HEAD vs NEW 25.4%, meanL 0.337→0.356. Plume read alone 20.5%; rim+glint 4.8%. Glint alone t=4/6/9:
  0.1/2.0/0.3% (no strobe). N−1 vs N 42.0% (HEAD 42.1%) ⇒ no added flicker. Zero C: frame 1 identical, plume
  builds 6.3/9.8/15.8% at f8/15/30 (no fade-from-black of the base image). Seeds magenta/−0.5/−2.5 ⇒ 0%.
- T0=600 loud meanL 0.657 (HEAD 0.645), no NaN; all sliders max + loud no NaN. Sweep 83.3/26.0/76.8/94.1.
- Timing (box load avg ~30, noisy): 256² 10×3 1.38 (ctl 1.08); 256² 16×3 ×2: 0.96 (ctl 0.83), 1.26 (ctl 0.93)
  ⇒ ~1.1–1.3x, within cap but near it. If a GPU re-time shows >1.3x, trim: skip plume work where `inside`≈1
  or drop to 2 taps.

## Open calls (not fixed, per LAW): none found in these two files.
