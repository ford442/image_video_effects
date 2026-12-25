# Idea Cards: second pass on the four Christmas shaders of #1937 (2026-12-25, Duet)

Written after reading and rendering `main` at 8158288e, before any WGSL edit.

- `gen-crystal-snowflake-kaleidoscope`
- `gen-moravian-foil-star`
- `gen-hot-cocoa-marshmallow-swirl`
- `gen-starlit-pine-bough-snowfall`

No overlap with #1938 (`gen-tinsel-mirrorball-caustics`, `gen-holly-berry-lacquer-wreath`,
`gen-yule-log-ember-crackle`, `gen-mistletoe-dew-prism`), and no other pull request was open. The
ideas of today's other second passes (#1931, #1932, #1935, #1936) were read too, so that none is
repeated here.

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine sends four values and the panel shows four
  sliders. All four are in use in every file, so a fifth param would do nothing. None is added. Saved
  params stay byte-exact.
- **Default look:** every idea is driven by an input that is zero in the default frame: an audio
  band, a drag, a held pointer or a click. With silence, a pointer at rest and no click, each picture
  must be byte-identical to `main`.
- **State:** only in `dataTextureA`, in row-0 texels that `main` leaves at zero, read back with
  `textureLoad` from `dataTextureC`. It has to survive `rgba16float` and return to exactly zero when
  the input stops. No `extraBuffer` writes, no `dataTextureB`.
- **Pointer and clicks:** through `genPointerUv()` / `genRippleUv()`, as now.
- **Time:** no audio, slider or held value multiplies absolute time.

`main` renders (16:9; silent, loud, held drag, click) show four intact pictures. No rescues.

## Cards

```
SHADER: gen-crystal-snowflake-kaleidoscope
IDENTITY: a view down a hexagonal mirror tube full of ice: dendritic flakes, prism facets, rime on
  the seams, the picture or a tree's lights behind.
KEEP VERBATIM: the 30-60-90 fold and its light loss, both flakes and their recrystallising, facets,
  five-wavelength refraction, bloom, harmonics up the arms, rime, glints, afterglow, source search
  and tree-light fallback, all four params.
INTERROGATION: what does a real mirror tube have that this one lacks? Mirrors with ground edges,
  and a chamber with depth. What happens to a kaleidoscope if a mirror moves? Its order changes.
ADD:
  1. Etched bevels (mids) - each mirror has a ground bevel along its seam. It shows the view a second
     time, shifted, under a fine frosted tooth, and its inner edge splits a prismatic glint that
     runs along the seam.
  2. Chamber depth (drag, held) - the front flake, the back flake, the facets and the lights lie at
     four depths. Dragging tips the tube, so they slide over one another, and the front flake
     throws a soft shadow on what lies below. It settles level again after the drag.
  3. Fold-order shimmer (click) - a click rings the mirrors. As its front passes, the hexagon is
     folded again to twelve and then eighteen, and the arms split and close like a struck chord.
  4. Sparkle sweep (treble) - a bright line turns round the tube like a lamp carried past it, and
     fine crystal faces fire along it in spectral order.
RESCUES: none.
FORBID: new flakes, another mirror layout at rest, any change to the source search.
A PACKING: as main, with row-0 texel 5 = (tip x, tip y, 0, 0).
```

