# Idea Cards — cursor/batch-59 (grok, 2026-11-28)

Cards written before the WGSL edits. Densest cosmic and generative fields. Every file writes `dataTextureA` and none of them `textureLoad` `dataTextureC` (geometric pulse samples C through the filtering sampler). Eight have no `fn aces`. Flora symphony and the astro-axolotl name their sliders only under `x-meta`.

No shared spring, shockwave, or IQ palette. A §12.2 row is new on at most one file. Saved `params` stay byte-exact. The two `x-meta`-only definitions gain a top-level `params` array copied from that block.

---

### stella-orbit

```
SHADER: stella-orbit
IDENTITY: a raymarched stella-octangula lattice with colored orbit-line beads.
KEEP VERBATIM: stella / stellas / rabbit / structure SDFs; orbit() and cLine beads; orbit speed, star scale, glow, rotation; bass/mids on glow and bead speed; post-gamma display in A
MECHANISM INTERROGATION:
  tactic 2: a star occults its own orbit. The line test is a hard z > de.y cut.
  tactic 6: A already stores the display and C is never read, so a bright bead has no afterimage.
ADD:
  1. limb occultation — the orbit fades through a soft band at the stella limb instead of popping off
  2. phosphor bead trail — exact C, kept only where last frame's alpha was a line (not the metal, not the void)
FORBID: springs, a new fractal, IQ palette
A PACKING: ACES then the existing breathing gamma, display RGBA. Alpha stays surface/line coverage.
```

### gen-chronos-biomechanical-void-leviathan

```
SHADER: gen-chronos-biomechanical-void-leviathan
IDENTITY: a ribbed obsidian leviathan with fluttering pectoral fins, swimming through a nebula and shedding an auroral wake.
KEEP VERBATIM: capsule body, head, ribs, fin flutter, KIFS wake, helices, curvature wear, step AO, ampullae, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a pectoral fin has rays, not a smooth capsule.
  tactic 6: the wake glow is only where the helix is this frame. Shed light should stay in the water the body just left.
ADD:
  1. fin rays — a sine comb on the existing pectoral capsule
  2. shed starlight — exact C, misses keep a decaying copy of last frame so the wake stays behind the body
FORBID: a second creature, springs, replacing the SDF
A PACKING: ACES display RGBA. C is that display.
```

### gen-luminescent-aether-plasma-astro-axolotl

```
SHADER: gen-luminescent-aether-plasma-astro-axolotl
IDENTITY: a raymarched axolotl with fractal gills drifting in a nebula and a caustic sea.
KEEP VERBATIM: body / eye / gill materials, regen front, capillary pulse, iridophores, thin film, neuromasts, Fresnel cornea, the four slider roles
MECHANISM INTERROGATION:
  tactic 2: a regeneration wave leaves a scar in the generation it has already passed.
  tactic 6: the nebula is rebuilt every frame. Current Warp is a flow and should carry last frame's aether.
ADD:
  1. regeneration scar — generations the front has passed keep a faint magenta
  2. current memory — on misses, exact C sampled upstream of Current Warp
FORBID: a different animal, springs
A PACKING: ACES display RGBA (unchanged). C is that display.
```

### gen-quantum-coral-reef

```
SHADER: gen-quantum-coral-reef
IDENTITY: a raymarched brain-coral colony in a blue water column.
KEEP VERBATIM: KIFS orbit-trap ridges, curvature crowns, Beer-Lambert water, scale / complexity / speed / audio influence
MECHANISM INTERROGATION:
  tactic 2: crevices silt up. The curvature term already separates crowns from grooves and only lights them.
  tactic 6: bioluminescence in the water should linger one moment after the colony moves.
ADD:
  1. crevice silt — the existing concave mask darkens toward brown
  2. plankton afterglow — exact C, open water keeps a decaying copy of last frame's glow
FORBID: a new organism, a second water-column formula, springs
A PACKING: ACES display RGBA. C is that display.
```

### gen-art-deco-sky-prismatic

```
SHADER: gen-art-deco-sky-prismatic
IDENTITY: an art-deco tower canyon with gold bands, prismatic glass, and sweeping searchlights.
KEEP VERBATIM: box towers, window CSG, fluted columns, gold band, Cauchy fringes, dispersed searchlights, split gold sheen, city density / ascent / gold glow / fog
MECHANISM INTERROGATION:
  tactic 5: a deco tower steps back as it rises. These boxes are prismatic for their whole height.
  tactic 6: a searchlight leaves the arc it just swept. Beams are recomputed from time alone.
ADD:
  1. ziggurat setback — the hero tower's plan shrinks toward the top of each floor
  2. searchlight ghost — exact C, only the bright pixels, mostly in open sky
FORBID: a new skyline motif, springs, IQ palette
A PACKING: ACES display RGBA plus the existing gamma. C is that display.
```

