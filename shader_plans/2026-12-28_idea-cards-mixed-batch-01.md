# Idea Cards: mixed batch 01 (painterly oil, bubble lens, CRT magnet, acoustic strings)

Date: 2026-12-28. Written after reading and rendering `main` at 0d107dbe, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `artistic_painterly_oil`
- `bubble-lens`
- `crt-magnet`
- `acoustic-string-theory`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no new state. Everything new is a function of time, the pointer, `u.ripples`, or what C already holds.
- **Time:** no audio, slider or pointer value multiplies absolute time in anything added.
- **Rescues** are repairs of defects measured on HEAD. They are listed apart and are not counted as ideas.

## Cards

```
SHADER: artistic_painterly_oil
IDENTITY: the photo repainted in flat, edge-following oil strokes with wet highlights on a woven canvas
KEEP VERBATIM: sobel edge direction, 4-sector anisotropic Kuwahara, quantized palette, impasto height,
  rotating studio light, canvas, thickness-to-alpha model, the four 2026-11-01 ideas, params
  Brush Size / Paint Wetness / Color Levels / Impasto Strength
INTERROGATION: tactic 3, promoted intermediates: the quantizer throws away its remainder (how close a pixel
  is to the next colour patch), and C.a holds the real height field of the painting. Tactic 2: what does
  thick paint do under a raking light, and what does it do in a hundred years?
ADD:
  1. Toned ground in the seams - a painter works on a burnt-sienna ground and does not quite butt two
     colour patches together. Slivers of that ground show where the quantizer remainder says a patch ends
  2. Raking-light cast shadow - thick paint shades the thinner paint beside it. A short march toward the
     existing light through the stored thickness (exact loads of C.a), so shadows turn with the highlights
  3. Craquelure - dry, thick paint splits into a fine age-crack net with a lifted, light-catching lip on
     the side facing the light. Wet paint does not crack: Paint Wetness closes the net
FORBID: springs, click rings, a sepia grade over the whole frame, cracks in thin glazes
RESCUES:
  a. The specular half vector was never normalized: the "cosine" reached 1.41 and pow(.., 32) returned
     19,660. About 2 % of pixels were white salt specks, and C fed them back up to 1e12. Normalized
A PACKING: vec4(preAces.rgb, paint_thickness), unchanged
```

```
SHADER: bubble-lens
IDENTITY: one soap bubble under the pointer that magnifies the picture and wears moving film colours
KEEP VERBATIM: lens warp, 3-wavelength Snell, Marangoni vortices, drainage, drum modes, Airy glint,
  Plateau rim, rear-wall reflection, click satellites and film shock, params Bubble Size / Magnification /
  Film Thickness / IOR
INTERROGATION: tactic 5, what does a photographer of real bubbles name? The window, seen twice. The round
  outline that is never quite round. Thin blobs of film rising along the rim.
ADD:
  1. The window, twice - the front wall is a convex mirror and shows the room's paned window upright at
     the upper left; the rear wall is concave and shows it again, smaller, dimmer and upside down at the
     lower right. The panes bend with the sphere and take the film colour
  2. Marginal regeneration - patches of thinner film break off the fluid rim at the bottom and climb the
     wall to the top. They change the film thickness, so they are seen as moving colour, not as added light
  3. Shape modes - surface tension rings the outline through its two- and three-lobed modes: a slow
     breath at rest, and a struck wobble that dies out after a click
FORBID: more ripple rings, sparkles, rainbow over the picture outside the bubble
RESCUES:
  a. The drum modes and both shimmers read plasmaBuffer[1..8], which does not exist (the buffer holds one
     vec4). They now read the FFT bins they were written for. A silent picture does not change
  b. pow(negative, 2.0) in the Plateau rim and the film shock is undefined in WGSL. Squared by product
NOTED, NOT CHANGED: the pointer spring in extraBuffer[133..138] is inert (the engine zeroes it each frame),
  so the bubble sits exactly on the pointer
A PACKING: ACES display RGBA, max-blended with C, unchanged
```

```
SHADER: crt-magnet
IDENTITY: a magnet held to a colour tube: the picture bends, fringes and stains around it
KEEP VERBATIM: field, curl, sprung cursor, gun swing, purity stain and degauss, mask moire, bent raster,
  hum bar, bloom, beam sweep, params Magnet Strength / Bloom Intensity / Color Shift / Distortion Radius
INTERROGATION: tactic 2, a magnet moves the beam before it reaches the phosphor. So: which stripe does the
  beam land on, where does the raster end, and what does the iron mask do when the magnet moves?
ADD:
  1. Beam landing walk - the bent beam misses its own phosphor stripe and lights the next one. Each gun
     walks round the R-G-B triad by a slightly different amount as the field rises, which gives the nested
     colour contours everyone remembers. Light is handed between stripes, not added. Color Shift widens it
  2. Raster pull-in - where the field drags the scan past the end of its sweep there is no beam: bare
     dark glass with a thin overdriven last line, instead of smeared edge pixels
  3. Eddy wake - a moving magnet drives currents in the steel mask that oppose it. A lagging lobe behind
     the moving cursor drags the picture along with the sweep and is gone when the hand stops
FORBID: a rainbow overlay, VHS noise, another sweep line, flashing
RESCUES:
  a. The hum bar phase was time * (0.07 + env * 0.05): at T=600 a 0.02 change in bass threw the bar half
     the screen. Constant rate plus a bounded bass offset
  b. pow(negative, 2.0) in the hum bar is undefined in WGSL. Squared by product
A PACKING: (0,0) spring, (1,0) envelope and -7 sentinel, elsewhere ACES display RGBA, unchanged
```

