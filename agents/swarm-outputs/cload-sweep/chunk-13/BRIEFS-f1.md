# BRIEFS — chunk 13, fork f1 (warp_drive, volumetric-god-rays)

## Frame graph
- **warp_drive** — single pass, no chain (no nextShader, not in multipassRegistry; other JSONs only mention "warp" in tags/text).
  A (HEAD) = diagnostic (dist, warpFactor·0.1, dopplerMag, finalAlpha), read by nothing. writeTexture = ACES display RGB ×
  vignette, alpha = warp/doppler/depth translucency; depth = mix(depth, starburst depth, 0.22). No extraBuffer. HEAD
  deterministic; animates at defaults (packets travel outward, centre drifts): N vs N-1 18.5 % px >4/255.
- **volumetric-god-rays** — single pass, no chain. A (HEAD) = ACES display RGBA (copy of writeTexture), read by nothing.
  alpha = scattered luma × exposure × baseSample.a; depth = pass-through. No time term at all: HEAD is static at defaults
  (N vs N-1 0.0 %). No extraBuffer.

## Idea cards
### warp_drive — Idea 3 "aurora packet afterglow" (C read)
- Subject: the Doppler aurora packets are rings of excited plasma travelling outward from the bubble. Excited gas does not
  go dark the instant the front passes: it de-excites over ~0.1 s, so each packet drags a short fading tail behind it.
- Mechanism: A.r holds the packet emission (0..1) as STATE; held = max(now, prev·exp(−dt/0.1 s)); history valid only with
  this file's tag in A.a band (-225,-224] and 0 < dt ≤ 0.5 s (clock in A.a). Only the deficit (held − now) is drawn, in the
  packet's own oil-slick hue, after ACES, on writeTexture only. Same-texel `textureLoad(dataTextureC, pixel, 0)`.
- Native: the packet is the effect's own moving emissive layer; the photo is never stored, so nothing smears.
- Visible at defaults: packets always travel (speed 3+mids). §12.1: domain-native (plasma de-excitation), not a ledger formula.
- A packing after: (held packet, warpFactor·0.1, dopplerMag, -224 − 0.99·fract(t/8)). A.g/A.b diagnostics kept;
  A.r (dist) and A.a (alpha copy) were unread and are replaced. writeTexture alpha/depth unchanged.

### volumetric-god-rays — Idea 5 "drifting dust motes" + Idea 6 "mote glint afterglow" (C read)
- Idea 5: the Tyndall cone's signature is individual dust motes that drift slowly through the shaft and sparkle where
  the beam lights them (forward scatter). One mote per cell of a coarse grid, hashed position, slow Brownian-ish drift with
  time, brightness ∝ the local shaft intensity (scattered luma) × a per-mote twinkle. Added in HDR with the shaft, before ACES.
  Outside the shaft they are invisible (unlit), so the photo outside the beam is untouched.
- Idea 6 (C read): a sparkling mote's glint lingers on the retina/sensor for a moment as the mote drifts — held glint,
  real-time decay (τ 0.15 s), deficit drawn in the shaft's warm white after ACES, writeTexture only. Same-texel
  `textureLoad(dataTextureC, coords, 0)`, state only (A.r = held glint), tag band (-226,-225] + clock in A.a.
- Visible at defaults: motes drift with time even with a still pointer, so the read shows on a still photo inside the
  beam; HEAD itself is static, so this is new motion by design (Idea 5).
- A packing after: (held glint, 0, 0, -225 − 0.99·fract(t/8)). writeTexture alpha/depth unchanged.

## Formula admission
`npm run -s upgrades:idea-usage`: none of the above is a SATURATED row (cauchy, beer-lambert, flare-ghosts … untouched;
HEAD's existing Cauchy/Beer–Lambert lines are kept verbatim, not re-tuned).
