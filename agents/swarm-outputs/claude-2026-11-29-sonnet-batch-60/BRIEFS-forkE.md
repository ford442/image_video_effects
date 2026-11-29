# BRIEFS — fork E (spec-quaternion-julia, temporal-frequency-decomposition). Written before any WGSL edit.

## SHADER: spec-quaternion-julia
IDENTITY: a small raymarched 4D quaternion Julia body that morphs as the 3-D slice drifts, coloured by orbit trap with a rainbow trap halo around it.
KEEP VERBATIM: `quaternionMul` order; DE (escape 256, 0.5 r ln r / dr); slice drift `w0` (Idea 1); DE cone soft shadow (Idea 2); IQ palette keyed on `trapMin`; trap glow; spec / fresnel / step AO; halo; camera framing and the four slider roles (Detail = iteration count + iteration-colour divisor); A = raw HDR colour (no reader); ACES + dither on writeTexture; depth passthrough.

HEAD CHECK (proved on HEAD, 384x224, t=4):
- R1 march overshoot. The DE over-estimates far from the set, so the FIRST step from the camera lands inside it: at default zoom 0.4, 457 of 948 hit pixels are accepted at NEGATIVE distance (508 at step <= 1); at zoom 0.7, 246 of 336; at zoom 1.0, 0 hit pixels (the fractal vanishes). The smooth cyan "lobes" are this artefact. Fix: while outside the bounding sphere (|q| <= 1.65 covers every c the shader can build), a step may not exceed the distance to that sphere (+0.02).
- R2 integer step-count hue. `steps / detailHue` jumps ~0.11 hue per march step, so every correctly marched pixel (see zoom 0, where HEAD does not overshoot) is rainbow salt-and-pepper. Fix: same "iteration colouring / detailHue" role, but from the continuous (smooth) escape count of a point just off the surface.
- R3 held drag: ro is yawed only, rd is yawed and pitched, so a vertical drag aims off the body (centroid y = 22 or 202 of 224 at pointer top / bottom; centre 112). Fix: pitch ro too.
- R4 background alpha = orbitTrap/10 rises AWAY from the body (corners opaque-ish, the lit halo transparent). Fix: alpha = brightness coverage of the background pixel.

MECHANISM INTERROGATION
- t1 (deepen the kernel): the DE iteration is an escape-time map; HEAD only reads its distance and trap, never its escape potential.
- t2 (physics one step further): the escape potential (Green's function) has level sets surrounding every Julia set; the surface itself occludes ambient light in its folds.
- t3 (promote an intermediate): `ro`/`rd` give each background ray's closest point to the origin for free; the hit normal `n` is already there for AO probes.
- t6 (history): C unread, stays unread.

ADD (2):
  3. Equipotential shells (§12.2E "smooth iteration count"): background pixels evaluate the smooth escape count at the ray's perigee and draw thin shells at each integer level inside the existing halo, tinted by the existing palette. The classic Julia exterior picture, bent by the real 4-D slice, so the shells pinch and swell with the body. Colour Cycles tints them; Detail sets how deep the count runs.
  4. Five-tap DE ambient occlusion (§12.2E "step-count AO"): five probes along the hit normal darken the creases between lobes; multiplies the existing diffuse/ambient terms. Hit pixels only.
FORMULA ADMISSION: both E rows (mine), consume the file's own DE / iteration / normal, no new state or params. Deletion test both ways passes.
FORBID: new fractal, cut-away, palette swap, ripple/spring overlays, reframing the zoom slider.
A PACKING: raw HDR colour in A (unchanged, no reader).

## SHADER: temporal-frequency-decomposition
IDENTITY: the video, with a coloured glow on whatever flickers or oscillates at the chosen temporal frequency.
KEEP VERBATIM: Hann window; DC-detrended 8-sample DFT over the output ring (layer count from textureNumLayers, age 0 = live); phase -> hue; lens (spring code, ×1.8, dead-zone sharpen); click pings; 8 FFT voices; ACES on the glow only; four slider roles; A = display RGBA = writeTexture; alpha formula.

HEAD CHECK: no new provable defect I will fix. Open (engine-structural): the ring holds OUTPUTS, so at Base Blend 0 ("glow only") the analysis sees only its own glow and the frame is black (meanL 0.001, std 0). Needs an input ring from the engine.

MECHANISM INTERROGATION
- t1: one DFT bin says how much energy sits at f, not how much of the pixel's temporal energy is THAT frequency; Parseval gives it from one extra accumulator.
- t2: a lock-in / video-magnification rig adds the band-passed signal back to the picture so the rhythm can be seen in the footage itself.
- t3: `realAcc` after detrending IS the cosine amplitude of the band at age 0 (x_hat(0) = 2·re/ΣW); `meanC` and ΣW are computed and used once.
- t6: history is read as colour; no packing change. Anything added to the base feeds back through the output ring, so the gain must be provably < 1.

ADD (2):
  4. Spectral-purity gate (Parseval tonality): purity = 2|X|² / windowed variance (luma). A clean tone at f keeps the full saturated phase hue; broadband change (a moving edge, noise) fades to a paler, dimmer glow. Never amplifies (gain <= 1), so the HEAD loop gain does not rise.
  5. Eulerian band-pass magnification: the instantaneous band signal 2·re/ΣW (signed, per channel) is added back to the base photo, weighted by purity and Base Blend, a little stronger inside the lens. Tuned flicker visibly breathes harder in its own colour; still pixels get exactly 0. Gain capped at 0.5 so sum |h_k|·gain < 1 over the whole frequency slider.
FORMULA ADMISSION: no §12.2 row claimed (domain-native), no new state / param / binding.
FORBID: new overlays, springs, palette swap, a second history store, writing B.
A PACKING: display RGBA, A = writeTexture (unchanged).

REVISION (review round): idea 5 (band-pass magnification) is DROPPED. It added a signed term to the photo, which the output ring
re-analyses; near the period-4 frequency it left a pixel lit behind a mover and a longer dashed trail.
  5'. Per-channel spectrum tint — `magnitude` is computed per R, G, B and HEAD only averages it (t3, promote an intermediate).
      A clean tone takes the colour of the channels that actually oscillate; every factor <= 1, so no energy is added to the ring.
RESCUE: glow drive (brightness x audio voice) capped at 3.0, falling to 1.8 near Nyquist, so the output-ring loop dies out after motion stops.
