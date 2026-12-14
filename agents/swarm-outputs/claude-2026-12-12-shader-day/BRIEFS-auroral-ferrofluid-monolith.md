# Idea Card: gen-auroral-ferrofluid-monolith (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), fourth round of single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-auroral-ferrofluid-monolith
IDENTITY (one sentence): a spiked liquid-metal pillar on a twisting magnetic field, raymarched, wrapped in a volumetric aurora that clings
  to it, with flux-chain droplets, capillary ripples, an oxygen-red afterglow in C and a pointer that orbits as the magnetic pole.
KEEP VERBATIM: the thirteen Ideas in the header (sheath, co-wound field, corona, cusp whorls, substorm bands, red arc, black-aurora lanes,
  mirrored sky, flux glyphs, flux-chain droplets, capillary ripples, afterglow, pulsating patches), the 2026-11-28 pole fix, the
  2026-11-30 substorm rescue, the march rescue, the A packing (ACES display RGBA), the four saved params.
ADD (3 native ideas; the volume and the metal, no new march):
 14. Field-line rays: the aurora's fine structure is field-aligned. Inside the volume the same dipole flux coordinate the surface
     glyphs use (rho^2 / r^3 about the pole, in the twisted field frame) cuts thin bright rays through the curtain, drifting at a
     constant rate; bass deepens them. The glyphs on the metal now continue into the veil as the same lines of force.
 15. Sheath spill: the curtain that clings to the pillar lights it. One sample of the aurora density a little off the surface tints
     the dark chrome in the local aurora colour, strongest on exposed spike flanks and weakest in the valleys. (HEAD's metal only
     mirrored an analytic sky; it never felt the actual curtain.)
 16. Onset surge: a click (the shader never read ripples) launches a substorm-onset surge from the clicked point: a folded, expanding
     bright front that runs through the curtain and flashes over the metal, with a trailing glow, for about five seconds. The newest
     click only.
FORBID on this file: new geometry in map(), a second march, new passes or buffers, changing the A packing, changing the saved
  params' meaning, any pointer remapping.
A PACKING: unchanged (ACES display RGBA; C read stays the afterglow's).
RESCUES: none found.
CHECKED, not changed: pointer mapping (screen-up = 0.5 - y, matches uv.y up in generative); time x audio (the 2026-11-30 rescue
  already made the bands constant-rate); pow bases (clamped); the afterglow in C (decays per channel, max not add, so no compounding);
  depth (near = 1, miss = 0 by this shader's own contract).
```
