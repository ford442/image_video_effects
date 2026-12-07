# Idea Cards — cursor/batch-73 (2026-12-07)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No new saturated row (Cauchy, Beer–Lambert, Fresnel, inverse-square, thin-film, orbit trap, step AO, curvature, domain twist). The rows already named in a header stay as they are.

HEAD renders: `SRC=img`, JSON defaults, audio 0, pointer 0.5,0.5 up, no ripples. Size 160 (bytes-per-row 2560). 8 frames, tEnd 2. `nan=0` on all ten. `frameMs` is SwiftShader, not a performance claim.

---

### particle-dreams-hdr

```
SHADER: particle-dreams-hdr
IDENTITY: five depth layers of the photo, spun into a hollow vortex, with an HDR bloom and a pupil rim.
KEEP VERBATIM: bloom radius / intensity / exposure / fog roles; layer rate 0.30+0.20*depth and the phase offset; hollow eye weight; parallax step (0.02, -0.012); energy-conserving bloom; pupil rim; knee 0.88; ACES on writeTexture only.
HEAD: soft dream of the test photo, dark pupil, two discs still readable. meanL 0.604, stdL 0.099, meanA 0.494, frameMs 136. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a stacked particle plate blooms through a bladed aperture, and the motes sit in the flow the layers already scroll.
  tactic 3: the bloom loop's angle is only a sample direction. Fog colour is a constant, then thrown into the mix.
  tactic 6: C is not read. Do not store a particle buffer.
RESCUES: none. Layer clocks are already a fixed rate plus a phase offset. Bloom knee already fires on the photo.
ADD:
  1. Dream motes — sparse specks in the same flow clock as the layers (time * 0.15), absent inside the pupil. Bloom Intensity scales them.
  2. Six-blade bloom — the existing 16-tap disc is weighted by a six-fold aperture. Bloom Radius still sets the reach. Energy stays normalised.
FORBID: a particle solver, another inverse-square, retuning the eye weight or the 0.88 knee, tone-mapping the stored HDR
A PACKING: raw HDR rgb + exposure (C is not read). Unchanged.
```

### edge-glow-mouse-em

```
SHADER: edge-glow-mouse-em
IDENTITY: photo edges glowing in the electric field of the pointer, with filings, a corona, and a leading-edge pile-up.
KEEP VERBATIM: threshold / radius / intensity / cycle roles; soft-core coulomb and magnetic term; LIC filings; Gauss flux weight; leading-edge glow; pointer track in A texels (0,0) and (1,0); continuous field colour.
HEAD: radial cyan/gold filings, bright core, discs rimmed. meanL 0.542, stdL 0.137, meanA 0.092, frameMs 41. Not blank. Inverse-square is already in the header and stays.
MECHANISM INTERROGATION:
  tactic 2: a point charge has circular equipotentials, and a conductor it faces takes an induced charge.
  tactic 3: field magnitude and the flux weight are computed and only steer the existing glow.
  tactic 6: C is glow history except the two track texels. Do not pack rings into those texels.
RESCUES: none. The pointer track and the bounded magnetic hue stay.
ADD:
  1. Equipotential rings — circles of the field already evaluated, pitch set by Glow Radius, drawn by the same field-vis amount.
  2. Induced edge charge — edges whose normal faces the charge (the flux weight) pick up a warm fringe. Edges parallel to a field line stay cool.
FORBID: another soft-core law, a second filing integrator, a spring, rewriting the track packing
A PACKING: ACES display RGBA; texels (0,0)/(1,0) remain the pointer track. Unchanged.
```

### circuit-breaker-explosion

```
SHADER: circuit-breaker-explosion
IDENTITY: a photo behind a circuit grid that overloads near the pointer, opens a contact, and strikes an arc.
KEEP VERBATIM: grid scale / overload / jitter / prism roles; prism displace; voltage drop; contact latch in A.a; open-contact arc; fuse link at the segment middle; sine jitter (not a frame hash).
HEAD: rainbow traces, hot nodes near the pointer, discs still readable. meanL 0.508, stdL 0.102, meanA 0.355, frameMs 60. Not blank.
MECHANISM INTERROGATION:
  tactic 2: an overloaded trace scorches the board beside the copper, and an arc has bright roots on the two contact faces.
  tactic 3: the fuse band and the gap mask are computed and only tint the trace itself.
  tactic 6: C.a is the latch. Do not store soot in the alpha.
RESCUES: none. Jitter is already a sine on the cell id. The latch thresholds stay.
ADD:
  1. Board scorch — amber stain on the laminate shoulder beside the trace, where the voltage drop is still high. Overload still scales it. The copper line itself is not the stain.
  2. Arc roots — two bright spots on the broken segment, at the faces of the open contact. The arc fill between them stays.
FORBID: a new grid, a second latch, retuning the 0.72/0.28 thresholds, a spring
A PACKING: A.rgb ACES display; A.a contact latch. Unchanged.
```

### hyb-kaleidoscope-pulse

