# Idea Cards — cursor/batch-60 (grok, 2026-11-28)

Cards written before the WGSL edits. Generative plasma, flora, and ouroboros fields. Every file already carries earlier ideas; this pass adds two more inside the existing main path. Saved `params` stay byte-exact. No shared spring, shockwave, or IQ palette. No §12.2 row is reused across the batch (none of these ideas take a new row; they extend a quantity the file already computes). `gen-kimi-nebula` lives in `public/shaders/gen_kimi_nebula.wgsl`.

---

### gen-prismatic-cyber-auroral-manta-swarm

```
SHADER: gen-prismatic-cyber-auroral-manta-swarm
IDENTITY: a school of raymarched manta discs swimming through an aurora volume.
KEEP VERBATIM: sdf_manta body/wing/tail, chordwise travelling wave, countershading, gill arches, wake ribbons, barrel-roll, aurora dapple, Scale/Intensity/Speed/Detail
MECHANISM INTERROGATION:
  tactic 2: a feeding manta unfurls cephalic lobes in front of the mouth. The disc is a closed wing with gill channels and no mouth.
  tactic 3: mantaGillArches is one sine across the belly. The filter plates between those arches are thrown away.
ADD:
  1. cephalic lobes — two curls ahead of the mouth (local −z) that open with the audio the flap already uses
  2. gill rakers — a fine transverse comb multiplied onto the existing arch mask
FORBID: a second species, springs, a new aurora formula
A PACKING: ACES display RGBA in A (unchanged)
```

### gen-cybernetic-plasma-orchid-nexus

```
SHADER: gen-cybernetic-plasma-orchid-nexus
IDENTITY: a raymarched plasma orchid — core, petal ring, labellum, column, pollinia.
KEEP VERBATIM: petal polar repeat, labellum, column, pollinia pull, nectar freckles, serrated corona, anther whiskers, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a labellum has callus keels the pollinator walks, not only freckles.
  tactic 3: the nectar well is a glow integral. The free surface of that well is a meniscus and is discarded.
ADD:
  1. callus keels — longitudinal ridges on the lip, between the freckle rows, running into the throat
  2. nectar meniscus — a tight specular disc at the throat, breathing with the mids that already feed the nectar
FORBID: a second flower, springs, replacing the petal SDF
A PACKING: ACES display RGBA (unchanged). C is not read.
```

### gen-ethereal-cyber-aurora-mantis-shrine

```
SHADER: gen-ethereal-cyber-aurora-mantis-shrine
IDENTITY: a chrome mantis over a lotus, heart-pulse filaments, aurora curtains, ground mist.
KEEP VERBATIM: mantis/lotus/heart/mist materials, aurora curtains, chrome environment, heartbeat ring, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a lotus in mist holds dew. The petal is a smooth plasma colour.
  tactic 5: the ground mist is a flat blue. The curtain hem above it is the light a shrine mist would scatter.
ADD:
  1. dew beads — hashed droplets on the lotus material, catching the specular the petal already computes
  2. hem-lit mist — the mist term picks up auroraSky at the curtain hem along the view azimuth
FORBID: a new creature, springs, a second sky model
A PACKING: ACES display RGBA (unchanged). C is not read.
```

### gen-sentient-quantum-chrono-leviathan-moth

```
SHADER: gen-sentient-quantum-chrono-leviathan-moth
IDENTITY: a leviathan-bodied moth with crystalline wings in a nebula, chrono lamellae, Marey ghosts.
KEEP VERBATIM: body capsule, armor grooves, wing box, lamellae, antenna arcs, Beer–Lambert membrane, Marey ghosts, wake vortices, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a moth wing is shingled scales. The lamellae are smooth chrono strata.
  tactic 5: the snout has electroreceptor arcs and no proboscis. The body axis already points forward in moth frame.
ADD:
  1. imbricated scales — chordwise shingle rows on the wing, dark trailing edge over the existing lamellae
  2. proboscis — a thin ribbed tube ahead of the snout in the moth frame, unioned into the body
FORBID: eyespots (the other moth owns those), springs, a new wing SDF
A PACKING: ACES display RGBA (unchanged)
```

### gen-sentient-aether-plasma-nebula-moth

```
SHADER: gen-sentient-aether-plasma-nebula-moth
IDENTITY: a flapping saturniid in a plasma storm, veined wings, eyespots, cilia fringe.
KEEP VERBATIM: body ellipsoid, antenna cones, wing ellipsoid, venation, eyespots, cilia, flap-reversal wake, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: those antennae are bare cones. A saturniid antenna is a comb.
  tactic 4: the veins glow evenly. Hemolymph is a pulse travelling the span the vein function already measures.
ADD:
  1. pectinate rami — tooth brightness along the existing antenna shaft, in that shaft's frame
  2. hemolymph bead — one bright packet running thorax-to-margin on the existing vein mask
FORBID: a second eyespot system, springs, replacing the wing SDF
A PACKING: ACES display RGBA (unchanged)
```

