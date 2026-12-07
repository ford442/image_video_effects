# BRIEFS — chunk 12, fork f6 (spec-blue-noise-stipple, plastic-bricks)

## Frame graph
- spec-blue-noise-stipple: single pass. A = writeTexture = ACES display RGBA (alpha = dot coverage·0.75 + pointer + src·0.1 + 0.08).
  Depth = pass-through of readDepthTexture. No extraBuffer. Not in multipassRegistry / no nextShader chain (grep: only a doc
  mention in retro-phosphor-stipple.json). C = previous frame's A in this slot; HEAD never reads it.
- plastic-bricks: single pass. A = writeTexture = ACES display RGBA (alpha = plasticAlpha·gloss·depth). Depth = relief mix.
  No extraBuffer. Not chained. HEAD never reads C.

## spec-blue-noise-stipple — Idea Cards
### Idea 5: wet-ink bleed (C read) — band (-215,-214]
- What: stipple ink is wet. Where a dot has just lifted (blue-noise jitter drifts each dot; at its fract wrap the dot jumps across the
  cell; held-pointer sharpening and click splatter retract), the paper keeps a faint ink stain that dries off in ~0.2 s.
- How: per-texel `textureLoad(dataTextureC, gid, 0)`; A.r = held coverage = max(now, prev·exp(-dt/τ)), τ 0.2 s, valid only when
  A.a is in band and 0 < dt ≤ 0.5 s (clock in A.g = time mod 8). Only the deficit (held − now) is drawn, after ACES, as a mix
  toward the cell's ink colour (display space) at gain 0.3. C colour is never reused → a still photo cannot smear.
- §12.1: native (wet media), subject quantity held (coverage), real-time decay, bounded (gain 0.3 < 1, deficit ≤ 1).
### Idea 6: coffee-ring rim (wet-edge)
- What: drying ink migrates to the dot edge, so each dot's rim reads darker than its centre.
- How: a band just inside dist ≈ dotSize darkens the primary dot by up to 18 %. No fetches.
- Ledger: wet-edge (C) 12 uses — not saturated.

## plastic-bricks — Idea Cards
### Idea 5: re-assembly lag (C read) — band (-216,-215]
- What: the pointer knocks bricks loose (HEAD's `deconstruct`); when it moves on, the bricks click back into place with a lag
  rather than instantly, leaving a fading trail of loosened bricks behind the hand.
- How: per-texel `textureLoad(dataTextureC, coord, 0)`; A.r = held deconstruct = max(now, prev·exp(-dt/0.3 s)), same band/clock
  validity. The held value replaces `deconstruct` for darkening and depth — state only, never colour.
### Idea 6: stud cast shadow (soft-shadow)
- What: each stud throws a short soft shadow on the brick top, away from the key light (lightDir (0.3, 0.7) in cell space).
- How: disc at the stud offset by −lightDir·shadowLen, outside the stud mask, body only; darken ≤ 15 %.
- Ledger: soft-shadow (G) 9 uses — not saturated.
