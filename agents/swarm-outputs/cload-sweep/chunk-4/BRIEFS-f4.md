# BRIEFS f4 — tone-histogram-apply, temporal-rgb-ghost (chunk 4)

## tone-histogram-apply

**Frame graph.**
- Registry: `pass 2/2, nextShader null`. The JSON has `prevShader: tone-histogram`. The header says the shader builds its histogram in-pass ("works standalone or after tone-histogram"). It reads only `readTexture` (the previous slot's output) and samples it itself.
- **A:** HEAD's raw stats field (exposure/3.5, meanLuma, peakBinNorm, saturation). It is the same at every pixel and never ACES.
- **Who reads A:** grep for consumers finds none. No later pass exists (nextShader null), and nothing reads this slot's A or C.
- **C:** this slot's own previous-frame stats, i.e. no other pass's data. The read cannot corrupt the chain.
- **writeTexture:** graded display colour, alpha = source alpha, depth passthrough. All unchanged.

**Idea Card 6 (THE READ): light/dark adaptation of the auto-exposure.**
- **Subject:** an auto-exposure that meters a histogram every frame and jumps to the answer instantly. Eyes and camera AE loops do not do that. Light adaptation (a cut to bright) settles in a fraction of a second; dark adaptation is several times slower.
- **History:** last frame's ADAPTED exposure, read from C (stats field, texel (0,0), the same for every workgroup, so there are no tile seams).
- **Update:** exposure moves in log space toward this frame's metered exposure by k = 1 − exp(−dt/τ):
  - τ = 0.15 s when brightening the scene down (light adaptation);
  - τ = 0.6 s when opening up (dark adaptation).
- **Real time, not per frame:** dt comes from a clock kept in A.w (frame-rate independent).
- **Validity:** A.w is a tag in band (−49, −48]. It packs the clock: A.w = −48 − 0.99·fract(t/16).
  - A zero C, a foreign C, or a stale/negative dt (pause, loop, > 0.5 s) snaps to the metered value: no fade-in, no latching.
- **Static photo:** metered = adapted, so the output is identical to HEAD (no smear).
- **Visible:** only across scene changes (video cuts, fades, the slot switch to a darker or brighter source). A cut to bright blooms then settles; a cut to dark stays dim and then opens up.
- **Packing:** A.x = adapted exposure/3.5, A.y = meanLuma, A.z = peakBinNorm (HEAD), A.w = tag + clock (was saturation, which is a slider copy and unread).

**Idea Card 7: shoulder desaturation (highlight compression).**
- Colour above the shoulder of the extended-Reinhard curve rolls toward neutral at constant luma, as camera highlight compression and film shoulders do. Saturated highlights no longer clip to a hue-shifted single channel.
- It acts where the tone-mapped value is above ~0.8 of display white, applied before the HSV saturation stage.
- Stateless. Visible on the bright parts of the default image.

**§12.1:**
- Not a reimagining. The new state is a scalar with a bounded gain (k ∈ (0,1)).
- Cost: one load per workgroup, plus a handful of ALU ops per pixel for Idea 7.
- Formula admission: `upgrades:idea-usage` shows no adaptation, shoulder or desaturation rows (only "anti-halo" ×8, unrelated). Domain-native.

## temporal-rgb-ghost

**Frame graph.**
- **History ring:** it already reads history natively through binding 13 (the history ring, up to 8 layers of this shader's own presented output). The comet tails, the G/B lag and the charge smear all come from the ring.
- **A:** HEAD writes A = finalOut (display RGBA). Nothing reads it: the ring is filled from the presented writeTexture, and no shader chains after it.
- **C:** this slot's previous A. HEAD never read it.
- **writeTexture:** display RGBA, alpha = ghost energy; depth passthrough. Unchanged.

**The C read must add a different idea from the ring's 7-frame lag.**

**Idea Card 10 (THE READ): target burn-in (vidicon/plumbicon image retention).**
- **Subject:** a tube camera whose target is exposed to a highlight held still for seconds loses sensitivity there. When the highlight moves on, its shape stays imprinted as a darker patch that recovers over a couple of seconds. This is a slow integrator (seconds), far beyond the ring's 7 frames.
- **State:** B, the target charge at this texel, kept in A.
  - It charges toward the live highlight level h = smoothstep(0.7, 0.95, luma(current)) with τ = 1.2 s.
  - It discharges with τ = 2.2 s.
  - The clock is in A, so both are real-time.
- **Display:** gain = 1 − 0.45·max(B − h, 0)·blend. A live highlight that stays in place has B ≈ h, so it gives no change. A static photo therefore stays identical to HEAD (no smear). Only a highlight that MOVED leaves an imprint.
- **Packing:** A = (B, clock = fract(t/16)·16, 0, tag −49.5); band (−50, −49]. writeTexture is unchanged.
- **Validity:** a zero C, a foreign C, or a bad dt reads B = 0 / snaps, so there is no fade-in.
- **Bounds:** gain stays in [0.55, 1]. B is clamped to [0, 1].

**Idea Card 11: image-orthicon dark halo.**
- An image orthicon draws a dark ring around bright highlights: secondary electrons fall back on the target around the highlight.
- **Taps:** 6 taps of the live frame at radius ~2.5% of height.
- **Darkening:** where the ring sees a highlight (luma > 0.8) brighter than this pixel, the pixel is darkened by up to 25%, scaled by the ghost blend.
- **Gating:** gated by the brightness contrast, so flat areas are untouched. Visible around the default image's bright areas.

**§12.1:**
- Neither idea duplicates the ring's lag.
- Cost: 1 load + 6 samples (HEAD already takes ~10 ring samples).
- Formula admission: no burn or halo rows in idea-usage (only anti-halo). Domain-native.
