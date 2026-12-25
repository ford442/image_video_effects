# BRIEFS — 2026-12-25 re-upgrade batch 2 (the four Dec 24 Christmas shaders, second pass)

Written after the HEAD renders and before any WGSL edit. Four shaders from #1933:
`gen-north-star-astrolabe`, `gen-icicle-organ-chimes`, `gen-peppermint-glass-ribbon`,
`gen-sleigh-bell-resonance`.

Shared constraints:
- All four `zoom_params` slots are in use in every file and the engine passes only four, so no
  param can be appended. Every idea is driven by an input that is zero in the default frame
  (an audio band, the moving or held pointer, a click). Silence + pointer at rest in the centre +
  no click must stay byte-identical to HEAD.
- No `extraBuffer` writes (the engine clears it every frame). New state goes in A, in channels or
  row-0 texels HEAD leaves at 0, and has to survive `rgba16float`; every decay has a subtractive
  term so it reaches exactly zero.
- Pointer and clicks already come from `genPointerUv()` / `genRippleUv()`; that stays.

HEAD renders (16:9, silent / loud / held / clicked): all four pictures are intact, no seams,
strobes or non-finite pixels. No rescues.

```
SHADER: gen-north-star-astrolabe
IDENTITY: an engraved brass and frost-glass astrolabe with Polaris burning at its pivot, two
  gimbal rings tumbling around it and starlight shafts cut by the brass.
KEEP VERBATIM: stereographic plate, rete, limb, both gimbals and their engraving, shaft march,
  beam, rule, flare arcs, solstice alignment and flash, all state integration, all four params.
INTERROGATION: where do two gimbal rings really meet? On the line where their planes cross, and
  a fine instrument carries a jewel bearing there. Jewel bearings are sapphire. What does the
  degree scale do with the music? Nothing yet. Which A channel is 0? b.
ADD:
  1. Sapphire bearings (treble, held, flash) — a frost-rimmed sapphire lens sits at the four
     points where neighbouring rings cross, and splits the star into diffraction halos: rings
     whose radius grows with wavelength, so blue is innermost. Native: the bearing the gimbal needs.
  2. Solstice stardust (bass, held, flash) — dust shed by the bearings and by the held beam's
     tip drifts round the pole in A.b, leaving the arcs that star trails leave. Native: the sky
     already turns about this pivot.
  3. Gimbal parallax glint (moving or held pointer) — one lamp steered by the pointer; each ring
     returns it from the two points where its rim lies square to the half vector, so the glints
     slide round the rings at different rates. Native: how nested turned rings catch a lamp.
  4. Degree-tick harmonics (bass, mids, treble) — a pulse of 2, 5 and 12 crests runs round the
     engraved scales and lights the ticks it passes. Whole crests per turn, so no seam.
RESCUES: none.
FORBID: more rings, a new sky, changing the flare arcs, strobing.
A PACKING: as HEAD, with b = stardust (was 0) and row-0 texel (4) = (bass, mids, treble
  envelopes, 0).
```

```
SHADER: gen-icicle-organ-chimes
IDENTITY: fifteen icicles hung like an organ facade, each ringing at its own mode in spectral
  light, before a frosted pane that shakes with them.
KEEP VERBATIM: facade geometry, FFT band mapping, energy / sway / strike state and rates, the
  spectrum and its antinodes, the pane wave solver, crystals, sparks, wind-chest, all four params.
INTERROGATION: how does one organ pipe wake another? Through the wind-chest, on a shared partial.
  What does warm, shaken ice do? It drips. What plays glass without striking it? A bow.
ADD:
  1. Sympathetic overtones (any strike) — a struck pipe sends a front along the wind-chest; the
     pipes it reaches answer a little later on a higher partial, as fine nodes in the colour of
     the pipe that woke them. Native: HEAD couples energy only, always at a pipe's own mode.
  2. Refracting melt-drops (any strike) — a struck pipe lets one clear drop swell and fall. The
     drop turns the hall upside down inside it and throws a rainbow arc on the pane, red outside.
     Native: the slow water beside HEAD's fast sparks.
  3. Bow drag (held and moving) — dragging draws a bow over every pipe it crosses: friction
     bands creep up and down the ice from the contact height, and keep shimmering as they die.
     Native: ice is a glass-harmonica body; HEAD has only the pluck.
  4. Frost-chord rose window (click) — behind the ice a twelve-petal rose window freezes outward
     from the click, its panes lit by the pipes that are ringing; its tracery stays as frost.
     Native: the lancet hall and the frost pane HEAD already draws.
RESCUES: none.
FORBID: more pipes, changing the pipe palette, a second wave solver.
A PACKING: as HEAD, with row-0 texels (16 + i) = (overtone, source distance, drop age, drop x)
  and (31 + i) = (bow charge, contact height, 0, 0) for pipe i. Unused texels were 0.
```

