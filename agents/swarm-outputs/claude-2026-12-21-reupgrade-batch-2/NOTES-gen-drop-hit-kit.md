# Notes: gen-drop-hit-kit re-upgrade (2026-12-21)

Card: `BRIEFS-gen-drop-hit-kit.md`. Three ideas. Saved params byte-exact; `description` extended only. No new params.

## Two things in the brief that do not match the file
There is no `_wof.wgsl` face guard in this shader at HEAD (the four saved params are Hit Decay, Clip Length, Kit Focus, Impact), so there was nothing to keep; none was added (it would need a fifth slot the uniform does not have). The "pointer-placed impact epicentre" already exists: a press sets `hitUv = zoom_config.yz`. Both are noted rather than re-done.

## Kept verbatim
The five hits and their `kitWeight` slots, countdown ticks and tightening ring, the cool tint, hit sources (segment crossing, bass onset with refractory, press, ripple), hit time and epicentre state in A(0,0) / A(1,0) with tag -81.5, slam pinch, porch plate, ACES, alpha, depth. A packing unchanged. `ringRadius` moved up above the plate sample (same value).

## Ideas in the diff
- 1 Shock refraction: Friedlander profile `(1 - x) e^-x * smoothstep(0, 0.3, x)` with `x` the distance behind the front over a positive-phase length `0.05 + 0.12 age`, amplitude `0.11 * ringEnv / (1 + 3 age)`, plate sampled at `p - disp`, R / G / B at 1.18 / 1.0 / 0.82 of it. Works on a bound picture (three taps) and on the procedural porch (three `porchPlate` calls). Rides the ring slot of Kit Focus. First amplitude (0.035) was invisible; raised. The per-channel split is a fixed ratio, not the Cauchy row.
- 2 Chromatic anamorphic streak sweep: thin streak through the epicentre, head `exp(-(|x| - reach)^2 / 0.004)` with `reach = (0.12 + 2.6 age)(1 + 0.5 treble)`, a 0.55 trail behind it, R / G / B offset +/-1.6 px in y, gain `1 + 2.5 onset + 0.8 treble`. Rides the flash slot.
- 3 Pre-drop tension vignette: iris `smoothstep(irisIn, irisIn + 0.55, |p|)`, `irisIn` 0.9 -> 0.3 with `smoothstep(0.18, 0.6, phase)`, zero from `phase >= 0.62` (the segment hit) and for 0.35-0.9 s after any hit.

## Proof (SwiftShader, 384 px, defaults)
Between hits (t = 1.5, phase 0.15): pixel-identical to HEAD (max 0.00). 0.2 s after the segment hit: 3.1 % of pixels move > 0.02 on the porch, 1.9 % over the synthetic photo (the disc is notched where the ring passes; window edges split red / blue inside the ring). Pre-drop (t = 5.4): 3.5 % > 0.02, none > 0.1, corners darkened. nan 0, no validation error; T0 = 600 meanL 0.133 = HEAD 0.133; SRC=img nan 0. Sliders 0 -> max, % moved > 0.02 at 192 px: Decay 51.1, Clip 85.8, Kit Focus 45.7, Impact 73.2. frameMs 28 -> 32.
