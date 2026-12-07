# Idea Cards — cursor/batch-70 (ACES) (2026-12-06)

Cards written after the HEAD SwiftShader renders and before the WGSL edits. Every file already had named ideas: those stay. This pass adds two artifacts of the thing the shader already is. No shared spring, shockwave, or palette. No new saturated §12.2 row (Cauchy, Beer–Lambert, Fresnel, flare ghosts, inverse-square, thin-film, orbit trap, step-count AO, domain twist, SDF curvature).

HEAD renders: `SRC=img`, JSON defaults, audio 0, pointer near center. Sizes 160 (bytes-per-row 2560). `nan=0` on all five. The spectrogram's picture below is `dataTextureA` (the field). Its `writeTexture` is a straight copy of the photo.

ACES is the display floor where the file writes linear or HDR colour and did not already refuse it. `fluid-grid-rgba-fluid` and `hybrid-sdf-plasma` stay display-referred on purpose (clamped print / tile colour). `spectrogram-displace-pass1` stores a raw field; pass 2 already tone-maps the composite.

---

### vortex-warp-coupled

```
SHADER: vortex-warp-coupled
IDENTITY: a cursor twirl whose spin is coupled to a viscous dye and velocity field; the photo bends, smears along the rotation, and dips in a Rankine funnel.
KEEP VERBATIM: warp strength / radius / twist / viscosity; semi-Lagrangian advection; cursor track in A(0,0)/A(1,0); vorticity confinement; dye meniscus; motion dye wake; Rankine funnel (bass deepens); azimuthal smear (mids lengthen); click ripples.
HEAD: 160², 16 frames, tEnd 2, params 0.5, pointer 0.55,0.45. Softly warped checker and discs, a pale alpha disc. meanL 0.409, stdL 0.178, meanA 0.870, frameMs 106. Not blank. At rest the fluid is still, so dye ideas are quiet. Twist default is 5 (strength default is 0).
MECHANISM INTERROGATION:
  tactic 2: a free vortex has a shear at the core radius; that shear rolls. A film also veers with depth (Ekman), and dye thickness is the depth this solver already stores.
  tactic 3: funnelShade and dens are computed and then only shade or blur.
  tactic 6: A is the sim. Display must not be written back into it.
RESCUES (not ideas):
  - Specular was pow(hash(uv, time), 20): a new sparkle every frame. It becomes a stable glint on the funnel face that already faces the light. Still gated by influence and dye, so a still frame with no dye is unchanged.
  - Display RGB could exceed 1 (the glint) and was stored without ACES. ACES is on writeTexture only. A stays (vel, curl, dens) plus the two cursor-track texels.
ADD:
  1. Kelvin-Helmholtz billows — the Rankine shear at the warp radius scallops the sample along the tangent. Integer azimuthal count so the atan2 cut does not seam. Twist (and strength, when it is not zero) sets the amplitude. Treble only offsets phase.
  2. Ekman veer — the photo carry, which is already vel × a small gain, rotates by an angle proportional to dye thickness. No dye, no veer, so the still default matches the old carry.
FORBID: a new solver, another confinement term, a spring, Beer–Lambert, storing ACES colour in A
A PACKING: raw sim state (vel.xy, curl, dens); track texels unchanged. ACES on writeTexture only.
```

### nebulous-dream

