# Idea Card: gen-bioluminescent-mycelial-nexus (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), fourth round of single-file re-upgrades. Theme from the request: the transport network. Written before the WGSL edit.

```
SHADER: gen-bioluminescent-mycelial-nexus
IDENTITY (one sentence): a raymarched, fbm-warped lattice of luminous fungal tubes (fine hyphae plus melanised cords) flown through
  on an analytic camera, with a treble pulse, steady foxfire, afterglow state in A and drifting spores.
KEEP VERBATIM: the eight Ideas in the header (hermite noise, junction bulbs, hypha-axis pulse, three-tap crevice AO, rhizomorph cords,
  foxfire, luciferin afterglow, spore dust), the held-pointer pull, the wrap-diffuse SSS repair, the periodic z ramp, the A state packing
  (E, hit distance, frame clock, tag -70.5), ACES on writeTexture only, the four saved params.
ADD (3 native ideas on one theme, the transport network; all shading-side, so the 80-step march and the AO taps cost nothing extra):
  9. Bidirectional cargo streams: a mycorrhizal network moves carbon one way and phosphorus the other along the same hypha. Amber
     carbon beads and cyan phosphorus beads run along every tube at a constant rate in opposite directions; the direction is per
     hypha (a hash of the line), and the thick cords carry faster bulk flow. Independent of audio, so they run in silence.
 10. Peristaltic pressure wave with hub valves: a coherent wave (a constant-rate cosine along a fixed world direction) rolls through
     the whole lattice, swelling the foxfire and the cargo brightness as it passes, and the junction nodes (the bulbs where tubes
     cross, previously unlit) flare as valves when it reaches them.
 11. Nutrient bait: a click (the shader never read ripples) drops bait on the pointer's camera ray, three units out, at the camera
     pose of the click time (the camera is analytic, so the point is fixed in the world). A front at 3.5 units/s flushes each hypha
     gold as it arrives, and cargo within the flushed zone reverses to flow toward the bait: a source and a sink.
FORBID on this file: new geometry in map() beyond recording the node distance, a second march, new passes or buffers, changing the A
  packing, changing the saved params' meaning.
A PACKING: unchanged (A = state: E, hit distance, frame clock, tag -70.5).
RESCUES: none found.
CHECKED, not changed: the pointer mapping (screen-up = 0.5 - y, matches uv.y up in generative); time x audio (bass is an amplitude on the radius,
  treble gates the pulse at a constant rate); pow bases (clamped non-negative); depth (0 = near); the A state is not colour, so ACES cannot compound.
NOT TAKEN, noted for Noah: `fbm(pos * Branching Density + time * Network Mutation Speed)` multiplies time by a slider, so moving
  Network Mutation Speed reshuffles the whole lattice (at t = 600 a step of 0.1 is a 60-unit offset). With no state to carry the
  phase this is note-only.
```
