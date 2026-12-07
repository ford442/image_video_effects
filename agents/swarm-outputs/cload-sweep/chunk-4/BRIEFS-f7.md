# BRIEFS f7 — chunk 4: audio-voronoi-displacement, temporal-decay-multiresolution

## audio-voronoi-displacement (advanced-hybrid, image input)
**Frame graph.** Single pass, not in multipassRegistry, no chain refs. A = ACES display RGBA (same as writeTexture),
alpha = coverage-ish (0.4 + ridge + shift + gravity), depth = input depth × (1 − 0.1·bass). C = previous A, never read.
Only this shader reads its A (C in the same slot).

**Idea Card 6 — elastic dome hysteresis (THE READ).** Each cell's dome is a membrane pushed by bass + its own FFT bin.
A membrane inflates at once and relaxes slowly: the held drive H = max(drive_now, H_prev × 0.92) lives in A.a
(band (−55,−54]: A.a = −54.001 − 0.99·H/3; zero C and other effects read H = 0). Only the excess H − drive adds to the
bulge length and to the dome slope, so steady audio renders exactly as HEAD; after a kick the domes sag back over
~0.15 s at 60 fps (visible as the photo sliding back out of the lens and the glint walking in). Same texel
(`textureLoad(dataTextureC, id, 0)`, id is in-bounds). Packing: C read as a scalar state (A.a), never colour.
writeTexture alpha unchanged (HEAD formula). Per-frame k → frame-rate dependent (open call).
Visible: only when the bass falls (stock harness has constant audio → 0 %); measured with `agents/mr_render_f2.mjs BEAT=`.

**Idea Card 7 — lens caustic.** A dome is a convex lens lit from upper left: it focuses the lamp into a soft bright spot
on the far (lower-right) side of the site. Spot centre = −LAMP_XY · 0.22·relief in cell units, width shrinking with
relief; strength × Displacement slider (0 = flat lens, no caustic). Additive, HDR before ACES.

§12.1: subject = audio-driven lens domes over a photo; history = membrane state (elastic relaxation); caustic = the lens.
Formula admission (`upgrades:idea-usage`): no saturated rows used (thin-film 35 SATURATED avoided); hysteresis /
max-hold state and a Gaussian focal spot are domain-native.

## temporal-decay-multiresolution (post-processing, history ring)
**Frame graph.** Single pass (not a chain node). Reads `historyTexture` (binding 13, ring of its own previous OUTPUTS,
up to 8 layers; head in extraBuffer[4]); extraBuffer[133..138] spring state. A = output (display RGBA, A.a = "ultra-slow
luminance" stillL = mean luma of ring ages 1..7). writeTexture = same output. C = previous A — equals ring age 1, so a
plain C colour read would duplicate the ring. Never read today.

**Idea Card 9 — recursive ultra band (THE READ).** The "ultra-slow" band is only the 7-frame ring average (~0.12 s at
60 fps): it is not ultra. A true ultra band is an IIR over the ring average: U = mix(U_prev, ringAvgLuma, 0.06) per
frame (τ ≈ 16 frames ≈ 0.27 s at 60 fps, beyond the ring's reach). U_prev is C.a in band (−56,−55]
(A.a = −55.001 − 0.99·U; zero C / other effects → U seeded with the ring average, so no fade from black). U replaces
stillL in the stationary mute (the windows that agree collapse toward the long-run luma) and is reported in A.a.
writeTexture alpha keeps HEAD's stillL (downstream slots see the same alpha). Static scene: U = ringAvg exactly.
Display-space luma (ring = presented output), no HDR feedback.

**Idea Card 10 — retinal afterimage.** Where the long memory U is brighter than the live frame (something bright just
left), a faint complementary tint of the slow band's colour (max(slowK) − slowK) appears, like a negative afterimage;
bounded by 0.35 × deficit, added before the per-channel max so the max-hold floor stands.

Harness: `agents/mr_render_c2f10.mjs` (8-layer ring, FLICK/STOP flicker disc + travelling band).

## Amendments made during implementation
- avd Idea 6: per-frame "H_prev × 0.92" was replaced by a real-time decay exp(-dt/0.18 s), dt read from a frame clock in A.b (time mod 8 s). At a 10 fps step the per-frame decay held 63% of pixels 0.2 s after a beat.
- tdm Idea 9: rate is real-time too (frame clock in A.b). Asymmetric: rise τ 0.08 s, fall τ 0.6 + 1.8·slowDecay s. A symmetric τ held the warm-up ring (empty, dark) for seconds and darkened static scenes by 35% px.
