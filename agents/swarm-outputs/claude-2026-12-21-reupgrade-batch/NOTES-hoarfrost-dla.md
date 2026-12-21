# Notes: gen-hoarfrost-dla re-upgrade (2026-12-21)

Card: `BRIEFS-hoarfrost-dla.md`. Three ideas, no rescues. Saved params byte-exact; `description` extended only. No new params.

## Kept verbatim
Sobel edge detection, ballistic needle extension, 35° spur rule, shielded nucleation, breath melt, click gust nuclei (same hash, radius, length), silver facet shading, fresh brightening, tip glint, garden fallback, alpha, depth. A packing unchanged; A.w on clear pixels now may hold a sublimation time (`.xyz` stay 0, so the "clear air" test `x < 0.5` is unchanged).

## Ideas in the diff
- 1 pointer gust steering: hovering (not held, on-canvas — the app sends (−1, −1) off-canvas) bends the nucleation wind `windL = normalize(mix(wind, radial·2.5, exp(−d²/0.22²)))`. Only new needles lean (growth is ballistic).
- 2 prismatic backlight scatter: `devi = |dot(needleDir, lightPerp)|`, spectral ramp from `|3·devi − (1.4, 2.0, 2.6)|`, mixed onto the needle by `backlit·smoothstep(0.2, 0.6, devi)·(0.6 + 0.3·fresh)`; backlight = local picture luma (source) or the fallback moon.
- 3 click sublimation burst: ring `R = 0.16·√(age/0.45)` clears ice frozen before the click (`state.w < rp.z`) and stamps A.w; mist `exp(−age/0.5)` with sparse 12 Hz glitter on cleared pixels; soft bright front on the ring. The click's own nuclei (stamped after rp.z) survive and regrow.

## Proof (256/384 px, 60–90 frames, defaults)
Silent default, pointer off-canvas: 0.75 % of pixels move (prism over the moon glow), max 0.07. Over the synthetic photo: needles in front of the bright disc turn blue / green / gold; dark areas stay silver. Hover at (0.3, 0.25): needles near it lean radially, 5.9 % of pixels. Click: cleared ring + vapour front. nan 0, no validation errors; naga-wasm valid; extraBuffer unused.
