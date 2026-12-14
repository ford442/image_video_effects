# Idea Card: gen-koch-snowflake-storm (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), fourth round of single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-koch-snowflake-storm
IDENTITY (one sentence): a 2D storm of large Koch-style snowflakes (offspring lobes, 22-degree halos, sun dogs, rime feathers, an engraved
  Koch curve, plate glints) over a thundersnow sky with three parallax snow layers and spindrift advected through C.
KEEP VERBATIM: the nine Ideas in the header (offspring, halo, parallax snowfall, rime feathers, thundersnow flash, Koch etch, parhelia,
  spindrift, plate glints), the 2026-11-29 rescue (storm sky, gust y, halo pow, thunder flicker, snow alpha), the A packing
  (A.rgb = ACES display, A.a = -(4 + spindrift density), read back from C), the four saved params.
ADD (3 native ideas; one gate each, so each one is off at a slider's zero):
 10. Thin-film sheen: every flake is a thin ice plate, and a thin plate shows interference colour. Newton-ring bands (cosine phases
     a third of a cycle apart) run across each flake's body, their phase set by distance from the centre and by the flutter angle,
     so the colours slide as the plate rocks. Scaled by Chromatic Dispersion (zero = off, as HEAD).
 11. Lightning strike on click: a click calls a forked bolt down the column at the click, from the cloud deck to the clicked point
     (a jagged path with one side branch). It flashes the cloud deck near it and backlights the flake edges close to the bolt. A
     single smooth decay of about 0.9 s, no oscillation (the file's flicker rule, and the strobe rule, stand).
 12. Blizzard streaks: two layers of wind-blown streaks, stretched along the storm's westerly (the same direction the spindrift
     takes), sheared by the turbulence field. Scaled by Turbulence (zero = off, as HEAD); bass is an amplitude only.
FORBID on this file: a second march or pass, changing the A packing, changing the saved params' meaning, new buffers.
A PACKING: unchanged.
RESCUES (HEAD defects, listed apart from the ideas; both verified on HEAD before the edit):
  a. Time x audio: the flakes' orbit angle was `time * 0.08 * (1 + bass * 0.5)`, so every bass change moved every flake by
     time * 0.04 * d(bass) radians. On HEAD a bass step of 0.10 to 0.14 changes 29.8 % of pixels at t = 4 and 80.1 % at t = 600.
     Fixed rate (time * 0.08) plus a bounded bass offset. Identical to HEAD at bass = 0.
  b. Off-canvas pointer: the app parks the pointer at (-1, -1) when it leaves the canvas, and HEAD's `mousePos * mouseAttract` then
     shoves every flake to the top-left corner (the frame is nearly empty). A pointer outside the canvas now counts as no pointer
     (centred, as the app's default). Identical to HEAD for any pointer inside the canvas.
CHECKED, not changed: pointer and click y (1 - y, correct for generative); spindrift wind (consistent with the snow's fall direction);
  thunder flicker rate (1.43 Hz); pow bases; the C read (tag-gated, bounded).
```