```
SHADER: gen-peppermint-glass-ribbon
IDENTITY: three twisted ribbons of blown candy glass with ruby, emerald and milk enamel inside.
KEEP VERBATIM: ABC warp, centre lines, twist, slab march, cane colours, studio, clear coat,
  spring pull and wind, click pulse, glint halo, all four params.
INTERROGATION: what does pulled glass carry? Seeds: trapped bubbles, stretched along the pull.
  What happens where it is held in the flame? It glows, thins and sags. What sits on peppermint?
  Sugar, and it stays where the bend holds it.
ADD:
  1. Seeds in the glass (mids) — bubbles trapped in the core, longer along the pull, each with a
     dark total-reflection rim and a warm crescent; seen best through clear cane. Native: HEAD's
     mids already light the glass from inside, and this is what that light would find.
  2. Sugar on the bends (bass, click) — frosted sugar settles on the rims where the centre line
     turns hardest, spreads as it builds up, and dissolves slowly. Native: needs the curvature of
     HEAD's own centre line.
  3. Molten stretch (held) — the held spot of the nearest ribbon heats: it glows, necks down,
     sags, and its stripes draw out along the pull; it cools where it was left. Native: HEAD
     pulls the ribbon, but the glass never softens.
  4. Stripe sparkle (treble) — sparkles run along the edges of the enamel stripes in a travelling
     sweep. Native: rides the stripe coordinate, not the screen.
RESCUES: none.
FORBID: more ribbons, new dyes, touching the studio reflections.
A PACKING: as HEAD, with row-0 texels (5) = (heat of ribbons 0..2, sugar) and (6) = (heated x,
  0, 0, 0). Unused texels were 0.
```

```
SHADER: gen-sleigh-bell-resonance
IDENTITY: nine brass jingle bells swinging from a red harness strap in blue dusk, with metal rings
  running out through the air and golden caustics where they fold.
KEEP VERBATIM: pendulums, strike rules, wave solver, caustics, brass, slots, girdle, petals,
  hoarfrost, bursts, strap, snow, all four params.
INTERROGATION: what is missing from the cold air? Breath. What makes the jingle? The steel pea,
  which HEAD shows only as a dull glow. Which A channel is 0? a.
ADD:
  1. Breath vapour (held, bass) — warm breath from the held pointer, and puffs from the bells'
     slots on the bass, drift in A.a; swinging bells drag them and curl them up behind. Native:
     the air HEAD's waves already cross.
  2. Steel pea flash (transients) — a snare hit throws the polished pea against the slot: a cold
     glint, seen only through the opening, and a flash of light on the slot's lips. Native: the
     pea HEAD has, made of steel.
  3. Chime sweep (held and swept) — a held stroke lets go a gust that runs on along the strap
     from the pointer, combing the snow into streaks and ringing each bell as it passes.
     Native: a wind chime is played one tube after another.
  4. Harmonic chorus (click) — after the click's front, the bells answer each other: strings of
     light between neighbours stand in 1 to 4 loops, and two fainter echoes ring the bells again.
     Native: the partials of a set of tuned bells.
RESCUES: none.
FORBID: more bells, changing the brass, a second wave solver.
A PACKING: as HEAD, with a = vapour (was 0), row-0 texel (10).y = pea flash, and texel (11) =
  (gust x, gust speed, gust strength, gust height). Both were 0.
```
