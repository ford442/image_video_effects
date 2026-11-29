# NOTES — fork A (radial-rgb, anamorphic-flare)

SwiftShader only (thumbnail scene as source). No real-GPU visual QA. Params byte-exact; only `description`
changed in the two JSON files.

## radial-rgb
Kept verbatim: k1/k2/k3 Brown model, R/B k1 split, Cauchy lateral colour, anamorphic Y stretch, tangential
astigmatism taps, spectral tint, coma tails, audio, depth composite, vignettes/cat's-eye/edge mask, alpha,
held-pointer axis, 4 params. A packing: ACES display RGBA (unchanged, C not read).
- Idea 3 longitudinal (axial) colour fringing: `axial` delta from a 4-tap R/B disc added to the lens image.
  Radius min(dispersion*0.3, 0.006) uv; rides Dispersion. Alone moves 19.6% of pixels (>8/255: 9.4%).
  A zero-extra-sample variant (pushing the astigmatism side taps apart) was tried and rejected: outline/dot
  artefacts.
- Idea 4 back-element ghost (§12.2F): c + (c - uv)*1.35, highlight-thresholded, 4-tap rotated disc, fetched
  only inside the reflection cone, added after the vignettes. Alone moves 0.9% (0.66% >8/255): at defaults it
  is one soft green disc over the hills (the sun's ghost). With no bright source near the axis there is none.
- Rescue: uv was gid/res (texel corners → 2x2 average even at lens identity); now pixel centres. Alone moves
  15.9% at 768x448 (26.4% at 384x224, incl. 1.95% of alpha at the small size).
- Micro: the centre G sample now doubles as `baseColor` (same texel, one sample saved).
Measured: HEAD→new 24.6% pixels at 768x448 (29.6% at 384x224); meanL 0.3528 → 0.3545; meanA unchanged.
Sliders min→max move 54 / 57 / 95 / 62 % of pixels; audio 0/1, held pointer, t=17, no depth, all-max: NaN 0.
Timing vs HEAD (p25 / paired median): 1.12/1.13 (384, control 0.95/1.07), 1.20/1.23 (512, control 1.02/1.04).

## anamorphic-flare
Kept verbatim: pointer light, threshold gate, streak + blue line, per-channel extent, 2:1 ghosts, glare tail,
ray web, starburst, halo, audio gain, ACES on base+flare, alpha, 4 params. A packing: ACES display RGBA.
- Idea 4 front-element dirt: `lensDirt()` static jittered ovals lit by `dirtLight` (veil + streak row), gated by
  highlightGate, scaled by Intensity. Alone moves 3.6% (2.0% >8/255), max 0.24.
- Idea 5 cylinder-element striae: pointer streak becomes core + compact gaussian bundle of hairlines
  (period 0.014 uv, spread 0.034), fading to HEAD's profile when a period spans < ~2-4 px; blue line untouched.
  Alone moves 27.2% (11.6% >8/255), max 0.09.
- Dropped: scene-highlight streaks (cost 1.7-2.2x; see BRIEFS amendment).
- Rescue: same half-texel fix. HEAD at Intensity 0 vs ACES(source): mean error 0.0135, max 0.72; new 0.0 / 0.0.
Measured at 768x448: HEAD→new 49.1% pixels (rescue alone 27.8%), meanL 0.5498 → 0.5437, alpha unchanged (1.0,
opaque photo). Sliders min→max move 37 / 94 / 29 / 90 %; NaN 0 across sweep.
Timing vs HEAD (p25 / paired median): 0.97/1.00 (256), 1.02/0.98 (512).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 2 scanned / 0 new, extraBuffer audit PASS.

## Open calls
- radial-rgb: HEAD's radial terms are computed in raw uv (ellipses on 16:9). Not changed (default look).
- radial-rgb: at Dispersion near 1 the new fringe is a thick magenta/green outline; a ghost of a hard-edged
  bright source reads as a soft-edged rectangle.
- anamorphic-flare: HEAD's spiral ray web dominates the default (untouched). Dirt motes may read as droplets.
  Threshold still switches the pointer flare off once above the luma under the pointer (HEAD behaviour).
