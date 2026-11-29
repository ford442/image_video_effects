# sonnet/batch-58 — BRIEFS (forks A–E concatenated)

---

# BRIEFS — fork A (sonnet/batch-58). Written before any WGSL edit.

## Shared HEAD findings
- Forge: slider sweep (x/y/z/w 0..1), t = 1.3 / 4 / 17, held pointer: all live, no NaN. `MAX_STEPS` 120 → 500 changes 0.0% px, so no unconverged-march defect. No rescue.
- Labyrinth: (a) pointer HELD scales the warped domain by `1 + my*0.5` (0.5..1.5) but `map()` does not divide the distance by it: at (0.8, 0.9, held) 16.8% of pixels hit with d < −0.002 (overshoot into glass) vs 1.0% unheld. Rescue candidate (held state only). (b) ~1.5% of pixels exhaust 100 steps and fall to sky alpha 0.3 (dotted holes when composited). Left as is unless cheap. (c) The solid dark blob at t=11.3 / ior=1 is a real hit with a very long absorbing interior path — Beer-Lambert behaving, not touched.

## SHADER: gen-crystalline-nebula-weaver-forge
IDENTITY: a hollow ball of small folded-KIFS crystals around a pulsing forge core, hung in blue nebula haze with woven gold threads.
KEEP VERBATIM: KIFS folds/rotations/iteration mapping; void 1.5; core + `coreState()`; threads; refraction + Cauchy; fold-count tint; step AO; the four param roles; A = ACES display RGBA (C unread).
MECHANISM INTERROGATION
- t1 (deepen the kernel): the nebula term approximates gas glowing near surfaces with one fixed blue — it ignores that the gas is lit by an ionising source (the core).
- t2 (physics one step further): a hot source inside gas makes a Strömgren sphere (ionised inside, neutral outside) whose radius grows with source output and shrinks with gas density; a source that pulses drives a pressure front into the medium, and stressed crystals give off light (piezoluminescence).
- t3 (promote an intermediate): `coreState()` already has the pulse and `rate`; the march already has `length(p)` and the nebula sample at every step; the hit has fresnel.
- t6 (history): C unread; stays unread.
ADD (2):
  1. Strömgren ionisation zoning of the EXISTING nebula accumulator: inner gas takes [O III] teal, a thin shell at the ionisation front takes H-alpha rose, gas outside keeps the HEAD blue. Radius ∝ cbrt(core output) / density^(2/3) (Nebula Density keeps its role, now also compresses the ionised bubble).
  2. Piezoluminescent pressure front: each core beat (same `rate` as the pulse, launched at its peak) sends one spherical front outward; crystals it crosses emit cold violet-white light and the gas brightens in the shell. Bass strengthens it.
FORMULA ADMISSION: no §12.2 row claimed; both domain-native, consume values the file already computes, no state/param. Deletion test: remove both → HEAD forge; keep only them → not recognisable (they are colour/light on the existing gas and crystals).
OPTIMISATION (pure, to pay for the ideas): the two KIFS rotation matrices are loop-invariant; hoist them out of the loop (bit-identical).
FORBID: starfields, ripple overlays, palette swap, new geometry.
A PACKING: ACES display RGBA (unchanged).

