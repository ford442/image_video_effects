# BRIEFS — fork f4, chunk 10 (poly-art, mouse-chromatic-explosion)

## Frame graphs (HEAD, origin/main 51cabea)
- **poly-art**: single compute pass. A = ACES display RGBA (same as writeTexture), never read (C unused). Alpha = source alpha
  (seed sample); depth = pass-through. Not in multipassRegistry, no nextShader chain (grep clean). No extraBuffer → deterministic.
- **mouse-chromatic-explosion**: single pass. A = ACES display RGB + displacement-based alpha (copy of writeTexture), never read.
  Alpha = depthAlpha (translucency from displacement); depth = pass-through. No chain, no extraBuffer.

## Idea cards
### poly-art (band (-171,-170], A.a = -170 − 0.99·fract(t/8) carries tag + clock)
- **C read — Idea 5 "re-cut facet glint"**: when the Voronoi lattice re-cuts under the moving pointer (the cell id at a texel
  changes), the freshly cut facet catches a specular glint that dies in τ ≈ 0.2 s — like a newly cleaved crystal face. A = pure
  state: r = held glint (0..1), g,b = this texel's cell id (integers, exact in f32). Event = valid C AND prev id ≠ now id.
  held = max(event, prev.r·exp(−dt/τ)); drawn after ACES on the lit facets only (spark = smoothstep on facetShade), gain ≤ 0.35.
  Still pointer → no id change → 0 change; invalid/foreign C → no event (frame 1 = HEAD). Exercised with MPATH.
- **Idea 6 "facet tumble"**: a re-cut facet starts tilted (per-cell hash tilt × held) and settles flat as the glint decays, so its
  flat shade swings then rests. State-driven (held scalar from A), applied to the shading normal pre-ACES — no C colour enters HDR.
- **Idea 7 "facet colour quantisation by cell average"**: not used. Instead, if a default-visible idea is needed: **"rim
  darkening toward the cell boundary"** (ambient occlusion in the crease, m_dist-based) — gentle, visible at defaults where the
  edge pass is off (Edge Width default 0). Decide after measuring; max 3 new ideas.
- Formula admission: exp decay, max-hold, hash tilt, smoothstep — none SATURATED.

### mouse-chromatic-explosion (band (-172,-171], A.a = -171 − 0.99·fract(t/8))
- **C read — Idea 3 "spectral comet trail"**: the pointer's prism glow (glow + halo intensity) is a light source; when it moves,
  the spot it left keeps glowing in ITS wavelength for τ ≈ 0.2 s (phosphor-like persistence of the emissive part only). A = state:
  r = held intensity, g = held wavelength (0..1), b = 0. held = max(now, prev·exp(−dt/τ)); the colour switches to now's wavelength
  when now dominates. Draw the deficit (held − now)·gain·wavelengthToRGB after ACES. Still photo + still pointer → deficit 0.
- **Idea 4 "second-order spectrum ring"**: a real prism/grating throws a fainter second-order spectrum outside the first, in
  reversed order. Faint annulus at r ≈ 0.22 around the pointer, width ~0.03, wavelength reversed 680→430 across it, intensity
  ∝ prismStrength, added pre-ACES like the existing halo (it is HDR light of this frame, not C). Visible at defaults.
- Formula admission: exp decay, max-hold, gaussian ring, existing wavelengthToRGB — none SATURATED.

## §12.1
Subject-native temporal behaviour (cleave glint; emissive persistence of the prism light), bounded (max-hold of [0,1]/bounded
scalars, real-time decay with dt ≤ 0.5 s gate, band tag validity), display-space draw after ACES, alpha/depth unchanged, params
byte-exact, no new ids.
