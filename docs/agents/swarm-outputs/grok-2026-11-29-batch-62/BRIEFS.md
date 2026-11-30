# Idea Cards — cursor/batch-62 (grok, 2026-11-29)

Cards written before the WGSL edits. Theme: molten core, temporal tracers, chrono flora, hypercube. Every file already carries earlier ideas; this pass adds two more inside the existing main path. Saved `params` stay byte-exact. No shared spring, shockwave, or palette.

The three history-ring tracers (`temporal-rgb-ghost`, `temporal-decay-multiresolution`, `temporal-feedback-zoom-tracer`) are the ones that still have no ACES. The ring copies presented color, so ACES grades the live photo once as it enters. The composite is not graded again. No §12.2 row is new in this batch.

---

### gen-molten-planetary-core

```
SHADER: gen-molten-planetary-core
IDENTITY: a sphere of convective molten rock — blackbody heat, plumes, crust, coronae — seen from outside.
KEEP VERBATIM: convection cells, Busse columns, plume field, coronae, seismic rings, sinking-column shadow, plume-heated seams, blackbody ramp. Params: Convection, Plume Intensity, Crust Thickness, Glow.
MECHANISM INTERROGATION:
  tactic 2: the tangent cylinder already organises the columns. Where it meets the surface the flow stagnates; that latitude is a belt, and the file only uses the cylinder as a mask.
  tactic 3: the click loop builds a ring (quake) and throws away the disk inside the front. That disk is the afterslip.
ADD:
  1. tangent-cylinder stagnation belt — a cool dark latitude where cylindrical radius crosses the inner-core tangent; Crust Thickness darkens it
  2. seismic afterslip — inside a click's front the lid stays warm after the ring has passed, fading with age
FORBID: a second planet, springs, a new palette, replacing the blackbody ramp
A PACKING: ACES display RGBA — unchanged
```

### temporal-rgb-ghost

```
SHADER: temporal-rgb-ghost
IDENTITY: a tube-camera ghost — live red, delayed green, a blue comet — on the photo. A settled still stays the photo.
KEEP VERBATIM: per-channel ages, fractional G crossfade, highlight-weighted blue tail, leading red, luma disagreement fringe, motion gate, discharge leak, held-pointer lens. Params: G-delay, B-delay, Blend, Displace.
MECHANISM INTERROGATION:
  tactic 2: a tube doesn't only delay G in time. Charge also smears a step further along the same displacement the delay already computed.
  tactic 3: the tail loop already isolates the oldest tap and then averages it away. That tap is the comet head.
ADD:
  1. charge smear — a second G sample further along the existing green displacement, mixed by G-delay, and only where the motion gate is open
  2. comet-head spark — where the oldest blue tap is brighter than the live pixel, a little of that excess returns to B, scaled by B-delay, motion-gated
ACES: live readTexture samples graded once. History is the previous presented frame. The mix is not graded again.
FORBID: grading the composite, a whole-frame vignette, a spring, any gain that can latch in the ring
A PACKING: display RGBA (the presented frame). C is not read.
```

### temporal-feedback-zoom-tracer

```
SHADER: temporal-feedback-zoom-tracer
IDENTITY: a camera filming its own monitor — zoom, rotation, and persistence recurse the photo into a tunnel.
KEEP VERBATIM: affine zoom about the pointer, keystone, FBM jitter, chromatic trail, field lag, hue drift, cos⁴ falloff, auto-exposure gain, nested bezels. Params: Zoom, Rotation, Persistence, Blend.
MECHANISM INTERROGATION:
  tactic 2: the rotation is one angle for the whole frame. A rolling shutter is that same angle arriving later on later rows.
  tactic 5: the even field is already one ring age older. A filmed monitor shows that as a dark interlace gap, not only as a time offset.
ADD:
  1. rolling shutter — the history lookup shears along the rotation tangent by row, proportional to how far Rotation sits from centre
  2. interlace gap — even rows, the older field, sit darker, so the comb is a brightness comb
ACES: live readTexture samples graded once, including the exposure meter's source taps. History is not graded again.
FORBID: grading the persisted tunnel, a second bezel system, a spring, a shadow-mask shared with the scan shader
A PACKING: display RGBA. C is not read.
```

