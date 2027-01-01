# Idea Cards: mixed batch 07 (paint thickness, cyber lens, VHS tracking, 4D dream weavers)

Date: 2027-01-01. Written after reading and rendering `main` at 2743788, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `alpha-paint-thickness`
- `cyber-lens`
- `vhs-tracking`
- `4d-projection-dream-weavers`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** every A packing stays as it is. Where C has to be recognised as the shader's own, the proof is the state's own
  invariants, or a mark in a spare lane or texel named on the card. No `extraBuffer` writes.
- **Time:** no audio or pointer value multiplies absolute time in anything added.
- **Formats:** the engine's default state format is rgba16float (rgba32float is the ultra setting), so both are tested.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (software GPU, photo and painted night scene with depth, default params, T=600)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| alpha-paint-thickness | soft neon airbrush lines on dull grey | without a stroke the frame is flat grey (standard deviation 0.011); the photo never appears; bare canvas shows at 28 % of its colour. With another effect's state in C, 100 % of pixels are that effect's picture drawn as thick paint |
| cyber-lens | photo under a cyan grid, with a reticle | within one second the area round the pointer fills with flat grey and teal: mean there 0.31 -> 0.55 on the night scene. In rgba16float the lead vector and the opening ring never run. A bass change of 0.02 moves 69 % of pixels |
| vhs-tracking | a good tape picture with two head-switch lines | Noise Level moves 0.0 % of pixels from 0 to 1. With another effect's state in C, 49 to 78 % of pixels are torn sideways |
| 4d-projection-dream-weavers | pale fog with no structure finer than a fifth of the frame | behind Cyber Lens the frame whites out (mean 0.68 -> 0.86), because both files use the same sentinel value |

## Cards

```
SHADER: alpha-paint-thickness
IDENTITY: thick oil paint on canvas, where the stored thickness decides everything: thin is a wash, thick catches light
KEEP VERBATIM: pigment + thickness state, colour-cycling brush, splatter clicks, palette-knife ridge, canvas tooth in thin
  wash, wet edge, directional impasto shadow, drying, params Brush Size / Paint Saturation / Specular Power / Drying Rate
INTERROGATION: ask a painter what is on the canvas before the first stroke. A drawing. Ask a conservator how they know:
  thin paint turns transparent and the drawing comes back through it. Ask what makes impasto impasto: the brush leaves
  furrows, because its hair is in tufts. And what happens if you lay it on too thick? It holds, holds, and then slides.
ADD:
  1. Underdrawing - the photo is on the bare canvas as a charcoal drawing with a thin umber wash. Paint hides it by its
     thickness, so a thin wash lets the drawing through, and it comes back as paint dries away
  2. Bristle furrows - the brush lays paint in tufts fixed to the brush, so a moving brush ploughs grooves along its own
     path and a resting one leaves a stipple. They are real thickness: the existing light, shadow and ridges work on them
  3. Slump - paint has a yield stress. Above it, paint slides down the canvas into the cell below and gathers in a heavy
     lower lip and drips; below it, it stays put for good. What one cell loses the next one gets
FORBID: drying cracks, double-loaded brush, open time (batch 06 gave those to brush-strokes), a fluid solver, neon
RESCUES:
  a. Bare canvas was multiplied by the black pigment of an unpainted texel, so it showed at 28 %. Now cream canvas. With
     idea 1 THIS CHANGES THE DEFAULT PICTURE
  b. C was taken as paint whoever wrote it. Texel (0,0) now carries a mark (a negative thickness, which paint cannot have),
     and without it the canvas starts bare
  c. Brush and splatter were ellipses; now aspect corrected
  d. Depth was read with working-size coordinates, and uv was the texel corner
A PACKING: raw pigment.rgb + thickness, exact clamped C loads, ACES on writeTexture only; unchanged, except texel (0,0) = mark
```

