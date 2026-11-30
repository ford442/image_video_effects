# BRIEFS — fork D (gen-hyperdimensional-bismuth-lattice, gemstone-fractures)

Written before any WGSL edit.

## HEAD checks

| file | finding | evidence |
|---|---|---|
| bismuth | Iridescence 0 and 1 render identically (`palette` uses `d + iridescence` with period 1). Left open by batch-41 | slider sweep 384×224: 0.0 % px differ. Other three sliders move 22–65 % |
| bismuth | no other new defect found | orientation fix of 2026-11-28 reads right in the flipped view; NaN 0 |
| gemstone | no new defect found | four sliders move 95–100 % px; image input, so no y flip |

Bismuth rescue: remap the palette phase to `0.5 + (iridescence − 0.5)·0.8`. Identity at the 0.5 default (default picture
unchanged); 0 and 1 land on 0.1 / 0.9 and differ. Saved presets away from 0.5 shift hue.

## gen-hyperdimensional-bismuth-lattice

SHADER: gen-hyperdimensional-bismuth-lattice
IDENTITY: an iridescent hopper-stepped bismuth crystal hanging over its molten bath, camera orbiting.
KEEP VERBATIM: 4–8 generation fold, hopper shells, serration; ideas 1–10; orbit camera and the 2026-11-28 y-up fix;
melt plane, crucible glow, foot shadow; four params and roles; ACES; A = display RGBA.
INTERROGATION:
- tactic 1 (deepen the kernel): the melt is a flat shimmer + Fresnel. A real bismuth melt carries an oxide skin.
- tactic 2 (one step further): the crystal was pulled out of the melt, so liquid left on it drains and drips back.
- tactic 3 (promote an intermediate): `tMelt`, `rFoot`, `shimmer` and the crucible term are already there for the bath.
- tactic 6 (history): C is not read; no state added.
ADD:
1. Idea 11 — decant drops: liquid beads gather on the underside, stretch, fall into the bath and send damped rings
   across it. Why here: draining is what happens when a hopper crystal is pulled from the melt.
2. Idea 12 — dross rafts: the oxide skin on the bath, torn open over the hot foot, carried outward by the convection and
   cracked into iridescent rafts with melt glowing in the seams. Why here: every bismuth melt grows this skin; it is the
   same oxide that colours the crystal (palette and Iridescence slider reused).
ADMISSION: both domain-native; no §12.2 row claimed.
FORBID: springs, click fronts, new sliders, extra palette, a second crystal.
A PACKING: ACES display RGBA (unchanged).

## gemstone-fractures

SHADER: gemstone-fractures
IDENTITY: the source photo broken into rotating Voronoi gem shards that read as cut-apart crystal.
KEEP VERBATIM: 3×3 animated Voronoi and the 2026-11-28 F1/F2 start values; per-shard tilt + bounded spin; four params;
R/G/B offset sampling; ideas 1–8; transmission alpha; depth passthrough.
INTERROGATION:
- tactic 1 (deepen the kernel): each shard refracts as one flat window. A cut stone refracts per facet.
- tactic 2 (one step further): a fractured stone shows flat internal cracks that reflect when lit at the right angle.
- tactic 3 (promote an intermediate): crystal-frame coords `pc`, light `Lc`, `ior` and `cellFracture` are already
  computed and unused for any facet structure.
- tactic 6 (history): none read; no state added.
ADD:
1. Idea 9 — pavilion facets (§12.2F Snell vector refraction): eight wedge facets round a central table in the crystal
   frame; `refract()` through each facet normal with the slider's IOR displaces the picture per wedge, and wedges flash
   or go dark as the light angle sweeps them (scintillation), with a faint facet edge.
2. Idea 10 — feather flash (domain-native): some shards (more with Fracture Density) hold a lens-shaped internal crack,
   striated, faintly milky, that flashes silver when the pointer light is square to it and lowers transmission there.
ADMISSION: Snell is on fork D's row list, consumes `ior` and the shard frame; deleting it leaves the same effect.
FORBID: thin-film wash, springs, ripple fronts, new sliders, IQ palette.
A PACKING: ACES display RGBA (unchanged; nothing reads it back).
