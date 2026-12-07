# BRIEFS — chunk 7 fork f5 (conv-fractal-kernel, reality-tear)

## conv-fractal-kernel (image; band (-113,-112])
**REVISED after first render:** mean membership is ≈1.0 almost everywhere at defaults (boundary 4m(1-m) > 0.05 on 0.7 % px),
so the set-boundary afterimage below could not show. Replaced by Idea 5 **focus pull** (held focal depth, uniform state from
C texel (0,0), real-time τ 0.35 s; A = (focusHeld, clock, 0, -112.5)) and Idea 6 **focus breathing** (magnification about the
optical axis by 1 − 0.06·(0.5 − focusHeld)). The original cards are kept below for the record.

Frame graph: single pass. HEAD writes the same vec4 to writeTexture and dataTextureA: ACES display RGB, alpha = mean
Mandelbrot membership of the 15x15 taps (0..1). Depth: passthrough of readDepthTexture. Not in multipassRegistry, no
nextShader into/out of it (grep at 1d0bfe9). C = this slot's previous A; HEAD never reads it, so A is free to hold STATE
(writeTexture keeps HEAD's RGBA, alpha semantics unchanged for downstream).
New A layout: A.r = held boundary ghost (0..1), A.g = frame clock (time mod 8 s), A.b = 0, A.a = tag in (-113,-112].

Idea Card 5 — **set-boundary afterimage** (C read). The fractal map is a live object: Mouse Warp pans it, ripples perturb it
(Julia), bass widens the window. Where the window straddled the set boundary (boundary = 4m(1-m) of mean membership) and the
map has since moved on, the old boundary lingers as a fading glint line. held = max(boundaryNow, heldPrev·exp(-dt/0.30 s));
drawn = held − boundaryNow (deficit only, after ACES, writeTexture only). Static map → deficit 0 → no smear. Validity: tag
in band AND 0 < dt ≤ 0.5 s, else history = 0 (zero-C / foreign C: nothing drawn, no fade-in).
§12.1: subject-native (the glint already marks the boundary; the afterimage is the boundary's own persistence), visible
under pointer motion (MPATH), bounded (max of decayed ≤ 1, gain exp(-dt/τ) < 1), real-time decay.

Idea Card 6 — **ghost cools through the palette**. A fresh ghost is the white glint colour; as it fades it takes the depth
palette tint (glint → palette), so a pan leaves a white-to-iridescent trail. Colour = mix(palette·0.8, white, smoothstep(0.25,0.8, ghost)).
Formula admission: none of the SATURATED families (deficit-hold + palette ramp; no blackbody/cauchy/fresnel).

## reality-tear (interactive-mouse; band (-114,-113])
Frame graph: single pass. HEAD writes ACES display RGB + "torn" alpha to writeTexture and the same to A. Depth passthrough.
Not chained, not in registry. C unread → A free for STATE; writeTexture keeps HEAD's RGBA.
New A layout: A.r = held burn heat, A.g = frame clock (time mod 8 s), A.b = held scorch, A.a = tag in (-114,-113].

Idea Card 6 — **ember wake** (C read). The burning border is hot paper; when the tear moves (pointer) or the rim writhes
(noise/audio), the paper the border just left keeps glowing and cools: heatNow = burn-border coverage; held =
max(heatNow, prev·exp(-dt/0.35 s)); ember = held − heatNow, drawn as the file's own burn colour cooling to dark red
(ember² → orange core), only outside the current void. Static pointer: only the rim's own flicker leaves embers.
Idea Card 7 — **scorch trail**. A slower held scorch (τ 1.6 s) browns/darkens the photo where the burn edge passed
(multiply toward (0.45,0.33,0.22), ≤ 45 %), bounded, real-time, fades fully; drawn outside void/border.
Validity as above (tag band + dt ≤ 0.5 s). Formula admission: deficit-hold; ember colour reuses burnCore (no blackbody formula).
