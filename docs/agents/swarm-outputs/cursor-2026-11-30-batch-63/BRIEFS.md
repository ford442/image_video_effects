# Idea Cards — cursor/batch-63 (2026-11-30)

Cards written before the WGSL edits. Theme: the creature, the crystal, the glass, the pour — each file already carries earlier ideas. This pass adds two more inside the existing main path. Saved `params` stay byte-exact. No shared spring, shockwave, or palette. No new §12.2 row: every addition is an artifact of the device already in the file.

---

### gen-prismatic-cyber-auroral-manta-swarm

```
SHADER: gen-prismatic-cyber-auroral-manta-swarm
IDENTITY: a school of glass manta rays swimming through an aurora, each disc flapping, countershaded, and trailing light.
KEEP VERBATIM: five-manta orbit and pointer pull, chordwise travelling wave, countershading, gill arches and rakers, centreline wake, barrel roll, cephalic lobes, aurora volume. Params: Scale, Intensity, Speed, Detail.
MECHANISM INTERROGATION:
  tactic 2: the tail is already a whip. A mobulid also carries a small dorsal fin on the midline just ahead of it. The SDF unions body, wing, tail, and lobes, and stops.
  tactic 5: the wake ribbon is a sheet on the centreline. The travelling wave's other product is a vortex rolled up at each swept tip.
ADD:
  1. dorsal fin — a short fin on the local midline, just forward of the tail the SDF already whips
  2. wingtip vortices — a pair of helices at the swept tips, trailing in the same +z the centreline wake uses
FORBID: a new animal, a second school, springs, replacing the aurora volume
A PACKING: ACES display RGBA in A — unchanged
```

### gen-cybernetic-plasma-orchid-nexus

```
SHADER: gen-cybernetic-plasma-orchid-nexus
IDENTITY: a raymarched plasma orchid — polar petals, one labellum, a column with pollinia, a dorsal sepal, nectar in the throat.
KEEP VERBATIM: core sphere/torus, polar petals, lip, column, pollinia and caudicles, dorsal sepal, freckles, callus keels, meniscus, veins, serrated corona. Params: Petal Complexity, Plasma Intensity, Distortion Strength, Bloom Spread.
MECHANISM INTERROGATION:
  tactic 2: an orchid has three sepals. The file builds the dorsal hood and leaves the two lateral ones out.
  tactic 5: the meniscus is the free surface of the nectar. The nectar itself sits in a spur behind the lip. The throat point already exists.
ADD:
  1. lateral sepals — two narrower blades flanking the lip, set behind the ring, paler than the dorsal hood
  2. nectar spur — a tube from just behind the throat, hanging back along the lip axis, filled with the nectar colour the throat already uses
FORBID: a second flower, a new palette, springs, rewiring the lip or the pollinia pull
A PACKING: ACES display RGBA — unchanged; C unread
```

### gen-vitreous-quantum-lotus-singularity

```
SHADER: gen-vitreous-quantum-lotus-singularity
IDENTITY: a glass lotus warped around a glowing singularity, with stamens, dew, and a pitted receptacle.
KEEP VERBATIM: petal fold and chirality twist, singularity with quantum boil, stamens, dew beads, redshift, carpel pits on the golden spiral, TIR piping, photon-sphere arcs. Params: Petal Complexity, Singularity Mass, Refraction Index, Audio Pulse Glow.
MECHANISM INTERROGATION:
  tactic 3: each carpel pit is a dark disc with a lit lip. The seed that sits in a lotus pit is the centre the lip already surrounds, and it is thrown away.
  tactic 5: the piping leak is the bent rim of the glass. That is where a real petal concentrates pigment.
ADD:
  1. carpel seeds — a pale kernel in the centre of each pit the receptacle already cuts
  2. margin anthocyanin — the piping-leak rim goes wine-red, the flat glass faces stay clear
FORBID: a second flower, a new warp, springs, replacing the singularity or the stamens
A PACKING: raw normal/material fields in A — unchanged
```

### gen-brutalist-monument

