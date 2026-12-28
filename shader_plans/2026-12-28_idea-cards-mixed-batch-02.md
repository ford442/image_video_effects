# Idea Cards: mixed batch 02 (rainy window, cinematic flare, slit scan, luma sort)

Date: 2026-12-28. Written after reading and rendering `main` at 267c0a21, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `glass-wipes`
- `cinematic-flare`
- `chrono-slit-scan`
- `luma-pixel-sort`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no new state and no packing change. Anything that remembers does so through what A / C already hold.
- **Time:** no audio, slider or pointer value multiplies absolute time in anything added.
- **Rescues** are repairs of defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (SwiftShader, painted dusk-city source, default params)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| glass-wipes | city behind ruler-straight vertical rainbow columns | audio +0.02 at T=600 moves 94.9 % of pixels: beads and blade teleport with the music |
| cinematic-flare | large halo, starburst, hexagon ghosts | white specks and a white hairline through the light; each lamp's streak is a row of separate copies |
| chrono-slit-scan | photo re-exposed by passing slits, fading to black behind them | stored alpha reaches -36,154 / +35,242; black and neon blobs; hard vertical cuts; audio +0.02 at T=600 moves 99.8 % |
| luma-pixel-sort | almost the untouched photo, slightly soft | sort taps re-rolled every frame; half-texel blur everywhere |

## Cards

```
SHADER: glass-wipes
IDENTITY: a rainy pane over the photo: beads run down it, a blade sweeps it, the water film shines in film colours
KEEP VERBATIM: wetness / flow / thickness solver, bead cell hash, hand wiper, autonomous elastic sweep, inverted
  drop-lens, squeegee residue line, thin-film colour, click splashes, params Rain Intensity / Wiper Size /
  Distortion / Drying Speed
INTERROGATION: tactic 3, promoted intermediates: coverage decays slowly and wetness is cut at once by a blade, so
  coverage minus wetness is a memory of "this glass was just wiped" that the file already stores and never reads.
  Tactic 5: what does a driver name? The fog, the beads that hang and then run, the smeared headlights.
ADD:
  1. Breath fog - unwiped, dry glass mists over and scatters the photo. Running beads cut clear tracks through it,
     the blade clears it, and it creeps back as the wiped memory fades
  2. Pinned beads - a bead sticks to the glass, swells, then lets go and darts, and its track wanders instead of
     following a ruler
  3. Headlight smear - the blade leaves a film of fine horizontal grooves, so for a moment behind it bright points
     stretch into vertical streaks
FORBID: more rainbow, more rings, a second blade, lightning
RESCUES:
  a. Bead fall and blade stroke multiply absolute time by bass / mids. Constant rate plus a bounded audio offset
  b. The film's per-band hue read plasmaBuffer[1..8], which does not exist. It now reads the FFT bins, interpolated
     so the eight bands do not cut the frame into columns. A silent picture does not change
  c. Depth was read with working-size texel coordinates; now sampled at uv
NOTED, NOT CHANGED: the wiper spring in extraBuffer[133..138] is inert (the engine zeroes it each frame), so the hand
  wiper sits exactly on the pointer
A PACKING: raw (wetness, flow, thickness, coverage), exact 5-tap C loads, ACES on writeTexture only; unchanged
```

```
SHADER: cinematic-flare
IDENTITY: a cinema lens looking into a light: halo, starburst, ghosts on the axis and an anamorphic streak
KEEP VERBATIM: streak, Cooke ghosts, iris-polygon chain, spectral spikes, lens dirt, veiling glare, halo, grain, click
  deflection, params Flare Intensity / Streak Length / Chromatic Shift / Bloom Threshold
INTERROGATION: tactic 2, follow the light on past the glass. It is clipped by the barrel, it passes through the film
  and comes back, and on a digital back it bounces off the photosite grid.
ADD:
  1. Film halation - light goes through the emulsion, reflects off the film base and re-exposes the red layer from
     behind: a red-orange ring round every highlight, seen only on the darker side
  2. Cat's-eye clipping - off-axis ghosts are cut by the lens barrel, so the hexagons near the frame edge close into
     lemon shapes and those near the centre stay whole
  3. Photosite lattice - the sensor's pixel grid is a grating. Its reflection returns as a small lattice of dots round
     the light, each order spread from blue (inside) to red (outside)
FORBID: another ghost chain, rain, an IQ palette, lifting the whole frame
WHY NOT A §12 ROW FOR ALL: halation is §12.2 A (9 files). Lens-flare ghosts are saturated and not used again: idea 2
  changes the shape of the ghosts that exist, idea 3 is a grating, not a ghost
RESCUES:
  a. sin(x)/(x + 0.001) has a pole at x = -0.001: white specks and a hairline through the light. A true sinc
  b. The streak is 14 fixed taps, so every lamp prints 14 copies of itself. A static per-pixel offset (interleaved
     gradient noise) fills the gaps
  c. Lens dirt re-rolled its hash every frame. Dirt sits on the glass: the same speckle, held still
A PACKING: ACES display RGBA, exact C load, unchanged
```

