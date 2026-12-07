# NOTES — chunk 9, fork f4

## film-cross-process (band (-151,-150])
- C read: **dye-layer development lag** — per-texel `textureLoad(dataTextureC, coord, 0)`. A = lagged dye densities (after
  curves/skew/teal, BEFORE grain, bounded 0..1) + tag/clock in A.a (-150 − 0.99·fract(t/8)). τ = (0.10, 0.05, 0) s real time,
  dt ≤ 0.5 s, history clamped to live ± 0.3. writeTexture keeps HEAD's display, alpha and depth. No rescue.
- Other idea: **edge-fog light piping** (ALU). First draft "bromide drag" (1–2 extra source taps) timed 1.28–1.57x and was
  replaced.
- HEAD vs NEW at defaults: 11.7 % / 9.0 % px (>1/255 / >4/255), meanL 0.499 → 0.501 — edge fog only (frame 1 identical numbers).
- Read alone (NOFB vs normal, MOVE=0.15 moving source, `agents/mr_render_c7f7.mjs`): 79.1 % / 47.9 % px at the 60 fps step,
  72.3 % / 33.9 % at 10 fps: red/yellow fringes trailing moving edges, one fringe (no stepped copies) at 10 fps. On a still
  photo and with pointer drag the read adds 0.0 % (grain is not smeared: NEW N vs N−1 92.7 % / 25.7 % = HEAD 92.7 % / 26.2 %).
- Seeds at frame 3: magenta, warm, foreign tag −150.5 (another band's tag value) and −151.5: all 0.0 %.
- T0=600 + loud + mouse down: no NaN, meanL 0.506 (HEAD 0.504).
- Timing (load 12–18, noisy): paired median 1.14 at 256² (control 1.00), 1.21 at 384² (control 1.02).
- Sliders min→max: Contrast 0.0 % (dead on HEAD too), Colour Skew 100 %, Grain 98.9 %, Vignette 42.1 %. Dead-slider gate PASS.
- Gates: precommit ✅, naga-wasm valid, dead sliders PASS, extraBuffer PASS; rg 1.
- Open calls: **Contrast Punch is inert on HEAD** — `scurve()` computes `s` from `slope` but never uses it. The enlarger-lens
  spring keeps state in extraBuffer[133..138] (zeroed every frame) so it never springs; it is deterministic (every
  workgroup starts at rawMouse with zero velocity), so no visible race → open call, not a rescue.

## bismuth-crystallizer (band (-152,-151])
- C read: **fresh-oxide wake** — per-texel read; A = (held lip, clock, 0, −151.5). held = max(rim, prev·exp(−dt/0.22 s)),
  dt ≤ 0.5 s; deficit added after ACES as straw gold × 0.4 × Metallic/Mix. No rescue.
- Other idea: **growth striations** — ±7 % bands across each hopper face (ALU). Alone 9.8 % / 3.5 % px, meanAbs 0.0013.
- HEAD vs NEW at defaults (frame 40): 15.8 % / 7.5 % px, meanL 0.478 → 0.480. Frame 1: 10.0 % / 3.4 % (striations only).
- Read alone, still pointer (the crystal rotates at 0.2 rad/s): 9.0 % / 6.2 % px at 60 fps, 7.5 % / 4.0 % at 10 fps; gold
  slivers trailing each lip, single copy at 10 fps. Pointer drag 0.35→0.65 in 0.66 s: 62.1 % / 59.4 % px, meanL +0.044 at
  60 fps (a broad gold wash during a fast drag, trimmed from τ 0.3 / gain 0.55 = +0.072); 20.6 % / 13.4 % at 10 fps.
- Frame N vs N−1: NEW 97.7 % / 52.1 % vs HEAD 97.7 % / 49.0 % (the crystal turns every frame).
- Seeds at frame 3: magenta, warm, neighbour-band tag: 0.0 %. Own tag −151.5 with a fresh clock is accepted as own state
  (53.8 %), decays within ~0.5 s; only this file writes the band.
- T0=600 + loud + mouse down: no NaN, meanL 0.488 (HEAD 0.485).
- Timing (noisy, load ~20): 1.02 at 256² (control 1.04), 1.10 at 384² (control 0.97).
- Sliders min→max: 100 / 80.9 / 99.1 / 100 % px. Gates: precommit ✅, naga-wasm valid, dead sliders PASS, extraBuffer PASS; rg 1.
- Open calls: a fast drag gives a gold wash (+0.044 meanL at 60 fps). `IOR_BISMUTH` constant is unused (HEAD).
