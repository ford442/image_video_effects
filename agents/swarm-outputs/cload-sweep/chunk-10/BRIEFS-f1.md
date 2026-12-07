# BRIEFS — fork f1, chunk 10 (foil-impression, engraving-stipple-blue-noise)

## Frame graphs (HEAD, origin/main 51cabea)
- **foil-impression**: single compute pass. A = ACES display RGBA (same as writeTexture), never read (C unused). writeTexture alpha =
  source alpha; depth = pass-through source depth. Not in multipassRegistry, not in any nextShader chain.
- **engraving-stipple-blue-noise**: single pass. A = ACES display RGBA (copy of writeTexture), never read. Alpha = ink coverage;
  depth = mark depth. No chain.

## Idea cards
### foil-impression (band (-165,-164], tag -164.5)
- **C read — Idea 5 "die impression memory"**: hot-foil stamping leaves the impression in the board after the die lifts; the
  embossed relief and revealed colour relax back over ~0.45 s. Per texel, hold `max(press, prev·exp(-dt/0.45 s))` (state, not
  colour) in A.r, clock in A.g, tag in A.a; the deficit (held − now) is added to the press used for the relief normal and the
  albedo reveal, so the image stays embossed where the die just passed. Still pointer → held == now → 0 change.
- **Idea 6 "foil pinholing"**: sparse pinholes where the foil failed to transfer show the paper/ink beneath (classic hot-foil
  defect); hash per 3-px cell, unpressed foil only. Gentle, tiny.
- Formula admission: exp decay / max-hold, hash — none SATURATED; domain-native.

### engraving-stipple-blue-noise (band (-166,-165], tag -165.5)
- **C read — Idea 3 "plate-tone retention (retroussage)"**: when ink is wiped from a dot (the raking light lifts it, or the dot
  drifts), a film of ink lingers as plate tone and fades (τ 0.3 s). Per texel, hold the ink mark coverage; draw the deficit after
  ACES as a warm-grey tone at gain 0.35. Max-hold: cannot darken where a dot is now.
- **Idea 4 "platemark bevel"**: the copper plate's bevelled edge presses a recessed rectangle into the paper a few percent in from
  the border — thin shadow on the inside edge, highlight on the outside, paper outside slightly whiter.
- Formula admission: exp decay, smoothstep bevel — none SATURATED.

## §12.1
Subject-native temporal behaviour, bounded (gain < 1, max-hold of [0,1] quantities, real-time decay, validity tag + dt ≤ 0.5 s),
display-space draw after ACES, alpha/depth unchanged, params unchanged.
