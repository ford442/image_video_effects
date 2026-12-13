# Idea Card: gen-alien-flora (Christmas + Weeks on Fire shader day, 2026-12-13)

Batch: Claude (Sonnet 5.5), the four single-file re-upgrades. Written before the WGSL edit.

```
SHADER: gen-alien-flora
IDENTITY (one sentence): a bioluminescent alien mushroom forest on swaying, domain-repeated
  plants over a rolling terrain, seen from an orbiting camera through fog.
KEEP VERBATIM: map() and its SDFs, gill ridges, spore motes, margin bioluminescence, mycelial
  veins (the first four ideas), the four saved params, subsurface term, fog, organic alpha,
  A = linear history RGB + alpha, ACES on display.
ADD (2 native ideas, both on the ground, which is the dominant surface):
  7. Mycelial signal pulses: mycelium carries travelling electrical spikes. Each plant's root
     net fires on its own beat and a bright front runs out along the existing veins from the
     foot, fading as it goes. Constant rate, per-plant phase; with no front the veins are
     the ones they were.
  8. Spore print: a mature cap drops its spores in its own gill pattern, so the ground under
     each cap carries pale radial dust with the same 12 gills as idea 1 (24 blades of |sin|,
     reusing the polar angle the veins already compute), fading past the cap's radius.
FORBID on this file: new geometry, springs, a new palette beyond the existing cyan / violet
  vein family, ripple overlays.
A PACKING: unchanged, linear history RGB + organic alpha (ACES on display only).
RESCUES (kept apart from the ideas):
  R1. The spore lift and the stem pulse multiplied absolute time by audio
      (time * (0.12 + bass * 0.22), time * (1.5 + mids * 2.5)), so the phase jumps by
      t * k * d(audio): 13 cycles at t = 600 for a bass change of 0.1. Now a constant rate plus a
      bounded audio offset (SHADER_UPGRADE_BATCH 3b). Bit-identical when silent.
NOT TAKEN, noted for Noah: uv.y = -uv.y (the 2026-11-08 "rescue") makes the world upside down
  in the app: the generative blit has flipY = false (ShaderTemplates.ts), so storage row 0 is
  the screen bottom and uv.y already pointed up. The mushrooms hang from the ground. The fix
  is deleting that one line; it changes the whole default picture, so it is left as a call.
```
