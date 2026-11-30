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