```
SHADER: acoustic-string-theory
IDENTITY: a bank of glowing strings whose standing waves cross as bright lines, bent round the pointer
KEEP VERBATIM: string and harmonic line kernels, band weights, gravity well spring, node glows, pluck,
  sympathetic resonance, pitch glide, nodal pins, params Strings / Tension / Harmonics / Resonance
INTERROGATION: tactic 5, ask a luthier and a piano tuner. What is a bass string made of, what does a tuner
  listen for between two strings, and what does a plucked string do in the first instant?
ADD:
  1. Wound bass strings - low strings carry a copper winding. A slim body lies on each low row, with
     slanted wire turns that catch light; the winding is coarser on lower strings and stops at the plain
     treble strings
  2. Beats between neighbours - adjacent strings are slightly out of tune. In the gap between two rows a
     soft light swells where they are in phase and dies where they cancel, drifting at the difference
     frequency of that very pair
  3. Travelling kinks - a plucked string starts as two kinks that run apart, turn over at the ends and
     come back (d'Alembert). Each click sends the pair along the struck string
FORBID: a new background, bloom over the frame, more rings round the pointer
RESCUES:
  a. Pointer and clicks were vertically mirrored in Generative mode. Now genPointerUv / genRippleUv
  b. The string phase was time * rate * (1 + bass * 0.5): at T=600 a 0.02 change in bass redrew 96 % of
     the frame. Constant rate plus a bounded bass offset. A silent picture does not change
A PACKING: state texels (0,0), (1,0), (2,0).r; elsewhere bassEnv, harmonicField, nodeField, alpha; unchanged
```

## Results (added after the edit)

Found while implementing, so not on the cards above:

- **`bubble-lens`, rescue c.** C holds ACES display colour, and HEAD max-blended it *before* ACES, so tone
  mapping compounded every frame and mid-tones latched onto a few flat colours (a flat 0.18 source settled near
  0.5). The same max-blend now happens after ACES. **This changes the default picture a lot**: mean luma on a
  painted test scene goes from 0.454 to 0.341, the photo keeps its tones, and the film colours are smooth.
- **`artistic_painterly_oil`, rescue a** was worse than the card says. On the same scene at T=20 the runaway
  highlights covered much of the HEAD frame in white stripes (mean luma 0.580, now 0.197).
- `crt-magnet` landing walk and raster edge use the smooth field profile, without the fbm term: with it the
  contours broke up into speckle. The raster only leaves its sweep when a strong magnet is near the bezel.

Where each idea is: search `Idea 5/6/7` in oil and bubble, `Idea 6/7/8` in CRT, `Idea 4/5/6` in strings.
Kept verbatim: every idea in the earlier headers, all params, all A packings.
Formulae: Voronoi border distance (section 12.9 G) for the craquelure; everything else comes from the subject.

### Render evidence (SwiftShader, not a real GPU)

Share of pixels moved by turning one idea off, at default params, 160 px, T=20:

| Shader | Idea | Pixels | Shader | Idea | Pixels |
|---|---|---|---|---|---|
| oil | toned ground | 7.5 % | CRT | landing walk | 66 % |
| oil | cast shadow | 21.6 % | CRT | raster pull-in (strength 0.9, held near the bezel) | 16.2 % |
| oil | craquelure | 15.6 % | CRT | eddy wake (cursor moving) | 38 % |
| bubble | window, twice | 0.8 % | strings | wound bass strings | 9.3 % |
| bubble | film patches | 7.3 % | strings | beats | 37.8 % |
| bubble | shape modes (after a click) | 20 % | strings | kinks (after a click) | 2.4 % |

- Zero non-finite pixels and no validation errors in every run: T near 0, T=20 and T=600, 320-frame runs from
  T=600, each slider at 0 and 1, rgba16float state.
- Bass 0.30 against 0.32 at T=600, mean change per pixel: CRT 0.053 on HEAD, 0.017 now; strings 0.341 on HEAD,
  0.105 now. The rest is the bass-driven well and field, which do not grow with uptime.
- Consecutive frames at T=600: full-frame mean luma stays within 0.0015 (oil, bubble, CRT) and 0.014 (strings).
- Pointer: `pointer-orientation-probe` prints "no local response" for the string shader before and after,
  because the well bends every line in the frame. Run on a copy that outputs only the pointer and pluck terms
  it reads *mirrored* on HEAD and *correct* now, for both the pointer and clicks.
- Frame cost at 256 px, HEAD then now: oil 84 / 91 ms, bubble 9 / 13 ms, CRT 11 / 12 ms, strings 17 / 23 ms.
- Strings with all four sliders at 1 is a near-white frame. HEAD is the same (mean luma 0.788); left alone.
- The FFT rescue in `bubble-lens` was rendered with a scratch copy of the render tool that fills the FFT bins,
  because the repo tool leaves them at zero.
- Real-GPU visual QA and thumbnails: external. The upgrade ledger was not touched, by request.