```
SHADER: nebulous-dream
IDENTITY: rainbow candy clouds with dust lanes, an ionisation rim, embedded stars, and bass-swollen H-alpha spheres that scatter blue off the dust.
KEEP VERBATIM: cloud scale / flow / colour / persistence; smooth value-noise fbm; dust-lane extinction; ionisation rim; stars and treble scintillation; pointer stir; Strömgren spheres; reflection nebula; pre-ACES history in A; ACES on writeTexture.
HEAD: 160², 12 frames, tEnd 2, params 0.5. Swirling pastel clouds, pink ionised discs, dark knots, gold rims. meanL 0.578, stdL 0.185, meanA 0.025, frameMs 176. The low alpha is the volumetric coverage, not a blank frame.
MECHANISM INTERROGATION:
  tactic 2: a real HII region grows pillars on its bright rim and shoots a jet. Both are about the star positions the loop already walks.
  tactic 3: the loop already has the star centre, the radius, and the warped distance, then only paints the sphere and the reflection glow.
  tactic 6: C is linear colour history. Do not pack a mask into it.
RESCUES (not ideas):
  - Flow Speed and Color Speed multiplied absolute time (four fbm clocks, and the hue). The rates are now the JSON-default rates (flowSpeed 0.2 → 0.02, 0.03, 0.04, 0.05; colour 0.1). Each slider adds a bounded phase, with a different phase per flow layer so it still shears. At defaults the clocks match HEAD.
ADD:
  1. Elephant trunks — three dark radial columns outside each Strömgren sphere, pointing away from that star. They shadow the cloud and the photo behind them. The interior of the sphere stays the existing H-alpha disc.
  2. Herbig-Haro jet — one thin bipolar streak along a fixed axis of that same star, lit only where it still crosses cloud, starting at the ionisation front.
FORBID: another Beer–Lambert (the dust lane already is one), a new noise octave, a spring, replacing the candy hue
A PACKING: linear pre-ACES colour + alpha history; ACES on writeTexture only. Unchanged.
```

### fluid-grid-rgba-fluid

```
SHADER: fluid-grid-rgba-fluid
IDENTITY: a tile grid pushed, spun, and tinted by a pointer-stirred fluid, with pressure domes and audio slosh.
KEEP VERBATIM: grid size / viscosity / dye / decay; semi-Lagrangian advection; tangential stir; vorticity confinement; spun tiles; Faraday eigenmodes; pressure relief; Boussinesq sink; one-pixel grout; raw sim in A.
HEAD: 160², 12 frames, tEnd 2, params 0.5, audio 0. The checker sits in a square grid. Tiles are not displaced (the tank is still). meanL 0.335, stdL 0.148, meanA 0.872, frameMs 199. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a tiled wall has a recessed joint. The joint is already drawn; it does not yet sit below the tile, and it shears with the tile when the fluid moves.
  tactic 5: gridLine and lineWeight are the joint. uvOffset is the shear.
  tactic 6: A is velocity, pressure, dye. The groove is display-only.
RESCUES: none new. Pressure divergence, audio clocks, and the grout width were already repaired. No slider multiplies absolute time. This file stays display-referred and clamped: no ACES, matching its packing note. A filmic curve would grade the tiles the previous pass explicitly kept in display.
ADD:
  1. Recessed grout — the existing joint darkens toward its centre and keeps a thin lip, so the grid reads as a groove even with zero velocity.
  2. Grout pinning — the tile-face shift (velocity push) eases off inside that same joint. A still tank has zero push, so this term is a no-op until the fluid moves. The line is drawn in screen space, so the photo under the joint is what stays registered.
  3. Ceramic shade — a fixed upper-left light on the tile face, masked off the grout. Pressure relief still adds the fluid dome when pressure is non-zero. This is the shade you see while the tank is still.
FORBID: a second confinement, a new eigenmode, a spring, ACES on this display-referred grade
A PACKING: raw sim state (vel.xy, pressure, density). Unchanged. Display stays clamped, no ACES.
```

### spectrogram-displace-pass1

