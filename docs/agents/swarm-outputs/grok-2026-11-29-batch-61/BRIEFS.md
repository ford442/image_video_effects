# Idea Cards — cursor/batch-61 (grok, 2026-11-29)

Cards written before the WGSL edits. Theme: nanite nebula, infinite zoom, fractal compositor, voronoi. Every file already carries earlier ideas; this pass adds two more inside the existing main path. Saved `params` stay byte-exact. No shared spring, shockwave, or palette. The only new §12.2 row is the orbit trap on `infinite-zoom`.

---

### gen-celestial-nanite-swarm-nebula

```
SHADER: gen-celestial-nanite-swarm-nebula
IDENTITY: a raymarched Voronoi nanite swarm — glowing cells, constellation links, lattice docking — hanging in a nebula around the cursor.
KEEP VERBATIM: F1/F2 Voronoi, lattice-edge docking, Kuramoto blink, shepherd lanes, quorum amber, Beer-Lambert face dust, HG beacon, flash relay. Params: Swarm Density, Constellation Link, Wind Speed, Geometric Order.
MECHANISM INTERROGATION:
  tactic 2: the cursor is already an attractor in a wind. An obstacle in a wind grows a bow on the windward face and a cleared lee.
  tactic 3: F1 is collapsed into a core fill. The shell at a fixed F1 (the nanite's own corona) is discarded.
ADD:
  1. wind bow and lee — density piles upstream of the cursor clump and thins downstream; Wind Speed scales both
  2. nanite corona — a thin shell at F1 = 0.12, brighter when that nanite's Kuramoto blink is up; Swarm Density scales its brightness
FORBID: a second swarm, springs, a new palette, replacing the march
A PACKING: ACES display RGBA (C not read) — unchanged
```

### infinite-zoom

```
SHADER: infinite-zoom
IDENTITY: the photo pulled through an iterated Möbius zoom, wrapped in log-polar so the zoom never snaps.
KEEP VERBATIM: Möbius coefficients (mouse owns c), hyperbolic step, log-polar seam, hex lattice etch, pole-proximity R/B split, aerial haze by wrap level. Params: Zoom Speed, Distortion, Rotation, Max Iterations.
MECHANISM INTERROGATION:
  tactic 3: the iteration throws away how close z passed to 0. That minimum is the orbit trap.
  tactic 5: complex log has a branch cut on the negative-real axis. The wrap hides it. A photographic tear belongs on that cut.
ADD:
  1. Möbius orbit trap (§12.2E) — a dark filament where the orbit passed near 0; Max Iterations lengthens the orbit that can fall in
  2. log branch cut — a cool tear along arg = ±π of the wrapped z, with a warm lip on one side
FORBID: a different transform, springs, replacing the photo with a fractal colouring
A PACKING: ACES display RGBA — unchanged
```

### multi-fractal-compositor

```
SHADER: multi-fractal-compositor
IDENTITY: a five-octave zoom tunnel of the input photo (not a Mandelbrot blend), staggered in phase, rolled Droste-style, windowed as annuli.
KEEP VERBATIM: five layers, staggered phase, exp2 zoom, sin² windows, R/B zoom dispersion, Droste twist, annulus weights, domain-warp noise, fog from Fractal Blend. Params: Zoom Level, Iteration Count, Domain Warp, Fractal Blend.
MECHANISM INTERROGATION:
  tactic 2: each octave is a printed copy. A print has an edge where the sheet folds, and a copy at a different scale parallaxes with depth.
  tactic 3: sampleDepth is fetched per layer and only weights the composite. It never moves the sample.
ADD:
  1. Droste fold crease — the frame of this octave, a rectangle of half-width 0.5/zoom around the zoom centre (the preimage of the copy's border; the integer edge itself falls off-screen once zoom > 1)
  2. octave parallax — the layer's own depth shifts its sample along the zoom, so nearer depth in a deep octave slides farther
FORBID: turning it into a fractal colouring, springs, a shared IQ palette
A PACKING: ACES display RGBA written to A (C not read). Previously A was unwritten; the picture path is unchanged by the store.
```

