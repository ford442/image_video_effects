# Idea Card: gen-ethereal-glass-flora-terrarium (Christmas + Weeks on Fire shader day, 2026-12-13)

Requested by Noah on the shader day ("re-upgrade gen-ethereal-glass-flora-terrarium"). Written before the WGSL edit.

```
SHADER: gen-ethereal-glass-flora-terrarium
IDENTITY (one sentence): impossible glass botanicals with chromatic refraction and neon nectar,
  pollen swirling round them, seen by an orbiting camera inside a geodesic, condensation-beaded
  glass dome.
KEEP VERBATIM: map() flora (glassBranch stems, joints, beat-unfolding petals), pollen spheres,
  the chromatic raymarch and interior march, all six earlier ideas (condensation beads, dew
  meniscus, capillary nectar lumen, spectral dispersion, dome mullions + click mist rings,
  pinnate venation + stomatal pores), the four saved params and their roles, fog, persistence,
  A = ACES display RGBA.
ADD (3 native ideas; all four slider slots are taken, so each is built in at a fixed strength
     and the saved params keep their meaning):
  7. Moss substrate bed: a terrarium has soil. A low cushioned moss floor inside the dome,
     where the glass stems root; the nectar lights the moss in a teal pool under each stem,
     and sporophyte capsules on thin setae catch it as glints. Uses the existing flora
     positions and nectar glow, so Flora Density and Nectar Glow drive it.
  8. Condensation rivulets: the beads on the dome (idea 1) now run. A few beads per lap break
     away and slide down the glass along the meridians, leaving a wet, brighter trail that
     fades behind them. Constant rate, per-column phase.
  9. Humid-air pollen bloom: the terrarium air is wet, so each pollen grain carries a soft
     scattering halo, gathered along the camera ray as it passes near the grains (the main
     march already evaluates the pollen distance). Brighter on treble, like the grains.
FORBID on this file: new sliders or re-mapped params, springs, ripple overlays beyond the
  existing mist rings, thin-film / oil-slick chroma, a new palette outside the teal / magenta /
  gold family.
A PACKING: unchanged, ACES display RGBA in A.
RESCUES (kept apart from the ideas):
  R1. Pointer mapping. The plan has the stems bend and the pollen swarm toward the screen
      point under the pointer, but the well sits at ((x * 2 - 1) * 3 * aspect, (y * 2 - 1) * 3, 0)
      in world space: mirrored in y (generative storage row 0 is the screen bottom, and the
      pointer's y = 0 is the top) and fixed in world x while the camera orbits. The well is now
      the world point under the pointer on the plane through the terrarium centre facing the
      camera. Only pointer behaviour changes.
  R2. Click mist rings were centred at the mirrored point (ripple uv has y = 0 at the top,
      compared against storage uv). Compared in screen space now.
  R3. The mist ring used pow(negative, 2.0), undefined in WGSL, and A history keeps a NaN.
      Squared by multiplication.
NOT TAKEN, noted for Noah: Time Warp multiplies absolute time (camera orbit and bob), so moving
  that slider late in a session jumps the camera. A fix needs a stored phase, and A holds display
  colour with no free channel; left as an open call.
```
