# Batch 67 — Idea Cards

Written before WGSL edits. Branch `cursor/batch-67`. Date 2026-12-06.
Law: `docs/SHADER_UPGRADE_BATCH.md` §0, §2, §3b, §12.8.
`npm run upgrades:idea-usage`: Cauchy, Beer–Lambert, flare ghosts, Fresnel, inverse-square, thin-film, SDF curvature, step-count AO, domain twist, orbit trap are saturated. None of the additions below claim those rows. Clocks that multiply absolute time by audio are rescues, not ideas. Speed / pulse / spindle sliders stay `time * slider` because that slider's role is the rate (open call: a bounded offset would freeze the rate).

HEAD renders: `/tmp/batch67/head/` (SwiftShader, linear PNG, storage orientation). Notes filled after the renders, before the edits.

---

```
SHADER: electric-contours
IDENTITY: the photo drawn as equipotentials and field lines of two electrodes plus the cursor, with corona and sparks.
KEEP VERBATIM: Sobel edge; potentialAt / fieldAt of the two fixed charges and the cursor; equipotential sin(V) and field-line sin(angle); electrode discs; dielectric polarization (E·n on the photo edge); corona packets; click charges from ripples; saved params edge_threshold / glow_intensity / field_density / spark_speed; A = raw diagnostics (not display).
RESCUES (not ideas):
  - plasmaBuffer[2], [5], [7] are dead (only [0] exists). Band arcs and the extra charge terms read zero. Drive them from mids and treble on plasmaBuffer[0].
  - time * (rate + audio) on the arcs and the corona packet. Keep the constant rate; audio becomes an added phase.
  - depth was textureLoad at the working-size coord. Sample at uv with the non-filtering sampler.
MECHANISM: the kernel is a 2D electrostatic field on the photo's Sobel edge. A discharge technician would next name the leader that jumps the gap, and the fact that the anode and the cathode do not glow the same colour.
HEAD: field of spokes and rings, white core (meanL 0.50, stdL 0.35, no NaN). A leader drawn between the discs would sit inside that core.
ADD:
  1. Potential-sign tint — the existing edge colour is pulled toward blue on the positive side of the dipole and warm on the negative. The cyan/magenta mix stays underneath.
  2. Primary lines of force — a few thin bright lines at an integer multiple of the field angle, so they have no branch-cut seam. Density still follows the field-density slider. The dense contours stay.
FORBID: a second field solver, IQ palette, spring cursor, shockwave rings as the look.
A PACKING: raw field diagnostics in A (unchanged). Display is ACES on writeTexture only.
```

```
SHADER: rgb-distance-split
IDENTITY: the photo split into a rainbow fringe along one axis from the cursor, with grating copies and a defocused red/blue.
KEEP VERBATIM: 7-wavelength lateral colour; secondary-spectrum k+0.3k²; ±1 diffraction orders (red farther than blue); longitudinal defocus of R and B; Beer–Lambert transmission on alpha only; params split / angle / blur / deadzone and their roles.
MECHANISM: this is a lens. Seidel coma is the one-sided tail the split axis already points along. Petzval field curvature is the blur slider getting worse toward the corner, which that slider does not do yet.
ADD:
  1. Seidel coma tail — three taps stepping further along the existing rotSeparation, weights falling off, mixed in only outside the deadzone. One-sided. The rainbow fringe stays the subject.
  2. Petzval bowl — the existing blur amount grows with distance² from the cursor and caps at 0.02 uv, so corners soften and the axis stays the split axis.
FORBID: a new prism model, another Cauchy term, springs, replacing the 7 taps.
A PACKING: ACES display RGBA (unchanged, write-only).
FORMULA: neither row is in §12.2. Domain-native lens aberrations. "ghost" stays only in the kept ±1-order sentence.
```