```
SHADER: gen-brutalist-monument
IDENTITY: a plaza of board-formed concrete towers around a floating brass artifact, in a dusty sky.
KEEP VERBATIM: repeated pillars, floor-reveal slots, board-form, tie holes, drip stains, pour joints, aggregate, step AO, Henyey-Greenstein haze, Rayleigh distance, occupied bays. Params: Sun Angle, Fog Density, Artifact Scale, Structure Complexity.
MECHANISM INTERROGATION:
  tactic 5: the tie hole is a dark dot. The form tie also leaves a rust ring in the concrete around it. The hole's cell is already computed.
  tactic 2: fog is the moisture in this scene. At the base of a pour that moisture wicks up as rising damp, which the ledge stains (from the top) are not.
ADD:
  1. rust halos — a rust ring around each existing tie hole, on the upright faces
  2. rising damp — a darker, cooler band at the base of the concrete, stronger as Fog Density rises, with a tide mark
FORBID: a new building, people, springs, changing the bay lights or the brass artifact
A PACKING: pre-ACES display RGBA in A; ACES on writeTexture — unchanged
```

### gen-prismatic-cyber-chrono-void-tortoise

```
SHADER: gen-prismatic-cyber-chrono-void-tortoise
IDENTITY: one glass tortoise in an abyssal sea — scuted shell, swimming flippers, amber eyes, breath bubbles, a clock hand on the carapace.
KEEP VERBATIM: body, flippers, head, tail, KIFS shell, scute annuli, mottling, sutures, clock sweep, eyes and nictitating lid, bubbles, plankton lanes, flipper wake. Params: Time, Audio Reactivity, Brightness, Evolution Speed.
MECHANISM INTERROGATION:
  tactic 5: the head capsule ends in a bare snout. A tortoise's snout is a keratin beak, ahead of the eyes that already sit on that capsule.
  tactic 2: the shell is a dorsal dome. The belly the dome does not cover is a plastron, with one hinge.
ADD:
  1. keratin beak — a hooked dark plate on the snout tip, flesh only, in front of the eyes
  2. plastron — a pale belly plate on the flesh, split by a transverse hinge and two seams
FORBID: a second animal, a new shell fractal, springs, covering the eyes or the clock hand
A PACKING: ACES display RGBA in A — unchanged
```

### gen-symbiotic-bismuth-crystal-dragon-core

```
SHADER: gen-symbiotic-bismuth-crystal-dragon-core
IDENTITY: a folded bismuth labyrinth grown around a molten-gold artery that beats, valves, and reflects in the metal.
KEEP VERBATIM: fold loop and oxide terraces, lumen, peristaltic bolus, ichor seep, furnace underlight, Schlick rim, semilunar valve, artery reflection. Params: Zoom, Complexity, Breathing Speed, Iridescence Shift.
MECHANISM INTERROGATION:
  tactic 2: the seep wicks gold into the crystal and stops. On the underside of that seam the gold hangs as beads. Gravity is the normal the shade already has.
  tactic 5: the artery is a smooth gold tube with a valve. A dragon's hide is overlapping scales around that same tube.
ADD:
  1. hanging ichor beads — on crystal faces that look down, the existing seam pinches into bright beads, brighter as the bolus passes
  2. scale keels — overlapping rows around the sinew, dark in the overlap, a bright keel on the trailing edge
FORBID: a second creature, a new fold formula, springs, replacing the valve or the mirror
A PACKING: ACES display RGBA — unchanged; C unread
```

### gen-chromodynamic-glass-labyrinth

```
SHADER: gen-chromodynamic-glass-labyrinth
IDENTITY: a lattice of rotating glass cells, each with its own index, dispersing a ray into a coloured interior.
KEEP VERBATIM: cell fold and counter-rotation, Beer-Lambert interior, Cauchy split, Fresnel entry and exit, one-bounce reflection, flux tubes, curvature bevel. Params: Structural Density, Refraction Index, Dispersion, Chromatic Phase.
MECHANISM INTERROGATION:
  tactic 2: the cells already spin against their neighbours. That stress is what puts isochromatic fringes in a glass model. Dispersion already names the wavelength split those fringes need.
  tactic 5: poured glass traps a seed bubble. The interior ray (entry to the green exit) is already in hand; a bubble is a small sphere it can skim.
ADD:
  1. photoelastic fringes — a slow isochromatic across the cell, wavelength set by Dispersion, mixed into the transmitted colour
  2. seed bubble — in the hashed half of the cells, a small inclusion the green interior ray skims, drawn as a bright ring
FORBID: a new lattice, a second bounce, springs, replacing Cauchy or the flux tubes
A PACKING: ACES display RGBA (alpha = glass transmission coverage) — unchanged
```