```
SHADER: cyber-lens
IDENTITY: a tactical sensor lens and HUD under the pointer
KEEP VERBATIM: rolling-shutter skew, chromatic split, glitch slices, grid, scanlines, reticle, lock ring, range ticks, lead
  vector, contour trace, brackets, telemetry rings, click pings, phosphor persistence, params HUD Scale / Target Size /
  Glitch Intensity / Chromatic Aberration
INTERROGATION: ask the operator of a stabilised camera ball what happens after "lock". The picture zooms in on the target.
  A box closes round the thing itself, not round the crosshair, because the tracker follows contrast. And there is a
  number: how far away it is.
ADD:
  1. Lock-on zoom - as the lock ring closes, the glass inside the lens zooms in on the target; moving away pulls it back.
     The zoom eases to nothing at the rim, so the picture stays in one piece
  2. Contrast gate - a tracker box. It samples the scene round the reticle, finds what differs from its surroundings, and
     four corner brackets close on that object's centre and size, even when the pointer is beside it
  3. Range readout - the depth under the reticle as seven-segment digits next to the ring. The digits roll while the lens
     is seeking and hold still on lock
FORBID: a second cursor, radar sweep, hologram tint over the photo
RESCUES:
  a. Phosphor persistence fed last frame's tone-mapped colour back in before tone mapping. That loop has a fixed point near
     0.52, so grid lines and trails never faded inside the lens. Now taken in display space, after ACES.
     THIS CHANGES THE DEFAULT PICTURE
  b. In rgba16float the sentinel missed its own tolerance and absolute time has half-second steps, so the lead vector never
     ran. The tolerance now fits, and the spare z lane of (1,0) carries the fraction of the time
  c. History is now only read when both state texels are this shader's own
  d. Audio multiplied absolute time. Now a bounded phase offset
  e. The pointer spring lived in extraBuffer[133..138], which the engine clears every frame. Now the raw pointer
  f. Telemetry rings read plasmaBuffer[1..8], past the one entry the engine fills. Now the FFT bins
  g. pow() of a negative number in the ring profile, which WGSL leaves undefined. Now a square
A PACKING: ACES display RGBA + semantic alpha; (0,0) = [mouse, time], (1,0) = [velocity, -1 - fract(time)], w = 0.7371
```

```
SHADER: vhs-tracking
IDENTITY: a worn VHS tape on a deck that cannot quite hold its tracking
KEEP VERBATIM: row walk, tracking lock, capstan wave, head-switch skew and bands, dropout line repeat, line-alternate chroma
  phase, field interlace, click dropouts, held pull, colour cast, params Tracking Error / Noise Level / Color Drift / Scanlines
INTERROGATION: ask a tape technician what bad tracking looks like, and the answer is not a wobble. It is the bar: a belt of
  snow where the head runs off its track, rolling slowly through the picture. Ask which edges go first: dark to white, where
  the FM carrier overshoots and the edge tears off to the right. And why is the colour so soft? It is recorded with about a
  tenth of the bandwidth of the brightness, and it arrives late.
ADD:
  1. Tracking bar - a belt of snow rolls through the picture where the heads cross onto the neighbouring track. In it the
     signal is lost: comet-shaped streaks, colour gone, lines pulled aside. Tracking Error sets how wide it is, Noise Level
     how dense. Holding the pointer drags a second bar to it, as turning the tracking knob does
  2. Edge tearing - the FM white clip. To the right of a hard dark-to-bright edge a few lines tear out in short black
     streaks, and every edge rings faintly
  3. Colour-under - colour is as coarse along the line as the tape's narrow colour channel, and lands a little late and a
     line low
FORBID: RGB split, CRT mask, curved screen, on-screen text
RESCUES:
  a. Noise Level did nothing: it set an azimuth angle whose loss is one part in a million. It now also sets tape hiss.
     THIS CHANGES THE DEFAULT PICTURE slightly
  b. C was taken as row state whoever wrote it. A row is now checked against what the state must be: head band equal to this
     row's, lock exactly 0 or 1, walk and phase in range. An empty C also read as a full walk to the left; that is gone too
  c. The pointer spring lived in extraBuffer[133..138], which the engine clears every frame. Now the raw pointer
  d. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: raw row state (walk, tracking lock, chroma phase, head band), one exact C load per row; unchanged
```

