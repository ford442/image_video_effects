# Idea Cards: mixed batch 08 (chroma threads, aurora bands, HDR bloom chain, crystal growth)

Date: 2027-01-01. Written after reading and rendering `main` at 088a16b, before any WGSL edit in this repository.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `chroma-threads`
- `alpha-aurora-bands`
- `alpha-hdr-bloom-chain`
- `alpha-crystal-growth-phase`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** every A packing stays as it is. The engine shares A and C between all slots and never clears them, so C can hold
  another effect's state. Each file marks one texel of its own state, named on its card, and only trusts C when the mark is there.
  No `extraBuffer` writes.
- **Time:** no audio, pointer or slider value multiplies absolute time in anything added.
- **Formats:** the engine's default state format is rgba16float (rgba32float is the ultra setting), so both are tested.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (software GPU, photo and painted night scene with depth, default params, T=600)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| chroma-threads | photo cut into dark-gapped threads, pulled sideways round the pointer | a bass change of 0.02 in one frame moves 20 % of pixels, mids 7 %, treble 9 %. Stacked behind another effect, 47 to 76 % of pixels are pulled by that effect's colours |
| alpha-aurora-bands | wide soft pastel columns over the photo | a pointer move of 0.02 redraws 96 % of pixels, a mids change of 0.02 redraws 75 %. Stacked behind another effect, up to 98 % |
| alpha-hdr-bloom-chain | bright photo; highlights have a thin hard green rim and no glow | the glow of a white disc ends 4 px out at the smallest visible radius and 6 px out at the largest, where the slider asks for 45 px, and it is pure green there. A treble change of 0.02 moves 18 % |
| alpha-crystal-growth-phase | one flat blue | the seed is only planted in the first 0.1 s after the app starts, so choosing the effect later shows an empty frame, and after another effect it shows that effect's leftovers. When it is planted, the crystal gains 10 % in area in a minute. All four sliders move 0 % of pixels |

## Cards

```
SHADER: chroma-threads
IDENTITY: the picture woven from horizontal threads that are plucked at the pointer, with colour split along the pull
KEEP VERBATIM: thread grid and its depth-driven density, anisotropic weave noise, pluck and vibration, weft crossing, ring-down
  through C.r, silk sheen and subsurface tint, per-channel offsets, params Thread Density / Vibration Amp / RGB Split / Decay
INTERROGATION: ask a weaver why silk changes colour when it moves. It is shot: warp and weft are dyed differently, and a pulled
  thread shows you the other one. Ask what tells hand-reeled silk from nylon: slubs, the thick soft places in the yarn. And
  look closely at one thread: it is not a wire, it is two strands twisted round each other.
ADD:
  1. Shot weft - where the weft passes over, it is now a thread with a dye of its own, the picture's colour turned towards its
     complement, instead of a dark gap. A pulled warp uncovers more of it, so the cloth changes colour where it is plucked
  2. Slubs - each warp thread swells and thins along its length, and every few threads carry a soft thick place. They are
     fixed to the yarn, so they travel with the thread when it is pulled
  3. Ply twist - each thread is two strands twisted together, S on one thread and Z on the next, and the light catches the
     turns. It slides with the thread and fades out where a thread is too thin on screen to show it
FORBID: a second pluck system, click shockwaves, rainbow palette, cloth solver
RESCUES:
  a. Bass and mids multiplied absolute time in the vibration and the sheen. Now bounded phase offsets on constant rates
  b. C.r was taken as last frame's pull whoever wrote it. Texel (0,0) of A now carries a mark (an offset no thread can have)
  c. uv was the texel corner, which softened the picture by half a pixel and mixed in the opposite edge at the border
A PACKING: telemetry (offset, influence, sheen, alpha), unchanged, except texel (0,0) = mark; ACES on writeTexture only
```

