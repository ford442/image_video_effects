# Notes: gen-cyber-terminal re-upgrade (2026-12-13)

Card: `BRIEFS-cyber-terminal.md`.

## Kept verbatim
The rain grid, the 3x5 segment font, leaders, column gaps, bottom restart flash, barrel scanlines, corner misconvergence, the persistence mix and A packing (raw HDR history),
ACES, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff (code comments 7 to 9)
- 7, shell prompt line: `promptRow`, `isPrompt`, `typedLen`, `charK`, `promptBit` and the chevron, typed glyphs and block cursor; the row replaces the rain on its own row. It reuses the
  rain's single glyph SDF (`bit` is switched, no extra evaluation); only the chevron costs two segment distances.
- 8, glass: a corner falloff `1 - 0.4 * smoothstep(0.3, 1.5, bulge)` and a soft window reflection near the upper left.
- 9, hum bar: `humBar` (a band that drifts up at 0.07 screen heights per second, a constant rate), lifting brightness and haze and tearing the scanlines sideways by `tear`.

## Rescue in the diff
- R1: the drop phase is `time * speed + seed + bass * 0.15` and the glyph re-roll `floor(time * 7 + treble * 8)`; `wrapGen` follows `dropPhase`.
  - Silent audio is bit-identical to HEAD: with the ideas off, max |HEAD - rescue-only| = 0.00000 at t = 4 and t = 600.
  - Sensitivity: when bass goes 0.1000 to 0.1001, the share of pixels that move more than 2 % is 1.53 % at t = 4 and 28.80 % at t = 600 on HEAD (the phase changes by time x 5 per unit of bass),
    and 0.00 % and 0.05 % after.

## Sliders (JSON min to max, 192 px, 6 frames, % of pixels moving more than 2 %)
grid_density 39.1, glyph_sharpness 30.0, character_brightness 28.9, scanline_bloom 15.0.

## Footprints against the rescue-only baseline (400 px, t = 6, % of pixels changed by more than 2 %)
prompt 0.85 (one row of a 63-row grid; its typing and cursor blink show over time, not in one frame), glass 14.58, hum bar 10.57, all three 23.36.

## Cost
Interleaved SwiftShader timing at 384 px, 5 rounds, median per-round ratio 1.10 x HEAD.

## Tried and changed
The glass reflection was faint at 0.07 and is 0.11 now; it is still a subtle idea (it lifts the black between glyphs by a few levels, and the corners fall off by 40 %).

## Proof limits
SwiftShader only, 400 px to 640 px stills at t = 2.4 to 14. The prompt was checked at three times (typed length grows, cursor present at the end); the cursor blink and the hum bar's drift were not watched.
nan = 0 at t = 600 with audio and a held pointer, at density 5 / sharpness 1 / brightness 2 / bloom 2 with audio 1, and at density 0.1 / bloom 0 with silent audio. Real-GPU look not checked.

## Open, not changed
The rain climbs in the app: the head moves toward increasing `uv.y`, which is the screen top in generative mode, so the rain rises, "bottom restart" fires at the top, and the glyphs are flipped
vertically. An orientation call, like gen-alien-flora. The hum bar drifts up the screen with it.
