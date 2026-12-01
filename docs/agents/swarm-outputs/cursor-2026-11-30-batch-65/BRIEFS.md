# Idea Cards — cursor/batch-65 (2026-11-30)

Cards written before the WGSL edits. Theme: a second pass on the eight shaders last deepened on 2026-11-29, plus two that stopped earlier (`galaxy-sim`, `alucinate-hdr`). Each file keeps its kernel, its modes, and its saved params. This pass adds two artifacts of the device already in the file. No shared spring, shockwave, or palette. One §12.2 row, on the HDR bloom only.

---

### gen-quantum-mycelium

```
SHADER: gen-quantum-mycelium
IDENTITY: a raymarched hyphal network — septa, clamp hooks, fusion bridges, streaming granules, a melanized wound where the pointer sphere cuts a thread.
KEEP VERBATIM: fold/repeat lattice, cylinder radius from Network Density, septum rings and clamp hooks from Edge Softness, bridge capsules, apical vesicles, granule flow at Pulse Speed, compartment stepping, sheath accumulation, repulsion carve. Params: Network Density, Growth Chaos, Pulse Speed, Edge Softness.
MECHANISM INTERROGATION:
  tactic 2: a hypha branches just behind the growing tip. The bridge already ends in a vesicle cluster and then stops.
  tactic 5: a Woronin body sits on the septum and swells to plug a wound. The septum coordinate and the carve sphere are both already computed; the body is missing.
ADD:
  1. subapical branch — a short lateral capsule leaving the bridge just behind the vesicle cluster
  2. Woronin body — a bead on the flank of each septum that swells and darkens when the carve sphere is near
FORBID: a new organism, a second lattice, springs, replacing the pulse or the sheath
A PACKING: ACES display RGBA (C unused) — unchanged
```

### tesseract-fold

```
SHADER: tesseract-fold
IDENTITY: the photo folded into neon stained-glass tesseract panes, with lead cames, solder beads, a far cell, and fold-count thickness.
KEEP VERBATIM: 4D XW/YW rotation and perspective divide, kaleidoscope fold loop, crease-trap cames, fold-count absorption, far-cell lattice, solder beads, chromatic sample, click shells. Params: 4D Rotation Speed, Projection Scale, Edge Glow Width, Face Opacity.
MECHANISM INTERROGATION:
  tactic 3: the pane hash that tints the glass is computed and then discarded. Antique glass uses that same pane identity to place a seed bubble.
  tactic 5: silver stain is fired onto the reverse of a pane. Fold count already says which face was reflected an odd number of times.
ADD:
  1. seed bubbles — one round inclusion in panes the existing pane hash selects, a dark core and a bright rim, sitting under the lead
  2. silver stain — odd fold-count panes take a yellow wash, the reverse face of the glass
FORBID: a new fold motif, a second palette, springs, rewiring the cames or the far cell
A PACKING: display RGBA (post-ACES, gamma-encoded); no history — unchanged
```

### hybrid-spectral-decomposed

```
SHADER: hybrid-spectral-decomposed
IDENTITY: a four-band difference-of-Gaussians split of the photo, each band pixel-sorted on its own axis, then recomposed.
KEEP VERBATIM: 8×3 Gaussian taps, DoG packing in A (low, midLow, midHigh, high), per-band sort runs and comet, audio EQ gains, crossover mud, hue shift, displacement. Params: sort threshold, spectral bands, displacement, hue shift (zoom_params.xyzw roles unchanged).
MECHANISM INTERROGATION:
  tactic 2: a real band-split filter has group delay. The high band already owns a sort axis; its detail should trail one step along that axis.
  tactic 1: energy above the high band's range folds back into the base. The high DoG residual is already the quantity that overflows.
ADD:
  1. group-delay trail — a step of the high band along its own sort axis, added after the recompose
  2. Nyquist foldback — high-band energy past the sort threshold returns as a darker, flatter base
FORBID: a new sort axis, a second decomposition, springs, replacing the DoG packing
A PACKING: rgba = signed DoG band lumas — unchanged. ACES stays on writeTexture.
```

### neural-raymarcher

