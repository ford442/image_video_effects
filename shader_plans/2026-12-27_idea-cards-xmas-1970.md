# Idea Cards: second pass on the four Christmas shaders of ford442/image_video_effects#1970

Date: 2026-12-27. Written after reading and rendering `main` at 8d1ab4ac, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. No overlap with the parallel second pass on
ford442/image_video_effects#1969 (mailbox flag, garden hose, porch swing, patio chair).

- `gen-wrapping-paper-foil-crinkle`
- `gen-advent-calendar-doors`
- `gen-pine-needle-bokeh`
- `gen-electric-window-candles`

## Shared constraints

- **Params:** `zoom_params` is one `vec4` and the engine has no fifth lane. All four are in use in every
  file, so an appended param could not reach the shader. None is added; saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero in a
  still preset. Every idea is driven by an audio band, pointer movement, a held pointer or a click. With
  silence, a pointer at rest and no click, each picture must be byte-identical to `main` at any slider
  setting. With music playing a saved preset does look richer than on `main`; no slider turns that off.
- **State:** only in `dataTextureA`, in row 0 texels or channels that `main` leaves at zero (candles also
  use row 2), read with `textureLoad` from `dataTextureC`. It must survive `rgba16float` and come back to
  zero when the input stops. No `extraBuffer` writes: the engine clears it every frame.
- **Pointer and clicks:** through `genPointerUv()` / `genRippleUv()`, as now.
- **Time:** no audio, slider or pointer value multiplies absolute time. No full-frame flashes.
- **Tone:** new light is added before the existing clamp to 6 and the ACES curve. Alpha keeps its meaning.

HEAD renders (SwiftShader, 640x360, default params, silent and with music): all four intact, no
non-finite pixels, no rescue needed.

## Cards

```
SHADER: gen-wrapping-paper-foil-crinkle
IDENTITY: crumpled crimson foil in flat facets, printed with snowflakes, stars and firs, under five
  sliding coloured strip lights
KEEP VERBATIM: facets at three sizes, crease glints, five strip lights, the print, dent field in A, click
  fold-star and puckers, hair wrinkles, wink glitter, picture-as-print and crimson fallback with the
  source probe, params Crinkle / Motif Size / Colour Light / Shimmer
INTERROGATION: what else is on a wrapped present? Ribbon, tape, and a corner somebody could not leave alone.
ADD:
  1. Ribbon that bites (music, bass) - when music starts, an ivory satin ribbon is drawn across the sheet
     both ways and crosses itself. The foil under it is pulled into a trough: whole facets lean in to it
     and small puckers run out from its edges, and each bass hit pulls it tighter
  2. Tape seam (mids) - a strip of clear tape with a serrated end. It holds the crumple flat, so it
     mirrors the lamps harder and whiter than the foil does and flashes as one long plane; bubbles stay
     where a crease runs under it. Clear tape is only seen when light rakes it, so mids bring it out
  3. Torn corner (hold) - holding the pointer works the nearest corner loose. It tears along a ragged,
     fibrous edge and curls over to show the pale paper backing, throws a shadow on the foil, and lies
     down again after the pointer is let go
  4. Facet run (plasmaBuffer bands) - three fronts, one per band, cross the sheet, and each facet a front
     passes lights once as a whole plane. Ink stays out of it, so the print gets crisper, not flatter
FORBID: rainbow foil, a bow over the middle of the picture, more click rings, bloom over the print
A PACKING: rows 1 and up unchanged; row 0 texel 3 (zero at HEAD) = (music 0..1, tear 0..1, corner 0..3, 0)
```

```
SHADER: gen-advent-calendar-doors
IDENTITY: one painted winter village die-cut into numbered doors that swing open on lamp-lit miniatures
KEEP VERBATIM: acPaint, hinged spring doors in perspective, printed backs, six miniatures, spill, the
  light that the beat steps behind shut doors, die-cut and hinge crease, mica glitter, nudge / hold /
  click, params Doors / Pace / Lamp Glow / Glitter
INTERROGATION: what is a calendar door before it opens? Foil number, perforation, card thin enough to
  glow, and a ledge for snow.
ADD:
  1. Gold leaf numbers (mids) - the numerals are stamped, with a bevel. The light comes from whichever
     neighbouring door is open, so each stroke is bright on the side that faces that lamp and dark behind
  2. Perforations that breathe (bass) - the beat pushes the shut doors from behind. The free edges lift by
     a hair: a thin shadow opens outside the cut, and lamplight pricks through the holes between bridges
  3. Snow dust (treble) - powder settles on the top edge of every shut door and along the foot of the
     card frame. When a door opens its ledge tips off and sifts down past the door below it
  4. Shadow show (pointer) - the nearest shut door is warmed from behind until the card turns
     translucent, and the miniature behind it shows through as an amber silhouette before it is opened
FORBID: changing when doors open, a glow over the whole card, new miniatures, falling snow in front
A PACKING: unchanged; door texels .w (zero at HEAD) = snow on that door 0..1; row 0 texel 3 .z = snow on
  the frame 0..1
```

