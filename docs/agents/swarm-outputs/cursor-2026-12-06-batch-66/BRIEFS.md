# Idea Cards — cursor/batch-66 (2026-12-06)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No §12.2 row — the saturated optical set (Cauchy, Beer–Lambert, Fresnel, orbit trap, step AO) is already on some of these files and is not reused.

HEAD renders: `384²`, 20 frames, tEnd 4s, params at JSON defaults, pointer `0.5,0.5,0`, audio `0.3,0.2,0.1`. Image effects `SRC=img`. `nan=0` on all ten. None of the default frames were blank or white.

---

### luma-slice-interactive

```
SHADER: luma-slice-interactive
IDENTITY: the photo cut into horizontal strips that slide by their own luma, with RGB fringes and torn seams.
KEEP VERBATIM: slice luma (3-tap), parallax by luma, ragged per-column seams, velocity smear, cut-face bevel and cast shadow, IQ fringe on channel split, scanline shading, params (Displace Intensity, Slice Density, RGB Shift, Phase).
HEAD: horizontal bands and RGB fringes on the test circles. meanL 0.493, stdL 0.171, frameMs 122. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a stack of cut strips sticks until the push overcomes friction, and the opened seam leaks the backlight.
  tactic 3: shear and the luma gap between a strip and the one above are computed for the bevel and then only tint it.
RESCUES: none. Grain amplitude is 0.02. Time terms use a constant rate.
ADD:
  1. stiction — a strip whose slide is below a small floor stays put; Intensity still owns the push and lowers that floor
  2. rebate light leak — the seam between strips of different luma (or different slide) lets a thin warm backlight through
FORBID: a new palette, a spring, replacing the horizontal-strip slide
A PACKING: ACES display RGBA (C unread) — unchanged
```

### reality-tear

```
SHADER: reality-tear
IDENTITY: a jagged hole torn in the photo under the pointer, orange burn on the lip, static in the void, the photo curled at the rim.
KEEP VERBATIM: radius / jaggedness / burn width / static params, torn-paper curl, fiber pull, void parallax, click rifts, angular noise rim.
HEAD: starburst hole, orange rim, speckled void, photo intact outside. meanL 0.497, stdL 0.173, frameMs 190.
MECHANISM INTERROGATION:
  tactic 2: burned paper is not one orange. The inner lip chars and the outer lip ashs. Fibers that did not let go still cross the hole.
  tactic 5: the burn color and the fiber hash are both already computed.
RESCUES (not ideas):
  - extraBuffer[133..137] spring is reset every frame, so the tear already sat on the raw pointer. Remove the dead write.
  - plasmaBuffer[sector+1] and plasmaBuffer[5+] are never uploaded (always 0). Sector wedges now take bass/treble, shaped around the circle, plus extraBuffer FFT bins.
  - void static was re-rolled from raw time every frame. It now holds for a quarter second (floor(time*4)).
ADD:
  1. charred inner lip and ash outer lip — black just inside the hole, pale ash on the outer half of the existing burn
  2. fiber bridges — the existing fiber bins that still hold draw a strand of the photo across the void, thinner toward the middle
FORBID: a second tear system, a spring, replacing the void or the curl
A PACKING: ACES display RGBA — unchanged
```

### scanline-sorting

```
SHADER: scanline-sorting
IDENTITY: a band of the photo (on the pointer, or crawling) whose texels are luma-sorted, with a bright run streak and a torn leading edge.
KEEP VERBATIM: 16-wide bitonic sort, threshold, scan width, direction toggle, rank tint, threshold streak, sort-front tear, chromatic edge. Params: Sort Threshold, Scan Width, Auto Speed, Dir.
HEAD: one horizontal sorted band through the pointer with a bright streak. meanL 0.434, stdL 0.181, frameMs 1874. No extra texture fetches in this pass.
MECHANISM INTERROGATION:
  tactic 2: a broadcast scan has a blanking line at the edge of the active band. A sort that has not quite finished leaves chroma one cell behind the luma.
  tactic 5: the sorted tile and the band edge are both already in the shader.
RESCUES (not ideas):
  - Auto Speed multiplied absolute time (fract(time * speed)), so at long uptimes a nudge of the slider jumps the band. Above the existing 0.01 gate the band now crawls at a fixed rate and the slider is a phase offset. Default 0 still follows the pointer.
  - the sort-front tear re-picked its rows at 7 Hz (time * 7). It now drifts at time * 0.7.
ADD:
  1. blanking hold — a dark line on the trailing lip of the scan band
  2. lagged chroma — in the sorted run, blue is taken from one lane back, so color trails the luma sort
FORBID: a second sort axis, more shared-memory passes, a spring
A PACKING: ACES display RGBA — unchanged
```

### gen-abyssal-geode-matrix