```
SHADER: 4d-projection-dream-weavers
IDENTITY: a soft, slowly turning slice through four-dimensional noise, steered by the pointer
KEEP VERBATIM: spring navigation, dream dust, palette tint, XW/YW rotation of the slice, perspective divide with w fog,
  dispersion along w, navy to cream gradient, params Base Scale / Temporal Speed / Fractal Detail / 4D Mouse Sensitivity
INTERROGATION: ask a geometer to draw four dimensions and they draw the tesseract: a cube inside a cube that turns itself
  inside out. Ask a weaver about a dream and they ask what the cloth is: which thread goes over, which goes under, and where
  the dye was changed.
ADD:
  1. Woven cloth - the slice is a cloth. Warp and weft threads follow the noise field, pass over and under each other, and
     fray open where the cloth sinks away along w, so the fog has a fabric. Fractal Detail sets how clear the threads are
  2. Tesseract frame - the 32 edges of a hypercube turn with the same two rotations and the same perspective divide as the
     slice, drawn as threads of light: near in w bright and thick, far in w thin and faint. The pointer turns it too
  3. Dyed by the fourth coordinate - each time the slice passes into the next layer of the 4D lattice the dye lot changes,
     and a soft seam of light travels across the cloth where the two layers meet
FORBID: a raymarched object, neon wireframe, a different fractal
RESCUES:
  a. The sentinel in (1,0).w is shared with about 30 files. Cyber Lens leaves its clock where this file expects a position, and
     the frame whites out. The two spare lanes of (1,0) now hold this file's own mark
  b. The trail is only mixed in when C is this shader's own; on the first frame it mixed in black
A PACKING: HDR linear colour trail (pre-ACES); (0,0) = spring state; (1,0) = (fract(time), mark, mark, 0.7371); unchanged
  apart from the mark
```

## Results (added after the edit)

Where the result differs from the cards, or was found while implementing:

- `alpha-paint-thickness`: texel (0,0) holds the last pointer position and press beside the mark, so the brush now covers the whole
  way between two frames. Before, a fast stroke was a row of separate stamps, and grooves cannot be ploughed through gaps.
- `alpha-paint-thickness`, extra rescue: thick paint was covered in white speckle. The knife ridge hung on the slope's direction
  times uv, where a one-degree change between texels jumps a whole band, and the ridge noise was a new hash per texel. The ridge now
  steps with the paint's height and the noise is a grain. Slopes of a thousandth count as flat.
- `alpha-paint-thickness`, slump: with drying off, 410 frames of sliding leave the volume of paint unchanged
  (34715.66 before and after) while 14928 texels change thickness.
- `cyber-lens`, open call: the red hexagonal threat zone in the code has never been drawn. Its distance function never reaches the
  value that the line looks for, so it adds 0.0 % to the picture. It is left as it is, because drawing it would be a new look.
- `vhs-tracking`: four blur taps are gone. Their weight was an azimuth loss below 0.0000015, plus a one-texel colour blur with the mids, which the
  colour-under taps now do.
  The `spring-cursor` feature is dropped from the definition, because there is no spring.
- `vhs-tracking`, open call: two slider names do not match what they drive, and did not before. Color Drift drives dropouts and
  Scanlines drives the chroma phase. Names and roles are saved params, so they stay.
- `4d-projection-dream-weavers`: threads, seam and tesseract use the slice without its audio terms. Mids zoom the field, and threads
  that followed would jump several widths on a beat. The music still reaches them through the field that pulls them.
- `4d-projection-dream-weavers`: dream dust skips cells that are too far away to be seen (3 or 4 of 27 are left). The error is below
  0.0001, and it pays for a large part of the new work.

**All four default pictures change** (960x528, T=600, pointer at rest, share of pixels moved by more than 4/255):

- `alpha-paint-thickness`: 100 %. Flat grey is now a charcoal drawing of the photo on cream canvas.
- `4d-projection-dream-weavers`: 100 %. The same fog and colours, now with cloth and the frame in it. Mean luma 0.679 -> 0.655.
- `vhs-tracking`: 67 %, most of it faint hiss. Mean luma 0.441 -> 0.442. Noise Level at 0 removes the hiss.
- `cyber-lens`: 42 %. The grey and teal disc is gone and the photo is visible in the lens.

Where each idea is: search `(2027-01-01)` in each file.
Kept verbatim: every idea in the earlier headers, all params, all A packings, apart from the repairs and marks named above.

### Render evidence (Mesa lavapipe, a software GPU, not a real one)

