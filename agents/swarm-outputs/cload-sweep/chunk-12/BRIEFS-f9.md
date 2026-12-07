# BRIEFS — chunk 12, fork f9 (interactive-ripple, cross-spec-alpha-spectral-bloom)

## Frame graph
- **interactive-ripple** (image, interactive-mouse). HEAD A = raw (offset.xy, ripple height, alpha), not ACES; nothing reads
  it (`grep -rn interactive-ripple shader_definitions src/renderer/multipassRegistry.ts`: only its own JSON; no nextShader,
  not in multipassRegistry). writeTexture = ACES display RGB + alpha (0.06..0.98 coverage-like); depth = mix(depth, 0.2+h·0.15, 0.3).
  No extraBuffer. HEAD deterministic. C = previous A in this slot.
- **cross-spec-alpha-spectral-bloom** (image, visual-effects). HEAD A = ACES display RGBA (copy of writeTexture), read by nothing;
  only its own JSON references it; not a chain pass. alpha = bloom energy; depth pass-through. No extraBuffer.

## Idea cards
### interactive-ripple
- **Idea 3 — whitecap foam persistence (C read).** Subject: a water surface; breaking crests shed foam that outlives the crest.
  Mechanism: foamNow = max(smoothstep(0.55,1,height), 0.6·smoothstep(0.8,1,packet)); A.r holds max(now, prev·exp(−dt/0.3 s)),
  valid only for tag band (-221,-220] and dt ≤ 0.5 s (clock in A.a). Only the deficit is drawn, after ACES, on writeTexture,
  as a laced white film (gain 0.35). State, not colour → a calm surface / still photo cannot smear.
- **Idea 4 — capillary ripples ahead of the ring front.** Short capillary waves outrun the gravity ring: a fine-pitched
  fringe just outside each click ring's front (inside the existing ripple loop, no fetches).
- §12.1: native to water (whitecaps, capillary/gravity dispersion); no formula from the saturated list (ripple-front is the
  file's own ring, not a new overlay). `upgrades:idea-usage`: foam / capillary not listed.
- A packing: (held foam, ripple height, 0, −220 − 0.99·fract(t/8)).

### cross-spec-alpha-spectral-bloom
- **Idea 4 — sensor glare lag (C read).** Subject: HDR bloom from a camera; a flooded sensor holds charge. A.rgb holds the
  exposed returned bloom light (+ bass halo), linear, max(now, prev·exp(−dt/0.18 s)), validity by tag band (-222,-221] and
  dt ≤ 0.5 s. The deficit (held − now) is added after ACES as 0.6·(1−exp(−deficit)). A still exposure adds nothing.
- Second idea tried and dropped: aperture diffraction spikes (8-tap diagonal star). On this plate's extended highlights it
  read as a flat lift inside the disc (12.5 % px >4/255) rather than spikes — not worth it. File gets the C read only.
- A packing: (held bloom rgb linear ≤ 4, −221 − 0.99·fract(t/8)). writeTexture = HEAD's ACES display RGBA.