### gen-aethereal-ferrofluid-chrono-core

```
SHADER: gen-aethereal-ferrofluid-chrono-core
IDENTITY: a black ferrofluid sphere — Rosensweig needles, a twelve-tick clock ring, seam light, a field hand, a strike droplet.
KEEP VERBATIM: sphere, Voronoi needles and tip bulbs, clock ticks, escapement lobe, pinch-off droplet, seam glow, current sheet, softbox. Params: Viscosity, Spike Density, Magnetic Strength, Bioluminescence.
MECHANISM INTERROGATION:
  tactic 2: the Voronoi edge is only a glow. Before the field is strong enough to make needles, that same edge stands up as a labyrinth ridge. The edge distance is already v.y - v.x.
  tactic 5: each tick is metal standing in the fluid. The fluid wets it. The tick mask already falls off across that contact.
ADD:
  1. labyrinth ridges — the Voronoi seams displace the surface up between the needles, scaled by Magnetic Strength
  2. tick meniscus — a dark wetting line, with a thin bright climb, where the tick mask is half on
FORBID: a second magnet, a new clock, springs, replacing the needles or the droplet
A PACKING: ACES display RGBA — unchanged; C unread
```

### gen-ethereal-cyber-aurora-mantis-shrine

```
SHADER: gen-ethereal-cyber-aurora-mantis-shrine
IDENTITY: a chrome mantis hovering over an auroral lotus, a heart pulsing light out through filaments, mist on the ground.
KEEP VERBATIM: thorax, head, folded forelegs, lotus petals, heart, filaments, aurora curtains, chrome reflection, heartbeat ring, dew, hem-lit mist. Params: Mantis Scale, Lotus Complexity, Mist Density, Core Pulse Intensity.
MECHANISM INTERROGATION:
  tactic 5: the foreleg is two capsules. The grasp is the row of spines along the tibia, which the capsules do not have.
  tactic 3: the head is an ellipsoid of chrome and nothing else. A mantis head is a compound eye, with three ocelli on the brow. The head centre is already in the SDF.
ADD:
  1. raptorial spines — four teeth along the tibia the foreleg already folds closed
  2. compound eyes and ocelli — facets on the head ellipsoid, and three bright spots on the brow
FORBID: a second insect, a new shrine, springs, replacing the aurora or the heart
A PACKING: ACES display RGBA — unchanged; C unread
```

### gen-sentient-quantum-chrono-leviathan-moth

```
SHADER: gen-sentient-quantum-chrono-leviathan-moth
IDENTITY: a raymarched moth — armored body, flapping crystalline wings, scales, a proboscis, a nebula showing through the membrane.
KEEP VERBATIM: body capsule and armor grooves, proboscis, wing box, lamellae, imbricated scales, Beer-Lambert transmission, antenna arcs, feather wake, Marey ghosts. Params: Wing Span, Plasma Intensity, Chrono Distortion, Nebular Density.
MECHANISM INTERROGATION:
  tactic 5: the scales cover the membrane evenly. A moth wing carries an eyespot in that same scale field, one per wing.
  tactic 2: the wing box ends in a hard edge. The real margin is a fringe of hair-scales. The box extents are already the boundary.
ADD:
  1. eyespot — a dark target with a gold ring, set outboard in the wing-local frame the scales already use
  2. marginal fringe — a hair comb on the outer edge of that same wing box
FORBID: a second moth, a new wing shape, springs, replacing the lamellae or the transmission
A PACKING: ACES display RGBA — unchanged
```
