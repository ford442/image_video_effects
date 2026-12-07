# BRIEFS — chunk 7, fork f2 (encaustic-wax-blackbody, tone-histogram)

## encaustic-wax-blackbody (advanced-hybrid, image effect)
Frame graph at HEAD: single pass. It reads readTexture (25 blur taps), readDepthTexture and plasmaBuffer[0]. It writes writeTexture
= A = ACES-display RGBA (rgb = finalColor, a = wax coverage alpha), and passes depth straight through. Depth meaning: pass-through
(0 = near). Nothing chains into or out of it: it is not in multipassRegistry and no nextShader/prevShader names it. It never read C.

Idea Card — **residual-heat melt wake** (C read). The pointer's melt pool and the gravity drips heat the wax (meltFactor). Real
encaustic wax stays molten for a moment after the iron leaves, then sets. A becomes STATE: r = held heat, g = frame clock,
a = tag in (-107,-106]. held = max(now, prev·exp(-dt/0.45 s)), valid only when dt ≤ 0.5 s and the tag is ours. The deficit
(held − now) adds a blackbody ember (ACES-mapped, additive, clamped) to writeTexture only.
- §12.1: subject-native (wax heat), bounded (max with decayed ≤ 1), real-time, cannot darken, no colour reused → cannot smear
  a still photo (static pointer → residual 0).

Idea Card — **re-solidification crust front**. Where the wake's residual crosses the freezing band (0.06–0.2), a thin pale matte
line is drawn. It walks inward behind the pool as the wax sets.

Formula admission: no SATURATED family is used (blackbody is already in the file; the decay is exp).

## tone-histogram (post-processing, image effect)
Frame graph at HEAD: single pass. It writes writeTexture = A = ACES-display RGBA (alpha = tonal confidence) and depth passes
through. tone-histogram-apply names it as `prevShader`, but that field is metadata only: grep of src finds no runtime use, and
apply works standalone. It is not in multipassRegistry and no nextShader points at it. Each slot has its own A/C, so this file's
C is its own A. The tag band also guards against foreign C (apply writes its clock, ≥ 0, in .a).

Idea Card — **spot-meter needle ballistics** (C read). The spot meter (pointer, or the frame centre when off-canvas) drives the
stretch reference and the Zone-V dodge/burn stops. An analogue meter needle has inertia. The reading is held as ONE uniform
value: A = (needle, clock, 0, tag in (-108,-107]) at every texel, read from C at texel (0,0). It is chased with exp(-dt/0.22 s)
and is valid only when dt ≤ 0.5 s and the tag is ours. Static pointer → needle == reading → identical to HEAD.

Idea Card — **emulsion halation**. A warm red fringe on the darker side of highlights. It reuses the four coarseMean taps (their
max luma) → no new fetches. Halation is used on 7 files (not saturated).
