# NOTES f7 — chunk 5: astral-kaleidoscope-julia, luma-slice-interactive

All renders 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. % = px > 4/255.
Measurement script: `<S>/c5f7/m.sh` (HEAD vs NEW @40, N vs N−1, frame 1, NOFB-isolated read at the 60 fps step (40 fr, tEnd 0.66)
and the 10 fps step (40 fr, tEnd 4.0), SEEDC magenta at frame 3 vs no seed, T0=600 loud).

## astral-kaleidoscope-julia (band (-77,-76], tag -76.5)
- **Idea 5 — filament afterglow (THE READ).** Same-texel `textureLoad(dataTextureC, coord, 0)`. A = (held glow G, clock = time mod 8 s,
  0, -76.5): state, not colour (HEAD's A was raw colour with no reader). glowNow = skim on a miss, 0.6+0.4·spec on a hit.
  G = max(now, G_prev·exp(−dt/0.25 s)), real time; dt ≤ 0.5 s and tag validity, else G = now. Deficit smoothstep(0.02,0.35,G−now)
  added in display space after ACES in the filament hue ×0.6, writeTexture only. Alpha keeps HEAD's formula (from the trail-free display).
- **Idea 6 — reflection-order dimming.** Wedge index before the fold → reflection order n = min(k, segments−k); col ×
  (0.955, 0.975, 0.96)^n (mirror reflectance R^n with a faint green cast). No fetch.
- First version: 0.6 % read @60 fps and mirror loss 0.91/0.94/0.92 darkened T600 0.351→0.303 → τ 0.12→0.25 s, lower threshold,
  gain 0.45→0.6, softer loss.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 76.3 %, meanL 0.333 → 0.311 (mostly Idea 6, whole-frame sector dimming) |
| N vs N−1 | HEAD 97.9 % → NEW 97.3 % (mirrors rotate every frame anyway) |
| Read isolated @60 / @10 fps | 1.7 % (meanL 0.284→0.287) / 1.0 % |
| Frame 1 (zero C) | read adds nothing (difference = Idea 6) |
| SEEDC magenta @3 vs no seed | 0.0 % |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.351 → 0.328 |
| Slider sweep (each param 0/1, 128², loud) | no NaN; Segments 0→1 meanL 0.352→0.282 (more wedges = more reflections) |
| Timing paired median NEW (copy) | 256: 1.23 (1.42); 384: 0.89 (0.99) — box loaded by 10 forks, noisy |
| Gates | precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS |

## luma-slice-interactive (band (-78,-77], tag -77.5)
- **Idea 7 — leak fogging (THE READ).** Same-texel read. A = (held leak exposure F, clock, 0, -77.5); HEAD's A was a copy of
  writeTexture, C never read. F = max(leak, F_prev·exp(−dt/0.5 s)), real time, tag + dt validity. Deficit smoothstep(0.02,0.3,F−leak)
  adds a warm fog (0.42,0.24,0.08) after ACES, writeTexture only. writeTexture alpha (slice coverage) and depth unchanged.
- **Idea 8 — torn paper fibre edge.** Top band of each strip, width min(1.5 px, strip/6), hashed fibre breaks (40 % of columns),
  mixed toward paper white ×0.6, scaled by intensity. First version (1.8 px, 65 % of columns) covered most of the 2.4-px-tall
  default strips (41 % px, meanL +0.06) → narrowed.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 5.3 %, meanL 0.493 → 0.501 (Idea 8) |
| N vs N−1 | HEAD 12.6 % → NEW 11.9 % |
| Read isolated @60 / @10 fps, still pointer | 0.7 % / 0.0 % (weak at defaults: seams stay on fixed rows; leak only moves with shear) |
| Read isolated, pointer sweeping y 0.1→0.9 | 7.8 % @60 fps (meanL 0.500→0.508) / 2.3 % @10 fps |
| SEEDC magenta @3 vs no seed | 0.0 % |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.494 → 0.503 |
| Slider sweep | no NaN, all params move the picture (RGB Shift 0→1 meanL 0.501→0.517) |
| Timing paired median NEW (copy) | 256: 1.43 (1.29); 384: 1.20 (1.11) → ≈1.11 / 1.08 vs control; noisy box, needs re-time |
| Gates | precommit ✅, naga-wasm ✅, dead sliders PASS, extrabuffer PASS |

## JSON
One description sentence each + `"temporal"` in features. Params byte-exact.

## Open calls (not fixed)
- luma-slice: the read is weak with a still pointer (0.7 %); visible when the pointer moves or the strips shear.
- luma-slice: `uv = gid / resolution` (not pixel centres) — HEAD.
- kaleidoscope: `mousePos` only acts with the button down (HEAD); Spiral/Aberration sliders barely move meanL (HEAD).
- Both holds are real-time; no per-frame decay added.