```
SHADER: gen-pine-needle-bokeh
IDENTITY: a macro photograph of pine boughs at one focal plane, with seven-bladed discs of light behind
KEEP VERBATIM: one CoC for boughs and lights, five needle shells round the twig, seven blades, cat's eye,
  onion rings, coloured rims, focus spring, held aperture, click cluster, params Focus / Bokeh Size /
  Needles / Rim Light
INTERROGATION: what does a real lens do that this one does not? It has colour error. What is between the
  bough and the lens? Loose needles and cold air.
ADD:
  1. Hoarfrost (treble) - rime grows back from the tips of some needles, in crystals that glint one by
     one. It takes the blur of its own bough, so it is crisp only where the focus is
  2. Needles let go (bass hits, pointer sweeps) - a loose needle turns and flutters down through the depth
     of the scene, from behind the boughs to in front of the lens. It snaps sharp as it crosses the focal
     plane and goes soft again, and passes behind or in front of each bough by its real distance
  3. Colour error that breathes (all bands, and lit clusters) - red and blue focus at slightly different
     distances, so the brightest discs carry a thin blue edge outside and a warm one inside. The order
     turns over when the focus is pulled past the lights
  4. Light that arrives by depth (click) - after the cluster lights, its light reaches the boughs from far
     to near, one distance after another, and strikes extra needle edges on each. The gaps between
     arrivals and the dark near bough keep the planes apart
FORBID: bloom over the frame, snowfall, lifting the shadows between needles, a second click ring
A PACKING: unchanged; row 0 texel 2 .zw (zero at HEAD) = (frost 0..1, slow bass), texels 3..5 = loose
  needles (age 0..7 s, seed 0..1, place it fell from, strength 0..1)
```

```
SHADER: gen-electric-window-candles
IDENTITY: a sill of electric tapers with filament bulbs in blown chimneys, before a frosted night window
KEEP VERBATIM: the arch of tapers, drips and brass feet, filament bulbs, chimneys, two pane ghosts, spill,
  frost ferns that draw back from warmth, night and snow, lean spring, click blackout and stutter, params
  Candles / Glow / Frost / Wobble
INTERROGATION: what does a cold window do in a warm, noisy room? It sweats. What does varnish do? It
  doubles everything.
ADD:
  1. Condensation (mids) - breath gathers as beads on the clear, cold parts of each pane, away from the
     bulbs and off the frost. Every bead holds the candle row upside down as a warm crescent on its far
     side; the heavy ones let go and leave a clear track
  2. Polished sill (bass) - each foot, taper and bulb stands on its own upside-down image in the varnish,
     drawn out toward the room and broken by the grain; the beat brings it up with the bulbs
  3. Lean together (pointer) - when the pointer sways a flame, its pool of lit air, the bright wall of the
     chimney and its light on the sill swing with it: the near wall flares, the far wall goes dim
  4. Frost takes the lamp (click) - while a bulb is dark, crystals climb its chimney from the rim and the
     gallery, and the ferns of the pane reach in behind it. When the filament catches, the frost clears
     from the bulb outward and leaves melt drops on the glass for a while
FORBID: real flames or smoke, a fogged-over window, recolouring the bulbs, a flash on the click
A PACKING: rows 0 and 1 unchanged but row 0 texel 2 .zw (zero at HEAD) = (moisture 0..1, polish 0..1);
  row 2, column i (zero at HEAD) = candle i: (chill 0..1, melt drops 0..1, 0, 0)
```

## As built

All sixteen ideas are in the files; grep the "Second pass" lines of each header.

| Shader | Where each idea lives |
|---|---|
| foil | 1 `wpBand` / `wpTrough` / `wpGather` and the satin loop; 2 the `tape` block and `wpHard`; 3 the `tear` block; 4 `wpRun` |
| advent | 1 the `leaf` branch of `acFront`; 2 the `push1` block after the die-cut; 3 `acLedge`, the powder block and the door state; 4 `acShade` / `acThrough` |
| pine | 1 `rime` in `pbNeedles`; 2 `pbLoose` / `pbLay` and the loose-needle state; 3 `burn`, `kR`, `kB` in `pbLights`; 4 `pbArrive` |
| candles | 1 `ecBeads` / `ecWater` and the condensation block; 2 the `polish` block; 3 every use of `sway` and `xl`; 4 `ecChill`, the chimney ice and the row 2 state |

- **Default look:** silent, pointer at rest, no click: colour, alpha and depth are byte-identical to `main`
  for every shader and slider setting tried, at start times from 0 to 6000 s, and for the foil with a
  picture bound too. After music, a hold and a click followed by 45 s of quiet they are identical again
  (with `rgba16float` state the candles differ by at most 0.0004, left over from the lean spring).
- **One thing moved from the card:** the colour error of the pine discs is held to 16 % of a disc's radius
  either way. Without that, small discs near focus turned solid magenta or yellow.
- **Cost:** on SwiftShader, with music, a frame takes about 1.3x (foil), 1.45x (advent), 1.4x (pine) and
  1.5x (candles) as long as on `main`. That is a software renderer; no real GPU has been measured.
