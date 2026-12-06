# NOTES — cursor/batch-69 (2026-12-06)

SwiftShader only. Not real-GPU visual QA. PNG rows are storage order; the ferrofluid frame is judged with that flip in mind (spikes sit in the upper storage rows, which the generative present puts at the bottom).

No §12.2 row is new except vorticity confinement on `mouse-fluid-coupling` (16 files before this batch, not saturated). Cauchy, cos⁴, speed-thinning, and crevice AO stay in the headers they already had. No shared spring, shockwave, or palette.

## Per shader

### dimension-slicer-guided
Kept: slice / distortion / angle / aberration, depth-snapped edge, rift-normal aberration, guided window.
Added: variance-adaptive epsilon (flat windows loosen epsilon); occlusion lip (negative side of the slab edge goes dark).
A packing: ACES display RGBA, C unread.
HEAD 96²: meanL 0.495, stdL 0.167, frameMs 49. Edit: meanL 0.489, stdL 0.167, frameMs 40. The lip is the dark face on one side of the bright cut. Sliders move 82% / 41% / 31% / 29% of pixels (slice, distortion, angle, aberration).

### mouse-neural-dreamscape
Kept: grid, pointer activation, packets, Hebbian trace in A.g.
Added: saltatory nodes along each lit wire; refractory gap just behind the packet (trace is applied after, so a quiet wire still remembers).
Rescue: Pulse Speed no longer multiplies absolute time (default 0.4 keeps the old rate). ACES on writeTexture only. A stays (activation, connection memory, 0, 0).
HEAD 128²: meanL 0.271, stdL 0.267, frameMs 65. Edit: meanL 0.356, stdL 0.160, frameMs 100. The mean jump is the tone map on the photo; the web is still the cluster under the pointer. Sliders: density 7%, radius 19%, pulse 2.2%, synapse 5%. Pulse is a thin packet on a thin wire, so few pixels, and it does move.

### chroma-shift-grid
Kept: modes 0/1/2, Cauchy split, pointer-local gain, 16×16 cells.
Added: cell phase sweep (Animation Speed offsets phase by cell); rim-weighted channel split; grout from the edge distance that used to drive only alpha.
Rescue: Animation Speed no longer multiplies absolute time. Lens Distortion was `dist²` in UV and moved 0.1% of pixels; the bow is now in cell radii (0 at center, 1 at the edge). Re-sweep: lens 35%, chroma 51%, anim 38%, mode 32%.
HEAD 96²: meanL 0.464, stdL 0.170, frameMs 75. Edit: meanL 0.391, stdL 0.212, frameMs 38. The grout is the dark rib between cells.
A packing: ACES display RGBA, C unread.

### mouse-voronoi-mosaic
Kept: ripple Voronoi, crown-glass bow, dark lead, inner rim, age patina.
Added: facet relief (one tilt per cell, masked off the lead); bottle-green thick edge next to the came.
Rescue: Shatter Strength no longer multiplies elapsed. Default 0.5 keeps the old spin rate 0.25 rad/s. The slider still scales, shifts, bows, and offsets phase.
HEAD 128² with three ripples: meanL 0.485, stdL 0.165, frameMs 38. Edit: meanL 0.487, stdL 0.164, frameMs 37. Sliders: shatter 91%, edge 27%, color 96%, glass 67%.
A packing: ACES display RGBA, C unread.

### interactive-pixel-wind-structure
Kept: structure-tensor flow, coherence gate, LIC, held gust, shift as channel split, trail from C.
Added: saltation specks on coherent flow (stable hash, slow pulse, Turbulence scales them); cross-gust braid of the wind vector before the LIC step.
Rescue: ripple ring no longer uses `pow` on a negative base; flow normalize is guarded; alpha follows coherence (HEAD meanA was 1.0, edit 0.85); ACES on writeTexture only so the trail does not tone-map twice.
A packing: pre-ACES display RGBA in A. Changed from storing the same vec4 as the display.
HEAD 80²: meanL 0.364, stdL 0.093, frameMs 59. Edit: meanL 0.497, stdL 0.096, frameMs 51. Still a smeared flow. The mean jump is the tone map. Sliders: strength 99%, turbulence 95%, trails 100%, shift 93%.

### mouse-fluid-coupling
Kept: advection of vel and density, speed-thinning, Kármán street, ripple injection.
Added: vorticity confinement from the stored velocity (§12.2D); film rim where density changes, scaled by Color Absorption.
Rescue: extraBuffer[133..136] was cleared every frame, so mouse velocity was always 0 and both old ideas were inert. C.z was an unread fake curl. It now packs the pointer (11 bits each). Deposit raised from 0.018 to 0.07. The photo is carried by `vel * px`, and Color Absorption scales that grab and a warm tint. Specular is a stable spatial hash with a slow pulse, not a per-frame re-roll.
A packing: vel.xy, packed pointer, density. ACES on writeTexture only.
HEAD 128² with a drag: the photo, no trail. meanL 0.504, frameMs 51. Edit: a curved smear and, with the pointer held still, a rimmed pool. frameMs 54. A drag versus a still pointer moves 8.5% of pixels. Sliders: viscosity 2.2%, stir radius 13%, color absorption 2.4%, vortex 9.4%. Viscosity and color act on the trail, which is a small part of the frame.

### gen-harmonic-ferrofluid-kinetics
Kept: inverted Voronoi spikes, pinch, crest glint, three-tap AO, held mound.
Added: labyrinth in the troughs (gated by 1 − spikeField); orange tip transmission scaled by Subsurface Intensity, added beside the existing fresnel term.
Rescue: Flow Speed no longer multiplies absolute time. Default 1.0 keeps the old phase rate; the slider sets wavelength (0.5 at that default). Pointer y is `1 - zoom_config.z`, matching other gen files.
A packing: ACES display RGBA, C unread.
HEAD 64²: dark sheet, bright crests, meanL 0.070, stdL 0.034, frameMs 277. Edit: meanL 0.070, stdL 0.033, frameMs 182. About 19% of pixels moved; the troughs pick up the maze and some crests go warm. Sliders: spikes 34%, flow 28%, gloss 14%, subsurface 34%. Not a doubled frame time.

### perspective-tilt
Kept: yaw-pitch plane, vanishing falloff, grazing smear, cos⁴, card-edge bevel.
Added: mount board just outside the print square; cylinder bow along the card, amplitude from how far the pointer has actually tilted (centered pointer, no bow).
A packing: ACES display RGBA, C unread.
HEAD 128²: meanL 0.413, stdL 0.222, frameMs 28. Edit: meanL 0.419, stdL 0.211, meanA 0.911 (was 0.868), frameMs 19. The brown margin is the mount. Sliders, pointer offset: tilt 82%, distance 63%, pitch 56%, scale 92%.

## Gates
Naga precommit 8/8. extraBuffer audit: 0 new violations. Dead-slider audit on these eight: 0 new. Lists regenerated for the two feature tags (`upgraded-rgba` on neural and wind). Ledger recorded for these eight only.

`npm run test:ci` in this worktree: 20 failed, 2195 passed. The failures are timeouts (renderer spies, 5s UI tests, two 240s numpy sims) while the machine was also rendering. `shaderDefinitionSchema.test.ts` passes on its own, 10/10. `SKIP_WASM_BUILD=1 npm run build` succeeded.

T0=600 renders of chroma, neural, voronoi, and ferrofluid: nan=0, meanL stayed in the same band as the t≈0 frames.

This batch is the `cursor/batch-69` worktree at `/tmp/iv-batch-69`. The main checkout was on `cursor/batch-68` with a different uncommitted set, so these files were not left in that tree.
