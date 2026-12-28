# Idea Cards: further pass on four 4 Dec 12 day-plan shaders

Date: 2026-12-27. Written after reading and rendering `main` at d2882062, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. All four were last upgraded on 2026-12-13.

- `gen-bismuth-hyper-crystals`
- `gen-magnetic-ferrofluid` (not `gen-magnetic-ferrofluid-sculpture`, which stays untouched)
- `gen-cymatic-plasma-mandalas`
- `gen-celestial-forge`

Zero overlap with the other batches running today.

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine has no fifth lane, and all four are in use in
  every file. An appended param could not reach the shader, so none is added. Saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero in a
  still preset. Every idea is driven by music, a held pointer or a click. With silence, no button down
  and no click, colour, alpha and depth must be byte-identical to `main`. With music playing a saved
  preset does look richer than on `main`; no slider turns that off.
- **`play`, the music gate** (bismuth, ferrofluid, cymatic): loudness slewed across frames, quick up, a few
  seconds down, back to exactly zero. An idea fades in and does not flicker with the beat.
- **State:** only in the alpha of the first texels of row 0 of `dataTextureA`, read with `textureLoad` from
  `dataTextureC`. A value is stored as a negative number, which an alpha never is, and only while it is
  non-zero; otherwise those texels hold their plain alpha as on `main`. No new `extraBuffer` writes: the
  engine clears it every frame. The forge keeps its contract: no state at all.
- **Pointer and clicks:** `genPointerUv()` / `genRippleUv()`.
- **Time:** no audio, slider or pointer value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve.

HEAD renders (SwiftShader, defaults, silent and with music): all four intact, no non-finite pixels.

## Cards

```
SHADER: gen-bismuth-hyper-crystals
HEAD RENDER: a tall stepped crystal filling the frame, cyan / magenta / yellow oxide bands, teal rim halo
IDENTITY: an iridescent hopper crystal of stepped terraces that grows by folding
KEEP VERBATIM: fold SDF, nucleation seed, lineage colour, twinning seams, Bragg scintillation, stepped
  oxide film, molten growth front, hopper pits, facet specular, lip glints, params Complexity /
  ColorShift / GrowthSpeed / Specular
ADD:
  1. Contraction cracks (music, bass opens them) - bismuth is brittle and cools behind the growth front.
     On some old terraces a hairline crack runs in a jagged line, dark inside, with one lip of fresh
     silver-pink metal that has no oxide yet. Terraces outside the front, still warm, never crack
  2. Starved hopper floor (music) - the melt drains last from the deepest step of a pit, so its oxide is
     thinnest: the floor cools to a deep steel blue and the pit wall above keeps its bands
  3. Seam flash (click) - a click sends a white-violet spark along the twinning seams, outward from the
     click, with a short afterglow behind it. Off the seams nothing lights up
  4. Torch temper (hold) - heating bismuth in air thickens its oxide. Under the held pointer the
     interference bands march through their orders, and slide back when the torch lifts
FORBID: a shockwave ring over the faces, darkening the crystal, touching the fold SDF
A PACKING: unchanged (HDR linear RGB + semantic alpha); alpha of texels (0..1,0) holds play and torch
  heat while they are non-zero
RESCUES: the nucleation seed took the pointer without the generative y flip, so it sat at the mirrored
  height. Fixed with genPointerUv(); no change while the pointer is at mid-height
```

```
SHADER: gen-magnetic-ferrofluid
HEAD RENDER: a blue-steel blob with pale spike caps, white softbox glints, one orbiting droplet
IDENTITY: a black-mirror ferrofluid drop standing up in Rosensweig spikes
KEEP VERBATIM: hex lattice, labyrinth on hold, Rayleigh ringing, softbox, peak bifurcation, magnetite
  chains, magnetic stress, neck rings, orbiting droplet, click shells, camera orbit, params Magnetic
  Strength / Fluid Density / Oscillation Speed / Iridescence Shift
ADD:
  1. Spike meniscus (music) - the fluid climbs the foot of each spike in a concave fillet. The fillet
     tilts the mirror, so every spike gets a thin bright crescent of the softbox at its base and a dark
     contact line outside it
  2. Lattice lean (music, hold) - the pointer acts as a magnet. The whole lattice slides a little toward
     it and the spikes lean, tallest on the side that faces it. The lean is slow and heavy
  3. Pinch-off (hard bass hit) - a tall spike stretches, its neck thins and snaps, and a droplet flies
     out, slows, and is pulled back into the mass, with a smaller satellite bead behind it, as in
     Rayleigh-Plateau breakup. One volley at a time
FORBID: a second orbiting droplet, recolouring the fluid, more click rings
A PACKING: unchanged (ACES display RGBA); alpha of texels (0..4,0) holds play, lean x, lean y, the slow
  bass average and the time of the last hit while they are non-zero. `main` never reads C.a
RESCUES: click shells opened at the vertically mirrored spot (the orientation probe reads "mirrored").
  Fixed with genRippleUv(); no change without a click
```

