# BRIEFS — fork f1 (chunk 3): tesseract-fold, gen-neon-plasma-chrono-bloom

## tesseract-fold (image input, geometric stained glass)

**Frame graph.**
- A = writeTexture = display RGBA (post-ACES, gamma-encoded). Alpha is the semantic bloom/edge coverage.
- Depth passes readDepth through.
- C is never read at HEAD. No chain uses it (multipassRegistry: 0 hits; JSON: no passes).
- C = the previous frame's A in this slot.

**Idea 8 — hypercube came echo (THE READ).**
- **Subject.** A 4-D hypercube turning through our 3-D slice: its lattice (the lead cames) sweeps across the glass. A chronophotograph keeps where the lattice just was.
- **History.** Came coverage E (0..1) is stored in A.a as −20 − 0.49·E. Band (−20.49, −20] belongs to this fork. A zero C (a = 0), a photo's alpha and other shaders' keys all read as E = 0.
- **The read.** One `textureLoad(dataTextureC, pixel)` per pixel.
  - E_now = max(came_now, E_prev·0.72).
  - The echo = E_now − came_now, i.e. only where the lead has moved away. It shows as a dim, cool shadow line on the open glass.
- **Properties.**
  - A still lattice (rotation 0, no drift) adds nothing, because the deficit is 0.
  - The photo is never carried; only the came mask is.
  - Bounded: E ≤ 1 and the gain is < 1.
- **Packing.** A.a changes from alpha to the E key. writeTexture keeps the alpha. A.rgb is unchanged.

**Idea 9 — grozed pane edges.**
- Glass is nibbled to fit the came with grozing pliers. Each pane edge next to the lead has a chipped, darker, slightly frosted fringe whose width varies with a hash along the came.
- It uses the existing creaseTrap orbit trap and hash21 (domain-native: stained-glass craft), plus one hash per pixel.

## gen-neon-plasma-chrono-bloom (generative, raymarched volume)

**Frame graph.**
- A = writeTexture = ACES display RGBA (gamma-encoded); a = coverage.
- Static camera.
- C is never read. Not a chain pass.

**Idea 3 — neon recombination afterglow (THE READ, §12.9 I per-channel lag).**
- **Subject.** When a hot plasma sheet or filament moves off a pixel, the ionised gas recombines. Neon's metastable afterglow is red-orange (the 640 nm line), so the history decays per channel: red lingers, blue goes first.
- **The read.**
  - C is read at the same pixel (static camera; the plasma itself moves).
  - Held = C·(0.93, 0.86, 0.78) per frame, shown as max(col, mix(col, held, hot)).
  - hot = smoothstep on the previous luma, so only bright history (filaments, bloom) is held.
- **Gates.**
  - Lead gate: drop history far brighter than this frame.
  - Validity: A.a tag −20.5 − 0.49·alpha, band (−20.99, −20.5]. A zero C or a foreign C reads as invalid, so nothing is held.
- **Packing.** Display space, after ACES and gamma. writeTexture keeps the alpha; A.a holds the tagged alpha.

**Idea 4 — glow-discharge striations.**
- A glow-discharge column breaks into standing bright and dark bands.
- The filament light accumulated in the march is modulated by a band pattern on the radius from the bloom axis, drifting outward with the field clock.
- Cost: one `sin` per inside step.

**Formula admission.** None saturated: no orbit-trap rows added beyond the reuse of existing traps.
