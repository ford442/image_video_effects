# BRIEFS — f5 (chunk 12): origami-fold, fractal-noise-dissolve-nlm

## Frame graph
- origami-fold: single pass. A = ACES display RGBA (alpha = semantic fold alpha), written and never read (0 C refs).
  Depth out = depth·layerOrder. No other shader chains into/out of it (grep: only its own JSON; not in multipassRegistry).
  No extraBuffer. Crease follows the raw pointer (no spring). C = previous frame's A in the slot.
- fractal-noise-dissolve-nlm: single pass. A = ACES display RGBA (alpha = importance/edge), never read. Depth passthrough.
  Not chained, not in multipassRegistry, no extraBuffer. Dissolve noise scrolls with time (front jitters every frame).

## Idea cards
### origami-fold — band (-213,-212]
- Idea 5 "crease memory" (C read, per-texel `textureLoad(dataTextureC, coord, 0)`): paper keeps a score line where it was
  folded. A.r holds the crease mask (state, not colour); held = max(now, prev·exp(−dt/τ)), τ ≈ 0.35 s, accepted only with the
  band tag and dt ≤ 0.5 s. Only the deficit (held − now) is drawn after ACES on writeTexture: a faint valley-dark / mountain-light
  line where the crease just was. Still pointer → deficit 0 → identical to HEAD. Native: scored paper remembers its folds.
- A packing → (held crease, 0, 0, −212 − 0.99·fract(t/8)).
- §12.1: subject = folded sheet; temporal native = crease set/relaxation; no colour reuse → cannot smear; bounded (deficit ≤ 1·gain).

### fractal-noise-dissolve-nlm — band (-214,-213]
- Idea 4 "cooling char embers" (C read, per-texel): the burn edge (already flaring orange) leaves embers that cool. A.r holds burn
  heat (edge·(1−mask)), held = max(now, prev·exp(−dt/0.3 s)); deficit drawn after ACES, colour from orange to dull red with age
  (heat ratio), gain ≈ 0.35. The noise front moves every frame, so embers show even with a still pointer; the photo itself is
  never stored → cannot smear.
- Idea 5 "scorch halo": the surviving sheet browns just ahead of the front (paper scorches before it ignites): survivor side within
  ~1.5·edgeW of the front is multiplied toward a sepia tint, before ACES (relative darkening, bounded).
- A packing → (held heat, 0, 0, −213 − 0.99·fract(t/8)).
- Cost: HEAD runs ~1500 texture samples/px (NLM); one load is noise.

Formula admission: no SATURATED idea rows used (crease memory / ember afterglow / scorch are domain-native).
