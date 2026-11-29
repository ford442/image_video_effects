# Idea Cards — sonnet/batch-59 (written per fork before WGSL edits)

---

# BRIEFS — fork A (written before any WGSL edit, 2026-11-29)

## conv-structure-tensor-flow

IDENTITY: the photo repainted as a flow field — hue from structure orientation, brightness from line integral convolution
along the minor eigenvector, mouse vortex and click turbulence bending it.

KEEP VERBATIM: 25-tap shared 5x5 window / 3x3 box of Sobel tensors; robust eigenvector; coherency; `disturb` (mouse vortex
+ ripple turbulence); rotation rate `time*0.2*flowSpeed`; coherence-adaptive arm length; midpoint re-orientation; tent
weights and 1.5 px step; pi-periodic hue palette; source-luma tint; mids exposure; alpha formula; params
(LIC Steps / Coherency Boost / Flow Speed / Mouse Vortex).

Interrogation (§12.1)
- T1 deepen the kernel: the LIC convolves PHOTO luma along the minor eigenvector, i.e. along isophotes, where luma is
  constant by construction — so it cannot draw streaks where the structure is strongest. A textbook LIC (Cabral & Leedom)
  convolves a noise texture along the streamline.
- T2 one step further: flow-based stylisation (Kang et al., FDoG) pairs the LIC with a difference-of-Gaussians taken
  ACROSS the flow, which draws coherent contour lines.
- T3 promote an intermediate: the gradient eigenvector `o.xy` is computed and only spent on hue and the tangent; it is
  exactly the across-flow axis FDoG needs.
- T6 history: C is not read; none added.

ADD
1. Brush-fibre LIC: a slowly evolving per-pixel noise convolved along the SAME streamline taps and tent weights,
   contrast-equalised by sqrt(sum w^2) so short and long arms read equally; gated by boosted coherency; the noise phase
   drifts at the Flow Speed rate.
2. Flow-aligned DoG ink: six taps at +-1..3 px along the (undisturbed) gradient eigenvector; the negative DoG lobe, gated by
   coherency, lays a dark ink line along real contours.

Formula admission: no new §12.2 row (structure-tensor orientation already owned by the file); both are domain-native.
Both consume quantities the file has (streamline positions, eigenvector, coherency). Deletion test: remove either and it is
still this shader; neither alone is the effect.
FORBID: springs, new palette, history, new params. A PACKING: ACES display RGBA (unchanged).

## spec-cooperative-edge-linking

IDENTITY: the photo with its edges linked cooperatively inside each 16x16 tile into coloured chains (id rainbow / gradient
direction / glow), open ends noded, a held pointer picking a whole chain.

KEEP VERBATIM: central-difference RGB gradient; threshold mapping incl. bass; Link Radius roles (diagonals, distance-2,
pass count 3..9); min-label union; bridge pixels; chain-size confidence; per-chain strobe; terminals; chain pick; three
colour modes; hot-only ACES; alpha; A = diagnostic (gradMag, chainId/256, isEdge, alpha); params.

Rescue R1 (data race): every union pass reads neighbours' `edgeIds` between the same two barriers in which those
neighbours write them. numpy sim of the pass rule on the thumbnail scene (defaults, 6 passes): lockstep execution leaves
20.7 % of edge pixels on a non-converged id, sequential order 0.1 % — the colours depend on the GPU's thread order.
Fix: two buffers (Jacobi) plus one pointer jump per pass: deterministic, 0.2 % from fully converged in the sim.

Interrogation (§12.1)
- T1 deepen the kernel: this is Canny edge linking with a single threshold; the real operator is double-threshold
  hysteresis, and a union-find with a per-root flag is exactly its data structure.
- T2 one step further: before linking, Canny thins by non-maximum suppression along the gradient.
- T3 promote an intermediate: gx, gy are thrown away after `gradMag`; they give the NMS axis.
- T6 history: none read; none added.

