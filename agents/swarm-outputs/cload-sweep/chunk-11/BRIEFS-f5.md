# BRIEFS — chunk 11, fork f5 (voronoi, magnetic-rgb)

## voronoi — band (-193,-192], tag -192.5
Frame graph: single pass, image effect. A = ACES display RGBA (copy of writeTexture), never read (C unread at HEAD).
Alpha = luma·0.5 + ridge·ridgeStrength·0.4 + mouseInfl·0.2 + 0.1 (compositing weight). Depth = pass-through of readDepth.
No chain: not in multipassRegistry, no nextShader into/out of it (coordinator triage at 51cabea; re-checked with grep).

Idea Card — C read: **ridge glint afterglow** (domain: specular glints on the cell walls, §12.9 I afterglow of an emissive layer).
- What: the treble sparkle bursts are re-drawn every 1/9 s (`floor(time*9)` hash) and switch off hard. Hold the glint
  intensity per texel in A.r and let it cool with exp(-dt/τ), τ ≈ 0.15 s (real time, frame clock in A.g, tag in A.a).
  Draw only the deficit (held − now) after ACES in the glint's warm white, on writeTexture only.
- Why native: a glint is a specular flash on a wet/glassy ridge; the eye/camera keeps a short afterimage. The lattice drifts
  and the pointer drags it, so the cooling glints also trail the ridge motion.
- Read: `textureLoad(dataTextureC, coord, 0)` same texel; valid only if C.a in (-193,-192] and 0 < dt ≤ 0.5 s → else 0
  (zero C / foreign C contribute nothing; no fade-in because the live frame is untouched).
- Bounded: deficit ≤ held ≤ max sparkle, decays; nothing written back except the held scalar.

Idea Card — other: **triple-junction nodes** (domain-native Voronoi geometry).
- Where three cells meet, F3 ≈ F2 ≈ F1. Track F3 in the existing 3×3 loop (2 selects, no fetch) and light a small bright
  node where F3 − F1 is tiny, scaled by Ridge Strength. Small footprint by construction.

§12.1: subject = cellular tessellation of the photo; the new temporal layer is the glint layer only (still photo stays sharp —
HEAD itself animates: drift + sparkle). Formula admission: no SATURATED rows used (no fresnel/cauchy/ripple-front/etc.).

## magnetic-rgb — band (-194,-193], tag -193.5
Frame graph: single pass, image effect, mouse-driven. A = ACES display RGBA, unread (header "C unread"). Alpha = channel
divergence ×12 + filingMask·0.3. Depth pass-through. No chain (grep clean).

Idea Card — C read: **remanent filing trail** (residual magnetisation / hysteresis of the iron filings).
- Hold the visible filing intensity (filing·filingMask) per texel in A.r; decays with exp(-dt/τ), τ ≈ 0.25 s, real-time
  clock in A.g, tag in A.a. When the magnet moves away, the filings it had combed up fade instead of vanishing; only the
  deficit (held − now) is drawn after ACES in the cold-iron colour, gain ≤ 0.4. Still pointer: filings flow slowly
  (`flow` noise), so only a faint flow tail.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`, validity = tag band + 0 < dt ≤ 0.5 s.

Idea Card — other: **painted pole ends** (classroom bar magnet: N end red, S end blue).
- The bar is along +x (`bar = (1,0)`); `mdot = dot(bar, dir)` already says which pole a filing points at. Tint the filings
  (only the filing term, no image pixels) warm on the +x side and cool on −x, relative per-channel offset so the mean
  sheen stays neutral.

Formula admission: no SATURATED rows. Both ideas are domain-native (magnetism demo).
