# NOTES — chunk 8, fork f4 (scan-slice, steampunk-gear-lens)

All numbers SwiftShader 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated.
"Read alone" = NOFB=1 (C stays zero) vs normal feedback, same inputs. 60 fps step = 40 frames tEnd 0.66; 10 fps step = 40 frames tEnd 4.0.

## scan-slice (band (-131,-130], tag -130.5) — rg 1
- C read, Idea 3 **scan-lamp wake**: per-texel `textureLoad(dataTextureC, coord, 0)`. A = (held lamp line, clock = time mod 8 s,
  0, -130.5). held = max(edge, C.r·exp(−dt/0.4 s)), valid only for tag in band and dt ≤ 0.5 s. Deficit (held − edge) drawn after ACES
  as cyan (0.4,0.7,1.0)·(0.36 + treble·0.08), display only. HEAD's alpha and depth unchanged.
  - First version held the slit coverage (maxBand): 0.0 % at defaults (the slice bank drifts slower than the decay). Holding the
    lamp line (HEAD's `edge` = maxBand⁸, steep) fixed it.
- Idea 4 **line-sensor fixed-pattern streaks**: per-row gain 1 ± 0.07 inside the slice only (fixed hash, no time).
- Rescues: none.
- Diff vs HEAD (defaults, 10 fps step): 20.9 % / 3.9 % px (>1/255 / >4/255), meanAbs 0.0022, meanL 0.442 → 0.442 — all of it the
  streaks (streaks alone: 20.9 % / 3.9 %).
- Read alone, defaults: 60 fps 1.6 % / 0.8 %; 10 fps 6.2 % / 1.2 %. Pointer sweep 0.2→0.8: 60 fps 71.1 % / 69.5 %, meanL
  0.445 → 0.522 (a fast sweep leaves a cyan lamp wash over the swept band for ~0.4 s); 10 fps 24.6 % / 18.8 %.
- Frame N vs N−1: NEW 20.0 % / 7.6 % vs HEAD 16.8 % / 7.6 %.
- Zero-C: frame 1 vs HEAD = the streaks only (20.5 % / 3.8 %). SEEDC 1,0,1,1 / 0.8,0.4,0.1,1 / own tag with stale clock (3.0, 3.9):
  NEW frame 3 with vs without seed 0.0 %.
- T0=600, loud audio, pressed sweeping pointer, 60 frames: meanL 0.538 vs HEAD 0.493 (the wake under constant motion), no NaN.
- Timing (noisy, load ~21): 256² 0.82 (copy control 0.94); 384² 1.10 (control 1.10).
- Gates: precommit exit 0, naga-wasm valid, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.

## steampunk-gear-lens (band (-132,-131], tag -131.5) — rg 1
- C read, Idea 3 **tooth persistence blur**: per-texel `textureLoad(dataTextureC, coord, 0)`. A = (held brass rim luminance,
  clock, 0, -131.5). brassNow = rim·(0.35 + toothLight·0.5) + rimFlare·0.4; held = max(now, C.r·exp(−dt/0.12 s)), same validity.
  Deficit drawn after ACES in brass (0.85,0.58,0.26)·0.5, display only.
- Idea 4 **loupe lateral colour**: inside the gear only, R and B re-sampled at the rotated barrel position ×(1 ∓ 0.03 rho²), G keeps
  HEAD's sample (relative split; zero at the optical centre).
- Rescues: none.
- Diff vs HEAD at defaults (Speed 0.5 = no spin, still pointer): 2.7 % / 0.4 % px, meanL 0.521 → 0.521 — lateral colour only;
  the read adds 0 % on a still gear (HEAD and NEW frame N vs N−1 both 0.0 %).
- Read alone: drag 0.3,0.4→0.7,0.6: 60 fps 53.8 % / 39.3 %, meanL 0.503 → 0.531 (brass streaks behind the teeth); 10 fps 11.0 % /
  6.8 %. Spin (Speed 0.9): 60 fps 24.4 % / 23.8 % (teeth smear into a ring); 10 fps 19.4 % / 17.6 % — one faint ghost tooth copy
  per step at 10 fps (exp(−0.1/0.12) = 0.43 × gain 0.5). Gain trimmed 0.6 → 0.5 after viewing.
- Zero-C: frame 1 vs HEAD = lateral colour only (2.8 % / 0.3 %). SEEDC 1,0,1,1 / 0.8,0.4,0.1,1 / own tag stale clock / neighbour
  band (-130.5): 0.0 % at frame 3 (Speed 0.9).
- T0=600, loud, pressed sweeping pointer + click, Speed 0.9: meanL 0.501 vs HEAD 0.491, no NaN.
- Timing (noisy, load ~20; control 0.99–1.40): 256² 1.40 / 1.31 / 1.60, 384² 1.31 / 1.00 / 1.29. Unusable — please re-time. If it
  is really > 1.3, the cheap trim is the lateral colour (2 extra samples inside the lens).
- Gates: precommit exit 0, naga-wasm valid, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.

## JSON
Each: one appended description sentence + `"temporal"` in features. Params byte-exact.

## Open calls (not fixed)
- Both: the spring state lives in extraBuffer[133..138], which the engine zeroes every frame (§3b), so the "spring-tracking" never
  engages (center = raw mouse each frame).
- steampunk-gear-lens: relief depth adds to source depth (rises toward "far" under depth 0 = near) — inverted-depth open call.
- steampunk-gear-lens: Speed 0.5 (default) means no rotation; the read shows only on spin/drag/click.
- scan-slice: a fast pointer sweep leaves a broad cyan wash (meanL +0.08) for ~0.4 s.
