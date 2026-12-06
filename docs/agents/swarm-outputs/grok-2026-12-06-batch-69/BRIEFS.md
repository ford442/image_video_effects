# Idea Cards — cursor/batch-69 (2026-12-06)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two or three artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No saturated §12.2 row (Cauchy, Beer–Lambert, Fresnel, orbit trap, step AO, cos⁴) is added; rows already named in a header stay as KEEP VERBATIM.

HEAD renders: image effects `SRC=img`, params at JSON defaults, audio 0. Sizes and frames are per card (bytes-per-row must be a multiple of 256; 72 is invalid). `nan=0` on all eight. Ferrofluid is the weak frame (dark, stdL 0.034). Fluid drag does not show.

---

### dimension-slicer-guided

```
SHADER: dimension-slicer-guided
IDENTITY: a rotated dimensional cut through the photo; inside the cut a depth-guided filter warps and smooths, with a bright lip.
KEEP VERBATIM: slice width / distortion / angle / aberration (and the dual radius, epsilon, depth-influence, mouse-influence readings of the same four sliders); depth-snapped rift edge; aberration along the rift normal; guided-filter window; ripple depth kick.
HEAD: 96², 6 frames, tEnd 1.2, pointer 0.5,0.5. A vertical band, bright lip, the test circle squashed inside the cut, photo intact outside. meanL 0.495, stdL 0.167, meanA 0.959, frameMs 49. Not blank.
MECHANISM INTERROGATION:
  tactic 1: the window already computes varGuide and then uses one epsilon everywhere, so flat depth is filtered like an edge.
  tactic 2: a cut has a near wall. The lip is a line; one face of the gap should be darker.
  tactic 3: varGuide is computed and used only as the denominator of a.
  tactic 6: C is not read. Do not invent history.
RESCUES: none. Clocks are not slider-scaled. nan=0.
ADD:
  1. variance-adaptive epsilon — flat depth windows (small varGuide) use a larger epsilon so the slice interior actually smooths; a real depth edge keeps the tight epsilon. Distortion still sets the base.
  2. occlusion lip — the existing edge mask darkens on the negative side of the slab axis, so the cut reads as a gap with a near wall.
FORBID: a second rift, Cauchy (already the aberration's job, and saturated), a spring, replacing the guided window
A PACKING: ACES display RGBA (C unread) — unchanged
```

### mouse-neural-dreamscape

```
SHADER: mouse-neural-dreamscape
IDENTITY: a grid of neurons under the pointer, wires between active cells, impulses running source-to-target, a fading Hebbian trace.
KEEP VERBATIM: density / radius / pulse / synapse params; pointer activation; ripple waves; decay from C.r; impulse packets (source = more active cell); Hebbian trace in A.g; palette and neuron body.
HEAD: 128², 12 frames, tEnd 2, pointer 0.62,0.40 held. Photo dimmed under a small bright web at the pointer. Wires are a few pixels wide at this size. meanL 0.271, stdL 0.267, meanA 0.044, frameMs 65.
MECHANISM INTERROGATION:
  tactic 2: a myelinated axon lights at the nodes, then goes quiet just behind the impulse (refractory).
  tactic 3: sAlong and packetPos are already computed for the packet and then only brighten.
  tactic 6: A.r / A.g stay the sim. Display is not what C stores.
RESCUES (not ideas):
  - Pulse Speed multiplied absolute time (packetPos and the global pulse). The clock is now time * the old default rate. The slider offsets phase and tightens the packet. Default 0.4 matches the old rate.
  - Display RGB was written without ACES while A stays raw sim. ACES is applied on writeTexture only.
ADD:
  1. saltatory nodes — lit wires flare at hash-spaced nodes along sAlong. Synapse Strength still sets how many nodes. The continuous packet stays.
  2. refractory wake — a short dark gap just behind the packet on that wire. The Hebbian trace is applied after, so a quiet wire can still remember.
FORBID: a new creature, replacing the grid, a spring, storing display colour in A
A PACKING: raw sim state — A = (activation, connection memory, 0, 0). Unchanged. ACES only on writeTexture.
```

### chroma-shift-grid