```
SHADER: gravity-lens
IDENTITY: a point-mass lens on the photo — Einstein ring, shadow, inverted counter-image, photon ring, orbiting sub-halos.
KEEP VERBATIM: lens equation β = θ − θE²/θ; counter-image dim inside θE; photon ring at the shadow edge; sub-halo micro-lenses; point-mass magnification μ; Doppler limb on the 3-lobe disk; blackbody redshift; params mass / horizon(ring width) / accretion-labeled-z-as-chromatic / aberration-labeled-w-as-dark-matter. Do not rewire z: the shader uses it as chromatic split.
MECHANISM: μ today is a scalar gain. A strong lens stretches arcs tangentially. The accretion disk already drawn on the Einstein ring also has an inner edge.
ADD:
  1. Tangential arcs — two extra samples along the image-plane tangent, smear width from (μ − 1), mixed in where magnification is high and outside the counter-image.
  2. Inner-disk ring — a thin hot ring between the photon orbit and the Einstein ring, modulated by the disk lobe and the approaching limb that already exist. Dimmer than the Einstein ring.
FORBID: a new raymarched hole, a different metric, swapping z onto a new meaning.
A PACKING: raw lens fields (b, potential, ringGlow, |deflection|), no C reader. Unchanged.
```

```
SHADER: luma-magnetism
IDENTITY: iron filings aligned to the photo's luma gradient plus the cursor magnet.
KEEP VERBATIM: luma gradient field; bidirectional RK2 streamlines; clump width from |B|; held luma-signed pole; contrast pile; cancellation seam; polarity caps; params field strength / radius / filament density / depth layer.
MECHANISM: filings are a static sin of the line density. Real filings stand on domain walls where the magnetisation reverses, and they twitch in Barkhausen jumps. No C channel is free, so the twitch is a stateless spatial phase, not stored state.
ADD:
  1. Bloch wall — a thin bright line where luma crosses 0.5 inside the disc. That is the N/S boundary the polarity colour already implies.
  2. Barkhausen twitch — filament phase gets sin(time·1.15 + cell hash). The hash is per cell, the motion is the sine. Treble adds amplitude, not a factor on time.
FORBID: a new magnet solver, a spring in extraBuffer, ripples.
A PACKING: ACES display RGBA. C is not read. Unchanged.
```

```
SHADER: fractal-noise-dissolve
IDENTITY: a fractal-noise hole eaten through the photo, with a scorched rim, pinholes, cracks, and embers.
KEEP VERBATIM: domain-warped fbm mask; radius / edge / burn / scale params; heat-shimmer; scorch sepia; fractal pinholes and islands; char cracks; ember lift; click rings on the mask only.
RESCUES: the second fbm drifts with time * (1 + treble). Treble becomes an added offset so the rate stays 1.
MECHANISM: the front is a flame on paper. The orange edge has no blue pyrolysis base. The sheet does not lift.
ADD:
  1. Pyrolysis blue — a thinner band just inside the existing flame edge, cool blue, amount still owned by Burn Intensity.
  2. Ash curl — on the unburnt lip the photo is pushed a few pixels radially outward and darkened, one extra sample. The hole is still the fbm hole.
FORBID: a new fire sim, a palette swap, springs.
A PACKING: ACES display RGBA (unchanged).
```

```
SHADER: encaustic-wax-blackbody
IDENTITY: a photo under pooled wax, thickness read as temperature, mouse as a melt pool.
KEEP VERBATIM: 5×5 wax blur; fbm height and normal; cooling skin on waxDetail; tangent brush ridges; four-layer terraces; melt-front meniscus; blackbodyColor; params thickness / texture / melt radius / thermal intensity.
RESCUES: blackbody blue channel calls log(t − 1) with no guard. At the temperatures this shader actually reaches (t ≳ 1.5) the log is defined and the guard does not move pixels. It is there so a colder skin cannot go NaN.
MECHANISM: cooled wax grows a pale fatty bloom. Hot wax runs downhill from the pool.
ADD:
  1. Wax bloom — unmelted high-detail skin mixes a little toward a pale wax white. The melt pool stays clear of it.
  2. Gravity drips — a few noise lobes hang below the cursor (+v in an image shader) and extend meltFactor, so they heat and glow with the pool's own blackbody path.
FORBID: a new fluid solver, a second temperature model, rewiring thermal intensity.
A PACKING: ACES display RGBA (thermal colour is tone-mapped before the mix, as HEAD does; no second ACES).
```

