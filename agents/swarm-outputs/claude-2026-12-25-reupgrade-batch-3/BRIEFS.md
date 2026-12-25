# BRIEFS — 2026-12-25 re-upgrade batch 3 (the four Christmas shaders of #1934, second pass)

Written after the HEAD renders and before any WGSL edit: `gen-frost-etched-windowpane`,
`gen-mulled-spice-amber-swirl`, `gen-stained-glass-winter-rose`, `gen-sugarplum-prism-carousel`.

Shared constraints:
- All four `zoom_params` slots are in use in every file and the engine passes only four, so no
  param can be appended. Every idea is driven by an input that is zero in the default frame (an
  audio band, the held pointer, a click). Silence + pointer at rest + no click must stay
  byte-identical to HEAD.
- No `extraBuffer` writes (the engine clears it every frame). New state goes in row-0 texels of A
  that HEAD leaves at 0, survives `rgba16float`, and has a subtractive decay so it reaches zero.
- Pointer and clicks already come from `genPointerUv()` / `genRippleUv()`; that stays.

HEAD renders (16:9; silent, loud, held, dragged, clicked): four intact pictures. No rescues.

```
SHADER: gen-frost-etched-windowpane
IDENTITY: a view seen through a cold leaded window, fern frost creeping in from the leads, melted
  by a warm pointer and freezing over again.
KEEP VERBATIM: growth front, melt / bead / track water, fern relief, refraction, village and
  picture modes, candles, leads, glints, the click's warm halo, all four params.
INTERROGATION: what does cold glass do when one spot is warmed at once? The ice on it cracks. What
  does breath leave besides meltwater? Fog. What else does ice do to light? It is birefringent.
ADD:
  1. Crazing (click) — the warm halo shocks the ice round it: branching hairline cracks run out
     from the rim through whatever ice is left, catch the light, and heal. Clear glass has none.
  2. Breath fog (held) — breath condenses as a soft fog bank round the melted portal, spreads
     while held, puts a corona round the lights behind it, and clears from the edge inward.
  3. Crystal colours (mids) — ice between the polarised dusk sky and the glass shows interference
     colours, set by its thickness and by the grain direction of each fern barb.
  4. Struck leads (treble transients) — a hit taps the cames and a line of glitter runs from the
     lead up the ferns to their tips.
RESCUES: none.
FORBID: a second frost pattern, new scenery, changing the melt or growth rates.
A PACKING: as HEAD, with row-0 texel (3) = (fog x, fog y, fog amount, fog radius) and (4) =
  (slow treble level, front travel, front strength, 0).
```

```
SHADER: gen-mulled-spice-amber-swirl
IDENTITY: a pot of mulled wine as a warm viscous fluid, ground cinnamon wound into gold eddies,
  star anise and orange wheels riding the current.
KEEP VERBATIM: solver, convection, stirring, spice feed, silk streaks, bodies and their physics,
  oil film, glitter, steam, the click's pinch, all four params.
INTERROGATION: what does a pot do when the fire is turned up? It simmers. What does a stirred
  surface do? It dips. What happens to spirit on hot punch when it is lit? It burns blue.
ADD:
  1. Simmer (bass) — bubbles swell on the surface above the fire as clear domes with a bright rim
     and a hearth glint, and pop into a small ring.
  2. Whirl well (held) — a held spoon winds the surface down into a funnel: the wine is thin and
     bright at its throat, and foam winds round it in a spiral; it stays where the spoon left it
     and fills up again.
  3. Flambe (click) — the pinch lights the spirit: a low blue flame runs out over the wine from
     the click, licks up with amber tips, burns best on the orange-oil film, and dies in patches.
  4. Zest pearls (treble) — the orange wheels spit beads of oil that ride out from the rind on the
     current, each a small lens with an iridescent edge.
RESCUES: none.
FORBID: more bodies, touching the solver or its forces, cold colours outside the flame.
A PACKING: as HEAD, with row-0 texel (16) = (well x, well y, well depth 0..1, 0).
```

```
SHADER: gen-stained-glass-winter-rose
IDENTITY: a leaded rose window in a dark cathedral, its coloured shafts in the air and its whole
  image on the stone floor.
KEEP VERBATIM: the window design, landing, caustic web, march, stone, columns, moon swing, click
  chime, motes, all four params.
INTERROGATION: what stands between the moon and the window in winter? Falling snow. What does the
  window's gold boss do, being cut glass? It throws spectra. HEAD's one window function is used in
  three places, so anything put on the light there must show in all three.
ADD:
  1. Snow shadows (mids) — snow falling outside dims the panes it passes, and the same flakes
     darken the shafts and cross the pool on the floor.
  2. Bevel spectra (held, treble) — the twelve cut bosses throw a crown of small spectra on the
     floor and columns round the pool, blue outermost; they slide as the moon swings.
  3. Peal of lancets (click) — after the chime the twelve lancets light one after another round
     the clock, each fading as the next rings, in the glass, the shafts and the pool.
  4. Incense bank (bass) — low notes roll a bank of smoke along the floor that takes the colour of
     whichever shaft crosses it.
RESCUES: none.
FORBID: a new window pattern, more shafts, full-frame flashes.
A PACKING: unchanged (no new state).
```

```
SHADER: gen-sugarplum-prism-carousel
IDENTITY: a carousel of brilliant-cut crystal sugarplums on gold poles under a cut-glass canopy,
  over midnight velvet.
KEEP VERBATIM: ride geometry, gem tracing, canopy, room, deck, dust, spin and tilt state, the
  click ring and shards, glint halo, all four params.
INTERROGATION: the plums split light: where does it land? On the deck under each one. What does a
  spinning sugar machine throw off? Spun sugar.
ADD:
  1. Plum caustics (mids) — each plum throws an eight-rayed, colour-split caustic on the deck
     below it, tight when the plum rides low and wide when it rides high.
  2. Spun sugar (held) — holding winds fine sugar threads out from the hem: a gauzy skirt that
     trails behind the turn, widens as it is wound, and melts away after release.
  3. Finial beacon (click) — the burst lights the crowning gem, which throws spectral rays that
     sweep with the ride over the velvet folds and light the dust they cross.
  4. Climbing light (bass) — bands of lamp light climb the gold poles and the candy column from
     the deck to the canopy.
RESCUES: none.
FORBID: more plums, new sugar colours, touching the canopy facets.
A PACKING: as HEAD, with row-0 texel (3) = (spun sugar 0..1, 0, 0, 0).
```