## SHADER: gen-chromodynamic-glass-labyrinth
IDENTITY: an endless lattice of counter-rotating hollow glass cubes with prismatic refraction, ridden from inside.
KEEP VERBATIM: warp_p / cell repetition / smax box−sphere; parity spin + per-cell ior and radius; interior march + Beer-Lambert; Cauchy; Schlick entry/exit; reflection march; camera rescue; four param roles; A = ACES display RGBA.
MECHANISM INTERROGATION
- t1: shading approximates cut glass with face normals only; edges (where cut glass actually flashes) are not treated differently.
- t2: "chromodynamic" light inside a lattice: colour charge is confined — three charges held in tubes along the frame; seen through glass they refract and disperse with it.
- t3: the interior ray (entry p → exit q, per wavelength) is computed and only its length and exit phase are used; the cube-frame edges are where the glass survives the sphere subtraction.
- t6: C unread; stays unread.
ADD (2):
  1. Colour-confinement flux tubes: a thin filament runs along each cube-frame edge inside the glass (local cell coords, same rotation as `map()`), one charge colour per edge axis (parity swaps the cycle), pulses running along it. Evaluated analytically on each wavelength's interior segment (closest approach), so it refracts/disperses with Refraction Index and Dispersion and is dimmed by the same Beer-Lambert. Mids brighten.
  2. SDF curvature bevel flash (§12.2E "SDF curvature"): 6-tap Laplacian of `map()` at the hit; convex cut edges (box bevels, sphere rims) get a polished-edge glint from the existing reflection vector, spectrally tinted, treble lifts it.
RESCUE: divide `map()` distance by the held-pointer warp scale (exact world distance; identical when not held).
FORMULA ADMISSION: SDF curvature — family E, consumes `map()` at an existing hit, deletion test passes. Flux tubes: domain-native.
FORBID: scanlines, thin-film restyle, springs, new primitives in the SDF (filaments are emission only).
A PACKING: ACES display RGBA (unchanged).

---

# BRIEFS — fork B (gen-biomechanical-neural-mycelium, neural-raymarcher-gabor) — written BEFORE any WGSL edit

HEAD copies + harness outputs: `<scratch>/b/` (`myc_head.wgsl`, `gab_head.wgsl`, `sweep.sh`, `diff.py`).

## HEAD check (measured before editing)

- mycelium sliders (256x144, min→max, % px > 2/255): p1 100, p2 52.8, p3 91.3, p4 89.3. All alive.
- gabor sliders: p1 12.2 (zoom speed 0.5..1, weak but alive), p2 100, p3 100, p4 99.2.
- **mycelium defect R1: pointer mirrored vertically.** Generative present shows storage row 0 at the screen bottom, mouse y is top-down. HEAD maps mouse.y=0 to world +y (storage row 0 = screen bottom) in both the held lattice pull and the synapse point. Proof (held vs idle, 384x224): pointer at y=0.1 changes the DISPLAYED bottom (change centroid 0.73, 0 = top); pointer at y=0.9 changes the top (centroid 0.27).
- mycelium unconverged rays (not shaded as hits, so no speckle): 0.2 / 3.1 / 10.2 % of pixels at density 0 / .5 / 1. Left alone.
- thin-strand break-up = HEAD's ±0.05 sine distortion applied to 0.02-radius fibres plus sub-pixel radius far away. Design/look call, left alone.
- gabor: no new HEAD defect found that I can prove on the harness. Open items only (fog polarity and zoom sawtooth from batch-53; pointer-angle atan2 jump across the left half-line).

---

## SHADER: gen-biomechanical-neural-mycelium
IDENTITY: a flight down a twisting lattice of green bio-metallic nodes and wandering fibres with pulses running along them.
KEEP VERBATIM: lattice repetition, camera axis/twist, hyphal jitter, action-potential packets, cursor synapse firing, anastomosis bridge placement (hash gate > 0.7, anti-diagonal, radius 0.03), septal cross-walls, sine distortion, march, glow accumulation, 4 slider roles, ACES, alpha, depth, A = display RGBA, C unread.
RESCUE: R1 pointer y (above). Idle default picture unaffected.
ADD (2):
  1. **Apical tip growth (autonomous reconnection)** — each existing bridge now has its own cycle: a hypha grows from its origin node toward the neighbour with a swollen, glowing Spitzenkörper tip, fuses (the receiving node flashes), holds, then autolyses back. Native: the catalog description promises fibres that "autonomously reconnect"; HEAD's bridges are static.
  2. **Cytoplasmic streaming** — dark organelles and bright vesicles visibly stream along inside the hyphal walls on hit surfaces, direction hashed per strand, packets brighten them. Native: shuttle streaming is the visible signature of a live mycelium; uses the strand coordinate `Scene.along` the septa already carry.
