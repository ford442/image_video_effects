# NOTES — chunk 7 fork f6

## liquid-volumetric-zoom
- C read: Idea 3, zoom-burst highlight streaks. `textureLoad(dataTextureC, gid.xy, 0)`; A = STATE (rgb held front-layer
  highlight colour, a = -114 - clock·0.999/8, band (-115,-114]). Drawn: the deficit ×0.55, after ACES, writeTexture only.
- Idea 4: aerial-perspective absorption. Per-channel fog transmittance tilted around depth 0.5 (σ tilt r +0.18, b -0.14;
  green = HEAD). A first version, a pure red-first σ (1.35/1.0/0.75 and then 1.12/1/0.9), repainted the whole frame blue
  (meanAbs 0.054, then 0.024); reworked so the mean tint is held.
- Header: Upgraded += 2026-12-07; Ideas += the two; A packing rewritten. JSON: one sentence + "temporal".
- Measurements (SRC=img, defaults 1,0.8,0.5,0.6, 256²):

  | Check | px > 4/255 | meanAbs | Notes |
  |---|---|---|---|
  | HEAD vs NEW, 60 fps | 19.3 % | 0.0087 | meanL 0.409 → 0.415 |
  | Read alone (NOFB), 60 fps | 7.3 % | 0.0062 | |
  | Read alone (NOFB), 10 fps | 5.8 % | — | |
  | Absorption alone | 16.4 % | 0.0035 | |

- fg speed 4: τ now scales with speed, which removed the stepped copies (8.6 % px).
- fg speed 0: the read adds 0.0 % (no smear on a still layer).
- At a layer wrap (zoom 5→1) the memory is dropped. An end time exactly on a wrap (fg = 1, t = 4.0) shows 0 % by design.
- Frame N vs N-1 at 10 fps: 44.1 % (HEAD 41.3 %); the source already moves every frame.
- Zero-C: frame 1 is 0.0 % vs NOFB. SEEDC magenta / warm / in-band-tag: 0.0 % at frame 3.
- T0 = 600 with audio 1,1,1: stable (read 5.8 % / 7.4 %, no NaN). Mouse-down vortex path: OK, no NaN.
- Timing, paired median (noisy, load ~6):

  | Size | NEW / HEAD | Copy control |
  |---|---|---|
  | 256² | 1.08 | 1.00 |
  | 384² | 1.19 | 1.12 |

- Gates: precommit, naga-wasm, dead sliders and extraBuffer all pass (4/4). rg count = 1.
- Open calls (not fixed):
  - The layer zoom is a hard fract() wrap (pre-existing pop).
  - Edge glow `exp(-depthGrad*30)` lights flat areas (pre-existing).

## hyb-kaleidoscope-pulse
- C read: Idea 7, pulse wake. `textureLoad(dataTextureC, coord, 0)`; A = STATE (r held combinedPulse, g clock, a -115.5,
  band (-116,-115]); dt ≤ 0.5 s; τ = 0.3 s. Deficit ×0.9·effectMix, tinted, after ACES (before the eyepiece stop).
  First version (raw ring `pulse`, τ 0.15) was weak: 0.0 % px > 4/255. Holding combinedPulse (ring + star glow) rescued it.
- Idea 8: pulse lens ripple. Radial shift of the folded lookup by the ring slope ×0.014·effectMix (mirrors stay exact).
- Header: `Upgraded:` already ended in 2026-12-07 (batch-73 today), so I did not append a duplicate date. Ideas += 2.
  A packing rewritten. JSON: one sentence + "temporal".
- Measurements (defaults 0.5,0.4,0.35,0.65, 256²):

  | Check | px > 4/255 | meanAbs | Notes |
  |---|---|---|---|
  | HEAD vs NEW, 60 fps | 2.4 % | 0.0026 | before the τ change |
  | Read alone, 60 fps | 28.9 % | 0.013 | |
  | Read alone, 10 fps | 3.6 % | 0.0053 | |
  | Read alone, 1.5 s | 39.8 % | — | meanL 0.281 → 0.297 |
  | Ripple alone | 0.6–2.4 % | 0.0017 | |

- The wake is a star-shaped halo lingering as the star glow dims. smin's tail plus the global sin(time·3) star breathing
  also give a low flat lift everywhere inside the tube: 100 % px > 1/255, max ≈ 2–3/255 outside the star. This is a
  flat-window global component, noted per the chunk-6 lesson.
- Frame N vs N-1 at 10 fps: 37.2 % (HEAD 39.0 %).
- Zero-C: frame 1 is 0.0 %. Frame 2: 43 % > 1/255, 0 % > 4/255 (the wake warming up).
- SEEDC (all 4 seeds): 0.0 % at frame 3.
- T0 = 600 with audio 1,1,1: stable, no NaN.
- Slider sweep: no NaN at any extreme. Effect Mix 0 is identical to HEAD (0.0 %).
- Timing, paired median (noisy, load ~6):

  | Size | NEW / HEAD | Copy control |
  |---|---|---|
  | 256² | 1.13 | 0.93 |
  | 384² | 1.04 | 1.00 |

- Gates 4/4 pass. rg count = 1.
- Open calls: none new.
