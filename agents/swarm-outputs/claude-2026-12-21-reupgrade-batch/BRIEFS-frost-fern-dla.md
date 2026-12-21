# Idea Card: gen-frost-fern-dla (2026-12-21, written before the WGSL edit)

HEAD render (SwiftShader minirender, 256 px, 60 frames to t = 6, defaults, silent): meanL 0.293, stdL 0.228, meanA 0.617, nan 0, no validation error. Fronds grow from the pane edges and the rare interior seed over the night street; healthy. §3b check: `atan2` only inside `cos(6·Δ)` (periodic, no seam); `normalize` arguments have z = 1; per-frame `rnd` re-roll drives a stochastic state update, not a displayed term (no strobe); pointer and ripple y are flipped for generator rows. RESCUES: none.

```
SHADER: gen-frost-fern-dla
IDENTITY (one sentence): fern frost creeps across a window pane by vapour-limited DLA with inherited hexagonal axes — long stems, 60° fronds, cyan fresh fronts cooling to white — and stays, over the refracted picture or the night street.
KEEP VERBATIM: 4 saved params and roles (Growth Speed, Fern Sharpness, Breath Radius, Frost Opacity); the vapour diffusion + screening + cos(6Δ) alignment growth rule; edge / interior seeding; click seed; breath melt; frosted refraction, relief, cyan fresh glow, sparkle; A packing (ice, vapour + 1, axis θ, freeze time).
MECHANISM INTERROGATION:
  tactic 3 (promote an intermediate): θ (the crystal c-axis) and the smoothed ice thickness `cover` are already computed per pixel and only used for growth / relief.
  tactic 2 (the real thing): window ice between crossed polarisers shows birefringent interference colours set by axis and thickness; breath melts a hole whose rim goes glassy-wet and refreezes; snow crystals nucleate as six-armed stars; fresh dendrite tips glitter.
  tactic 6 (free channel): A.a (freeze time) is unused on non-ice pixels — it can carry the melt time there with no new state.
ADD (4 native ideas):
  1. Birefringent facet colour along mature branches — ice older than ~2 s shows a low-order interference tint (thin-film style cosine spectrum) whose order is set by local thickness `cover` and whose hue rotates with the inherited axis 2θ, so each crystal domain reads as its own pale colour. Weighted by maturity, so fresh cyan fronts are untouched.
  2. Warm breath-melt halo with a refreezing glaze — while the pointer is held, the ice ring just outside the breath radius glows amber (melting rim); melted pixels store their melt time in A.a, and for ~4 s after release the cleared glass shows a wet meltwater glaze (darker, glassy, a specular streak) that fades as the rim regrows into it.
  3. Click-seeded nucleation stars — a click now freezes a six-armed star (arms ~7 px along the seed axis' 0/60/120°) instead of a 2.5 px dot, all arms carrying that axis, so the stellar dendrite grows on from six tips; a brief white nucleation flash marks the birth.
  4. Audio crystalline shimmer along fresh tips — treble drives a glint that travels along each young frond in its own axis direction (stateless phase `dot(pos, axisDir)·k − t·w`), only on ice younger than ~1.5 s with few ice neighbours (the tips). Zero in silence.
FORBID on this file: springs / extraBuffer state, ripple shockwave rings, IQ palettes, a second growth model, changing the growth rule or seeding rates, new params, tone-mapping stored state.
A PACKING: (ice 0|1, vapour + 1, axis θ, freeze time s on ice | melt time s on cleared pixels | 0) — A.a meaning extended for non-ice pixels only; no reader of A.a on non-ice pixels in HEAD.
PARAMS: no new params (only zoom_params.xyzw exist and all four are saved). 1 is ambient (subtle, ≤ ~10 % tint), 2 rides the held pointer + Breath Radius, 3 rides clicks, 4 rides treble. 2–4 are zero at rest / in silence.
```
