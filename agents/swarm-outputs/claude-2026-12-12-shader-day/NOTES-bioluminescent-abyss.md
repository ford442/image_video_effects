# Notes: gen-bioluminescent-abyss re-upgrade (2026-12-13)

Card: `BRIEFS-bioluminescent-abyss.md`.

## Kept verbatim
`map()` geometry and domain repetition, the plume crown, chemosynthetic mats, the arrival-gated click relay, black-smoker plumes, tip-light pools, marine SSS and alpha, the camera,
ACES, the A packing, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff
- 7, marine snow: `marineSnow()` (14 depth slices at 1.15 spacing from 2.0, lattice cell 1.7, ray-to-flake distance, constant sink rate 0.22 world units per second along world -y, drift 0.05)
  and the three lines that add it after the plume.
- 8, peristaltic light pulses: `tubePulse()` (period 4.5 s, per-worm phase, front climbs at `(height + 0.8) / 4.5`), applied to the body's `matGlow` with the growth-ring phase and to the crown's `glowIntensity`.

## Rescue in the diff
- R1: `swayGain()` = `current * (1 + bass * 0.55)`, used by both `map()` and `wormFrame()` (they must agree). Silent audio is bit-identical to HEAD (ideas off, max difference 0.00000 at t = 4 and t = 600).
  With ideas off, bass 0 to 0.8 moves 1.25 % of pixels on the edit against 0.63 % on HEAD (the tubes are thin and the scene is dark, so the effect is modest).

## Sliders (JSON min to max, 160 px, 4 frames, % of pixels moving more than 2 %)
worm_density 36.6, current_strength 6.0, glow_intensity 48.0, water_clarity 90.8.

## Footprints against the rescue-only baseline (384 px, % of pixels changed by more than 2 % / more than 10 %)
t = 3: snow 4.67 / 2.10, pulses 0.92 / 0.17, both 5.56 / 2.27. t = 25: snow 4.69 / 1.86, pulses 2.02 / 1.10, both 6.72 / 2.96.

## Cost
Interleaved SwiftShader timing at 192 px, 5 rounds, median per-round ratio 1.07 x HEAD (the march dominates; both ideas are shading-side).

## Proof limits
SwiftShader only, 384 px stills at t = 3 and t = 25. The sink direction (world -y) and the pulse's climb (base to crown along the swayed axis) were checked by reading the maths, not by watching the motion;
the camera drifts and yaws with time, so flake motion cannot be isolated from camera motion in a harness still. nan = 0 at t = 600 with audio and a held pointer, at all sliders high with audio 1, at all 0, and with two clicks.
Real-GPU look not checked.

## Open, not changed
See the card: the world is upside down in the app (the seabed hangs overhead; `rd = ... - up * uv.y`); the temporal trail in A is never presented; the spotlight maps the pointer into world axes that do not rotate with the camera yaw.
