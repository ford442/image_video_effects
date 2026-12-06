# Batch 67 notes — 2026-12-06

Branch `cursor/batch-67`. Cards in `BRIEFS.md` (written before the WGSL, revised after the HEAD renders for electric and ferrofluid only).

SwiftShader via `scripts/shader-minirender.mjs`. Linear PNG, storage orientation. Image effects used `SRC=img`. Audio 0.3, 0.2, 0.1. Mouse 0.5, 0.5, up. Not a real-GPU QA and not a thumbnail.

Sizes: 160 (image, mandala, solar), 112 (silk, ferro). Slider sweep at 80 or 64, 2 frames, pixel tol 18 on the RGB panel. A render width that is not a multiple of 16 fails the readback alignment and must be discarded.

## Per shader

### electric-contours
Kept: Sobel, two electrodes plus the cursor, equipotentials, field lines, discs, dielectric polarization, corona, click charges. A is still raw diagnostics.
Rescues: dead `plasmaBuffer[2/5/7]` now read mids/treble; arc and packet clocks no longer scale time by audio; depth is sampled at uv.
Add: potential-sign tint (blue positive, warm negative); integer-count primary lines.
HEAD meanL 0.53 std 0.34. Edit 72% of pixels moved. Still a field of spokes on the photo. Sliders all move 11–65%.

### rgb-distance-split
Kept: 7-tap lateral colour, secondary spectrum, ±1 orders, longitudinal defocus, Beer–Lambert on alpha.
Add: Seidel coma tail along the split; Petzval bowl from the blur slider.
About 11% of pixels moved against HEAD. Angle Offset endpoints alias (a full turn); the midpoint moves 49%. Blur moves the high-contrast spots only (~1% above tol 18) because the test image is smooth.

### gravity-lens
Kept: lens equation, counter-image, photon ring, sub-halos, μ, Doppler limb. z stays chromatic. w stays the dark-matter halo.
Add: tangential shear in the annulus outside the glowing ring; inner-disk ring in the gap between the photon orbit and the Einstein ring.
First placement sat under the existing ring and moved nothing. After the move, 10% of pixels differ and the inner ring is visible. Mass moves ~80%. Chromatic split is a fraction of a pixel at 80px (1.6% at the low end).

### luma-magnetism
Kept: luma gradient, bidirectional RK2, clump, held pole, contrast pile, cancellation seam, caps.
Add: Bloch wall on luma = 0.5; Barkhausen phase `sin(time·1.15 + cell hash)`.
About 6.5% of pixels differ. The wall reads as a bright seam between the light and dark discs. Displaced uv is clamped. Filament density moves ~2.5% (band edges). Radius at max moves 97%.

### fractal-noise-dissolve
Kept: warped fbm hole, shimmer, scorch, pinholes, cracks, embers, click rings on the mask.
Rescue: the second fbm drift is `time + treble·0.45`, not `time·(1+treble)`.
Add: pyrolysis blue just inside the flame; ash curl (one extra sample, radial, darkened).
19% of pixels differ near t = 2; 31% at T0 = 600 with the same audio, which is the clock rescue plus the ideas. All four sliders move 27–92%.

### encaustic-wax-blackbody
Kept: 5×5 blur, fbm height, cooling skin, brush ridges, terraces, meniscus, blackbody.
Rescue: `log(t−1)` is guarded. Default temperatures stay above that branch, so the guard is latent.
Add: wax bloom on unmelted skin; gravity drips below the cursor that extend `meltFactor`.
76% of pixels differ (the bloom is on most of the unmelted frame). stdL 0.106 → 0.099. The hot pool and the drips under it are still the subject. All four sliders move 23–85%.

### gen-plasma-mandala
Kept: sector fold, trig plasma, diocotron ring, click pulses, filament, sheath, X-point, cavity.
Rescues: bass adds phase instead of scaling the spin clock; the treble spark is smooth noise, not `hash(uv+time)`.
Add: cyclotron beads on the filament; inner column at half the ring radius.
35% differ near t = 2. At T0 = 600 the spin phase also differs (63%), which is the clock rescue. All four sliders move 21–99%.

### gen-solar-wind-ribbons
Kept: Parker centre, nearest-segment distance, scallops, striations, reconnection flare. Speed stays `time * slider`.
Add: sector polarity from `sign(bestSide)`; one Alfvén knot along `bestS`.
44% differ. Ribbons, striations and crossings remain. frameMs at 160 went 1226 → 880 (no extra `ribbonCentre` calls). All four sliders move 48–61%.

### gen-sentient-plasma-silk-nebula-forge
Kept: folded cylinders, braid knots, sphere blend, fold-count ply, curvature sheen, ion front. Spindle speed stays `time * slider`. No extra `map()` calls.
Add: shuttle band on the hit; filament striae on the shading normal.
36% differ. frameMs at 112 stayed ~190. Silk density, spindle and core glow all move ~100%. Colour Shift endpoints alias (the shift is inside `cos(τ·…)` so 0 and 1 are the same hue); the midpoint moves 87%.

### gen-abyssal-ferrofluid-singularity
Rescue, and it changes the picture: HEAD `smin`'d the sphere with a gyroid that is only 0..~0.3, so the ray hit one wall (stdL 0.06, meanL 0.46). The gyroid is now a signed displacement of the sphere (amplitude 0.045), which is what the comment already said. 100% of pixels differ. Full-frame meanL is 0.035 because the ball sits on black; the ball itself is spiked, with bead glints. March step is ×0.8.
Add: spike noses toward the cursor magnet; satellite beads on the tips.
Second rescue: Glow Intensity used a smoothstep that is zero on the visible surface, so the slider moved 0%. It now responds to radius around 1.5. After that, glow min moves 23% and max 32%. Spike density, pulse and iridescence move 9–16% (the ball is a minority of the frame). Pulse speed stays `time * slider`.

## Clocks left as rates
Solar Speed, silk Spindle Speed, ferro Pulse Speed, and mandala Spin Speed still multiply absolute time. That is the slider's job. Audio does not. Dragging them at a large uptime can phase-jump; a bounded offset would freeze the rate. Open call, not changed.

## Floor
`#include "_prelude.wgsl"` already present. No new `extraBuffer` writes. Saved params not edited. Naga precommit 10/10 after the last ferro edit. No JSON edits, so catalogs were not regenerated. Vitest and `npm run build` were not run; nothing outside these WGSL files and this notes directory changed.