```
SHADER: neural-raymarcher
IDENTITY: five depth shells of the photo, marched and fogged, with action-potential wavefronts on the depth steps.
KEEP VERBATIM: ping-pong sample, five-layer weighted march, chroma split from bass, rim from the local depth gradient, fire phase, saltatory hop, refractory trough, portal mix toward the marched colour, three-tap depth AO, in-scatter fog. Params: the four zoom_params roles the main path already uses (layer speeds, glow, fog density).
MECHANISM INTERROGATION:
  tactic 1: the march adds every shell at full weight. A nearer shell should leave less transmittance for the ones behind it.
  tactic 5: the even shells are the nodes. The internodes between them are myelin, and myelin is a pale grazing sheen. The node mask and the normal are both already computed.
ADD:
  1. front-to-back shell occlusion — each layer's weight reduces the transmittance left for deeper layers, inside the existing loop
  2. myelin sheen — internodes take a cool Fresnel sheen from the normal the rim already uses
FORBID: a new creature, a different march count, springs, replacing the spike or the portal
A PACKING: ACES display RGBA (C unread) — unchanged
```

### temporal-frequency-decomposition

```
SHADER: temporal-frequency-decomposition
IDENTITY: a Hann-windowed DFT of the history ring. Pixels oscillating near the tuned frequency glow; the photo stays underneath.
KEEP VERBATIM: Hann weights, DC detrend, Parseval purity gate, phase-to-hue, per-channel tint, lens dead-zone, click pings, per-band FFT voices, drive ceiling. Params: target frequency, glow brightness, glow hue, base blend.
MECHANISM INTERROGATION:
  tactic 1: the same taps already estimate one bin. The octave of that bin is the next coefficient, and it costs no extra history sample.
  tactic 3: phase is computed for the hue and then only rotates it. The zero crossing of that phase is the scope's trigger mark.
ADD:
  1. second-harmonic coefficient — cos/sin at 2× the tuned frequency on the same taps, tinting the glow cooler where the octave is strong, fading as that octave reaches Nyquist
  2. zero-crossing tick — the glow goes white where the phase sits on the axis crossing, a thin mark on a travelling wave
FORBID: a second analyzer, a new history binding, raising the drive ceiling, springs beyond the lens the file already owns
A PACKING: display RGBA (A = writeTexture). The ring holds this shader's outputs — unchanged. The tick is a small bounded add under the existing drive ceiling.
```

### audio-voronoi-gabor

```
SHADER: audio-voronoi-gabor
IDENTITY: Voronoi plates of the photo, each sliding as one cell along the Gabor orientation sampled at its seed, with grain-lit membranes.
KEEP VERBATIM: shared-tap Gabor bank, F1/F2 Voronoi, rigid seed-angle displacement, membrane lighting, tear fringe, orientation hatch. Params: cell count, audio react, displacement, Gabor influence.
MECHANISM INTERROGATION:
  tactic 3: every cell already has an anchor, the seed the wall grew from, and the shading never marks it.
  tactic 2: a Gabor kernel has a sidelobe one wavelength off its peak. The membrane is the peak; the wavelength is the bank's own frequency.
ADD:
  1. nucleation pit — a dark disc at the cell anchor, the site the wall grew from
  2. carrier sidelobe — a faint fringe one Gabor wavelength off the membrane, along the wall normal, gated by the grain strength the lighting already uses
FORBID: a third-site Plateau bead (that belongs to voronoi-dynamics), a new filter bank, springs
A PACKING: ACES display RGBA; C unread — unchanged
```

### gen-prismatic-quantum-glass-chrysalis-engine

```
SHADER: gen-prismatic-quantum-glass-chrysalis-engine
IDENTITY: a raymarched glass chrysalis — Voronoi-cut shell, chamber ribs, interior caustics, a helical fissure, photoelastic cracks.
KEEP VERBATIM: octahedron/prism intersection, Voronoi cut, chamber ribs, refraction sample, thin film, caustic threads, fissure, crack sparks, inter-rib windows, photoelastic term. Params: Refraction Index, Plasma Intensity, Core Rotation Speed, Chromatic Dispersion.
MECHANISM INTERROGATION:
  tactic 5: a chrysalis hangs from a cremaster at the posterior pole. The shell's long axis is already z, and the pole is where the prism ends.
  tactic 2: the chamber holds exuvial fluid. The interior sample already exists; the fluid is the part of that sample below a plane in chrysalis space, with a bright meniscus.
ADD:
  1. cremaster — two small keratin spheres hooked off the posterior pole, unioned into the existing map
  2. exuvial fluid — the interior sample below the local ventral plane goes amber, with a bright line on that plane
FORBID: a new animal, a second shell, springs, replacing the ribs or the fissure
A PACKING: ACES display RGBA — unchanged
```

