# NOTES — cursor/batch-66 (2026-12-06)

Ten second-pass upgrades. Cards are in `BRIEFS.md`, written after the HEAD renders and before the WGSL. No §12.2 formula was added. Saturated rows already on a file (geode's orbit trap, Beer–Lambert, step AO; honey's meniscus) were left as they were.

Proof renders: SwiftShader, `384²`, 20 frames, tEnd 4s, JSON defaults, pointer `0.5,0.5,0`, audio `0.3,0.2,0.1`. Image effects `SRC=img`. `nan=0` on every render. Pixel diffs are the left (linear RGB) panel, a pixel counts as moved when the channel-sum delta exceeds 12.

`frameMs` on this VM jumps around for the same file (unmodified yggdrasil ran 266 ms and later 1095 ms). Nothing in this pass doubled a shader's work except vortex, which added three texture taps (272 → 396 ms). A branch-collar swell inside the yggdrasil march was tried and dropped for that reason; the pores are shading only.

## Per shader

### luma-slice-interactive
Kept: slice luma, parallax, ragged seams, velocity smear, bevel and shadow, IQ fringe, scanline. Params unchanged.
Added: stiction on slides below a small floor; a warm rebate leak on seams where neighbouring strips differ.
A packing: ACES display RGBA, C unread.
HEAD meanL 0.493 stdL 0.171 frameMs 122. Edit 7.8% of pixels moved, meanL 0.493.
Sliders, min→max at 160²: Intensity 39%, Slice Density 29%, RGB Shift 85%, Phase 22% (the first floor was high enough to pin every centered strip, which zeroed Phase; the floor now sits under that sine).

### reality-tear
Kept: curl, fiber pull, void parallax, click rifts, the four params.
Added: ash on the outer half of the burn, a charred lip just inside the hole, photo strands across the void on the existing fiber bins.
Rescues: deleted the extraBuffer spring (it was reset every frame, so the tear already sat on the pointer). Sector voices read bass/treble plus FFT bins instead of `plasmaBuffer[1..]`, which the engine never writes. Void snow holds for a quarter second instead of re-rolling every frame.
A packing: ACES display RGBA.
HEAD meanL 0.497 stdL 0.173. Edit 9.3% moved, meanL 0.489.
Sliders: Tear Size 89%, Jaggedness 10%, Burn Edge 24%, Static 9%.

### scanline-sorting
Kept: the 16-wide bitonic sort, rank tint, threshold streak, sort-front tear, chromatic edge.
Added: a dark blanking line on the trailing lip of the band; blue taken from one lane back in the sorted run.
Rescues: Auto Speed no longer multiplies absolute time. Above the existing 0.01 gate the band crawls at a fixed rate and the slider is a phase offset; 0 still follows the pointer. The tear's row hash drifts at `time * 0.7` instead of `time * 7`.
A packing: ACES display RGBA.
HEAD meanL 0.434 stdL 0.181 frameMs 1874. Edit 2.7% moved (the band is a strip of the frame), meanL 0.429, frameMs 1653. No new texture fetches.
Sliders: Threshold 12%, Scan Width 48%, Auto Speed 16%, Direction 45%.

### gen-abyssal-geode-matrix
Kept: the octahedron fold, domain repeat, well ahead of the camera, veins, absorption, five-tap AO.
Added: druzy points on lit faces (scaled by Glow Intensity); grit darkening the floor of each repeated cell. Shading only.
Rescue: Fractal Speed no longer multiplies absolute time. Default 1.0 keeps HEAD's spin rate. The slider offsets fold phase. Speed 0 does not freeze the crystal; it shifts phase. At t=600, speed 1 vs 2.5 still moves the picture (the fold is sensitive) but the offset does not grow with uptime.
A packing: ACES display RGBA, C unread.
HEAD meanL 0.290 stdL 0.120 frameMs 1319. Edit 18.5% moved, meanL 0.283, frameMs 1081.
Sliders: Gravity Pull 0% with the button up (the well is gated on it, unchanged) and 75% while held. Fractal Speed 97%, Glow 100%, Detail 96%.

### honey-melt
Kept: hex cell, sag, capillary, meniscus, amber SSS, the four params.
Added: a pale wax lid on unmelted cell centers; a narrow drip of sagged honey below the pointer.
A packing: ACES display RGBA.
HEAD meanL 0.531 stdL 0.129 frameMs 110. Edit 10.5% moved, meanL 0.537, frameMs 146 (one extra sample). The drip is the vertical amber streak under the pointer, and it shows in the alpha panel.
Sliders: Cell Size 77%, Melt Radius 98%, Distortion 41%, Softness 80%.

### paper-cutout
Kept: luma sheets, height-weighted shadows, lit edge, jitter, deckle, tooth, click rings.
Added: the cast shadow takes the higher sheet's color; where the drop is still a lower sheet two pixels toward the light, the white core is a second pixel wide.
Rescue: deleted the extraBuffer light spring. It was wiped every frame, so the light was already the raw pointer. Picture unchanged by that deletion alone.
A packing: ACES display RGBA, C unread.
HEAD meanL 0.331 stdL 0.171. Edit 2.3% moved, all of those pixels brighter, about a third of them also shifted in chroma. The circle rims read thicker.
Sliders: Layers 81%, Shadow Dist 5%, Softness 5%, Separation 16%.

