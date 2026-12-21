# Notes: gen-wof-silhouette-laser-cage re-upgrade (2026-12-21)

Card: `BRIEFS-wof-silhouette-laser-cage.md`. Four ideas, all in the render pass; seed and flood passes untouched. Saved params byte-exact; `description` extended only. No new params.

## Kept verbatim
Seed + 9× flood passes and their packing; three contour rings, normal spokes, build / snap envelope (`dropAmount` + 10 s segment at 0.72), hug flash, haze, backdrop dim, `_wof.wgsl` face guard (default off, held pointer moves it), dancers fallback, alpha, depth, A passthrough.

## Ideas in the diff
- 5 harmonic cage: ring k uses `bands[k − 1]` (plasmaBuffer[0].xyz): radius ×(1 + 0.07·band), width ×(1 + 1.1·band), gain ×(1 + 1.4·band). Identical to HEAD in silence.
- 6 corner diffraction: curvature of the iso-contour from how far the pixel→seed direction turns across ±8 px in x and y (`κ = turn/16`), boundary radius `R = 1/κ − d`; `corner = smoothstep(0.024, 0.006, R)·exp(−d/0.06)`. The rings split per channel by ±2.8 px·corner into spectral fringes; only the ring core is swapped, so the red sheath stays. First tries keyed on raw seed motion flagged every far ring (outside any convex shape the seed moves slowly) and beaded on the seed grid; the direction-turn form is smooth.
- 7 held-pointer pinch: `cageR *= 1 − 0.6·exp(−d²/0.18²)` near the held pointer, glow ×(1 + 0.8·pinch).
- 8 drop lock-and-flare: only while `snapE > 0.02`, 12 extra flood taps along the row gather ring energy into anamorphic streaks, ×0.25 over the cast so the silhouette still reads.
- Floor: emissive clamped to [0, 8] before ACES as in HEAD.

## Proof (3-pass graph, 384 px, 30 frames to t = 4)
Silent default: 4.6 % of pixels move (fringes at the dancers' hands and feet). Audio (0.4, 0.6, 0.8): rings swell per band. Click snap: white-hot hug, violet sparks at the hands, horizontal streaks. Held pointer at (0.3, 0.4): rings squeeze near it. **Face guard exactness:** Face Radius 0.5, held pointer, click, loud audio, over the photo: max |new − HEAD| inside the ellipse = 0.0. nan 0, no validation errors; naga-wasm valid.

## Open call (not changed)
The seed pass keys depth as `1 − depth > threshold`, while the library treats depth → 1 as near; with a real depth map the "near" silhouette may be the background. Pre-existing, outside this card; flagged for the owner.
