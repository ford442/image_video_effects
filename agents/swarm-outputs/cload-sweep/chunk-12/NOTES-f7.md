# NOTES — chunk 12, fork f7 (hyb-iridescent-fbm-glow, tilt-shift)
256², SRC=img, JSON defaults, mouse .5,.5, audio .3,.2,.1; diffs px>1/255 (px>4/255).

## hyb-iridescent-fbm-glow — band (-217,-216]
- Idea 3 soap-film glow persistence (C read): same-texel `textureLoad(dataTextureC, pixel, 0)`. A.rgb = held per-channel
  film light (ird·noise·glowMix·2·(1+bass/2)·fog, clamped 0..1 — state, never the photo); held = max(now, prev·exp(−dt/0.4 s)),
  valid only with tag in band and 0 < dt ≤ 0.5 s. Deficit (capped 0.12/channel) × 0.5 added in display space after ACES,
  writeTexture only. First tunings (glow itself, τ 0.15–0.25, gain 0.3) showed 0–1% px: the film drifts slowly.
- Idea 4 gravity drainage bands: +24 nm·uv.y² thickness (thicker toward the bottom). First 70 nm moved 40% px >4/255;
  now alone 49% (4.1%), meanAbs 0.0035 — broad hue nudge, gentle.
- A packing: (held rgb, −216 − 0.99·fract(t/8)); was ACES display RGBA read by nothing. Alpha/depth unchanged. No rescue.
- vs HEAD @40: 64.6% (12.6%), meanL 0.538→0.540. Frame 1: 50.7% (4.0%) = drainage only (no fade-in).
- Read alone (NOFB): 35.6% (10.4%) at 10 fps step, 31.9% (8.1%) at 60 fps; Color Shift Speed 1: 59.6% (26.6%).
- N vs N−1: HEAD 48.9% (10.1%), NEW 51.4% (8.8%). Seeds: magenta f3 0.0%, own-band stale f3 0.0%. HEAD deterministic.
- T0=600: no NaN. meanL 0.541 → 0.556 (quiet) / 0.561 (loud): HEAD itself flickers 76–80% px >4/255 frame to frame at
  T600 (thickness grows time·speed·48 nm without bound → high-order fringes), and the peak-hold lifts that flicker. Bounded
  (≤ +0.06/channel/px), no runaway. Open call.
- Sliders min→max (>4/255): 81.7 / 79.4 / 91.5 / 99.7%, no NaN. Timing (load ~30, noisy): 1.15 (ctl 0.94) @256,
  1.28 (ctl 1.15) @384. Gates 4/4.

## tilt-shift — band (-218,-217]
- Idea 5 focus-ring rack lag (C read): ONE `textureLoad(dataTextureC, vec2(0,0), 0)`. Held focal-plane centre and tilt
  angle lag their targets, first-order τ 0.15 s in real time; invalid/stale → snap (no fade-in). Geometry only.
- Idea 6 focus breathing: uv scaled about the centre by 1 + clamp(0.06·(target − held), ±0.03) while racking; exactly 1
  once settled.
- A packing: every texel (held focus, held tilt, 0, −217 − 0.99·fract(t/8)); was ACES display RGBA read by nothing.
  writeTexture RGBA, alpha (focus confidence) and depth unchanged. No extraBuffer; HEAD deterministic. No rescue.
- Still pointer vs HEAD: @40 0.1% (0.0%) (bass tilt-oscillation lag); frame 1 0.0%.
- Moving pointer (MPATH y 0.2→0.8): 60 fps step 83.8% (53.6%) meanL 0.433→0.426; 10 fps step 23.6% (13.3%). NOFB = HEAD
  exactly. Breathing alone: 73.0% (27.6%) at 60 fps, 4.9% (0.8%) at 10 fps.
- N vs N−1 still: 0.1% (0.0%) (HEAD 0.0%). Seeds magenta / own-band stale f3: 0.0%.
- T0=600 loud, pressed moving pointer: no NaN, meanL 0.411→0.410.
- Sliders (>4/255): 83.9 / 58.9 / 98.6 / 48.3%, no NaN. Timing (load ~30): 1.18 (ctl 1.07) @256, 0.96 (ctl 0.94) @384.
  Gates 4/4.

Open calls: hyb — unbounded thickness growth (time·shiftSpeed) makes HEAD flicker at large t, and it jumps when the
speed slider moves. tilt-shift — pointer-driven read (0% with a still pointer); bass tilt oscillation uses time·2.
