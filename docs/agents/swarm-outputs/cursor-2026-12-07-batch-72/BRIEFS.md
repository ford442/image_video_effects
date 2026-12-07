# Idea Cards — cursor/batch-72 (2026-12-07)

Cards written before the WGSL edits. Every file already has named ideas from 2026-12-06: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No saturated row (Cauchy, Beer–Lambert, Fresnel, orbit trap, thin-film, step AO, curvature, domain twist, inverse-square, flare ghosts).

These cards describe the batch before merging main; main's later temporal-state packing for hybrid-sdf-plasma and astral-kaleidoscope-julia is retained in the merged shaders.

The request grouped five files as ACES and five as plasma. That is a floor check, not the upgrade.

- ACES group: nebulous-dream and alucinate already ACES `writeTexture` only (history / reaction field stay pre-ACES). fluid-grid-rgba-fluid stays display-referred (clamped photo grade). spectrogram-displace-pass1 does not tone-map: pass 2 already ACES the composite, and A is the raw field. hybrid-sdf-plasma stays display-referred so the posterized black is not lifted. No ACES is added to those three.
- Plasma group: none of the five read `plasmaBuffer`. Audio is added as a bounded amplitude or a phase-free offset. Silence adds zero, so the default frame matches the previous picture. No `time * audio`.

---

### nebulous-dream

```
SHADER: nebulous-dream
IDENTITY: candy volumetric clouds over the photo, with a dust lane, an ionisation rim, embedded stars, Strömgren spheres, reflection glow, elephant trunks, and Herbig-Haro jets.
KEEP VERBATIM: cloud / flow / colour / persistence roles and the bounded phase clocks; Beer-Lambert dust; fbm rim; stars; HII spheres and their bass swell; reflection scatter; trunks; jets; pre-ACES history in A; inline ACES on writeTexture.
MECHANISM INTERROGATION:
  tactic 2: a dust lane holds opaque Bok knots, and an HII region contains proplyds (cometary knots pointing away from the star).
  tactic 3: dust and the in-sphere angle are already computed and only shade or draw the jet.
  tactic 6: C is the colour trail. The knots are stateless.
RESCUES: none. ACES is already on writeTexture. Flow and colour clocks already use a fixed rate plus phase.
ADD:
  1. Bok globules — sparse dark knots in the existing dust lane, with a thin lit rim. They are not the trunks (those are radial and outside the sphere).
  2. Proplyd tadpoles — one warm cometary knot inside each HII sphere, pointing away from that star. The bipolar jet and the exterior trunks stay as they are.
FORBID: another Beer-Lambert law, a new solver, tone-mapping A, a spring
A PACKING: linear pre-ACES colour + alpha. Unchanged.
```

### fluid-grid-rgba-fluid

```
SHADER: fluid-grid-rgba-fluid
IDENTITY: a ceramic tile grid whose faces are pushed by a live fluid. Grout is recessed and pinned. Dye tints the joints.
KEEP VERBATIM: solver, confinement, spun tiles, eigenmodes, pressure dome, buoyancy, grout, ceramic shade; saved grid / viscosity / dye / decay roles; raw A = (vel, pressure, density).
MECHANISM INTERROGATION:
  tactic 2: glaze crazes, and dye wicks into the crack. A grout groove holds a capillary bead.
  tactic 3: groutMask and density are computed and only darken or tint the joint.
  tactic 6: C is the sim. Cracks are a stable hash of the tile id, not new state.
RESCUES: none. Display stays clamped. No ACES (the grade is already 0..1; a filmic curve would lift the photo).
ADD:
  1. Glaze crazing — one hairline per tile, off the grout. Where dye is present it wicks into the crack.
  2. Capillary bead — a bright thread down the centre of the existing groove.
FORBID: ACES on A or on the photo, a new solver, retuning viscosity
A PACKING: raw sim. Unchanged. Display stays unmapped.
```

### spectrogram-displace-pass1

```
SHADER: spectrogram-displace-pass1
IDENTITY: pass 1 writes a spectrogram field (colour, magnitude). writeTexture stays the source photo. Pass 2 displaces and ACES.
KEEP VERBATIM: Hann sidelobes, peak-hold, FFT ink, zoom lens (analysisY unchanged), harmonic comb, impulse column, group delay, plasma band-to-scale; A = (spectroColor, magnitude).
MECHANISM INTERROGATION:
  tactic 2: a voice has formant ridges. Energy leaks into the neighbouring bins.
  tactic 3: logPos and last frame's magnitude are already there.
  tactic 6: C.a is last frame's magnitude. The skirt reads the neighbour rows.
RESCUES: none. Time Window already uses a fixed scroll plus phase. No ACES on this pass.
ADD:
  1. Vowel formants — three broad resonances on the log axis, breathing slowly, added onto the synth.
  2. Adjacent-bin leakage — a skirt taken from last frame's neighbour rows, only the excess over this bin, so it cannot run away through peak-hold.
FORBID: tone-mapping the field or the photo copy, changing analysisY, a new pass
A PACKING: raw (spectroColor, magnitude). Unchanged.
```

