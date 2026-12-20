# Notes: gen-abyssal-silicate-geode-weaver re-upgrade (2026-12-14)

Card: `BRIEFS-abyssal-silicate-geode-weaver.md`. Two rescues and two ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Orientation. In generative mode the engine shows storage row 0 at the bottom of the screen (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`
   in `src/renderer/ShaderTemplates.ts`); thumbnails are read back without that flip. HEAD's flip hung the onyx gravity strata at the top of
   the screen. A click at (0.30, 0.25), 160 px, diff centroid in screen coordinates: HEAD (0.311, 0.742), new (0.302, 0.239).
   The mouse gravity well already used world-up y; the history advection is a rotation about the centre and needs no change.
2. Camera x audio. Share of pixels moving more than 0.05 for a 0.01 bass step, 128 px: HEAD 79.4 at t = 40, 91.9 at t = 600; new 36.0 and
   30.6 (a 0.0035 rad push of a very busy picture; it no longer grows with uptime). Mids, treble and a press move nothing either way.

## Ideas
- 6, uranyl: shard phase `18 |p| + 3 atan2(y, x) - 14 t`; time since the front `((PI/2 - phase) mod TAU) / 14`; afterglow `exp(-7 dt)`;
  every other band (`floor(bandPhase / TAU)` parity) above the onyx line, mixed towards green rather than added (added green only paled the
  pink and blue). Its share of pixels (more than 0.1): 18 % at t = 20 and 600.
- 7, collars: map() now leaves the geode and thread distances in two private globals; the hit's pair is read before calcNormal. Surface
  collar `(1 - smoothstep(0, 0.14, |geo|)) (1 - smoothstep(0, 0.14, |thr|))` in an opal palette, and `exp(-60 (geo^2 + thr^2))` summed along
  the march for the halo. Its share of pixels (more than 0.1): 2 to 6 %; clearest with fewer, thicker threads (Thread Density 0.5).

## Proof (160 px, defaults 1 / 2.5 / 0.8 / 1.5, audio 0.3 / 0.2 / 0.1)
- Slider sweeps, min to max at t = 600 (% of pixels moving more than 0.02): threads 97.7, facet scale 89.6, iridescence 41.7,
  acoustic glow 89.4 (HEAD 97.7 / 77.4 / 35.4 / 99.5; acoustic glow is lower because it no longer changes the camera speed).
- nan = 0 in every study render.

## Cost (lavapipe, CPU, 160 px, 12 times spread over t = 17 to 1000, with audio)
1.03x HEAD. CPU-rendered, not a real-GPU reference.

## Open, not changed
- The picture stays very busy (threads, druzy glints, bands and history trails at once), as on HEAD.
- The thumbnail will look upside down after it is regenerated, because thumbnails are captured without the generative flip.