```
SHADER: chroma-shift-grid
IDENTITY: a grid of lens cells that displace the photo and split channels along that offset, stronger near the pointer.
KEEP VERBATIM: mode 0/1/2, animation / lens / chroma params, Cauchy split, pointer-local gain, per-cell warp and activity, spectral tint mix.
HEAD: 96², 8 frames, tEnd 1.5, mode 0, pointer 0.55,0.45. Blocky cells, green cast from the existing tint, checker alpha. meanL 0.464, stdL 0.170, meanA 0.348, frameMs 75.
MECHANISM INTERROGATION:
  tactic 2: a lens cell fringes at the rim, where the bend is strongest, and the sheet has a rib between cells.
  tactic 3: edgeDist is computed and only drives alpha. The cell index is known and the animation is a single global sine.
  tactic 4: Animation Speed is one scalar on the whole frame.
RESCUES (not ideas):
  - Animation Speed multiplied absolute time in the warp angle and the chroma sine. The rate is now the old default (0.3 → 0.9 rad/s and 1.5 rad/s). The slider's spatial job is idea 1.
  - Lens Distortion used dist² in UV, which is a fraction of a pixel, so the slider moved about 0.1% of pixels. The bow is now in units of the cell (0 at the center, 1 at the edge). Same slider, same role.
ADD:
  1. cell phase sweep — Animation Speed offsets phase by cell index, so the grid shimmers as a wave across cells instead of blinking together.
  2. rim-weighted split — the existing offset is stronger toward the cell corner and keeps a floor at the center. Chroma Strength still sets the amount. Cauchy scales stay.
  3. grout — the existing edgeDist darkens RGB between cells, a rib on the sheet.
FORBID: a second Cauchy, a spring, replacing the 16×16 grid or the three modes
A PACKING: ACES display RGBA (C unread) — unchanged
```

### mouse-voronoi-mosaic

```
SHADER: mouse-voronoi-mosaic
IDENTITY: click-seeded stained-glass panes — each cell bows, rotates, and tints, with dark lead, a bright inner rim, and age patina.
KEEP VERBATIM: shatter / edge / color-shift / glass-opacity params; ripple Voronoi; crown-glass bow; dark lead and inner rim; age patina; mouse glow.
HEAD: 128², 10 frames, tEnd 2, three ripples. Panes with lead lines, bowed photo, per-cell tint. meanL 0.485, stdL 0.165, meanA 0.693, frameMs 38.
MECHANISM INTERROGATION:
  tactic 2: crown glass is green where the pane is thick, next to the came. Each pane is a facet and catches light on its own normal.
  tactic 5: cellIndex and distToEdge are already the pane's identity and its thickness.
RESCUES (not ideas):
  - Shatter Strength multiplied elapsed, so the spin rate jumped at long uptime. The rate is now the old default (0.5 → 0.25 rad/s). The slider still scales, shifts, bows, and offsets phase.
ADD:
  1. facet relief — one tilt per cell from the cell id, shaded against a fixed light, masked off the lead. Glass Opacity still scales the glass.
  2. bottle-green thick edge — near the came, where the bow is thickest, the pane shifts green. Shatter Strength still owns the thickness. The lead stays dark.
FORBID: a new Voronoi, another Brown–Conrady term, a spring, replacing the lead
A PACKING: ACES display RGBA (C unread) — unchanged
```

### interactive-pixel-wind-structure

```
SHADER: interactive-pixel-wind-structure
IDENTITY: the photo smeared along the structure-tensor flow, with LIC streaks, a pointer vortex, and history trails.
KEEP VERBATIM: strength / turbulence / trails / shift params; coherence gate; LIC along the flow; held-pointer gust; shift as wind-aligned channel split; trail mix from C.
HEAD: 80², 8 frames, tEnd 1.5, pointer 0.62,0.40 held. A smeared, swirling photo. meanL 0.364, stdL 0.093, meanA 1.0 (alpha pegged), frameMs 59.
MECHANISM INTERROGATION:
  tactic 2: wind drops grit on the flow and the direction wobbles across the stream, so streaks braid.
  tactic 3: coherence is computed for the gate and then thrown away as a shade.
  tactic 7: eigenvec is a direction. The perpendicular is the cross-gust.
RESCUES (not ideas):
  - Ripple ring used pow() on a value that is negative off the ring. Squared multiply instead.
  - normalize() on the flow vector had no zero guard.
  - Alpha was pegged at 1. It now follows coherence.
  - ACES on writeTexture only. A stores pre-ACES so the trail does not tone-map twice.
ADD:
  1. saltation specks — stable grit on high-coherence flow, twinkling slowly, amount from Turbulence. The specks enter the trail.
  2. cross-gust braid — a perpendicular wobble of the existing wind vector before the LIC step, phase along the flow, amount from Turbulence.
FORBID: a new flow field, a spring, an IQ palette, replacing the tensor or the LIC
A PACKING: pre-ACES display RGBA in A (trail). ACES on writeTexture only. Changed from "same vec4 for both" so feedback does not compound.
```

### mouse-fluid-coupling

