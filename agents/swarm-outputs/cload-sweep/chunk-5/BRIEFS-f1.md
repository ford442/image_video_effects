# BRIEFS f1 — chunk 5: gen-ethereal-chrono-flora-loom, hybrid-sdf-plasma

## gen-ethereal-chrono-flora-loom (band (-65,-64])
**Frame graph.** Single pass, generative. A = (ACES display rgb, alpha) — a copy of writeTexture; nothing else reads A
(grep: only its own JSON). alpha = hit/glow coverage; depth = 1 - t/50. C never read. Chains: none.

**Idea Card — Idea 9: freshly-laid weft afterglow (THE READ).**
- Subject: a loom; the shuttle lays the weft pick as it travels. The pick it just laid should stay lit for a moment and
  cool off behind the shuttle, so the arc reads as thread being woven, not a moving blob.
- Form: per-pixel held weft glow W = max(weftNow, W_prev·exp(-dt/τ)), τ = 0.18 s, real time from a frame clock in A.
  A becomes STATE: (W, clock = time mod 8, 0, tag -64.5). Only the deficit (W - weftNow) is drawn, warm thread colour,
  added in display space after ACES, to writeTexture only. writeTexture alpha/depth unchanged.
- Safety: zero C / foreign tag / dt > 0.5 s → W_prev = 0 → frame 1 = HEAD. Gain < 1. Nothing reuses colour → no smear.
- §12.1: device artefact = textile process (pick laid behind the shuttle); domain-native; not SATURATED.

**Idea Card — Idea 10: plain-weave cloth on the clock rim.**
- The chrono-petal clock ring (mat 4) is the woven fell: over/under checker of warp (cool) and weft (warm) floats,
  sign(sin(angle·36)·sin(z·30)), modulating the rim colour ±. Static in the object frame, rotates with the twist.

## hybrid-sdf-plasma (band (-66,-65])
**Frame graph.** Single pass, image. HEAD writes writeTexture (display rgb ≤ 1, alpha = ink coverage) and depth
(ink alpha); it does NOT write dataTextureA (A unused), C never read. Chains: none.

**Idea Card — Idea 10: form-roller ink memory (THE READ).**
- Subject: an offset press. The form rollers carry the previous sheet's ink film; where last sheet's key plate was
  heavy and this one is light, the excess film prints a faint ghost of the previous impression that is worked off over
  a few sheets (~0.15 s). Static photo → identical sheets → nothing.
- Form: key-plate coverage K (dots + outline). Held H = max(K, H_prev·exp(-dt/0.15 s)) per texel; deficit
  D = H - K drawn as a faint key-ink tint (×0.45·inkDensity) onto finalColor. A = (H, clock, 0, tag -65.5) = state.
- Safety: zero C/foreign/stale → H_prev = 0 → HEAD. Gain < 1.

**Idea Card — Idea 11: ink-fountain key zones.**
- The fountain's ink keys meter density in vertical zones across the sheet: each of 14 zones gets a fixed density
  offset (±7 %·(0.5+inkDensity)) on the dots and line → faint vertical banding along the feed. Static, one hash.
