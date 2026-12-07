# NOTES — fork f1, chunk 10 (foil-impression, engraving-stipple-blue-noise)
Harness: 256 px, SRC=img, defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1, frame 40 @ tEnd 4.0 unless noted; HEAD = headsrc10.

## foil-impression — band (-165,-164], tag -164.5
- **C read — Idea 5 die impression memory:** `textureLoad(dataTextureC, coord, 0)` (exact texel). A.r holds the die press as state, not colour: `max(press, prev·exp(-dt/0.45 s))`, with gain 0.85 on the deficit. The deficit drives the relief normal, albedo reveal, spec, brush and fold, all before ACES. It is state, not history colour, and writeTexture is still ACES display.
- **Idea 6 foil pinholing:** a hash per 3-px cell, unpressed foil only. Alone it changes 0.3% px >4/255, meanL 0.681→0.681.
- **A packing:** (held press, time mod 8, 0, -164.5). writeTexture alpha = source alpha and depth is pass-through, both as at HEAD.
- **Diff vs HEAD:** 0.3% px (all pinholes), meanL 0.681→0.681. Frame 1 vs HEAD: 0.3% (no fade-in).
- **Read alone, moving pointer:** NOFB vs feedback gives 14.3% px >4/255 at a 60 fps step and 4.4% at a 10 fps step. With a still pointer it is 0.0%.
- **Frame N vs N-1:** 35.2% (HEAD 35.1%, from the animated light and brush).
- **SEEDC** 1,0,1,1 / 0.8,0.4,0.1,1 / 1,0.5,0,-164.5 at frame 3: 0.0% (tag or dt invalid).
- **T0=600, loud, mouse down:** nan 0, meanL 0.705 (HEAD 0.706).
- **Timing** (NEW vs HEAD, with a copy control):
  - 256: ratio(min) 1.31, p25 0.97, paired-median 1.00 (copy 1.11 / 0.92 / 1.12);
  - 384: 1.29 / 1.13 / 1.17 (copy 1.27 / 0.96 / 1.17).
  - Within noise of the copy.

## engraving-stipple-blue-noise — band (-166,-165], tag -165.5
- **C read — Idea 3 plate-tone retention:** `textureLoad(dataTextureC, coord, 0)`, only on bare texels (an inked texel already holds the max). A.r holds the ink mark: `max(mark, prev·exp(-dt/0.3 s))`. The deficit × 0.35 is mixed toward warm grey after ACES, in display space.
- **Idea 4 platemark bevel:** a recessed rectangle about 1.2% in from the edge. Inner shadow, outer highlight, paper outside. Narrowed from 2.5% after the first measurement, which gave 18.6% px. Alone it changes 4.3% px >4/255, meanL 0.386→0.397. It is over 3% because it replaces the image's border strip with paper.
- **A packing:** (held ink, time mod 8, 0, -165.5). Alpha = ink_alpha and depth = mark depth, both as at HEAD. HEAD's A was a display copy and was never read.
- **Diff vs HEAD:** 14.3% px >4/255, meanL 0.386→0.391. Frame 1 vs HEAD: 4.8% px (bevel only, no fade-in).
- **Read alone:**
  - still pointer: 10.3% px >4/255, meanAbs 0.006, meanL 0.397→0.391;
  - moving pointer: 9.1% at 60 fps, 10.4% at 10 fps.
  - Why it is nonzero when still: HEAD's binary stipple flips edge texels every frame (HEAD N vs N-1 is already 4.4% px >4/255) because the jitter drifts with time·0.1. Each wiped texel leaves a faint tone that fades in 0.3 s. It is bounded (max-hold of a [0,1] mark, gain 0.35) and does not smear the photo.
- **Frame N vs N-1:** 8.9% px >4/255, meanAbs 0.028 (HEAD 4.4% / 0.030).
- **SEEDC** 1,0,1,1 / 0.8,0.4,0.1,1 at frame 3: 0.0%.
- **T0=600, loud, mouse down:** nan 0, meanL 0.397 (HEAD 0.391).
- **Timing at 384** (with the skip-on-ink load):
  - 24 rounds: ratio(min) 1.21 / p25 1.23 / paired 1.17, then 1.58 / 1.20 / 1.26;
  - copy: 0.94 / 0.97 / 1.04, then 0.98 / 1.08 / 1.02.
  - About 1.2x at p25.

## Gates (both files)
precommit 2/2 pass, naga-wasm pass, dead sliders 0 new, extraBuffer pass.

## Open calls
- engraving: the read is visible on a still scene (~10% px, faint) because HEAD's stipple jitter drifts continuously. Keep it, or lower the gain or τ?
- engraving: the platemark bevel is 4.3% px, a border strip. It is over the 3% listing threshold.
- engraving timing is about 1.2–1.26x, near the budget.
- Not fixed, per the rules: HEAD's foil `light_dir`, brush and fold animate with raw time.