```
SHADER: mouse-fluid-coupling
IDENTITY: the pointer drags a viscous film across the photo; thickness absorbs color; a fast stroke thins and sheds a street.
KEEP VERBATIM: viscosity / stir radius / color absorption / vortex params; semi-Lagrangian advection of vel and density; speed-thinning; Kármán street; ripple injection; A is the sim.
HEAD: 128², 16 frames, tEnd 2, pointer dragged 0.2→0.8. The photo is almost untouched. A faint alpha speck at the pointer. meanL 0.504, stdL 0.173, meanA 0.352, frameMs 51. The drag did not stir.
MECHANISM INTERROGATION:
  tactic 2: a real film has a bright rim where thickness changes, and the grid damps the small eddies (confinement puts them back).
  tactic 6: C.xy is velocity and C.w is density. C.z was a fake curl (vel.x − vel.y) that nothing read.
RESCUES (not ideas):
  - Previous pointer lived in extraBuffer[133..136], which the engine zeroes every frame, so mouseVel was always 0 and both existing ideas were inert. The free C.z channel now packs the pointer (11 bits each). Next frame unpacks it. The extraBuffer write is gone.
  - The photo coupling was vel * dens * 0.1, under a pixel, and the deposit was 0.018, so a drag read as the untouched photo. Deposit is 0.07 (speed-thinning still scales it). The photo is carried by vel * px, the same pixel unit the advection already uses. Color Absorption scales that grab and the warm tint; under the pointer the film counts even before density has pooled.
  - Specular was a hash of uv+time, re-rolled every frame. It is now a stable spatial hash with a slow pulse.
ADD:
  1. vorticity confinement (§12.2D) — curl of the stored velocity, confinement along the gradient of |curl|. Vortex Strength still scales it. Curl is computed, not stored (C.z is the pointer).
  2. film rim — a bright line where density changes across a pixel, scaled by Color Absorption. The interior tint stays.
FORBID: a new solver, Gray-Scott, storing display colour in A, writing extraBuffer
A PACKING: raw vel.xy, packed pointer (was unused fake vorticity), density. ACES on writeTexture only.
```

### gen-harmonic-ferrofluid-kinetics

```
SHADER: gen-harmonic-ferrofluid-kinetics
IDENTITY: a raymarched sheet of pinched ferrofluid spikes, glossy black, crest glints, crevice darkening, a mound under a held pointer.
KEEP VERBATIM: spike density / flow / gloss / subsurface params; inverted Voronoi spikes; Rosensweig pinch (power 1.75); crest glint; three-tap crevice AO; held mound; march and shade.
HEAD: 64², 4 frames, tEnd 1.2, pointer 0.62,0.40 held. Dark sheet, a few bright crests, miss-colour in the lower storage rows (sky after the generative flip). meanL 0.070, stdL 0.034, meanA 0.390, frameMs 277. Not salt-and-pepper (neighbor delta ~3/255). Weak because the body is uniformly black.
MECHANISM INTERROGATION:
  tactic 2: below the critical field the same fluid forms a labyrinth in the troughs, and the pinched tip is thin enough to transmit.
  tactic 3: spikeField is computed for the pinch and then discarded; p.y and n.y already mark the crest.
RESCUES (not ideas):
  - Flow Speed multiplied absolute time. Default 1.0 keeps the old phase rate (time = config.x). The slider now sets wave frequency (0.5 at the default).
  - Generative pointer y was not flipped. The mound uses 1 - zoom_config.z, matching the other gen-* files.
ADD:
  1. labyrinth troughs — a low sine maze, gated by (1 − spikeField), so the pinched crests stay put and the valleys gain the other Rosensweig regime. Spike Density still sets the pitch.
  2. tip transmission — an orange term on the pinched crest, scaled by Subsurface Intensity, added beside the existing fresnel subsurface (not a replacement).
FORBID: another AO, curvature, Beer–Lambert, a new SDF primitive, replacing the Voronoi spikes
A PACKING: ACES display RGBA (C unread) — unchanged
```

### perspective-tilt

```
SHADER: perspective-tilt
IDENTITY: the photo as a card in perspective, tilted by the pointer, dimmer toward the vanishing side, soft at a grazing angle, darker at the print's edge.
KEEP VERBATIM: tilt / distance / pitch / plane-scale params; yaw-pitch plane; vanishing falloff; grazing Scheimpflug smear; cos⁴; card-edge bevel.
HEAD: 128², 6 frames, tEnd 1.5, pointer 0.32,0.38, plane scale 1. A keystone card on black, photo readable, corners empty. meanL 0.413, stdL 0.222, meanA 0.868, frameMs 28.
MECHANISM INTERROGATION:
  tactic 2: a print sits on a mount board, and it is not perfectly flat once you tilt it.
  tactic 5: the plane hit outside the 0..1 square is currently discarded. u_plane is already the card's horizontal axis.
RESCUES: none. No time term. nan=0. Bow amplitude is zero when the pointer is centered, so an untilted frame matches HEAD.
ADD:
  1. mount board — hits just outside the print square draw a dark paper border. Plane Scale still sizes the print; the margin is a fraction of that square.
  2. cylinder bow — a shallow bend along the card's horizontal axis, amplitude from how far the pointer has actually tilted. Centered pointer, no bow.
FORBID: a floor scene, Cauchy, a spring, replacing the plane intersection
A PACKING: ACES display RGBA (C unread) — unchanged
```
