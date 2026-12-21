# Notes: gen-growing-wreath-lights re-upgrade (2026-12-21)

Card: `BRIEFS-gen-growing-wreath-lights.md`. Three ideas, all in the existing main path. Saved params byte-exact; `description` extended only. No new params (the uniform exposes only `zoom_params.xyzw`, all four saved).

## Kept verbatim
Growth state in A(0,0) and the click regrow; three sprig layers, herringbone needles, frosted sprigs and treble glitter; berries; bow; wire; C9 bulb egg and socket; bulbs light from the bow upward; twinkle, mids chase, bass lift; hover brightens a bulb; wall bokeh and shadow; depth; alpha. A packing unchanged.

## Ideas in the diff
- 1 Kajiya-Kay needle glint (`sprigLayer`, `// ── Idea 1`): needle axis from the herringbone iso-lines (`dir * 0.9 + perp * sign(y)`), half-vector from the brightness-weighted direction to the lit bulbs (`lightDir`, accumulated in the bulb loop), `sin(T.H)^40` (frosted: `^90`, x1.8), treble gain. The caller colours it with the bulb light, so it is invisible until the lights are on. Not a §12.2 row (hair / fibre shading); no saturated formula used.
- 2 Filament heat (bulb loop, `// ── Idea 2`): (a) inrush `smoothstep(0, 0.012, ageOn) * (1 - smoothstep(0, 0.085, ageOn))` on `ageOn = lightPhase * 1.08 - f`. The window closes at 0.085 on purpose: the clock freezes when growth reaches 1, and the last bulb only reaches 0.108, so no bulb is left overdriven (a first sketch with `exp(-12 ageOn)` left the top bulbs at 38 % over for ever). (b) three-harmonic travelling wave (bass / mids / treble as harmonics 1 / 2 / 3, non-dispersive so it travels rigidly), three lagged taps (weights 0.5 / 0.3 / 0.2, 0.07 s apart) which low-pass the higher harmonics most, amber droop where it is cold. Audio-gated by construction (every term scales with a band).
- 3 Hand through the boughs: `sway()` backward warp (Gaussian 0.0125, flutter `0.65 + 0.35 sin`) on the sprig layers, x(1 + 2.2) toward the free ribbon tails on the bow; hovered bulb throws a four-point cross-filter star (`halo` term, scaled by the existing `hover`).

## Proof (SwiftShader, 384 px, 100 frames to t = 10, defaults)
Steady, silent, idle pointer: 7.2 % of pixels move > 0.02 and 3.6 % > 0.1 (needle glints only); meanL 0.111 -> 0.119. With audio (0.6, 0.5, 0.4): 26.6 % > 0.02 (bulb heat). Pointer on the right of the ring: star on the hovered bulb, needles pushed aside, 11.3 % > 0.02. Switch-on sweep frame (t = 6.9): amber / blue inrush flares sit on the front, settled bulbs behind it. nan 0, no validation error, T0 = 600 meanL 0.126 vs 0.128. Sliders 0 -> max, % moved > 0.02 at 192 px: Growth 66.5, Density 44.7, Twinkle 36.2, Glow 76.8. frameMs 144 -> 164 (+14 %).

## Limits
The glint is a coloured sheen at 384 px; at full size and frame rate it needs a real-GPU look. Real-GPU visual QA is external.
