# Notes: gen-prismatic-crystal-growth re-upgrade (2026-12-14)

Card: `BRIEFS-prismatic-crystal-growth.md`. Five rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD; 160 to 192 px)
1. Material. Pixels changed by the fix, % over 2 % / over 10 % (audio 0.3 / 0.3 / 0.2): t = 6: 0.8 / 0.4, t = 20: 14.9 / 0.5, t = 35: 4.7 / 0.9, t = 50: 2.9 / 2.1, t = 70: 6.1 / 2.8, t = 100: 4.2 / 0.8. On the pixels that changed by more than 10 %, HEAD's luma is 0.05 to 0.10 and the fixed shader's is 0.35 to 0.48: a crystal that was near-black is now a crystal. (The over-2 % column at t = 20 is small shifts, mean -8.5 / -5.1 / -2.6 of 255 on those pixels with HEAD darker, on one large octahedron's silhouette and a scatter of small far crystals; the near-black direct hit is the over-10 % patch. I did not trace which shading path produces the small shifts; that they are crystals shaded by the ground branch, seen through a translucent facet or far away, is my reading, not verified.)
2. Click. Y mirror: HEAD with a click at (0.3, 0.8) equals a y-flip-only build with one at (0.3, 0.2) (0.0 % differ). Together with the aspect correction, HEAD at (0.3, 0.2) vs the fixed shader differs in 4.4 % (the seed is a small flash).
3. Parked pointer. HEAD at the centre vs HEAD off the canvas: 98.8 % differ; HEAD at the centre vs the fixed shader off the canvas: 0.0 %.
4. Time x bass. Only the growth sees the audio (every other audio term pinned), bass 0.2 to 0.6, % of pixels changed: HEAD 18.6 / 90.3 / 25.2 / 0.0 / 0.0 / 0.0 at t = 6 / 20 / 30 / 45 / 50 / 90 (the size jumps harder the later it is, then the audio goes dead when growth clamps); fixed 13.5 / 48.9 / 50.2 / 53.0 / 50.5 / 51.4.
5. Smoothstep edges. On this GPU the reversed and forward forms are bit-equal (0.00 % differ); a hardening, not a visible change.

## Ideas
- 7, breathing: `crystalSize(growth, rand, rand2, t) = mix(0.1, 0.8, growth) * (0.6 + 0.4 rand) * (1 - 0.16 breathe smoothstep(0.3, 0.9, growth))`, `breathe = 0.5 + 0.5 sin(0.37 t + 2 pi rand2)`; used by `crystalLattice` and `growthZoning` (each had its own copy of the size).
- 8, pleochroism: `crystalAxis` is the crystal's local y axis in world space (the row of its rotation matrix), `hue + 0.22 smoothstep(0.1, 0.9, |dot(rd, axis)|)`.
- 9, flecks: `crystalFlecks` samples the refracted inner point (the zoning's own trick), the crystal's frame at 6 per unit, `step(0.7, hash)` of the cells, `1 - smoothstep(0.16, 0.42, d)` dots, a per-fleck twinkle `0.5 + 0.5 sin(t (2 + 4 h) + 40 h)`, gain 4.5 with `(0.6 + 0.8 treble) (1 - 0.5 fresnel)`.

## Proof (160 px, defaults 0.5 each, audio 0.3 / 0.3 / 0.2, 2 frames; baseline = HEAD plus the rescues; % changed by more than 2 % / more than 10 %)
- Ideas-off build equals the baseline: 0.0 / 0.0 (no click and with a click, parked pointer too): the `crystalSize` refactor is the identity at zero gain.
- t = 20 / 45 / 70: breathing 20.6 / 10.1, 56.4 / 26.2, 59.0 / 29.2; pleochroism 60.6 / 43.9, 74.5 / 54.9, 64.4 / 46.0; flecks 0.4 / 0.1, 2.0 / 1.3, 1.8 / 1.3; all 66.0 / 48.6, 86.1 / 63.2, 79.2 / 58.7. Breathing is small at t = 20 because it fades in with growth.
- The flecks are sparse by design: about 1.3 % of pixels at the default, brightening those by about 70 / 255. Raising the gain from 1.6 to 4.5 and the density from one cell in five to three in ten moved the footprint from 1.3 % to 2.0 %, so coverage, not gain, is the limit.
- Sliders (min to max, 128 px, t = 30, % of pixels moving more than 2 %): growth rate 77.0, crystal density 87.2, prism intensity 52.3, caustic strength 50.0.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks (one at age 0), a parked pointer, the pointer at the corners held.

## Cost (SwiftShader, interleaved, 128 px, 11 rounds)
All three vs HEAD: 1.04x at t = 20 and 1.03x at t = 45; HEAD plus the rescues 0.93x. Frames are about 30 ms, so the single-idea ablations (breathing 0.90, pleochroism 1.30, flecks 0.89 vs the baseline) are noise and the full 1.03 is the figure to trust.

## Proof limits
SwiftShader only, stills; breathing and the twinkle were not watched in motion. Real-GPU look not checked.

## Open, not changed
1. Growth saturates at about 57 s at the default rate and Growth Rate then does nothing; the breathing keeps the lattice moving but does not give the slider back its range.
2. Pleochroism recolours every crystal as the view angle changes (hue turn 0.22), a large footprint by construction; lower the turn if it reads too busy.
3. The camera glides with a fixed +z view and the sky gradient is brighter at the bottom: left as the scene's design.
4. The material rescue changes the look of the one crystal in ten that was dark (now shaded as a crystal).
