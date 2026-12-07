# BRIEFS — chunk 11, fork f1 (wave-halftone, interactive-voronoi-web)

## Frame graph (both files)
- Single pass; `grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON. No nextShader chain,
  not in multipassRegistry. Neither reads C at HEAD.
- HEAD A = writeTexture = ACES display RGBA (alpha = translucency mix weight). Nothing reads A. Depth = pass-through of
  readDepthTexture. Present blit ignores alpha.
- NEW A = pure STATE (held quantity, 0, 0, tag+clock); writeTexture keeps ACES display RGB + HEAD alpha; depth unchanged.

## wave-halftone — band (-185,-184], tag a = -184 - 0.99·fract(t/8)
Idea Card (C read) — **wet-ink residue**
- Subject: a halftone screen whose dots breathe and re-pack with the travelling wave. Real wet ink does not vanish the instant
  a dot shrinks: the film it laid down on the paper lingers and soaks in.
- Read: `textureLoad(dataTextureC, vec2<i32>(gid.xy), 0)` (in-bounds by the early return). A.r = held dot coverage (mask),
  decays exp(-dt/τ) in real time, τ ≈ 0.2 s, valid only with the tag in band and dt ≤ 0.5 s (else held = now: no fade-in).
- Draw: deficit (held − mask) × gain ≤ 0.4 × cell colour, added after ACES, writeTexture only. A still photo still animates in
  HEAD (the wave runs), so the residue follows the dots' motion; with Wave Amp 0 and no motion the deficit is 0.
- §12.1: native (printing: wet ink film), not a generic blend; bounded (max, gain < 1, clamp); C never fed into HDR.
Idea Card 2 — **ink squash rim**
- A printed dot carries an ink ridge at its edge where the plate squeezes the film outward: a thin brighter rim on each dot,
  scaled by coverage. Cheap (reuses maskA). Measure alone; drop if > 3 % px at defaults.
Formula admission: no SATURATED rows (no cauchy/fresnel/flare/etc.).

## interactive-voronoi-web — band (-186,-185], tag a = -185 - 0.99·fract(t/8)
Idea Card (C read) — **calcium-indicator afterglow**
- Subject: a living neural web whose action potentials race the strands. Calcium imaging shows a fired strand keeps
  fluorescing after the spike has passed (indicator decay is slower than the spike).
- Read: per-texel `textureLoad(dataTextureC, vec2<i32>(gid.xy), 0)`. A.r = held strand firing (web·pulse) decaying
  exp(-dt/τ), τ ≈ 0.25 s, same validity test. Deficit drawn after ACES in fluorescent green-cyan, gain ≤ 0.4, writeTexture only.
  The photo under the web is never stored → nothing to smear.
- §12.1: native (neuro imaging), bounded, display-space only.
No second idea planned (C read alone is the one new idea; HEAD already has four).
