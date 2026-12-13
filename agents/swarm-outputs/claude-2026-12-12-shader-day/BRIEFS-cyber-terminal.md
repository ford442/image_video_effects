# Idea Card: gen-cyber-terminal (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), second pass of the first-round Sonnet list. Written before the WGSL edit.

```
SHADER: gen-cyber-terminal
IDENTITY (one sentence): digital rain of segment-font glyphs with white-hot leaders, drawn on a barrel-warped CRT with
  scanlines, corner misconvergence and phosphor persistence.
KEEP VERBATIM: the rain grid, the 3x5 segment font, leaders, column gaps, bottom restart flash, barrel scanlines, corner
  misconvergence, the persistence mix and A packing (raw HDR history), ACES, the four saved params.
ADD (3 native ideas, all reuse the one glyph SDF or are analytic):
  7. Prompt line: the "terminal" half of the name has no text. One row near the bottom is a shell prompt: a chevron, a line of
     typed glyphs that grows left to right and re-types a new line every ~20 s, and a blinking block cursor. The rain is
     suppressed on that row. The glyph SDF is shared with the rain (no extra evaluation); phosphor persistence ghosts the cursor.
  8. Glass: a corner vignette (the tube's falloff) and a soft window reflection streak on the glass, visible over the black
     between glyphs.
  9. Hum bar: the 50/60 Hz roll bar drifts slowly up the glass at a constant rate, lifting brightness, haze and tearing the
     scanlines sideways inside the band.
FORBID on this file: a second rain layer, new passes, changing the saved params' meaning.
A PACKING: unchanged (A = raw HDR display RGBA, C read back as the same).
RESCUES (kept apart from the ideas):
  R1. The drop phase was fract(time * speed + seed) with speed including bass * 5, and the glyph re-roll was
      floor(time * (7 + treble * 8)): every bass change scrambled all drop positions by hundreds of cycles late in a session.
      Audio is a bounded phase offset now (bass * 0.15 of the screen height, treble * 8 re-roll ticks); silent audio is bit-identical.
      wrapGen follows the same phase so the glyph generation stays in step.
CHECKED, not changed: there is no pointer input (no flip needed), NaN risk, the persistence decode.
NOT TAKEN, noted for Noah: the rain climbs in the app. The head moves toward increasing uv.y, which is the screen TOP in
  generative mode, and "bottom restart" fires at the top; the glyphs are also flipped vertically. An orientation call, like
  alien-flora. The 'Features' header omits the audio idea names; the 'Ideas' list is the source of truth.
```