### voronoi-dynamics

```
SHADER: voronoi-dynamics
IDENTITY: soap-bubble Voronoi cells of the photo, with pointer inflation, a pointer-ward merge, Plateau junctions, and a Newton black film at the border.
KEEP VERBATIM: centroid search, repulsion bubble, attraction merge, border angle, Young-Laplace highlight, Newton black band, Plateau third-site junction, raw A packing (centroidPos, nearestDist, nearestIdx). Params: Centroid Count, Repulsion, Attraction, Edge Width.
MECHANISM INTERROGATION:
  tactic 2: soap drains downward. The black film is already the thin part; within a cell the upper side of that film should be thinner still.
  tactic 5: Newton black is the first order. The next thicker ring, just inward, is coloured. The edge mask that shapes the black band can shape the next ring.
ADD:
  1. gravity drainage — the black film darkens further on the upward side of each cell
  2. second Newton order — a coloured ring just inward of the black band, using the border hue the edge already has
FORBID: a new solver, a second cell system, replacing the Plateau junction or the raw A fields
A PACKING: raw sim state (centroidPos, nearestDist, nearestIdx) — unchanged. ACES on writeTexture only.
```

### galaxy-sim

```
SHADER: galaxy-sim
IDENTITY: an audio-reactive spiral galaxy over the photo — breathing arms, dust lanes, arm-born stars, HII knots, diffraction spikes.
KEEP VERBATIM: integer arm count, logarithmic spiral, Beer-Lambert dust (stronger in blue), arm-born star colour, HII knots, spike stars, silence reverse, raw A fields (density, armDensity, starBright, alpha). Params: Opacity, Arm Count, Rotation Speed, Arm Spread.
MECHANISM INTERROGATION:
  tactic 2: the disc has a round old bulge that does not follow the arms. coreDensity is a blue exponential; it is not that bulge.
  tactic 5: real arms do not end in a clean cosine. Past the bright crest they leave a faint outer spur at a looser phase. armModulation is already the crest.
ADD:
  1. de Vaucouleurs bulge — round orange light, no arm term, still extincted by the dust lanes
  2. outer spur — a phase-shifted faint crest outside the arm, only past mid-radius, and only where the arm itself has fallen off
FORBID: a second galaxy, a new dust law, springs, changing the raw fields stored in A
A PACKING: (density, armDensity, starBright, alpha) raw fields; ACES on display RGB only — unchanged
```

### alucinate-hdr

```
SHADER: alucinate-hdr
IDENTITY: a psychedelic warp and HDR bloom under a conductor's LED-ladder spectrogram, with a red clip zone on the hot bars.
KEEP VERBATIM: warp and RGB split, 16-tap bloom, soft-knee glow fraction, ACES with the exposure slider, six LED ladders, red clip segments, beat-locked warp amplitude. Params: Atmosphere Bloom, Bloom Intensity, Tone Map Exposure, Glyph Prominence.
MECHANISM INTERROGATION:
  tactic 8: the bloom adds light and leaves the core untouched. The light in the halo left the highlight.
  tactic 5: a clip LED does not stop at the segment. The red zone already computed should throw a halo wider than the bar.
ADD:
  1. energy-conserving bloom — §12.2F: the core loses a fraction of the glow it contributed before the halo is added
  2. overload lamp — the clip-zone segments bloom a red halo beside the bar
FORBID: a new glyph set, a second bloom kernel, springs, changing the raw HDR packing in A
A PACKING: raw HDR (pre-tonemap, including the conserved bloom) in A, a = overexposure — unchanged. Display stays premultiplied.
FORMULA ADMISSION: energy-conserving bloom is the lighting-table row; it consumes glowFraction and the bloom the file already computes. Deleting it leaves this effect. The overload lamp is not a table row.
```
