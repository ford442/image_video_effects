# Idea Cards: mixed batch 04 (aero prismatic, neural voronoi, crystal facets, CRT phosphor)

Date: 2026-12-28. Written after reading and rendering `main` at fc711361, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `aero-chromatics-prismatic`
- `hyb-neural-voronoi-feedback`
- `crystal-facets`
- `crt-phosphor-decay`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no packing change. A stays ACES display RGBA in all four, C is read with exact `textureLoad`.
- **Time:** no audio, slider or pointer value multiplies absolute time in anything added.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (software GPU, painted house-tree-figure scene with depth, 960x528, default params)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| aero-chromatics-prismatic | soft prism round the pointer; everywhere else the photo has collapsed to flat grey, pure green, red and black | the collapse happens within half a second and stays: stored display colour is tone-mapped again every frame |
| hyb-neural-voronoi-feedback | pale cells with bright somas, thin white seams, speckle dust | solid white wedges where no site is within 1.0 (0.2 % of the frame); at T=600 a mids change of 0.02 moves 8.3 % of pixels, bass 5.9 % (0.9 % and 0.1 % at T=0) |
| crystal-facets | a cut gem round the pointer with mirrored and clear facets | treble sparkle re-rolls its hash every frame, on whole facets |
| crt-phosphor-decay | scanlined, triad-masked photo with fringed corners | after the source goes black, mean luma is still 0.21 five seconds later: the phosphor never goes out |

## Cards

```
SHADER: aero-chromatics-prismatic
IDENTITY: the photo as smoke in a wind tunnel, trailing off the pointer, with a glass prism lens at the pointer
KEEP VERBATIM: luma-driven advection, radial pointer wind, vortex shedding, Karman street, Schlieren refraction, per-channel
  trails and decay, Bernoulli thinning, Cauchy lens, params Wind Force / Smoke Decay / Chromatic Split / Source Intensity
INTERROGATION: ask an aerodynamicist and a cloud photographer where colour comes from in moving air. A blunt body in a fast
  stream pushes a curved shock ahead of it that bends light. Air that expands over a wing cools, its vapour condenses to
  droplets of one size, and they diffract sunlight into iridescent bands. Tunnel models are covered in wool tufts.
ADD:
  1. Bow shock - a thin curved front stands upstream of the pointer and sweeps back along the Mach angle. The photo is
     displaced across it, a little differently per channel, with a bright and a dark line. Wind Force sets the Mach number:
     more wind brings the front closer and folds it back; below Mach 1 there is none
  2. Aerodynamic iridescence - just behind the pointer the expanded air condenses. Droplets grow downstream, so the
     diffraction colours run through their orders in bands along the wake. Chromatic Split sets the colour
  3. Tufts - short threads glued in a grid stream along the local wind round the pointer and flutter in its wake
FORBID: smoke rake and knife-edge colour (those belong to `aero-chromatics`), neon, particles, a new solver
RESCUES:
  a. C holds ACES display colour and was fed back as scene light, so every frame was tone-mapped again and each channel fell
     to one of two fixed values. History is now un-mapped before it is advected. THIS CHANGES THE DEFAULT PICTURE: the photo
     survives outside the lens
  b. Wind Force multiplied absolute time in the vortex phase. Same rate as today's default, plus a bounded offset
A PACKING: ACES display RGBA, per-channel exact C loads at coordR / coordG / coordB; unchanged
```

```
SHADER: hyb-neural-voronoi-feedback
IDENTITY: the photo seen through a sheet of living nerve cells: glowing somas, lit seams, a drifting echo and dust
KEEP VERBATIM: Voronoi sites and their motion, iridescent cell colour, F2 seams, action-potential pulses, soma flashes, FBM
  echo drift, dust density and colour, params Voronoi Density / Feedback Drift / Dust Intensity / Effect Mix
INTERROGATION: ask a neuroscientist what is missing between a glowing dot and a glowing border. The cell has no arms. A
  synapse is a gap that vesicles cross, one way, after the cell fires. And synapses between cells that fire together get
  stronger.
ADD:
  1. Dendritic arbor - every soma grows a few tapering, wavering arms that fork on the way to the membrane. The arms carry
     the soma's flash outward
  2. Vesicle release - when a cell fires, a burst of small bright droplets leaves its side of the seam, crosses the gap and
     fades on the neighbour's side
  3. Hebbian seams - a seam whose two cells happen to fire close together turns warm and thick for a moment, then relaxes
FORBID: pointer effects, circuit-board lines, a second noise overlay
RESCUES:
  a. The nearest-site search started at 1.0, so pixels farther than that from every site counted as seam and drew solid
     white wedges. Now starts high
  b. Mids multiplied absolute time in the pulses, and bass divided the firing period. Constant rates plus a bounded offset
  c. Each dust grain drew a new random position every frame. Grains now hold a place, fade out and reappear elsewhere
NOTED, NOT CHANGED: the echo is stored after ACES and mixed in before it. With at most 70 % feedback it settles to a pale
  haze instead of collapsing, and that haze is the look people saved. Cells are not aspect corrected
A PACKING: ACES display RGBA, exact C load at historyCoord(fbUV); unchanged
```

