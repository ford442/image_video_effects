# BRIEFS — chunk 7, fork f10 (dimension-slicer-guided, lenticular-holographic-shift)

## dimension-slicer-guided (band (-123,-122])
Frame graph (HEAD): writeTexture = ACES display rgb + alpha (src alpha blend + confidence + edge); A = the same vec4
(ACES display RGBA); C never read; B unused; depth out = source depth. Not in multipassRegistry, no nextShader chain
(grep shader_definitions + src: only its own JSON and src/shader_coordinates.json). Nothing else reads A, so A may
carry state.

Idea Card — **rift scar afterglow** (C read). Subject: a dimensional cut that follows the pointer. When the slab
moves, the space it just left does not knit back at once: a cooling cyan scar lingers on the ground it vacated and
fades in ~0.25 s real time. Held quantity = slab coverage `inSlice` (subject quantity, not colour).
A layout (NEW): A.r = held rift coverage (0..1), A.g = frame clock (time mod 8 s), A.b = 0, A.a = -122.5 tag
(band (-123,-122]). writeTexture unchanged in meaning (display rgb, same alpha).
Read: `textureLoad(dataTextureC, gid, 0)`; valid iff A.a in band and dt = fract((t - C.g)/8)*8 ≤ 0.5.
held = max(inSlice, C.r * exp(-dt / 0.25)); scar = held − inSlice (deficit only, ≥ 0). Static pointer → scar = 0
everywhere → a still frame is byte-identical to HEAD's look. Zero/foreign C → invalid → held = inSlice → scar 0.
Bounded: held ≤ 1, gain exp(-dt/τ) < 1.
Drawn after ACES on writeTexture only: display += cyan(0.35,0.65,1.0) * scar * 0.35 (clamped).

Idea Card — **healing seam aberration**. While the scar fades, the vacated ground still carries the rift's chromatic
split along the rift axis (riftDir × Aberration), shrinking with the scar: R/B taps at ±riftDir·aberration·scar, ACES'd and
blended by scar. Gated `if (scar > 0.004)` so the 2 extra fetches run only in the wake.

§12.1: native (rift + its own aberration axis); not a generic mix (history is coverage, never colour); formula family:
exponential decay / deficit hold (not SATURATED); visible only when the pointer moves (measured with MPATH).

## lenticular-holographic-shift (band (-124,-123])
Frame graph (HEAD): writeTexture = ACES display rgb + semantic alpha; A = same vec4 (comment: "A-slot = display
colour"); B = (strip, moire, viewAngle, semantic alpha) write-only; C never read. No chain/registry. A keeps display
rgb (trace-free); only A.a changes from semantic alpha to the state/tag channel (writeTexture keeps semantic alpha).

Idea Card — **ridge glint afterglow** (C read). Subject: the cylindrical-lens specular ridge that slides across each
lenticule as the view rocks. Real foil glints leave a brief bright streak (retinal persistence of a specular flash).
Held quantity = a broad glint lobe g = pow(max(R·z,0), 12) (raw, pre-threshold) per texel.
A.a = -123 - 0.999·held (band (-124,-123]) for every texel except (0,0), whose A.a = -123 - 0.999·fract(t/8) (frame clock,
one texel; uniform state read from texel (0,0)). Read: `textureLoad(dataTextureC, gid, 0)` and
`textureLoad(dataTextureC, vec2(0,0), 0)`; valid iff both tags in band and dt ≤ 0.5. held = max(g, prev·exp(-dt/0.18));
trail = held − g ≥ 0, drawn after ACES on writeTexture only.

Idea Card — **diffraction trail hue drift**. The trail is tinted with the holo palette shifted in hue by its age
(1 − trail/held): a fading glint walks through the foil's rainbow like real diffraction foil. No extra fetches.

§12.1: native; history is a glint scalar, never colour → nothing smears. Static view (no pointer motion) → the ridge
moves only by the slow sin(0.3t) drift → trail ≈ 0. Visible when the print is rocked (MPATH).
