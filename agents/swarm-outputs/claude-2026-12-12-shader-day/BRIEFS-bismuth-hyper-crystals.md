# Idea Card: gen-bismuth-hyper-crystals (Christmas + Weeks on Fire shader day, 2026-12-12)

Written before any WGSL edit. Batch: Claude (Opus 5.5), re-upgrade list item 7
("hopper growth or faceted specular") from `shader_plans/2026-12-12_christmas-wof-day.md`.

```
SHADER: gen-bismuth-hyper-crystals
IDENTITY (one sentence): a folded, slowly rotating bismuth hopper crystal of stepped
  terraces, washed in thin-film oxide iridescence.
KEEP VERBATIM: abs-fold loop and fractional fold growth, steppedBox staircase,
  nucleation seed under the pointer, fold-lineage colour, twinning seams, Bragg
  flashes, per-terrace oxide film, molten growth front, near-miss rim, camera framing,
  bounding-sphere march, all four saved params and their roles, A packing.
ADD (3 native ideas):
  1. Hopper hollowing: each stepped box's face centres sink below its edges in three
     stair steps, the way real bismuth grows (edges outrun face centres and leave
     skeletal, stepped pits). The pit deepens with the existing growth cycle, so the
     terraces now step down into each face as the crystal grows.
  2. Faceted specular: a second, wide-epsilon normal averages over the stair risers
     and gives each terrace face one flat mirror normal; a tight mirror lobe from it
     (sharpness still from the Specular slider) flashes whole facets at once, tinted by
     the film colour as a metal would, plus a Schlick Fresnel sheen in the
     complementary film phase at glancing angles.
  3. Terrace-lip glints: where the fine normal turns away from the facet normal (the
     stair risers and hopper rims), a thin warm line catches the key light, so the
     staircase edges read as sharp metal lips.
SLIDERS: Complexity, ColorShift, GrowthSpeed, Specular keep their roles. Hopper depth
  follows GrowthSpeed's growth cycle (with a small floor), facet sharpness follows
  Specular. No new params: the renderer exposes only zoom_params.xyzw and all four are
  in use (extra_params is not wired anywhere).
FORBID on this file: replacing the fold loop, a new palette, springs, ripples,
  shockwaves, raymarched scenery around the crystal.
A PACKING: unchanged, HDR linear RGB (pre-ACES) + semantic alpha; C read back as HDR.
RESCUES: none taken. Noted for Noah, not changed: GrowthSpeed multiplies absolute
  time (growthPhase = time * z * 0.1), so moving that slider jumps the rotation and
  growth (SHADER_UPGRADE_BATCH 3b). Screen y is flipped (0.5 - uv.y) while 3b says the
  generator stage presents storage row 0 at the bottom; worth a look on a real GPU.
```
