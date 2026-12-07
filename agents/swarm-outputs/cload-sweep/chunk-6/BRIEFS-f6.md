# BRIEFS f6 — chunk 6: mouse-hyperbolic-navigator, impasto-swirl-bilateral

## mouse-hyperbolic-navigator (A.a band (-95,-94], tag -94.5)

**Frame graph.**
- A (HEAD): ACES display RGBA (`display` = mapped colour, alpha = hDist/3 · srcA), written but read by nothing.
- writeTexture: acesToneMap(display.rgb) (double tone map, HEAD), alpha = hDist/3 · srcA.
- Depth: pass-through of readDepthTexture.
- No chain: `grep -rn mouse-hyperbolic-navigator shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON. C = this slot's previous A.

**Idea 7 (THE READ): hyperbolic coasting.** Moving through the Poincaré disk is travel along a geodesic, not a teleport. HEAD jumps the Möbius view point `a` to the pointer target every frame. The view point now travels along the hyperbolic geodesic from last frame's point toward the pointer target, closing exp(−dt/0.3 s) of the remaining hyperbolic distance per frame, in real time.
- State is spatially uniform. Every texel stores A = (y.x, y.y, clock = time mod 8 s, −94.5), where y is the disk-saturated pointer view point. Each texel reads ONE texel, `textureLoad(dataTextureC, (0,0), 0)`, so it costs nothing per pixel (chunk-5 lesson).
- Geodesic step: w = Möbius(target, prev) (target seen from prev); |w| → tanh(k · atanh|w|) with k = 1 − exp(−dt/τ); map back with the inverse Möbius.
- The glide runs in the saturated (|y| < 0.94) space. The raw view point is recovered by the exact inverse of HEAD's saturation, then HEAD's bass nudge and saturation run as before. Once settled the picture is byte-identical to HEAD.
- Validity: tag in band, dt ∈ (0, 0.5] s, |prev| < 0.95. Otherwise the point starts at the target (no fade-in, nothing to latch).
- Colour is never reused, so a still pointer cannot smear and nothing can strobe. Gain < 1 toward a clamped target, so no runaway.

**Idea 8: tile vertex studs.** Where an angular mortar seam crosses a horocycle ring gutter (a tile vertex of the tessellation) a small bright stud sits, sized with the conformal factor (1 − r²) so it shrinks toward the rim like the mortar. No extra fetch.

## impasto-swirl-bilateral (A.a band (-96,-95], tag -95.5)

**Frame graph.**
- A (HEAD): not written. Display-referred output, no ACES.
- writeTexture: finalColor (display), alpha = ink alpha.
- Depth: pass-through.
- No chain: only its own JSON. C = this slot's previous A (HEAD left it at whatever the slot had; now this shader owns it).

**Idea 3 (THE READ): slumping impasto relief.** Thick paint does not vanish when the swirling dot screen moves off it. The raised dot that was there slumps and levels out over ~0.4 s, leaving a soft relief ridge in the old position.
- A = (held dot relief D, clock, 0, −95.5).
- D = max(dotNow, D_prev · exp(−dt/0.4 s)), where dotNow is a feathered dot coverage × ink density.
- Exact same-texel `textureLoad(dataTextureC, coord, 0)`. Only the deficit D − dotNow is drawn, as a shadowed trough (darken by the relief) on writeTexture only. A holds the scalar, never colour.
- Visible at defaults: the swirl (sin(t·0.4)) keeps rotating the screen around the cursor.
- A still pointer far from the cursor zone: dots fixed, so the deficit is 0 and the picture equals HEAD.

**Idea 4: wet-ink stroke sheen.** The Sobel edge strokes are drawn as thick ink lines. Their flank facing the upper-left light (the same light as the dot domes) carries a faint sheen, from the Sobel gradient direction. No extra taps.

**Formula admission.** Both reads are state holds with real-time exp decay (§12.9 I family, not saturated). Geodesic interpolation and the vertex stud are new to the catalog. The sheen reuses the existing dome-light direction.
