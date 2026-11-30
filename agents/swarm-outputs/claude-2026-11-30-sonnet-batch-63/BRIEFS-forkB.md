# BRIEFS — fork B (sonnet/batch-63): gen-alien-flora-ecosystem, gen-kimi-nebula

Written BEFORE any WGSL edit. Every item already on a file's `Ideas:` line is KEEP VERBATIM. Neither file uses a §12.2 table
row this pass (all four ideas are domain-native); the reserved rows (golden angle, Beer–Lambert, SDF curvature, Boussinesq)
are not claimed.

---

## gen-alien-flora-ecosystem

```
SHADER: gen-alien-flora-ecosystem
IDENTITY (one sentence): an orbiting view over a grid of glowing alien mushrooms on rolling dark soil, caps drying pale from
  the centre, pinhead buds around each stem, threads in the ground.
KEEP VERBATIM: 4 sliders and roles (density, sway, glow, hue shift); terrain, cell lattice, stem/cap/primordia shapes and
  sizes at default density; sway; camera path and mouse orbit/height mapping; species colours; hygrophanous front, guttation,
  allelopathy ring, mycorrhizal spokes, primordia; SSS, rim, fog, alpha; A = pre-ACES display RGBA (C unread).
ADD (2 native ideas):
  1. Foxfire gill light — real bioluminescent agarics (Mycena chlorophos, Panellus) glow from the lamellae. Radial gills
     with short lamellulae on the flat cap underside emit blue-green light; that light pools on the soil under each cap
     (exact parallel-disc view factor from the soil point to the cap disc) and falls off down the stem. Glow slider scales it,
     mids lift it.
  2. Pellucid-striate margin — "translucent-striate when moist": on the water-soaked side of the EXISTING drying front the thin
     margin flesh shows the same gills as radial lines (dark gill, faint foxfire seeping between them); they vanish where the
     cap has dried. Same gill count/angle as idea 1, anti-aliased by pixel footprint.
FORBID on this file: springs / extraBuffer, ripples, IQ palette, spore-particle systems, new species, new params, moving the
  camera, changing the colour scheme.
A PACKING: pre-ACES display RGBA in A; ACES on writeTexture only (unchanged).
```

§12.1 interrogation: (1) deepen the kernel — the cap is a solid dome with a flat disc under it; the next-better mushroom has a
hymenium (gills) on that disc. (2) physics one step further — a glowing hymenium is an area light: it must light the soil and
stem below it (view factor of a disc); thin wet flesh transmits, so gills show through the margin. (3) promote an
intermediate — `capWet`/`capRel` (drying front) now also gate the striae; `plantFrame` (cell hash) sets gill count.
(6) history — C unused, left unused.

Formula admission: the disc view factor F = ½[1 − (h² + d² − R²)/√((h² + d² + R²)² − 4R²d²)] is standard radiative-transfer
geometry, not a §12.2 row. Deletion test: remove both → HEAD's flora; keep only these → still needs the mushrooms.

HEAD defects found by the checklist (rescues, proven before editing):
- R1 upside down in the app: `uv.y = -uv.y` was added on 2026-10-18 from unflipped harness PNGs; the generative blit
  (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`) shows storage row 0 at the screen BOTTOM, and HEAD stores sky in row 0.
  Fix: remove the line.
- R2 ray overshoot into caps: the y-scaled sphere SDF overestimates (gradient up to 2) so rays end INSIDE the cap and are
  shaded with the underside normal (the bright half-moon on every cap; 3.3 % of pixels at default are hits with SDF < −0.01).
  Fix: ellipsoid distance bound with the same zero set.

---

## gen-kimi-nebula (public/shaders/gen_kimi_nebula.wgsl)

```
SHADER: gen-kimi-nebula
IDENTITY (one sentence): a purple/blue emission-and-dust nebula with an ionizing star (Strömgren bubble) at the pointer,
  supernova-shell click ripples, dust lanes and a field of twinkling stars.
KEEP VERBATIM: 4 sliders + NebulaControls; fbm gas + warp + mids/treble layers; palette; every block on the Ideas line;
  ripples; wind swirl; star placement/cutoff, twinkle, blackbody colour, Airy spikes; input mix, chromatic offset, depth, alpha.
ADD (2 native ideas):
  1. Herbig–Haro jets — two deeply embedded protostars drive narrow bipolar jets: a precessing (S-bent) beam, periodic
     emission knots that travel outward (Speed slider), each lobe ending in a bow-shaped working surface ([SII]/Hα red knots,
     [OIII] blue-green at the bow apex), with a dark edge-on disc silhouette across the source. Coordinates bent by the
     existing `warpVec` so the jets sit in the gas; extinguished by the same dust.
  2. Photoevaporation streamers — inside the ionized bubble, gas boiled off the ionization front flows back toward the star
     as fine radial striations that advect inward (direction-vector noise coordinates, so no atan2 seam), brightest near the
     front and scaled by the local n.
FORBID on this file: new star populations, lens-flare ghosts, springs, extraBuffer, IQ palette, new params, re-adding
  Strömgren/dust/PDR/EGG/bow-shock material.
A PACKING: ACES display RGBA in A (unchanged; C unread).
```

§12.1 interrogation: (1) deepen the kernel — the bubble's n² glow is smooth; a real HII region's interior is streaked by
evaporation flows. (2) physics one step further — the same cold globules that cast EGGs form stars, whose accretion drives
jets (HH 34, HH 30). (3) promote an intermediate — `dist`/`Rs`/`ionized`/`nLocal` (streamers), `warpVec`/`extinction` (jets).
(6) history — C unused, left unused.

Formula admission: no §12.2 row. Deletion test: remove both → HEAD nebula; keep only them → no nebula.

HEAD checks to prove before editing (rescues): pointer/click y mirrored in generative presentation; faint-star jitter and
colour rank derived from a time-varying hash (position/colour change every frame).
