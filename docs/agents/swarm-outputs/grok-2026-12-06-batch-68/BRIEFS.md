# Idea Cards — grok/batch-68 (2026-12-06)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No saturated §12 row (Cauchy, Beer–Lambert, Fresnel, orbit trap, step-count AO, domain twist, thin-film, inverse-square). Dot gain is named on the halftone only (13 files, under the line).

HEAD renders: image effects, `SRC=img`, pointer `0.5,0.5,0`, audio `0.3,0.2,0.1`, JSON defaults. Size 112 except astral at 96 (the march). `nan=0` on all eight. None of the default frames were blank or white.

---

### astral-kaleidoscope-julia

```
SHADER: astral-kaleidoscope-julia
IDENTITY: a quaternion Julia set seen through a kaleidoscope, the photo in the misses and in the glossy reflection, dark gaps on the mirror seams.
KEEP VERBATIM: integer mirror count, spiral angle, seam gap + bevel, Schlick photo reflection, cosine step-colour, click-to-orbit camera, raw colour in A, ACES on writeTexture. Params: Segments, Rotation Speed, Spiral Strength, Aberration.
HEAD: a magenta pinwheel of the photo with dark seams. No Julia bulb. meanL 0.365, stdL 0.091, meanA 0.395, frameMs 81. A Python march of the same DE: with the log-radius pulse, 0/1024 rays hit; even with the pulse removed, zoom 2.75 from z=-2.5 hits about 1%.
MECHANISM INTERROGATION:
  tactic 2: a quaternion Julia is a 3D slice of a 4D set. This file pins the fourth component at 0 and throws the slice away.
  tactic 3: the march already returns a distance. On a miss that distance is discarded, so a ray that skims the set looks like empty photo.
RESCUES (not ideas):
  - r_pulse = r - log(r+0.1)*(0.75*sin(time)). log(r+0.1) is negative over the whole frame, so the pulse shoves every ray off axis, including the centre. Radius now breathes: r*(1+0.12*sin(time)).
  - Zoom stays a constant (the old rescue: it was bound to absolute time). 2.75 from z=-2.5 is a dot even after the pulse fix. Camera moves to z=-1.15 and the constant zoom to 1.2, which a 48² probe put at ~45% hits. The default picture changes on purpose: the pinwheel was the bug. Flagged.
  - zoom_config.yz / .w are the pointer and mouse-down. HEAD used them as morph speed, colour cycles and detail, so moving the pointer jumped time*morphSpeed. Frozen at the centred un-clicked values (0.55, 1.75, 6). The held pointer still orbits the camera.
  - Rotation Speed multiplied absolute time. Default rate stays time*0.25. The slider adds a bounded turn.
  - log(r) in the DE had no floor. r is clamped before the log.
ADD:
  1. quaternion w-slice — the march's q.w, pinned at 0, drifts slowly so the set shows a second cut of the same Julia
  2. skim filament — a miss keeps the march's closest approach and draws the existing step-colour as a thin rim where the ray grazed the set
FORBID: a new fractal, a new palette, fold-count material (the other kaleidoscope in this batch already has it), a spring
A PACKING: raw colour + alpha in A (no reader), ACES on writeTexture — unchanged
```

### particle-disperse

```
SHADER: particle-disperse
IDENTITY: the photo blown off the pointer as grains that coast, shear with their neighbours, and spring home.
KEEP VERBATIM: state (offset.xy, vel.xy) in A, exact C loads, wind / spring / damping / radius, neighbour Laplacian, motion-blur streaks, dust breakup, ballistic coast, clump shadow. Radius and opacity both ride zoom_params.w.
HEAD: a hole at the pointer, pixel crumbs, coloured streaks. meanL 0.434, stdL 0.189, meanA 0.918, frameMs 70. Not blank.
MECHANISM INTERROGATION:
  tactic 2: wind sorts grains. Fine dust leaves first; coarse grains stay and come home harder.
  tactic 5: the travel cap at length 0.5 stops the offset but leaves the outward velocity, so grains stick on the ring and buzz against the clamp.
RESCUES: none. No absolute-time term. The grain hash is spatial, not re-rolled per frame. uv stays gid/resolution because the sim is one particle per texel.
ADD:
  1. grain-size sorting — a stable per-texel hash scales the existing wind up and the existing spring down, so fines leave and coarse grains settle
  2. corral skid — at the 0.5 travel cap, the outward part of the velocity is shed and the tangent remains, so grains slide along the ring
FORBID: a new solver, vorticity by name, a spring stored in extraBuffer (this one already integrates in A)
A PACKING: raw sim state, no tone map — (offset.xy, vel.xy). Display is ACES on writeTexture. Unchanged.
```

### cmyk-halftone-explosion

