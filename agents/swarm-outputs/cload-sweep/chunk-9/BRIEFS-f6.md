# BRIEFS — chunk 9, fork f6 (split-dimension, moire-interference)

## split-dimension (band (-155,-154], tag -154.5 + clock)

**Frame graph.** Single pass, image effect (`SRC=img`). HEAD A = the ACES display RGBA it also writes to writeTexture; C was
never read, nothing else reads A. Alpha = `lipAlpha` (source alpha raised by glitch strength and the lip). Depth = source depth
of the chosen dimension minus click relief. Not in multipassRegistry, no nextShader chain (`grep` clean at a706f06).
HEAD is deterministic (two moving-pointer renders: 0.0 % diff). The extraBuffer[133..138] spring is DEAD — the engine zeroes those
slots each frame, so the seam always equals the raw pointer — but there is no visible race: open call, not a rescue.

**Idea Card 4 — dimensional hysteresis (C read).** Where the seam has just swept, the texels it crossed keep showing the dimension
they came from for a moment, then let go: a torn sliver of the old side trails the moving cut. State per texel: `heldSide`
(0 = glitch, 1 = normal) relaxing toward the current side with real-time τ 0.25 s; the deficit `|heldSide − side|` blends the
other dimension's colour (both are already computed) back in before the lip/ACES stage. It is a mask, not history colour.
Shows on pointer drags, click cracks (the seam shifts with `clickShift`) and Split Angle changes; a still seam = HEAD.

**Idea Card 5 — slip-tear lip.** The seam's speed along its own normal (from last frame's pointer, packed in A.g) widens and
brightens the split lip: a fast-dragged cut tears open, a resting one closes back to HEAD's lip. Held speed decays τ 0.2 s.

**A packing (new).** A = (heldSide, packed pointer x·4095·4096 + y·4095, held seam speed, −154 − 0.99·fract(t/8)).
Valid only when A.a ∈ (−155,−154] and 0 < dt ≤ 0.5 s; else snap (held = now, speed 0). writeTexture, alpha, depth unchanged.

**§12.1.** Subject-native: yes (a cut between two pictures; hysteresis of the cut and its tearing). Static still photo with a
still pointer: identical to HEAD. Bounded: heldSide ∈ [0,1], speed clamped to 3 uv/s, gains < 1. No fade-in (zero C → invalid
→ snap to now). Formula admission: exp relaxation + finite-difference velocity — domain-native, not on the SATURATED list
(the overlay "spring" row is HEAD's dead spring, not used).

## moire-interference (band (-156,-155], tag -155.5)

**Frame graph.** Single pass, image effect. HEAD A = ACES display RGBA + alpha, header says "C is not read". Nothing reads A.
Depth = source depth. Not in multipassRegistry or a chain. HEAD deterministic (0.0 %). Its extraBuffer[133..137] spring is dead
the same way (open call).

**Idea Card 3 — fringe afterimage (C read).** The eye adapts to a high-contrast moiré; when the bands move (pointer drag, a bass
hit changing `freq`, a click emitter), the old dark nulls linger as a pale complementary ghost before fading. State per texel:
held null depth `1 − beat`, decaying τ 0.35 s; the deficit (held − now) lifts the display toward a pale complement after ACES.
`beat` has no time term, so a still pointer at constant audio = HEAD.

**Idea Card 4 — white-light chromatic fringes.** Fringe spacing scales with wavelength: the beat envelope is evaluated per
channel at freq ×(0.95, 1, 1.05), so away from the zero-order band the contrast nulls split into soft colour fringes, as a
white-light moiré does. Not Cauchy (no dispersion law), just λ-proportional period. Two extra cos.

**A packing (new).** A = (held null, clock = time mod 8 s, 0, −155.5). writeTexture, alpha, depth unchanged.

**§12.1.** Native: yes (moiré viewing + white-light interference). Bounded deficit ≤ held ≤ 1, gain 0.35, applied after ACES.
No fade-in (invalid → held = now). Formula admission: exp decay; λ-scaled period — domain-native, not SATURATED.
