# BRIEFS — fork D (ferrofluid-spikes, liquid-warp) — written 2026-11-30 before any edit of the two WGSL files

## HEAD defects found first (SwiftShader, scratch copies only)

### ferrofluid-spikes
- `anisotropicSheen`: `exp(-2·TdotH² / ((NdotH+0.001)·rough))` has a POSITIVE exponent when `NdotH < -0.001`, so the sheen
  overflows (1e35 / NaN). A debug render shows `sheen > 1` exactly on the `NdotH < 0` pixels; the white dashes with black
  holes that make the "star" are this overflow. Rescue: no sheen below the half-vector horizon.
- `plasmaBuffer[1..8]` "per-band FFT" is dead (only index 0 is written). Rescue: engine FFT bins `extraBuffer[5..132]`.
- Spring in `extraBuffer[133..138]` is zeroed every frame, so `mousePos == rawMouse` and `magnetVelocity == 0` always.
  Rescue: delete the dead spring (pixel-identical).
- Audio multiplies absolute time (conveyor rate ← mids, eruption phase ← bass, lattice phase ← treble). A +0.01 audio change
  moves 0.00–0.01 % of pixels at t=1 but 2–5 % at t=600. Normals also use un-scaled time, so they slide off the height field.
  Rescue: phase rates from sliders only (identical at zero audio); audio keeps driving amplitudes.

### liquid-warp (catastrophic)
- Velocity diverges: `velocity *= stretch` (up to 1.72 per frame) plus an accumulator with 28× gain on the per-frame forcing.
  Zero audio, defaults: median |v| 0.0078 (frame 5) → 0.175 (f20) → 3.6e7 (f60) → 9e25 (f150) → NaN state and a BLACK
  frame by f300 (5 s). Broken since 978a8b3c (05-23); the only stable earlier version is a different (pointer-only) effect.
  Rescue, inside HEAD's design: principal stretch scales the sampling displacement, not the stored velocity; per-frame
  injection scaled so the 0.965 retention settles at a few times the forcing; loaded velocity clamped (also guards a foreign C);
  vorticity / anisotropy display gains re-fitted to the stable range so HEAD's vortex eye and threads still exist.
- `plasmaBuffer[1,4,7]` dead → FFT bins.

## Idea cards

```
SHADER: ferrofluid-spikes
IDENTITY: a black Rosensweig ferrofluid: hexagonal peaks and radial ribs rising round a pointer magnet, glossy metal light
KEEP VERBATIM: 3-wave hex lattice + radial ribs + gaussian envelope; conveyor; 3 eruption packets; click rings; 3-point GGX,
  sheen, rim, AO; Idea 1 valley pool; Idea 2 chrome tip bead; HDR history advected radially in C; premultiplied output;
  depth formula; Magnet / Density / Viscosity / Highlight roles
ADD:
  3. softbox wrap — the surface mirrors the studio's two strip lights (warm key upper right, cool fill lower left, the file's
     own light directions); only tilted spike flanks catch them, so each cone gets a curved glossy reflection. Weighted by
     the file's Fresnel-Schlick; Highlight Sharpness narrows the strip edges.
  4. hexagon→square core — above a second critical field the Rosensweig pattern reorders from hexagons to a square lattice
     (the observed hex–square transition). Local field = envelope × Magnet Strength, so the square core grows with the
     magnet and with bass; outer spikes stay hexagonal.
FORBID: springs, palette overlays, new click effects, iron-filing / particle motifs
A PACKING: pre-ACES HDR history RGBA (unchanged)
```
§12.1: (1) deepen kernel → pattern selection with field strength (idea 4). (2) one step further → a glossy black liquid shows
softbox reflections (idea 3). (3) promote → `normal` (4 extra lattice taps) barely reads in the dim GGX; `field` never picks
the pattern. (6) history → already used for viscous trails; no change.
Formula admission: no §12.2 row claimed; both are domain-native (reuses the file's F_Schlick and light directions).

```
SHADER: liquid-warp
IDENTITY: the photo flowing like liquid: curl-noise currents, a pointer vortex, click vortex rings, spectral stretch fringes
KEEP VERBATIM: 3 normalized curl-noise octaves; pointer swirl + pull with analytic Jacobian; bass centre rotation; depth-edge
  damping; RK4 backtrace; advected/k1 mix; click vortex rings; Cauchy-Green principal stretch; fold caustic; Idea 1 stretch
  threads; Idea 2 vortex eye; velocity-aligned chroma split; Brush Radius / Push Strength / Flow Decay / Swirl Factor roles
  (x warp scale, y turbulence, z stretch, w chroma)
ADD:
  3. vorticity confinement (§12.2D) — push velocity along N × ω toward the vortex cores the bilinear advection smears out, so
     eddies keep tight curls and the vortex eye has a core to sit in.
  4. refraction caustics — the liquid surface conserves light: where the flow map compresses area (|det F| < 1) the image
     brightens, where it spreads it dims. Uses the area Jacobian the strain tensor already computes.
FORBID: dye particles, palettes, display-history trails (A is raw state), replacing the noise forcing with a new solver
A PACKING: raw velocity.xy, displacement·6, vorticity-visual (unchanged; never tone-mapped)
```
§12.1: (1) deepen kernel → confinement counters semi-Lagrangian diffusion. (2) one step further → refracting surface focuses
light. (3) promote → `areaJacobian` only used near zero, `vorticity` only tints. (6) history → raw velocity neighbours in C
give the curl gradient for idea 3; packing unchanged.
Formula admission: §12.2D vorticity confinement (fluid family, operates on the stored velocity). Caustic term is domain-native.

## Amendments (made during implementation, before the final renders)
- liquid-warp Idea 3 replaced. Vorticity confinement drew periodic stripes at the stencil wavelength (768x432, step 6), a grid
  fingerprint at step 1, and would vanish at 1024 with a 1-texel stencil. New Idea 3, "Bernoulli surface gloss" (domain-native,
  no §12.2 row): a free surface sags where flow is fast (eta ~ -|v|^2/2g); a fixed upper-left light glints off the slopes of that
  height proxy, built from the same four stored-velocity taps. §12.1 (3)/(6): promotes the stored neighbours from tint to relief.
- ferrofluid-spikes Idea 4 replaced. The hex->square core was prototyped: the envelope and radial ribs hide the lattice, and the
  square mix showed only as two white blobs, not a square pattern. New Idea 4, "magnetic mound" (domain-native): field pressure
  domes the pool under the magnet; the analytic Gaussian slope joins the surface normal, height follows Magnet Strength. It also
  gives Idea 3's softboxes a curved mirror. §12.1 (1): deepens the surface the existing lighting already shades.
- Neither file claims a §12.2 row.