```
SHADER: gen-abyssal-geode-matrix
IDENTITY: a fly-through of repeated folded crystal cavities in deep water, with mineral veins, distance fog, and step AO.
KEEP VERBATIM: octahedron fold, domain repeat, gravity well ahead of the camera, orbit-trap veins, Beer–Lambert absorption, five-tap AO, glow. Params: Gravity Pull, Fractal Speed, Glow Intensity, Fractal Detail.
HEAD: blue mirrored crystals, gold veins, dark water. meanL 0.290, stdL 0.120, frameMs 1319. Not a black frame. Shading-only additions (the march is already expensive).
MECHANISM INTERROGATION:
  tactic 2: a geode's lining is druzy — points on the faces — and grit settles on the floor of each cavity.
  tactic 3: the hit position and the folded cell are already known at shade time.
RESCUES (not ideas):
  - Fractal Speed multiplied absolute time (t = time * speed). Default speed 1.0 keeps HEAD's spin rate. The slider now offsets fold phase instead of scaling the rate, so a change at t=600 does not jump by hundreds of radians. Speed 0 no longer freezes the spin; it shifts phase. Flagged here because a stateless rate cannot both stay continuous and stop at zero.
ADD:
  1. druzy terminations — bright points on lit faces, from a triangle wave of the hit position, scaled by the existing Glow Intensity
  2. cavity grit — the lower side of each repeated cell darkens and dulls the vein
FORBID: another orbit trap, more absorption, more AO taps, a new primitive
A PACKING: ACES display RGBA (C unread) — unchanged
```

### honey-melt

```
SHADER: honey-melt
IDENTITY: the photo seen through a hex comb that turns to sagging honey near the pointer.
KEEP VERBATIM: hex cell, melt radius, gravity sag, comb-wall capillary, melt-front meniscus, amber SSS. Params: Cell Size, Melt Radius, Distortion, Edge Softness.
HEAD: amber hex field, a soft melted disc at the pointer. meanL 0.531, stdL 0.129, frameMs 110.
MECHANISM INTERROGATION:
  tactic 2: unmelted cells are wax-capped. Honey that has melted hangs as a drip below the warm spot.
  tactic 5: melt and the cell radius are already computed. Nothing about a cap or a vertical strand.
ADD:
  1. wax cappings — a pale lid on the center of cells the melt has not opened, gone once the cell melts
  2. hanging drip — a narrow strand of sagged honey below the pointer, thinning as it falls
FORBID: a new grid, a solver, replacing the meniscus or the sag
A PACKING: ACES display RGBA — unchanged
```

### paper-cutout

```
SHADER: paper-cutout
IDENTITY: the photo posterized into stacked paper sheets, brighter sheets higher, shadows cast away from the pointer, white cut edges.
KEEP VERBATIM: luma quantization, height-weighted shadows, lit cut and far rim, hand-cut jitter, deckle, paper tooth, click emboss. Params: Layers, Shadow Dist, Softness, Separation.
HEAD: posterized blobs, white rims, shadows. meanL 0.331, stdL 0.171, frameMs 246.
MECHANISM INTERROGATION:
  tactic 2: a colored sheet stains the shadow it casts. A stack cut through several sheets shows a taller white core.
  tactic 3: the occluder color is already sampled in the shadow loop and thrown away. The layer gap is already known for the lit edge.
RESCUES (not ideas):
  - the light spring in extraBuffer[133..138] is wiped every frame, so the light was already the raw pointer. Remove the dead write. Picture unchanged.
ADD:
  1. stained shadow — the cast shadow takes a little of the higher sheet's color
  2. thick stack edge — where the drop is still a lower sheet two pixels toward the light, the white core is a second pixel wide
FORBID: a new posterize, a spring, replacing tooth or deckle
A PACKING: ACES display RGBA (C unread) — unchanged
```

### vortex-prism

```
SHADER: vortex-prism
IDENTITY: a Rankine vortex on the photo under the pointer, colors fanned into a spectrum, caustics where the spin shears.
KEEP VERBATIM: 7-tap spectrum fan, Rankine core from Smoothness, shear caustics, per-channel alpha. Params: Twist Force, Prism Split, Effect Radius, Smoothness.
HEAD: a spiral with chromatic arms and a calmer checkerboard eye. meanL 0.505, stdL 0.176, frameMs 272.
MECHANISM INTERROGATION:
  tactic 2: a free-surface vortex dimples, so the eye magnifies. A prism also throws a fainter reversed bow outside the primary fan.
  tactic 3: falloff and the spectral response are already computed. The secondary bow reuses them.
ADD:
  1. free-surface dimple — inside the existing falloff the sample is pulled toward the eye, so the core magnifies
  2. reversed secondary bow — three taps, wider and color-reversed, plus the dark gap between the two bows
FORBID: Cauchy (saturated, and this file already has its own spectrum), a new vortex, ripple rings
A PACKING: ACES display RGBA — unchanged
```

### gen-chrono-erosion-feedback-melting