### vortex-prism
Kept: the 7-tap fan, Rankine core, shear caustics, per-channel alpha.
Added: a free-surface dimple (the eye magnifies inside the existing falloff); a three-tap reversed bow and the dark gap between the bows.
A packing: ACES display RGBA.
HEAD meanL 0.505 stdL 0.176 frameMs 272. Edit 76% moved, meanL 0.525, frameMs 396. Still the same spiral, with the checker larger in the eye.
Sliders: Twist 99%, Prism 72%, Radius 100%, Smoothness 98%.

### gen-chrono-erosion-feedback-melting
Kept: curl flow, lane-scaled decay, 16px block carry, smudge, click vortices, pre-ACES history in A.
Added: caramel darkening on the fast lanes only; a one-pixel crack where a pixel's flow disagrees with its block's vector. An earlier version caramelized the whole frame and drew a grid on every block edge; both were pulled back.
Rescues: the bass shock and the beat inversion crossfade instead of popping. At the test audio (bass 0.3, sum 0.6) both stay off, matching HEAD.
A packing: HDR display colour in A (≤ 1.5, pre-ACES); ACES on writeTexture only. Alpha in A stays 1.
HEAD meanL 0.542 stdL 0.143 frameMs 333. Edit 36% moved, meanL 0.529, frameMs 222. Block stair-steps on the dark circle remain; the full-frame grid does not.
Sliders: Decay 100%, Flow 98%, Turbulence 55%, Feedback 99%.

### quantum-fractal
Kept: the iterate-and-accumulate loop, both centers, the phase fringe, the phase pull, the colormap mix.
Added: nodal darkening where the two phases oppose; fractal brightness following source luma, so the test circles read through the pastels.
Rescues: Edge Glow no longer multiplies absolute time. `spin = time * 0.3 + (glow - 0.3) * 6`, and every former `time * k * glow` is `spin * k`. At 0.3 the rates match HEAD. Iterations (JSON 0..1) used to be `max(10, param)`, so the whole range was 10; it now maps to 4..16 and 0.5 is still 10. The tunnel factor's magnitude is held at ≥ 1. On the proof frames t=0.2..4.0 it was already ≥ 1, so that still matches. At t=600 HEAD had damped to a flat wash (meanL 0.702, stdL 0.048, spirals gone). The edit at t=600 is a fractal again (meanL 0.581, stdL 0.090).
A packing: ACES display RGBA.
HEAD at t=4: meanL 0.706 stdL 0.052 frameMs 302. Edit 86% moved, meanL 0.637 stdL 0.086, frameMs 310.
Sliders: Scale 100%, Iterations 99%, Entanglement 99%, Edge Glow 100%.

### gen-celestial-yggdrasil-matrix
Kept: the KIFS fold, sphere/cylinder, buds, sap, rings, furrows, heartwood, node halos, the leaf swarm.
Added: short pale lenticels between the furrows; lichen on dry bark (green specks on the sphere, furrows left bare).
Rescue: Plasma Flow no longer multiplies absolute time. At the default 0.5 the flow and both sap rates match HEAD. The slider offsets phase (33% of pixels across its range).
A packing: ACES display RGBA.
HEAD meanL 0.129 stdL 0.082 frameMs 266 (and 1095 on a later run of the same file). Edit 4.8% moved, meanL 0.131 stdL 0.084. The dashes and the green specks are on the sphere; the wire cage is the same cage.
Sliders: Branch Complexity 40%, Plasma Flow 33%, Gravity Warp 40%, Glow 35%.

## Slider sweep

160², 4 frames, tEnd 2s (chrono 8 frames, geode and ygg 3), pointer `0.5,0.5,0` except the gravity retest. Percent of pixels moved from each param's JSON min to its max:

| shader | p1 | p2 | p3 | p4 |
|---|---|---|---|---|
| luma-slice | 39 | 29 | 85 | 22 |
| reality-tear | 89 | 10 | 24 | 9 |
| scanline-sorting | 12 | 48 | 16 | 45 |
| geode | 0 up / 75 held | 97 | 100 | 96 |
| honey-melt | 77 | 98 | 41 | 80 |
| paper-cutout | 81 | 5 | 5 | 16 |
| vortex-prism | 99 | 72 | 100 | 98 |
| chrono-erosion | 100 | 98 | 55 | 99 |
| quantum-fractal | 100 | 99 | 99 | 100 |
| yggdrasil | 40 | 33 | 40 | 35 |

## Floor
Bindings stayed on `#include "_prelude.wgsl"`. No extraBuffer writes remain in these ten (the two dead springs were removed). Saved params were not edited. Naga precommit gate passed on all ten after the last edit.
