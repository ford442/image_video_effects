# NOTES — chunk 13, fork f3
All at 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. Diffs: px >1/255 (px >4/255).

## breathing-kaleidoscope (band (-229,-228], a = -228 - 0.99·fract(t/8)) — defaults 0.2,6,0.5,0.8
- HEAD vs NEW @ frame 40 / 4.0 s: 7.6 % (0.0 %), meanL 0.546 → 0.546.
- Read alone (NOFB vs FB):
  - defaults, 10 fps step: 7.6 % (0.0 %); 60 fps step (40 f, 0.66 s): 78.3 % (48.1 %), meanAbs 0.0175, meanL 0.620 → 0.637 — a broad gentle warming of the dense ray fan (69 wedges at the default Segments value) as the ribs streak.
  - Segments 0.3 (≈ 6 wedges): 10 fps 27.9 % (8.0 %); 60 fps 26.4 % (15.4 %), meanAbs 0.006 — visible gold streak beside each rib.
  - First tune (τ 0.1 s fixed) gave 79.6 % px >4/255, meanAbs 0.034 at 60 fps: replaced by the wedge-relative τ.
- Frame N vs N-1: HEAD 98.9 %, NEW 98.9 % (>4/255) — HEAD rotates + grain every frame.
- Zero C: frame 1 = HEAD (0.0 %); frame 2 3.3 % (>4/255) — the streak starting, no fade-in.
- Seeds at frame 3 (magenta, rib-gold, own-band stale -228.5, neighbour -229.5/-229.01): 0.0 %. Own-format fresh seed (-228.01): 0.0 % >1/255.
- T0=600, audio 1,1,1, pressed moving pointer: no NaN, meanL 0.588 = HEAD 0.588.
- Sliders (min→max, 20 f): 99.8 / 99.4 / 99.9 / 99.7 % px >1/255, no NaN; dead-slider audit PASS.
- Timing (load ~17, noisy): 1.06 at 256 (ctl 1.08), 1.10 at 384 (ctl 0.92).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.
- Open calls (HEAD): Segments maps mix(3, 14, param) over a 2–16 slider, so the default 6 gives ≈ 69 wedges (a fine aliased ray fan) and most of the range is far beyond the 14 the code intends; `time*rotationSpeed` jumps when the slider moves; film grain changes every frame.

## double-exposure-hdr (band (-230,-229], a = -229 - 0.99·fract(t/8)) — defaults 0.3,0.5,0.6,0.8
- HEAD vs NEW @ defaults, still pivot: 0.0 %, meanL 0.687 → 0.687. Frame N vs N-1: 0.0 % on HEAD and NEW.
- Read alone (NOFB), pivot path (0.3,0.3)→(0.7,0.7):
  - 60 fps step: 7.9 % (4.6 %), meanL 0.691 → 0.693 — a warm crescent behind the moving bright-disc overlap.
  - 10 fps step: 1.2 % (0.7 %); faster path (0.2,0.3)→(0.8,0.6): 1.6 % (0.8 %). Weak at 10 fps.
  - Pressed drag (pointer glow): 60 fps 24.7 % (17.2 %), meanL +0.008; 10 fps 2.5 % (0.7 %).
  - First tune (τ 0.15, gain 0.5) gave 3.1 % at 60 fps: raised to τ 0.2, (1−exp(−1.2d))·0.6.
- Zero C frames 1–2: 0.0 % vs HEAD.
- Seeds at frame 3 (magenta, warm, own-band stale -229.5, neighbour bands): 0.0 %. An own-format seed with a matching clock (-229.01) is accepted by design: 83 % px >4/255 at frame 5, 73 % at frame 8, 0.0 % >4/255 by frame 10 (1.0 s).
- T0=600, audio 1,1,1, pressed moving pointer: no NaN, meanL 0.709 vs HEAD 0.708.
- Sliders (min→max): 99.0 / 97.4 / 100.0 / 94.2 % px, no NaN; dead-slider audit PASS.
- Timing (load ~17, noisy): 1.06 at 256 (ctl 1.03), 0.91 at 384 (ctl 0.99).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.
- Open calls: the read is pointer-driven only (0 % with a still pivot at defaults) and weak at a 10 fps step; click-flash trails untestable (harness ripples have a fixed age).
