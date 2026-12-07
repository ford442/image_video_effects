# BRIEFS f9 (chunk 4): pixel-sort-glitch

## Frame graph
- **A per texel (HEAD):** (edgeDir.xy·0.5+0.5, edgeMag, maskSmooth). This is raw data, not colour. HEAD never read C.
- **writeTexture:** ACES display rgb. Alpha = semantic sort coverage, 0.85..1.
- **Depth:** a pass-through of readDepth.
- **No chain:** no shader chains into or out of this one (`grep` of shader_definitions and multipassRegistry: only its own JSON). C = this shader's previous A.

## Idea card 6: sticky threshold release (THE READ, §12.9 I history of a data field)
- **What a pixel-sort artist knows:** an interval mask is a threshold on brightness. A moving pointer, ripples, or a video source move that threshold edge every frame, so sorted intervals pop on and off along the edge. Real glitch tools smear this: a span keeps "sorting" for a moment after it falls out of the interval, the way a stuck datamosh block holds.
- **The read:**
  - C.a stores the held sort coverage H in this shader's band: A.a = −58 − 0.98·H, band (−59, −58].
  - H_now = max(maskSmooth, H_prev × 0.9).
  - Pixels with H − maskSmooth > 0.01 (just released from the interval) still run the span sort, and blend toward it by sqrt(H). They relax back to the photo over about 10 frames (0.17 s at 60 fps; per-frame decay, so longer at low fps). (Coordinator note: ×0.85 with a linear H blend moved only 0.1–0.5 % px; tuned once.)
- **Steady state:** with a static mask, H = maskSmooth, so the output is identical to HEAD. A still photo with a still pointer never smears.
- **Safety:** a zero C, or another effect's C (a ≥ −58 or below −59), reads as H = 0, so nothing latches. The loop is bounded because the gain is 0.9 < 1.
- **Packing:** A.rgb is unchanged (edge data); A.a's maskSmooth becomes the banded held coverage. Nothing else reads A.

## Idea card 7: hue-keyed sort lines
- **The idea:** Asendorf-style sorters can key intervals by hue instead of brightness. A hashed ~20 % of 5-px line bands (Horizontal and Vertical modes only, as with Idea 4) rank their span by hue, with luma as the fallback for greys. Colour bands then run in rainbow order across the interval, not dark→bright.
- **Cost:** about 10 ALU ops per span sample on those lines only.

## §12.1 and formula admission
- `upgrades:idea-usage` shows neither hysteresis nor hue-sort as SATURATED.
- Both ideas are native to pixel sorting (interval threshold, sort key).
- No new params. Saved params stay byte-exact.
