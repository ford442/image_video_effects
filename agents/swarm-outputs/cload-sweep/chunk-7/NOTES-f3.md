# NOTES — chunk 7, fork f3

All renders SRC=img, 256², JSON defaults, mouse 0.5,0.5 up, unless noted. Load avg 20–26 during timing (noisy).

## luma-magnetism — defaults 0.5,0.3,0.5,0.5; band (-109,-108]
- C read: **remanent filings print** — `textureLoad(dataTextureC, coord, 0)` per texel; A = STATE (r held filings coverage,
  b clock mod 8 s, a −108.5). exp(-dt/0.35 s), dt ≤ 0.5 s, tag in band. Deficit (held − filament) drawn after ACES as a dark
  filings tint, gain 0.55. writeTexture keeps HEAD alpha + depth.
- Other idea: **needle grains** — field-aligned hash cells (5 px along B × 1.6 px across), filament × mix(0.4, 1, needle).
- HEAD vs NEW (20 frames): 4.7 % px >1/255, 1.1 % >4/255; meanL 0.428 → 0.428. Needle alone (at 0.55 floor, now 0.4): 4.1 % / 0.7 %.
- Read alone (NOFB vs fb), static mouse: 0.7 % / 0.1 % at both steps (Barkhausen twitch drift only) — weak at a still pointer,
  by design. Moving pointer MPATH (0.3,0.3)→(0.7,0.6): 60 fps step 18.4 % / 9.7 % (meanL 0.429→0.423); 10 fps step 4.0 % / 1.7 %.
  Looks like a grainy dark wake of filings behind the moving pole (lm-move60-cmp.png).
- Frame N vs N-1: NEW 1.7 % / 0.1 % vs HEAD 2.3 % / 0.1 % (no added flicker).
- Zero-C frame 1 = steady state (only the needle diff vs HEAD); SEEDC magenta, bright grey, and foreign negative-band
  (1,1,1,−109.5): frame 3 with vs without seed 0.0 %.
- T0=600, loud 1,1,1, held pointer moving: NEW meanL 0.452 vs HEAD 0.454, no NaN.
- Sliders 0→1: p1 25 %, p2 100 %, p3 9.3 % (3.6 % >4/255 — HEAD-weak, unchanged), p4 96.5 %. Dead-slider gate PASS.
- Timing (noisy box): 256² 0.92 (copy 0.82), 384² 1.01 (copy 0.90).

## cmyk-halftone-explosion — defaults 0.5,0,0.1,0.5; band (-110,-109]
- C read: **wet-ink doubling** — per-texel `textureLoad(dataTextureC, coord, 0)`; A = STATE (rgb held C/M/Y plate coverage,
  a = −109 − 0.99·fract(time/8): band + clock). Drying exp(-dt/0.1 s), dt ≤ 0.5 s. Deficit drawn after ACES as plate-colour
  multiply, gain 0.3·inkDarkness. K plate omitted (holds registration). writeTexture keeps HEAD alpha; depth unchanged.
- Other idea: **ink mottle** — value noise (~24 cells across) scales ink darkness 0.7·(0.84..1.14).
- HEAD vs NEW: 85.2 % / 68.6 % px, meanAbs 0.024, meanL 0.585 → 0.586 — all from mottle (read alone at a still pointer 0.0 %).
- Read alone, moving pointer (pointer.x rotates the whole screen, so every dot moves): 60 fps step 93 % / 88 %, meanL
  0.586 → 0.558; 10 fps 61 % / 40 %, meanL 0.586 → 0.580. FLAT-WINDOW NOTE: while the pointer moves, the whole frame shows a
  faint double impression (≈ −0.03 meanL at 60 fps); it vanishes ~0.3 s after the pointer stops. First version (τ 0.18, gain 0.5)
  was −0.06 — trimmed. Still pointer + still ripple: 0 %. RIPPLES in the harness use a constant age, so a moving shock could
  not be exercised with the stock switch.
- Frame N vs N-1: NEW 0.0 % (HEAD 0.0 %). Seeds (magenta, bright grey, foreign negative band): 0.0 % at frame 3.
- T0=600 loud + pressed moving pointer: NEW meanL 0.580 vs HEAD 0.586 (doubling while moving), no NaN.
- Sliders 0→1: p1 90 %, p2 0.0 % (Angle Offset 0 and 1 = rotation by π, same symmetric screen — HEAD behaviour, open call),
  p3 93 %, p4 94 %. Dead-slider gate PASS.
- Timing (noisy, control off): 256² 1.28 (copy 1.14), 384² 1.65 (copy 1.51 — unusable). Needs coordinator re-time.

## Gates
rg `textureLoad(dataTextureC` 1/1 each; precommit PASS; naga-wasm PASS; dead sliders PASS; extraBuffer PASS.
Open calls (not fixed): cmyk Angle Offset endpoints coincide (π period); luma Filament Density weak (3.6 % >4/255) on HEAD too.
