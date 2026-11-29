# BRIEFS — fork C (interactive_neural_swarm, gen-vitreous-quantum-lotus-singularity)

Written before any WGSL edit.

## SHADER: interactive_neural_swarm

IDENTITY: a small web of neon neurons on a dark field, wired to near neighbours, with spikes running along the wires, spines on the somas, and stimulus rings around the pointer.

KEEP VERBATIM: neuron hash placement constants; N = 20..40 from Network Density; CONNECTION_RADIUS 0.15 and `connectionStrength` (topology stays in uv space); threshold gate `strength > threshold*0.5`; the four slider roles; `activationColor` ramp; signalWave stimulus ring; click wavefronts; existing ideas (myelin nodes + saltatory hop, bouton arrival flare, dendritic spines); A = ACES display RGB + max activation in A.a; C unread.

Rescues proven on HEAD:
- R1 `curlNoise2` differences a white-noise hash and divides by 0.02, so drift is up to about ±1.5 uv: neurons teleport between frames 33 ms apart (`swarm_head_pair.png`). Fix: same curl on smooth value noise (bounded drift).
- R2 signal pulse has no distance term, so each axon paints full-screen stripes. Fix: gate by axon distance.
- R3 per-neuron activation reads `plasmaBuffer[1..8]`, never uploaded. Fix: FFT bins `extraBuffer[5..132]`, read-only.
- R4 spring state in `extraBuffer[133..137]` is zeroed each frame and read by every pixel while pixel (0,0) writes it. Fix: use the raw pointer.
- R5 all distances in raw uv: circles drawn as 1.7:1 ellipses. Fix: aspect-correct pixel distances only.
- R6 soma glow half-max radius is `glowRadius/10` (about 1 px): neurons nearly absent. Fix: half-max at `glowRadius/3`.
- R7 `activationColor` saturation exceeds 1 when activation > 1, giving negative channels into ACES. Fix: clamp.

§12.1 interrogation: (1) the kernel is a point-neuron graph with timed spikes; the next-better version of it integrates arrivals at the receiver. (2) physics one step further: saltatory conduction is one-way because the node just fired is refractory; real synapses are excitatory or inhibitory (Dale's principle, about 80/20). (3) discarded intermediate: each pair computes `arrival` and uses it only for the bouton. (6) history unused (C unread) and stays so.

ADD:
1. Synaptic summation (Dale's principle) — each receiving soma sums the arrivals of its afferents; one neuron in five is inhibitory (hash of index), tints its bouton and subtracts. Net excitation fires a membrane ring on the soma; net inhibition darkens it with a cool hyperpolarised halo. Uses the existing `arrival` value; no state.
2. Refractory wake — the two nodes of Ranvier just behind the lit hop cool to blue-violet and recover, so conduction reads as directional. Uses existing `nodeIdx` / `hopIdx`.

Formula admission: no §12.2 row. FORBID: new springs, new overlays, moving neurons off their HEAD placement.

## SHADER: gen-vitreous-quantum-lotus-singularity

IDENTITY: a glassy, angular, many-petalled lotus turning around a dark violet singularity core with thin-film petals, glowing veins and dew beads.

KEEP VERBATIM: map() warp, polar fold, petal box iteration and chirality torsion; slider roles (complexity, mass, refraction index, glow); thin-film, 3-point rig, veins, dew beads, redshift, photon arcs, quantum core, stamens; ACES + gamma; A = raw normal*0.5+0.5 / matId*0.25 (unchanged).

Rescues proven on HEAD:
- L1 stamen SDF is non-negative and zero only on lines, and sits inside the core: 0 stamen pixels. Fix: real capsule filaments with anther beads ringing the core, plus a stamen shading branch (HEAD shaded matId 3 as core).
- L2 photon-sphere arcs centred at warped/world radius `mass*0.62`, outside the core's silhouette: arc band is 0 on every core pixel. Fix: evaluate in the core's own warped space at the limb.
- L3 veins, cell colour, dew beads, redshift radius use world position, so they stay on screen while the flower turns and moves (vein pattern identical t=4 vs t=7 while silhouette changed 8040 px). Fix: evaluate in the flower's rotated, mouse-centred local frame (unwarped, so pattern scale is unchanged).

§12.1 interrogation: (1) the kernel is an SDF flower around a point mass; (2) a lotus has a receptacle (seed head) with carpel pits at its centre, and real glass petals around a bright centre show a refracted image of it; (3) discarded intermediates: `refDirG` is used only for a fake environment ramp; the core hit position is used only for rim light. (6) C unread, stays so.

ADD:
1. Lotus receptacle carpel pits — 21 pits on the core's face laid out on a golden-angle spiral (§12.2E Golden-angle layout), each a tiny horizon with a lit lip that fires outward in turn with the bass.
2. Singularity seen through the petals — the existing Snell-refracted ray (§12.2F Snell vector refraction) is tested for closest approach to the core; petals whose refracted ray passes it show the core's violet light, shifted per channel by the existing three indices. Refraction Index moves the image.

Formula admission: Golden-angle layout consumes the existing core surface point; Snell consumes the existing refracted directions. Both owned by fork C. FORBID: new geometry family, springs, ripples, changing petal outline.