### gen-alien-flora-ecosystem

```
SHADER: gen-alien-flora-ecosystem
IDENTITY: a raymarched alien canopy — caps, stems, primordia, toxin soil, audio seasons.
KEEP VERBATIM: terrain, stem/cap/primordia SDFs, species tint, hygrophanous front, allelopathy ring, ecosystem state, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a wet cap margins beads (guttation). The drying front already separates wet margin from dry centre and only recolors it.
  tactic 5: the soil is a tint. Mycelium runs from the stem across the cell the toxin ring already measures.
ADD:
  1. guttation — droplets on the wet side of the existing drying front, at the cap margin
  2. mycorrhizal spokes — threads from the stem base across the cell, brighter with resourceLevel
FORBID: a new species SDF, springs, a second water-column formula
A PACKING: pre-ACES display RGBA in A; ACES on writeTexture (unchanged)
```

### gen-kimi-nebula

```
SHADER: gen-kimi-nebula
IDENTITY: a 2D nebula with a mouse O-star, Stromgren stratification, dust lanes, EGGs, Airy stars.
KEEP VERBATIM: fbm gas, Stromgren [OIII]/H-alpha/[SII], dust extinction and bright rims, PDR, EGGs, blackbody + Airy stars, Intensity/Speed/Scale/Detail
MECHANISM INTERROGATION:
  tactic 2: the same dust that reddens by extinction scatters blue on the star-facing face. Only the warm photoevaporated rim is drawn.
  tactic 5: the star already drives a wind. A wind in a nebula stands a bow ahead of the ionization front.
ADD:
  1. dust-scattered continuum — blue light on star-facing dust outside the ionized volume
  2. bow shock — a thin arc stood off from the O-star, radius following the Stromgren radius already computed
FORBID: a new star renderer, springs, replacing the ionization palette
A PACKING: ACES display RGBA in A (unchanged)
```

### gen-stellar-plasma-ouroboros

```
SHADER: gen-stellar-plasma-ouroboros
IDENTITY: a coiled tube of hex glass scales around a plasma river, bolus, seams, corona.
KEEP VERBATIM: cylinder shell, hex plates, bolus hinge, seam light, sputter, magnetotail, Fresnel glass, corona, the four slider roles
MECHANISM INTERROGATION:
  tactic 5: a scale has circuli. The hex plate is one glass colour plus a seam.
  tactic 7: the magnetotail streamer travels one way. An Alfvén wave on that tail also runs back along the same ribbon.
ADD:
  1. scale circuli — concentric growth rings on the plate, in the hex's own q frame
  2. counter-propagating Alfvén ripple — a second phase on the existing tail mask, opposite the streamer
FORBID: a closed-loop rewrite of the coil, springs, a new glass formula
A PACKING: ACES display RGBA (unchanged)
```

### chromatic-phase-inversion

```
SHADER: chromatic-phase-inversion
IDENTITY: a photographic solarizer — per-channel phase inversion, Sabattier Mackie lines, depth-sweep front, ghosts.
KEEP VERBATIM: per-channel phase, solarFold, Mackie lines, pointer lock, depth parallax ghosts, depth-sweep front, phase isolines, the four slider roles
MECHANISM INTERROGATION:
  tactic 6: A already stores (phR, phG, phB, lock) and nothing reads it. A print's latent image is last frame's phase.
  tactic 5: a fully reversed Sabattier print goes warm (print-out silver). Reversal here stays the source hue.
ADD:
  1. latent image — exact C of last frame's phase, chased by this frame's oscillators; a held lock stays immediate
  2. print-out warmth — reversed regions shift toward warm silver, amount = mean channel phase
FORBID: a new grade, springs, an IQ palette
A PACKING: A is (phR, phG, phB, lockW), now read back. writeTexture stays ACES display RGBA.
```

### gen-photonic-crystal-brain

```
SHADER: gen-photonic-crystal-brain
IDENTITY: a raymarched photonic-crystal lattice with Bragg colour, axon packets, myelin, opal grains.
KEEP VERBATIM: lattice SDF, Bragg colour, saltatory packets, myelin bands, opal grains, cavities, avalanches, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: an axon the packet just left is refractory. The spike function returns only the packet.
  tactic 3: Bragg already computes a peak wavelength and then throws the band-edge condition away.
ADD:
  1. refractory wake — the rod behind the packet darkens; the packet gaussian stays a real square (the old pow went non-finite on half the rod)
  2. slow light — structural colour piles up where that peak sits on the red or violet edge of the stop-band
FORBID: a new organ SDF, springs, replacing the Bragg formula
A PACKING: ACES display RGBA in A (unchanged). C is not read.
```
