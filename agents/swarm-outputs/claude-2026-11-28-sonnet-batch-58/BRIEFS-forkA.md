# BRIEFS — fork A (sonnet/batch-58). Written before any WGSL edit.

## Shared HEAD findings
- Forge: slider sweep (x/y/z/w 0..1), t = 1.3 / 4 / 17, held pointer: all live, no NaN. `MAX_STEPS` 120 → 500 changes 0.0% px, so no unconverged-march defect. No rescue.
- Labyrinth: (a) pointer HELD scales the warped domain by `1 + my*0.5` (0.5..1.5) but `map()` does not divide the distance by it: at (0.8, 0.9, held) 16.8% of pixels hit with d < −0.002 (overshoot into glass) vs 1.0% unheld. Rescue candidate (held state only). (b) ~1.5% of pixels exhaust 100 steps and fall to sky alpha 0.3 (dotted holes when composited). Left as is unless cheap. (c) The solid dark blob at t=11.3 / ior=1 is a real hit with a very long absorbing interior path — Beer-Lambert behaving, not touched.

## SHADER: gen-crystalline-nebula-weaver-forge
IDENTITY: a hollow ball of small folded-KIFS crystals around a pulsing forge core, hung in blue nebula haze with woven gold threads.
KEEP VERBATIM: KIFS folds/rotations/iteration mapping; void 1.5; core + `coreState()`; threads; refraction + Cauchy; fold-count tint; step AO; the four param roles; A = ACES display RGBA (C unread).
MECHANISM INTERROGATION
- t1 (deepen the kernel): the nebula term approximates gas glowing near surfaces with one fixed blue — it ignores that the gas is lit by an ionising source (the core).
- t2 (physics one step further): a hot source inside gas makes a Strömgren sphere (ionised inside, neutral outside) whose radius grows with source output and shrinks with gas density; a source that pulses drives a pressure front into the medium, and stressed crystals give off light (piezoluminescence).
- t3 (promote an intermediate): `coreState()` already has the pulse and `rate`; the march already has `length(p)` and the nebula sample at every step; the hit has fresnel.
- t6 (history): C unread; stays unread.
ADD (2):
  1. Strömgren ionisation zoning of the EXISTING nebula accumulator: inner gas takes [O III] teal, a thin shell at the ionisation front takes H-alpha rose, gas outside keeps the HEAD blue. Radius ∝ cbrt(core output) / density^(2/3) (Nebula Density keeps its role, now also compresses the ionised bubble).
  2. Piezoluminescent pressure front: each core beat (same `rate` as the pulse, launched at its peak) sends one spherical front outward; crystals it crosses emit cold violet-white light and the gas brightens in the shell. Bass strengthens it.
FORMULA ADMISSION: no §12.2 row claimed; both domain-native, consume values the file already computes, no state/param. Deletion test: remove both → HEAD forge; keep only them → not recognisable (they are colour/light on the existing gas and crystals).
OPTIMISATION (pure, to pay for the ideas): the two KIFS rotation matrices are loop-invariant; hoist them out of the loop (bit-identical).
FORBID: starfields, ripple overlays, palette swap, new geometry.
A PACKING: ACES display RGBA (unchanged).

## SHADER: gen-chromodynamic-glass-labyrinth
IDENTITY: an endless lattice of counter-rotating hollow glass cubes with prismatic refraction, ridden from inside.
KEEP VERBATIM: warp_p / cell repetition / smax box−sphere; parity spin + per-cell ior and radius; interior march + Beer-Lambert; Cauchy; Schlick entry/exit; reflection march; camera rescue; four param roles; A = ACES display RGBA.
MECHANISM INTERROGATION
- t1: shading approximates cut glass with face normals only; edges (where cut glass actually flashes) are not treated differently.
- t2: "chromodynamic" light inside a lattice: colour charge is confined — three charges held in tubes along the frame; seen through glass they refract and disperse with it.
- t3: the interior ray (entry p → exit q, per wavelength) is computed and only its length and exit phase are used; the cube-frame edges are where the glass survives the sphere subtraction.
- t6: C unread; stays unread.
ADD (2):
  1. Colour-confinement flux tubes: a thin filament runs along each cube-frame edge inside the glass (local cell coords, same rotation as `map()`), one charge colour per edge axis (parity swaps the cycle), pulses running along it. Evaluated analytically on each wavelength's interior segment (closest approach), so it refracts/disperses with Refraction Index and Dispersion and is dimmed by the same Beer-Lambert. Mids brighten.
  2. SDF curvature bevel flash (§12.2E "SDF curvature"): 6-tap Laplacian of `map()` at the hit; convex cut edges (box bevels, sphere rims) get a polished-edge glint from the existing reflection vector, spectrally tinted, treble lifts it.
RESCUE: divide `map()` distance by the held-pointer warp scale (exact world distance; identical when not held).
FORMULA ADMISSION: SDF curvature — family E, consumes `map()` at an existing hit, deletion test passes. Flux tubes: domain-native.
FORBID: scanlines, thin-film restyle, springs, new primitives in the SDF (filaments are emission only).
A PACKING: ACES display RGBA (unchanged).
