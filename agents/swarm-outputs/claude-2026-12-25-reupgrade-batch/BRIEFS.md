# BRIEFS — 2026-12-25 re-upgrade batch (last three Dec 20 Christmas shaders + glass flock, second pass)

Written after the HEAD renders and before any WGSL edit. Four shaders:
`gen-melting-tallow-candle-wax`, `gen-frost-pinecone-bloom`, `gen-aurora-snowdrift-lanterns`,
`gen-glass-origami-flock`.

Shared constraints:
- All four `zoom_params` slots are in use in every file and the engine passes only four, so no
  param can be appended. Every idea is driven by an input that is zero in the default frame
  (an audio band, the held pointer, a click). Silence + button up + no click must stay
  byte-identical to HEAD.
- No `extraBuffer` state (the engine clears it every frame). New state goes in A, and has to
  survive the `rgba16float` tiers: no packing finer than about 10 bits, and every decay has a
  subtractive term so it reaches zero.
- Pointer and clicks move to `genPointerUv()` / `genRippleUv()` in every file.

HEAD renders (16:9, t = 1..10 and T0 = 600, silent / loud / held / clicked): all four pictures
are intact, nan = 0, no seams or strobes. One defect, in the candle (rescue below).

```
SHADER: gen-melting-tallow-candle-wax
IDENTITY: a fluted pillar candle whose melted wax runs down between the flutes and freezes into
  ridges, lit from inside by its flame.
KEEP VERBATIM: the thickness / temperature / ridge solver and its rates, flutes, amber SSS and
  drip glow, flame and halo, HEAD's wisp, bokeh, breeze on the flame, click surge, all four params.
INTERROGATION: what does a candle maker see that is missing? Wax climbing the wick, the wick
  curling into the flame with a glowing tip, a draught making it gutter. Which quantity does HEAD
  write and never read? `speed` (A.b), and all of A in the air around the pillar.
ADD:
  1. Pool meniscus (bass, surge, draught) — the melt pool fills: a level, translucent amber
     surface stands in the dips of the rim, climbs the wick on its capillary length and pins to
     the lip, with a bright specular line along it. Native: surface tension of the pool HEAD
     only draws as a glow band.
  2. Curling wick with an ember tip (mids, draught) — the braid burns down into a curl that
     leans out of the flame and its tip glows, hotter while the draught blows. It keeps its curl
     and trims back slowly. Native: how a braided wick trims itself.
  3. Soot puffs and heat shimmer (audio) — each beat puts a puff of soot into the air above the
     flame; the puffs climb, wander and thin, and the hot gas bends the lights behind them.
     Native: gives HEAD's wisp a memory, so the smoke carries the music upward.
  4. Draught lean and wax tear (held, click) — while a draught is held the softened pillar bows
     away from it and springs back; a click lets one heavy tear break from the rim above it,
     run down its flute, and leave hot wax in the solver that freezes into a ridge.
RESCUES (not ideas): the breeze spills wax on the UPWIND side. Held at x = 0.3 for 10 s the flame
  leans right while the left half gets 5.52 of ridge and the right half 0.03. The description and
  header both say downwind. One sign. No change while the pointer is still in line with the wick.
  Also: the breeze was `sign(x)`, so the flame jumped from full left to full right as the pointer
  crossed the wick. It is now a ramp 0.08 wide; outside that the flame bends as before.
FORBID: a second candle, replacing the solver, changing the flame's shape, strobing.
A PACKING: on the pillar as HEAD. In the air r, g, a stay 0 and b = soot (was 0). Texel (0,0) =
  (wick curl, lean, lean velocity, ember heat); row 0 is under the pillar and HEAD never reads it.
```

```
SHADER: gen-frost-pinecone-bloom
IDENTITY: a pinecone from above on its golden-angle spirals, opening slowly under rime frost.
KEEP VERBATIM: the 8 / 13 log-polar lattice, scale shape, bloom wave, frost / warmth / wet /
  needle rates, cedar shading, sheen, sparkle, hover halo, crystallization wave, all four params.
INTERROGATION: what does a pinecone do that this one does not? It bleeds resin when warmed, and
  its scales shut when they are cold and wet. What does refreezing water do? It freezes from the
  rim inward, as a front.
ADD:
  1. Resin beads (held) — held heat draws amber resin out of the crevices: drops swell one by one
     at the scale edges, lens the lamp to a bright crescent on their far side, and stay until the
     frost takes them. Native: the resin HEAD already hints at in the gaps.
  2. Refreeze front (held, then released) — the held thaw stays open after release and freezes
     over from its rim inward as a growing front of clear glaze with inward needles, leaving
     fresh frost behind it. Native: slower twin of HEAD's thaw. Growth rule on the thaw mark in A.
  3. 22 degree ice halo (treble) — the needle tips are hexagonal prisms, so the ones at the
     minimum-deviation angle from the lamp flash in halo order: a sharp red inner edge, then
     yellow, then blue-white. Native: what ice crystals do with one lamp.
  4. Spiral frost-snap (click) — from the clicked scale the cold runs quickly along one family of
     spirals and slowly across them; each scale it reaches snaps shut, flashes at its rim, and
     eases open again. Native: cones close when chilled and wet, on the lattice HEAD owns.
RESCUES: none.
FORBID: new objects, changing the cone's palette at rest, thin film beyond HEAD's sheen.
A PACKING: r, g, b as HEAD. a = needle + 2 x thaw level, level 0..7 (0 everywhere until the
  pointer is held, so a = needle as before).
```

