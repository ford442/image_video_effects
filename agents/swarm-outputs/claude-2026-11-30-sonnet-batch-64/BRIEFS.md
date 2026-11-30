# BRIEFS — sonnet/batch-64 (2026-11-30)

Combined Idea Cards. Each fork wrote its section before editing WGSL; later amendments are recorded inside the section.
Ten files: gen-relay-psychedelia, iridescent-oil-slick, gen-cosmic-web-filament, volumetric-cloud-nebula,
gen-luminescent-silica-diatom-swarm, gen-celestial-quantum-glass-dragonfly, ferrofluid-spikes, liquid-warp,
liquid_crystal_birefringence, gen-topological-phase-weave.

---

# BRIEFS — fork A (written before any WGSL edit)

## gen-relay-psychedelia

SHADER: gen-relay-psychedelia
IDENTITY: a slowly warping six-fold kaleidoscope of pale psychedelic dye with liquid-light-show oil cells.
KEEP VERBATIM: relay chain order (motion → warp → symmetry → field → palette → feedback → composite); frozen utilities;
`finalComposite`; 3-level domain warp + curl octave; 6-fold fold; field/ridge/seam; both palettes; oil level set (0.52),
meniscus, lens rim; drag striations; directional trail smear; param roles x warp / y saturation / z hue / w trail echo;
held mouse pulls warp and fold origin; A = ACES display RGBA.

§12.1 interrogation
1. Deepen the kernel: the oil level set is a flat sticker — a real drop on a projector dish is a thick lens with a lit side
   and a shaded side.
2. One step further: oil pinching apart under surface tension never leaves a clean edge; it sheds rows of small round
   daughter beads along the meniscus (Plateau–Rayleigh break-up).
3. Promote an intermediate: `oil - 0.52` (signed distance proxy to the interface) is computed and only used for a line.
   It is both a band mask (for beads) and a dome height whose slope gives a normal.
6. History: C is already the echo trail; nothing new is asked of it.

ADD
  6. Satellite bead lace — round daughter droplets just outside each oil meniscus: jittered lattice on the dish (screen
     space, turning with the fold), only the bead centre sent through the warp to test the shed band; complementary oil dye,
     dark meniscus ring, one lamp pinpoint. (domain-native: surface-tension break-up; no §12.2 claim)
     Revised after review: the first lattice lived in warped space and drew jagged slivers.
  7. Drop-dome lamp optics — one extra tap of the oil field toward the lamp gives the slope of the dome: bright caustic
     crescent inside the rim on the far side, shaded crescent on the lamp side. (domain-native; no §12.2 claim)
FORBID: click ripples, springs, new palette, anything outside the relay chunks, thin-film colour (that is the oil slick).
A PACKING: ACES display RGBA (unchanged).

Rescues found on HEAD (not ideas): `time * timeScale(audio, LFO)` and `time * (1 + heat(bass))` and `sin(time*(2.2+0.6*bass))`
wind phase with absolute time; `fract(hue + drift)` flashes the frame near slider ends; held pointer mirrored vertically,
not aspect corrected, and the fold origin orbits the cursor because the spin is applied before the offset.

## iridescent-oil-slick

SHADER: iridescent-oil-slick
IDENTITY: busy marbled thin-film rainbow of oil on water, full frame.
KEEP VERBATIM: simplex flow + 5-octave thickness; hex cells, Marangoni ridges, dewetting microlenses; 8-wavelength film;
black-film finger push + rim and its A.a sentinel memory; click surfactant fronts; upstream sheen advection; hue rotation
role of Color Shift (and its slow time drift); param roles; A rgb = pre-ACES display, a = 4 + push; ACES fit.

§12.1 interrogation
1. Deepen the kernel: the film model stops at "thin = black". A real slick on water also has places with no film at all.
2. One step further: a retracting film piles its oil into a thick rim at the contact line; open water between films
   carries capillary ripples that the film itself damps (Marangoni damping — why oil calms water).
3. Promote an intermediate: `finalThickness` already marks where the film is about to rupture, and click surfactant /
   surfactant thinning already lowers it — both are thrown away after the colour lookup.
6. History: sheen advection already carries C.rgb; windows ride it unchanged.

ADD
  6. Dewetted windows with a retraction rim — holes nucleate where the broad flow field peaks (smooth, so they stay
     round), surfactant opens them; around each, the film heaps up and drains down the Newton series (ordered colour rings)
     into dim blue-grey water. (domain-native)
  7. Marangoni-damped capillary rings — only on the open water, crests parallel to the contact line, amplitude dying to 0
     at the oil; faint. (domain-native)
     Revised after review: near-black windows read as stickers, three plane-wave trains read as bars and dots.
