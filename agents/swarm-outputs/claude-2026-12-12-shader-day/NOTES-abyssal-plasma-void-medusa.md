# Notes: gen-abyssal-plasma-void-medusa re-upgrade (2026-12-14)

Card: `BRIEFS-abyssal-plasma-void-medusa.md`. Two rescues and two ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Orientation. In generative mode the engine shows storage row 0 at the bottom of the screen (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`
   in `src/renderer/ShaderTemplates.ts`); thumbnails are read back without that flip. HEAD's flip put the bell at the bottom of the screen
   with the tentacles rising (see the before/after render). The current thumbnail (hash 472ace90340dad29) shows the bell on top only
   because it skips the flip. The mouse drag and orbit already used world-up y, so they need no change.
2. Strobe phase x bass: by arithmetic 600 s x 3 x 0.01 = 18 rad per 0.01 bass step at t = 600. The ringlets are a thin band at the
   tentacle roots, so at 128 px no pixel crossed 0.05 either way; the fix is for correctness at any size.

## Ideas
- 8, vortex rings: ring centre y = 1 - 1.25 age, radius bellR (1 + 0.32 age), tube 0.07 + 0.05 age, life smoothstep(0, 0.08, age) exp(-1.3 age),
  for age = phase and phase + 1; glow `min(step, 0.25) x 0.012 / (d^2 + 0.006)` sampled only for 1.4 > y > -3.6. The first gain was five times
  too strong and read as a white band at the rim. Visible as soft cyan rings below the bell.
- 9, gonads: four arcs of radius 0.3 rad centred 0.72 rad from the crown, open toward the crown (Aurelia's gonads curve around the gastric
  pouches). Adding light or mixing before the bloom did not show on the bright bell; the final form multiplies the pixel by a pink tint and
  adds a little pink glow after the bloom. Clearly visible when the camera orbits above (hold and drag down); faint from the default side view.

## Proof (160 px, defaults 0.5 / 0.3 / 0.8 / 0.5, audio 0.3 / 0.2 / 0.1)
- Slider sweeps, min to max at t = 600 (% of pixels moving more than 0.02): bioluminescence 99.7, fluid 59.6, tentacle length 20.6,
  plasma hue 17.1 (HEAD 93.2 / 58.5 / 19.0 / 18.7).
- Audio steps of 0.01 move no pixel by more than 0.05 at t = 40 or 600, before or after. A press moves 56 to 61 % (the orbit camera, as before).
- nan = 0 in every study render.

## Cost (lavapipe, CPU, 160 px, 12 times spread over t = 17 to 1000, with audio)
1.01x HEAD. CPU-rendered, not a real-GPU reference.

## Open, not changed
- Bioluminescence multiplies absolute time in the bell breath and the pulse phase, so dragging that slider jumps the stroke at large t.
- The held drag pushes the body away from the cursor in x and toward it in y; the orbit camera moves much more, so it hardly shows.
- The thumbnail will look upside down after it is regenerated, because thumbnails are captured without the generative flip.