### gen-radiant-chrono-glass-nautilus

```
SHADER: gen-radiant-chrono-glass-nautilus
IDENTITY: a glass nautilus — log-spiral chambers, septa, siphuncle, cameral liquid, clockwork tick — raymarched.
KEEP VERBATIM: log spiral, septa, siphuncle, tide, scallops, nacre striae, escapement recoil, ratchet teeth, cameral meniscus, Fresnel glass. Params: Spiral Tightness, Plasma Bloom, Glass Refraction, Audio Reactivity.
MECHANISM INTERROGATION:
  tactic 2: a real septum is pierced by the siphuncle and thickens into a collar (the septal neck). The two distances already exist and only meet by smin.
  tactic 5: the outermost whorl is the body chamber: open, no septum, no cameral plasma. The spiral already has an outer radius and throws it away.
ADD:
  1. septal neck — the wall thickens where it crosses the siphuncle, and that collar is warm glass
  2. body chamber — past a fixed outer radius the septum drops out and the plasma tide goes dim, so the living chamber reads open
FORBID: a second shell, a new creature, springs, replacing the log spiral
A PACKING: ACES display RGBA — unchanged
```

### temporal-decay-multiresolution

```
SHADER: temporal-decay-multiresolution
IDENTITY: the photo split into fast, medium, and slow time, held as a max against the live frame, with a pointer lens and click-time inversion.
KEEP VERBATIM: exponential windows (fast 1–3, medium 3–6, slow 5–7), scale-coupled tap offsets, cross-scale leak, stationary mute, onset glint, click swap, the existing pointer spring. Params: Fast Decay, Medium Decay, Slow Decay, Original Blend.
MECHANISM INTERROGATION:
  tactic 1: the fast window minus the medium window is the Laplacian residual of this pyramid. The leak pushes detail into the slower band and nothing puts it back.
  tactic 4: Fast Decay is one scalar. Under the pointer, which already owns a temporal lens, that scalar should collapse onto the newest age.
ADD:
  1. temporal loupe — near the pointer the fast decay collapses toward the newest age; the slider still sets the rate everywhere else
  2. Laplacian residual — the positive part of fast minus medium, captured before the leak, is added back onto R and still max-held against the live frame
ACES: the live photo is graded once. History frames are previous presented output. The held composite is not graded again.
FORBID: a new spring, grading the composite, writing the residual into A.a (A.a stays ultra-slow luminance)
A PACKING: display RGBA; A.a is ultra-slow luminance for the downstream slot. Unchanged.
```

### gen-ethereal-chrono-flora-loom

```
SHADER: gen-ethereal-chrono-flora-loom
IDENTITY: a raymarched loom of chrono-flora — petals, warp helices, a weft shuttle, a clock rim, gear teeth.
KEEP VERBATIM: petal fold, orb, warp helices, pluck, clock ticks, gear teeth, shuttle, inverse-square lamp, weft arc. Params: Density, Flow Speed, Glow Intensity, Color Shift.
MECHANISM INTERROGATION:
  tactic 2: two warp sheets are a shed. They have to part where the shuttle is, or the weft has no gap to cross. Both helices currently share one radius.
  tactic 5: the shuttle's z is the fell of the cloth. A heddle is the ring the warp passes through at that station.
ADD:
  1. shed — the two warp helices split in radius around the shuttle, so the gap travels with Flow Speed
  2. heddle ring — a brass torus at the unsplit warp radius, in the shuttle's z plane
FORBID: a new plant, springs, replacing the shuttle or the palette
A PACKING: ACES display RGBA — unchanged
```

### scan-distort-gpt52

