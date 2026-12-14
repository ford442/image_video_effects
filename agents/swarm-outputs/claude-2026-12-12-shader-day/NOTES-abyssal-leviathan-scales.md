# Notes: gen-abyssal-leviathan-scales re-upgrade (2026-12-14)

Card: `BRIEFS-abyssal-leviathan-scales.md`. Three rescues and two ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Orientation. In generative mode the engine shows storage row 0 at the bottom of the screen (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`
   in `src/renderer/ShaderTemplates.ts`), while thumbnails are read back without that flip. HEAD's flip put the near scales at the top of the
   screen. A click at (0.30, 0.25), 160 px, diff centroid in screen coordinates: HEAD (0.314, 0.709), new (0.299, 0.247).
2. Time x audio. Share of pixels moving more than 0.05 for a 0.01 step, 128 px (bass / mids / treble):
   HEAD t = 40: 95.0 / 6.5 / 90.0; t = 600: 99.0 / 7.8 / 90.0; t = 1200: 89.8 / 11.7 / 80.7.
   New t = 40: 7.5 / 0.0 / 0.0; t = 600: 5.5 / 0.0 / 0.0; t = 1200: 7.0 / 0.0 / 0.0.
   A press still moves 84 to 89 % of pixels (the held wake throws scales open, as designed; HEAD 96 to 98 %).
3. Far-field speckle: mean neighbour difference in the far third of the frame, 192 px, t = 40 / 300 / 600: HEAD 0.054 / 0.041 / 0.047,
   new 0.043 / 0.034 / 0.039 (about 20 % less).

## Ideas
- 6, passing clouds: phase `0.4 x + 0.12 z - 1.1 t + 2.5 fbm`, band `smoothstep(0.35, 0.95, ...)`, so about one band per screen width moving
  sideways at a few scales per second. First placed before the plasma bleed and it barely showed; the pigment now darkens after the bleed
  (pigment under the scale blocks light from below), which is both truer and visible.
- 7, silvering: plate normal `(0, cos tilt, sin tilt)` from the scale's own tilt, mirror lobe `pow(dot(reflect(rd, n), sky), 24)` towards a
  light above and ahead, mixed to silver-white at up to 0.75, weaker over an open pigment disc.

## Proof (160 px, defaults 5 / 1 / 1 / 2, audio 0.3 / 0.2 / 0.1)
- Slider sweeps, min to max at t = 600 (% of pixels moving more than 0.02): density 97.4, plasma 100, conveyor 99.2, core heat 8.9 (HEAD 10.7).
- nan = 0 in every study render (defaults, held click, loud audio, every slider at both ends, t = 3 and 600).

## Cost (lavapipe, CPU, 160 px, 12 times spread over t = 17 to 1000, with audio)
1.00x HEAD. CPU-rendered, not a real-GPU reference.

## Open, not changed
- Conveyor Speed still multiplies absolute time (camera, conveyor clock, row wave), so dragging that slider jumps the picture at large t.
  Fixing it needs a phase accumulator (state), which this shader does not keep.
- Core Heat moves only about 9 % of pixels min to max; it scales the plasma bed, which the scales mostly cover.
- The thumbnail for this shader will look upside down after it is regenerated, because thumbnails are captured without the generative flip.
