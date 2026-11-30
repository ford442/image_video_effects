# BRIEFS — fork E (gen-koch-snowflake-storm)

## Finding that changes the starting point
HEAD is not the last upgraded version. `001c634d` (opus/batch-27, PR #1656) fixed a white wash and added 3 ideas;
`9b5cd56e` (google-labs-jules[bot], "Fix rotate and float errors, update prelude_migration", in main via PR #1658)
put the file back to its 2026-09-14 text (pasted header, white wash, 3 ideas gone, JSON description reverted).
Base for this pass = the `001c634d` file (salvage), then fixes and 2 new ideas. The white wash the coordinator saw is
that regression.

## Idea card

SHADER: gen-koch-snowflake-storm (3rd pass)
IDENTITY (one sentence): rocking three-lobed ice flakes with budding offspring and spectral 22° halos tumbling
through a dark storm of falling snow around the pointer.
KEEP VERBATIM: `snowflake_sdf`, offspring lobes, `iceHalo` bands, gust ripples, orbit/flutter motion, storm sky,
3-layer parallax snowfall, rime feathers, thundersnow cloud flash, 4 param roles, single ACES.
RESCUES:
  R0. restore `001c634d` (white wash; HEAD meanL .886 / std .027).
  R1. glow hard cut-outs: `edge` divides the min distance by whichever shape won, so it jumps 3x where a child wins
      over its parent (straight-edged wedges in the glow). Use the min of d/size over shapes (continuous).
  R2. pointer and click ripples are mirrored in y (generative present puts storage row 0 at the screen bottom).
  R3. `pow(negative, 2.0)` in `iceHalo` (indeterminate in WGSL) → square by multiplication.
  R4. thundersnow `sin(time*37)` swings full-frame meanL .38↔.59 at ~5.9 Hz at high bass (photosensitivity) →
      slow shimmer under 3 Hz.
  R5. alpha ignored the snowfall (sky/snow alpha .02) → snow coverage added.
ADD (2 native ideas):
  6. Koch generator frost etch — the real Koch snowflake curve (segment IFS folded onto one third) engraved inside
     each parent body, vertices on the offspring lobes; Recursion Depth adds generations continuously. The file is
     named for a curve it never draws (the outline is a sum of sinusoids).
  7. Parhelia (sun dogs) on the existing 22° halo — flat-falling hex plates focus the halo light into two bright
     spots level with each flake, red toward the flake, with white-blue tails along the parhelic circle; they bob
     with the flake's flutter. Chromatic Dispersion + treble, same as the halo.
FORBID: springs, new palette beyond ice blues + the halo's own spectrum, a second particle system.
A PACKING: ACES display RGBA (unchanged); C not read.

## §12.1 interrogation
- 1 deepen the kernel: the "Koch" kernel is a radial sine series, an approximation of the curve; the next-better
  approximation of the same object is the actual IFS curve (idea 6), layered inside so the silhouette stays.
- 2 physics one step further: a 22° halo from hexagonal ice has a first-order companion when plates fall flat:
  parhelia at the same height as the light, with the parhelic tail (idea 7).
- 3 promote an intermediate: `spin` (flutter) is only used to rotate; it now also tilts the parhelion axis.
  `recursionF`'s fraction is thrown away by `i32()`; the etch uses it.
- 6 history: C is not read; nothing here needs state (falling and orbit are analytic).

## Formula admission
No §12.2 row claimed (E owns Golden-angle / Wallis / Boussinesq; none fits). Both ideas are domain-native
(Koch IFS; atmospheric ice optics) and consume quantities the file already has (flake local frame, size,
Recursion Depth, halo radius/width, flutter spin).
