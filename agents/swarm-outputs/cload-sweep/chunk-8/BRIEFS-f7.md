# BRIEFS — chunk 8, fork f7 (rainbow-cloud, hybrid-chromatic-liquid)

## rainbow-cloud (band (-137,-136], tag -136.5)
Frame graph: single pass, image effect. HEAD A = (cloudDensity, iridescence, depthFactor, alpha) param pack, read by nothing
(C never read). writeTexture = ACES display colour, alpha = cloud coverage. Depth passthrough. Not in multipassRegistry, no
nextShader into it.
Idea Card — "fallstreak-hole refill" (C read): the pointer punches the veil; behind it the droplets have frozen and fallen out,
leaving a clear channel that re-condenses (τ 0.6 s, real time). State in A: (held punch, clock = time mod 8 s, 0, -136.5).
Only the deficit (held − now) thins the march density, so a still pointer = HEAD exactly. State, not colour: nothing to smear.
Idea Card — "virga plume": sparse, wavy, sun-lit ice-crystal fall streaks in the freshest part of the hole (fallstreak holes
carry virga at their centre). Added to the radiance before ACES, gated on hole > 0.02.
§12.1: native (cloud microphysics), not generic persistence; idea-usage: fallstreak/virga unused (no SATURATED rows).

## hybrid-chromatic-liquid (band (-138,-137], tag -137.5)
Frame graph: single pass, image effect. HEAD A = copy of the display output, read by nothing. writeTexture = display colour
(no ACES on the photo; ACES only on the glint), alpha = luma/distortion. Depth = displaced depth. Not chained.
Idea Card — "cursor wake ripples" (C read): the cursor drags the liquid; where it has been, the surface keeps ringing as the
disturbance relaxes (τ 0.5 s). State in A: (held cursor pull, clock, 0, -137.5). The deficit bends the sample point along the
cursor direction with phase sin(wake·26 − dist·55), so crests run back along the trail (transverse wake). Still cursor = HEAD.
Idea Card — "churned foam": two-scale bubble speckle in the fresh wake (wake > 0.08), fading as it ages.
§12.1: native (liquid surface response); Beer-Lambert absorption considered and rejected (SATURATED, 71 files).
