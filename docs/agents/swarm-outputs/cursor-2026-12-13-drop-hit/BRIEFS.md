# Cursor 2 — 2026-12-13

Drop envelope + `gen-drop-hit-kit`, and a later pass on `gen-chronos-crystal-labyrinth`.

Cards written before the WGSL edits. SwiftShader only; not a real-GPU QA.

## Shared helper

The kit calls the drop envelope already on main in `public/shaders/_wof.wgsl` (`dropEnvelope`, `segmentPhase`, `dropLastHit`, `SEGMENT_6S` / `SEGMENT_15S`). That file is bundled, so the include resolves on a storage host. `_wof`'s tail is `exp(-3 * t / decay)`; the kit passes three times the tuned decay so the picture matches the envelope it was built against.

`_wof` is stateless and does not keep a bass onset. The kit stores last-frame bass, hit time, and phase in its own A→C (tag -81.5). Nothing goes in `extraBuffer`. A local `segmentHitCrossed` fires when the looping phase climbs through 0.62. A wrap from ~1 back to ~0 does not.

## gen-drop-hit-kit

New generative hybrid. One drop, five one-shots, same age.

IDENTITY: a night plate (the bound picture, or a porch with a warm window and a cyan rail) punched by a single musical drop — flash, shock ring, laser shards, a horizontal slam, and an amber afterglow — then it settles until the next drop.

KEEP: n/a (new shader). Procedural plate when the source is black. ACES on display only.

THE FIVE (all from `dropEnvelope` on one age; Kit Focus 0 plays all of them):
  1. Impact flash — white core, attack ~12 ms, decay ~55 ms.
  2. Shock ring — radius grows with age, width in pixels, cyan.
  3. Shard burst — eight fixed laser rays, cyan / magenta, longer decay.
  4. Bass slam — vertical pinch of the plate plus a horizontal shock line and letterbox.
  5. Afterglow — slow amber pool under the hit.

TRIGGERS (newest wins): segment clock crossing 0.62, a bass rising edge (refractory 0.22 s), a mouse press, a click ripple. Origins: clock and bass at center; press and click at the pointer.

PARAMS: Hit Decay, Clip Length, Kit Focus (0 = full set), Impact. All four read `zoom_params`.

A PACKING: state, not colour. A(0,0) = (bass, hitTime or -1, segment phase, tag -81.5). A(1,0) = (hit uv, mouse-down, tag -81.5). Other texels write the tag only. writeTexture = ACES display RGBA.

FORBID: extraBuffer envelope, time multiplied by audio or by a slider, a full-frame strobe.

## gen-chronos-crystal-labyrinth

SHADER: gen-chronos-crystal-labyrinth
IDENTITY: a flight through a folded octahedral crystal maze — blue-violet glass, hour-line caustics, fault seams, growth zones, corridor glow.
KEEP VERBATIM: the two abs-folds and the octahedron SDF; camera flight `z = time * 0.5`; dispersion / gravity / fold / glow roles and the four saved params (ids, names, defaults, ranges); fault seams, hour-line caustics, Cauchy fringes on those lines, growth zoning, corridor near-miss glow, step-count AO, chlorite phantom, violet wall-echo. A packing stays (held wall nearness, clock mod 8 s, 0, tag -92.5). Echo is still display-only, after ACES.
RESCUES (not ideas):
  - The fault displacement was `sin(p.z * 4 - time * (0.7 + mids * 0.15))`, so mids scaled absolute time. Silence is unchanged: `sin(p.z * 4 - time * 0.7 - mids * 1.2)`.
  - The flight `z = time * 0.5` walks out of the single fold, and by t = 600 the frame is only the background (meanL ~0.04). `mazeP` mirrors z every 16 units. The march is 20 and the camera looks along +z, so a longer period leaves the next copy out of reach. Inside |z| < 8 it is the identity. The camera rate is unchanged.
ADD:
  1. Cleavage-edge catchlight — octahedral edges (where two folded axes match) carry a thin trace and a tight Blinn flash on the existing light. On the hit, not in the march.
  2. Negative-crystal inclusions — a few cavities inside the fold cell, seen through the facet along the refracted ray (projection, not another march). Distinct from the one chlorite phantom shell.
  3. Ariadne thread — a warm hairline in the corridor valley (the two smaller folded axes), accumulated beside the existing near-miss glow, so the maze has one readable path.
FORBID: another Cauchy/AO/Fresnel row, a new slider, extra `map()` calls inside the 100-step march, retuning the echo tag or the camera rate.
A PACKING: unchanged. New ideas are display-only on writeTexture.
