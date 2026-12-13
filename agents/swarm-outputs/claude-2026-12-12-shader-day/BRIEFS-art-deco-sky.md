# Idea Card: gen-art-deco-sky (Christmas + Weeks on Fire shader day, 2026-12-12)

Written before any WGSL edit. Batch: Claude (Opus 5.5), re-upgrade list item 18
("radial tessellation / sunburst detail") from `shader_plans/2026-12-12_christmas-wof-day.md`.

```
SHADER: gen-art-deco-sky
IDENTITY (one sentence): an endless night ascent up a black-marble and gold Art Deco
  tower, with a stepped gold sunburst fanning across the zenith sky.
KEEP VERBATIM: tower SDF (ziggurat setbacks, fluting, columns, gold band + motif,
  background towers), materials 1/2/3, camera orbit and ascent wrap, lighting, window
  flicker, mullions, elevator cabs, stepped zenith sunburst rays, drag searchlight,
  click skyline halos, temporal blend, A packing, all four saved params.
ADD (3 native ideas):
  1. Radial fan tessellation in the zenith sky: the sky between the sunburst rays is
     tiled as a stepped fan vault, concentric rings (the existing four tiers) of
     fan-shaped lacquer tiles whose count halves at each tier (48, 24, 12, 6), with
     thin gold grout lines and alternating lacquer shades. Belongs here because the
     sunburst already tiers by elevation; the tiles are that same tiering, filled in.
  2. Sunburst ray detail: alternating major and minor rays (minor rays thinner and
     starting one tier higher) and a stepped chevron tip where each ray crosses a tier
     edge. Deepens the existing Idea 3 rays rather than adding a new motif.
  3. Facade sunburst relief: the gold band on each face of the central tower carries an
     engraved fan of rays spreading up from the band's lower centre (a deco spandrel).
     Shading only (albedo grooves and a gold ridge glint), no SDF change, so the
     silhouette, raymarch and depth are untouched.
SLIDERS: Gold Glow scales all three ideas; Fog Density thins ideas 1 and 2 as it
  already thins the sunburst. No new params: the renderer exposes only
  zoom_params.xyzw and all four are in use (extra_params is not wired anywhere).
FORBID on this file: new geometry that changes the silhouette, springs, extra ripple
  overlays, IQ palettes, palette swap away from gold / black / night blue.
A PACKING: unchanged, pre-ACES history RGB + coverage alpha (ACES on display).
RESCUES: none taken. Noted for Noah, not changed: the ascent offset is
  time * Ascent Speed, so moving that slider jumps the view (SHADER_UPGRADE_BATCH 3b).
  The camera's vertical term is negated (rd = uv.x*uu - uv.y*vv) while 3b says the
  generator stage presents storage row 0 at the bottom; worth a look on a real GPU.
```