```
SHADER: gen-chrono-erosion-feedback-melting
IDENTITY: the photo melting along a curl field, with trails that last longer in the fast lanes and macroblock tears where the field is strong.
KEEP VERBATIM: curl flow, lane-scaled Trail Decay, 16px block carry, mouse smudge, click vortices, pre-ACES history in A. Params: Trail Decay, Flow Intensity, Turbulence, Feedback Mix.
HEAD: blocky melted photo, stair-steps on the dark circle, green/yellow smear. meanL 0.542, stdL 0.143, frameMs 333. Alpha is 1 because the synthetic source alpha is 1.
MECHANISM INTERROGATION:
  tactic 2: melted sugar caramelizes (warmer, darker) the longer it has been in the trail. A dragged macroblock shows a crack on its edge.
  tactic 6: meltW is the history weight this frame. It is the age proxy the packing affords.
RESCUES (not ideas):
  - bass shock and the beat inversion were hard steps (pop at 0.6 and 0.7). Both now crossfade. At the test audio (bass 0.3, sum 0.6) both stay off, matching HEAD.
ADD:
  1. caramelization — feedback-heavy pixels warm and darken; the live photo does not
  2. macroblock seam — a one-pixel crack, slightly chroma-slipped, on block edges where the existing block carry is high
FORBID: a new flow field, unsharp feedback growth, writing state into extraBuffer
A PACKING: display-colour history (HDR ≤ 1.5, pre-ACES); ACES on writeTexture only — unchanged
```

### quantum-fractal

```
SHADER: quantum-fractal
IDENTITY: two complex wavefunctions of the photo, pastel interference, phase fringes, the photo pulled along the second phase.
KEEP VERBATIM: the iterate-and-accumulate loop, both Julia-like centers, phase fringe, phase pull, colormap mix, regress sample. Params: Scale, Iterations, Entanglement, Edge Glow.
HEAD: bright pastel swirls and pinwheels, test circles faint underneath. meanL 0.706, stdL 0.052 (flat, not blank). The pass adds darks the pastels do not have.
MECHANISM INTERROGATION:
  tactic 2: two waves cancel on nodal lines. The plate being measured should print its own brightness through the color.
  tactic 3: both phases and the source sample are already computed.
RESCUES (not ideas):
  - Edge Glow multiplied absolute time in every oscillator. spin = time * 0.3 + (glow - 0.3) * 6, and every former time * k * glow becomes spin * k. At the default 0.3 the rates match HEAD. The slider offsets phase; it does not change the rate.
  - Iterations is 0..1 in JSON but the loop used max(10, param), so the whole range was 10 iterations. It now maps 0..1 onto 4..16, and 0.5 is still 10.
  - The tunnel factor is sin and cos of two different angles, so its magnitude sometimes drops far below 1 and the iteration damps to a flat wash (HEAD at t=600, meanL 0.702, stdL 0.048, the spirals gone). Magnitude is held at >= 1. On the proof frames t=0.2..4.0 it is already >= 1, so that still matches HEAD.
ADD:
  1. nodal lines — where the two phases oppose, the color darkens (destructive interference)
  2. plate print-through — fractal brightness follows the source luma, so the photo's shapes read through the hue
FORBID: a different fractal, replacing the fringe or the phase pull, an IQ palette swap
A PACKING: ACES display RGBA — unchanged
```

### gen-celestial-yggdrasil-matrix

```
SHADER: gen-celestial-yggdrasil-matrix
IDENTITY: a banded sphere (the trunk's rings and heartwood) inside a wire of folded branches, buds and sap already on the surface.
KEEP VERBATIM: KIFS fold, sphere/cylinder smin, golden-angle buds, counterflow sap, xylem rings, furrows, heartwood, node halos, leaf swarm. Params: Branch Complexity, Plasma Flow, Gravity Warp, Glow Intensity.
HEAD: a banded sphere in a thin branch cage, dark blue void. meanL 0.129, stdL 0.082, frameMs 266. The cage is clean, not march speckle, so the step count stays.
MECHANISM INTERROGATION:
  tactic 2: bark has lenticels, short horizontal pores between the furrows. Dry bark grows lichen; the wet sapwood does not.
  tactic 3: dry and furrow and the branch angle are already computed on the hit.
RESCUES (not ideas):
  - Plasma Flow multiplied absolute time in the flow and in both sap pulses. Phases are now time * (the default rate) plus (flow - 0.5) * offset. At default 0.5 the motion matches HEAD. The slider shifts phase rather than speeding the pulse up.
  - A branch-collar swell in the SDF tripled frame time (266 ms → 820 ms). Dropped. The pores are shading only.
ADD:
  1. bark lenticels — short pale horizontal pores between the existing furrows, stronger on dry bark
  2. lichen on dry bark — pale green patches where heartwood is already dry, avoiding the furrows
FORBID: a new creature, another golden-angle pass, replacing sap or the rings
A PACKING: ACES display RGBA — unchanged
```