FORBID: springs, new click effects, palette swaps, a second thickness noise.
A PACKING: unchanged.
Formula admission: neither file takes a §12.2 row (reserved rows not used).

Rescue found on HEAD: the hue-rotation matrix is passed column-wise from row formulae (transposed): grey 0.5 maps to
(0.99, 0.54, -0.03) at 90°, blue collapses at Color Shift 0.25–0.5 and the slow time drift tints the whole slick.

---

# BRIEFS — fork B (written before any edit to public/shaders)

Diagnosis below was measured on scratch copies only (`<S>/b/v/`).

---

## SHADER: gen-cosmic-web-filament

IDENTITY: a fast-evolving, psychedelically coloured Voronoi cosmic web — thin glowing strands around dark voids, a pointer void well.

KEEP VERBATIM: voronoi3D filament = 1/(F2−F1); warp chain (Zel'dovich, spiral, domain warp, quaternion rotation, Klein);
Apollonian gate; striation; cosmicPalette; quasar junctions; walls; galaxy beads; CMB/SZ backdrop; weak-lensing galaxies;
feedback + channel-offset taps; ACES; four param roles (Warp Strength, Filament Density, Evolution Speed, Void Pull);
click shocks; A = ACES display RGBA.

HEAD defects (measured):
- R1 the web is invisible. `structDensity` is 0.000 in every pixel at t=4 and t=17 (debug dump: voidSDF 2.9–4.1, then ~13.6, while
  the mask is `smoothstep(-0.1,0.1,-voidSDF)`). Inverted since bb26e6f1 (06-28); before that structDensity = filDensity. Quasar
  junctions, beads, tempGrad, glow and alpha (mean 0.06) are all dead; what shows is walls + CMB + lensing dots.
  Flipping the sign alone saturates (filDensity median 1.06 → flat sheet), so the strand term also needs a real ridge:
  micro-detail moves from an additive floor to a modulation of the ridge.
- R2 per-pixel confetti: `age/metal = fract(sin(v*100)*43758)` hashes a continuous distance → white-noise hue per pixel.
  Replace with the already-computed smooth fields (fbmDetail, mf, noise3). No added cost.
- R3 motion speeds up without bound: the rotation is applied to a point whose z drifts with time, so per-frame change grows
  (1/60 s: pixels moving >0.1 = 52% at t=4, 80% at t=60). Rotate about the drift centre.
- R4 pointer well, halo and click shocks are vertically mirrored in generative present (use 1 − y).
- R5 treble multiplies absolute time in hue, striation and quasar pulse (phase jumps) → bounded offsets.

§12.1: (1) kernel — F2−F1 finds strands; the next-better description of the same tessellation is F3−F1, which finds its vertices.
(2) physics — matter drains along filaments into those vertices; clusters of hot gas sit there. (3) promote — voronoi3D computes
all 27 distances and discards the third. (6) history — already used for trails; nothing new.

ADD:
  5. Cluster nodes: hot intracluster gas where F3−F1 → 0, blue-white, soft inverse-square core (§12.2F Soft inverse-square).
     Native: galaxy clusters are the nodes of the cosmic web.
  6. Cold-stream infall: knots travel along the strands into the nodes (wavefronts of F3−F1 + t, masked by the strand).
     Native: accretion along filaments; domain idea, no §12.2 row.
FORBID: new geometry, springs, ripple restyle, palette swap.
A PACKING: ACES display RGBA (unchanged).

---

## SHADER: volumetric-cloud-nebula

IDENTITY: a warp-flight through raymarched emission clouds — cosine nebula colours, dark cores, light echo, streaking stars, trails.

KEEP VERBATIM: 5-octave value fbm; cosine nebulaColor and its index (radius + HEAD density); Beer–Lambert march, 60 steps; orbit
camera; echo shell, absorbing cores, star streaks, silver lining, virga; treble ion flashes; advected trail; ACES;
params x density, y colour shift, z distance, w extinction (+ flow); A = ACES display RGBA.

HEAD defects (measured) — white frame (meanL 0.955, stdL 0.004), three stacked causes:
- N1 silver lining and virga (17 Oct) are added per step without step opacity (≈ +2 radiance).
- N2 shader `pow(ACES, 0.4545)` on top of the engine's gamma (double encode).
- N3 density = fbm − 0.3 while fbm is 0.48 ± 0.09: 98% of the volume is fog, so there are no clouds (still flat after N1+N2,
  stdL 0.019; every earlier revision was flat or blown out, so there is no good revision to restore). Raise the optical-density
  threshold and gain; keep HEAD's density for the colour index so nebulaColor maps as before.
- N4 bass scales absolute orbit time (camera jumps radians per beat) → bounded angle offset; streak length still follows bass.
Cost: noise3d builds a vec3 hash and uses only .x → scalar hash, same value, pays for the ideas.

§12.1: (1) kernel — single-scatter march with grey extinction; next-better is wavelength-dependent extinction and a real light
source. (2) physics — dust dims blue first, so stars and deep gas behind dust redden; the star behind the V838 Mon echo lights its
own reflection nebula. (3) promote — accumulated optical depth is only used for alpha. (6) history — trails already; nothing new.

ADD:
  6. Interstellar reddening: per-channel Beer–Lambert transmittance (blue extinct most) on deep gas, sky and stars
     (§12.2F Fresnel/HG/Beer–Lambert row).
  7. Embedded source star: its steady light scatters off the dust — forward-peaked Henyey–Greenstein phase with a soft
     inverse-square falloff, blue reflection nebula + the star seen through gaps (§12.2F rows: same HG/Beer–Lambert row,
     Soft inverse-square).
FORBID: new noise layer, camera redesign, saturation grade, extra density samples per step.
A PACKING: ACES display RGBA (unchanged).

Formula admission: both rows per file consume quantities already computed (F distances; step optical depth, ray, radius); no new
state or bindings; deleting an idea leaves HEAD's mechanism intact.

---

# BRIEFS — fork C (gen-luminescent-silica-diatom-swarm, gen-celestial-quantum-glass-dragonfly) — written before any WGSL edit

## SHADER: gen-luminescent-silica-diatom-swarm
IDENTITY: a forward flight through a lattice of porous, lidded glass diatoms with glowing cores, linked into chains.
KEEP VERBATIM: `map()` domain repetition (cell = 2/density), per-cell rotation, Voronoi pore shell, glowing core, the five
named ideas (chain linking spines; chlorophyll fluorescence; epitheca/hypotheca girdle + copulae; MacDonald–Pfitzer size
generations; core light through pores), pointer light/warp, click phototaxis rings, 6% C trail, four param roles.
ADD (2):
  6. Centric valve ornament — radial costae ribs that fork toward the margin, areolae rows between them, a hyaline central
     area and a marginal ring of strutted processes, on the two valve faces (local pervalvar ±y). Shading only, on the
     rotated cell-local point `map()` already builds. Footprint-faded so far cells do not moiré.
  7. Binary fission — a hashed minority of frustules is dividing: the girdle elongates (new hyaline copulae bands appear in
     the stretched section), a cleavage furrow pinches the middle where the two new valves are laid down (silica glow), and
     the core splits into two daughter cores. Same SDF with the elongation operator; stateless slow cycle per cell.
FORBID: springs, IQ palettes, thin-film wash, new primitives outside the frustule, any new state.
A PACKING: ACES display RGBA in A (unchanged); C read as 6% trail.

§12.1: (1) deepen kernel: pore shell → next real level of frustule morphology is the radial rib/areola ornament.
(2) one step further: the file models size diminution (a consequence of division) but never shows division — idea 7.
(3) promote intermediate: `q` (cell-local rotated point) and `R0` are computed then dropped → idea 6 reads them at the hit.
(6) history: the 6% trail already exists; neither idea needs more.
Formula admission: none from §12.2 (both domain-native). Idea 7 uses the standard SDF elongation operator.

Rescues planned (prove on HEAD): (a) pointer light/warp and click rings vertically mirrored (generative present is y-up);
(b) camera flies exactly in the x=0 / y=0 lattice gap planes → full-height dark seam at screen centre: offset the camera by
a fixed fraction of the cell (clear of frustules and spines); (c) `normalize(0)` guard at the held pointer pixel.

## SHADER: gen-celestial-quantum-glass-dragonfly
IDENTITY: a glass dragonfly seen from behind, two iridescent flapping wing pairs, in a blue plasma storm with pollen and
wingtip vortex rings.
KEEP VERBATIM: wing/body SDF (flap, nodus torsion, KIFS carve, pterostigma bulge, flutter), 90° counter-stroke, tail,
mouse vortex warp (strength 2, falloff e^-2r), camera, fog march, Cauchy thin film, core photon emission, hex compound eye,
decoherence static, pterostigma/nodus glow, ocelli, muscle striations, 6% C trail, spring ω = 8.5 and bank = vel.x·0.35,
four param roles.
ADD (2):
  8. Reticulate wing venation — longitudinal veins fanning from the wing root (costa, radius, radial sector, media,
     cubitus, anal) plus a polygonal cross-vein cell mesh, drawn in the wing's own flapping coordinates; cell density from
     `Fractal Density` (HEAD's slider does nothing: the KIFS carve's zero set does not depend on it). Footprint-faded.
  9. Fresnel glass membrane — the cells between veins transmit the plasma storm behind the wing; reflectance follows
     Fresnel–Schlick with F0 = ((n−1)/(n+1))² from `Refraction Index`, so wings turn mirror-like at grazing angles. The
     thin-film term (reflection) stays on top; veins stay opaque.
FORBID: new creature parts, re-orienting the camera, replacing the thin film, new palettes.
A PACKING: ACES display RGBA (rgb unchanged); only rescue state uses the `.a` of 6 texels of row 0 (never read as colour).

§12.1: (1) the "fractal venation" carve → a real vein network is the next-better approximation of dragonfly venation.
(2) a glass wing that Cauchy-disperses must also transmit and Fresnel-reflect. (3) wing-local `p_w` and `fog_col` are
computed then dropped → ideas 8 and 9 consume them. (6) C.a is written and never read → free for the spring rescue.
Formula admission: Fresnel–Schlick (§12.2F, reserved row) for idea 9: this shader is glass; it consumes the existing normal,
view vector, refraction slider and fog. Idea 8 domain-native.

Rescues planned (prove on HEAD): (a) spring/velocity bank dead — extraBuffer[133..138] is zeroed every frame, so
`mouseVel` is always 0 (moving-pointer render identical to a bank=0 copy): move state to C.a of row-0 texels with a
sentinel; (b) wing phase = absolute time × (1 + 0.5·audio) → at t≈600 a 0.01 bass change moves 23% of pixels: make audio a
bounded phase push; (c) pointer mirrored vertically; (d) `Fractal Density` dead (1 vs 8 moves 0.08% of pixels) — given a
visible job by idea 8.

---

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

---

# BRIEFS — fork E (sonnet/batch-64): liquid_crystal_birefringence, gen-topological-phase-weave

Written before any WGSL edit. HEAD defects below were reproduced on HEAD copies (`<S>/e/lcp_*.wgsl`, `pwp_*.wgsl`).

## 1. liquid_crystal_birefringence

SHADER: liquid_crystal_birefringence
IDENTITY: the source photo seen through a twisted-nematic cell between polarisers: wavelength-split interference colour, a Maltese
cross at the pointer defect, double-refraction ghosting, slow switching.
KEEP VERBATIM: slider roles (thickness 0.5–1.5, twist 0–2π across x, Δn 0.1–0.3, voltage); `rotatePolarization` Mueller form;
650/530/460 nm retardation; Newton hue mix; Malus analyser; conoscopic isogyres + melatope rings; e-ray walk-off; asymmetric
Frederiks lag through C; click voltage fronts; vignette; A packing.
ADD (2):
  5. Williams electroconvection domains — where the local field exceeds a threshold, the director rolls into parallel convection
     cells across the rubbing axis (x). Roll period scales with the cell gap (Cell Thickness); each roll is a cylindrical lens,
     so the photo ripples and alternate bright focal lines appear; far above threshold the rolls break up (dynamic-scattering
     onset). Driven by the effectiveVoltage the file already computes (Voltage, pointer, held, clicks, bass kick).
  6. Grandjean–Cano disclinations — a real twisted cell cannot hold an arbitrary twist: it relaxes toward whole half-turns
     (Grandjean zones), and the zones are separated by thin disclination lines where the twist jumps. Reshapes the existing
     localTwist into terraces and draws the line where it crosses (n+1/2)π. Second-order of the Twist Angle slider.
FORBID: new cursor springs, IQ palettes, added shockwave rings, a second LC "mode", replacing the Mueller math.
A PACKING: ACES display RGBA × vignette (unchanged). C read = history colour, decoded to linear before the lag mix.

§12.1: (1) kernel = per-channel Mueller retarder; next-better = quantised twist (Cano) rather than a free ramp.
(2) physics one step further = electrohydrodynamic instability above the Frederiks threshold (Williams, 1963).
(3) promote `effectiveVoltage` (computed, only used to thin the cell) → roll excess; `localTwist` → zone index.
(6) history already owned = lag; no new use of it.
Formula admission: none of the reserved rows (Snell/Airy/orbit trap/flare) fits better than the two domain-native ideas.

HEAD defects → rescues (no param/packing change):
 R1 A holds ACES output and C is fed straight back into the linear lag mix, then ACES again. ACES iterated has two attractors
    (~0.73 and 0): 1 frame meanL 0.199 → 200 frames 0.548 (grey wash) with posterised magenta/yellow/red blobs. Decode C
    (vignette divide + exact ACES inverse) before the mix.
 R2 spring in extraBuffer[133..134] is zeroed every frame and written by pixel (0,0) while other workgroups read it: with the
    history removed HEAD shows hard 16×16 tiles that used mouse (0,0). Use the live pointer.
 R3 "8-bin" fringe reads plasmaBuffer[1..8] (never written) → read 8 bands from the engine FFT bins extraBuffer[5..132].
 R4 director blend mixes a half-angle vector across the atan2 cut → horizontal seam left of the pointer; held analyser angle is
    lerped through the same cut → second seam. Blend the defect in doubled-angle (nematic) space; blend analyser transmissions.
 R5 retardation cosines give negative linear colour into ACES (maps bright) → clamp ≥ 0.
 R6 alpha can reach 1.21 → clamp.
Noted, not changed: `length(schlierenTexture())` is always 1, so the "schlieren overlay" is a constant blue lift.

## 2. gen-topological-phase-weave

SHADER: gen-topological-phase-weave
IDENTITY: iridescent nematic director weave (LIC threads) with ±1/2 defect cores, comet/trefoil glyphs, orbiting defects.
KEEP VERBATIM: 8-defect orbit layout and charges; Frank anisotropy; LIC kernel; order-parameter coherence; glyphs; splay/bend
tint; iridescent map; slider roles (density, mobility, perturbation, saturation); A packing.
ADD (2):
  6. Defect-pair nucleation and annihilation (Kibble–Zurek): ±1/2 pairs are born at a point, separate, then attract and
     annihilate with the nematic square-root law (separation ∝ √(t_a − t)); an elastic-energy flash ring leaves the
     annihilation point. Total charge stays zero, so birth and death are seamless in the field. The JSON description already
     claims creation and annihilation; HEAD never does either.
  7. Isotropic–nematic coexistence (REVISED after coordinator review: the first version thresholded the domain noise into
     large flat halo-rimmed blobs that read as stickers and hid the central defects). Small melt droplets, one per cell of a
     warped drifting lattice, kept to the periphery (about 5–10 % coverage), each on its own cycle: nucleate, grow, shrink on
     R ~ sqrt(t_end − t). Inside, the weave is seen through a small lens and fades into extinction toward the centre; a
     hair-thin meniscus; threads anchor tangentially. Bass (order parameter) and the held field shrink them.
FORBID: crossed-polariser brushes (that is the other fork-E file's mechanism), springs, ripple shockwaves, new palettes.
A PACKING: ACES display RGBA (unchanged), C read as colour trail.

§12.1: (1) kernel = charge-sum director; next-better = time-dependent charge population (pairs). (2) one step further =
annihilation kinetics and I–N coexistence at the transition the shader is named for. (3) promote `breath`/`autoOrder` → phase
boundary. (6) history = existing max-trail; the flash ring and moving cores leave their own trail through it.
Formula admission: no §12.2 row needed.

HEAD defects → rescues:
 R1 `mix(perturbAngle, atan2(p−mouse), w)` lerps angles that jump by π/2π → hard axis-aligned block seams around the pointer at
    defaults (gone when w = 0). Blend in doubled-angle (nematic) space as an offset from perturbAngle (w = 0 → HEAD exactly).
 R2 glyph and singularity glow switch tint at the nearest-defect bisector → straight hard edge. Fade both to zero there using
    the second-nearest distance.
 R3 pointer defect is vertically mirrored in generative present → use 1 − mouse.y.
 R4 mids multiply absolute time in the defect phase: at t=600 a 0.03 change of mids re-randomises the frame (mean |Δ| 62/255).
    Keep HEAD rate from the slider only; mids become a bounded phase offset (audio 0 identical to HEAD).
 R5 chromatic offset can push blue below 0 before ACES → clamp. (Feedback space mismatch measured separately; see NOTES.)