```
SHADER: alpha-aurora-bands
IDENTITY: wide curtains of auroral light in the discrete oxygen and nitrogen colours, bent by a solar wind from the pointer
KEEP VERBATIM: five altitude layers, emission lines, curtain noise and mask, field-aligned folds, green-line treble shimmer,
  lower-border brightening, Rayleigh limb, substorm clicks, persistence, params Intensity / Curtain Frequency / Turbulence / Speed
INTERROGATION: ask an auroral physicist why a curtain has bright edges when the sheet glows evenly. You look along the sheet
  where it folds. Ask what comes along a quiet arc when a substorm breaks: the surge, a bulge that runs west. And ask why the
  red is always soft and late: that oxygen line is forbidden, and the atom waits over a minute before it lets go.
ADD:
  1. Edge-on folds - the brightness of a thin sheet is how much of it you look through. Where the existing folds turn edge-on
     the curtain draws a bright seam, and where it faces you it thins out, so the columns become folded cloth
  2. Travelling surge - a bulge runs along the bands from right to left every 20 seconds or so: steep bright front, deeper
     folds inside it, long fading tail
  3. Forbidden-line afterglow - the three lines let go at their own pace. Nitrogen blue is prompt, oxygen green lingers a
     little, oxygen red lingers long, so moving curtains, clicks and the surge leave a red trail. Uses the history already read
FORBID: corona crown, reconnection sparks, proton arc, star occultation, field-aligned rays, black curls, picket fence (all
  aurora_borealis)
RESCUES:
  a. Mids and the pointer's wind multiplied absolute time, so any change redrew the whole sky. Now a constant drift plus a
     bounded offset. The default drift speed and the Speed slider are unchanged
  b. C was read as this file's history whoever wrote it. Texel (0,0) of A now carries a mark
  c. x-meta.upgrade.params listed other defaults than the saved params. Aligned; the saved params are not touched
A PACKING: ACES display RGBA, exact loads, unchanged, except texel (0,0) = mark
```

```
SHADER: alpha-hdr-bloom-chain
IDENTITY: a photographic HDR bloom: exposure, bright pass, spectral spread, feedback, ACES
KEEP VERBATIM: 16 spectral taps with the Cauchy ratio, soft threshold, energy taken from the source, hover halo and swirl, click
  flash, history blend, params Bloom Radius / Bloom Intensity / Exposure / Saturation
INTERROGATION: the file is called a chain and has one link. Ask a renderer what the chain is for: each level hands its blur to
  a wider one, which is where the long tail of a real glare comes from. Ask an eye doctor what people see round a street lamp:
  fine needles of light, from the fibres of the lens. Ask a cameraman what ruins a shot into the sun: the dust on the glass.
ADD:
  1. The chain - every frame hands last frame's glow one ring further out and a little weaker, so the glow gets a long smooth
     tail. It is read from C as the light that is there beyond the exposed source, so nothing new is stored
  2. Ciliary needles - the tail is combed into fine needles that point at the light. The direction comes from where the chain's
     own taps found light; a broad even glow has no direction and stays smooth
  3. Dust on the glass - motes and a wipe mark on the front element, invisible until glare falls on them
FORBID: anamorphic streak (pp-bloom has it), flare ghosts, oil-slick colours, pointer-led dust
RESCUES:
  a. The bright pass tested the recombined colour of three taps in different places, then divided by whatever weight it found. A
     glow could only start where the near green tap hit, and one hit out of 16 counted as much as all. Each channel now passes
     for itself and the sum is divided by the full weight of the ring. THIS CHANGES THE DEFAULT PICTURE
  b. Saturation above 1 clipped channels at zero and so added light. It now stops where the colour reaches the edge of the range
  c. Treble multiplied absolute time in the tap rotation. Now a bounded offset
  d. C was read as this file's history whoever wrote it. Texel (0,0) of A now carries a mark (a negative overexposure)
  e. uv was the texel corner; depth was read with working-size coordinates
A PACKING: raw HDR RGB + overexposure, exact loads through safeCoord, unchanged, except texel (0,0) = mark; ACES on writeTexture only
```

```
SHADER: alpha-crystal-growth-phase
IDENTITY: a phase-field crystal growing into an undercooled melt, coloured by the direction it grew in
KEEP VERBATIM: the phase-field equation, phase / temperature / orientation / impurity state, secondary arms, grain boundaries,
  recalescence layer and glowing tips, interface noise, pointer and click seeds, params Supercooling / Anisotropy / Growth Rate /
  Impurity Level
INTERROGATION: the equation in the file is Kobayashi's (1993), which draws snow crystals. Ask why it draws none here. Ask a
  crystal grower what makes an arm: the face warms itself with its own freezing and stalls, and a tip that pokes into cold melt
  runs on. Ask why six: the lattice. And ask how anyone looks at crystals: between crossed polarisers, turning the stage.
ADD:
  1. Self-heating front - latent heat now holds the front back, so flat faces stall, tips run on, and arms and side arms
     form by themselves. Supercooling decides the shape, from a lone plate over a snow crystal to a solid block
  2. Six-fold lattice - the front attaches faster along six directions. Anisotropy sets how strongly: at 0 the crystal
     splits like coral, at 1 it is a strict star
  3. Crossed polarisers - each part of the crystal goes dark four times in a full turn of the stage, by its own orientation. The stage
     turns slowly, so a dark cross wanders through the crystal and a finished one stays alive
FORBID: a second solver, a raymarched gem, frost overlay on the photo, sparkles
RESCUES:
  a. Seeding waited for the first 0.1 s of app time. Now it happens whenever C is not this file's own. Texel (0,0) of A carries the
     mark (a phase no crystal can have). THIS CHANGES THE DEFAULT PICTURE from an empty frame to a growing crystal
  b. The time step was about 1/150 of what the equation needs, so the front stuck to the pixel grid and rgba16float lost the
     step altogether. Same equation, usable step, and the five-point Laplacian became the nine-point one so the grid does not show
  c. Warm melt froze faster than cold melt (a sign). It is the sign that idea 1 needs
  d. The code said impurity is pushed ahead of the crystal, but it was deleted. It is now moved to the neighbouring melt, so it
     gathers between the arms
  e. Orientation was averaged across the atan2 cut, and the hue wheel had three jumps. Both gave hard lines through the crystal
  f. The seed, the pointer seed and the click rings were ellipses; now aspect corrected
A PACKING: raw f32 (phase, temperature, orientation, impurity), exact clamped loads, unchanged, except texel (0,0) = mark
```

