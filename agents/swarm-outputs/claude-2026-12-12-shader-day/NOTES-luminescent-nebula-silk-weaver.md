# Notes: gen-luminescent-nebula-silk-weaver re-upgrade (2026-12-14)

Card: `BRIEFS-luminescent-nebula-silk-weaver.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Pointer. A held pointer at left 0.25, screen-top 0.20, 96 px, vortex diff against the same pointer not held: HEAD's centroid is at (x 0.752, y 0.777) from the top-left (a point reflection of the cursor, both axes); new (x 0.251, y 0.228). The diff covers 17.4 % of pixels on HEAD and 15.5 % now. The new vortex centre is the pointer's own camera ray met with z = 0 (`gMouseWorld`, set in main), so it follows the camera pan too.
2. Depth. `select(0, 1 - firstHit / 20, hit)` (a hit near = 1, a miss = 0 = nearest) is now `select(1, firstHit / 20, hit)`; the app's depth is 0 = near, 1 = far. Code-level; the harness does not export the depth texture.

## Ideas
- 5, shuttle pulses: `pow(0.5 + 0.5 sin(3.1 y - 1.7 t + 2 phase), 14)` along the thread coordinate qWorld.y (one sin and one pow per map call), added in the shell branch as `(2.4 + 1.6 treble)` of a warm gold.
- 6, bead lens glints: `CORE_COL * 7 * bead * pow(saturate(cosT), 6)`, reusing the HG term's `cosT` (view direction against the direction to the core).
- 7, click ripple: up to four live clicks (newest slots first, age < 3 s), each projected through the camera to the z = 0 plane in main; in the shell branch `exp(-(|p - c| - 2.4 age)^2 / 0.16) exp(-0.8 age) * 7`.

## Proof (128 px, defaults 2.0 / 0.05 / 1.5 / 1.0, audio 0.3 / 0.3 / 0.2, 3 frames, t = 3.2, baseline = HEAD plus the two rescues; % changed by more than 2 % / more than 10 %)
- shuttle pulses 25.5 / 6.7; bead lens 16.3 / 3.8; both 37.2 / 11.8 (1.17x brightness).
- click ripple (click at (0.5, 0.5), age 0.8, ring radius 1.9): 20.1 / 8.3 on its own.
- Sliders (min to max, 80 px, 3 frames, audio 0): flow complexity 87.8, ribbon width 99.8, iridescence 81.2, audio pulse 69.4 (% of pixels moving more than 2 %).
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks, a held parked pointer.
- My first gains (shuttle 0.9, lens 2.6 on a narrow cone, ring 2.2) moved 13 % / 0.7 %, 1.6 % / 0 and 11.5 % / 0.9 % of pixels: invisible, because everything in the shell branch is scaled by `dens * 0.1`. They were raised and the shuttle trimmed once it read as 1.2x brightness.

## Cost (SwiftShader, interleaved, 64 px, 4 rounds, vs HEAD)
1.03x with no click, 1.14x with two clicks live. The ideas add one sin and one pow to map() and a loop of at most four in the shell branch.

## Proof limits
SwiftShader only, stills; the pulses' travel and the ring's spread were not watched. Real-GPU look not checked.

## Open, not changed
The scene is displayed upside down: `uv.y = -uv.y` assumes storage row 0 is the screen top ("so world up is screen up"), but generative mode presents row 0 at the screen bottom, so world +y (and the nebula core at y 0.4) sits below centre. Flipping it moves every strand; it is the owner's call. The vortex is correct either way, because it is placed through the same camera as the pixels.
