# NOTES — chunk 9, fork f1

## spectral-rain
- Read: per-texel `textureLoad(dataTextureC, coord, 0)`; A = (held wetness, clock mod 8 s, 0, -144.5); valid iff tag in band and dt ≤ 0.5 s.
- Tuning: τ 0.6 s wetted the whole pane (read alone 80 % px, meanL +0.034); τ 0.2 s, split ×0.4, sheen 0.035. Alpha keeps HEAD's
  displacement term (film excluded).
- Read alone (NOFB vs NEW, defaults): 60 fps step 66.9 % / 30.3 % px (>1/255 / >4/255), meanAbs 0.0086, meanL 0.515→0.522;
  10 fps step 52.5 % / 11.5 %, meanL 0.516→0.520. It is inherently frame-wide (rain covers the frame): wet strips behind each
  streak plus colour fringes on edges. Flat-window note: meanL +0.004–0.007.
- Bead lensing alone: 1.5 % / 0.1 % px.
- HEAD vs NEW (10 fps): 54.0 % / 11.6 %. Frame N vs N-1: NEW 64.5 % / 35.0 % vs HEAD 41.9 % / 36.8 % (rain moves every frame).
- Frame 1 vs HEAD: 2.0 % / 0.1 % (bead only), no fade-in. Seeds (magenta, warm, own tag stale clock): 0.0 % at frame 3.
- T0=600 + loud + pressed: no NaN, meanL 0.522 (HEAD 0.518).
- Timing (load ~25, noisy): 256² 1.07 (control 1.11); 384² 1.31 (control 1.10).
- Sliders (min→max): 76.5 / 61.3 / 86.0 / 56.5 % px. Gates 4/4; rg 1.
- Open calls: spring state in extraBuffer[133..137] is engine-zeroed, so the angle/speed spring never engages (deterministic, snaps to goal).

## mouse-julia-morph
- Read: per-texel; A = (held trap glow, clock, 0, -145.5); writeTexture keeps alpha = normalized escape.
- Read alone, defaults (slow auto-morph): 60 fps 0.9 % / 0.8 % px; 10 fps 0.7 % / 0.5 %.
- Read alone, moving pointer (MPATH 0.35,0.4→0.65,0.6): 60 fps 53.3 % / 51.4 % px, meanAbs 0.031, meanL 0.524→0.554 (fast c sweep
  through a dust region: violet ghosting of the whole dust); 10 fps 9.1 % / 6.1 %, boundary ghosts. Trimmed from gain 0.6/τ 0.35
  (meanAbs 0.051).
- Equipotential lines alone: 4.1 % / 1.7 % px, meanL 0.317→0.316.
- HEAD vs NEW (10 fps): 4.6 % / 2.0 %. Frame N vs N-1: NEW 24.3 % / 4.3 % vs HEAD 24.2 % / 4.2 %.
- Frame 1 vs HEAD: 0.0 %. Seeds (magenta, warm, own tag): 0.0 % at frame 3.
- T0=600 + loud + pressed + moving: no NaN, meanL 0.351 (HEAD 0.350).
- Timing (load ~25, noisy): 256² 1.12 (control 1.00); 384² 1.01 (control 1.05).
- Sliders: 99.6 / 0.0 / 91.4 / 0.0 % px. Iteration Depth is 0.0 % on HEAD too at the default pointer; Ripple Blend needs clicks.
- Open calls: Iteration Depth inert at the default pointer (HEAD); read mostly pointer-driven.