```
SHADER: cmyk-halftone-explosion
IDENTITY: a CMYK rosette of the photo. Colour plates fly on the prism and on click shocks; the black plate stays nearer registration; dots stretch only while a shock is passing.
KEEP VERBATIM: screen angles 15/75/0/45, density / angle / spread / prism params, prismDisplace per plate, black plate at 0.45 of the throw, shock-stretched dots (quiet frames stay round), subtractive composite, click ripples.
HEAD: a full-frame rosette, readable as a halftone of the test photo. meanL 0.544, stdL 0.177, meanA 1.000, frameMs 56.
MECHANISM INTERROGATION:
  tactic 2: a press prints midtone dots fatter than the film (dot gain), and wet ink refuses the next plate (trapping).
  tactic 5: the four ink masks are already computed before the composite. Alpha was clamp(ink + totalDisp*2.5), and the prism term alone saturates it, so alpha is 1 everywhere.
RESCUES (not ideas):
  - Alpha uses 1-exp(-totalDisp) so dispersion still raises coverage without pinning every pixel at 1. RGB path unchanged by this line.
ADD:
  1. dot gain — Murray-Davies: printed ink = ink + g*ink*(1-ink), then the existing sqrt radius. Solids and bare paper stay; midtones fatten. §12.9H dot gain, this file only
  2. wet trap — magenta, yellow, then black shrink where an earlier plate already printed, so overlaps open instead of piling
FORBID: a permanent ellipse (quiet frames stay round), Cauchy, a second shock system
A PACKING: ACES display RGBA — unchanged
```

### particle-dreams-hdr

```
SHADER: particle-dreams-hdr
IDENTITY: five depth layers of the photo, vortexed and zoomed, with an HDR bloom and a hollow centre.
KEEP VERBATIM: 5-layer accumulation, ping-pong wrap, flow noise, vortex spin, hollow-eye weight, energy-conserving bloom, depth chroma, fog, click flash, mouse-down glow. Params: Bloom Radius, Bloom Intensity, Tone Map Exposure, Fog Density. A stores raw HDR rgb + exposure. C is not read.
HEAD: echoed discs along a drift, chromatic fringes, a readable photo. meanL 0.475, stdL 0.170, meanA 0.475, frameMs 112. Not blank.
MECHANISM INTERROGATION:
  tactic 2: layers at different depths should not sample the same place (parallax), and a hollow pupil has a bright iris at its lip.
  tactic 3: bloom exposure is max(channel-1, 0). The source and the weighted average are both in 0..1, so the bloom kernel is identically zero and Bloom Intensity only moved the picture by scaling layer zoom with absolute time.
RESCUES (not ideas):
  - Highlight key is max(channel-0.72, 0), so the bright disc in the test photo (and real highlights under 1) actually feed the existing bloom. Energy-conserving composite is unchanged.
  - Layer zoom was fract(time * mix(radius, intensity)). Default per-layer rates stay (0.30 + 0.20*layerDepth, the old default mix). The two sliders add a bounded phase. They still own the bloom kernel.
  - "Edge glow" was exp(-|grad|), which lights the smooth regions and dims the depth edges. It now lights the gradient.
ADD:
  1. layer parallax — each deeper sample steps sideways by layerDepth, so the five echoes shear instead of stacking
  2. pupil rim — a bright ring on the lip of the existing hollow eye, from the same distance-to-centre
FORBID: a particle system, Beer–Lambert on the fog, reading C as colour (A is raw HDR)
A PACKING: raw HDR rgb + exposure in A (C unread). ACES on writeTexture only. Unchanged.
```

### chromatic-folds-gemini

```
SHADER: chromatic-folds-gemini
IDENTITY: the photo folded along its own hue gradient, prism split along the fold, dark at the fold zeros, crease light on the facet.
KEEP VERBATIM: 3-octave hue gradient, foldHue, branch-cut jump, zero darkening, prism along the fold vector, origami key light, vortex under the pointer, 0.875 C feedback, pre-ACES colour in A. Params: Fold Strength, Pivot Hue, Sat Scale, Depth Influence.
HEAD: a soft folded photo, chromatic lips, a bright core. Alpha is a fold-magnitude star. meanL 0.388, stdL 0.196, meanA 0.310, frameMs 47.
MECHANISM INTERROGATION:
  tactic 2: a crease has a fibre direction, and a hinge that just moved stress-whitens.
  tactic 6: C is already the previous folded colour. The hue gap between this frame and that history is the hinge that moved.
RESCUES (not ideas):
  - The jitter was hash(uv*100 + time), a new grain every frame. Same amplitude, now a slow spatial sine. pow(depth) guards a negative depth.
ADD:
  1. crease fibre — a fine stationary stripe along the tangent of the fold vector, gated by how hard the hue actually folded
  2. hinge scuff — where this frame's hue and the exact C hue disagree, a pale scuff on the crease
FORBID: a new palette, replacing the hue-gradient fold, a spring
A PACKING: pre-ACES display RGB in A (C is colour history). ACES on writeTexture only. Unchanged.
```

