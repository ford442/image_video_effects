# Notes: gen-buddhabrot-aura re-upgrade (2026-12-14)

Card: `BRIEFS-buddhabrot-aura.md`. Three rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD, 192 px; identities against a HEAD-plus-rescues build)
1. Pan y. HEAD with the pointer at y 0.8 equals the fixed shader with it at y 0.2 in 100 % of pixels (0.0 % differ); HEAD at 0.2 vs fixed at 0.2 differ in 34.8 %.
2. Click kick. HEAD with a click at (0.3, 0.8) equals the fixed shader with a click at (0.3, 0.2) (0.0 % differ); at the same coordinate they differ in 2.4 % (the kick is small: HEAD's whole click effect moves 2.0 % of pixels at age 0.5).
3. Parked pointer. HEAD with the pointer at the centre vs off-canvas: 65.7 % of the frame changes; the fixed shader off-canvas matches HEAD's centre exactly (0.0 %).

## Ideas
- 5, probe orbit: per pixel, 20 squarings of one c; the distance to each segment `exp(-d^2 / (5 px^2))` and a bead at each point `exp(-d^2 / (20 px^2))`, `px = scale / res.y` plane units per pixel; stops at |z| > 4 so the squaring cannot overflow. The probe is `(pointer - 0.5) * scale + mouseC` (the plane point under the cursor, in the same convention as the pixel) when a pointer is live (not parked, not at the exact centre) and `(-0.45 + 0.85 sin(0.13 t + 0.5), 0.75 sin(0.17 t + 2))` otherwise.
- 6, boundary filament: `dz = 2 z dz + 1` tracked on sample 0 only (the sample index is uniform, so the branch is free; one sample stands for the four), clamped to 1e15 so a long orbit cannot overflow to NaN. At the bailout radius 2 the estimate is a factor of a few short of the true distance (the first version was a cloud 10+ px wide); three more squarings past the bailout, only at escape, take |z| well past 16 and it becomes a glow a few pixels wide.
- 7, interior period tint: for a sample that never escaped, six more squarings from where it stopped; the first lag k with `|z_k - z_0|^2 < 2.5e-5` is the period (slow orbits near the boundary find none, get no tint, and keep HEAD's dust). A private 7-entry palette, `periodPal`.
- The first gains were invisible: this ACES curve maps an input of 1.0 to 0.28 (the frame mean is luma 0.10), so the filament (1.1 -> 4.0), tint (0.55 -> 2.2) and probe (0.9 -> 5.0) were raised.

## Proof (256 px, defaults 0.6 / 0.7 / 0.5 / 0.65, audio 0.3 / 0.3 / 0.2, 3 frames, t = 6.3; baseline = HEAD plus the rescues; % changed by more than 2 % / more than 10 %)
- probe 15.3 / 1.4 (wandering), 12.5 / 0.6 at t = 20.3, 6.8 / 3.3 on the pointer; filament 17.3 / 9.8; period tint 15.2 / 15.0; all three 38.2 / 26.0 (mean luma 22 -> 32 of 255).
- Sliders (min to max, 128 px, % of pixels moving more than 2 %): orbit threshold 75.6, density scale 92.8, mouse zoom 78.1, aura 100.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks (one at age 0), a parked pointer, a pointer at the corners.

## Cost (SwiftShader, interleaved, 128 px, 15 rounds, vs HEAD)
1.26x overall (HEAD plus the rescues is 0.93x of HEAD, noise). Ablated against the rescue-only baseline: probe 1.00x, filament 1.22x, period tint 1.11x. SwiftShader frame times here swing 40 to 117 ms, so the ratios are within a few percent. An earlier version with the distance estimate on all four samples measured 1.40x; it is now on sample 0 only.

## Proof limits
SwiftShader only, stills; the probe's motion was not watched. Real-GPU look not checked.

## Open, not changed
1. Mouse Zoom: scale = 2 + 2 zoom, so a larger value shows more of the plane (zooms OUT); the description says the mouse zooms in. It is also the pan's reach. I left the direction because it is the slider's saved meaning.
2. `depth` is the constant 1 (config.w is the resolution, not a depth input), so `caStr` and the alpha factor are constants; removing it would not change a pixel.
3. The frame is dim by design (aura 0.65 through a curve that maps 1.0 to 0.28).