`npm run shader:render` was run for all four at T0=0 and T0=600, in rgba32float and rgba16float, with the arguments from section 3b:
16 runs, no non-finite pixels, no validation errors. The script's Playwright Chromium is not available on this machine, so a local
stand-in for the `playwright` module ran the script's own page function on Dawn (`webgpu` npm package) over lavapipe. Everything
below comes from a multi-frame harness on the same two, at 960x528 or 480x264.

Share of pixels moved by more than 4/255 when one idea is turned off, T=600, default params:

| Shader | Idea | Pixels | Shader | Idea | Pixels |
|---|---|---|---|---|---|
| paint, after a stroke | underdrawing | 91.1 % | VHS | tracking bar | 10.1 % |
| paint, after a stroke | bristle furrows | 6.1 % | VHS | edge tearing | 24.9 % |
| paint, after a stroke | slump | 1.2 % | VHS | colour-under | 14.5 % |
| cyber lens | lock-on zoom | 5.5 % | dream weavers | woven cloth | 99.2 % |
| cyber lens | contrast gate | 0.3 % | dream weavers | tesseract frame | 10.8 % |
| cyber lens | range readout | 0.2 % | dream weavers | dyed by the fourth coordinate | 96.6 % |

The gate and the readout are thin lines, so their share of the frame is small by nature.

Another effect's state in C (five kinds: a photo, HDR colour, black, Cyber Lens state, negative values), pixels changed against an
empty C:

| | paint | cyber lens | VHS | dream weavers |
|---|---|---|---|---|
| HEAD, worst case | 100 % | 83.6 % | 77.7 % | 100 % |
| edit, all five | 0 % | 0 % | 0 % | 0 % |

In such a stack the state is overwritten every frame, so paint does not stay and trails do not build up.

HEAD against the edit:

| | paint | cyber lens | VHS | dream weavers |
|---|---|---|---|---|
| bass / mids / treble +0.02 in one frame at T=600, % moved | 0/0/0 -> 0/0/0 | 69/0/.1 -> 9.3/0/.4 | 0/0/0 -> .1/0/0 | 0/1.6/0 -> 24/12/.5 |
| largest full-frame luma step, steady audio | .0005 -> .0008 | .0067 -> .0081 | .0006 -> .0011 | .0002 -> .0002 |
| largest full-frame luma step, beating audio | .0005 -> .0007 | .0125 -> .0266 | .0066 -> .0078 | .0493 -> .0516 |
| time per frame, less an empty shader | 33 -> 30 ms, 0.9x | 28 -> 35 ms, 1.3x | 15 -> 17 ms, 1.1x | 19 -> 27 ms, 1.4x |

Repeat runs of the timing differ by about 0.15x.

The dream weavers' threads are fine lines, so a small push of the field by the music now moves visible edges.

Pixels moved by each slider from 0 to its maximum, T=600:

| | slider 1 | slider 2 | slider 3 | slider 4 |
|---|---|---|---|---|
| paint | 30.4 -> 27.5 % | 12.7 -> 9.4 % | 0.3 -> 0.8 % | 3.5 -> 6.0 % |
| cyber lens | 19.4 -> 29.1 % | 4.1 -> 6.5 % | 85.5 -> 47.6 % | 4.4 -> 7.2 % |
| VHS | 49.5 -> 63.2 % | 0.0 -> 74.2 % | 2.3 -> 2.4 % | 69.3 -> 67.0 % |
| dream weavers, pointer centred | 90.7 -> 97.6 % | 99.0 -> 99.9 % | 75.0 -> 99.8 % | 0 -> 0 % |

- 4D Mouse Sensitivity does nothing while the pointer is exactly in the centre, as before. Specular Power only touches highlights on
  thick paint.
- 80 stress runs (20 per shader) without a non-finite pixel or state value: all params and audio at full with nine clicks at T=7200 and
  the pointer jumping on and off the frame, all params at zero, black, white and HDR sources, the pointer in a corner, and NaN, infinity
  and large values left in C; each in rgba32float and rgba16float.
- `node scripts/pointer-orientation-probe.mjs --gpu=node 4d-projection-dream-weavers`: no local response. The pointer steers the
  whole frame, and no pointer coordinate was touched.
- naga clean 4 / 4; `npm run verify:shaders` passes all 11 gates.
- Real-GPU visual QA and thumbnails: external. The upgrade ledger was not touched, by request.
