# NOTES f6 — chunk 6: mouse-hyperbolic-navigator, impasto-swirl-bilateral

All renders at 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. Pixel figures are px > 4/255.

## mouse-hyperbolic-navigator (A.a band (-95,-94], tag -94.5)

**Idea 7 (THE READ): hyperbolic coasting.**
- The Möbius view point travels along the hyperbolic geodesic from last frame's point toward the pointer target. Each frame it closes 1 − exp(−dt/0.3 s) of the hyperbolic distance (atanh/tanh in the target-centred frame), in real time from a frame clock in A.z.
- The state is uniform, so A = (y.xy, clock, −94.5) at every texel, and every texel reads `textureLoad(dataTextureC, (0,0), 0)`.
- The glide runs on the disk-saturated point. The exact inverse of HEAD's saturation restores the raw point, then HEAD's bass nudge and saturation run unchanged, so a settled view is HEAD.
- Validity: tag in band, dt ∈ (0, 0.5] s, |prev| < 0.95. Otherwise the point starts at the target.
- No colour is reused. writeTexture (ACES display, alpha hDist/3·srcA) and depth are unchanged.

**Idea 8: tile vertex studs.** Brass studs sit where an angular mortar seam crosses a horocycle ring gutter. They form an ellipse 1.6× each gutter width, so they shrink toward the rim with the conformal mortar. They start at the first ring (the centre is where every seam meets, not a vertex). No extra fetch.

**Measurements**

| Check | Result |
|---|---|
| HEAD vs NEW at f40 | 1.1% px, all studs; meanL 0.379 → 0.382 |
| Read alone (NOFB) with a moving pointer (MPATH 0.3,0.4 → 0.75,0.6) | 68.6% at the 60 fps step, 60.5% at the 10 fps step (the whole tiling lags the pointer) |
| Read alone with a still pointer | 0.0% |
| Frame N vs N−1 | HEAD 5.0% → NEW 4.8% |
| Zero C (frame 1) | HEAD + studs only (1.1%) |
| Magenta seed, own-tag seed with a stale clock, f3 | 0.0% vs no seed |
| T0=600, loud audio 1,1,1, mouse down | no NaN, meanL 0.393 → 0.395 |
| Slider sweep, min → max | 69 / 63 / 52 / 100% px, no NaN |
| Timing (paired median, HEAD-copy control in brackets), load ~18 | 256²: 1.36 (1.20), 1.19 (1.23); 384²: 1.24 (1.25), 1.53 (0.87) |

The timing is noisy: NEW is within the control's spread. The added work is one uniform texel load plus a handful of scalar ops (log, tanh, two complex divides) and the stud ellipse. Needs a coordinator re-time.

## impasto-swirl-bilateral (A.a band (-96,-95], tag -95.5)

**Idea 3 (THE READ): slumping impasto relief.**
- Held relief D = max(dotNow, D_prev · exp(−dt/0.4 s)), in real time from a clock in A.g.
- dotNow is a feathered dot coverage × (0.3 + 0.7·Ink Density).
- Exact same-texel `textureLoad(dataTextureC, coord, 0)`.
- Only the slumping part smoothstep(0.05, 0.6, D − now) is drawn, as a trough that darkens the paint by up to 32%. It is applied before the vignette and hue shift, so it belongs to the paint.
- HEAD wrote no A. Now A = (D, clock, 0, −95.5), state only. writeTexture (display, no ACES, ink alpha) and depth are unchanged.
- A still dot screen is HEAD exactly.

**Idea 4: wet-ink stroke sheen.**
- The Sobel edge strokes glint on the flank facing the dot domes' upper-left light: smoothstep(0.6, 0.95, n·L) × 0.24 × Ink Density. No taps.
- **Rescue (own code):** HEAD's `edge` is |gx + gy| (a sum, not the gradient length), so dividing by it capped n·L near 0.41 and the sheen showed 0%. It now normalises the Sobel vector itself.

**Measurements**

| Check | Result |
|---|---|
| HEAD vs NEW at f40 | 10.1% px, meanL 0.314 → 0.320 |
| Sheen alone (NOFB vs HEAD) | 8.8% px on SRC=img, 23% on SRC=tex (meanL +0.006 / +0.015) |
| Read alone (NOFB) at the 60 fps step (t≈0.66, fast swirl) | 14.6% px, crescent troughs trailing the dots around the cursor |
| Read alone at the 10 fps step (t≈4, slow swirl phase) | 1.4% px |
| Frame N vs N−1 | HEAD 7.0% → NEW 7.3% (HEAD's swirl and hue drift move every frame) |
| Zero C | frame 1 = HEAD + sheen |
| Magenta seed, own-tag seed with a stale clock, f3 | 0.0% vs no seed |
| T0=600, loud audio, mouse down | no NaN, meanL 0.315 → 0.306 (the doubled twist makes more troughs; bounded) |
| Slider sweep, min → max | 66 / 94 / 71 / 87% px, no NaN |
| Timing (paired median, control in brackets) | 256²: 1.12 (1.08), earlier 1.49 (1.00); 384²: 1.05 (0.77), earlier 1.10 (1.36). Noisy, load ~18 |

## Gates

Both files pass precommit, naga-wasm, dead sliders and extraBuffer. `rg -c 'textureLoad\(dataTextureC'` is 1 for each.

## JSON

Each gets one appended description sentence plus `"temporal"`. Params are byte-exact.

## Open calls (HEAD behaviour, not fixed)

- **Navigator:**
  - double tone map (an inline ACES into `display`, then acesToneMap on writeTexture);
  - `uv = gid/resolution`, not pixel centres;
  - the ripples act in un-navigated disk space.
- **Impasto:**
  - `edge` = |gx + gy| favours diagonal gradients, so the edge strokes miss many horizontal and vertical edges;
  - the paper hash is seeded with uv·time;
  - the vignette condition `mousePos.x >= 0` is always true.