FORBID: new springs/ripples/IQ palette, a new creature/fruiting body, second march.
§12.1 — T1 deepen kernel: bridges are capsule SDFs; giving their length a state is the next step of the same SDF. T2 physics one step further: hyphae grow only at the apex, with a vesicle supply centre there; cytoplasm streams toward it. T3 promoted intermediates: pair hash (gate only at HEAD) drives phase; `along` drives streaming. T6 history: A/C unused, growth is stateless from time.
§12.4: no §12.2 row used.
A PACKING: unchanged — ACES display RGBA, C unread.

---

## SHADER: neural-raymarcher-gabor
IDENTITY: the photo seen through the 5-shell neural march with a four-orientation Gabor bank over it, palette-coloured by orientation; alpha = dominant orientation magnitude.
KEEP VERBATIM: march/chroma/fog/rim, 4 orientations + pointer/camera rotation, freq 0.125, sigma = mouse x, gain = mouse y, quadrature energy, divisive normalisation, phase colouring, surround suppression, activationVis blend, ACES, alpha, depth, A unused.
RESCUE: none.
ADD (2):
  1. **Contour spike trains** — each orientation channel sends pulses along its own contour tangent (perpendicular to the carrier), weighted by the channel's normalised energy, duty widening with energy (rate code). Edges become axons with activity travelling along them. Native: header promises Gabor responses that "highlight connection directions"; HEAD only tints them.
  2. **Junction somata (end-stopped cells)** — where Gabor energy is high but orientation coherence is low (corners, crossings, blobs, line ends) a soma fires with a soft warm pulse. Coherence = |doubled-angle vector of the four energies| / their sum (§12.2A **Structure-tensor orientation** row, owned by fork B, applied to the Gabor energies instead of a gradient tensor). Gives the "neural network" its cell bodies from the photo's own geometry.
  Both are scaled by Activation Visualization, so 0 = HEAD photo path.
FORBID: elongated envelope, extra taps, springs/ripples, replacing palette, alpha changes.
§12.1 — T1: coherence is the next statistic of the same orientation vector. T2: V1 hypercomplex cells fire at line ends/corners; activity propagates along horizontal connections between co-oriented cells. T3: `energy4` and `normW` (used for colour only) drive both. T6: A unused.
§12.4: row family match (orientation filtering file), operates on existing quantities, no new fetches; deletion test passes both ways.
A PACKING: unchanged — A unused, C never read.

---

# BRIEFS — fork C (accretion forge, supernova core). Written before any WGSL edit.

## gen-astral-plasma-accretion-forge

HEAD findings (384x224; `<scratch>/c/s1.png`, sweep table):
- Framing: camera `(0,2,-4)` looks straight along +z, never at the origin, so the disk centre sits at 87.5 % of the frame height at every time (orbit rotates camera and ray together). Half the disk is off screen; meanL 0.036.
- `pow(length(p.xz) - 1.6) * 3.2, 2.0)`: negative base for r < 1.6 (undefined on real GPUs; SwiftShader squares it).
- Core Density moves 3.7 % of pixels (extinction only).

Interrogation: (1) the march approximates a null geodesic by a straight line; the next-better operator is the bent photon path. The file already uses the critical impact parameter 2.598 x 0.2 for its photon ring, so rs = 0.2 is fixed by HEAD. (2) Inside the innermost stable orbit gas cannot circle: it spirals in. HEAD leaves r < 1 empty. (3) `bImp = |ro x rd|` is computed and used only for glows: it is the conserved angular momentum the deflection needs. (6) C unread; none added.