```
SHADER: hyb-kaleidoscope-pulse
IDENTITY: the photo folded through a kaleidoscope tube, with a radial pulse caught in the mirror grooves and a circular eyepiece.
KEEP VERBATIM: segment / speed / width / mix roles; integer wedge count; fold-count tint and seam; object-cell twist at rate 0.462; pulse phase offset; eyepiece stop and rim; groove-brightened pulse.
HEAD: a round tube, wedges, cyan pulse in the seams, dark outside the stop. meanL 0.292, stdL 0.172, meanA 0.533, frameMs 57. Not blank. Domain twist and fold-count stay as already named.
MECHANISM INTERROGATION:
  tactic 2: dust in the object cell is repeated by every mirror, and the front cap is cut to the wedge count.
  tactic 3: the folded point kf.xy is the object coordinate and is only used to sample.
  tactic 6: C is not read. Dust is a fixed hash in the folded cell, not stored state.
RESCUES: none. Pulse Speed and the twist breathe are already phase offsets. The integer wedge count stays.
ADD:
  1. Mirror dust — sparse dark specks in the folded cell, so each speck appears once per wedge. Effect Mix scales them.
  2. Scalloped cap — a thin ring just outside the existing circular stop, bright on the wedge axes and dark between them. Mirror Segments sets the petal count. The stop circle stays.
FORBID: another domain twist, another fold-count material, writing A, replacing the circular stop
A PACKING: none (A/B not written, C not read); display RGBA in writeTexture. Unchanged.
```

### ink_dispersion_alpha

```
SHADER: ink_dispersion_alpha
IDENTITY: the photo as ink dots and edge strokes on paper, with fibre grain, a coffee ring, a wick, and a dye fringe.
KEEP VERBATIM: diffusion / viscosity / intensity / reaction roles (dot size, edge threshold, levels, ink density); granulation octaves; coffee ring; wet-bleed warp; fibre-stretched dots; wick; chromatography fringe; back-run band; pre-ACES ink in A.
HEAD: stained paper, halftone dots, discs still there. meanL 0.326, stdL 0.177, meanA 0.168, frameMs 69. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a wet drop's pigment sinks to the bottom of the mark, and a damp sheet cocks so the fibre ridges catch light.
  tactic 3: gridPos relative to the dot centre is computed for the ring and then discarded as a direction. fibre is a scalar.
  tactic 6: C is ink colour and coverage. A sheen must not be stored or the wick will drink it.
RESCUES: none. Stored ink is still pre-ACES. The wick and the fringe stay.
ADD:
  1. Drip foot — inside the existing dot, the lower half of the mark darkens. The coffee ring still owns the boundary.
  2. Cockle sheen — wet fibre ridges take a pale highlight on writeTexture only. The ink written to A is unchanged by it, so the wick does not spread the shine.
FORBID: a new solver, Kubelka-Munk, storing the sheen, retuning wick / fringe / back-run
A PACKING: pre-ACES display RGBA (ink colour, ink coverage) in A. Cockle sheen and ACES on writeTexture only.
```

### chroma-shift-grid

```
SHADER: chroma-shift-grid
IDENTITY: the photo tiled into a chroma-shifted grid with a cell lens, grout, and a pointer-local gain.
KEEP VERBATIM: mode / animation / lens / chroma roles; Cauchy split; cell phase offset (rate stays time * 0.9); lens bow in cell units; rim-weighted split; grout darkening.
HEAD: a square grid, grout, discs broken across cells, a brighter cluster at the pointer. meanL 0.426, stdL 0.205, meanA 0.217, frameMs 126. Not blank. Cauchy stays as already named.
MECHANISM INTERROGATION:
  tactic 2: a lenticular sheet has ribs across the shift, and a real grid has cells that never come on.
  tactic 3: dispDir is the shift axis. The cell id is only a phase.
  tactic 6: C is not read. A stuck cell is a hash of the cell id, not a latch.
RESCUES: none. Animation Speed is already a per-cell phase. The lens bow stays in cell units.
ADD:
  1. Lenticular ribs — a fine brightness wave across the cell, perpendicular to the shift the cell already uses. Chroma Strength scales it. Grout stays dark.
  2. Stuck cells — a few cells, chosen by a stable hash of the cell id, stay dim. They do not flicker.
FORBID: another Cauchy split, a per-frame hash, retuning the cell-unit bow, a spring
A PACKING: ACES display RGBA. Unchanged.
```

### chromatic-folds-gemini

```
SHADER: chromatic-folds-gemini
IDENTITY: the photo folded by its own hue gradient, with crease light, a fibre along the crease, and a scuff where the hue disagrees with the stored frame.
KEEP VERBATIM: fold / pivot / saturation / depth roles; three mirrored octaves; prism along the fold; branch-cut hue; zero-fold darkening; crease light; crease fibre; hinge scuff; pre-ACES colour in A; feedback mix 0.875.
HEAD: a smeared, folded photo, discs warped, crease structure in the alpha. meanL 0.305, stdL 0.180, meanA 0.309, frameMs 79. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a valley fold is the face turned away from the key, and the paper tooth shows in the crease.
  tactic 3: keyLight's sign is computed for the crease lamp and only scales brightness one way.
  tactic 6: C is colour history. Tooth is spatial, so the 0.875 feedback cannot accumulate a new field.
RESCUES: none. The vortex stays under the pointer. Jitter stays a slow sine. Feedback constant stays.
ADD:
  1. Valley fold — where the facet faces away from the key, the crease darkens in a narrower sense than the fibre. Mountain folds keep the existing lamp.
  2. Paper tooth — a stable two-pixel grain, only where the crease already is. Flat paper stays the photograph.
FORBID: another prism, storing a score in alpha (alpha is fold coverage), a per-frame hash, retuning the 0.875 mix
A PACKING: pre-ACES display RGB in A (C is color history). Unchanged. ACES on writeTexture only.
```

