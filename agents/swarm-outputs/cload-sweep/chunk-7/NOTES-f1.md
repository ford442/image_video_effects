# NOTES f1 (chunk 7)
## fractal-noise-dissolve
- C read: Idea 6 smouldering wake (per-texel textureLoad, STATE in A, real-time τ 0.4 s, dt ≤ 0.5 s, tag (-105,-104]); Idea 7 rising soot
  (2 advected taps (x±1, y+round(dt·0.25·H)), τ 0.45 s; two taps avoid column combing). 3 textureLoad(dataTextureC).
- Static pointer, NOFB vs NEW: 60 fps step 35.9 % px>1 (24.8 % >4, meanAbs 0.0115); 10 fps step 29.7 % (14.5 %). Mostly the soot plume above
  the hole and the edge flicker of the drifting noise front (noise animates with time, so this is not a static-frame smear; photo stays sharp).
- Moving pointer (MPATH 0.2,0.4→0.8,0.6): read alone 59.2 % px @60 fps (meanL 0.454→0.414), 38.0 % @10 fps.
- HEAD vs NEW meanL 0.441→0.431 (static, 10 fps step). Zero-C frame 1 differs from HEAD only by the current-frame soot source (14 % px, meanAbs 0.005): no fade-in.
- SEEDC 1,0,1,1 and 0.8,0.4,0.1,1: frame 3 with vs without seed 0.0 %. T0=600 + audio 1,1,1 + pressed moving pointer: nan 0, meanL 0.513 (HEAD 0.548).
- Timing (load 23, NOISY): 256² paired-median 1.24 (control 1.10); 384² 1.73 (control 1.15, p25 control 1.44). Needs coordinator re-time;
  if over, drop to a single soot tap (x, y+rise).
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS. rg textureLoad(dataTextureC = 3.
- Open calls (not fixed): frame-rate-dependent ember-lift scroll (time*16 cells) unchanged; depthFade applied pre-ACES (HEAD).
## holographic_interference
- C read: Idea 3 live double-exposure interferogram (single per-texel textureLoad, STATE in A, τ 0.2 s, tag (-106,-105]).
- Pointer-driven only: static pointer → 0.0 % (by design: a still object gives zero phase difference). Moving (MPATH 0.3,0.4→0.7,0.6):
  read alone 85.0 % px @60 fps (meanL 0.489→0.402); 58.1 % @10 fps (meanL 0.432→0.419). Fringes = arcs of equal displacement around the path.
- Idea 4 Bessel washout (audio): bass 0.5 → 70 % px (meanAbs 0.027); bass 1 → 83 % px (meanAbs 0.097); bass 0 → 0 %.
- Zero-C frame 1 vs HEAD: 0.0 %. SEEDC 1,0,1,1 and 0.3,0.5,0.6,1: 0.0 % at frame 3. T0=600 + loud + pressed fast path: nan 0, meanL 0.414.
- Timing (load 28, NOISY): 256² 1.18 (control 1.00); 384² 1.31 (control 1.48 → noise). Re-time.
- Gates 4/4 PASS. JSON: description sentence only ("temporal" already in features).
- Open call: the read is inert at defaults without pointer motion (generative; pointer-driven idea).