ADD
1. Hysteresis linking: weak ridge pixels (gradMag in [0.4 thr, thr], local maximum along the gradient axis) join the union;
   an atomic per-root strong flag keeps them only on chains with at least one strong member; they draw fainter so the
   recovered continuation reads as such.
2. NMS ridge core: the one-pixel ridge of each kept chain draws as a bright core with softened flanks — thinning made
   visible without moving or removing any HEAD edge pixel.

Formula admission: no §12.2 row; both domain-native (Canny). Both consume the gradient already computed plus the atomics
mechanism already present. NMS taps are texture samples (tile-independent, no 16 px seam).
FORBID: springs, new modes, cross-tile id schemes, new params. A PACKING: unchanged (isEdge now means "kept edge").

## Revision after render review (spec-cooperative-edge-linking, ADD 2)
"NMS ridge core" read as dotted speckle on diagonal edges and was dropped. Replaced by contrast-polarity shading: the
bright side of each edge lifted and the dark side deepened, from the four taps the Sobel already holds (smooth, no new
taps). NMS stays inside idea 1 as the weak-pixel test.

---

# Fork B briefs — complex-exponent-warp, vortex (written before any WGSL edit, 2026-11-29)

## HEAD findings (SwiftShader, 384x224)
- complex-exponent-warp: with the exponent off 1 (mouse off centre) there is a hard horizontal step on the atan2 cut.
  Idea 1 crossfades only the sampled colour; fog, brightness, blur radius, grid and alpha still come from the principal
  sheet. The software LOD footprint ignores |w|, Scale and output scale, so strong exponents sparkle.
- vortex: Turbulence is effectively dead (0→1 moves 3.3% of pixels >2/255, 0.3% >10/255). Every vortex centre carries
  a 3–6 px ring/dot: the caustic's slope band is crossed a second time inside the core.

---
SHADER: complex-exponent-warp
IDENTITY: the source photo pulled back through z → z^w (mouse = exponent), FBM pre-warp, mirrored tiling, faint
conformal grid and fractal tints.
KEEP VERBATIM: 4 params and roles (Scale, Spiral Rotation, Exponent Spread, UV Warp Scale); mouse → w; mids → Im w;
  Riemann-sheet crossfade; |dz^w/dz| blur + brightness; mirrored repeat; iso-arg / iso-log|z^w| grid; exponent
  dispersion; Julia orbit glow; Newton overlay; cardioid; fog; ACES; A = display RGBA.
INTERROGATION:
  1 deepen kernel: the sampler approximates the pull-back of the source; take its footprint from the full analytic
    Jacobian (|w|, view scale, output scale), per sheet.
  2 one step further: an analyst's enhanced phase portrait shades every modulus/argument tile; mirror tiling in a real
    kaleidoscope shows the joint between mirrors.
  3 promote intermediate: argF / logModF (computed only for the grid) → tile shading; the pre-fold coordinate
    z^w·scale+0.5 (discarded by mirrorRepeat) → joint distance.
  6 history: C is not read; unchanged.
ADD:
  1. Enhanced phase-portrait relief — sawtooth ramp in log|z^w| and arg z^w that jumps exactly under the grid lines,
     so each curvilinear tile reads as a shallow scale. Fades where the map compresses.
  2. Mirror-joint bevel — a narrow lit/shaded edge pair where the mirrored repeat folds, width in screen pixels,
     faded when folds crowd closer than a few pixels.
RESCUES: carry fog / brightness / blur / grid / alpha / dispersion across the cut with the same sheet weight;
  footprint from the analytic Jacobian, with a mean-colour tail when it outruns the taps.
FORMULA ADMISSION: none from §12.2 (both domain-native).
FORBID: springs, click rings, IQ palette, neon grid, new motif.
A PACKING: ACES display RGBA (unchanged).

