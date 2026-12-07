# BRIEFS f5 — chunk 5: selective-color, lighthouse-reveal

## selective-color (Voronoi Multi-Focal Selective; band (-73,-72])

**Frame graph.**
- A = `finalColor` (ACES display RGBA; alpha = mask-weighted source alpha + contour). Nothing else reads it: there is no multipassRegistry entry and no nextShader.
- C = this slot's previous A. HEAD never reads it.
- Depth is a pass-through. The islands move on their own: the Voronoi offset is sin(0.2t)·0.5, the fbm drifts at 0.15t, plus ripples and the pointer.

**Idea Card 7 — hand-tint wash lingers (THE READ).**
- A colourist's dye does not vanish the instant an island moves on. The tint wash lifts off the print over ~0.35 s.
- Hold the island coverage H = max(mask, H_prev·exp(−dt/0.35 s)) in real time, with a frame clock in A.
- Colour comes from the islands' CURRENT tint path (`selective`, today's pixels) weighted by max(mask, 0.75·H). No colour is reused from C, so a still frame cannot smear.
- A becomes state: (H, clock = t mod 8 s, 0, tag −72.5).
- Zero C, a foreign tag or dt > 0.5 s means H = mask, which is exactly HEAD.

**Idea Card 8 — watercolour tide line.**
- Dye that lifts off a wet print leaves a darker pigment rim where it dries.
- A narrow band of the fading deficit d = 0.75·H − mask (d in about 0.06–0.25) gets a slight pigment darkening. It traces where the island edge was a moment ago.
- Same state, no extra fetches.

**§12.1:**
- The subject is a hand-tinted mono print, so the temporal behaviour is the tint wash lifting and drying.
- Formulas: exp(−dt/τ) hold and a smoothstep band, the same as the sweep pattern. Not SATURATED.

## lighthouse-reveal (band (-74,-73])

**Frame graph.**
- A = `outColor` (ACES display RGB, straight; alpha = light coverage). Nothing reads A; no chains.
- Depth is a pass-through. The beam rotates at 2 rad/s about the pointer.

**Idea Card 5 — scotopic afterimage / Purkinje lag (THE READ).**
- The eye watching a lighthouse at night keeps seeing the swept scene for a moment after the beam passes. Rod vision is colourless and blue-shifted, so the afterimage is a cool, desaturated, dim reveal that fades in ~0.4 s, trailing the beam.
- Hold the reveal R = max(mask, R_prev·exp(−dt/0.4 s)) in real time (state in A).
- Draw only the deficit (R − mask): it lifts the CURRENT texColour's luma, blue-tinted, at ≤ 0.45 of the full reveal.
- A = (R, clock, 0, tag −73.5). writeTexture alpha is unchanged (coverage).
- Zero or foreign C means R = mask, which is HEAD.

**Idea Card 6 — drizzle glints in the shaft.**
- Drifting drizzle droplets in the beam throw sparkle points (Mie forward glints).
- One hashed candidate per cell on a grid drifting with the mist (and falling). The glint is lit only inside the shaft, brighter when the beam faces the viewer (× swing).
- Cheap: no fetches.

**§12.1:** night-vision persistence is subject-native for a lighthouse sweep. The formulas are not SATURATED.
