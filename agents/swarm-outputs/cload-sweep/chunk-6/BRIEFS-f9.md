# BRIEFS f9 — chunk 6: gen-plasma-mandala, gen-sentient-plasma-silk-nebula-forge

## Frame graph
- gen-plasma-mandala: single pass. A = ACES display RGBA (same as writeTexture), alpha = luma/ring/pulse coverage, depth = 1 − r/2.
  No reader of A; not in multipassRegistry, no nextShader. C = own previous A. HEAD never reads C.
- gen-sentient-plasma-silk-nebula-forge: single pass raymarch. A = ACES display RGBA (same as writeTexture), alpha = hit/glow/front
  coverage, depth = 1 − t/10. No reader of A; no chain. C = own previous A. HEAD never reads C.
- Both: A becomes STATE (held scalar, frame clock, aux, band tag) since nothing reads it; writeTexture / alpha / depth unchanged.

## gen-plasma-mandala (band (-101,-100], tag -100.5)
Idea Card — **recombination afterglow (THE READ)**
- Physics: when the hot spots of the column (diocotron vortex cores, X-point flashes, click pulse fronts) move on, the plasma they
  left recombines and glows dimly in a cooler line for a fraction of a second.
- Form: E_now = vortex_core + xpoint + pulse (raw emission); E = max(E_now, E_prev·exp(−dt/τ)), τ ≈ 0.3 s real time (clock in A.g,
  time mod 8 s; valid only if C.a in (-101,-100] and 0 < dt ≤ 0.5 s). Draw only the deficit (E − E_now), violet-blue, added after
  ACES on writeTexture only. A = (E, clock, 0, -100.5). Zero/foreign C → E = E_now → frame 1 = HEAD. Gain < 1 → bounded.
- §12.1: visible at defaults because the vortex cores rotate with spin·1.7 − 0.6t every frame.
Idea Card — **magnetic flux-surface contours**
- A magnetically confined plasma sits on nested flux surfaces; draw faint thin contour lines of the plasma field value (the field the
  colour already uses), brighter near the column. No extra fetches.

## gen-sentient-plasma-silk-nebula-forge (band (-102,-101], tag -101.5)
Idea Card — **shuttle heat afterglow (THE READ)**
- The shuttle glint (an existing idea) is a hot band sweeping the silk; silk it has passed keeps a dull ember glow that cools.
- Form: H_now = shuttle (on hits); H = max(H_now, H_prev·exp(−dt/0.5 s)) only if the same surface (|t − t_prev| < 0.06, ray distance
  stored in A.b) and the tag/clock are valid. Deficit (H − H_now) drawn ember-orange after ACES, writeTexture only.
  A = (H, clock, t, -101.5).
Idea Card — **embedded protostars**
- Sparse hashed star points in the nebula background (miss pixels), faintly reddened, dimmed where the core glow is strong. Static
  (no per-frame salt), so they never twinkle-strobe.

Formula admission: none of the forms are SATURATED (idea-usage checked); all domain-native.
