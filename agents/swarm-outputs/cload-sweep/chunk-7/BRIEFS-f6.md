# BRIEFS — chunk 7 fork f6

## liquid-volumetric-zoom (interactive-mouse, single pass)
Frame graph (HEAD): writeTexture = ACES display RGBA (alpha = volumetric alpha physics); A = same display RGBA (nobody reads it);
C unused; depth out = baseDepth (0 = near). Not in multipassRegistry, no nextShader into/out of it.
Layer 0 (layerDepth 0) is a pure zoom of the source: no flow, spin or parallax, so its motion is exactly the zoom.
Idea card — zoom-burst highlight streaks (C read): a long exposure while the lens zooms. A holds the front layer's highlight
colour (STATE), held as max(now, prev·exp(-dt/τ)), τ = 0.12 s / max(fg speed, 1); only the deficit is drawn after ACES.
Validity: A.a tag band (-115,-114] carrying the clock (time mod 8 s), dt ≤ 0.5 s, no front-layer wrap this frame.
Idea card — aerial-perspective absorption: water takes red first; the per-channel transmittance is tilted around depth 0.5,
with green = HEAD's scalar fog, so near is warm and far is cool and the frame's overall tint stays the same.
§12.1: subject-native (zoom lens + liquid medium); no SATURATED formula (max-hold deficit, Beer–Lambert).

## hyb-kaleidoscope-pulse (hybrid, single pass)
Frame graph (HEAD): writeTexture = display RGBA after ACES (+ dither); A/B not written; C unused; depth passthrough.
Not chained, not in the registry.
Idea card — pulse wake (C read): the pulse/star glow is a lit wavefront in glass. A.r holds the combinedPulse energy (STATE),
decayed exp(-dt/0.3 s); the deficit is drawn after ACES in the pulse's own tint. A.g = clock, A.a = -115.5 (band (-116,-115]).
The image under the wedges is never held.
Idea card — pulse lens ripple: the ring's radial slope (cos of the same wave × the same envelope) shifts the view radially
before the fold. The fold keeps the radius, so the mirrors stay exact.