### neural-raymarcher

```
SHADER: neural-raymarcher
IDENTITY: a five-shell zoom march of the photo read as neural tissue — action-potential fronts, a portal onto the marched colour, depth-crease occlusion, fog lit by the march.
KEEP VERBATIM: five-layer march, mids vortex, bass chroma split, rim from the local depth gradient, action-potential spike, firing-shell portal, 3-tap depth AO, marched in-scatter. Params: Network Depth and Activation Visualization stay the two layer speeds, Glow Intensity stays the glow, Camera Rotation stays the fog density the main path already uses.
MECHANISM INTERROGATION:
  tactic 2: a real spike is followed by a refractory dip, and it jumps myelin node to node instead of burning evenly.
  tactic 3: firePhase is a continuous front. The shell index floor(depth*6) is computed only as the phase carrier and then discarded.
ADD:
  1. refractory trough — just behind the spike the shell darkens, gated by the same membrane mask
  2. saltatory hop — even depth shells fire fully, odd shells keep a dim axon, so the front jumps
FORBID: a new network, springs, replacing the march with an SDF neuron
A PACKING: ACES display RGBA written to A (C not read). Previously A was unwritten.
```

### hybrid-spectral-decomposed

```
SHADER: hybrid-spectral-decomposed
IDENTITY: a 4-band difference-of-Gaussians split of the photo, each band pixel-sorted on its own axis, then recomposed with an audio EQ.
KEEP VERBATIM: 8×3 Gaussian taps, DoG packing in A (low, midLow, midHigh, high), sortBand runs, four sort axes, palette tints, hue shift, audio gains. Params: Sort Sensitivity, Spectral Bands, Spectral Displacement, Hue Shift.
MECHANISM INTERROGATION:
  tactic 1: the four Gaussians overlap. Where two adjacent bands carry the same energy, a real crossover muddies chroma. That overlap is thrown away.
  tactic 3: sortBand walks a run and returns the body. The pixel just past the run — the comet head's trail — is discarded.
ADD:
  1. crossover mud — where |midLow| and |midHigh| are similar and both present, the recomposed colour desaturates
  2. sort comet — one sample past the run is mixed back along the sort direction, fading with run length
FORBID: a second sort, springs, writing display colour into A (A stays the signed bands)
A PACKING: A = signed DoG band lumas — unchanged. ACES on writeTexture only.
```

### gen-chrono-kinetic-fractal-engine

```
SHADER: gen-chrono-kinetic-fractal-engine
IDENTITY: stacked temporal gears — toothed tori blended with octahedra — with backlash, an escapement, torsion shafts, governor spokes, amber haze, and a dilation ring at the cursor.
KEEP VERBATIM: gear loop, teeth, pallet contact, backlash, 4D fold, torsion filaments, governor spokes, amber haze, dilation ring. Params: Complexity, Warp Strength, Iridescence, Kinetic Speed.
MECHANISM INTERROGATION:
  tactic 3: each layer already has t_d and o_d and throws away their difference. The smin neck is where oil sits.
  tactic 5: a gear train's pivots are jeweled. The octahedron vertices are those pivots and are coloured with the rest of the metal.
ADD:
  1. gear oil — a dark green bead where the torus and octahedron distances match, only on the surface
  2. jewel pivots — ruby points on the octahedron vertices
FORBID: a new mechanism, springs, replacing the gear SDF
A PACKING: ACES display RGBA — unchanged
```

### voronoi-dynamics

```
SHADER: voronoi-dynamics
IDENTITY: soap-bubble Voronoi cells whose sites drift, with the pointer as a bubble that inflates and pulls neighbours in.
KEEP VERBATIM: centroid search, mouse cell, ripple sites, F2−F1 edge, repulsion inflation, attraction merge, Plateau triple point, border-oriented hue. Params: Bubble Count, Repulsion, Attraction, Edge Width.
MECHANISM INTERROGATION:
  tactic 2: a smaller soap bubble has higher curvature, so its specular is tighter. Site spacing is already known and unused for the highlight.
  tactic 5: a draining soap film goes black just inside the border. The border is coloured; the thin band inside it is not.
ADD:
  1. Young-Laplace specular — highlight tightness scales with the inverse of the nearest-site spacing
  2. Newton black film — a dark band just inside the border; Edge Width still sets how wide that border is
FORBID: a new cell metric, springs, rainbow thin-film on top of the existing border hue, writing colour into A
A PACKING: raw sim (centroidPos, nearestDist, nearestIdx) — unchanged. ACES on writeTexture only.
```

