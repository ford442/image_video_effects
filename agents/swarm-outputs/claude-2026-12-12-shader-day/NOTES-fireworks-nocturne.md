# Notes: gen-fireworks-nocturne re-upgrade (2026-12-14)

Card: `BRIEFS-fireworks-nocturne.md`.

## Kept verbatim
Every earlier idea, the mouse shell, the four saved params (byte-exact; JSON only gained words
in `description`), ACES, the temporal glow.

## Ideas in the diff
- Idea 1: `waterY`, `inWater` (shell loop count 0 and mouse shell skipped below the line), the
  `if (inWater)` block reading the mirrored row of dataTextureC.
- Idea 2: `hazeField` / `hazeLit`, and the `hazeGlow` term inside each burst.

## Rescues in the diff
- R1: `shellCount = 9 * tempo / 1.095`, fourteen slots with `shellGate`, clock
  `fract(time * 1.095 / cycle + seed)`.
- R2: `dustCell` / `twinkle` (stable cells, smooth twinkle).

## Sliders (edit, JSON min to max, 224 px, 8 frames at t = 604.5, % of pixels moving > 2 %)
Energy 40.8, Tempo 89.6, Density 28.1, Color Drift 6.1.

## Cost
lavapipe, 224 px, 360 frames from t = 600 (strip run): HEAD 268 ms, edit 271 ms (an earlier
build of the edit; the final one only moved the glitter back into A).

## Open, not changed
- The bursts at the default still read as large white blobs in the core flash; that is HEAD's
  look and is left as it was.
- The river takes the bottom fifth of the frame, so the default picture changes there.

## Proof limits
Software GPU only; nan = 0. Real-GPU look at full size still needed.
