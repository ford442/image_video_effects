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
