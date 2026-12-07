# NOTES — chunk 11, fork f6 (hybrid-spectral-sorting, gamma-ray-burst)
SRC=img, 256², JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. Diffs: px >1/255 (px >4/255).

## hybrid-spectral-sorting — band (-195,-194]
- C read, Idea 5 "peak-hold band caps": `textureLoad(dataTextureC, vec2(0, y), 0)` (row-uniform state, one texel per row).
  held = max(bandEnergy, prev − 0.08·dt) (linear real-time fall, like analyser peak markers; dt ≤ 0.5 s and tag in band,
  else 0). Deficit ×3 (≤ 0.5) drawn as a cap just inside the band gutter, spectral colour, after ACES, writeTexture only.
  First try with exp(−dt/0.35 s) gave 0 % (decay far faster than the fbm energy changes) → linear fall.
- Idea 6 "Hann-window bin profile": tint weight 1 − 0.4·cos(2π·bandPos) (average 1). Alone: 77.0 % (33.1 %), meanAbs 0.0073,
  meanL 0.508→0.508 — broad but gentle; please list.
- A packing: (held peak, 0, 0, −194 − 0.99·fract(t/8)); writeTexture unchanged ACES display RGBA; alpha/depth unchanged.
- HEAD vs NEW @40: 78.2 % (35.8 %), meanAbs 0.012, meanL 0.508→0.513. Frame 1: 22.7 % (= Hann alone; read adds 0 %).
- Read alone (NOFB): 10 fps 3.5 % (3.1 %); 60 fps 5.1 % (3.5 %). Lines under falling bands; looks like analyser peak caps.
- N vs N−1: HEAD 62.4 % (4.1 %), NEW 64.6 % (5.0 %).
- Seeds f3: magenta, warm, stale own-band → 0.0 %. Own tag with matching clock (-194.01) is accepted by design: 16.4 % px,
  falls at 0.08/s (prev clamped ≤ 1.3) — only a same-format stale state at a matching clock can do this.
- NEW twice with moving pressed pointer: 0.0 %. T0=600 loud: nan 0, meanL 0.587 (HEAD 0.577).
- Sliders min→max (px >4/255): 1.1 / 90.7 / 89.6 / 78.9 %. Sort Sensitivity is 1.1 % on HEAD too (identical) — open call.
- Timing (load 18–19, noisy): 256 1.19 (ctl 1.17), 384 1.11 (ctl 0.92).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass.

## gamma-ray-burst — band (-196,-195]
- C read, Idea 3 "GRB afterglow": `textureLoad(dataTextureC, coord, 0)` per texel. A.r = held burst emission,
  max(now, prev·exp(−dt/0.45 s)), tag + dt ≤ 0.5 s. Deficit ×2.5 (≤ 0.6) drawn after ACES in a colour that goes warm white →
  deep red as the remnant ages (deficit/held), × (1 − extinction), writeTexture only. First gain 0.9 / τ 0.35 was weak
  (0.1 % >4/255) → 2.5 / 0.45.
- Idea 4 "counter-jet de-boosting": wings × (1 − 0.4·sin(angle)) (screen-up lobe boosted; average 1). Alone (frame 1):
  15.8 % (3.0 %), meanAbs 0.0017.
- A packing: (held burst, dopplerBeaming, magneticSpiral, −195 − 0.99·fract(t/8)); was diagnostic (burst, doppler, spiral,
  alpha), read by nothing. writeTexture ACES display RGBA, alpha/depth unchanged.
- HEAD vs NEW @40: 38.0 % (9.6 %), meanAbs 0.0033, meanL 0.444→0.446.
- Read alone (NOFB): still pointer 10 fps 25.0 % (6.1 %), 60 fps 49.9 % (13.7 %) — the rotating spiral wings leave a short warm
  trail; moving pointer 60 fps 84.1 % (52.0 %), meanL 0.441→0.452; 10 fps 29.6 % (6.9 %). No stepped copies at 10 fps.
  Bass 0.9: 11.7 % (2.0 %).
- N vs N−1: HEAD 95.0 % (72.7 %), NEW 94.5 % (69.9 %).
- Seeds f3: magenta, warm, stale own-band → 0.0 %. Own tag with matching clock (A.r = 3) accepted by design: decays
  ~0.8/frame, still capped at frame 8 (~1 s to clear) — same-format stale state only.
- T0=600, sliders 1, audio 1,1,1, pressed moving pointer, ripple: nan 0, meanL 0.535 (HEAD 0.533).
- Sliders min→max (px >4/255): 57.8 / 98.8 / 26.4 / 99.3 %, nan 0.
- Timing (load 17–19, noisy): 256 1.45 (ctl 1.12), 1.23 (ctl 0.99), 1.27 (ctl 0.99); 384 1.19 (ctl 1.11), 1.22 (1.05), 1.34 (1.08).
  The per-texel load must run everywhere (the trail lives where burst is now ~0), so there is no cheap gate.
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass.

## Open calls
- gamma-ray-burst: extraBuffer[133..138] pointer spring is dead but deterministic (two HEAD moving-pointer runs 0.0 %) → not
  rescued. burstPhase/time*1.5 cycle unchanged.
- hybrid-spectral-sorting: Sort Sensitivity barely moves the picture (1.1 % px, same on HEAD).
