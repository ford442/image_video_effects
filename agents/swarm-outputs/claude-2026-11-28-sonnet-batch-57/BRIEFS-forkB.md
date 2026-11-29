# BRIEFS — fork B (ferrofluid pair), written before any WGSL edit

## HEAD findings (verified)

- chrono-core: the confetti round the silhouette is real geometry, not march noise. A 512-step, 0.15-factor
  march at 640x360 shows the same floating beads. Cause: spikes come from a 3D Voronoi sampled at `p`, so any
  feature point hovering off the sphere makes its own detached blob (needle + tip bulb > gap).
  The "white bar at left" is the lit clock tick (an existing idea), not a defect.
- monolith: the static is mostly march error. A 0.1-factor, 800-step march shows smooth rounded liquid metal
  where HEAD (0.5 factor on a field with Lipschitz well above 2, hits accepted while d < 0) shows speckle.
  Fixed 0.005 normal epsilon also aliases at small render sizes.

## gen-aethereal-ferrofluid-chrono-core

IDENTITY: a raymarched ferrofluid sphere bristling with Voronoi spikes, cyan light in the seams, a 12-tick clock ring.
KEEP VERBATIM: sphere + Voronoi needle displacement; params viscosity / spike density / magnetic strength / bioluminescence
and their roles; Rosensweig needle sharpening; chrono clock ring (rate, strike); seam-routed bioluminescence; tip bulbs;
equatorial current sheet; held-pointer orbit and dipole; ACES; alpha and depth meaning.
Interrogation: (1) kernel = displaced-sphere SDF standing in for a free-surface instability; spikes belong to the surface.
(2) spikes stand where the field is strongest, and a strong field pinches droplets off a tip. (3) clockState (index, strike)
only lengthens one tick today. (6) C is unread; stays stateless.
RESCUE: anchor the Voronoi on the free surface (radial projection) so spikes grow from the sphere; no floating beads.
ADD:
1. Escapement field hand — the field is strongest under the lit tick; that lobe's needles stand taller and sharper,
   dwelling then snapping to the next hour. The fluid itself keeps time.
2. Strike droplet pinch-off — each strike launches one bead from the lit tick's tip: it necks, detaches, and falls back
   before the next strike (the one droplet that is meant to float).
3. Studio softbox reflections — strip and overhead softboxes mirrored in the black fluid, weighted by the existing
   grazing term, so needle flanks read as liquid mirror (how ferrofluid is actually lit).
FORBID: new sliders, springs, ripple fronts, palette swaps.
A PACKING: ACES display RGBA (unchanged), C unread.
§12.2 rows: none new.

## gen-auroral-ferrofluid-monolith

IDENTITY: a tall twisted liquid-metal monolith covered in magnetic wrinkles inside green/magenta aurora curtains.
KEEP VERBATIM: box-minus-ridged-noise SDF, glyph formation / treble chaos, mouse pole, all four sliders, the whole
aurora volume (sheath, co-wound field, cusp knots, breakup curtains, red arc, black lanes), spike-tip corona,
ACES + HEAD display gamma.
Interrogation: (1) next-better march of the same SDF: conservative outside the spike shell, fine steps inside, bisection
on overshoot, pixel-footprint normal. (2) liquid metal mirrors its sky; magnetised ferrofluid combs along field lines.
(3) glyphForm and magPole are computed but only scale/push spikes. (6) stateless; stays so.
RESCUE: the march + normal fix above.
ADD:
1. Aurora mirrored in the metal — the existing Fresnel sheen reflects the curtains (their tint, azimuthal folds and the
   red arc at its latitude) instead of a flat pale cyan.
2. Dipole flux-line glyphs — grooves and polished ridges along the field lines of the mouse pole (level sets of
   rho^2/r^3), faint at rest and cut deep when bass forms the glyphs.
FORBID: more aurora layers, springs, new sliders.
A PACKING: ACES display RGBA (unchanged), C unread.
§12.2 rows: none new (HEAD's Schlick term is reused where it already sits).