---
SHADER: vortex
IDENTITY: a quiet photo seen through a few drifting whirlpools — swirl, streaks, funnel dimple, cool caustic ring.
KEEP VERBATIM: 4 params and roles; four Lamb-Oseen vortices and their orbits; confinement; FBM turbulence; local
  swirl; shear-layer billows; dimple refraction and core darkening; LIC streaks; caustic ring; tint; ACES; A = display
  RGBA; dimple in depth.
INTERROGATION:
  1 deepen kernel: the warp is one Euler step along the tangent; the exact solution of an axisymmetric vortex is a
    rotation about its centre by ω(r)·τ with the Lamb-Oseen angular velocity (1−e^{−x²})/x².
  2 one step further: a funnel in a free surface refracts and also reflects — the wall facing the light shows a glint,
    the far wall sits in shade.
  3 promote intermediate: dimpleField's gradient (used for refraction and the ring) → surface normal.
  6 history: C is not read; unchanged.
ADD:
  1. Differential-rotation winding — each vortex winds the photo by θ(r) ∝ Vortex Strength·(1−e^{−x²})/x², so the
     core turns further than the rim and edges are drawn into spiral arms.
  2. Funnel-wall light — slope shading plus a tight glint from the dimple normal under one fixed key light.
RESCUES: gate the caustic ring off inside every core (removes the centre dots); give Turbulence a visible eddy
  displacement confined to the moving water.
FORMULA ADMISSION: none from §12.2 (both domain-native).
FORBID: springs, pointer interaction (file never owned it), ripples, foam sprites, neon.
A PACKING: ACES display RGBA (unchanged).

---

# Fork C — Idea Cards (written before any WGSL edit)

## SHADER: cosmic-web-structure

IDENTITY: warm-white / blue Voronoi dark-matter filaments with cluster knots over dim reddened voids, streaked by LIC and
hue-coded by the structure tensor of the source image; a gravity well bends the web around the pointer.

KEEP VERBATIM: voronoi3 / voronoi3n / fbm warp; mouse gravity well (0.3 pull); click turbulence rings; 3x3-of-3x3 Sobel
structure tensor; major-eigenvector ⊕ filament-tangent blend (weight webDensity*0.5); LIC (8..24 steps); flow palette;
Idea "cluster knots (F3−F1)", "LIC follows true filament tangent", "void redshift"; params warp / density / time / LIC
steps; A = ACES display RGBA (alpha = web coverage); depth pass-through.

ADD (2 native ideas):
1. Morphology–density galaxies — galaxies strung along the filaments: blue, loose exponential disks in the filaments, redder,
   concentrated r^1/4 ellipticals crowding into the cluster knots (blackbody tint by knot proximity). §12.2C blackbody.
2. Accretion infall — brightness fronts that travel along each filament toward its cluster node, phase = k·(F3−F1) + ω·t,
   masked to the walls. Matter drains along filaments into clusters. Domain-native (no §12.2 row).

INTERROGATION: (1) the kernel approximates a large-scale-structure web; next order = the galaxies that trace it and the flow
that builds it. (2) Real webs: the morphology–density relation and filamentary accretion. (3) F3−F1 is computed and used only
for the knot glow — it is also a distance-to-node coordinate (infall phase, galaxy type). (6) No history used (C not read) —
nothing to add there.

ADMISSION: blackbody tint consumes the knot proximity already computed; infall consumes v3 already computed. Delete both →
this exact effect. Keep only them → no web, so additive.
FORBID: springs, new ripple systems, IQ palette swaps, new params, a second noise field as "nebula".
A PACKING: ACES display RGBA (unchanged).

Rescues (proof in NOTES): (R1) coherency gated only by 1e-4 epsilon → quantisation noise reads as fully coherent, flat areas
as zero → hard blocks/black bands; add gradient-energy gate. (R2) flow hue uses a signed angle of an axis → purple/green
sign-flip speckle; use the double angle. (R3) normalize(0,0) NaN eigenvector on exactly horizontal edges and in the
tensor/tangent mix → blend axes in double-angle space. Perf (not an idea): 5x5 luma window = same tensor from 25 taps
instead of 108.

## SHADER: mycelium-network