```
SHADER: spectrogram-displace-pass1
IDENTITY: pass 1 of the spectrogram displace — a scrolling log-frequency field (colour + magnitude) that pass 2 uses to tear the photo. The solo writeTexture is the source photo; the chain shows pass 2.
KEEP VERBATIM: freq range / time window / magnification / colour scheme; Hann sidelobes; peak-hold in C.a; live FFT bin ink; zoom-FFT lens (analysisY, shared with pass 2 — not edited); harmonic cursor comb; click impulse column; the four palettes.
HEAD field (dataTextureA, 160², 8 frames, tEnd 2, params 0.5): neon cyan over a magenta low band, vertical time streaks. Magnitude mean 0.175, std 0.129, range 0.025–0.699. Row means run 0.067–0.516. nan=0, frameMs ~300. writeTexture is the photo (meanL 0.408). The same field with audio 0.45,0.3,0.2 is identical: plasmaBuffer is never read. extraBuffer FFT bins are zero in this renderer, so the live-bin ink is silent here.
MECHANISM INTERROGATION:
  tactic 2: a spectrogram's low bins lag (group delay), and a 3-band level should lift low / mid / high rows, not the whole frame.
  tactic 4: Time Window is one scalar on the scroll. It already also sets the peak-hold.
  tactic 6: C.a is last frame's magnitude. Do not store display colour in A.
RESCUES (not ideas):
  - Time Window multiplied absolute time (`scroll = time * window`). The scroll rate is now the default 0.5 uv/s. The slider offsets phase and still sets the hold. The impulse column still moves at the window speed, because that speed multiplies click age, not absolute time.
  - `pow((frequency-4000)/2000, 2)` feeds a negative base into pow. Squared multiply instead.
  - `hash(time * 10) > 0.95` re-rolls a broadband pop, and the noise floor stepped every hash cell of `time * 100`. Both become a slow spatial drift.
ADD:
  1. Group delay — low rows (small log-frequency) lag the waterfall by up to 0.08 of the width. High rows lag less. The click column stays on screen x; it is an impulse, not a filtered bin.
  2. Plasma band-to-scale (§12.9K) — bass, mids, and treble each add magnitude in a log-frequency window (low / mid / high). Silence adds zero, so the default field does not brighten. Peak-hold keeps the hit. This is the plasma audio the file was missing; pass 2 already reads bass on its own.
FORBID: editing analysisY (pass 2 shares it), writing extraBuffer, scaling the scroll clock by audio, ACES on the raw field or on the photo copy (pass 2 already tone-maps the composite; A stays raw spectroColor + magnitude)
A PACKING: raw (spectroColor.rgb, magnitude). Unchanged.
```

### hybrid-sdf-plasma

```
SHADER: hybrid-sdf-plasma
IDENTITY: a posterized photo with a Sobel ink outline and a 45-degree halftone key plate — a press proof, not an SDF plasma. The JSON names still say plasma; the saved ids and the live roles stay.
KEEP VERBATIM: the four slider roles as the shader uses them (detail → dot size, colour speed → edge threshold, glow → posterize levels, quality → ink density); 45-degree screen and dot gain; Sobel hypot ink; paper tooth; plate misregistration; ink squash; press slur (bass); mechanical ghosting (mids); pointer vignette; full-range posterize.
HEAD: 160², 8 frames, tEnd 1.5, params 0.4,0.5,0.5,0.6. Halftone dots, dark contours, posterized discs, a pointer spotlight. meanL 0.290, stdL 0.196, meanA 0.428, frameMs 175. Not blank.
MECHANISM INTERROGATION:
  tactic 2: a press doubles (a faint second hit down the sheet) and scums the highlights when the form is wet.
  tactic 5: dist, inkDensity, and the tooth hash are already the dot and the paper.
  tactic 6: A and C are unused. Do not start a history for a still proof.
RESCUES (not ideas):
  - Paper grain was hash(uv * time * 0.001). The spatial frequency grows with uptime and the grain crawls. It is now a static hash of the pixel, like the tooth. The print no longer animates unless audio is present (slur and ghost already do that).
ADD:
  1. Print doubling — a second, lighter copy of the same dot, shifted along the feed axis the slur already uses. Ink density sets the gap. This is not the plate offset (that moves the whole key plate once) and not the ghost (that starves a region).
  2. Scum — sparse static pepper in the highlights, from the tooth hash, stronger with ink density, absent on the dots and the ink line.
FORBID: turning this back into an SDF plasma, a new screen angle, ACES (paper white and the ink are display-referred; a filmic curve would lift the black the posterize rescue just made honest), a spring
A PACKING: display RGBA, alpha = ink coverage. A/C still unused. No ACES.
```