### audio_geometric_pulse

```
SHADER: audio_geometric_pulse
IDENTITY: a neon kaleidoscope of pulsing circles, hexagons and triangles, with an echo tunnel.
KEEP VERBATIM: symmetry / morph / speed / complexity, the three SDFs, lattice nodes, bevel, click rings, band rings, the echo zoom
MECHANISM INTERROGATION:
  tactic 4: Pulse Speed drives a sine that spends as long dark as bright. A pulse holds its crest.
  tactic 7: the kaleidoscope fold is invisible. The mirror seams are part of the instrument.
ADD:
  1. crest hold — the radius sine is compressed with pow(abs, 0.45) so peaks dwell
  2. mirror seams — a thin rib on each kaleidoscope fold, fed by treble
  The echo tunnel stays, and its history load becomes textureLoad.
FORBID: a new shape family, springs, an IQ palette
A PACKING: ACES display RGBA including the echo. C is that display.
```

### wolfram-data-demo

```
SHADER: wolfram-data-demo
IDENTITY: four Wolfram modes — phyllotaxis, Airy discs, a Fibonacci spiral on a golden tiling, and Rayleigh sky — blended over the photo.
KEEP VERBATIM: the four modes and the param roles (mode, scale, density, temperature/blend), blackbody, bessel airy, golden tiling, parastichy, Rayleigh twin
MECHANISM INTERROGATION:
  tactic 2: a stellar disc is cooler at the limb than at the core. Mode 1 uses one temperature.
  tactic 6: the patterns orbit. A scope keeps a phosphor tail. The photo must not feed back.
ADD:
  1. limb darkening — mode 1's two discs cool toward their rims
  2. scope afterglow — exact C of the pattern only (A stores the trailed pattern, not the photo composite)
FORBID: a fifth mode, springs
A PACKING: A is the ACES pattern (the afterglow field). writeTexture mixes that with the photo. Alpha on the display stays coverage blended with the input.
```

### gen-luminescent-quantum-flora-symphony

```
SHADER: gen-luminescent-quantum-flora-symphony
IDENTITY: a raymarched bloom — capsule stem, emissive core, KIFS petals — with a hex spore field.
KEEP VERBATIM: map primitives, phyllotaxis florets, veins, dew, sap pulse, petal aura, petal / twist / spore / core roles
MECHANISM INTERROGATION:
  tactic 3: phyllotaxis already returns a floret index. The center of the bulb is not marked.
  tactic 6: A.a is documented as spore accumulation and C is never read, so spores reset every frame.
ADD:
  1. spore settling — C.a decays and adds this frame's march integral
  2. nectar bead — the innermost florets on the core take a gold centre
FORBID: a second plant, springs. The extraBuffer FFT read goes away; treble already drives the spores.
A PACKING: ACES display RGB on writeTexture. A.a is the spore field (not display alpha). C.a is that field.
```

### nebula-gyroid

```
SHADER: nebula-gyroid
IDENTITY: five zoom strata of the photo, dragged along a gyroid field, with filament sheets and a hot-to-cold tint.
KEEP VERBATIM: five-layer zoom, gyroid warp, strata tint, vortex from bass and clicks, chromatic split, the four slider reads
MECHANISM INTERROGATION:
  tactic 2: a nebula column absorbs red before blue. The fog is a flat navy mix.
  tactic 6: the zoom layer pops every cycle. A sheet filament should leave a veil.
ADD:
  1. Beer-Lambert fog (§12.2F) — red dies first; the blue fog amount stays the old exponential
  2. sheet veil — exact C of the linear picture, mixed where the filament is thin
FORBID: a new gyroid motif, springs, IQ palette
A PACKING: A is linear (pre-ACES) display so the veil does not tonemap twice. writeTexture is ACES. Alpha stays volumetric coverage.
```

### tensor-flow-morphological

```
SHADER: tensor-flow-morphological
IDENTITY: a depth tensor warp of the photo, then a morphological open/close signed by that tensor.
KEEP VERBATIM: eigen decomposition, strain / detail / depth / tensor-mode roles, tensor-signed erode vs dilate, photoelastic fringes, bass kernel radius
MECHANISM INTERROGATION:
  tactic 1: the structuring element is a disc. The tensor already has a direction and Tensor Mode is 0 at rest, so the disc must survive at the default.
  tactic 6: video morphology chatters. Detail Preserve is the slider that should hold still detail; its complement can be temporal inertia.
ADD:
  1. tensor-aligned element — taps off the positive eigenvector drop out as Tensor Mode rises; at 0 the disc is unchanged
  2. strain inertia — exact C, mix toward last frame by (1 − Detail Preserve)
FORBID: a new warp field, springs
A PACKING: ACES display RGBA. C is that display.
```
