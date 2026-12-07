# NOTES — chunk 7, fork f10

## dimension-slicer-guided (band (-123,-122])
- C read: **rift scar afterglow**. `textureLoad(dataTextureC, gid, 0)`. A is now STATE: r = held slab coverage, g = frame
  clock (time mod 8 s), b = 0, a = -122.5 tag. writeTexture is unchanged (ACES display rgb, same alpha). held =
  max(inSlice, C.r·exp(-dt/0.2 s)), valid only with the tag in band and dt ≤ 0.5 s. The deficit (held − inSlice) is drawn
  after ACES as a cyan scar (+0.35·scar).
- Idea 6, **healing seam aberration**: in the wake only (`if scar > 0.004`), R/B taps at ±riftDir·(0.004 + Aberration·0.6)·scar,
  added as a RELATIVE delta from the unshifted source (keeps neutrals neutral and keeps HEAD's shadow).
- Measured with a pointer drag of 0.3→0.7 over the frame (MPATH). The NOFB-isolated read at 60 fps (40 f, 0.66 s) moved 40.0 % px
  (37.7 % > 4/255, meanAbs 0.026, meanL 0.486→0.511). At 10 fps (4.0 s) it moved 8.3 % (5.9 %).
- With a still pointer, NEW is 0.0 % different from HEAD; frame N vs N-1 is 0.0 %.
- Zero C, magenta SEEDC, and an in-band SEEDC (0.8,0.9,0.1,-122.5) all gave 0.0 % on frames 1–3. T0=600 with loud audio
  (1,1,1) while dragging: no NaN, meanL 0.511.
- Slider sweep min→max (dragging): p1 98.8 %, p2 44.3 %, p3 36.5 %, p4 54.9 %. Dead-slider audit PASS.
- Timing, noisy (load 23–27): 256² 0.98 (control 1.16); 384² 1.33 (control 1.20). It is one texel load on a guided-filter
  shader; please re-time.
- Header: `Upgraded:` already ended in 2026-12-07 (an earlier upgrade on main today), so I did not append a duplicate.
- Open call: the scar shows only while the pointer moves; in the stock harness it is 0 % (the pointer is static).

## lenticular-holographic-shift (band (-124,-123])
- C read: **ridge glint afterglow**. Two loads: `textureLoad(dataTextureC, gid, 0)`, plus `textureLoad(dataTextureC, (0,0), 0)`
  for the frame clock.
  - A.rgb is still the trace-free display colour.
  - A.a was semantic alpha; it is now the state: -123 − 0.999·held glint lobe (pow 12 of the ridge reflection). Texel (0,0)
    holds -123 − 0.999·fract(t/8) instead. writeTexture keeps the semantic alpha. The HEAD comment about "chained slots" was
    updated.
  - held = max(lobe, prev·exp(-dt/0.18 s)), valid with both tags in band and dt ≤ 0.5. The deficit is drawn after ACES on
    writeTexture only.
- Idea 7, **diffraction trail hue drift**: the trail takes the holo palette shifted by its age (1 − trail/held). It is computed
  only where trail > 0.002.
- Measured with a pointer rock of 0.35→0.65 (MPATH). The isolated read at 60 fps moved 52.9 % px (39.3 % > 4/255,
  meanAbs 0.015): a thin rainbow wake beside each ridge.
  - A slow 4 s drag at 10 fps gives 0.0 %. Per-step decay (0.57) beats the lobe's own shift, which is correct (no stepped
    copies).
  - A fast rock at 10 fps gives 14.8 % (3.5 % > 4/255).
- With a still view, NEW = HEAD at 0.0 %. Frame N vs N-1 matches HEAD's own animation (moire/grain).
- Seeds:
  - Zero, magenta, and in-band (-123.9) seeds: 0.0 % on frames 1–3.
  - A contrived in-band seed with a valid clock (a = -123.995) shows a decaying overlay. It reads 85.9 % at frame 1 and 78.8 %
    at frame 6 at 60 fps, and is gone within ~0.6 s (τ 0.18). Only this shader writes this band.
- T0=600 with loud audio while rocking: no NaN, meanL 0.54.
- Sliders: p1 99.7 %, p4 99.7 %; p2 and p3 move strongly (output was truncated in the log). Dead-slider audit PASS.
- Timing, noisy: 256² 1.15 (control 0.87); 384² 1.34 (control 1.28) and 1.21 (control 0.89) before the tint gate. After
  gating, 1.88 with control 1.88 (the box was saturated). Please re-time.
- Open call: the read shows only when the view is rocked by the pointer.

Gates (both files): rg ≥ 1 (1 / 2); precommit PASS; naga-wasm PASS; dead sliders PASS; extraBuffer PASS.
