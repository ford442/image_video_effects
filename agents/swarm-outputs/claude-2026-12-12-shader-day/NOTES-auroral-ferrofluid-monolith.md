# Notes: gen-auroral-ferrofluid-monolith re-upgrade (2026-12-13)

Card: `BRIEFS-auroral-ferrofluid-monolith.md`.

## Kept verbatim
The thirteen Ideas already in the header, the 2026-11-28 pole fix, the 2026-11-30 substorm rescue, the march rescue (shell jump, creep, bisect), the A packing (ACES display RGBA; the afterglow's read of C), the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff (no new march, no change to `map()`)
- 14, field-line rays: in the volume, the same dipole flux coordinate the surface glyphs use (rho^2 / r^3 about the pole in the twisted field frame, `log` banded) cuts thin rays through the curtain (`0.72 + (1.5 + 1.0 * bass) * smoothstep(0.7, 0.97, rayB)`), drifting at a constant 0.08 rad-of-band per second; bass is an amplitude only. Applied to the main curtain term, not to the alpha.
- 15, sheath spill: one `mapAurora` sample 0.45 off the surface tints the chrome with the local aurora colour (`* 0.55`, capped at density 2.0), scaled by exposure (`0.35 + 0.65 * smoothstep(0.1, 0.9, crest)`): spike flanks catch it, valleys much less. It sits before the ripple relief, so the capillary rings still modulate it.
- 16, onset surge: a click (the shader never read `ripples`) is placed on the ray the pointer cast, at the pillar's plane; the newest click of the last five seconds launches a folded front (radius `3.4 * (1 - exp(-0.9 age))` with a three-lobe fold) with a short wake, decaying `exp(-0.55 age)`. It lights the curtain where density exists and flashes over the metal by rim. Newest click only.

## Rescues in the diff
None found. Checked: pointer (screen-up = 0.5 - y matches uv.y up), time x audio (bands already constant-rate), pow bases, the afterglow in C (per-channel decay and `max`, so it cannot pile up), depth (near = 1 by this shader's own contract).
Every addition is gated by Aurora Intensity (rays and surge sit inside `den`, spill rides `mapAurora`, the surface flash multiplies `zoom_params.y`), so Aurora Intensity = 0 is bit-identical to HEAD (max difference 0.00000 with a live click, audio on, a held pointer, t = 600).

## Footprints against HEAD (320 px, params 0.5/0.8/0.3/0.9, audio 0.3/0.3/0.2, centred pointer, % changed by more than 2 % / more than 10 %, mean brightness)
t = 6: rays 45.0 / 2.1 (1.00x), spill 12.1 / 4.3 (1.02x), all 52.4 / 6.5 (1.02x). t = 18: 50.8 / 3.2 (1.00x), 13.2 / 4.8 (1.02x), 56.8 / 8.0 (1.02x).
Parked pointer (-1, -1, the idle state, 512 px, t = 6): 71 % / 4.5 % at 0.97x after the ray base was lifted from 0.6 to 0.72; the first cut dimmed the frame 6 % there because the far pole turns the rays into broad stripes.
Surge (256 px, click at x 0.30): at age 0.5, 19.9 % / 13.0 % (1.05x); at 1.5, 45.9 % / 22.3 % (1.09x), peak change 135 to 150 of 255. Side check on the screen-flipped image: a click at screen-top 0.25 puts the diff centroid at y 0.246 and one at 0.75 at y 0.729 at age 0.5 (the front starts under the click and then spreads toward the middle).

## Sliders (params at the JSON defaults, min to max, 160 px, 3 frames, % of pixels moving more than 2 %)
spike_length 86.3, aurora_intensity 98.9, magnetic_twist 95.7, fluid_metallic_response 56.9.

## Cost
Interleaved SwiftShader timing at 160 px: median ratio 1.11 x HEAD with no click, 1.10 with a click live (this shader is already about 1 s a frame at 160 px on SwiftShader, so it was the most expensive of the round to measure).

## Proof limits
SwiftShader only, stills at t = 6 and t = 18; ray drift and the surge's motion were not watched. nan = 0 at t = 600 and t = 1200 with audio, with a held pointer and with the pointer parked, at sliders max with audio 1, at all-zero, and with three clicks at ages 0.1, 2.5 and 4.9. Real-GPU look not checked.
The surge is the newest click only (a second click within five seconds takes over the first). The first strengths (gain 2.4 on the curtain, 0.5 on the metal; rays base 0.6) were too faint or too dim and were raised or rebalanced against the measurements above.