### hyb-kaleidoscope-pulse

```
SHADER: hyb-kaleidoscope-pulse
IDENTITY: the photo folded into integer mirror wedges, with a radial pulse, a star, and a twist inside the object cell.
KEEP VERBATIM: integer segment count, two-layer FBM warp, fold-count mirror tint and seam groove, object-cell twist, rdPulse, sdf star, attractor orbit, chromatic split, IGN dither. Params: Mirror Segments, Pulse Speed, Pulse Width, Effect Mix. A/B/C not written.
HEAD: a kaleidoscope mandala of the photo with a soft radial bloom. meanL 0.340, stdL 0.144, meanA 0.551, frameMs 61.
MECHANISM INTERROGATION:
  tactic 2: a kaleidoscope is looked through a tube. The pulse the shader already draws catches on the mirror groove it already draws.
  tactic 5: mirrorSeam and combinedPulse are both computed and then only tinted on their own.
RESCUES (not ideas):
  - Pulse Speed multiplied absolute time in the radial phase and in the twist. Default rate stays (pulseSpeed default maps to 1.32; phase rate 5.28, twist rate 0.462). The slider adds a bounded phase. Speed 0 no longer freezes the pulse.
ADD:
  1. eyepiece stop — a circular tube mask with a thin bright rim, scaled by Effect Mix, so the wedges read as a view through the tube
  2. pulse in the groove — the existing radial pulse brightens along the existing mirror seam
FORBID: another domain twist, another fold-count, a new motif in the centre
A PACKING: none (A/B not written, C not read); display RGBA in writeTexture — unchanged
```

### ink_dispersion_alpha

```
SHADER: ink_dispersion_alpha
IDENTITY: posterised halftone ink on paper — Sobel outlines, luma-sized dots, fibre granulation, coffee rings, wet-bleed, capillary wick, dye running ahead of the pigment.
KEEP VERBATIM: dot size / edge / posterize / ink-density mapping (the params are named Diffusion, Viscosity, Intensity, Reaction and those roles stay), fibre octaves, coffee-ring rim, noise-warped dot, 4-neighbour wick, ±3 chromatography fringe. A is display ink colour + coverage, read back from C the same way.
HEAD: dark posterised dots and outlines. Alpha is the ink mask. meanL 0.268, stdL 0.161, meanA 0.194, frameMs 58.
MECHANISM INTERROGATION:
  tactic 2: pigment follows the fibre, not only the wick. Behind a wet front the water drops a darker back-run.
  tactic 3: fibH and fibV are already split per axis for the wick. The dot metric still treats them as a scalar grain.
RESCUES (not ideas):
  - No ACES on the display. writeTexture is now ACES; A stays pre-ACES so the wick does not compound the tone map. Feature tag upgraded-rgba added. Params untouched.
ADD:
  1. fibre-stretched dots — the round dot distance is squashed along the stronger of the two fibre octaves, so the mark follows the paper
  2. back-run band — where the wick is only partial, the ink darkens a step, behind the dye fringe that already runs ahead
FORBID: Kubelka–Munk in place of the wick mix (that would retune the existing wick), a new solver, a spring
A PACKING: pre-ACES display RGBA (ink colour, ink coverage) in A. ACES on writeTexture only. C is read as the same packing.
```

### circuit-breaker-explosion

```
SHADER: circuit-breaker-explosion
IDENTITY: photo edges and a circuit grid overload near the pointer. Traces dim with distance. Node contacts latch instead of flickering for the whole disk.
KEEP VERBATIM: grid scale / overload / jitter / prism, prismDisplace, per-channel click shocks, voltage-drop falloff, Schmitt latch in A.a, spectral trace colour, scanline. Params stay on zoom_params in that order.
HEAD: a grid and spectral traces over the photo, nodes near the pointer. meanL 0.506, stdL 0.103, meanA 1.000, frameMs 57.
MECHANISM INTERROGATION:
  tactic 2: an open breaker leaves an air gap and an arc. A trace has a fuse in the middle of the segment that runs hotter than the line.
  tactic 5: latch, node, isGrid and the voltage drop are already computed.
RESCUES (not ideas):
  - Jitter was hash(uv + time), a new grain every frame inside the pointer disk. It is now a sine on the cell id, still scaled by the Jitter slider.
  - Alpha was totalDisp*3 and pinned at 1. Dispersion now raises coverage through 1-exp, and the trace and the latch still contribute. RGB path unchanged by this line.
ADD:
  1. open-contact arc — a node inside the influence that has not latched breaks the trace and strikes a short white-blue arc
  2. fuse link — the middle of each grid segment runs hotter as Overload rises, still multiplied by the existing voltage drop so distant fuses stay dim
FORBID: a Lichtenberg tree, a new palette, dielectric-breakdown as a formula, a spring
A PACKING: A.rgb ACES display; A.a contact latch. Unchanged. Latch is not tone-mapped.
```
