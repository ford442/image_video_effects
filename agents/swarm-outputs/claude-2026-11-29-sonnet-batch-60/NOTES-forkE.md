# NOTES — fork E (spec-quaternion-julia, temporal-frequency-decomposition)

SwiftShader only. No real-GPU visual QA. "px" = % pixels differing > 2/255 in rgb. Scratch: `<scratch>/e/`.

## spec-quaternion-julia
Kept verbatim: quaternionMul, DE (escape 256, 0.5 r ln r / dr), w0 slice drift, cone soft shadow, IQ palette on trapMin, trap glow, spec / fresnel / step AO, halo, framing, four slider roles (Detail still = iterations + iteration-colour divisor), dither, A = raw HDR colour (no reader), ACES on writeTexture, depth passthrough. Saved params and x-meta identical.

Rescues (all proved on HEAD, 384x224 t=4)
- R1 march overshoot. HEAD accepts hits at negative distance: Zoom 0.4 (default) 457/948 hit px (508 at step <= 1); 0.7: 246/336; 1.0: 0 hit px, the body is gone. Now 0 negative hits; 957 / 565 / 374 hit px. Zoom 0 hit count matches HEAD (2732 vs 2739). Bound 1.65 covers max |c| = 0.955 (R <= 1.60).
- R2 integer step-count hue = rainbow salt-and-pepper wherever HEAD marched correctly. At Zoom 0, mean neighbour colour difference on the body 0.186 -> 0.081. Now `(smoothCount - 5) / detailHue`, probed 0.04 off the surface.
- R3 held drag: HEAD body centroid y = 22 / 202 (of 224) at pointer y .02 / .98, clipped by the frame; now 111 / 111.
- R4 alpha: HEAD corner .23, x+40 .033, x+100 .126 (rises away from body); new corner .00, x+40 .14, x+100 .002.

Ideas
- Idea 3 equipotential shells (§12.2E smooth iteration count): `quaternionJuliaCount` at each background ray's perigee. Alone 3.7 / 3.5 % px (t = 4 / 17).
- Idea 4 five-tap DE AO (§12.2E step-count AO): hit pixels only. Alone 0.77 / 0.84 % px, which is about three quarters of the body's ~1.1 % of the frame.

**Default picture changes LOUDLY** (R1 + R2): HEAD's smooth cyan/yellow "lobes" were the inside-the-set cap. The body is now the real ribbed surface, ringed by shells, darker and more orange / maroon. Whole frame 4.9 / 4.8 % px, meanL .007->.008 / .007->.007, meanA .151->.033 / .152->.031.
Sliders min->max px (HEAD): zoom 23.2 (16.8), morph 6.2 (4.7), colour 8.4 (8.4), detail 1.1 (1.1). NaN 0 at extremes, held drag, loud audio, t = 300.
Cost vs HEAD (256², 60 cycles, load 8-14, noisy): paired-median 1.45 / 1.33 / 1.23 / 1.13 / 1.03 / 1.19 / 1.08, min 1.55 / 1.23 / 1.11 / 1.38 / 1.18 / 1.37 / 1.08, HEAD-copy control 0.85-1.24. Median about 1.2x; march fix alone about 1.1x. Coordinator may re-time on a quieter box.

Open
- Body is still tiny at default Zoom (HEAD framing, not changed; slider direction is "higher = smaller").
- Fine terraces alias as speckle in the grooves (far less than HEAD's).
- Generative orientation untouched.

## temporal-frequency-decomposition (revised after coordinator review)
Kept verbatim: Hann window, DC detrend, ring wrap, phase -> hue, lens (spring code, x1.8, dead zone), click pings, 8 FFT voices, ACES on glow only, photo path (`current * baseBlend`), alpha, depth, four slider roles, A = writeTexture. Saved params and x-meta identical. Rescue: glow drive ceiling (below).

**Idea 5 changed.** The Eulerian magnification is dropped. Review repro at slider .45 confirmed: a pixel at (126,119) stayed lit behind the mover and the trail was longer / dashed (far 148 vs HEAD 92, local-contrast sum 86 vs 35). With idea 5 off both vanish; with idea 4 off they remain. Cause: a signed term added to the photo is re-analysed by the output ring.

Ideas (no §12.2 row)
- Idea 4 Parseval spectral-purity gate: one extra luma accumulator; broadband change glows paler and dimmer (gain 0.4..1). Click pings exempt (ripple frame vs HEAD 2.5 % px, max .021). Alone 11.4-14.0 % px.
- Idea 5 per-channel spectrum tint: `|X|` per R/G/B (computed, only averaged on HEAD) dims the glow channels that carry less of the rhythm, weighted by purity. Every factor <= 1, no cost, nothing added to the ring. Alone 8.7-9.4 % px.

Default (mr_hist 256, frames 33 / 37 / 40): 12.6-15.2 % px vs HEAD, meanL .278->.272, .262->.256, .248->.243.
Other: D=1 ring identical to HEAD; D=4 10.4 % px; NaN 0.
Sliders (min->max px): frequency 4.2 (adjacent steps are larger), brightness 14.4 (HEAD 22.6), hue .17 vs .67 9.0, base 100.
Cost vs HEAD: about 1.05x (timed on the earlier magnification build; the final one only swaps a few ALU ops).

Drive ceiling (rescue): `drive = min(glowBright * voiceBoost, mix(3.0, 1.8, smoothstep(0.3, 0.46, freq)))`. Without it, glow 1 + full audio left pixels lit after the scene froze (HEAD: most of the frame; new without ceiling: up to 24k of 25.6k px at D=4). A flat 4.0 was not enough; 3.0 cleared base 1 but not low base near Nyquist.
Trade-off: at full audio the Glow slider and audio boost saturate above about slider .47. Near Nyquist the saturation point falls to about .28. At the default audio test level the ceiling bites noticeably only near Nyquist at max Glow; the slider .45 default render is unchanged by it (max diff 4e-6).

Stability / trail sweep (agents/mr_sweep_e.mjs, scene frozen at frame 40, read at 80 and 120; 11 slider points 0..1 incl. .35-.6; D=4 and 8; default, max-Glow and held-lens + full-audio settings)
- Lit pixels (>6/255 off base) after motion: 0 in all 132 reads, new. HEAD sticks in many of the same.
- Base grid (full audio, Glow 1, base 0/.3/.5/.8/1, D=4/8, 60 configs): 53 at 0 lit. The other 7 (D=4, base 0 or .3) keep a faint static response (max .06), with the same max and a similar or higher pixel count when nothing ever moved (after-motion is at most 13 px above): the un-scaled current sample against base-scaled history (HEAD design).
- Moving trail vs HEAD (reach, pixel count, local contrast; frames 33 and 37): not above HEAD in 130 of 132; the two exceptions are contrast only (59.7 vs 47.7, 48.9 vs 46.8) at D=4 slider .6, where HEAD's frame is saturated end to end (reach 195 vs 70).
- Review repro (slider .45): pixel (126,119) equals HEAD at frames 33-39; trail shorter than HEAD.
- Frequencies between the swept points and other mouse positions are untested; SwiftShader only.

Open
- **Calmer than HEAD on motion and at high Glow:** the gate removes most of the moving trail (none at slider 0, and with a 4-layer ring at 0-.17) and HEAD's non-decaying self-glow.
- Base Blend 0 ("glow only") is black or near-black (a faint static response shows at D=4): the ring stores this shader's outputs, so with no base it analyses only itself. Needs an engine input ring.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit PASS.
JSON: description sentence appended on both; julia `features` + `audio-reactive`, `upgraded-rgba`.
