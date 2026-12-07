# NOTES — chunk 11, fork f10 (x-ray-reveal, rain)
256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless noted. Diffs px>1/255 (px>4/255).

## x-ray-reveal — band (-203,-202], tag -202 − 0.99·fract(t/8)
- C read: Idea 6 "image-intensifier lag" — per-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held field exposure
  = max(mask, prev·exp(−dt/0.2 s)), valid only in band and dt ≤ 0.5 s. Deficit (held − mask)·0.7 mixes the current
  (recomputed) plate in — state, never C colour, so a still photo cannot smear.
- Idea 7 "recursive-filter mottle settling" (same read): A.g = field dwell (s), reset by |mask − prevMask| (A.b);
  mottle × mix(1, 0.35, smoothstep(0, 0.6, dwell)).
- A packing: (heldField, dwell, rawMask, tag/clock). writeTexture unchanged (ACES display RGBA, reveal-mask alpha). Depth unchanged.
- Rescues: none (HEAD deterministic, no extraBuffer).
- HEAD vs NEW at defaults (still lens): 11.3% (0.4%), meanAbs 0.0009, meanL 0.362→0.362 — all mottle settling.
- Moving lens (MPATH 0.25,0.3→0.75,0.7): read alone 60 fps step 39.4% (26.7%), meanL 0.388→0.395, smooth fading plate
  behind the field (no stepped copies); 10 fps step 12.7% (2.1%).
- N vs N−1: HEAD 16.4% (5.9%) mottle flicker → NEW 9.0% (0.1%) (filtered mottle, intended).
- Frame 1 = HEAD (0.0%). SEEDC magenta f3 0.0%; own-band stale-clock seed f3 0.0%.
- T0=600 + audio 1,1,1 + pressed moving pointer + ripple: nan 0, meanL 0.395 (HEAD 0.395).
- Sliders min→max: 96.0 / 20.8 / 23.5 / 23.1% px>4/255, nan 0. Gates 4/4.
- Timing (load 22–25, noisy): 1.16 (ctl 0.94) and 1.30 (ctl 1.22) at 256; 1.28 (ctl 1.18) and 1.10 (ctl 0.99) at 384.

## rain — band (-204,-203], tag -203 − 0.99·fract(t/8)
- C read: Idea 4 "drying wet track" — same-texel `textureLoad(dataTextureC, coord, 0)`, fetched only along wet drops
  (this cell's drop, or the track of the drop in the cell below). A.r = held film coverage = max(wetNow, prev·exp(−dt/0.35 s));
  film is 6× the streak width. Deficit drawn after ACES on writeTexture: darker (×(1−0.3w)), slightly richer (sat +0.5w),
  w scaled by Wetness. Gate check: gated vs ungated output 0.1% px>4/255.
- Idea 5 "beaded drop head": round bead at the head of each drawn streak; dark core + tinted rim glint. Alone (frame 1,
  zero C): 0.7% (0.6%) — tiny at 256² (cells ~7 px); larger in the app.
- A packing: (heldWet, 0, 0, tag/clock). HEAD's A diagnostics (unread) dropped. writeTexture alpha/depth unchanged.
- Rescues: none (HEAD deterministic, no extraBuffer).
- HEAD vs NEW @40: 6.0% (2.8%), meanL 0.489→0.489. Read alone: 10 fps 5.4% (2.3%), 60 fps 5.1% (2.3%) — continuous faint
  dark trails above the streaks at both steps (crop checked).
- N vs N−1: HEAD 3.1% (1.9%), NEW 6.4% (2.8%) (tracks move with the rain). Frame 1: bead only.
- SEEDC magenta f3 0.0%; own-band stale-clock seed 0.0%; own-band VALID seed (1,0,0,−203.004) decays: f3 9.1% → f8 0.0% >4/255.
- T0=600 loud: nan 0, meanL 0.522 (HEAD 0.522).
- Sliders: 7.4 / 8.2 / 8.8 / 5.3% px>4/255, nan 0. Gates 4/4.
- Timing (load 17–25, noisy): ungated fetch was 1.40 (ctl 1.02) at 256 — the history fetch is the whole cost
  (no-load variant 1.01). After the drop-gated fetch: 1.24 / 1.20 (ctl 0.97) at 256, 1.35 (ctl 1.06) at 384. Borderline; re-time.

## Open calls
- rain: HEAD is a very cheap pass (8 ms); even the gated fetch sits near 1.3x — re-time on a quiet box.
- x-ray-reveal: mottle settling moves 11% px at defaults but only 0.4% >4/255 (gentle by construction).
- rain: drop head chromatic channels use three full src.rgb copies on HEAD (unchanged).