The solver repair of `alpha-crystal-growth-phase` was tried on a scratch copy outside the repository before this card was written, to
know whether the equation can grow arms at all. No other idea had code when the cards were logged.

## Results (added after the edit)

Where the result differs from the cards, or was found while implementing:

- `alpha-aurora-bands`, folds: the fold in the file makes only one or two turns across the frame, so its edge-on places alone were broad and
  faint. The seams come from a finer pleat that rides on that fold and wanders with the curtain's own noise. The surge comes round every 26 s.
- `alpha-aurora-bands`, afterglow: it does not use C after all. C holds the displayed photo too, so in a video every bright thing that moved left
  a red trail (found in review: 0.34 red left 60 frames after a cut from grey to black, now 0). The folds, the surge and the click fronts
  are formulas of time, so the shader asks them what was lit a moment ago. The trail now also works in a stack.
- `alpha-hdr-bloom-chain`, chain: it had a milder form of the same fault. The carried glow is now limited by the light within reach of its
  taps. After a cut from grey to black, 0.14 is left after 6 frames instead of 0.82. The steady picture moves by less than 0.4 %.
- `alpha-crystal-growth-phase`, seed: at least one pixel in radius, or a frame 32 pixels high started with no seed.
- `alpha-hdr-bloom-chain`, needles and dust: they go on the displayed picture only and are not stored in A. Fed back through the chain
  they turned into speckle, and the eye and the glass come after the light anyway.
- `alpha-hdr-bloom-chain`, pointer halo: it is left out of the chain, or the tint under a resting pointer would grow several times brighter.
- `alpha-hdr-bloom-chain`, first link: a highlight's own spread is drawn at 0.6 of its former strength, because the chain adds the rest.
- `alpha-crystal-growth-phase`, pace: the step follows the square root of the growth rate, so the whole slider stays inside the range where
  the explicit step is stable. At the default, arms reach across about half the height of a 528 px frame in 35 s. Growth is
  measured in pixels, as before, so a larger canvas takes longer to fill.
- `alpha-crystal-growth-phase`, open call: a click still freezes a whole disc, as the code on HEAD says. Its rim now grows arms. Left as it is.
- `alpha-crystal-growth-phase`: a grown crystal stops when the melt between the arms has warmed up. The turning stage keeps it moving.
- `chroma-threads`, open call: depth still bends the thread grid, which draws contour lines over the picture. That is HEAD's look and is kept.
- `chroma-threads`, ply twist: nothing to see at 960x528 with the default density, where a thread is three pixels wide.

**All four default pictures change** (960x528, T=600, pointer at rest, share of pixels moved by more than 4/255):

- `alpha-crystal-growth-phase`: an empty blue frame is now a snow crystal growing from the centre. 11 % after 35 s.
- `alpha-aurora-bands`: 99 % on the photo, 100 % on the night scene. Pastel columns are now folded curtains with dark between them. Mean luma
  0.739 -> 0.670 and 0.526 -> 0.379.
- `alpha-hdr-bloom-chain`: 85 % on the photo, 46 % on the night scene. The green rims are gone and highlights glow. Mean luma 0.729 -> 0.716 and
  0.131 -> 0.132.
- `chroma-threads`: 84 to 87 %. Same cloth, with a second colour in the weave and uneven yarn. Mean luma 0.403 -> 0.436 on the photo.

Where each idea is: search `(2027-01-01)` in each file.
Kept verbatim: every idea in the earlier headers, all params, all A packings, apart from the repairs and marks named above.

### Render evidence (Mesa lavapipe, a software GPU, not a real one)