### hybrid-sdf-plasma

```
SHADER: hybrid-sdf-plasma
IDENTITY: a halftone press of the photo. 45° screen, ink line, tooth, misregistration, squash, slur, ghosting, doubling, scum. Not an SDF.
KEEP VERBATIM: dot size / edge / posterize / ink-density roles (the saved ids stay the plasma names); every idea already in the header; display-referred ink, no ACES.
MECHANISM INTERROGATION:
  tactic 2: a speck on the blanket refuses ink (a hickey). Dampener streaks lighten ink along the feed.
  tactic 3: dot coverage and the feed axis already exist.
  tactic 6: C is unread. Do not invent a drying buffer. Write the display colour to A so the floor has a store; nothing reads it back.
RESCUES: none new. The static tooth and the posterize white stay.
ADD:
  1. Hickeys — a few stable specks knock the ink back to the uninked plate.
  2. Fountain streaks — vertical damp bands that lighten printed ink and leave bare paper alone.
FORBID: ACES (it would lift the black the posterize rescue made honest), turning it back into an SDF, a spring
A PACKING: display RGBA (ink colour, ink coverage), now also stored in A. Still no ACES. C is unread.
```

### alucinate

```
SHADER: alucinate
IDENTITY: the photo remixed through domain warp, a five-fold kaleidoscope, a conformal map, and a Turing pattern, with chromatic taps and a rainbow overlay.
KEEP VERBATIM: intensity / speed / scale / detail; warp and IFS clocks; fold chirality; orbit-trap vein; dilation hue; Turing lenslets; pitch follows the photo; inhibitor stain; front glow in C.w; fitted acesDisplay; A = (a, b, |grad a|, front).
MECHANISM INTERROGATION:
  tactic 2: a Turing spot is hottest at its centre. A conformal map focuses light where magnification peaks.
  tactic 3: pattern A and dilation = sin(log magnification) are computed and only tint.
  tactic 6: C.w stays the front. The core and the caustic are display-only.
RESCUES: none. Speed is already a phase offset. ACES stays the fitted display curve.
ADD:
  1. Activator core — where pattern A peaks and the stain is absent, a warm lift. The stain still owns high B.
  2. Conformal caustic — a thin bright contour where |dilation| peaks. Hue bands from dilation stay.
FORBID: another orbit trap, another fold-count material, tone-mapping A, a spring
A PACKING: raw field. Unchanged.
```

### astral-kaleidoscope-julia

```
SHADER: astral-kaleidoscope-julia
IDENTITY: a quaternion Julia marched inside a kaleidoscope. The surface reflects the photo. Misses keep a dim photo, a skim filament, and a dark mirror gap with a bevel.
KEEP VERBATIM: segment count, rotation phase (default rate time * 0.25), spiral, aberration; the radius breathe (not the old log pulse); w-slice; Schlick photo reflection; seam gap and bevel; skim filament; ACES on writeTexture; A = raw colour + alpha.
MECHANISM INTERROGATION:
  tactic 2: a real mirror edge has a catchlight beside the bevel. The exterior of a Julia set is dusty where rays graze it.
  tactic 3: seamDist and minD are computed and only draw the gap and the filament.
  tactic 6: A is unread. Motes are a spatial hash, not a per-frame hash.
RESCUES: none. The Julia stays in frame. Rotation is already a phase offset.
ADD:
  1. Mirror catchlight — a thin photo-tinted line just outside the existing bevel. The dark gap stays.
  2. Exterior dust — sparse static motes only where minD is small. A far miss stays the dim photo.
PLASMA (floor, not an idea): bass adds a second slow term to the w-slice. Treble brightens the skim. Mids brighten the catchlight. Silence leaves the slice, the 0.9 skim coefficient, and the catchlight unchanged. No time * audio.
FORBID: pulsing the radius with log, audio scaling the rotation clock, a new fractal, Fresnel on top of the existing Schlick
A PACKING: raw colour + alpha in A. Unchanged. ACES on writeTexture.
```

### particle-disperse

```
SHADER: particle-disperse
IDENTITY: grains blown off the photo by the pointer, with a spring home, motion streaks, neighbour coupling, dust breakup, coasting, clump shadow, size sorting, and a skid at the travel ring.
KEEP VERBATIM: wind / spring / damping / radius roles; the sim packing (offset, vel); ACES on writeTexture only; sorting, coast, skid, streaks, breakup, clump shadow.
MECHANISM INTERROGATION:
  tactic 2: a grain bed at rest has contact shadows under coarse grains and voids between them.
  tactic 3: the per-texel fine hash and the 3px grain lattice already exist.
  tactic 6: A is the sim. The bed is display-only and fades as soon as speed or travel is nonzero, so the moving-grain ideas stay in charge.
RESCUES: none.
ADD:
  1. Repose contact — coarse grains at rest darken. Motion hands the shadow back to the clump term.
  2. Pore voids — at rest, the same 3px lattice draws a dark joint between coarse grains. It closes once a grain leaves home.
PLASMA (floor, not an idea): bass adds a gust along +x, treble a vertical shake on the fines, both scaled by the existing wind amplitude and the fine hash. Silence adds zero force.
FORBID: tone-mapping A, a new integrator, frame-hash sparkle
A PACKING: raw (offset, vel). Unchanged.
```