IDENTITY: noisy Keplerian-twisted blackbody torus, red-orange, around a small black horizon with a bright photon ring and polar flares; auto orbit, drag orbit.
KEEP VERBATIM: torus SDF + fbm + two-phase shear + flare smin; 80-step volumetric march; dust lanes; redshift; Rossby knots; Doppler beaming; bloom / flare glow; reconnection knots; photon ring; auto orbit and drag orbit; Core Density / Accretion Spin / Flux Intensity / Core Temp roles; ACES; A = ACES display RGBA.
RESCUE (not ideas): aim the camera basis at the hole; square instead of pow(negative); Core Density also scales emission, factor exactly 1 at 0.5.
ADD:
  1. Schwarzschild ray bending (domain-native): `dv/ds = -1.5 rs h^2 x / r^5` along the march, h from the entry ray, rs = the existing 0.2. The far side of the disk lenses around the hole, the shadow grows to the radius the photon ring already marks, capture replaces the straight-ray sphere test.
  2. Plunging-region inspiral streams (domain-native): between the inner rim and the horizon, gas falls in trailing log-spiral filaments, evaluated where the (bent) ray crosses the midplane, redshifted by the existing `redshift_g`, faster and brighter toward the hole; rate from Accretion Spin, colour from Core Temp.
Admission: no §12.2 rows. Both consume existing quantities (bImp, rs, redshift_g, midplane); no state.
FORBID: springs, click rings, palettes, extra bodies.
A PACKING: ACES display RGBA (unchanged).

## supernova-core

HEAD findings (`<scratch>/c/s1.png`, sweep table):
- Horizontal seam left of centre: `angle * 3.0` fed to non-periodic noise, jumps 6 pi at atan2's branch cut.
- Companion "spring" in `extraBuffer[133..134]`: zeroed by the engine every frame, so only the tile holding invocation (0,0) ever steps it (14 % of the way from origin) and other invocations race. The pointer, rim light, asymmetry and the shadow-cone idea do not follow the cursor.
- Pointer and click y are used unflipped although generative present shows row 0 at the bottom.
- Spectrum rays read `plasmaBuffer[1..8]`, never uploaded: always 0.
- Blast radius grows without bound with `time`: shells leave the frame after some minutes.
- `pow(negative, 2.0)` in reverse-shock and echo rings.

Interrogation: (1) the shells are 2D rings; the next-better model of the same shell is its projection as a thin 3D sphere (chord length through it, limb brightening, front and back faces). (2) A core-collapse leaves a neutron star: a pulsar. (3) `dist / blastRadius` gives the sphere's z = sqrt(R^2 - r^2) for free. (6) C unread; none added.

IDENTITY: central blast with concentric cooling shock rings, iron RT fingers, reverse shock, light echoes, spectrum rays, companion shadow, click Sedov rings; pale blackbody on black.
KEEP VERBATIM: Sedov r ~ t^0.4 with its constants; four shells; RT fbm; reverse shock; light echoes; shadow cone; convection cells; rim light; rays; click rings; cobalt flare; fog; ACES + gamma + dither; premultiplied alpha composition; Expansion / Ray Count / Shockwave Speed / Chromatic Shift roles.
RESCUE (not ideas): periodic angle noise; stateless companion at the true cursor; mouse/click y = 1 - y; rays read the engine FFT bins `extraBuffer[5..132]` (read-only); remnant epoch cycles (first cycle identical to HEAD timing, ejecta fade at the wrap); squares instead of pow.
ADD:
  1. Limb-brightened filament shell (domain-native, Cas A): the blast front seen as a thin 3D shell — O III teal / S II red filament web on front and back hemispheres, slowly turning against each other, brightened by chord length at the limb.
  2. Pulsar lighthouse (domain-native; soft inverse-square §12.2F, row C): neutron star at the core, tilted magnetic axis sweeping two synchrotron-blue cones that flash when one points at the viewer and light the ejecta they cross; spin from Shockwave Speed.
