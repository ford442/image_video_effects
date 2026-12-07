# NOTES — chunk 11, fork f5 (voronoi, magnetic-rgb)
256², SRC=img, defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless noted. Diffs are px>1/255 (px>4/255).

## voronoi — band (-193,-192], tag -192.5
- C read, Idea 3 "ridge glint afterglow": same-texel `textureLoad(dataTextureC, coord, 0)`. Held = max(sparkle now,
  prev·exp(−dt/0.15 s)), valid only with the tag in band and 0 < dt ≤ 0.5 s (frame clock = time mod 8 s, carried in A.a).
  Deficit (held − now) drawn after ACES in warm white ×0.9, writeTexture only. The treble sparkle re-rolls every 1/9 s and
  used to blink off; now each glint cools.
- Idea 4 "triple-junction nodes": F3 tracked in the existing 3×3 loop (no fetch); node where F3 − F1 < 0.07, × Ridge Strength.
- A packing: (held glint, 0, 0, tag/clock). HEAD's A (display copy) was read by nothing. Alpha and depth unchanged.
- HEAD vs NEW @f40: 10.3% (4.9%), meanL 0.346→0.349. Nodes alone (NOFB vs HEAD): 1.2% (1.0%). Frame 1: 1.2% (nodes only).
- Read alone (NOFB vs FB): 10 fps step 9.6% (4.1%); 60 fps step 8.5% (3.7%). Visible at defaults because the harness treble
  is 0.1 (sparkle threshold 0.87). No stepped copies: glints are per-texel and short.
- Frame N vs N−1: HEAD 50.2% (18.6%), NEW 50.8% (19.4%) — HEAD animates (drift + sparkle); no smear, no strobe.
- SEEDC frame 3 vs unseeded: 1,0,1,1 / warm 1,0.9,0.7,1 / own band stale clock (−192.5, −192.9): all 0.0%.
- T0=600, params 1,1,1,1, audio 1,1,1, mouse down: no NaN, meanL 0.442 (HEAD) → 0.472. Loud treble fires many glints;
  their afterglow lifts the mean. Bounded (decays, deficit ≤ held ≤ sparkle). Defaults at T0=600 + loud: meanL 0.437, no NaN.
- Sliders (min→max, >4/255): 95.1 / 86.8 / 69.8 / 0.0%. Palette Shift is 0.0% on HEAD too (the harness plasmaBuffer palette
  is zero); dead-slider audit passes.
- Timing (paired median, NEW / control): 256 1.01 / 0.82, 384 1.12 / 1.14 (12 rounds, load ~24); earlier 256 1.09 / 1.01.
- Gates: precommit, naga-wasm, dead sliders, extrabuffer: pass.

## magnetic-rgb — band (-194,-193], tag -193.5
- C read, Idea 4 "remanent filing trail": same-texel `textureLoad(dataTextureC, coord, 0)`. Held = max(filing·mask now,
  prev·exp(−dt/0.25 s)), same validity test. Deficit drawn after ACES in the cold-iron colour ×0.4, writeTexture only.
- Idea 5 "painted pole ends": relative tint on the filing term only, by the sign of dot(bar, dir): warm (+0.16,−0.04,−0.12)
  off the N end, cool (−0.12,−0.02,+0.16) off the S end; fades in from 0.02 to 0.12 away from the cursor.
- A packing: (held filing intensity, 0, 0, tag/clock). HEAD's A was unread. Alpha (divergence) and depth unchanged.
- HEAD vs NEW @f40, still pointer: 8.5% (2.6%), meanL 0.510→0.511. Pole ends alone: 6.1% (1.7%). Frame 1: 6.5% (1.8%).
- Read alone, still pointer: 2.6% (0.8%) — the filings flow (`flow` noise) and leave a faint tail.
- Read alone, moving pointer (0.3,0.4 → 0.7,0.6): 10 fps step 12.1% (7.3%), meanL +0.004; 60 fps step 34.3% (22.9%),
  meanL 0.514→0.526. A smooth fading wake behind the field; no stepped copies seen.
- Frame N vs N−1 (still): HEAD 8.0% (3.2%), NEW 8.6% (3.3%).
- SEEDC frame 3: magenta, iron-coloured 0.55,0.6,0.7,1, own band stale clock: all 0.0%.
- T0=600, params 1,1,1,1, audio 1,1,1, pressed pointer sweeping: no NaN, meanL 0.537 (HEAD) → 0.560 (wake of a fast,
  strong field; bounded).
- Sliders (min→max, >4/255): 21.2 / 97.9 / 17.2 / 4.7%. Dead-slider audit passes.
- Timing (paired median, NEW / control, 12 rounds, load ~24): 256 1.16 / 0.99, 384 1.30 / 1.17. Noisy; net ~1.13–1.17.
  HEAD is cheap (3 texture taps), so the per-texel load is most of the cost; it cannot be gated (the trail lives where the
  magnet USED to be).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer: pass.
- JSON: magnetic-rgb had no "description" field; the one sentence was added as a new `description` key (additive).

## Open calls
- magnetic-rgb: `hasMouse` tests `u.zoom_config.y >= 0.0`, which is always true for an in-canvas pointer (the centre never
  falls back). Chaos uses raw `t * 10/15` (jumpy at slider changes is not an issue; it is not time*slider).
- voronoi: Palette Shift is inert in the harness (zero palette); `palIdx` uses `time * 0.03` (fine).
- Both reads need motion (pointer / treble sparkle) to show; voronoi's shows at defaults through the sparkle.
