# NOTES — chunk 8, fork f2 (harness copy agents/mr_render_c8f2.mjs = c7f7 copy with RING=, MOVE=)

## gravity-well-em
- C reads: per-texel ring hold + single texels (0,0)/(1,0) for clock/tag/previous pointer (rg count 3).
- A packing: (held ring, clock mod 8 s, pointer x|y by column parity, tag -126.5). writeTexture/alpha/depth as HEAD.
- RESCUE: HEAD's extraBuffer race (proof: `<S>/c8f2/gw-race.png`, HEAD vs HEAD rerun 45.4% px). NEW is deterministic (0.0%).
  Default picture moves: the tiled rainbow swirl (fake velocity = mouse·60) is gone at rest; HEAD vs NEW static 12.3% px.
- Subring alone: 5.5% px >1/255, 3.2% >4/255 (meanAbs 0.0009).
- Ring-down alone (pointer 0.3,0.4 → 0.7,0.6): 60 fps step 28.4% / 21.0% px, meanL 0.464→0.476; 10 fps straight fast path
  25.0% / 15.6% px (stepped ring copies visible — open call); 10 fps slow path 3.4%.
- Frame 1 vs HEAD: subring only (5.5%). Seeds magenta / warm / two in-band tags: 0.0% at frame 3.
- N vs N−1 static: NEW 56.1% vs HEAD 67.3% (HEAD's time-hashed streamline noise; race removed).
- T0=600 loud, mouse down, also with a fast held path: no NaN, meanL 0.477 / 0.493.
- Sliders min→max: 87 / 100 / 85 / 62 % px. Gates 4/4.
- Timing (load 10–17, noisy): 256² 1.02, 1.27, 1.33 (control 0.96–1.03); 384² 0.97, 1.15. Needs coordinator re-time.
- Open calls: 10 fps stepped ring copies; HEAD's streamline noise re-hashes every frame (time·0.5).

## chrono-luma-slit-scan
- C reads: per-texel swath + texels (0,0)/(1,0) for previous pointer; all inside `if (textureNumLayers >= 3)` (rg count 3).
- A packing: (swath, swath speed, pointer x|y by parity or −1, tag+clock −127 − 0.99·fract(t/8)).
- 1-layer ring (stock harness): NEW = HEAD bit-identical. 8-layer ring, moving source, no press: NEW = HEAD (0.0%).
- Trail alone (8-layer ring, MOVE=0.25, held drag 0.2,0.3 → 0.8,0.7): 60 fps step 72.5% / 55.0% px (meanL 0.376→0.358);
  10 fps 57.1% / 37.0%. A diagonal drag sweeps a cross-shaped swath (vertical slit across x, horizontal across y).
- Zero-C: frame 1 = HEAD (0.0%). Seeds magenta / warm / out-of-clock tag: 0.0%; an own-tag seed with a 0.02 s clock is accepted
  as own state (10.6% px, decays τ 0.4 s) — only this shader writes the band.
- T0=600 loud, fast held path, 8-layer ring: no NaN, meanL 0.462 (HEAD 0.457).
- Sliders (8-layer, moving): 100 / 60 / 99.8 / 100 % px. Gates 4/4. `Upgraded:` already ended 2026-12-07 (no duplicate).
- Timing (noisy): 1-layer 1.10 / 1.18 (controls 1.00 / 0.87) after gating the reads (before: 1.76 / 1.99); 8-layer 1.36 (control
  1.21) / 1.25 (0.98).
- Open calls: HEAD fades in from an empty ring over many frames (meanL 0.04 at frame 1, 0.12 at frame 8 at Original Blend 0.1) —
  a property of the ring, not the C read; the read only shows with a held drag, a moving source and a 3+-layer ring.