Admission: consumes dist, blastRadius, ejecta terms; no state, no params.
FORBID: new springs, new click effects, palettes, new bodies besides the remnant's own star.
A PACKING: premultiplied ACES display RGBA (unchanged).

---

# BRIEFS — fork D (parallax_depth_layers, soft-vignette-bloom)

Written before any WGSL edit. Scratch: `<scratch>/d/`.

Depth convention (checked in `src/services/depthEstimation/types.ts` `normalizeDepthMap`: `1 - (v-min)/range` over disparity): **app depth 0 = near, 1 = far**. `parallax_depth_layers` is already consistent with it. Harness note: for these two files I also render with a scene-matched depth map (`<scratch>/d/scene_depth.png`, harness copy `mrd.mjs`, env `DEPTHPNG`), because the stock two-disc synthetic depth hides silhouette behaviour.

## parallax_depth_layers

IDENTITY: the photo re-built as five depth slices that dolly-zoom around the cursor, with occlusion, rack focus, aerial haze, head-parallax and a lamp shadow.
KEEP VERBATIM: slider roles (near speed / far speed / aperture / fog), 5-slice front-to-back composite, two-phase sin² dolly crossfade, sliceColor defocus gather, rack focus at pointer, Beer-Lambert sigma, head shear, contact shadow, edge glow, extraBuffer[10] spin drive + mouseDown, alpha, A mirror, display ACES.

§12.1 interrogation
1. Real device: Disney/Fleischer multiplane camera + 2.5D compositing (rotoscoped depth mattes).
2. What does that process do that the shader does not? Mist/fog painted on its own glass pane between art planes (Bambi forest mist); in compositing, background light "wraps" over a foreground matte edge.
3. What state/structure already exists to hang it on? Per-slice `flowUV` (shear + noise), per-slice depth sample and zoom, the Fog slider, the slice depth probes.
6. Failure/signature of the device: mist panes drift at their own rate and are hidden behind nearer art; a hard matte with no wrap reads as cut-out.

ADD
  7. **Multiplane mist cels** — three drifting fog panes between the slices (depths 0.30 / 0.55 / 0.80), each depth-tested against the slice's own depth sample so nearer slabs hide it, attached to the slice's flowUV (so head shear moves it), density = Fog slider. Not a new slider, no extra fetch (one value-noise per pane).
  8. **Silhouette light wrap** — pixels on a nearer slab next to a brighter farther one pick up that background colour along the rim (screen-only, `max(far - near, 0)`).
Formula admission: neither is a §12.2 row (Beer-Lambert already on file; no row claimed).

RESCUES to prove / do
  a. Dominant-phase pop: edge glow + contact shadow read `uvD` = `select(uvB, uvA, w0 >= 0.5)` → they jump between zoom phases. HEAD proof (384², fog default, 0.8 ms step across w0 = 0.5 at t = 0.5): **12.4 % of px > 4/255, 5.8 % > 16/255**; control step of equal size 0.78 % / 0.10 %. Fix: blend both phases' edge terms in a window around w0 = 0.5.
  b. Depth is point-sampled while magnified 1–5×, so silhouettes / glow lines stair-step in zoom-sized blocks (visible as stacked jagged wires on the ridge in the HEAD render). Fix: bilinear depth via one `textureGather` per probe (same probe count).
Open (not changing): ACES-on-photo brightening (batch-53 open call); speed 0/0 still shows a 3× zoom (crossfade design).
A PACKING: display RGBA mirror (C unread). Unchanged.

## soft-vignette-bloom

IDENTITY: a photo through a cinematic lens — soft superellipse vignette that follows the cursor, bloom pyramid, streaks, flare, starburst, halation, dirt, rack-focus bokeh.
KEEP VERBATIM: bloom 3×(5×5) pyramid, streak, halation ring, lensFlare/starburst calls, dirt, bokeh DoF, superellipse shape and default falloff, haze, split tone, CA, grain, ACES, alpha rule, depth passthrough, slider roles/defaults.

