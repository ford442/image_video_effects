# Idea Cards: mixed batch 03 (blueprint, wind tunnel, depth fog, mosaic)

Date: 2026-12-28. Written after reading and rendering `main` at 6ef2ce8c, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `blueprint-reveal`
- `aero-chromatics`
- `alpha-depth-fog-volumetric`
- `adaptive-mosaic`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no new state and no packing change.
- **Time:** no audio, slider or pointer value multiplies absolute time in anything added.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (SwiftShader, painted house-and-tree source with depth, default params)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| blueprint-reveal | white line drawing on blue, photo in the pointer circle | photo softened by a half-texel offset |
| aero-chromatics | photo smeared away from the pointer | Chromatic Split 0 to 1 moves 0.2 % of pixels; a black smudge grows out of the top-left corner |
| alpha-depth-fog-volumetric | an even veil, no visible fog structure | same frame at T=0 and T=600 differs in 5.7 % of pixels: the history offset grows with uptime |
| adaptive-mosaic | tiles at the rim, moire arcs in the middle | tile size varies per pixel, so the lattice shears into curved slivers round the pointer |

## Cards

```
SHADER: blueprint-reveal
IDENTITY: the photo redrawn as a white-on-blue technical drawing, opened up to the real photo round the pointer
KEEP VERBATIM: Sobel pen, bold / thin weights, dashed hidden lines, depth grid and its major lines, cyanotype toning,
  registration mark, click ink, surge, params Edge Strength / Grid Opacity / Reveal Radius / Edge Softness
INTERROGATION: ask a draughtsman what else is on the sheet. A changed area is ringed with a cloud, solid material is
  hatched, and the sheet has been folded to fit an envelope.
ADD:
  1. Revision cloud - the drafting mark for "this area was changed" is a ring of scallops in red pencil. The reveal is
     exactly that area, so the cloud sits on its outer edge and follows Reveal Radius and Edge Softness
  2. Section lining - dark masses are filled with thin 45-degree lines. Neighbouring parts, told apart by depth, slant
     opposite ways, which is the real rule for telling touching parts apart. Weight follows Grid Opacity
  3. Fold creases - the sheet was folded into eighths: the blue is worn pale along the folds, most where they cross
FORBID: glow, scanlines, hologram looks, text or numbers
RESCUES:
  a. uv had no half-texel offset, so the revealed photo was a 2x2 blur
NOTED, NOT CHANGED: mids change the grid spacing, so the grid slides a little with the music
A PACKING: raw (revealMask, 0, 0, alpha), exact C load; unchanged
```

```
SHADER: aero-chromatics
IDENTITY: a wind tunnel where the photo is the smoke: bright parts blow away from the pointer, dark parts hold
KEEP VERBATIM: luma drag, radial wind, spiral outflow, edge-tangent flow, click gusts, band flutter, per-channel
  advection, source injection, the up-left diffusion convention, params Wind Force / Smoke Decay / Chromatic Split /
  Source Intensity
INTERROGATION: ask an aerodynamicist how air is made visible. Smoke is fed in as separate filaments, a blunt body sheds
  vortices behind it, and schlieren optics turn density gradients into colour.
ADD:
  1. Smoke rake - a ring of evenly spaced nozzles round the wind source feeds in brighter smoke. The solver carries it
     off, so the filaments themselves draw the flow, swirl included
  2. Vortex street - behind a dark body, seen from the wind source, the flow swings from side to side in a travelling
     wave, so the smoke in its wake snakes
  3. Schlieren knife edge - the gradient of the stored smoke is shown as colour, warm on one side and cool on the other,
     display only. Its strength is Chromatic Split
FORBID: a new solver, neon palette, particles
RESCUES:
  a. Chromatic Split was dead. Idea 3 gives the same slider a visible chromatic job; the old split is kept
  b. The masked state texel read as black, and advection smeared that black out of the corner. Reads of it now take the
     diagonal neighbour, so the state is still never seen as smoke
A PACKING: linear smoke trail + alpha, texel (0,0) = (windSource.xy, 7, fract(time)); unchanged
```

```
SHADER: alpha-depth-fog-volumetric
IDENTITY: Beer-Lambert fog that thickens with depth and lets the photo through by its transmittance
KEEP VERBATIM: seven-layer fBm slab, vertical falloff, temperature ramp, source-tinted scatter, mid-slab lining, aerial
  cooling, held clearing, click vortices, params Fog Density / Fog Height / Turbulence / Color Temperature
INTERROGATION: look at a photograph of real fog. Each ridge stands dark against the mist at the foot of the next, lamps
  wear halos, and a hand waved through it pushes it aside.
ADD:
  1. Ridge mist - fog lies in the hollow behind every nearer edge. A few depth taps toward the viewer find that edge
     and thicken the slab just beyond it, so depth reads as stacked layers
  2. Lamp aureole - fog scatters light forward by small angles, so bright spots spread a halo into the veil around
     them. Wider and stronger the more fog lies in the way, nothing in clear air
  3. Displaced rim - the pointer clears a hole; the fog pushed out of it piles up in a soft billowing collar round it
FORBID: god rays, rain, a coloured glow overlay
RESCUES:
  a. History was read at an offset of time * 0.00015, 9 % of the frame at ten minutes and off the frame in two hours.
     Now a constant drift of about a pixel per frame
  b. History is stored after ACES and was mixed in before it, so tone mapping compounded. Mixed in display space
  c. Mids and treble multiplied absolute time in the wind. Constant rate plus a bounded offset
  d. Depth was read with working-size texel coordinates; now sampled at uv, which also gained its half texel
OPEN CALL, NOT CHANGED: raising Fog Height gives less fog, not more. Flipping it would alter saved presets
A PACKING: ACES display RGB, transmittance in alpha, exact C load; unchanged
```

```
SHADER: adaptive-mosaic
IDENTITY: the photo laid in square bevelled tiles that get smaller where there is more to see
KEEP VERBATIM: centre-sampled tiles, bevel, variance subdivision, mortar mix, directional lip, glaze, grout runners,
  Voronoi crackle, C blend, params Tile Size / Depth Blend / Bevel Width / Audio Sensitivity
INTERROGATION: ask a mosaicist. Tiles are nipped to fit an outline, turned to follow the form, and at Ravenna set at
  slightly different tilts so the wall glitters as you walk past.
ADD:
  1. Nipped tesserae - a tile that straddles a strong edge is cut in two along that edge, each piece with its own colour
     and a grout line between them
  2. Andamento - tiles near a form turn a few degrees to follow it, and mortar fills the wedges that opens
  3. Smalti glint - every tile is set at its own small tilt and flashes only when the pointer lamp hits its angle
FORBID: hexagons, stained-glass lead, rainbow facets
RESCUES:
  a. Tile size was a continuous per-pixel value, so tiles were not squares. The same drivers (depth, pointer focus,
     clicks, bass, variance) now choose how often a fixed tile is halved, judged once per tile, with the new joints
     fading in. THIS CHANGES THE DEFAULT PICTURE in the middle: moire arcs become tiles
  b. Display history was mixed in before ACES, so tone mapping compounded. Mixed in display space
  c. Bass and treble multiplied absolute time in the runners and crackle. Constant rate plus a bounded offset
A PACKING: ACES display RGBA, exact C load; unchanged
```
