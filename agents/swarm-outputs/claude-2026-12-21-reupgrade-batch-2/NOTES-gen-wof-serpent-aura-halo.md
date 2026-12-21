# Notes: gen-wof-serpent-aura-halo re-upgrade (2026-12-21)

Card: `BRIEFS-gen-wof-serpent-aura-halo.md`. Four ideas. Saved params byte-exact; `description` extended only. No new params.

## Kept verbatim
Chamfer distance field in A (r distance, g body) and its relaxation; state texels (0,0) and (1,0) with their packing and init marker; body from depth or dark shapes; halo gold / rose / violet with flame tongues; the two braided strands with scales, eyes and over / under; silhouette rim; drop envelope (click, bass onset, 10 s build-hit-settle) and the shell; `_wof.wgsl` face guard (`emis * fg`, source never tone-mapped); porch and dancer fallback; ACES scheme; depth; alpha.

## Ideas in the diff (comments are numbered 5-8 because the file already has Ideas 1-3)
- Card 1 / `Idea 5` counter-rotating filaments: two threads, radial path `orbitBase * (1 + 0.45 sin(5 theta + 2.5 t))`, dashes `sin(36 theta + 3.5 t)` (integers, no seam; `+` makes them rotate against the strands, which drift with `phi - t * 0.055`), pass under the top strand.
- Card 2 / `Idea 6` ionized afterglow wake: `wakeNew = max(deposit, prev * exp(-dt / 1.4))` in A.b (strand A) and A.a (strand B), deposit from the strand's narrow core (`sA.y`, `sB.y`; a first version used the broad cover and thickened the strands instead of trailing them), rendered only where `wakeNew > deposit`, white-hot while bright. State texels (0,0) and (1,0) are excluded from the read and from the neighbour reads (already skipped).
- Card 3 / `Idea 7` strike arc: aim = `dropLastHit()` or the held pointer when the guard is off (held moves the guard when it is on, so the two never fight). Thirteen-point polyline of a bulging, slithering curve from the body centre, tapered, scale chevrons, gold fang; reach eases over 0.2 s; click-driven drops only; hidden under the body so it leaves the outline.
- Card 4 / `Idea 8` drop corona: streamers from noise on the unit circle (`cos`, `sin`), so no `atan2` seam; reach `ext * (0.9 + 1.7 drop) * (0.5 + 0.9 ray)`; `drop * smoothstep(0.02, 0.12, drop) + 0.12 * build`.

## Proof (SwiftShader, 384 px, 90 frames to t = 6, defaults, light bass)
Steady: 22.6 % of pixels move > 0.02, 13.1 % > 0.1, meanL 0.347 -> 0.375 (threads, wake, faint corona hint from the build). Click at (0.9, 0.62), 0.45 s old: tapered serpent reaches the click and ends in a gold fang, corona streamers fan out. **Face guard exactness** (guard 0.6, click and audio running): max |new - HEAD| over 11,340 pixels inside the ellipse = 0.0. nan 0, no validation error; T0 = 600 meanL 0.373 vs 0.375; SRC=img nan 0. Sliders 0 -> max, % moved > 0.02 at 192 px: Aura 90.2, Serpents 26.4, Threshold 0.0 with no source (it only keys the body from footage; 75.9 % with SRC=img, as at HEAD), Face Guard 30.5. frameMs 107 -> 132 (+23 %).

## Limits
Click-driven strike only; audio and segment drops have no aim. The wake is screen-fixed (a long exposure), not carried with a moving figure.
