# NOTES — chunk 9, fork f6

Harness: stock `agents/mr_render.mjs`, `SRC=img`, defaults from `chunk9-defs.txt`, mouse 0.5,0.5, audio 0.3,0.2,0.1.
"Moving pointer" = `MPATH='[[0.3,0.4,0],[0.7,0.6,0]]'`. 60 fps step = 40 frames / 0.66 s; 10 fps step = 40 frames / 4.0 s.
"Read alone" = NEW vs NEW with `NOFB=1` (C stays zero → invalid → snap), same inputs.
Both HEADs are deterministic (two moving-pointer renders: 0.0 %), so their dead extraBuffer springs are open calls, not rescues.

## split-dimension (band (-155,-154])
- C read (1×, per texel): **dimensional hysteresis** (held side, τ 0.25 s) + **slip-tear lip** (held seam speed from the
  packed last-frame pointer, τ 0.2 s). A = (heldSide, packed pointer, heldSpeed, −154 − 0.99·fract(t/8)).
- Defaults (still pointer) vs HEAD: 0.0 %. Frame 1 vs HEAD: 0.0 %. N vs N−1: 14.3 % = HEAD's 14.3 % (glitch noise).
- Read alone, moving: 60 fps 46.6 % / 40.0 % px (>1/255 / >4/255), meanL 0.539→0.556; 10 fps slow 12.1 % / 6.6 %;
  10 fps fast (0.05→0.95) 26.9 % / 17.1 %.
  - hysteresis alone: 60 fps 39.9 % / 35.7 % (meanAbs 0.028); 10 fps 9.5 % / 6.2 %.
  - slip-tear lip alone: 60 fps 13.6 % / 8.5 % (meanAbs 0.003); 10 fps 5.6 % / 0.4 %.
- Look: a washed band of the old (negative) dimension trails the moving seam and fades; a fast 10 fps drag shows it as soft
  stepped strips (one per frame) — open call.
- Seeds 1,0,1,1 / 0.9,0.5,0.2,1 / own tag −154.5 (stale clock) / neighbour −155.5: 0.0 % at frame 3.
- T0=600 + loud (1,1,1) + pressed moving pointer: nan 0, meanL 0.544 (HEAD 0.543).
- Sliders min→max: 67.5 / 59.4 / 59.8 / 100 % px. Gates 4/4; rg count 1.
- Timing (load 15–19, noisy): 256² 1.31 (ctl 0.98), 1.38 (1.11), 1.28 (0.94); 384² 1.12 (0.90). HEAD is a cheap shader
  (4 samples); the cost is the one per-texel load. Please re-time on a quiet box.

## moire-interference (band (-156,-155])
- C read (1×, per texel): **fringe afterimage** — held null depth `1 − beat` (τ 0.25 s), deficit lifts toward a pale
  complement after ACES, gain 0.2. A = (heldNull, clock, 0, −155.5).
- Other idea: **white-light chromatic fringes** — beat per channel at freq ×(0.95, 1, 1.05) in the contrast term.
- Defaults vs HEAD: 0.0 % (at mouse 0.5,0.5 the two emitters coincide, so beat ≡ 1 and neither idea shows). Frame 1 vs HEAD 0.0 %.
- Read alone, moving: 60 fps 74.5 % / 53.1 %, meanAbs 0.022, meanL 0.479→0.499; 10 fps 45.7 % / 23.6 %, meanAbs 0.007.
  First version (gain 0.35, τ 0.35) washed the frame (meanAbs 0.042, +0.038 meanL); trimmed.
- HEAD vs NEW moving (both ideas): 60 fps 97.2 % / 74.9 %; chromatic fringes alone ≈ the gap.
- N vs N−1 = HEAD (69.1 %, HEAD's carrier animation).
- Seeds: all four 0.0 % at frame 3. T0=600 + loud: nan 0, meanL 0.479 (HEAD 0.471).
- Sliders: 97.2 / 94.1 / 60.9 / 81.2 % px. Gates 4/4; rg count 1.
- Timing (noisy): 256² 1.10 (ctl 0.97); 384² 1.13 (ctl 1.08).

## Open calls (not fixed)
- Both: the extraBuffer[133..] spring is dead (engine zeroes it every frame) — the "spring-weighted seam" / "sprung pointer"
  in the JSON descriptions never engages. Deterministic, so not a rescue.
- moire-interference: the afterimage is a flat-window, frame-wide pale lift while the pointer moves (every fringe moves);
  meanAbs 0.022 at 60 fps, gone ~0.5 s after the pointer stops.
- split-dimension: fast drags at a 10 fps step show the trailing sliver as stepped strips.
- moire-interference: at the default pointer (0.5,0.5) the second emitter sits on the first, so the moiré itself is flat.
