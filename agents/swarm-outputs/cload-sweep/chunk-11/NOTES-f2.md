# NOTES — chunk 11, fork f2 (reactive-glass-grid, phase-shift)
256², SRC=img, JSON defaults, mouse .5,.5, audio .3,.2,.1 unless noted. Diffs px>1/255 (px>4/255).
Multi-point pointer paths need `agents/mr_render_c11f2.mjs` (stock MPATH interpolates only its first two points).

## reactive-glass-grid — band (-187,-186]
- RESCUE (HEAD proof): spring centre in extraBuffer[133..137], zeroed per frame, rewritten by thread (0,0) mid-dispatch.
  Two identical HEAD runs differ: still pointer (0.25,0.3) 21.4% (15.1%); moving 11.3% (6.3%); HEAD N vs N−1 at a still
  pointer flickers 21.2% (12.0%) in workgroup tiles. Proof: scratch c11f2/PROOF-glass-head-race.png. Spring pos/vel now
  in C texel (0,0) (validity tag + clock in texel (1,0)); every thread integrates the same value. HEAD's explicit Euler
  diverged at a 0.1 s step (ω·dt = 1.2: lens flung off-screen at 10 fps) → exact critically-damped step instead.
  NEW: two runs identical (0.0%), N vs N−1 6.6% (1.0%). HEAD run 1 vs NEW (still) 0.0%; HEAD run 2 vs NEW 21.4% (15.1%).
- Idea 3 (C read) pane relaxation: per-texel `textureLoad(dataTextureC, pix, 0)`; held influence =
  max(now, now + (prev−now)·exp(−dt/0.3)) (first-order release, real time; valid only with tag and 0 < dt ≤ 0.5 s);
  drives only the bump/normal (geometry). Idea 4 residual-stress photoelastic fringes: (held−now) → isochromatic cosine
  bands, display-space add after ACES, gain 0.3·edge, writeTexture only.
- Read alone with a moving pointer (relax + fringes off vs on): zigzag 60 fps 30.8% (9.9%), 10 fps 21.8% (6.7%); fringes
  alone 26.6% (8.3%) / 18.1% (5.3%). Rescue+read vs NOFB: 63.8% (40.2%) / 35.8% (15.9%). Still pointer: 0 (ideas inert).
- HEAD vs NEW defaults: 16.6% (11.3%) — the HEAD race (NEW equals a race-free HEAD run exactly). meanL 0.401→0.403.
- Zero-C frames 1–3 = HEAD (0.0%). SEEDC magenta / own-tag stale clock / warm: 0.0% at frame 3.
- T0=600 loud + pressed moving pointer + ripples: nan 0, meanL 0.539 (HEAD 0.541). After 0.75 s rest: 0.7% px>4 vs static.
- Sliders 0→1: 86 / 81 / 30 / 25% px>4, no NaN. Gates: precommit, naga-wasm, dead sliders, extrabuffer pass.
- Timing (load 17–23, noisy): 256 1.05 (ctl 1.04), 384 1.22 (ctl 1.06).

## phase-shift — band (-188,-187]
- Idea 5 (C read) chromatic group delay: single-texel loads C(0,0) = (R.xy, G.xy), C(1,0) = (B.xy, clock, tag); each
  channel's rotation centre = mix(pointer, held, exp(−dt/τ)), τ R 0.05 / G 0.10 / B 0.17 s; the per-channel angular
  period now uses each channel's own centre. Idea 6 layer parallax lag: zoom layer pivot = mix(pointer, B centre,
  layerDepth). Both are geometry; at rest every centre = pointer → bit-identical to HEAD.
- HEAD vs NEW defaults (still pointer): 0.0%. Zero-C frames 1–3: 0.0%. N vs N−1 identical to HEAD (99.0% / 89.8%: the zoom
  layers animate).
- Read alone (validity forced off vs on), moving pointer: linear drag 60 fps 99.5% (88.5%), 10 fps 71.5% (10.5%); zigzag
  60 fps 99.6% (88.8%), 10 fps 93.9% (65.2%); parallax alone 66% / 46% px>4. Strong while moving (fast drags).
  After a stop: 0.75 s later 5.0% (0.9%) still converging (B τ 0.17 s), → 0.
- SEEDC magenta 0.0%; own-tag seed with stale clock 0.0%; own-tag seed with a fresh clock is accepted by design (one-frame
  offset, 70.6% at f3) and is 0.0% by frame 8.
- T0=600 loud + pressed moving pointer: nan 0, meanL 0.319 (HEAD 0.318).
- Sliders 0→1: 80 / 59 / 57 / 100% px>4, no NaN. Gates 4/4.
- Timing (load ~12, noisy): 256 1.11 (ctl 1.10), 384 1.19 (ctl 1.12).

## Open calls
- reactive-glass-grid: click shock-ring relaxation is untestable in the stock harness (fixed ripple ages); fringes need
  pointer motion. phase-shift: `time*speed` zoom clock jumps when a speed slider moves (HEAD). phase-shift's read is
  strong under fast drags (meanAbs ~0.04–0.05); it is the effect's own layer stack fanning, not a smear.
