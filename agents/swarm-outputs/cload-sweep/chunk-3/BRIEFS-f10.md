# BRIEFS — fork f10 (chunk 3): particle_dreams_alpha, pixel-explode

## particle_dreams_alpha (artistic, image input)

**Frame graph.**
- HEAD writes writeTexture = ACES display RGB, with alpha = the volumetric alpha. Depth = the layer-weighted source depth.
- HEAD writes no A and reads no C. `grep` finds no chain in `multipassRegistry.ts`. particle-dreams-hdr.json only mentions this file in prose.
- NEW: A = ACES display RGB without the streak (writeTexture adds the streak). A.a is a history tag in band (-39,-38]: `A.a = -38.5`. writeTexture alpha and depth are unchanged.

**Idea Card 4 — warp streaks (THE READ, §12.9 I per-channel lag).**
- *Subject.* A zoom tunnel streams its layers outward from the zoom centre. Bright content flying out leaves a short radial streak, like warp-speed stars.
- *Read.* C is read where this pixel's content sat one frame ago: one 60 fps zoom step inward, `c + (uv - c) * (1 - k)`, with k from the mean layer zoom rate. The coord is clamped.
- *Hold.* Held ×(0.93, 0.88, 0.80). It is shown only where it is brighter than the current frame (`max()`).
- *Gates.*
  - A lead gate drops history far brighter than now.
  - The streak is weighted by ghost presence (the moving layer content).
  - The tag test ignores zero C and foreign C.
- *Static photo.* The chromatic base layer stays sharp; streaks come only from the moving ghost layers.
- *Formula family.* Per-channel lag / motion-masked history (§12.9 I). Not saturated.

**Idea Card 5 — dream motes.**
- *What.* The effect is named "Particle Dreams" but has no particles. Sparse glowing motes sit on a log-polar cell grid around the zoom centre. Their radial cell coordinate advances with time, so they drift outward with the tunnel and accelerate as they go (log-polar: equal steps in log r).
- *Cost.* One hash plus one exp per pixel. Hue follows the Color Shift rotation.
- *Interaction.* The warp-streak read turns them into short comets.

**§12.1.**
- Visible at defaults: the ghosts and motes always move.
- No new params. Saved params stay byte-exact.

## pixel-explode (interactive-mouse, image input)

**Frame graph.**
- HEAD writes A = writeTexture = ACES display RGBA, unread.
- Alpha = tile coverage vs gap. Depth: 0 = near.
- No chain.
- NEW: A.rgb = the same display RGB. A.a = history tag `-38 - heat*0.999`, holding the slot heat 0..1 in band (-39,-38]. writeTexture alpha is unchanged.

**Idea Card 8 — residual heat (THE READ): sockets and returned tiles cool with thermal inertia.**
- *Read.* C at the same pixel gives last frame's held slot heat. It is a scalar per pixel, with no reprojection, so it cannot smear spatially. `held = max(heatNow, prevHeat * 0.965)`.
- *Gap pixels.* The torn-socket ember uses the held heat, so a crater the blast has left keeps glowing and reddens as it cools. The ember hue already maps heat to dull red.
- *Tile pixels.* A tile that was blasted and has fallen back still glows at its bevel rim with the residual heat (the deficit, held − now). The rim cools from orange to red to nothing.
- *Safety.* Zero C or foreign C is outside the band, so held = now and the output is exactly HEAD. The gain is < 1, so it is bounded.
- *Static mouse.* The read adds nothing. It acts only while the pointer moves or after click craters.

**Idea Card 9 — heat shimmer.**
- Hot air over a crater refracts: tiles near hot sockets have their texture lookup wobbled by a small travelling sinusoid scaled by the local heat.
- Visible at defaults: the blast sits at the pointer.

**§12.1.**
- The neighbour loop dominates cost, about 430 ms/frame at 256² under SwiftShader. The read is a single fetch.
- No new params.
