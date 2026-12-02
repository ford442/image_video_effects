# Idea cards — cursor/batch-64 (2026-11-30)

Cards written before the WGSL edits. These ten are a second pass ("remaining redos"): each file already carries its earlier ideas. This pass adds two more inside the existing main path. Saved `params` stay byte-exact. No shared spring, shockwave, or palette.

The only new §12.2 row is the orbit trap on `spec-quaternion-julia` (distance to the real axis, inside the quaternion loop that file already runs). `infinite-zoom` already had an orbit trap from 2026-11-29; this pass does not add another trap there. No other file takes a §12.2 row.

## gen-cyber-organic-void-mycelium-pulsar

```
SHADER: gen-cyber-organic-void-mycelium-pulsar
IDENTITY: a dark lattice of mycelial tubes and pulsing nodes, with dipole beams and a cell-by-cell electrical wave.
KEEP VERBATIM: domain-repeated axis tubes, anastomosis bridges, root-fan branches, node spheres, spore beads, action-potential wave, dipole beams, Fresnel obsidian, Rayleigh fog. Params: Density, Spore Glow, Twist, Fog.
MECHANISM INTERROGATION:
  tactic 2: a real hypha is partitioned by septal cross-walls, and a pulsing node sheds spores that fall.
  tactic 3: the shade already rebuilds the cell-local q; the twist in map() is the same rotation.
  tactic 6: C is not read. No new history.
ADD:
  1. Septal plates — a dark cross-wall with an open pore along each hypha, on the twisted cell-local frame the tubes already use.
  2. Spore-fall columns — a short dust trail under each node, scaled by Spore Glow.
FORBID: a new organism, IQ palette, springs, shockwaves.
A PACKING: ACES display RGBA (unchanged).
```

## gen-magnetic-storm

```
SHADER: gen-magnetic-storm
IDENTITY: a dipole magnetosphere — field lines, auroral oval, chorus, plasmapause, reconnection flares, radiation belt, bow shock, substorm.
KEEP VERBATIM: curl field lines, Alfvén kinks, oval green edge and red crown, whistler chorus, plasmapause, X-point flares, drift belt, Shue magnetopause, substorm surge. Params: Field Scale, Flow Speed, Line Density, Storm Power.
MECHANISM INTERROGATION:
  tactic 2: the oval's edges carry field-aligned Birkeland currents, and a storm also lights a steady subauroral red arc equatorward of the oval.
  tactic 3: radial (distance from the oval) and the pause/oval radii are already computed.
  tactic 6: C is not read.
ADD:
  1. Birkeland curtains — thin field-aligned sheets on the poleward and equatorward edges of the oval, brighter on the night side. Storm Power scales them.
  2. SAR arc — a thin, unrayed 630 nm arc between the oval and the plasmapause. It does not follow the oval's fold. Storm Power scales it.
FORBID: a new palette, springs, a second oval.
A PACKING: ACES display RGBA (unchanged).
```

## crystal-illuminator

```
SHADER: crystal-illuminator
IDENTITY: a field of glass facets refracting the photo, with Snell bend, Cauchy fire, TIR, a pavilion star, arris glints, and a per-facet click flash.
KEEP VERBATIM: Voronoi facets, Snell offset, Cauchy R/G/B, TIR mix, pavilion mains, arris bevel, click-at-site flash. Params: Crystal Size, Refractive Index, Light Intensity, Crystal Purity.
MECHANISM INTERROGATION:
  tactic 2: pavilion mains meet at a culet, and a real stone of lower purity shows rutile needles.
  tactic 3: pav_r and cell_purity are already computed and were only gating other terms.
  tactic 6: C is not read.
ADD:
  1. Culet — a small dark pin, with a bright rim, where the pavilion mains already meet.
  2. Rutile silk — parallel needles that catch the lamp, denser as Crystal Purity falls. The slider keeps its role.
FORBID: a second gem, screen-wide rings, a new IOR model.
A PACKING: ACES display RGBA (C unread, unchanged).
```

