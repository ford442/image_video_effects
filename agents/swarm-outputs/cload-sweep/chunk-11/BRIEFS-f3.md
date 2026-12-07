# BRIEFS — chunk 11, fork f3 (cross-stitch, halftone)

## Frame graph
- **cross-stitch** (interactive-mouse, single pass): HEAD writes ACES display RGBA to writeTexture and an identical copy to
  dataTextureA; nothing reads A/C. Alpha = thread coverage (0.15 on bare cloth). Depth = mask × threadDensity (thread height),
  .a = alpha. Not in multipassRegistry; no nextShader chain (grep: only tags). Pointer "unravel": inside Effect Radius the grid UV
  is jittered by a per-frame hash × influence.
- **halftone** (retro-glitch, single pass): writeTexture = ACES display RGBA, A = same copy, never read. Alpha = ink coverage
  mix + focus + srcA. Depth = pass-through of readDepthTexture. Not chained.

## Idea Cards
### cross-stitch — Idea 6 "unravel wake (re-stitching lag)" [C read]
- Subject: the pointer pulls threads loose; a real stitcher cannot re-stitch instantly, so cloth the pointer just left stays
  loose for a moment and then is re-stitched.
- Mechanism: A becomes STATE: r = held unravel influence = max(now, prev·exp(−dt/τ)), τ 0.3 s; g/b 0; a = tag+clock in band
  (-189,-188] (a = −188 − 0.99·fract(t/8)). History accepted only with the tag in band and 0 < dt ≤ 0.5 s. The held influence
  (not colour) drives HEAD's existing grid jitter, so no colour is reused → a still photo/pointer is byte-identical to HEAD.
- Revised after timing (per-texel load 1.32–1.34x on clean control): single-texel `textureLoad(dataTextureC, (0,0), 0)`
  holding a lagging re-stitch needle position (τ 0.6 s); the wake is a capsule from pointer to needle, tapered exp(−2t).
- §12.1: native (subject's own motion), visible only with pointer motion; no SATURATED formula.

### halftone — Idea 5 "wet-ink ghosting" [C read]
- Subject: offset press — the blanket still carries wet ink from the last impression; when the screen re-lays (pointer focus
  lens rescales dots, bass rotates the screen) the old dots print a faint fading phantom (press ghosting / set-off).
- Mechanism: A = STATE: r = held ink coverage (1 − luminance of the inked sheet before grain) = max(now, prev·exp(−dt/τ)),
  τ 0.2 s; a = tag+clock in band (-190,-189]. Only the deficit (held − now) is drawn, after ACES, as a darkening toward ink
  (gain ≤ 0.35), writeTexture only. HEAD alpha kept.
- Read: per-texel `textureLoad(dataTextureC, coord, 0)`.

### halftone — Idea 6 "plate hickeys"
- Subject: dust on the plate prints a solid ink spot inside a clean white doughnut ring — the classic offset-press defect.
- Sparse hash grid (≈2 % of ~22-row cells), fixed on the plate (screen space). Footprint target < 1 % px.

## Formula admission
`npm run -s upgrades:idea-usage`: none of these use a SATURATED family (no fresnel/cauchy/flare-ghosts/spring/ripple-front).
Domain-native (embroidery / offset printing).
