# BRIEFS — fork f2, chunk 10 (chromatic-shockwave, chroma-lens)

## Frame graphs (HEAD, origin/main 51cabea)
- **chromatic-shockwave**: single compute pass. A = ACES display RGBA (copy of writeTexture, rgb pre-multiplied by the
  Beer-Lambert channel alphas), never read (C unused). Alpha = luminance-weighted Beer-Lambert transmission. Depth = pass-through.
  Not in multipassRegistry, not in any nextShader chain. The extraBuffer[133..138] pointer spring is DEAD state (the app and the
  harness zero [133..255] each frame, so it is always "uninitialized" → centre = raw mouse); two MPATH runs are identical
  (0.0 % px) → no visible race, so no rescue — open call only.
- **chroma-lens**: single pass. A = pre-tone-map lens colour RGBA, never read (C unused); writeTexture = ACES. Alpha = source
  alpha + 0.15 inside the glass. Depth = pass-through. No chain (chroma-lens-iridescence only names it in tags).

## Idea cards
### chromatic-shockwave (band (-167,-166], tag -166.5)
- **C read — Idea 3 "post-shock heated wake"**: gas behind a real shock front is compressed and heated and stays hot after
  the crest has moved on. Per texel, hold the compression strength `max(now, prev·exp(-dt/0.18 s))` in A.r (state, not colour),
  clock (time mod 8 s, /8) in A.g, tag in A.a. Draw only the deficit (held − now) after ACES as a faint warm glow, gain 0.28, so
  each outgoing crest trails a short warm wake on its inside edge. dt ≤ 0.5 s and the band tag gate the read.
- **Idea 4 "knife-edge schlieren"**: schlieren photography of a shock shows the density GRADIENT along one axis (the knife
  edge): one side of every crest lit, the other shaded. Analytic d(wave)/dr from the same sine stack (cos terms, no extra taps),
  projected on a horizontal knife axis, ±8 % brightness pre-ACES, scaled by the aberration slider.
- Formula admission: exp decay / max-hold, analytic derivative — none SATURATED (ripple-front and spring rows are HEAD's own,
  not new).

### chroma-lens (band (-168,-167], tag -167.5)
- **C read — Idea 5 "burning-glass ember"**: a magnifier is a burning glass; its focal spot heats whatever is under it. Per
  texel hold the focal concentration (mag × Gaussian about the lens centre) in A.r, clock in A.g, tag in A.a; when the glass
  moves, the spot it just left glows ember-orange and cools (τ 0.25 s). Only the deficit is drawn (held − now), after ACES,
  gain 0.35 — a still lens changes nothing.
- **Idea 6 "dust on the glass"**: sparse soft specks in lens-local coordinates (they travel with the glass, not the image),
  8–14 % darkening, inside the glass only.
- Formula admission: exp decay / max-hold, cell hash — none SATURATED.

## §12.1
Subject-native temporal behaviour, bounded (gain < 1, max-hold of [0,1] quantities, real-time decay, validity tag + 0 < dt ≤ 0.5 s),
display-space draw after ACES on writeTexture only, alpha/depth unchanged, params unchanged.