IDENTITY: a dark soil plane of thin pale-green hyphae per cell with travelling nutrient pulses, fused tip-to-tip bridges,
cream fruiting pinheads, click packets and spore puffs.

KEEP VERBATIM: cell grid + trunk seeding + tropism; branch fan `trunkAngle + (i−1)·branchAngle`, 2–4 branches, branch
pulses and tip glow; anastomosis bridges + shuttle; fruiting primordia (30 %, bass swell, rim); newest-ripple click packet;
heartbeat; Worley thickness; palette; params density / angle / pulse / glow; A = ACES display RGBA; depth = glow*0.3.

ADD (2 native ideas):
1. Apical growth — side hyphae elongate from their nodes over a slow staggered cycle (extend, mature, autolyse) and each
   extending tip carries a Spitzenkörper bead with a soft inverse-square halo (§12.2F soft inverse-square). Hyphae grow at
   the tip; that is the one thing mycelium does that this picture does not.
2. Foxfire — patches of the colony bioluminesce blue-green (Armillaria) where the Worley field already marks the thick
   strands, breathing slowly with a short halo into the substrate. Domain-native (no §12.2 row).

INTERROGATION: (1) the kernel approximates a hyphal net; next order = tip growth. (2) Living side effect of real mycelium:
foxfire. (3) The Worley distance is computed and used only for width; segment distances are computed and only thresholded —
reuse for foxfire halo. (6) C is read as a 5 % colour echo; leave.

ADMISSION: both consume segment distances / Worley already computed; no new state, params or bindings. Delete both → this
network. Keep only them → no net, so additive.
FORBID: springs, extra ripple systems, IQ palettes, 3x3-neighbour re-marching of whole cells (cost), a different organism.
A PACKING: ACES display RGBA (unchanged).

Rescues (proof in NOTES): (R1) branch origin is the per-pixel closest trunk point → branches rasterise as flat
parallelogram slats; attach to fixed nodes. (R2) tips leave their cell and are hard-clipped, so bridges end on invisible
points; keep tips/branches inside the cell (bridge shuttle also direction-canonical). (R3) generative present flips y:
click packet and tropism act mirrored; tropism also double-applies aspect. (R4) "anti-moire" LOD dims every strand to
25–41 % at 224–1080 p; fade by cell size in pixels. (R5) spore puffs re-roll every frame (strobe). Floor: exact C load,
clamp before ACES.

---

# BRIEFS — fork D (sonnet/batch-59)

## gen-showcase-crystalline-pulse

```
SHADER: gen-showcase-crystalline-pulse
IDENTITY: a dark field of drifting voronoi crystals (5–7 facet pyramids) swept by a phonon front that
  flashes 6-spot Laue stars, with a faint diamond-lattice pulse, vignette and short temporal trails.
KEEP VERBATIM: voronoi site lattice + chaos fbm drift; per-cell facet count and pyramid shading;
  phonon wavefront sweep along k=(1,0.7); Laue glints; diamond overlay; palette; edge ring; vignette;
  chromatic offset; the 0.25 / 0.96 temporal blend; 4 params and roles (density → grid scale,
  shard → crystal size + spot radius, edge glow → ring/ridge/Laue gain, chaos → drift warp).
ADD (3):
  1. Euhedral habit — the crystal silhouette is the n-gon whose faces ARE the existing pyramid facets
     (support function r·cos(θ−θ_face)/cos(π/n)), so a crystal has straight faces and corners; the
     existing radius (shard) and growth pulse size it; the edge ring becomes the polygonal table facet
     and the same Edge Glow lights the real rim.
  2. Oscillatory growth zoning — nested face-parallel bands (tourmaline/quartz zoning) in the habit
     metric, walking outward with the existing growth phase; zone number shifts the palette slightly.
  3. Longitudinal phonon strain — the existing wavefront displaces lattice sampling along k (odd
     profile x·exp(−x²)), so crystals compress as the front passes instead of only lighting up.
FORBID: springs, ripples, new palette, new feedback system, bloom overlay.
A PACKING: ACES display RGBA history (display-referred, before the audio gain); C read exact.
```