§12.1 interrogation
1. Real device: a fast photographic lens + raw-converter vignette.
2. What does it do that the shader does not? Internal reflections form a ghost chain mirrored through the optical centre, imaging the actual bright sources; raw converters offer "highlight priority" vignetting, where clipped sources survive the darkened border.
3. Existing structure: `vignette` factor, `vignetteCenter` (optical axis), `bloomEnergy`, halation `selfHot`, Bloom Intensity slider.
6. Signature failures: ghosts sit over dark areas and split into colour fringes (dispersion of the glass).

ADD
  4. **Highlight-priority vignette** — where the pixel or its bloom is near clipping, the vignette is relaxed toward 1, so lamps / sky / specular bars glow through the dark border instead of being multiplied to black.
  5. **Optical-axis ghost chain** (§12.2F lens-flare ghosts, row owned by D) — three image-based ghosts `g = c + (c − uv)·sᵢ` of the real highlights, c = the vignette centre, per-channel Cauchy scale, added after the vignette (internal reflections are not mechanically vignetted). Gated by Bloom Intensity.

RESCUE
  - Vignette Strength 0 still crushes the frame edges to pure black (HEAD 384×224: pixels (2,112) and (381,112) = 0,0,0). Fix: below 0.5 fade the superellipse factor toward 1; **≥ 0.5 is arithmetically identical** (default untouched).
Report only (not changed):
  - `lensFlare` "ghosts" are three concentric blobs on the light (|uv − (L + k·d)| = |1−k|·|d|); left as is (it reads as the flare core), the real ghost chain is idea 5.
  - Haze weights `(1 − depth)`, i.e. strongest on NEAR pixels under the app's 0 = near map. Flipping it would make the slider dead with no depth map; user call.
A PACKING: rgb graded display, a = max(src α, bloom × vignette). Unchanged (C unread).

## Revisions after coordinator review (2026-11-29)
- parallax idea 8: silhouette light wrap → **head-lamp rim catch** (lamp-facing rim of a nearer slab lights warm; reuses the contact-shadow probe). Reason: cost cap. Not a §12.2 row.
- parallax idea 7: one bank field per pixel reused by the three panes (was one noise per pane).
- vignette idea 4: relax-the-vignette-by-source-luma → **capped soft ember** from a quadratic knee above 0.86 over the tight bloom taps. Reason: the first version read as a broken mask.


---

# BRIEFS — fork E (vhs-chroma-bleed, gen-neon-lotus)

Written before any WGSL edit.

## HEAD defects proven first (rescues)

| file | defect | proof on HEAD (512x288 / 384x224, thumbnail scene) |
|---|---|---|
| vhs-chroma-bleed | "microJitter" is a per-row **vertical** offset of ±0.5·Noise·(1+treble) UV — ±11 % of screen height at the default 0.2, destroying the picture. The 2026 "Visualist" rewrite dropped the `*0.02` the original (9cebb6af) used | Noise 0.2 → 0 changes 67.6 % of pixels and turns row garbage back into a readable VHS picture; Noise 0.8 leaves no picture (91 %) |
| gen-neon-lotus | petal outline is `cos(localTheta*0.5 + phase)` with localTheta only ±π/nP, so every "petal" is a circular arc: the flower renders as a flat disc with hue wedges | t = 4/14/28 and all-max renders show no petals; radius jumps between sectors give jagged steps at max |
| gen-neon-lotus | generative present flips Y, but pointer shift and click rings use `mouse.y` / `ripple.y` unflipped | held at mouse (0.7, 0.3 = top) the flower moves DOWN in the presented view |
| gen-neon-lotus | glow colour steps hard at sector boundaries; bead seed differs across the atan2 cut | visible wedge lines (all-max render) |

---

