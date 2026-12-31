# Idea Cards: mixed batch 06 (ink marbling, brush strokes, erosion terrain, long exposure)

Date: 2026-12-30. Written after reading and rendering `main` at 820e9c40, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `ink-marbling`
- `brush-strokes`
- `alpha-erosion-terrain`
- `long-exposure`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no packing change. Anything that persists uses the fields A already holds. No `extraBuffer` writes.
- **Time:** no audio, slider or pointer value multiplies absolute time in anything added.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (software GPU, painted day and night scenes with depth, 960x528, default params)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| ink-marbling | clicks make beautiful sheets of ink; without a click there is only the photo | idle, and with the pointer held down, 0.0 % of pixels differ from the plain photo |
| brush-strokes | a pale combed disc under the pointer | the brush leaves nothing behind: 3 frames after it lifts, 0.0 % of pixels are painted |
| alpha-erosion-terrain | the photo as embossed relief, losing detail | opened later than 0.1 s after app start it is one flat colour (standard deviation 0.000 at T0=600). Opened at start, it washes out to flat grey in about 30 s |
| long-exposure | lights on black, all the same grey | 98.6 % of a daylight photo is clipped to flat grey after 10 s; at night the moon grows into a square and lamps drip down their posts |

## Cards

```
SHADER: ink-marbling
IDENTITY: inks floating on a bath over the photo, pushed and combed into marbled sheets
KEEP VERBATIM: pigment + thickness state, exact 5-tap advected read, sine turbulence, pointer swirl, Jaffer drop spread,
  comb rake, gall, stone outline, click drops and their palette, params Intensity / Speed / Scale / Detail
INTERROGATION: ask an ebru master and a suminagashi master. The ebru master never starts with a comb: the bath is first
  covered by flicking a horsehair brush, so it rains small drops. The suminagashi master holds two brushes, one with ink and
  one with only gall, and touches the same spot with each in turn, so every drop is a set of thin rings. Both work over a
  tray of thick, clear size, and the film throws a shadow on the tray floor.
ADD:
  1. Sprinkled ground - drops flicked from a brush land all over the bath, a few at a time, each in a colour taken from the
     photo where it falls. They spread by the file's own area-preserving map. Intensity sets how much ink each one carries
  2. Suminagashi rings - ink and clear gall in turn: every drop, sprinkled or clicked, lands as rings of equal area, so they
     get thinner outward. The flow then pulls the rings into the fine parallel veins marbling is known for. Detail sets how
     many rings
  3. Shadow on the tray floor - the ink floats, the photo lies at the bottom of the tray. The film's shadow falls on the
     photo a little to one side, deeper where the film is thick
FORBID: a new solver, neon, oil-slick colour, more click effects
RESCUES:
  a. Without a click the effect shows nothing. Idea 1 is the cure. THIS CHANGES THE DEFAULT PICTURE
  b. The pointer spring lived in extraBuffer[133..138], which the engine clears every frame, so its velocity was always 0.
     Now the raw pointer; no extraBuffer writes are left
  c. pow() of a negative number in the click ring, which WGSL leaves undefined. Now a square
  d. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: raw pigment.rgb + thickness, exact advected 5-tap C loads; ACES on writeTexture only; B unwritten; unchanged
```

```
SHADER: brush-strokes
IDENTITY: a loaded oil brush under the pointer, painting on the photo
KEEP VERBATIM: brush radius, glaze colour cycle, bristle combing, dry-brush skips, raking light, wet pickup, side ridges,
  ripple spatters, canvas grain, wet border, cursor-state texel, params Brush Size / Texture Amount / Color Intensity / Speed
INTERROGATION: ask a painter and a paintings conservator. The painter: oil stays where you put it, and stays open for a
  while. A brush loaded from two piles leaves both colours side by side in every stroke. Thin paint only catches on the tops
  of the canvas threads. The conservator: when the skin dries faster than the body, it cracks.
ADD:
  1. Open time - paint stays on the canvas after the brush has moved on, then slowly sinks in and gives the photo back.
     Coverage is read from the alpha the file already stores
  2. Double-loaded brush - neighbouring bristle tufts carry slightly different pigment, one warmer and one cooler than the
     glaze, so the stroke is streaked with unmixed colour along its length. Color Intensity sets the difference
  3. Canvas tooth - where paint is thin (the rim of the stroke, dry-brush skips, old sinking paint) it holds on the raised
     threads of a plain weave and leaves the hollows bare. Texture Amount sets the depth
  4. Drying cracks - old paint on the canvas opens a fine net of cracks just before it goes, first where it lies thickest
FORBID: particles, a fluid solver, a new cursor
RESCUES:
  a. The pointer spring lived in extraBuffer[133..138], which the engine clears every frame. All it could do was let part
     of a frame read a half-written pointer. Now the raw pointer; no extraBuffer writes are left
  b. pow() of a negative number in the side ridge, which WGSL leaves undefined. Now a square
  c. plasmaBuffer[1] and [5] are past the one entry the engine fills. Now treble
A PACKING: ACES display RGBA decoded with acesInverse; texel (0,0) = (prevMouse.xy, vel.xy); unchanged
```