```
SHADER: gen-moravian-foil-star
IDENTITY: a raymarched 26-point Moravian star in gold, crimson and emerald foil, turning in dark
  winter air round a warm lantern.
KEEP VERBATIM: the solid and its symmetry, creases, brushing, mirror bounce, pierced stars, seams,
  rigid-body spin, click run-out and tip bursts, gilt dust and haze, all four params.
INTERROGATION: what does a paper-star maker do to plain foil? Embosses it with a gilt pattern. Where
  does a lit paper star leak? Through its folds, in thin sheets. What does a spinning body do when
  pushed off its axis? It precesses.
ADD:
  1. Gilt filigree (mids) - fine scrollwork is embossed along every pyramid, mirrored at the centre
     crease. Its slopes catch the key light, and its ridges show gold on the crimson and emerald.
  2. Seam rays (bass) - the lantern leaks through the folds between points as thin sheets of light
     in the mist. They are found from the star's own seam geometry, so they turn with it and the
     points in front cut them off.
  3. Precession glint (drag, held) - a star pushed past its resting spin nods as it turns, and a
     gleam runs round the points at the rate of the nod. Both die away as it coasts back.
  4. Solstice flare (click) - the tip nearest the click opens into a long four-rayed star in the
     colour of its foil. Its length follows the bass and its shimmer the treble.
RESCUES: none.
FORBID: more points, changed proportions, flares on every tip.
A PACKING: as main, with row-0 texel 6 = (nod, phase hi, phase lo, 0).
```

```
SHADER: gen-hot-cocoa-marshmallow-swirl
IDENTITY: a mug of cocoa from above as a thick fluid: cream ribbons, cinnamon eddies, toasted
  marshmallows, steam.
KEEP VERBATIM: the solver and its forces, cream separation, cinnamon, marshmallow drift and melt,
  click drop, window and bulbs in the surface, mug, table, steam, all four params.
INTERROGATION: what does thick chocolate do where it meets a wall or a marshmallow? It climbs. What
  does a mug do on a table by a loudspeaker? It trembles in rings. What happens to sugar under a hot
  spoon? It caramelises.
ADD:
  1. Meniscus gloss (mids) - the cocoa climbs the mug wall and the foot of each marshmallow, and
     that curved dark lip catches a flickering line of hearth light. Foam has none.
  2. Bobbing wakes (bass hits, click) - each marshmallow floats on its own spring. A hit dunks it,
     it bobs, and rings run out from its foot and push the cocoa in the solver.
  3. Caramel thread (held) - the held spoon lets out a thread of caramel. It is a chain of points
     carried by the simulated current, so it winds into the vortex, thins and dissolves.
  4. Table hum (bass) - the round surface stands in rings and lobes, as a cup does near a speaker,
     and the window and the bulbs shiver in it.
RESCUES: none.
FORBID: more marshmallows, changes to the stir at rest, a new fluid field.
A PACKING: as main, with row-0 texels 15 + i = marshmallow i (bob, bob speed, 0, 0), 21 = (next
  slot, time to next point, slow bass, held last frame), 22 + 2j = thread point j (x hi, x lo,
  y hi, y lo), 23 + 2j = (strength, starts a thread, 0, 0).
```

```
SHADER: gen-starlit-pine-bough-snowfall
IDENTITY: snow-laden pine boughs round an indigo starlit sky, a far cabin's windows as warm bokeh.
KEEP VERBATIM: boughs needle by needle, their springs and snow loads, powder field, wind, six planes
  of flakes, gust and crystals, moon, stars, cabin, frost, all four params.
INTERROGATION: what else is in a cold northern sky? A low aurora. What hangs in the air when it is
  too cold to snow? Diamond dust, which draws a pillar over every lamp. What does a bough do when it
  is pulled down and let go? It throws its snow up.
ADD:
  1. Northern glow (mids) - a low green arc with faint rays stands behind the far pines, and the
     crowns of the snow on the boughs take a thin green rim from it.
  2. Diamond dust (treble) - tiny ice plates hang in the near air and flash one by one as they
     rock. They draw a warm pillar over the cabin windows and a pale one through the moon.
  3. Bough recoil (held, then released) - a held bough is weighed down by the hand. Let go, it
     springs back past its rest and throws its powder upward in a plume.
  4. Shooting star (click) - a meteor crosses the sky away from the click. Its head glints with the
     treble, its train fades slowly, and its light passes over the snow.
RESCUES: none.
FORBID: a full curtain aurora, more boughs, any change to the snowfall at rest.
A PACKING: as main, with row-0 texel 17 + i = bough i (pull, 0, 0, 0).
```