```
SHADER: gen-plasma-mandala
IDENTITY: a dihedral plasma mandala — petal fold, diocotron ring, sheath, filament, X-point, density cavity.
KEEP VERBATIM: sector fold; plasma() trig sum; fbm detail; diocotron ring and vortex core; dihedral click pulses; petal-midline filament; Debye sheath; X-point; density cavity; params symmetry / spin / zoom / glow.
RESCUES:
  - spin_speed includes (1 + bass), then multiplies absolute time. Bass becomes an added phase. The spin slider still sets the rate.
  - treble spark is hash(uv + time), a new salt every frame. Replace with smooth noise at a slow drift.
MECHANISM: the filament is a current. Charges on it gyrate as beads. A hollow column has an inner surface as well as the outer ring.
ADD:
  1. Cyclotron beads — bright knots marching outward along the existing petal filament.
  2. Inner column — a dimmer ring at about half the diocotron radius, same azimuthal phase family, cooler tint.
FORBID: a different symmetry, replacing the trig plasma, a shockwave costume.
A PACKING: ACES display RGBA (unchanged).
```

```
SHADER: gen-solar-wind-ribbons
IDENTITY: a handful of magnetised plasma ribbons with a Parker lag, scalloped edges, flux-tube striations, and a flare where two ribbons cross.
KEEP VERBATIM: ribbonCentre Parker lag; nearest-segment distance; Kelvin–Helmholtz scallop; bestS / signed side striations with the far-branch fade; reconnection flare from pairwise overlap; params count / twist / speed / glow. Speed stays time * slider (the rate).
MECHANISM: the signed side is already computed and thrown away except as a striation coordinate. The heliospheric current sheet has a magnetic polarity. Alfvénic packets travel along the sheet.
ADD:
  1. Sector polarity — the two sides of each ribbon tint warm and cool from sign(bestSide). The ribbon hue stays the ribbon's own.
  2. Alfvén packet — one bright knot traveling along bestS, gated by the ribbon mask, so it rides the sheet instead of crossing it.
FORBID: a new ribbon generator, a starfield, replacing the segment search.
A PACKING: ACES display RGBA (unchanged).
```

```
SHADER: gen-sentient-plasma-silk-nebula-forge
IDENTITY: a raymarched silk of folded cylinders braided around a forge sphere, with an ion front.
KEEP VERBATIM: 4-fold abs cylinder SDF; braid-knot dents; sphere smin; fold-count ply; curvature sheen; step glow; ion front; mouse pull; params silk density / spindle speed / core glow / colour shift. Spindle speed stays time * slider (the rate).
MECHANISM: the cylinders are warp. A shuttle crosses them. A spun thread shows longitudinal filaments, which the helical braid knot is not.
ADD:
  1. Shuttle glint — a bright band traveling along the hit position, gated by the hit, so it crosses the silk that was marched.
  2. Filament striae — fine bands on the shading normal of a hit, added before the tone map. No extra map() calls (the march is already the cost).
FORBID: another SDF primitive, more curvature taps, a new creature.
A PACKING: ACES display RGBA (unchanged).
```

```
SHADER: gen-abyssal-ferrofluid-singularity
IDENTITY: a gyroid-displaced ferrofluid ball around a dark core, spikes worn by curvature, crevices darkened, mouse warp when held.
KEEP VERBATIM: sphere smin gyroid; spike-density scale; pulse scroll; iridescence mix; glow; step-count AO; curvature wear (tip light and crease); held magnetic warp; params as mapped. Pulse speed stays time * slider (the rate).
HEAD: one flat sheet, stdL 0.058, meanL 0.52, no NaN. The gyroid value is only 0..~0.3, so smin against it fills space and the ray hits a wall. The comment says "Gyroid Displacement" and the sphere never appears. That is a rescue, and it changes the picture: say so after the edit (percent of pixels, mean luma).
RESCUES: gyroid becomes a signed displacement of the sphere (amplitude 0.045). Spike-density slider still sets the gyroid frequency. March step ×0.8 because the displacement gradient is slightly above 1. Pulse speed stays time * slider.
MECHANISM: the magnet is the cursor (the warp already uses it). Spike faces that point at the magnet are the noses. Real ferrofluid sheds small beads on those tips. Both are shading; no extra solver.
ADD:
  1. Spike noses — specular preference for normals that face the cursor magnet (origin when the pointer is centred).
  2. Satellite beads — stable spatial glints (sines of position, not a per-frame hash) multiplied by the tip light.
FORBID: a new spike SDF, a particle sim, replacing the gyroid.
A PACKING: ACES display RGBA (unchanged).
```