`npm run shader:render` was run for all four at T0=0 and T0=600, in rgba32float and rgba16float, with the arguments from section 3b:
16 runs, no non-finite pixels, no validation errors. The script's Playwright Chromium is not available on this machine, so a local
stand-in for the `playwright` module ran the script's own page function on Dawn (`webgpu` npm package) over lavapipe. Everything
below comes from a multi-frame harness on the same two.

Share of pixels moved by more than 4/255 when one idea is turned off, T=600, default params:

| Shader | Idea | Pixels | Shader | Idea | Pixels |
|---|---|---|---|---|---|
| threads | shot weft | 38.8 % | bloom, night scene | the chain | 42.2 % |
| threads | slubs | 31.1 % | bloom, night scene | ciliary needles | 4.2 % |
| threads, 1920x1080 | ply twist | 56.7 % | bloom, night scene | dust on the glass | 1.2 % |
| aurora | edge-on folds | 98.2 % | crystal, after 15 s | self-heating front | 32.5 % |
| aurora | travelling surge | 5.8 % | crystal, after 15 s | six-fold lattice | 13.3 % |
| aurora | forbidden-line afterglow | 38.8 % | crystal, after 15 s | crossed polarisers | 8.4 % |

The surge was just entering the frame at the moment measured.

Another effect's state in C (a photo, a night picture, HDR colour, negative values, Cyber Lens state, black), pixels changed against an empty C:

| | threads | aurora | bloom | crystal |
|---|---|---|---|---|
| HEAD, stacked behind it, worst case | 75.6 % | 98.3 % | 51.0 % | 100 % |
| edit, all six | 0 % | 0 % | 0 % | 0 % |

In such a stack the state is overwritten every frame, so a crystal stays a seed and the bloom tail does not build up.

Glow of a white disc of 12 px radius at 960x528, distance from its edge at which the light falls to 0.02 over the background: HEAD 4 px at
the default radius; edit about 40 px.

HEAD against the edit:

| | threads | aurora | bloom | crystal |
|---|---|---|---|---|
| mean change x1000 for bass +0.02 in one frame, T=600 | 14.9 -> 9.1 | 0.9 -> 0.8 | 0.55 -> 0.07 | 0 -> 0 |
| the same for mids | 3.9 -> 1.0 | 23.1 -> 2.7 | 0.44 -> 0.08 | 0 -> 0 |
| the same for treble | 3.8 -> 4.8 | 0.1 -> 0.1 | 9.6 -> 0.1 | 0 -> 0 |
| the same for a pointer step of 0.02 | 10.8 -> 15.3 | 60.7 -> 10.1 | 0.12 -> 0.04 | 0 -> 0 |
| largest full-frame luma step, beating audio | .0140 -> .0048 | .0283 -> .0295 | .0137 -> .0032 | 0 -> .0003 |
| largest full-frame luma step, click and hold | .0067 -> .0062 | .0264 -> .0063 | .0010 -> .0002 | .0016 -> .0008 |
| time per frame, less an empty shader | 21 -> 25 ms, 1.2x | 30 -> 38 ms, 1.3x | 80 -> 113 ms, 1.4x | 13 -> 17 ms, 1.3x |

The threads answer the pointer a little more because the slubs travel with the yarn. Repeat runs of the timing differ by about 0.15x.

Pixels moved by each slider from 0 to its maximum:

| | slider 1 | slider 2 | slider 3 | slider 4 |
|---|---|---|---|---|
| threads | 86.6 -> 93.6 % | 26.7 -> 31.9 % | 79.9 -> 80.1 % | 29.5 -> 34.4 % |
| aurora | 100 -> 100 % | 98.6 -> 98.3 % | 100 -> 100 % | 97.0 -> 97.3 % |
| bloom | 34.0 -> 71.3 % | 75.9 -> 96.3 % | 100 -> 100 % | 69.9 -> 78.6 % |
| crystal, edit after 15 s | 0 -> 59.3 % | 0 -> 25.7 % | 0 -> 50.1 % | 0 -> 98.3 % |

- 80 stress runs (20 per shader) without a non-finite pixel, state or depth value: all params and audio at full with nine clicks at T=7200 and the
  pointer jumping on and off the frame, all params at zero, black, white, strong red and blue HDR sources, the pointer in a corner, and
  NaN, infinity and large values left in C; each in rgba32float and rgba16float. The bloom chain stays bounded in all of them.
- Crystal: 7000 frames (about two minutes) in rgba16float without drift.
- naga clean 4 / 4; `npm run verify:shaders` passes all 11 gates.
- The unit tests, lint and `npm run build` were not run here: they need the project's packages, and `npm ci` fails on `main` at 088a16b
  because of its `package-lock.json`. CI on `main` is red for the same reason.
- Real-GPU visual QA and thumbnails: external. The upgrade ledger was not touched, by request.
