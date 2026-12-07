# NOTES — chunk 9, fork f8

All renders SwiftShader 256², SRC=img, mouse 0.5,0.5, audio 0.3,0.2,0.1, JSON defaults. "Read alone" = NEW vs NEW with NOFB=1.
Moving pointer = MPATH [[0.3,0.4,0],[0.7,0.6,0]]. Timings at load 18–24: noisy, coordinator re-times.

## cursor-aura-explosion — band (-159,-158], tag -158.5, `textureLoad(dataTextureC` × 1
- **Idea 5 — retinal afterimage of the bow (C read).** Per-texel read at `coord` (clamped). A = (held ring strength, held ring
  hue, clock = time mod 8 s, -158.5). held = max(ring, prev·exp(-dt/0.22 s)), valid only with tag in band and 0 < dt ≤ 0.5 s.
  Only the deficit (held − ring) is drawn, after ACES, as the complementary hue (1 − spectral(heldHue)) × 0.45 × mix(0.4,1,intensity).
  First version τ 0.3 / gain 0.55 gave a broad wash on a fast move (meanAbs 0.029, meanL +0.029); trimmed.
- **Idea 6 — droplet corona around the core.** Fraunhofer rings at r = 0.066/0.056/0.046 (R/G/B) plus a fainter 2nd order;
  HDR additive, gated by bowGate; computed only for mouseDist < 0.17 (identical output, cheaper).
- No rescues. writeTexture keeps HEAD's display and coverage alpha; depth passthrough unchanged.
- Diff vs HEAD at defaults (60 fps step): 10.4 % / 8.0 % px (>1/255 / >4/255), meanAbs 0.0028, meanL 0.502 → 0.505.
  Corona alone: 6.8 % / 6.1 %, meanAbs 0.0024 (frame 1 vs HEAD = corona only: 6.9 % / 6.1 %).
- Read alone: still pointer 3.5 % / 2.0 % at 60 fps, 3.0 % / 1.7 % at 10 fps (the breathing radius moves the ring every frame);
  moving pointer 43.9 % / 39.3 % at 60 fps (meanAbs 0.019, meanL +0.018), 9.3 % / 5.8 % at 10 fps.
- Frame N vs N−1: NEW 26.5 % / 20.4 % vs HEAD 26.4 % / 20.5 %.
- Seeds (NEW frame 3 seeded vs unseeded): magenta 0.0 %, warm 0.0 %, own tag with clock 1.0 (stale) 0.0 %. Own tag with a
  fresh clock (7.9) is accepted as own state (96 % at frame 3), gone by frame 10 (0.0 %); only this file writes the band.
- T0=600, loud audio, mouse down: no NaN, meanL 0.506 (HEAD 0.503).
- Sliders min→max: 98.0 / 41.3 / 29.5 / 29.1 % px >4/255; dead-slider gate PASS.
- Timing (paired median NEW/HEAD, control): 256² 1.21 (0.94), 1.22 (1.05); 384² 1.25 (0.94), 1.38 (1.05). Noisy (load ~20).
- Gates: precommit, naga-wasm, dead sliders, extraBuffer PASS.

## mouse-polarized-light-field — band (-160,-159], tag -159.5, `textureLoad(dataTextureC` × 1
- **Idea 5 — liquid-crystal switching lag (C read).** Per-texel read at `coord`. A = (held retardation, clock, 0, -159.5).
  retardation = mix(target, held, exp(-dt/0.18 s)) when valid, else target. Feeds phase, the per-channel filter angles and the
  alpha phase exactly as HEAD's retardation did. State, not colour → no smear; still pointer converges to HEAD.
- **Idea 6 — Michel-Lévy high-order white.** order = retardation·fringeDensity/π; the dispersed-fringe term mixes toward
  pale 0.78 by smoothstep(2, 9, order)·0.85. First try (smoothstep(4,14)·0.6) was 0.0 % >4/255 at defaults; strengthened.
- No rescues. writeTexture keeps display + alpha = polarization phase.
- Diff vs HEAD at defaults: 68.2 % / 28.3 % px, meanAbs 0.0069, meanL 0.250 → 0.252 — all Michel-Lévy (read alone at a still
  pointer: 0.0 %). At Birefringence 1.0: 78.2 % >4/255, meanAbs 0.024.
- Read alone, moving pointer: 76.4 % / 49.6 % at 60 fps (meanAbs 0.015, meanL unchanged), 52.5 % / 23.2 % at 10 fps.
- Frame N vs N−1: NEW 70.7 % / 35.8 % vs HEAD 87.3 % / 60.5 % — lower because the wash reduces the animated fringe contrast
  (the read adds 0.0 % on a still pointer).
- Zero C: frame 1 vs HEAD = Michel-Lévy only (69.4 % / 23.7 %). Seeds: magenta 0.0 %, neighbour band (-158.5) 0.0 %; own tag
  with a recent clock is accepted (69 % at frame 3), 0.0 % >4/255 by frame 10.
- T0=600, loud audio, pressed moving pointer: no NaN, meanL 0.259 (HEAD 0.257).
- Sliders min→max: 0.0 / 99.8 / 62.0 / 82.5 % px >4/255. Polarization Angle 0 and 1 render identically (mix(0, π): π-periodic
  cos²), as on HEAD; dead-slider gate PASS.
- Timing: 256² 1.35 (1.00), 1.22 (0.93); 384² 1.20 (1.02), 1.37 (1.14). Noisy (load ~20).
- Gates: precommit, naga-wasm, dead sliders, extraBuffer PASS.

## Open calls (not fixed)
- mouse-polarized-light-field: uv lacks the half-texel centre offset; Polarization Angle endpoints coincide (π period);
  treble shimmer uses raw time·24.
- cursor-aura-explosion: the afterimage shows at a still pointer only as a thin wake of the breathing ring (2 % px).
- Both: JSON gets one description sentence + "temporal"; params byte-exact.
