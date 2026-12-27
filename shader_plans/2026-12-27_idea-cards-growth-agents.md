# Idea Cards: further pass on four growth and agent shaders

Date: 2026-12-27. Written after reading and rendering `main` at f0f36a00, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. All four were last upgraded on 2026-12-14.

- `gen-physarum-sacred-geometry`
- `gen-murmuration-phantom`
- `gen-dla-copper-deposition`
- `gen-fractal-tree-growth`

Zero overlap with the other batches running today.

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine has no fifth lane, and all four are in use in
  every file. An appended param could not reach the shader, so none is added. Saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero in a
  still preset. Every idea is driven by music, a held or moving pointer, or a click. With silence, a
  pointer at rest and no click, colour, alpha and depth must be byte-identical to `main`. With music
  playing a saved preset does look richer than on `main`; no slider turns that off.
- **Simulation rules:** untouched. Physarum trail, copper deposit / depletion / oxidation / activity and
  the flock's stored density must evolve exactly as on `main`, with music and pointer too. The ideas
  read the simulation and draw on top of it.
- **`play`, the music gate:** loudness slewed across frames (quick up, a few seconds down), so an idea
  fades in and does not flicker with the beat. A slew, not a decay, so it returns to exactly zero.
- **State:** only in `dataTextureA`, read with `textureLoad` from `dataTextureC`, in channels or texels
  whose value `main` never uses. No `extraBuffer` writes: the engine clears it every frame.
- **Pointer and clicks:** `genPointerUv()` / `genRippleUv()`.
- **Time:** no audio, slider or pointer value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve.

HEAD renders (SwiftShader, defaults, silent and with music): all four intact, no non-finite pixels, no
rescue made. Seen and left alone, because fixing it would change the default look: the reed bed of the
murmuration writes alpha 1, the wake reads that back as flock density, and dark smears creep up off
the reeds.

## Cards

```
SHADER: gen-physarum-sacred-geometry
HEAD RENDER: yellow veins on compass arcs over amber petals, bright junction stars, dark spore heads
IDENTITY: slime-mould veins that grow along a Flower-of-Life compass
KEEP VERBATIM: compass agents and three-sensor steering, Tero tubes, 9-point diffusion, shuttle
  streaming, five-fold dislocation, sol core / gel wall, plasmodial sheet, sporangia, gloss, pointer
  repel / oat flake, click circle, params Intensity / Speed / Scale / Mouse Influence
NOTE: "spore heads on mature nodes" is already here (sporangia, 2026-12-14), so it is extended (4)
ADD:
  1. Anastomosis (music, bass) - where three or more tubes really meet, they fuse. The meeting is found
     the way a skeleton is read, by counting how many strands cross a small ring round the pixel. There
     the gel walls dissolve and a web of amber sol fills the crotches, swelling with the bass
  2. Dry cracks (music) - each spot remembers how thick its vein was. Where the trail has faded below
     that memory, the leftover slime turns to a pale husk and splits into small polygons; when the
     plasmodium flows back it heals. A living vein never cracks
  3. Dyed flake (hold) - as in the lab trick of feeding stained oats, the held flake bleeds blue dye,
     which travels outward only inside the tubes and turns the yellow sol green
  4. Spore burst (click) - the click circle runs on past its compass ring; each ripe head it reaches
     splits open along its lobes and lets go a puff of spores that spreads and thins out
FORBID: changing deposit, decay or steering; new rings; a rainbow wash; cracks over the whole frame
A PACKING: A.a unchanged (trail). A.g = dye 0..1, A.b = remembered thickness 0..1, A.r = display red
  except texel (0,0) = play and the corner sentinel. `main` never reads A.rgb outside the corner
```

```
SHADER: gen-murmuration-phantom
HEAD RENDER: violet smoke coils over an indigo-to-rose sky, single starlings at the fringe, a comb of
  dark reeds along the bottom
IDENTITY: a starling flock turning as one body in a dusk sky above its reed bed
KEEP VERBATIM: banking agitation, marginal opacity, correlated turn, heading-defect eye, roost pour,
  fringe starlings, flap-and-glide, flow-carried wake, reeds, click scatter, params Flock Size / Shape
  Morph / Glint Intensity / Cohesion
ADD:
  1. Shadow on the flooded field (music) - the ground under the reeds is wet and holds a little sky.
     The stored flock is summed up each column, and where it is densest its shadow lies on the water and
     in the low mist, sliding along as the flock turns
  2. Dusk cooling (music, with the pour) - the earth's own shadow rises behind the roost: a slate-blue
     band with the pink belt of Venus on top. It climbs higher while the flock pours in
  3. Wingtip streaks (hold, click, bass) - on a hard bank the resolved starlings near the predator pull
     two short pale threads off their wingtips, along their own heading, only in the bright half of
     the banking band
FORBID: recolouring the flock, streaks in the smooth core, darkening the whole sky, a second click wave
A PACKING: unchanged (display RGBA, alpha read as density); the alpha of texel (0,0), hidden
  under the ground, holds play. New layers never enter A
```