## gen-chrono-kinetic-fractal-engine

```
SHADER: gen-chrono-kinetic-fractal-engine
IDENTITY: stacked toothed gears (tori and octahedra) with an escapement, torsion shafts, a governor, oil at the neck, and ruby pivots.
KEEP VERBATIM: fold loop, teeth, backlash, pallet contact, oil bead, ruby tips, shafts, governor spokes, amber haze, dilation ring. Params: Complexity, Warp Strength, Iridescence, Kinetic Speed.
MECHANISM INTERROGATION:
  tactic 2: a jewel pivot sits in a metal cup, and a watch gear carries a hairspring.
  tactic 3: the octahedron tip distance is already computed for the ruby.
  tactic 6: C is not read. The new masks are captured the same way oil and jewels are, before the normal taps.
ADD:
  1. Jewel setting — a dark cup just outside each ruby.
  2. Hairspring — an Archimedean coil in the gear-local plane, more turns as Kinetic Speed rises.
FORBID: a new machine, a replacement palette, a new solver.
A PACKING: ACES display RGBA (unchanged).
```

## spec-quaternion-julia

```
SHADER: spec-quaternion-julia
IDENTITY: a raymarched quaternion Julia set, the 3-D slice drifting in w, with DE shadow, crevice AO, equipotential shells, and orbit-trap colour.
KEEP VERBATIM: quaternionMul, the DE formula, w0 slice, cone shadow, five-tap AO, equipotential shells, IQ trap colour. Params: Fractal Zoom, Morph Speed, Color Cycles, Detail Level.
MECHANISM INTERROGATION:
  tactic 1: the iteration already tracks min |q|; distance to the real axis is the next trap in the same loop.
  tactic 2: a 4-D set has thickness, so the neighbouring w slice leaks where this slice misses.
  tactic 3: the miss path already evaluates the count at the ray's perigee.
  tactic 6: A stays raw HDR colour. C is not read.
ADD:
  1. Real-axis orbit trap (§12.2E) — veins where the orbit passed near the real axis, inside the existing DE loop. One extra DE at the hit.
  2. Neighbouring-slice ghost — on a miss, one DE at the perigee with w0 shifted, a faint second body. Same estimator, same Detail count.
FORBID: a different fractal, a new palette, springs.
A PACKING: raw HDR colour in A, ACES on writeTexture (unchanged).
```

## gen-celestial-nanite-swarm-nebula

```
SHADER: gen-celestial-nanite-swarm-nebula
IDENTITY: a volumetric swarm of nanites in nebular dust, docking to a lattice, blinking in Kuramoto waves, with a wind bow around the cursor.
KEEP VERBATIM: F1/F2 Voronoi, lattice docking, Kuramoto blink, shepherd lanes, quorum amber, Beer-Lambert dust, beacon HG, flash relay, wind bow and lee, corona. Params: Swarm Density, Constellation Link, Wind Speed, Geometric Order.
MECHANISM INTERROGATION:
  tactic 2: a docking nanite welds where it touches its neighbour, and a moving nanite leaves a wake opposite its drift.
  tactic 3: dust and core are already returned; the flow direction is the advection the Voronoi already uses.
  tactic 6: C is not read.
ADD:
  1. Docking weld — a warm bead where a face sheet meets a nanite core, scaled by Geometric Order (no docking, no weld).
  2. Ion wake — a short streak behind each nanite, opposite the existing flow, scaled by Wind Speed.
FORBID: a new creature, a spring, a second nebula.
A PACKING: ACES display RGBA (C unread, unchanged).
```

## multi-fractal-compositor

