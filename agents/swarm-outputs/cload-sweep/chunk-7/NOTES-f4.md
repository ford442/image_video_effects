# NOTES — chunk 7, fork f4

## particle-dreams-hdr — band (-111,-110], tag -110.5
- C read: warp-streak afterglow. Exact textureLoad(dataTextureC, coord, 0). A = STATE (held highlight display luma, clock mod 8 s, 0, tag).
  Real-time decay exp(-dt/0.18 s); valid only with tag in band and dt ≤ 0.5 s. Deficit only, drawn after ACES (display space).
- Other idea: mote twinkle (per-cell hash phase, 0.55–1.0); alone 2.2 % px >1/255 (1.3 % >4/255).
- NOFB-isolated read: 1.8 % / 1.1 % (>1, >4/255) @60 fps step; 1.3 % / 0.7 % @10 fps step. It shows at the moving edges of the
  flying layers (synthetic SRC=img is low-contrast), with no stepped shards at 10 fps.
- HEAD vs NEW: 3.9 % @60 fps, 4.7 % @10 fps; meanL 0.603→0.602. N vs N-1 matches HEAD-like animation (40.8 % @10 fps; the tunnel always moves).
- Zero-C frame 1 vs HEAD: 3.6 % (twinkle only). SEEDC magenta / warm / own-tag(-110.5, stale clock) / neighbour-band: frame 3 = 0.0 %.
- T0=600 + audio 1,1,1: meanL 0.602 (HEAD 0.603), NaN 0. Sliders p0–p3: 84/52/100/100 % px; dead-slider PASS.
- Timing (load 27, noisy): 256² paired median 1.20 (control 1.23) → ~1.0; 384² 1.46 (control 1.35) — noisy.
- Gates: precommit OK, naga-wasm OK, dead sliders PASS, extraBuffer PASS; rg textureLoad(dataTextureC = 1.
- Header: Upgraded already ended with 2026-12-07 (an earlier same-day upgrade), so it is unchanged. The JSON already had "temporal";
  the only JSON change is the description sentence.
- Open calls: the HEAD `exposure` let is now unused (it was only stored in A). It is left in place; no behaviour change.

## mirror-dimension — band (-112,-111], tag -111.5
- C read: seam persistence. Exact textureLoad(dataTextureC, coord, 0). A = STATE (held bevel shade, clock, 0, tag). exp(-dt/0.15 s),
  same validity rules. The deficit darkens the display ×(1 − 0.5·echo) after ACES: a fading fan shadow behind each turning seam.
- Other idea: eyepiece aperture (×1→0.55 over r 0.5–0.86); alone ≈11.5 % px (zero-C frame 1 vs HEAD).
- NOFB-isolated read: 22.6 % / 12.8 % @60 fps; 24.2 % / 14.5 % @10 fps. The fans are smooth at 10 fps, with no stepped copies.
- HEAD vs NEW: 32.1 % @60 fps, 35.5 % @10 fps; meanL 0.467→0.454.
- SEEDC magenta / warm / own-tag stale / neighbour-band: frame 3 = 0.0 %. T0=600 loud: meanL 0.650 (HEAD 0.667, the eyepiece), NaN 0.
- Sliders all ~100 % px; dead-slider PASS. Timing 256² 16 rounds: 1.11 (control 1.06); the 8-round runs at load 28 were unusable.
- Gates 4/4; rg = 1. JSON: one description sentence + "temporal".
- Open calls: ripples are constant-age in the stock harness, so the click-whirl trail was not exercised (the default rotation shows the read).
  The darkening deficit is a darkening by design (persistence of a dark seam); it is bounded at ×0.5.