```
SHADER: gen-dla-copper-deposition
HEAD RENDER: pale copper arms spiralling out of a small cathode disc in a blue bath, a few bubbles
IDENTITY: dendritic copper growing off a cathode in copper-sulphate solution
KEEP VERBATIM: the attachment rule and all four state channels, tip screening, growth-front sheen,
  dendrite twins, meniscus, annealing grain, current crowding, cupric bath, bubbles, sparks, held
  electrode, click nuclei, params Growth Scale / Arm Count / Oxidation / Spark Intensity
ADD:
  1. Live cathode edge (bass; hold; click) - current crowds at the rim of a conductor, so the bare edge
     of the cathode burns as a thin bright line with short uneven hairs of light reaching into the bath.
     The held electrode and a fresh click nucleus get the same edge, because deposition starts there too
  2. Bubble trails (music, treble) - every live bead tows a string of tiny beads back to the copper it
     was born on, and leaves a faint clear path through the blue
  3. Oxide bloom (music, mids) - older copper breaks out in small velvety spots of cuprite, brick red
     with a violet-brown rim. Each spot has its own age of onset and widens with the stored oxidation, so
     the old roots are mottled and the fresh tips stay clean
FORBID: touching growth, a glow over the whole deposit, more click rings, rainbow oxide
A PACKING: unchanged; the corner texel (r = sentinel) now also holds play in .g
```

```
SHADER: gen-fractal-tree-growth
HEAD RENDER: a small forked tree with ringed bark, pale sap bands, violet leaves and amber falling leaves
IDENTITY: a tree that unfurls branch by branch, with sap rising and leaves coming and going
KEEP VERBATIM: 32 paths and their growth, idle sway, sap pulses, bark rings, meristem glow, reaction
  wood, lenticels, phototropism, abscission, held wind, click rings, params Branch Depth / Branch
  Spread / Growth Phase / Leaf Glow
ADD:
  1. Bud scales (music, treble) - when a leaf has let go, its bare tip is dormant and closes in a small
     pointed bud of overlapping brown scales with pale edges; it opens when the leaf comes back
  2. Root flare (music, bass) - the trunk now stands on something: buttresses spread from its foot and
     run out as tapering surface roots, and each beat draws a pulse of sap in along them to the trunk
  3. Shared wind (music, pointer sweeps) - one slow gust leans every outer branch the same way, more
     toward the tips, while the two main limbs hold still. A sweep of the pointer pushes it. Falling
     leaves drift with the same wind
FORBID: a ground plane, a new leaf colour, moving the trunk, gusts from the held wind that exists
A PACKING: A.rgb unchanged (raw HDR). A.a, which `main` never reads, holds play, wind, wind speed and
  the last pointer x in the first four texels of row 0
```

## As built

All thirteen ideas are in the files.

| Shader | Where each idea lives |
|---|---|
| physarum | 1 the two-ring count and `fuse` / `web`; 2 `husk`, `crackEdge` and the `dry` block; 3 `dye`, `flakeStain` and `dyeCol`; 4 the `burstOpen` / `spores` loop and `lobeCut` |
| murmuration | 1 the `column` sum, `water` and `mist`; 2 `earthShadow` and `belt`; 3 the `hardBank` / `streak` block |
| copper | 1 `liveEdge` and `edge`; 2 the `trailBead` / `trailPath` loop; 3 the `bloomIn` / `cuprite` block |
| tree | 1 `budPath` in the leaf loop and the bud block after it; 2 the `rootField` loop; 3 `breeze` in the bend and in `fallPos` |

- **Default look:** in silence, with the pointer at rest and no click, colour, alpha and depth are
  byte-identical to `main` for three slider settings and start times 0, 97 and 600 s. After music, a hold
  and a click followed by quiet, each returns to exactly the same picture, with 32-bit and 16-bit state.
- **Simulation rules:** with music, pointer and clicks running, the stored trail, all copper channels and
  the flock's stored colour and density are byte-identical to `main`, gate texels aside. The tree has no
  simulation; its wind bends the branches on purpose while music or a pointer sweep drives it.
- **Moved from the cards:** a spot must fade further before it cracks than first planned, so the veins keep
  their colour. The physarum web is averaged over two rings because one ring gave a ragged edge.
- **Cost with music, SwiftShader:** a frame takes about 1.0x (physarum), 1.15x (murmuration), 1.6x (copper,
  the cheapest file) and 1.2x (tree) as long as on `main`. No real GPU has been measured.
