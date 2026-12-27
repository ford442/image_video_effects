# Idea Cards: further pass on the four cellular automata of ford442/image_video_effects#1888

Date: 2026-12-27. Written after reading and rendering `main` at f0f36a08, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. No overlap with ford442/image_video_effects#1974 or #1975.

- `gen-conway-game-of-life`
- `gen-cellular-automata-tapestry`
- `gen-multi-scale-evolutionary-cellular-gardens`
- `gen-crystal-lattice-growth`

## Shared constraints

- **Params:** saved params stay byte-exact. `zoom_params` is one `vec4`, all four lanes are used in every
  file and the engine has no fifth, so an appended param could not reach the shader. None is added.
- **Default look:** the ideas do show at the default sliders, quietly. The rule of each automaton does not
  change, except in the gardens, where two ideas are deliberately rates in the resource channel.
- **#1888 follow-ups stay:** empty-history soup and seeds, the 2D cell hash and the 8 Hz audio re-deal, the
  notch that scales only its own segment, the 5 % allelopathy rate, the y-up pointer and clicks.
- **State:** `dataTextureA` only, read with `textureLoad` from `dataTextureC`. No `extraBuffer` writes
  (the engine clears it every frame). Slow accumulators must still move in `rgba16float`.
- **Time:** audio never multiplies absolute time. No full-frame flashes.
- **Tone:** new light is bounded before ACES. New display alpha means coverage.

## HEAD renders (SwiftShader, 480x270, JSON defaults, silent, up to 30 s)

- Conway: tiles, bonds, blue and orange trails, gliders on a black ground. One frame is one generation.
- Tapestry: **per-pixel black and white noise, not spots.** See the open call at the end.
- Gardens: pink and teal bands with thin pale seams. Resource sits at its cap nearly everywhere.
- Crystal: thin dendrite, three visible pairs of arms (six arms, odd ones mirrored), bright tip caps.

## Cards

```
SHADER: gen-conway-game-of-life
IDENTITY: neon Life tiles on a coarse grid, black ground, colour telling birth, survival and death
KEEP VERBATIM: the three rules and their morph, soup, audio and mouse seeds, neighbour heat, still-life
  amber, split deaths, glider lean, bezel, strobe, longevity rings, knife-edge, bonds, ash, trail, params
ADD:
  1. Exhaust - a glider leaves a short warm-to-violet plume in the cells it has just left. A glider is
     recognised from the last generation alone: 5 live cells in the 5x5 window, 2 births, 2 deaths, and
     the births centred ahead of the deaths. A blinker's births and deaths share a centre, and a cell
     that comes back to life carries no plume, so oscillators stay clean. Bass brightens it
  2. Birth spark - a new cell opens with a four-point spark at its centre that is a third as bright one
     generation later and gone after that. A cell that died one generation ago and is back (a blinker
     arm) gets none, so no new flicker is added to oscillators. Treble widens it
  3. Quiet graph paper - hairline cell borders, only where the 5x5 neighbourhood holds nothing alive and
     nothing that just died. They withdraw as life comes near
FORBID: a glow on every live cell, full-frame grid, any change to alive / generation / activity
A PACKING: (alive, generation, activity) unchanged; .a was display alpha and only told "written" from
  "empty". It is now max(exhaust heat, 0.004), so that test still holds
```

```
SHADER: gen-cellular-automata-tapestry
IDENTITY: a reaction-diffusion cloth woven over the picture, with stains, threads and hot specks
KEEP VERBATIM: the solver (A, B) and its seed, feed and kill modulation, contour bands, anisotropy,
  nucleus, halo, weft, apoptosis pits, replenishment, stoichiometric rim, furrow, mordant grains, params
ADD:
  1. Dye bleed at crossings - where a warp thread passes a weft thread the dye wicks along the weft, so
     the crossing shows the average colour of the yarn on both sides. Each crossing has its own absorbency
  2. Selvedge - the two long edges are finished: packed linen ribs, over and under, one indigo guard
     stripe, a narrow shadow where the cloth begins. Mids warm the guard thread
  3. Abrash (slow mordant darkening) - cloth that has reacted for long darkens toward iron brown over
     tens of seconds. Horizontal yarn lots take the mordant at different rates and depths, which leaves
     the soft bands of an old rug. It fades slowly where the reaction has gone. Pressing the pointer
     lays fresh, undarkened cloth
FORBID: any change to stored A and B, a painted frame on all four sides, more than 35 % darkening
A PACKING: (A, B, mordant depth 0..1, 1). .z was 0 on main
```

```
SHADER: gen-multi-scale-evolutionary-cellular-gardens
IDENTITY: three species in banded colonies on a green substrate, rules that slowly evolve
KEEP VERBATIM: growth kernel, competition, mycorrhizal transport, Red Queen, pioneer lichen, seed rain,
  allelopathy, litter, founder rings, spores, the encode / decode pair, params
ADD:
  1. Seasons - a slow year (about a minute) crosses the bed from one side to the other as a drain on the
     resource channel: winter lowers it, summer leaves it alone. Growth follows by itself
  2. Drought rim - where colonies of different species touch, and on bare ground next to a canopy, roots
     compete and resource is lost. The seam thins and darkens because the state says so
  3. Flower flecks - five-petal flowers open on mature canopy, more of them in summer, and near a held
     pointer. Treble makes the centres glint. Drawn on writeTexture only
FORBID: any overlay in A, any new factor in the encoding gain, shifting the balance of species
A PACKING: unchanged, the exact encoding of (s1, s2, s3, resource). writeTexture = A plus flowers
```

```
SHADER: gen-crystal-lattice-growth
IDENTITY: thin prismatic dendrite growing from a faceted core on near-black mineral
KEEP VERBATIM: crystalBranch as it is (hopper edges, striae, veils, junctions, caps, notches), twin
  mirrors, core, click fronts, history mix, params
ADD:
  1. Frost beading - rime beads gather on the last stretch of each arm, largest at the tip, and swell
     while the breathing growth front stands still. Each bead has a pale rim and a small highlight;
     treble makes them glint one after another
  2. Sector boundaries - the fields of two neighbouring arms meet on a fine seam halfway between them,
     broken by growth steps. It follows the arms as drawn, mirrored ones included, and goes away when
     two arms close on each other. Mids lift it
  3. Internal reflection - light caught in a thin lamella along the twin plane zigzags outward between
     its two walls and dies away with distance. Bass brightens it
FORBID: filling the ground, thicker arms, more click rings
A PACKING: unchanged, HDR display RGBA
```

## Open call (not changed here)

The tapestry's anisotropy weights use 0.25 +/- 0.12 on the axis taps with 0.05 on the diagonals, so the
Laplacian sums to +0.2, not 0. That feeds A and B every frame; both saturate and the picture becomes
one-pixel noise. With 0.20 +/- 0.12 the weights sum to zero, and the same frame shows ring-shaped spots
that divide. That is a change of rule and of the default picture, which this pass was told not to make.
