# BRIEFS — chunk 13, fork f5 (halftone-reveal, hyb-hex-voronoi-distort)

## Frame graph
- **halftone-reveal**: single pass. A = ACES display RGBA (same as writeTexture; alpha = reveal/dot density mix 0.1..0.92);
  depth = source depth + reveal lift. Nothing reads A/C (grep: only its own JSON; not in multipassRegistry; no nextShader).
  No extraBuffer. HEAD static at defaults (N vs N-1 0.0%), deterministic (two moving-pointer runs 0.0%).
- **hyb-hex-voronoi-distort**: single pass. A = ACES display RGBA (alpha = src.a modulated by wall/crack); depth = src depth +
  crack lift. Nothing reads A/C (only its own JSON). No extraBuffer. Voronoi sites animate with time (N vs N-1 22.1% px >4/255),
  deterministic (0.0%).

## Idea cards
### halftone-reveal — Idea 5 "drying-ink wake" (C read)
- Subject: a loupe sweeping over a freshly printed halftone sheet; where it has just passed the screened ink is still wet and
  shows for a moment before it soaks back into the photo.
- Mechanism: A.r = reveal coverage as STATE (not colour). held = max(revealNow, prev·exp(−dt/τ)), τ ≈ 0.2 s, valid only with
  this file's A.a band (-233,-232] and 0 < dt ≤ 0.5 s (A.a = −232 − 0.99·fract(t/8) carries tag + clock). The halftone/photo
  blend uses held instead of the live mask; magnification and bite keep the live mask. Still pointer → held == live → HEAD.
- Read: per-texel `textureLoad(dataTextureC, coord, 0)`. A stores no colour → nothing can smear.
### halftone-reveal — Idea 6 "black-plate misregistration"
- Subject: press registration error: the K plate lands a fraction of a cell off the CMY plates, leaving coloured fringes on
  dark dots. Small constant offset of kGrid (≈0.12 cell); only under the glass. No new fetches.

### hyb-hex-voronoi-distort — Idea 5 "cooling crack embers" (C read)
- Subject: the F2−F1 crack seams glow orange (HEAD crackGlow) and drift as the Voronoi sites move; the rock behind a moving
  seam keeps glowing and cools to dull red.
- Mechanism: A.r = raw crack intensity (state), held = max(now, prev·exp(−dt/τ)), τ ≈ 0.18 s, same tag/clock validity in band
  (-234,-233]; deficit (held − now) drawn after ACES as dull-red ember × blend, gain ≈ 0.3. Shows at defaults because the sites
  animate. Per-texel `textureLoad(dataTextureC, coord, 0)`.
### hyb-hex-voronoi-distort — Idea 6 "hex grout line"
- Subject: the hex mosaic is tiled — the mortar band (HEAD only uses it to stop distortion) gets a faint recessed grout shade
  (≤ 8 % darker × blend). No new fetches.

## §12.1 / formula admission
`npm run -s upgrades:idea-usage`: none of these are SATURATED (wet-edge 12 is the nearest family; ours is a reveal-coverage hold,
not wet-edge). All four are domain-native (print press, cracking rock, tiled mosaic).
