# Notes: gen-fireworks-fan-shell re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-fan-shell.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Afterglow. Light switched off after t = 3, measured at t = 8 (96 px, 240 frames): HEAD meanL 0.175, 38.1 % of pixels above 0.1, 36.6 % above 0.4; new meanL 0.008, 1.0 % above 0.1, 0.1 % above 0.4.
2. Pointer. A held pointer at screen-top 0.20: HEAD's fan diff centroid at y 0.795 from the top (mirrored), new 0.342 (the sparks fall below the pointer).

## Ideas
- 5, fan frame: segment distance from the hub to the guard rib's spark, inner 85 % (`hh` clamp 0.85 and a fade from 0.55), width `exp(-d * 110)`, `exp(-0.65 rAge)`; a rivet glow at the hub (`exp(-0.6 bAge)`). Sticks were first drawn full length at gain 1.1 and read as beams (1.17x frame); shortened and softened.
- 6, ignition front: a white glow at each spark for `rAge < 0.7`, `exp(-8 rAge)`.
- 7, pendant tassel: six beads along a cord of length `0.22 * smoothstep(0.3, 1.6, bAge)`, sway `sin(1.7 time + 6 seed + 2.4 k)` at a constant rate, three-bead tuft at the end.

## Proof (160 px, params 0.5, audio 0.3 / 0.3 / 0.2, 20 frames, baseline = HEAD plus the two rescues; % changed by more than 2 % / more than 10 %)
- t0 = 5: frame 4.4 / 0.0 (1.02x), ignition 3.3 / 1.8 (1.05x), tassel 1.3 / 0.4 (1.01x), all 7.4 / 2.3 (1.08x). t0 = 12: frame 7.5 / 0.4, ignition 5.8 / 3.7 (1.08x), tassel 3.1 / 1.3, all 12.4 / 5.2 (1.12x).
- Sliders (min to max, 128 px, 16 frames, % of pixels moving more than 2 %): fan angle 95.5, shell power 96.4, spark density 88.2, hue cycle 0.0 from 0 to 1 only because the hue offset is added modulo 1 (0 and 1 are the same hue); 0 to 0.5 moves 68.0 %.
- Cost, interleaved SwiftShader timing at 160 px, t0 = 5: 1.24 x HEAD.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, a parked pointer.

## Proof limits
SwiftShader only, stills. The fans sit near the top edge on a square frame (burst centre y 0.44), so the tassel is partly cropped at 1:1; it shows fully on taller frames. Real-GPU look not checked.

## Open, not changed
The burst centre sits at uv.y 0.44, close to the top edge of a 16:9 frame (uv.y spans -0.5 to 0.5), so a fan's upper half and its hub are cropped there; a launch height tied to the frame is the owner's call.
