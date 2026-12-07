# BRIEFS — chunk 11, fork f8 (data-stream, ring_slicer)

## Frame graph
- **data-stream** (interactive-mouse, image): single pass. A = ACES display RGBA (same as writeTexture), never read by anything.
  alpha = compositing weight (glow·0.5 + bright·0.3 + luma·0.3). Depth = pass-through of readDepthTexture. No extraBuffer use.
  Not in multipassRegistry, no nextShader in/out (grep hits only tags of data-stream-* hybrids). C = previous A, never read.
- **ring_slicer** (image): single pass. A = ACES display RGBA (= writeTexture), never read. alpha = 0.45·src.a + 0.4·seam +
  0.2·kerf. Depth pass-through. No extraBuffer. Not in multipassRegistry, no nextShader chain. C never read.

## Idea cards
### data-stream
- **Idea 3 — phosphor glyph decay (C read).** Matrix glyphs are emissive phosphor: when a bright character blinks off
  (the `bright` step flickers with sin(time·2+strip) and the treble threshold) or a click ring passes, its green light
  decays instead of cutting out. Held emission E = bright·head + clickGlow in A.r with a frame clock; per-texel
  `textureLoad(dataTextureC, coord, 0)`, held = max(now, prev·exp(−dt/τ)), τ ≈ 0.2 s, valid only when A.a is in band
  (-199,-198] and dt ≤ 0.5 s. Only held − now is drawn, green, after ACES, on writeTexture only. A.rgb no longer colour.
- **Idea 4 — white-hot lead glyph.** The leading head of a lit character burns toward white (classic code-rain head),
  scaled by head² so only the lead cell row whitens. Pre-ACES, same layer as the existing bright term.
- §12.1: subject-native (CRT/phosphor code rain); no SATURATED formula; state not colour in A → cannot smear the photo.

### ring_slicer
- **Idea 3 — cooling kerf (C read).** The seam is a fresh saw cut: when the cut moves (pointer drags the centre, wobble
  drifts, ring count changes) the place the blade just left keeps glowing and cools from orange to dull red. Held seam heat
  H = seam·seamStrength in A.r + clock in A.a (band (-200,-199]); per-texel `textureLoad(dataTextureC, coord, 0)`,
  held = max(now, prev·exp(−dt/τ)), τ ≈ 0.25 s. Deficit drawn after ACES as ember colour, gain ≤ 0.4. A still pointer
  with low chaos → seams barely move → near-zero (pointer-driven; measured with MPATH).
- **Idea 4 — turned-groove sheen.** Each ring is a turned (lathe) band: a faint anisotropic highlight along a fixed
  light direction, modulated by fine circumferential grooves inside the ring, rotating with the ring's own angle.
  Kept gentle (±0.03 pre-ACES); % px reported.
- §12.1: subject-native (cutting/turning); no SATURATED formula.