```
SHADER: multi-fractal-compositor
IDENTITY: five staggered zoom octaves of the photo, each with a Droste frame, a twist, dispersion, and a ring window.
KEEP VERBATIM: five octaves, exp2 zoom, sin² windows, R/B dispersion, Droste twist, annulus weights, fold crease, depth parallax, domain-warp noise. Params: Zoom Level, Iteration Count, Domain Warp, Fractal Blend.
MECHANISM INTERROGATION:
  tactic 2: a printed Droste copy is never registered to the plate, and ink soaks past the printed edge.
  tactic 3: each octave already has a frame rectangle (boxEdge) and a sample colour.
  tactic 6: C is not read. A stays the display colour.
ADD:
  1. Plate misregistration — each octave's picture slips a fixed hair off its own frame. The frame stays put.
  2. Ink bleed — just outside that frame, a little of the octave's colour soaks outward.
FORBID: a new fractal, a spring, a shared palette.
A PACKING: ACES display RGBA (C unread, unchanged).
```

## crystal-mosaic

```
SHADER: crystal-mosaic
IDENTITY: a hand-set field of glass tesserae over the photo, with lead came, chamfered edges, gold smalti, and andamento cuts.
KEEP VERBATIM: rhombus tiles, chamfer refraction, cursor lamp, tilt and gold flash, facet crease, lead came, andamento joint. Params: Tile Density, Rotation Amount, Chromatic Edge, Mouse Influence.
MECHANISM INTERROGATION:
  tactic 2: glass tesserae trap seed bubbles, and mortar squeezes up beside the came.
  tactic 3: borderDist and the per-tile hashes already exist.
  tactic 6: C is not read.
ADD:
  1. Seed bubble — one off-centre bubble per tessera, with a catchlight on the lamp side.
  2. Mortar lip — a light grout ridge just inside the came.
FORBID: a gem-cut crown, springs, a new tile shape.
A PACKING: ACES display RGBA (unchanged).
```

## infinite-zoom

```
SHADER: infinite-zoom
IDENTITY: the photo pulled through an iterated Möbius zoom, with a log-polar wrap, a hex etch, an orbit-trap vein, and a branch cut.
KEEP VERBATIM: Möbius iteration (the pointer owns c), hyperbolic step, log-polar wrap, hex etch, pole chromatic split, aerial haze, orbit trap, angular branch cut. Params: Zoom Speed, Distortion, Rotation, Max Iterations.
MECHANISM INTERROGATION:
  tactic 2: a Möbius map has an isometric circle |cz+d| = 1, and the log annulus has a circular seam as well as the angular cut already drawn.
  tactic 3: c, d, z0, and wrappedR are already computed.
  tactic 6: C is not read.
ADD:
  1. Isometric circle — a thin ring where |c·z0+d| = 1. Distortion moves it, because Distortion already builds b and c.
  2. Annulus seam — a cool hairline at the circular boundary of the log-polar tile (wrapped radius 1 and 4).
FORBID: a second orbit trap, a Droste frame copied from the compositor, springs.
A PACKING: ACES display RGBA (unchanged).
```

## crystal-refraction

```
SHADER: crystal-refraction
IDENTITY: one brilliant-cut stone over the photo — table, crown facets, pavilion arrows, fire, a frosted girdle, and a click strike.
KEEP VERBATIM: round stone, octagonal table, kite / star / upper-girdle slopes, fire with spill, click strike, pavilion arrows, frosted girdle, thickness absorption. Params: Facet Count, IOR / Dispersion, Refraction Strength, Crystal Thickness.
MECHANISM INTERROGATION:
  tactic 2: the face-up companion of the arrows is the heart pattern, and the pavilion tip shows through the table as a culet.
  tactic 3: along / perp and the table octagon are already computed. The click strike already fills the arrows; it fills the hearts the same way.
  tactic 6: C is not read.
ADD:
  1. Hearts — one dark heart per main facet, beside the arrow shaft, filled in by the same click strike.
  2. Culet — a small dark octagon in the middle of the table, with a bright edge. Crystal Thickness deepens it.
FORBID: a second stone, screen-wide rings, a new fire model.
A PACKING: ACES display RGBA (unchanged).
```
