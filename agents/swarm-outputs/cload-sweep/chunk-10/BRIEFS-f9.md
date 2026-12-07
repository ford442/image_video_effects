# BRIEFS — chunk 10, fork f9

## parallax-glow-compositor (band (-181,-180])

**Frame graph.**
- HEAD writes writeTexture (ACES display RGBA) and writeDepthTexture only; dataTextureA is never written and C is never read.
- Alpha is semantic: volumetric coverage, lifted by the bloom. Depth is passed through.
- The header says "Pass 2 of 2, after volumetric-depth-zoom", but no JSON names it as nextShader/prevShader and it is not in multipassRegistry: it runs standalone with its own C.
- A is free, so it becomes state.

**Idea Card — Idea 4 (C read): bloom afterglow (glow persistence).**
- A real glow (veiling glare in a lens, phosphor or sensor bloom) decays rather than vanishing the instant the source moves.
- **State:** hold the bloom light this pass adds, ACES-mapped so it is bounded 0..1 and display-space: `max(now, prev·exp(-dt/τ))`. τ is 0.2 s, deficit gain 0.8 (no feedback path: the drawn deficit never re-enters A), real time, valid only when the A.a tag is in band and dt ≤ 0.5 s.
- **Draw:** only the deficit (held − now), after ACES, on writeTexture only.
- **Still image + constant audio:** the deficit is 0, so there is no smear. It shows when highlights move (a zooming source, the pointer re-aiming the streak axis) or the glow drops on a bass release.
- **A packing:** rgb = held glow (display), a = −180 − 0.99·fract(t/8) (tag + clock).

**Idea Card — Idea 5: radial zoom-streak bloom.**
- In a zoom, highlights smear along the radial direction from the zoom centre.
- The existing 8 golden-angle bloom taps are stretched into an ellipse along the radial axis from the pointer/zoom centre, by up to ×(1 + 2.5·|v|). There are no new fetches, so the cost is zero.
- Domain-native and not on the saturated list. flare-ghosts was rejected as SATURATED.

**§12.1:**
- Bindings are unchanged.
- C holds display-space glow, never fed into HDR.
- No new params.
- Expected cost ≈ 1.0–1.1x (one load).

## kintsugi-repair (band (-182,-181])

**Frame graph.**
- HEAD writes the ACES display to writeTexture and mirrors it into dataTextureA; nothing reads A or C.
- Alpha is semantic coverage, 0.72–1.0. Depth is a gold-relief mix.
- It is not in any chain or registry.
- A becomes state.

**Idea Card — Idea 5 (C read): cooling molten-gold runner trail.**
- The gold runners racing along the cracks are hot metal. Behind each pulse the lacquer cools from bright gold to dull orange-red over about 0.12 s.
- **State:** held runner light within the gold halo, `max(now, prev·k)`, real-time decay with validity tag + clock.
- **Draw:** the deficit after ACES in a cooling-metal tint (1.0, 0.42, 0.12).
- It shows at defaults, since the runners always animate, and only on the cracks, never on the ceramic.

**Idea Card — Idea 6: shard settle lag (same C read).**
- Pointer-pushed shards have mass: the interaction field that displaces them eases toward its target with first-order lag (τ 0.25 s, both directions; not a spring).
- Shards settle after the pointer passes instead of snapping.
- A resting pointer converges to HEAD.

**A packing:** (held runner, held interaction, clock mod 8 s, −181.5).

**§12.1:** bindings unchanged, no new params. Cost ≈ 1.0x: one load on a heavy 2×9-cell Voronoi.