Interrogation (§12.1):
- T1 deepen kernel: F1 voronoi distance gives only round discs; the next-better approximation of a crystal
  is its habit polygon → idea 1.
- T2 physics one step on: crystals grow in zones (composition oscillates) → idea 2; an acoustic phonon is a
  displacement wave, not a light → idea 3.
- T3 promote intermediate: `nFacets`, `sectorF` already give the facet frame (idea 1); `growth` already a phase
  (idea 2); `frontPhase` already the wave coordinate (idea 3).
- T6 history: colour history already owned; no new state.
Formula admission: no §12.2 row claimed (all three are domain-native). 

HEAD rescues (prove on HEAD): (R1) history read with a filtering sampler at the pixel CORNER → drifts half a
pixel diagonally per frame = the "pill" smears; (R2) ACES display history blended into pre-ACES colour and
tone-mapped again (×audio gain) → loop gain ≈ 1 near 0.3, grey never decays, 60 Hz picture fills solid grey;
(R3) held pointer mirrored vertically (generative present); (R4) phase = time × audio (front + diamond pulse)
teleports at late time; (R5) facet light azimuth unrelated to the facet's real sector (random per cell).

## gen-quantum-resonance-lattice

```
SHADER: gen-quantum-resonance-lattice
IDENTITY: forward flight through a cubic lattice of octahedral nodes with RGB-split rays, travelling wave
  displacement, phonon breathing, node probability glow and nodal blobs.
KEEP VERBATIM: octahedron SDF, spacing/amp/speed/chaos mappings (including their ×2.5/×3/×5 scales), wave +
  audio bob + dislocation + chaos rotation, 3-channel dispersion march (100 steps, 0.8 relaxation), camera
  path, halo bands, nodal sheets, interference, phonon crest, probability cloud, gravity well when held.
ADD (2):
  1. Face eigenstates — each triangular face carries the exact Dirichlet eigenmodes of the equilateral
     triangle (Lamé: ψ_n = Σ sin(2πn·b_i), b = |q|/|q|₁ barycentrics), a two-level superposition n,n+1
     whose |Ψ|² beats at ΔE ∝ (2n+1); quantum number from node parity; faded with distance (no aliasing).
  2. Edge persistent currents — the 12 edges are the three square loops (one q component = 0); a charge
     packet circulates each loop, direction by node parity, phase locked to the node's phonon.
FORBID: new palette, new primitive, bloom pass, springs.
A PACKING: ACES display RGBA (unchanged; C not read).
```

Interrogation:
- T1: node surfaces are flat shaded; the next level for a "quantum node" is its bound-state pattern → idea 1.
- T2: a closed conducting loop in a quantum system carries a persistent current → idea 2.
- T3: `q` (node frame) is computed in map() and thrown away; barycentrics and edge proximity come from it free.
- T6: no history used; none added.
Formula admission: no §12.2 row claimed (both domain-native; §12.2D rows not needed).

HEAD rescues: (R1) wave offset up to ±9 in a 4.25 cell with domain repetition → nodes clipped / vanish
(amp slider top half goes mostly black, flat cuts, debris) → re-wrap the node's y cell after the column wave
(same node positions, exact SDF); (R2) halo/colour anchored to the unshifted lattice site, not the node;
(R3) held gravity well mirrored vertically and not under the cursor; (R4) halo beat/split phase = time × audio.
Also: depth reuses the centre-channel march (HEAD marched a 4th time) to pay for the new work.

---

# Fork E briefs — sonnet/batch-59 (written before any WGSL edit)

