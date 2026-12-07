# BRIEFS — chunk 12, fork f8 (zipper-reveal, quantum-cursor)

## Frame graph
- **zipper-reveal** (visual-effects, img). A = ACES display RGBA (= writeTexture), read by nothing (C never read).
  Alpha = tooth visibility + edge confidence + depth·0.3 (clamped 0.1..1). Depth out = depth + tooth/stitch lift (0 = near).
  Single pass; `grep` finds only its own JSON (no multipassRegistry entry, no nextShader chain). No extraBuffer.
- **quantum-cursor** (interactive-mouse, img). A = ACES display RGBA (= writeTexture), read by nothing. Alpha = field
  strength + luma·0.3. Depth = pass-through. Single pass, no chain, no extraBuffer (HEAD comment: the old spring was removed).

## Idea Cards
### zipper-reveal — Idea 3 "pull-tab pendulum swing" (C read)
- Subject: a zipper's pull tab hangs from the slider on a pivot and swings when the slider is jerked, then settles under
  gravity. HEAD draws only the slider body (`puller`).
- Read: single texels `textureLoad(dataTextureC, (0,0))` = (previous pointer xy, previous pointer velocity xy) and
  `(1,0)` = (tab angle θ, angular velocity ω, clock, tag in band (-219,-218]). Uniform state → every thread integrates the
  same values (deterministic, nearly free). Pendulum: θ'' = −ω0² sinθ − 2ζω0 θ' − a_x/L cosθ (a = pointer acceleration
  in the zipper's rotated frame), ω0 ≈ 11 rad/s, ζ ≈ 0.18, 2 semi-implicit substeps (stable at a 0.1 s step), |θ| ≤ 1.2.
  Valid only with tag in band and 0 < dt ≤ 0.5 s; otherwise θ = ω = 0 (tab hangs straight: no fade-in, no latch).
- Drawn: a capsule tab hanging from the slider in HEAD's puller metal, rotated by θ. At rest it hangs straight down.
- Not a spring overlay (the SATURATED `spring` row): it is gravity + pivot, driven by acceleration, not a cursor follower.
- §12.1: native (zipper hardware), visible while the pointer moves (swing) and at rest (hanging tab, small), bounded.

### quantum-cursor — Idea 3 "lagging re-collapse wake" (C read)
- Subject: the mosaic field is the "unobserved / superposed" region; when the cursor leaves, the region should collapse back
  to the classical photo over a short time, not instantly.
- Read: per-texel `textureLoad(dataTextureC, coord)`; A.r = held field strength = max(mask, prev·exp(−dt/0.2 s)), valid only
  with tag in band (-220,-219] and dt ≤ 0.5 s. The held value replaces `mask` in the photo↔mosaic mix only; the mosaic is
  re-computed from the CURRENT photo, so no colour is reused (nothing can smear).
### quantum-cursor — Idea 4 "tunnelling blocks"
- A few mosaic blocks just outside the field boundary are also in superposition, with probability falling off
  exponentially past the barrier (p = 0.35·exp(−(d − r)/0.06), stable per-block hash, block-centre distance d).
  They feed the held mask, so a tunnelled block that drops out also re-collapses gently.

## A packing (new)
- zipper-reveal: every texel keeps ACES display RGBA except (0,0) = (prev mouse xy, prev vel xy) and
  (1,0) = (θ, ω, clock, −218 − 0.99·fract(t/8)). writeTexture unchanged in meaning.
- quantum-cursor: (held field, 0, 0, −219 − 0.99·fract(t/8)) — state only. writeTexture unchanged in meaning.
