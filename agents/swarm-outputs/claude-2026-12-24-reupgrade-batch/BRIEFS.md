# BRIEFS — 2026-12-24 re-upgrade batch (Dec 20 Christmas shaders, second pass)

Written after the HEAD renders and before any WGSL edit. Four shaders: `gen-music-box-cylinder`,
`gen-cryo-forge-quenching`, `gen-candlelit-hearth-embers`, `gen-clockwork-nutcracker-orrery`.

Shared constraint: all four `zoom_params` slots are in use in every file and the engine passes
only four, so no param can be appended. Every idea is driven by an input that is zero in the
default frame (audio band, held pointer, click). The default frame (silence, button up, no
click) must stay byte-identical to HEAD. No `extraBuffer` state (the engine clears it every
frame); new state goes in a free A channel or a documented A texel.

HEAD renders (384 px, t = 2 and `T0=600`, cryo at t = 2 and 5.6): all four pictures are intact,
nan = 0, no seams, strobes or mirrored pointers. RESCUES: none in any file.

```
SHADER: gen-music-box-cylinder
IDENTITY: a pinned brass cylinder turning over a ringing steel comb on crimson velvet.
KEEP VERBATIM: cylinder angle integration, pin layout and crossings, tine cantilever ring and
  pitch, audio plucks and their thresholds, brass / steel / velvet shading, click ripples and
  the tine under a click, held light and mote swirl, tine state texels, all four params.
ADD:
  1. Hand crank (held drag) — a crank arm folds out of the right-hand axle while the pointer is
     held. Dragging down or up turns the cylinder as if the brass were pushed by hand; it coasts
     to a stop after release, plucks tines as it goes (both ways), and bends their pitch while it
     turns fast. Native: a hand-cranked music box; it adds to the integrated angle HEAD has.
  2. Harmonic blur (audio plucks, clicks, cranked pins) — a driven tine shows the fan the eye
     sees: bright turning-point edges and the still node of the second cantilever mode at 0.78 of
     its length, with a warm glint that runs from tip to root. Native: the next mode of the same
     vibrating bar.
  3. Highlight-lit snow dust (treble, crank) — motes that drift through the light bounced off the
     cylinder's specular line flare gold. Native: joins two things HEAD already draws.
  4. Arpeggio sweep (click) — the click's pluck runs outward along the comb tine by tine.
FORBID: new objects on the velvet, screen shake, changing the melody or the tempo mapping.
A PACKING: as HEAD, plus texel (19,0) = (crank speed, last pointer x, y, -(1 + fold) up /
  -(3 + fold) held); tine texel w = 1 + 0.4 x drive (was always 1).
```

```
SHADER: gen-cryo-forge-quenching
IDENTITY: a molten ornament on a chain plunged into a cyan cryo bath, its heat a field that
  quenches inward and leaves frost cracks and steam.
KEEP VERBATIM: heat field and its advection with the metal, quench / reheat rates, temper
  colours, Voronoi crack network and seeding, steam, bath, dip cycle, click shock ring and
  surface wave, held cryo jet, all four params.
ADD:
  1. Leidenfrost vapour jacket (bass, tongs) — where submerged metal is still hot, a silvery
     film with a rippling outer wall stands off its surface, sheds beads upward and slows the
     quench beneath it; it collapses as the metal passes the Leidenfrost point. Native: it is
     what really happens between molten metal and a cryogenic liquid.
  2. Oxide bands (mids, shock) — as the metal cools, an oxide film of growing thickness gives
     iridescent interference bands along the isotherms, so they sweep in behind the quench front.
     Formula: thin-film phase. It is marked SATURATED; it is used here because temper colours
     ARE thin-film interference in iron oxide, HEAD already draws the first order of them, and
     the brief asks for it by name.
  3. Quench tongs (held on the cap or chain) — tongs grip the cap and the pointer dips, lifts or
     swings the ornament; it slips out if yanked and eases back to its cycle on release. Holding
     anywhere else is still HEAD's cryo jet.
  4. Crack burst (click on the metal) — a star of radial cracks runs out from the strike, rides
     the ornament, leaks the light of the hot core, and flares with bass / branches with treble.
FORBID: a second ornament, recolouring the bath, screen-space shockwaves beyond HEAD's ring.
A PACKING: field unchanged; texel (0,0) = (last time, tongs offset x, y, 1 + 0.4 x grip)
  (y, z were 0 and w was 1).
```

```
SHADER: gen-candlelit-hearth-embers
IDENTITY: a brick Christmas hearth whose fire is a small buoyant fluid, with sparks and pine
  needles rising and the room lit by the fire's own heat.
KEEP VERBATIM: fluid step, buoyancy, curl, cooling, smoke, log cracks, sparks and needles,
  click spark shower and heat puff, held gust, measured firelight, mantel, all four params.
ADD:
  1. Coal bed and hearth bounce (bass, bellows, poke) — the charred lumps under the logs glow,
     and their low red light rakes up the brick faces around the opening. Native: the radiant
     part of the fire; HEAD only lights the room from the flames.
  2. Resin pops (audio onsets) — a pocket of sap in a log bursts on a transient: a white flash, a
     spit of curling sparks and a puff of heat into the fluid. Onsets and their start times are
     kept in A so each pop runs its course.
  3. Bellows swirl (held) — the held gust gets the vortex pair a bellows puff really sheds, in
     steady puffs, and the draught brightens the coals. Native: one force term in the solver.
  4. Log poke (click near the logs) — the logs jolt, the coals flare and a slow shower of ember
     flakes lifts off the bed on the draft. HEAD's thrown spark shower stays.
FORBID: replacing the solver, new furniture, full-frame flicker.
A PACKING: field unchanged; texel (0,0) as HEAD, with w = -7 + 0.4 x bellows; texels (1..3,0) = (pop time, strength,
  last level, -7). Field reads step over texels (0..3,0) as HEAD already did for (0,0).
```

```
SHADER: gen-clockwork-nutcracker-orrery
IDENTITY: a raymarched enamel / brass gear train with a starlit escapement wheel and glass
  ornament planets on brass rings over walnut.
KEEP VERBATIM: orrMap and every SDF, gear ratios, escapement tick, flywheel friction, bass kick,
  held torque, orbit and tilt, chime ring in space, materials, dust trail, all four params.
ADD:
  1. Ruby bearings (mids, wind, chime) — the hubs light as jewel bearings: the view ray refracts
     into a faceted ruby (n = 1.77), bounces off its facets and glints when it leaves toward the
     lamp, over ruby's deep-red fluorescence. Native: clock pivots run in rubies.
  2. Engraved vernier rings (treble, wind) — a graduated scale on the drive gear's rim turns
     past a fixed vernier with one more division; the lines gild where the two coincide, so the
     gold sweeps the rim faster than the gear turns. Native: the reading scale of an orrery.
  3. Mainspring wind-up (held) — holding coils a mainspring inside the drive gear; letting go
     unwinds it into the flywheel. Native: stores the torque HEAD already applies.
  4. Chime cascade (click) — the chime runs down the train, round the drive gear's teeth, over
     the mesh to the pinion, then to the escapement wheel.
FORBID: new gears, camera moves, changing ratios or the walnut.
A PACKING: texel (0,0) = (drive angle, angular velocity, previous bass, signed wind)
  (w held the tick fraction, which HEAD wrote and never read); elsewhere unchanged.
```
