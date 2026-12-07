# BRIEFS f8 — chunk 5: vortex-prism, scanline-sorting

## vortex-prism (artistic, image; A.a band (-79,-78])
**Frame graph.**
- A stores ACES display RGBA (= writeTexture), alpha = prismatic scatter alpha, depth = twisted depth.
- Not in multipassRegistry; no definition names it as nextShader. C = this slot's previous A; nothing else reads A, so A may hold state.

**Idea 6 (THE READ): vortex inertia (eye drift and spin-up).**
- A real vortex is a mass of fluid with momentum: its eye cannot teleport to the pointer and its swirl cannot change speed instantly.
- A = (eye centre xy, held twist, tag/clock): every texel holds the same state.
  A.a = -78 - 0.99·fract(t/8) (band (-79,-78], clock in the fraction).
- Each frame, read C at this texel (exact textureLoad):
  - the eye eases toward the pointer, τ = 0.15 s;
  - the twist eases toward its bass-driven target: spin-up τ 0.12 s, spin-down τ 0.45 s (angular momentum).
  - Both in real time, with dt from the clock.
- Snap rule: a zero, foreign or stale C (tag out of band, dt > 0.5 s, centre or twist out of range) starts at the target, so there is no fade-in.
- No colour is reused, so a still photo can't smear; it is bounded by construction (convex step toward a clamped target).
- Visible when the pointer moves or the bass changes. At defaults with a still pointer it is identical to HEAD.

**Idea 7: dimple caustic ring.**
- The free-surface dimple (Idea 4 of HEAD: d·(1 − 0.16·f)) is a lens. Where it converges light, the bed under the vortex wall brightens; where it diverges, it darkens.
- Gain = 1 / Jacobian of the radial map r' = r(1 − 0.16 f(r)): (r'/r)·dr'/dr = (1 − 0.16f)(1 − 0.16(f + r f')).
- It uses the existing falloff and dProfile, so it costs no taps. Clamped to [0.75, 1.35] and blended at 0.6.
- Domain-native (free-surface optics); not on the saturated list.

## scanline-sorting (interactive-mouse, image; A.a band (-80,-79])
**Frame graph.**
- A stores ACES display RGBA (= writeTexture), alpha = semantic band/cursor alpha.
- Not in the registry and not chained. Tiles outside the band exit early (an HEAD optimisation) and must still write the new A state.

**Idea 6 (THE READ): sort relax-back wake.**
- Rows the scan band just left stay partly sorted and melt back to the unsorted picture over about 0.3 s, like a slow-relaxing sort buffer.
- A = (held band coverage B, clock, 0, tag -79.5). B = max(band_t, B_prev·exp(-dt/0.22 s)), in real time.
- Wake w = B − band_t (the deficit). Tiles with any wake pixel join the tile vote, so the bitonic sort runs there.
- There, colour = mix(colour, sorted·rankTint, w·sortWeight·0.8).
- The read is an exact textureLoad at the texel. A static band gives w = 0, so a still photo with a still pointer is identical to HEAD.
- Zero or foreign C gives B_prev = 0: no wake, no fade-in.

**Idea 7: CCD charge bloom along the run.**
- Sorted texels above the full-well level (luma 0.85) spill charge into their neighbours along the sort axis: lane ± 1 in the shared tile, free reads.
- Adds 0.35·excess of the neighbours inside the band. Visible at defaults where bright runs are sorted.

## §12.1 answers
- Native? Yes: fluid momentum in a vortex, and sort-buffer relaxation behind a scanner.
- Formula admission: no SATURATED rows are used.
- Cost: vortex +1 textureLoad; scanline +1 textureLoad, and extra tiles sort only during motion.
