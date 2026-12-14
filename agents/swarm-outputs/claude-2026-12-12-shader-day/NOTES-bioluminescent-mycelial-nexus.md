# Notes: gen-bioluminescent-mycelial-nexus re-upgrade (2026-12-13)

Card: `BRIEFS-bioluminescent-mycelial-nexus.md`. Theme: the transport network.

## Kept verbatim
The eight Ideas already in the header, the held-pointer pull, the wrap-diffuse SSS repair, the periodic z ramp, the A state packing (E, hit distance, frame clock, tag -70.5), ACES on `writeTexture` only, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff (all shading-side; `map()` only records two scratch values)
- 9, bidirectional cargo streams: amber carbon and cyan phosphorus beads (`exp(-x^2)` with x = 9 * (fract - 0.5)) run opposite ways along every hypha at a constant rate, direction per hypha (hash of the line), cords at 2.4x the fine hyphae's speed. The tube family comes from the soft line weights (`wl`) and the axis coordinate from the warped position `gPosW` (tubes are straight there). Beads fade in with distance (`smoothstep(0.25, 1.0, t)`): the camera scrapes tubes at 0.1 units and a world-anchored bead is then larger than the view.
- 10, pressure wave with hub valves: a cosine wave along a fixed world direction (`0.8` rad/unit, `1.2` rad/s), `pressure = wave^4`, swells the foxfire and the cargo; junction nodes (`gNodeD`, the bulb distance) flare as valves.
- 11, nutrient bait: `baitWorld()` puts each click on the pointer's camera ray 3 units out at the camera pose of the click clock (the camera is analytic in time, so the bait is fixed in the world). A shell at 2.2 units/s flushes hyphae gold (decay `exp(-a * 4)`, about half a second thick), and a longer zone behind it (`exp(-a * 0.6)`, about 3 s, radius cutoff 2 to 7 units) reverses the cargo to flow toward the bait. 5 s life.

## Rescues in the diff
None found. Checked: pointer mapping (screen-up = 0.5 - y matches uv.y up), time x audio (bass is an amplitude on the radius, treble gates the pulse at a constant rate), pow bases, depth (0 = near), A is state not colour so ACES cannot compound.
Every addition scales with Glow Intensity, so Glow = 0 is bit-identical to HEAD (max difference 0.00000 at t = 4 and t = 600, audio on, pointer held).

## Sliders (explicit param order, JSON min to max with the rest at default, 160 px, 4 frames, % of pixels moving more than 2 %)
branching_density 95.1, glow_intensity 97.4, network_mutation_speed 88.0, subsurface_scattering 89.1.
(This JSON has `mapping: null` for its params, so my scratch renderer silently fell back to harness defaults on my first HEAD render; every figure here uses the app's order x, y, z, w.)

## Footprints against HEAD (512 px, audio 0.2 / 0.3 / 0.4, no click, % changed by more than 2 % / more than 10 %)
t = 6: streams 21.3 / 10.9 (mean 1.07x), wave + hubs 59.4 / 7.3 (1.11x), all 72.7 / 18.2 (1.20x). t = 20: 35.3 / 9.9 (1.06x), 43.8 / 0.1 (1.04x), 70.0 / 13.3 (1.10x).
Bait (needs a click), 320 px: at age 0.8 the diff footprint is 11 to 19 %, at 1.6 it is 20 % for a high click and 81 % for a low one (the shell reaches the big near tube, which sits at one distance from the bait), peak 205 to 220 of 255 before the gold was lowered from 0.6 to 0.4. Click side: a click at screen-top 0.2 puts the diff centroid at y 0.14 to 0.17, one at 0.8 at y 0.46 to 0.49 (the correct order; pulled toward the middle because the shell is a region, not a point).

## Cost
Interleaved SwiftShader timing at 192 px, 5 rounds, median per-round ratio 1.13 x HEAD with no click (1.01 with three clicks live, inside timing noise).

## Proof limits
SwiftShader only, stills at t = 6 and t = 20; bead motion, wave travel and the flow reversal were not watched. The default view is dominated by huge near tubes, so the new detail shows in the lattice windows. The first bait tuning washed 80 to 94 % of the frame gold (the visible scene is only a few units deep); it was fixed by shortening the shell and adding a radius cutoff, then lowering the gold.
nan = 0 at t = 600 with audio and a held pointer, at all sliders max with audio 1, at Glow = 0 with all else minimal, and with three clicks at different ages. Real-GPU look not checked.

## Open, not changed
`fbm(pos * Branching Density + time * Network Mutation Speed)` multiplies time by a slider, so moving Network Mutation Speed reshuffles the whole lattice (at t = 600 a step of 0.1 is a 60-unit offset). No state to carry the phase; note only.