```
SHADER: crystal-facets
IDENTITY: the photo refracted through a cut gemstone centred on the pointer
KEEP VERBATIM: facet count and tiers, kite cut, wrapped sector hash (the atan2 rescue), per-facet dispersion, TIR flash,
  Beer-Lambert body, scintillation sweep, cloudy facets, click shocks, 6 % ghost, params Facet Count / Refractive Index /
  Fracture Density / Crystal Thickness
INTERROGATION: ask a gemmologist with a loupe. A stone is judged on brilliance, scintillation and fire, and the file has only
  the first two. Zircon and peridot show every back edge double. Natural sapphire grew in straight hexagonal bands of colour.
ADD:
  1. Fire - the lamp's flash is split by the stone's dispersion. Red, green and blue reach the eye at slightly different
     turn angles, so a facet flashes through the spectrum as it passes the lamp instead of plain white. Refractive Index
     widens the split, as it does from glass to diamond
  2. Birefringent doubling - the transmitted picture is seen twice along the stone's optic axis. Crystal Thickness sets the
     separation, and it vanishes for light running along the axis
  3. Growth zoning - straight colour bands meeting at 120 degrees, fixed in the stone and running across facets. Contrast
     follows Crystal Thickness; the bands turn with the stone
FORBID: lens flares, a rainbow film over everything, starbursts
RESCUES:
  a. Treble sparkle re-rolled its hash every frame. Now it steps a few times a second and crossfades
A PACKING: ACES display RGBA, exact C load as the 6 % ghost; unchanged
```

```
SHADER: crt-phosphor-decay
IDENTITY: the photo on an old Trinitron-style tube whose phosphor keeps glowing after the beam has passed
KEEP VERBATIM: two-rate knee, triad bleed, interlace, beam-current scanline bloom, convergence error, halation, pointer
  static, click bloom, params Decay Rate / Scanline Intensity / Halation Spread / Audio Sensitivity
INTERROGATION: ask a television repairman what he sees before opening the back. Two faint lines across the screen where the
  damper wires hold the grille. Bright captions that smear to the right because the video amplifier cannot recover. A
  picture that swells where it is bright because the high-voltage supply sags.
ADD:
  1. Damper wires - an aperture grille is steadied by thin horizontal wires, a third in from the top and bottom. They
     shadow the phosphor, so they show as two hair lines on bright picture and vanish on black
  2. Video-amplifier streaking - after a strong bright-to-dark step along a line, the amplifier overshoots and recovers
     slowly, so a faint trail runs to the right of bright objects. Only rightwards, because that is the way the beam goes
  3. High-voltage sag - a line that carries much light pulls the supply down, the beam gets lazy and the line swings wider.
     Straight edges bow outward level with bright areas
FORBID: hum bars and magnets (already on `crt-tv` and `crt-magnet`), VHS tracking errors, screen-edge vignette
RESCUES:
  a. History holds ACES display colour and was tone-mapped again every frame, which lifts dark values faster than the decay
     lowers them, so trails froze as a permanent ghost. Only the live beam is tone-mapped now, and the scanline and mask are
     printed once, not again on every pass. THIS CHANGES THE DEFAULT PICTURE: shadows are darker and cleaner, trails end
  b. The pointer spring lived in extraBuffer[133..138], which the engine clears every frame. All it did was let part of the
     frame read a half-written pointer. Now the raw pointer; no extraBuffer writes are left
  c. The per-row voice read plasmaBuffer[1..8], past the one entry the engine fills. Now the FFT bins it was meant for
  d. The static's hash was multiplied by absolute time, so its grain got finer the longer the app ran. Now per pixel
  e. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: ACES display RGBA, exact C loads at coord and one texel either side; unchanged
```