## SHADER: gen-fractal-neuro-mycelium-lattice
IDENTITY: an endless flight through a pulsating Voronoi neuro-mycelial lattice, with action-potential runners and synapse flashes.
KEEP VERBATIM: 4 params (Branch Density → lattice scale, Flow Speed → flight/site motion, Glow Intensity → emission, Audio
Reactivity → pulse radius/emit); animated Voronoi sites; smin-joined node spheres on the integer lattice; bouton halo
(soft inverse-square); helical twist; mouse pull-zone; myelin beading; refractory tail; runners; synapse flash;
cool-blue SSS base colour; depth; alpha; A = ACES display RGBA.

INTERROGATION:
- t1 (deepen kernel): map() measures distance to Voronoi *walls* (2x over-scaled bisector distance). In 3D, walls are
  closed foam; the "Voronoi edges" the header talks about are the wall *intersections* (1D filaments).
- t2 (physics one step further): myelinated axons conduct saltatorily — the spike jumps between nodes of Ranvier; the
  file already draws sheath beads and gaps but the runner ignores them.
- t3 (promote an intermediate): the two smallest bisector distances give the filament; the third gives distance to the
  junction where filaments meet.
- t6 (history): none; C unused, stays unused.

RESCUES (not counted as ideas): camera in closed foam (flat cyan wash at every time/setting) -> edge filaments with true
(not 2x) distance, single 27-site pass (cheaper than 27+125); runners/beads get a real along-fibre coordinate (HEAD's
phase used wall distance, constant on the surface, so the whole frame blinked); pointer mirrored in generative present
(undo the uv.y negation).

ADD (2):
1. Saltatory conduction — the spike dwells and flashes at each node of Ranvier then leaps the sheath: runner phase is
   quantised to the bead gaps along the fibre's axial coordinate. Only meaningful on a file with sheath beads + runners.
2. Anastomosis knots — hyphae fuse and thicken where lattice edges meet (radius swells with proximity to the junction),
   and a knot discharges (warm flare) when a saltatory spike reaches it.
FORMULA ADMISSION: no new §12.2 rows (both domain-native); additive twist / soft inverse-square already in file.
FORBID: springs, ripple rings, palette swap, new solver, wall geometry replaced by anything non-Voronoi.
A PACKING: ACES display RGBA (unchanged).

## SHADER: gen-quantum-mycelial-neural-web
IDENTITY: bioluminescent axons of a mycelial brain, spikes travelling along them and flaring where fibres cross,
warped by an Entanglement control, orbited by the camera.
KEEP VERBATIM: 4 params and roles (Web Density → spacing/radius, Pulse Speed, Bioluminescence, Entanglement → noise warp +
twist + phase lock + synapse tint); three orthogonal fibre families through the origin; noise warp/displacement; spikes;
junction flares; varicosity boutons; Fresnel-Schlick sheath rim; orbit camera; held-pointer attractor; volumetric glow;
semantic alpha; A = ACES display RGBA.

INTERROGATION:
- t1: map() promises "domain repetition" in its comment but has none: one fibre per axis, so the "web" is an axis cross.
- t2: a synapse that fires sets off a slow calcium wave in the neighbouring tissue; a hypha grows from its tip, where a
  bright vesicle body (Spitzenkörper) sits.
- t3: `junction` is only used as a static flare mask; the axial distance to the crossing is available and unused. The
  fibre end (web periphery) has a natural radial coordinate.
- t6: C unused, stays unused.

RESCUES: no repetition -> bounded, meandering repeat of the three families around the original central axons (central
cell keeps HEAD phases); held pointer attractor mirrored in generative present; step-exhausted rays shaded as hits.

ADD (2):
1. Calcium waves — after the spike train fires a crossing, a slower soft front runs outward along each fibre from that
   crossing and fades with distance.
2. Growth tips — fibres of the web taper toward its periphery and end in a pulsing apical glow (growth cone /
   Spitzenkörper) driven by Pulse Speed, brightened by treble.
FORMULA ADMISSION: no new §12.2 rows (domain-native); Fresnel-Schlick already in file.
FORBID: springs, ripples, palette swap, new bindings/state, different creature.
A PACKING: ACES display RGBA (unchanged).