### dimension-slicer-guided

```
SHADER: dimension-slicer-guided
IDENTITY: a dimensional cut through the photo, edge-preserved by a depth guided filter, with a snapped lip and an occlusion face.
KEEP VERBATIM: slice / distortion / angle / aberration roles and their second jobs (radius, epsilon, depth mix, mouse); depth-snapped edge; rift-normal aberration; variance-adaptive epsilon; occlusion lip; the guided-filter window.
HEAD: a vertical band through the pointer, bright lips, checker warped inside the cut. meanL 0.491, stdL 0.169, meanA 0.958, frameMs 210. Not blank.
MECHANISM INTERROGATION:
  tactic 2: the far wall of a gap shifts with depth, and the middle of the rift is hazed.
  tactic 3: pRot.x already says which side of the slab a pixel is on, and is only used for the lip.
  tactic 6: C is not read. Do not add taps inside the guided-filter loop.
RESCUES: none. Angle still builds the slab axis. Epsilon still comes from Distortion.
ADD:
  1. Far-side parallax — the positive side of the slab shifts along the rift by depth. Distortion still scales it. The near side and the guided filter stay.
  2. Rift core haze — the middle of the cut cools and dims. The bright lip is excluded. Slice Width still sets how wide that middle is.
FORBID: more filter taps, another snap, retuning epsilon, a spring
A PACKING: ACES display RGBA. Unchanged.
```

### mouse-fluid-coupling

```
SHADER: mouse-fluid-coupling
IDENTITY: a viscous film dragged by the pointer, with a thinning stroke, a Kármán street, confinement, and a wet rim.
KEEP VERBATIM: viscosity / radius / absorption / vortex roles; packed pointer in C.z; speed-thinning deposit 0.07; Kármán street; vorticity confinement; film rim; photo carried by vel * px.
HEAD: parked pointer, so the street is quiet. A small pool sits on the photo. meanL 0.505, stdL 0.174, meanA 0.352, frameMs 110. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a wetting film has a dark contact line under the bright rim, and a moving pointer leaves a steady draft behind it, not only the alternating street.
  tactic 3: the rim mask is a brightness. along / across are computed for the street and then used only for the cross-wake.
  tactic 6: C.xy is velocity, C.w is density, C.z is the pointer. The draft is a velocity add, damped by the existing viscosity.
RESCUES: none. The pointer packing and the 0.07 deposit stay. Viscosity remains the 0.92–0.99 decay.
ADD:
  1. Contact line — a dark band on the inner shoulder of the existing rim. Color Absorption still scales it. Shows on a parked pool.
  2. Streamwise draft — velocity along the pointer's heading, behind it, gated by the same speed threshold as the street. Stir Radius scales the draft. The alternating street stays perpendicular.
FORBID: another confinement term, unpacking the pointer, retuning the deposit, a spring in extraBuffer
A PACKING: raw vel.xy, packed pointer, density. Unchanged. ACES on writeTexture only.
```

### mouse-voronoi-mosaic

```
SHADER: mouse-voronoi-mosaic
IDENTITY: the photo as crown-glass panes from click cells, with lead, a bow, patina, and a green thick edge.
KEEP VERBATIM: shatter / edge / shift / opacity roles; crown bow; dark lead and inner rim; age patina only when a click exists; facet relief; bottle-green edge; shatter spin as a phase offset.
HEAD: no clicks, so one pane whose centre is the corner. The photo is bowed into corner rays. meanL 0.542, stdL 0.111, meanA 0.741, frameMs 39. Not blank.
MECHANISM INTERROGATION:
  tactic 2: crown glass keeps the pontil where the punty left the pane, and the sheet has reamy striations in the glass, not in the picture.
  tactic 3: distToCenter is the pane radius and only feeds the bow and the thick edge.
  tactic 6: C is not read. Glass marks are screen-space in the pane, so they do not spin with the sampled photo.
RESCUES: none. Shatter Strength remains a phase offset plus the bow. Patina still requires a real click.
ADD:
  1. Pontil bullseye — a small thicker green disc at the pane centre. Shatter Strength still owns thickness. On the no-click frame that centre is the corner.
  2. Reamy streaks — faint wavy lines fixed in the pane, scaled by Glass Opacity, hidden on the lead.
FORBID: another Brown–Conrady term, a saddle bar across the whole no-click frame, retuning the bow coefficient, a spring
A PACKING: ACES display RGBA. Unchanged.
```
