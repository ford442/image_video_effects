# BRIEFS — fork f6 (opus/cload-sweep-3): audio-voronoi-gabor, magnetic-chroma

A.a band for f6: (-31,-30]. Split in two so a direct switch between my two shaders cannot accept the
other's history: audio-voronoi-gabor uses [-30.49, -30.0], magnetic-chroma uses [-31.0, -30.51].

## audio-voronoi-gabor (advanced-hybrid, image input)

**Frame graph.**
- A per texel: ACES display RGB plus a semantic alpha (0.7–1.0) that is identical to writeTexture's. C is not read in HEAD.
- Depth: input depth × (1 − 0.1·bass), unchanged.
- Chains: none. `grep` of shader_definitions and multipassRegistry finds no other pass reading it. C = last frame's A in the same slot.
- A.a is a copy of the writeTexture alpha. Nothing reads it (not a chain; the present pass ignores alpha), so it is free to carry a tag.

**Idea Card — Idea 7: sparkle phosphor afterglow (THE READ).**
- What it is: the treble sparkle (HEAD) switches a cell to white for one step of a 6 Hz clock, then cuts it off hard. That is a strobe. A real scintillation flash decays like a phosphor. The flash energy E is stored per pixel in A.a as `-30 - 0.49·E`.
- The read: next frame `textureLoad(dataTextureC, id)` decodes E_prev, valid only inside the band. Then E = max(E_now, 0.82·E_prev). The deficit (E − E_now) is drawn as a fading glow that cools from white to blue (a P22-like blue tail).
- Coord: the same pixel. Cells drift slowly (< 0.2 px/frame), so no advection is needed.
- Safety:
  - Zero C, or C from another effect, is out of band, so E_prev = 0.
  - Gain 0.82 < 1 and E ≤ 1, so it is bounded.
  - The glow is a scalar term, never the photo, so a static frame cannot smear.
- Display space, after ACES (added to finalColor).

**Idea Card — Idea 8: Plateau-border junction beads.**
- Where three cells meet (F3 − F1 small), real foams and cell membranes thicken into a Plateau border. A small bright bead sits at each triple junction.
- Cost: track d3 in the existing 3×3 loop (one extra compare per neighbour).
- Lit by the same grain gate as the membranes.

**§12.1.**
- Native? Yes: the sparkle exists in HEAD; foam junctions are what Voronoi walls are.
- Visible at defaults? Treble 0.1 gives sparkle 0.1, so the afterglow is small. Beads are visible at defaults.
- Saturated formulas: none (no row in the idea-usage table).

## magnetic-chroma (image)

**Frame graph.**
- A per texel: raw field record (fieldStrength, influence, chromaticSep, alpha). It is not display colour, so the C read reads fields, never colour. C is not read in HEAD.
- Nothing else reads A: not a chain; `grep` finds no reference.
- writeTexture: ACES display plus semantic alpha (0.8–1.0). Depth: depth + influence·0.04 + highField·0.03, unchanged.
- A.r, A.g and A.b are kept. A.a, the alpha copy, carries the tag; writeTexture keeps its alpha.

**Idea Card — Idea 8: remanent magnetisation of the shadow mask (THE READ).**
- What it is: hold a magnet to a colour CRT and take it away. The purity blotches stay, because the shadow mask stays magnetised until the set degausses.
- The read: the purity-error shift S (Idea 7's `deflect`) is stored per pixel as A.a = −30.51 − 0.49·clamp(S/4.2). Next frame, `textureLoad(dataTextureC, pixel)` decodes S_prev in band. S_rem = max(S_now, 0.92·S_prev) drives the purity weight and shift.
- Result: where the magnet was, the swapped-colour bands linger and fade out. That is a slow, finite degauss of about 0.5–1 s at 60 fps.
- Safety: still magnet → S_prev ≈ S_now, the same picture as HEAD. Zero or foreign C → out of band → 0. Bounded (0.92 < 1, S clamped).
- Colour work stays in display space (pre-ACES purity mixing is HEAD's own step on the base colour; only S is remembered, no colour).

**Idea Card — Idea 9: Barkhausen crackle.**
- Domain walls do not move smoothly. When the magnetisation of a spot changes, they jump in discrete avalanches; through a pickup coil this is the Barkhausen noise.
- Where |S_now − S_prev| is large, a few hashed filing cells (the Idea 5 grid) flash as tiny sparks for that frame.
- Uses the same read: a change mask, no extra fetch.

**§12.1.**
- Native: remanence and degauss are the CRT-magnet experience; Barkhausen is magnetism.
- Visible at defaults: weak. The magnet is still; only the pole axis turns at 0.15 rad/s, so the purity lobes rotate slowly and leave a lag. The effect is clear with a moving cursor (MPATH). This will be reported honestly.
