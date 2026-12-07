# NOTES — chunk 13, fork f8 (sonar-pulse, rotoscope-ink)
256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1. Diffs px>1/255 (px>4/255).

## sonar-pulse — band (-239,-238], tag −238 − 0.99·fract(t/8)
- C read (Idea 3 "PPI phosphor afterglow"): same-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held pulse energy
  (totalPulse, state 0..1.5), real-time decay τ 0.15 s, valid only in band with 0 < dt ≤ 0.5 s. Deficit (held − now)
  × 0.3 × depthAtten drawn in sonar green AFTER ACES, writeTexture only. No colour reused.
- No second idea (C read only). No rescue: HEAD deterministic (still off-centre pointer, two runs 0.0 %), no extraBuffer.
- A packing: (held pulse, 0, 0, tag+clock) — was ACES display RGBA, unread. writeTexture/alpha/depth = HEAD.
- HEAD vs NEW @40 f (10 fps step): 55.3 % (27.4 %), meanL 0.437→0.443 — all of it the read (NOFB = HEAD).
- Read alone: 10 fps 55.3 % (27.4 %); 60 fps step 61.3 % (32.1 %), meanL +0.007. A soft green trail on the inner side of
  every expanding ring; rings travel constantly, so it shows on a still photo with a still pointer. No stepped copies.
- N vs N-1: HEAD 53.5 %, NEW 63.8 % (>4/255) — follows the rings, no strobe.
- Zero-C frame 1 = HEAD (0.0 %). SEEDC magenta / warm / own-band stale at f3: 0.0 %.
- T0=600 + audio 1,1,1 + pressed moving pointer + ripple: nan 0, meanL 0.488 (HEAD) → 0.497. Bounded.
- Sliders (0→1, px>4/255): 74.2 / 82.6 / 71.2 / 32.2 %, no NaN; dead-slider audit PASS.
- Timing (load 13–23, noisy): 256 1.05 (ctl 1.04); 384 1.00 (ctl 0.85).
- Gates 4/4. rg 1.

## rotoscope-ink — band (-240,-239], tag −239 − 0.99·fract(t/8)
- C read (Idea 5 "light-table onion skin"): same-texel textureLoad. A.r = held traced ink line
  (max(taperedLine, dryBrush)·inkDensity, state 0..1), τ 0.15 s, same validity. Deficit × 0.3 mixes toward blue pencil
  (0.30, 0.45, 0.78) AFTER ACES. HEAD's own brush line wanders every frame (temporalNoise at time×8, sin(time×3)), so the
  previous drawing shows through faintly. No photo colour reused.
- First version held taperedLine only; adding the dry-brush halo (same drawing) widened it (tex 60 fps 11.6 %).
- No second idea. No rescue (deterministic, no extraBuffer).
- A packing: (held line, motionStrength, mouseMask, tag+clock) — was telemetry (outline, motion, mouse, alpha), unread
  by anything (no chain). writeTexture colour/alpha and depth = HEAD.
- HEAD vs NEW (smooth photo): 0.4 % (0.2 %) @10 fps, meanL 0.495→0.495. Read alone: smooth photo 60 fps 0.7 % (0.5 %),
  10 fps 0.4 % (0.2 %) — WEAK there, because HEAD draws ink only on the two disc edges of the smooth photo.
  SRC=tex (gratings/steps/speckle): 60 fps 22.4 % (11.6 %), 10 fps 10.4 % (3.4 %), meanL +0.001.
- N vs N-1: HEAD 42.1 %, NEW 42.1 % (>4/255).
- Zero-C frame 1 = HEAD (0.0 %). SEEDC magenta / warm / own-band stale at f3: 0.0 %.
- T0=600 loud + pressed moving pointer + ripple: nan 0, meanL 0.501 = HEAD.
- Sliders (0→1, px>4/255): 11.6 / 94.5 / 8.0 / 92.8 %, no NaN; dead-slider audit PASS.
- Timing (load ~20, noisy): 256 1.14 (ctl 1.04); 384 1.19 (ctl 0.95).
- Gates 4/4. rg 1.

## Open calls
- rotoscope-ink: read weak on smooth photos (lines only on strong edges); shows on textured content / video.
- rotoscope-ink (HEAD): hash grain / temporalNoise re-roll every frame; Edge Threshold and Ink Density move little RGB on
  the smooth photo (11.6 % / 8.0 %).
- sonar-pulse (HEAD): phase = dist·freq − time·speed with speed including bass → phase jumps when Wave Speed / bass change.
