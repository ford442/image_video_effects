# BRIEFS — chunk-2 fork f7 (opus/cload-sweep-2)

## vortex ("Clean Vortex", distortion, image input)
FRAME GRAPH: single pass. Definition id `vortex` (shader_definitions/distortion/vortex.json, url shaders/vortex.wgsl). It is NOT the
Tier-B chain `vortex-pass1 → vortex-pass2` (separate files/ids in multipassRegistry.ts); nothing chains into or out of `vortex`.
A = writeTexture = ACES display RGB + alpha (source alpha × funnel transmission × scattering loss, clamped 0.2..1). Depth = source
depth pushed back down each throat (geometry). HEAD never reads C.
HEAD render (256², defaults, t=4): four drifting Lamb-Oseen whirlpools wind the photo into spiral arms; caustic shoulder, dimple
shading. T0=600 + loud: fine, no NaN. No defects found (audio phase is additive already).
IDENTITY: drifting whirlpools in water over the picture.
KEEP VERBATIM: all 7 header ideas, Lamb-Oseen field, the four vortices/orbits, param roles, A packing.
ADD:
 8. Dye-trace wake (THE READ, §12.9 I motion-masked + one-step advected history) — water carries what it shows: last frame's picture is
    fetched one step UPSTREAM along this pixel's own velocity (`textureLoad(C, clamp(pix - v·k))`), so the drifting, winding arms leave a
    short fading trail along the streamlines. Only in moving water (flowMask × streak speed), only where the frame changed (motion mask
    |cur − C| — a still far field / static frame is untouched), history clamped to cur ± 0.2 (neighbourhood-style clamp: a foreign C
    can move a pixel by at most 0.2·k), validity: C.a must be ≥ 0.15 (zero C → nothing). Display space, k ≤ 0.45 → bounded.
 9. Entrained air bubbles — a strong bathtub vortex sucks air down its core: small bright bubbles ride inward-spiralling orbits around
    each throat (radius shrinking over their life, angular speed ∝ local Lamb-Oseen ω), a specular dot each, scaled by Vortex Strength;
    bass adds a few. Stateless (orbit phase from time).
FORBID: generic full-frame trails, spring cursor, ripple rings, IQ palette.
A PACKING: unchanged (ACES display RGBA); C read back as the same display colour.

## multi-fractal-compositor (advanced-hybrid, image input — a layered Droste zoom tunnel of the photo)
FRAME GRAPH: single pass, no chain (only its own JSON). A = writeTexture = ACES display RGB + volumetric alpha
(calculateVolumetricAlpha: always within ~0.16..0.86 — never 0, never 1). Depth = composited layer depth. HEAD never reads C.
HEAD render: nested rotated frames zooming out of the pointer centre, ring windows, crease, misregistration; meanL 0.632. T0=600 fine.
Pre-existing (not changed, open call): `clickIntensity = extraBuffer[10]` reads an engine FFT bin as a "click" parameter (it is audio,
not a click); `mousePos` divides uv by resolution (unused). Stair-step jaggies on the ping-pong fold edges are HEAD's.
IDENTITY: self-similar Droste zoom tunnel of the input picture.
KEEP VERBATIM: all 8 header ideas, the 5 staggered octaves, param roles (Zoom Level / Iteration Count = layer speeds, Domain Warp,
Fractal Blend = fog), A packing.
ADD:
 9. Monitor-feedback zoom trails (THE READ, §12.9 I loop-gain-normalised feedback) — the analogue ancestor of a Droste tunnel is a camera
    pointed at its own monitor. Last frame's picture is read one zoom step closer to the centre (`C(center + (uv−center)/1.035)`), so
    everything flying out of the tunnel drags a short radial trail. Weighted by a motion mask (|cur − C at the same pixel|: zoom speeds 0
    → static frame → no echo), validity test on C.a (this shader's alpha is always 0.15..0.87: zero C and opaque foreign pictures are
    rejected), k = 0.35 → loop gain < 1, display space.
 10. Inner-frame drop shadow — every nested picture sits inside the frame of the octave around it; that frame casts a soft shadow onto the
    picture inside it (offset toward the lower right, inside the box only), fading with the layer window like the crease.
FORBID: generic overlays, palette swaps, a fractal set (the file is explicitly not one).
A PACKING: unchanged (ACES display RGBA); C read back as the same display colour.

§12.1 / admission: both C reads are §12.9 I rows (motion mask; loop-gain feedback), not saturated. Bubbles and frame shadow are
domain-native (no §12 row).