### gen-quantum-mycelium

```
SHADER: gen-quantum-mycelium
IDENTITY: a raymarched hyphal net — septa, clamp hooks, fusion bridges, streaming granules, a melanized wound where the cursor cuts.
KEEP VERBATIM: folded cylinders, septa from Edge Softness, clamp capsules, fusion bridges, granule flow, wound rim, compartment pulse, spore fog. Params: Network Density, Growth Chaos, Pulse Speed, Edge Softness.
MECHANISM INTERROGATION:
  tactic 2: a hypha grows at a tip. The bridge ends at the cell face with no apical cluster. A cord also has a sheath the ray only counts once it has already hit.
  tactic 6: the march already accumulates a spore haze from positive distance. The same near-miss is the sheath.
ADD:
  1. apical vesicles — a small cluster of spheres at the bridge tip, fused into the wall, glowing with the flesh
  2. hyphal sheath — near-miss steps (small positive distance) add a tan rind along the ray
FORBID: a fruiting body, springs, replacing the cylinder fold
A PACKING: ACES display RGBA (C unused) — unchanged
```

### gen-prismatic-quantum-glass-chrysalis-engine

```
SHADER: gen-prismatic-quantum-glass-chrysalis-engine
IDENTITY: a glass chrysalis — octahedron cut by a hex prism and Voronoi cracks — with chamber ribs, interior caustics, a helical fissure, and an aurora behind it.
KEEP VERBATIM: shell SDF, chamber ribs, refraction along IOR, plasma core, thin-film from Fresnel, TIR caustics, helical fissure, crack sparks, dichroic aurora. Params: Refraction Index, Plasma Intensity, Core Rotation Speed, Chromatic Dispersion.
MECHANISM INTERROGATION:
  tactic 2: a real chrysalis is opaque on the ribs and translucent in the panels between them. The glass is one Fresnel everywhere.
  tactic 5: stressed glass shows photoelastic colour along cracks, separate from the thin-film that already follows Fresnel.
ADD:
  1. inter-rib windows — between ribs the glass thins and the interior plasma shows through; ribs stay
  2. photoelastic cracks — a hue that follows the surface-crack tangent and Fresnel, scaled by Chromatic Dispersion
FORBID: a second shell, springs, replacing the thin-film
A PACKING: ACES display RGBA — unchanged
```

### audio-voronoi-gabor

```
SHADER: audio-voronoi-gabor
IDENTITY: Voronoi plates of the photo, slid rigidly by the Gabor orientation measured at each cell's seed, with membranes lit by that grain.
KEEP VERBATIM: shared-tap Gabor bank, audio wander, seed-angle rigid displacement, F2−F1 ridge lighting, per-cell hash tint. Params: Cell Count, Audio Reactivity, Displacement Strength, Texture Influence.
MECHANISM INTERROGATION:
  tactic 2: a rigid plate that tears only at its membrane should fringe colour at that tear. The ridge is lit but not split.
  tactic 7: the pixel's Gabor angle and the plate's seed angle are both computed. Where they disagree the grain is sheared across the plate and nothing shows it.
ADD:
  1. membrane tear fringe — R and B sample a few pixels apart along the wall normal, only where the ridge is high; Displacement Strength widens the split
  2. orientation shear — where the local Gabor angle disagrees with the seed angle, a fine hatch across the plate darkens; Texture Influence gates it
FORBID: a second Voronoi, springs, per-pixel displacement (that would undo the rigid plate)
A PACKING: ACES display RGBA — unchanged. C is not read.
```