```
SHADER: alpha-erosion-terrain
IDENTITY: the photo as a landscape in relief, worn down by rain
KEEP VERBATIM: height / water / sediment / erosion state, capacity rule, alluvial fans, stream incision, talus slump,
  hillshade and wet sheen, pointer rain, click storms, palette, params Rain Rate / Erosion Rate / Deposition Rate /
  Sediment Capacity
INTERROGATION: ask a geomorphologist why there are still mountains. Because the crust floats: take rock off and it rises.
  Then ask why valleys have steps: because the rock is laid down in beds, hard and soft in turn. And where does a cell's
  water go? Downhill, to the neighbour, with the mud in it. HEAD lets it vanish.
ADD:
  1. Runoff - the water a cell loses now arrives in the lower neighbour and carries its share of the mud. Each pair of cells
     works out the same number, so water and sediment are moved and never made. Rills gather into streams
  2. Isostatic rebound - the crust slowly rises where rock was taken off and sinks where mud piled up, so uplift and rain
     reach a balance and the landscape keeps changing instead of ending as a plain
  3. Bedded strata - tilted beds of hard and soft rock. Hard beds wear slower and stand out as ledges, and fresh cuts show
     the beds as bands of colour
FORBID: vegetation packs, lava, contour-map overlays, a 3D camera
RESCUES:
  a. The seed only ran in the first 0.1 s of the app's life, so the shader opened blank at any other time. It now seeds
     when the state is empty or cannot be its own. THIS CHANGES WHAT PEOPLE SEE
  b. Rain never left, so flat ground filled to the limit and turned solid blue. Water now also soaks away
  c. Pointer rain and click storms were ellipses; now aspect corrected
A PACKING: raw (height, water, sediment, erosion), exact clamped C loads; unchanged. Stored erosion is capped just under 1,
  which it needs for rescue a and which the picture cannot show
```

```
SHADER: long-exposure
IDENTITY: a camera on a tripod with the shutter open: lights burn in and leave trails, the dark stays dark
KEEP VERBATIM: reciprocity-law fade and colour, highlight-only plate, light-trail tangent, positional eraser, ripple
  flashes, 4-tap C glow, FFT band decay, params Accumulation Speed / Decay Rate / Glow Radius / Brightness Threshold
INTERROGATION: ask a night photographer what is in the bag. A torch, to paint the foreground while the shutter is open. A
  flash, to freeze a friend into the frame for one instant: it lights what is near and not the sky. And why f/16? For the
  stars that a closed iris draws on every street lamp.
ADD:
  1. Torch - hovering the pointer shines a soft beam on the scene, and the dark things under it slowly expose
  2. Flash prints the scene - a click's flash now burns the photo itself onto the plate for an instant, strongly on near
     things and hardly at all on far ones, inside the warm pop that is already there
  3. Aperture stars - small hot points on the plate grow the six thin rays of a stopped-down iris. Large bright areas do not
FORBID: lens-flare ghosts, star-trail rotation, neon trails
RESCUES:
  a. The glow and the trail were added to the plate on every frame, a loop gain above 1, so any light grew until it clipped
     and then spread as squares. Both now move light instead of making it
  b. The plate had no shoulder. Everything brighter than the threshold clipped to the same white. New light now adds less the
     fuller the plate is, as film does, so lights keep their colour. a and b CHANGE THE DEFAULT PICTURE
  c. The per-row band decay read plasmaBuffer[1..8], past the one entry the engine fills. Now the FFT bins
  d. uv was the texel corner; now the centre
A PACKING: raw HDR exposure RGB, .a = exposure density, exact C loads; unchanged
```