```
SHADER: chrono-slit-scan
IDENTITY: moving slits re-expose the photo while everything they have left fades
KEEP VERBATIM: golden-ratio slit positions, smooth-union field, warp, jaw lip, transport weave, moving heads, cross
  runners, click fronts, held drag, noise decay, early exit, params Slit Count / Width / Speed / Feather
INTERROGATION: tactic 5, ask a slit-scan operator and a photo-finish judge. The artwork moves while the slit is open;
  colour is laid down through separate filters; and the film has a clock on its edge.
ADD:
  1. Artwork drift - the backing art slides sideways while the slit crosses it, near things further than far ones, so
     each pass prints the photo stretched here and squeezed there. This is what a slit scan is for
  2. Trichrome slit - three filters sit across the slit, so red, green and blue are exposed a moment apart. The gate
     creeps between them and leaves colour fringes on horizontal edges
  3. Photo-finish clock - each slit burns a time scale into the bottom edge of the film as it passes: a short tick
     every tenth of a second, a long one every second. Fast slits space the ticks wider
FORBID: VHS noise, tunnel zoom, a rainbow wash, numbers or text
RESCUES:
  a. The smooth union goes below zero, and exp(-dist * 90) then exceeds 1: the mask passes 1, the blend extrapolates and
     feeds back. This is the +/-35,000 alpha and the black and neon blobs. Distance floored at 0, mask capped at 1
  b. Slit position multiplies absolute time by mids. Constant rate plus a bounded offset
  c. The warp switches on at a hard radius and jumps the distance: vertical cuts in the picture. Faded in
  d. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: linear history RGBA, exact C load, ACES on writeTexture only; unchanged
```

```
SHADER: luma-pixel-sort
IDENTITY: pixels above a luma cutoff are swapped for brighter neighbours along one steerable axis
KEEP VERBATIM: Fibonacci taps squashed onto the span axis, 25-comparator network, sticky latch from C.a, bass threshold
  drop, depth and pointer weighting, palette tint, params Luma Threshold / Sort Length / Sort Angle / Palette Mix
INTERROGATION: tactic 1, compare with a real pixel sort. There the k-th pixel of a run shows the k-th value, runs are one
  row thick with ragged ends, and the last value smears on. HEAD sorts nine taps and then shows the same rank everywhere,
  so the default picture is almost the source.
ADD:
  1. Rank ramp - the rank a pixel shows follows its place in the run, dark at the head and bright at the tail, so each
     run reads as a sorted gradient
  2. Ragged rows - the image is cut into thin rows along the span axis; each row draws its own run length and starting
     point, so runs end like torn threads
  3. Spill - the bright tail of a run bleeds on along the axis through C, losing light on the way, and stops where it
     falls under the Luma Threshold. Sort Length sets how far it carries
FORBID: RGB split, block glitch, scanlines, scrolling the photo
RESCUES:
  a. Tap noise re-rolled its hash every frame. The same noise, held still
  b. That noise was one number added to x and y, a diagonal bias at every Sort Angle. It now runs along the axis
  c. uv had no half-texel offset, so every pixel, sorted or not, was a 2x2 blur
  d. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: ACES display RGBA, .a = sorted coverage; unchanged. Spill reads C.rgb in display space and blends in display
  space, so tone mapping does not compound. It never writes .a, so the latch keeps its meaning
```