SHADER: vhs-chroma-bleed
IDENTITY (one sentence): the source video played back from a worn VHS tape: horizontal chroma bleed, soft delayed colour, line noise, tracking faults, scanlines on a gently curved CRT.
KEEP VERBATIM: 4 params and their HEAD roles (x chroma shift, y noise/jitter/grain/head-switch amount, z drift speed, w bleed width + R/B shift); colour-under 7-tap chroma plane, cross-colour crawl, chroma-loss dropout rows, head-switching band, luma peaking; vhsChromatic, tape tracking, bass row dropouts, grain, scanlines, vignette, warmth, roll-off, block artifacts, noise bands, ACES, source alpha, depth passthrough, pointer jitter push.
INTERROGATION:
  1 (deepen kernel): "dropout" is only a sideways shove of a whole row; a real dropout is a short segment with an RF noise head and decaying tail, patched by the compensator.
  2 (physics one step further): the head switch is modelled at the bottom; its other half is flagging — the horizontal PLL is still re-locking in the first lines of the next field, so the top of picture bends.
  3 (promote an intermediate): `driftSpeed` only wiggles a sine; a mistracking band rolls through the picture at a rate set by tape-speed error.
  6 (history): no C read; none added (stateless).
ADD (3):
  1. Flagging (§12.2B sync-pulse timing): top-of-field PLL recovery skew `A·exp(−y/τ)` with a slowly wandering sign; A grows with Noise.
  2. Rolling mistracking bar (§12.2B sync-pulse timing): band at `fract(phase − t·rate(Jitter))`, saw-tooth line tear from the sync edge, FM snow dashes, colour-under carrier lost inside it; strength grows with Noise.
  3. Dropout comets with 1H compensator (§12.2B dropout bursts): sparse oxide-flake segments on tape lines — bright noisy head with exponential tail, picture under it replaced by the line above (the delay-line compensator); bass raises the rate.
ADMISSION: both rows are fork E's; both consume existing uv/row/time/noise quantities. Delete them and it is still this VHS; they alone are not it.
FORBID: springs, click ripples, IQ palette, history, new sliders, vertical roll of the whole frame.
A PACKING: ACES display RGB + source alpha (unchanged, never read).

---

SHADER: gen-neon-lotus
IDENTITY: a neon lotus blossom seen from above on a lily pad: three counter-phased petal whorls, seed pod with golden-angle carpels, stamens, water beads, mercury drops, click pond ripples.
KEEP VERBATIM: 3 whorls (scale 1/0.7/0.4, nP = Petal Count + 4·layer, golden-angle offset, rotation by Speed); Bloom/nyctinasty open amount; hue wheel per petal; edge glow × Glow Scale; midline vein; Nelumbo receptacle; beads with Cauchy rims; peltate pad; mercury drop field; click rings; ACES; alpha/depth formulas; 4 params.
INTERROGATION:
  1 (deepen kernel): one midline vein stands in for venation; a Nelumbo petal has many longitudinal veins converging at the apex.
  2 (physics one step further): a petal is a waxy cupped surface: its margins turn away from the viewer and catch grazing light.
  3 (promote an intermediate): `sdf` of each whorl is used for glow only; it also tells where an upper petal shades the one below.
  6 (history): C unread; unchanged.
ADD (3):
  1. Apex-converging venation (domain-native): lines at constant fraction of the local petal half-width, so they fan from the claw and meet at the tip; fade when under ~2 px apart.
  2. Cupped petals with Fresnel–Schlick margins (§12.2F row, fork E): cup normal across the width → side shading + grazing-angle neon rim.
  3. Imbricate whorls (domain-native): each upper petal occludes and casts a contact shadow on the whorl (and pad) beneath it.
ADMISSION: all consume existing sector/sdf quantities. Delete them → same lotus; they need the lotus to exist.
FORBID: springs, extra ripples, new motif, rescaling pad or flower, IQ palette as new look.
A PACKING: ACES display RGBA (unchanged).