```
SHADER: gen-cymatic-plasma-mandalas
HEAD RENDER: an amber and crimson plasma flower under white nodal rings and a curling Chladni figure
IDENTITY: a kaleidoscopic plasma mandala shaped by standing waves on a vibrating plate
KEEP VERBATIM: kaleidoscope fold, three-band interference, sand speckle, antinode bellies, nodal rings,
  angular spokes, belly evacuation, Chladni figure, film iridescence, symmetry memory, cursor swirl,
  click node waves, params Symmetry Order / Plasma Density / Cymatic Frequency / Swirl Chaos
ADD:
  1. Hopping sand (music, treble) - the grains that rest on the Chladni lines are thrown off them. Each
     grain hops on its own small arc to one side of its line, bright at the top, its shadow left on
     the plate, and lands back on the node
  2. Mode beat (music, mids) - a plate driven between two close resonances rings in both. A second,
     cooler figure of the neighbouring mode swells and fades at the slow beat rate, sliding through the
     first, and where the two share a node the line flares
  3. Raised spoke (click) - the click plucks the one angular spoke nearest to it. That spoke stands up
     from the plate as a lit ridge with a shadow on its far side, rings a few times and settles
FORBID: another full ring, a third figure, changing the fold or the plasma colours
A PACKING: unchanged (A/C = final ACES display RGBA, symmetry memory); alpha of texel (0,0), which is
  never read as memory, holds play while it is non-zero
RESCUES (found while building): the pointer spring in extraBuffer never moved, because the engine clears the
  buffer every frame, but one pixel wrote it while others read it. On `main` a few pixels in some frames
  took the pointer at (0,0). The spring is removed and the raw pointer, which every other pixel already
  used, stays
```

```
SHADER: gen-celestial-forge
HEAD RENDER: a granulated pale star with streamers inside tilted straw-gold rings, on a dense starfield
IDENTITY: a star held in contra-rotating forged rings, struck like metal on an anvil
KEEP VERBATIM: temper gradient, hammer flats, hammer scale, quench collar, Damascus lamination, strike
  heat, photosphere, corona streamers, arcs, camera orbit and held zoom, strike front, params Rotation
  Speed / Complexity / Ring Scale / Core Intensity. Stateless, no extraBuffer
ADD:
  1. Strike sparks (click) - each hammer blow throws a fan of sparks from the point it lands. They fly in
     arcs under gravity, cool from white to cherry, and some burst into a small star at the end, the
     carbon burst a smith reads steel by
  2. Heat shimmer (music, hold) - the air between two rings that turn against each other is sheared and
     hot. Only in those gaps the view behind wavers in rising columns, so stars and far rings swim
  3. Cooling flakes (click, bass) - after a strike the outermost ring keeps loose flakes of scale that
     hold their heat longer than the ring under them. Each cools at its own pace from orange to dull red
     and goes out; heavy bass warms a few of them again
FORBID: a second shock ring, sparks without a strike, blurring the rings themselves
A PACKING: unchanged (ACES display RGBA). No state: the gates are the live audio, the button and the click
  age
RESCUES: none
```

## As built

All thirteen ideas are in the files.

| Shader | Where each idea lives |
|---|---|
| bismuth | 1 the `gap` / `crack` / `lipBand` block; 2 `pitFloor`; 3 the `flash` loop and `seam`; 4 `torch` in `thickness` |
| ferrofluid | 1 the `wet` / `fillet` / `contact` block; 2 `leanShift` and the `gLeaning` branch in `map`; 3 `launchDroplets` and `pinchOff` |
| cymatic | 1 the 3x3 grain loop; 2 `beatN` / `otherLine`; 3 `plucked`, `ridgeLit` and `ridgeShade` in the click loop |
| forge | 1 `strikeSparks`; 2 `shear`, `haze` and `bend`; 3 the outermost-ring `flakeAge` block |

- **Default look:** in silence, with no button and no click, colour, alpha, depth and the stored A are
  byte-identical to `main` for three slider settings, one each at start times 0, 97 and 600 s. After music,
  a hold and a click followed by quiet, bismuth, cymatic and forge return to exactly the same picture. The
  ferrofluid returns to within the last-bit rounding of its frame history (at most 0.0000025).
- **Moved from the cards:** the seam flash lights the seams of the whole crystal and one diagonal in about
  half of its blocks; lighting every block seam looked like a wire net. The shimmer bends only what lies
  behind the core, so stars twinkle, and far ring arcs and the corona waver. The lean slides the lattice
  and raises the near spikes more than it tilts them, because the relief is shallow. While the
  pointer is held the lattice gives way to the labyrinth, so its stripes slide the same way.
- **Cost on SwiftShader, frame time against `main`:** bismuth about 1.0x to 1.1x, forge 1.0x to 1.1x,
  cymatic 1.0x at rest and 1.6x with music (the cheapest file), ferrofluid 1.4x at rest and about 2.1x with
  music while droplets are in flight. SwiftShader runs both sides of a branch; no real GPU has been measured.
- **Seen and left alone:** the bismuth and forge cameras put world-up at the bottom of the screen in
  Generative input mode. Fixing that would flip the default picture.