```
SHADER: scan-distort-gpt52
IDENTITY: the photo as a scanned CRT — barrel, domain-warped scanlines, three jitter bands, a scan head and its phosphor wake.
KEEP VERBATIM: barrel from Band Split, warped FBM, scan pitch, three-band jitter, seam ghost, phosphor wake, split-tone, audio palette. Params: Scan Intensity, Band Split, FBM Scale, Chromatic Mix.
MECHANISM INTERROGATION:
  tactic 5: a scanline ends in horizontal blanking. linePhase is already the position along the line and is only used as a sine.
  tactic 5 (second artifact): an aperture grille is vertical slots you only see on the lit crest of the beam. Chromatic Mix already separates the beams.
ADD:
  1. horizontal blanking — a short dark gap where the line phase restarts, scaled by Scan Intensity
  2. aperture grille — vertical slots multiplied into the lit crest only, scaled by Chromatic Mix
FORBID: a shadow mask on the whole frame, springs, a second tear system, sharing the zoom tracer's interlace
A PACKING: ACES display RGBA — unchanged. C is not read.
```

### gen-symbiotic-cyber-mycelium

```
SHADER: gen-symbiotic-cyber-mycelium
IDENTITY: a twisted lattice of hyphae and nodes, packets running the axes, infection at the pointer, a spore halo.
KEEP VERBATIM: three-axis cylinders, node spheres, packets along the axis, quarantine rim, refractory firing, in-scatter halo. Params: Data Speed, Network Density, Growth Twist, Infection Bloom.
MECHANISM INTERROGATION:
  tactic 2: hyphae fuse. The three axis distances are already computed inside the map and then collapsed to one sdf; the place they match is an anastomosis.
  tactic 5: a hypha has septa, cross-walls along the axis the packets already travel. alongAxis is stored and only drives the packet phase.
ADD:
  1. anastomosis scar — a warm joint where two axis distances match and both are near the fibre
  2. septa — dark cross-walls along the stored axis, skipped on the nodes, so a packet visibly crosses them
FORBID: a second network, springs, replacing the lattice, writing a new sim into A
A PACKING: ACES display RGBA — unchanged. C is not read.
```

### spec-hypercube-projection

```
SHADER: spec-hypercube-projection
IDENTITY: a rotating tesseract projected to the photo — edges, glass faces, vertex nodes, W-parallax.
KEEP VERBATIM: 16 vertices, three 4D rotations, perspective divide, 32 edges, 24 quad faces, W-edge tint, photo on the closest edge, vertex glints, W refraction. Params: XW Rotation, YZ Rotation, Edge Glow, Face Opacity.
MECHANISM INTERROGATION:
  tactic 5: a tesseract drawing dashes the far cell. edgeDepth is the closest edge's mean w and only fades the glow.
  tactic 3: each face is a quad. The diagonal p0–p2 is the pane crease and is never measured.
ADD:
  1. far-cell dash — the closest edge breaks into dashes as its mean w goes far; Edge Glow still sets the thickness
  2. pane crease — the diagonal of each covering face darkens, and Face Opacity scales that darkening to nothing at zero
FORBID: extra cells, a new palette as the look, springs, replacing the projection
A PACKING: ACES display RGBA — unchanged
```

### emergent-calligraphic-weave

```
SHADER: emergent-calligraphic-weave
IDENTITY: sumi strokes laid along a curl field, pooling, wicking, and drying on paper. A is the ink field.
KEEP VERBATIM: curl advection, streamline ribbons, tamari pool, nijimi wick, dry-brush grain, sparkle, coherence gain. Params: Field Complexity, Stroke Persistence, Pattern Coherence, Field Chaos. A stays raw ink.
MECHANISM INTERROGATION:
  tactic 5: a metal nib has a slit. The ribbon distance (bandDist) is the centre of the stroke and is only used to draw a solid band.
  tactic 2: the pool is a dark bead. A bead of wet ink has a bright meniscus just outside the darkest gradient, and that gradient is already computed for the pool.
ADD:
  1. nib slit — the centre of a ribbon deposits less ink, mildly always and harder while the pointer is down
  2. ink meniscus — a light rim on the display where the pool gradient is moderate; it is not written into the ink field
FORBID: a spring, speed-thinning that needs a velocity the file does not store, grading the stored ink, a second stroke system
A PACKING: raw sim (r=stroke ink, g=angle, b=ink concentration, a=density). ACES on writeTexture only. Unchanged.
```