```
SHADER: gen-aurora-snowdrift-lanterns
IDENTITY: warm paper lanterns over blue snowdrifts under three aurora curtains, with bokeh snow.
KEEP VERBATIM: curtains, crests, lantern bodies and bobbing, subsurface glow, bokeh layers, hero
  spring, click ember, all four params.
INTERROGATION: what light is missing? The sky's own light on the snow. What does a body dragged
  through air leave? A vortex street. What is A doing? It stores a colour nobody reads.
ADD:
  1. Aurora skylight (mids) — the wind-packed faces mirror the curtains at a grazing angle: the
     rays overhead run down the windward crests, green at the lip and violet below it, and fade
     where a lantern warms the snow. Native: reflects HEAD's own curtains.
  2. Washi fibres and flame (treble, drag) — the paper shows its long fibres and the flame behind
     it, a teardrop that flickers and lags when the hero is dragged. Native: backlit paper.
  3. Lantern wake (held drag) — the dragged hero sheds vortices alternately from each side
     (Strouhal 0.2), and the wake bends the falling motes and lifts powder off the crests, lit
     by the lantern. Native: HEAD's snow and hero, now sharing the same air.
  4. Wish-lantern burst (click, bass) — with HEAD's ember a handful of small sky lanterns light
     one after another, fan out and climb; their flames swell on the bass and warm the drifts.
     Native: the release HEAD already does, done by a crowd.
RESCUES: none.
FORBID: replacing the aurora, new scenery, a camera move.
A PACKING: raw state, was display colour that nothing read. rg = wake velocity (screen heights
  per frame, y down), b = stirred powder, a = 0. Texel (0,0) = hero as HEAD; texel (1,0) =
  (1 + shedding phase, 0, 0, 0).
```

```
SHADER: gen-glass-origami-flock
IDENTITY: a wheeling flock of cranes folded from thin-film glass, with prism edges and wakes.
KEEP VERBATIM: fold geometry, film colours, curl flow, wing-beat, prism glints, wake trails,
  hover pull, held and clicked scatter, all four params.
INTERROGATION: what does a crease do in glass? It is a small prism, so it focuses light at one
  bank angle. How do flocks react? A roll passes from bird to bird faster than any one reacts.
ADD:
  1. Crease caustics (mids, bank) — each wing fold throws a thin line of focused light across its
     facets; the line slides as the wing tilts and flares white when the crane banks through the
     lamp. Native: the fold HEAD already draws, now acting as a lens.
  2. Wingtip spectra (treble / bass peaks) — on a peak the wingtips fan a spectrum behind them,
     red nearest the wing to violet, and the fan feeds the wake so the trail keeps the colour.
     Native: the wingtip is the thinnest prism on the bird.
  3. Thermal (held) — a column of rising air forms at the held pointer: HEAD's scatter opens the
     flock, then the cranes are gathered into a climbing spiral round the column; it follows the
     pointer and lets them go slowly. Native: how cranes really gain height.
  4. Roll wave (click) — a banking wave crosses the flock from the click: each crane rolls as it
     passes, its wings foreshorten, its film runs through the spectrum and the crease flares.
     Native: the agitation wave of real flocks.
RESCUES: none.
FORBID: more birds, a new background, changing the film palette.
A PACKING: as HEAD, with texel (0,0).w = 1 + thermal strength (was always 1).
```

Audio, hold and click do different work in each file: hold bows the candle, bleeds resin, sheds a
wake, raises a thermal; click drops a wax tear, shuts scales, lights a crowd, rolls a flock.
§12.2 formulae used: none claimed; every idea comes from the subject. Idea 2 of the flock is
dispersion in spirit but uses a fan angle, not the saturated Cauchy row.