### mouse-neural-dreamscape

```
SHADER: mouse-neural-dreamscape
IDENTITY: a neuron grid that lights around the pointer, with directed packets, a Hebbian trace, saltatory nodes, and a refractory wake.
KEEP VERBATIM: density / radius / pulse / synapse roles; packet clock (time * 0.12 plus pulse phase); nodes; wake dimmer; A = (activation, line memory, 0, 0).
MECHANISM INTERROGATION:
  tactic 2: a soma grows dendrites that are not the grid axons. After a spike the membrane is a different colour (afterhyperpolarization), not only darker.
  tactic 3: toNeuron and refractory are computed. The wake only multiplies the wire down.
  tactic 6: activation and memory stay the sim. Twigs and the tint are display-only, so bass cannot latch through the 0.95 decay.
RESCUES: none. Pulse Speed no longer scales absolute time (batch 69).
ADD:
  1. Dendritic twigs — five short stubs off the soma, width in pixels, only where the cell is already active.
  2. Afterhyperpolarization tint — a purple add on the existing wake. The wake still dims the wire.
PLASMA (floor, not an idea): bass adds a glow at the pointer, treble lifts packet cores, mids lift the Hebbian trace. All three are display adds. Silence adds zero. Nothing is written into A from audio.
FORBID: a spring, storing audio in activation, scaling the packet clock by audio or by the slider
A PACKING: raw (activation, connection memory, 0, 0). Unchanged.
```

### ascii-decode

```
SHADER: ascii-decode
IDENTITY: the photo as a matrix of glyphs. Columns rain, a tail mutates, and a pointer disc decodes back to the picture, with a scramble halo and a rim.
KEEP VERBATIM: grid / radius / speed / mix roles; head, gutter, rim, tail, scramble; ACES display in A and writeTexture; C green print-through.
MECHANISM INTERROGATION:
  tactic 2: a terminal glyph carries a parity mark. A raster has a darker line every few rows.
  tactic 3: charIdx and cellUV are computed and only choose the shape.
  tactic 6: C green stays the phosphor hold. The pip and the scan are stateless.
RESCUES (not ideas):
  - Matrix Speed multiplied absolute time (`config.x * (1 + speed * 5)`). Default 0.5 keeps `config.x * 3.5`, so the head at the saved default matches. The slider offsets phase.
ADD:
  1. Parity pip — odd glyph indices get a corner mark inside the cell.
  2. Scan gap — every other pair of cell rows is dimmer. Spatial, not a frame strobe.
PLASMA (floor, not an idea): bass adds to the head, mids add to the tail, treble widens the scramble probability. Silence matches the previous multipliers (treble term is `* (1 + 0)`). Audio does not scale the clock.
FORBID: a per-frame hash strobe, scaling time by the speed slider or by audio, a new glyph set
A PACKING: ACES display RGBA. Unchanged.
```

### cmyk-halftone-explosion

```
SHADER: cmyk-halftone-explosion
IDENTITY: a CMYK rosette of the photo. Colour plates take the prism and the click shock. Black stays nearer registration. Dots stretch along the shock, with dot gain and wet trap.
KEEP VERBATIM: density / angle / spread / prism roles; 15/75/0/45 screens; black registration; shock stretch; dot gain; wet trap; ACES display.
MECHANISM INTERROGATION:
  tactic 2: yellow, the last plate down, slurs along the sheet even when nothing is exploding. Heavy black picks pinholes (tack).
  tactic 3: screenDot already knows stretch and shock direction. trapK is the black coverage.
  tactic 6: C is the display colour and is not read back. Picks are a stable hash.
RESCUES: none. Angle Offset stays a rotation of the screens. Endpoints that land on the same symmetry still match; the interior still moves.
ADD:
  1. Yellow feed slur — with no shock, yellow dots are short ovals down the sheet. C, M, and K stay round. A real shock still stretches yellow along the shock, using the larger of the two stretches.
  2. Tack picks — sparse pinholes in heavy black. Highlights are left alone.
PLASMA (floor, not an idea): bass adds a little spread, treble adds a few degrees to the screen angle, mids scale prism strength. Silence leaves spread, angle, and prism at the slider values. No time * audio.
FORBID: a second rosette, ACES on a raw field (A is already the display), frame-hash picks
A PACKING: ACES display RGBA. Unchanged.
```
