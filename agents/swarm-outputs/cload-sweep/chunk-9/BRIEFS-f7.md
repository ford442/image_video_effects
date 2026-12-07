# BRIEFS — chunk 9, fork f7 (vhs-tracking-mouse, perspective-tilt)

## vhs-tracking-mouse  (band (-157,-156], tag -156.5)

**Frame graph.** Single pass. A at HEAD = the ACES display RGBA (copy of writeTexture), read by nothing; C unread. Alpha = source
alpha (semantic), depth = source depth at the displaced sample. Not in multipassRegistry, no nextShader chain
(`grep -rn vhs-tracking-mouse shader_definitions src/renderer/multipassRegistry.ts`: only its own JSON). Old extraBuffer spring
was already removed by an earlier batch (mouse is raw).

**Idea Card — AGC recovery tail (C read).** Subject: a VHS deck's automatic gain control. When the damaged tracking band leaves a
line (pointer moves, knob recentres, auto-track locks), a real AGC does not snap back: its detector cap discharges over a few
hundred ms, so the lines the band just left stay milky/grey-lifted and chroma-drained for a moment. State: per-texel held AGC
amount, `held = max(agcNow, prev·exp(-dt/0.35 s))`, valid only if A.a tag in (-157,-156] and 0 < dt ≤ 0.5 s. Only the deficit
`held − agcNow` is applied, after ACES in display space, with HEAD's own AGC shape (luma mix 0.65, lift 0.16). Still pointer ⇒
deficit 0 ⇒ HEAD. Bounded (held ≤ 1, gain < 1). §12.1: native (AGC already an idea in the header; its time constant is the
physical missing piece), not a generic mix of colour.

**Idea Card — dropout compensator (1H substitution).** Subject: real decks hide a lost-carrier dropout by repeating the previous
scan line from a 1H delay line. Dark dashes are now part-filled (60 %) with the line above instead of going to flat black, so they
read as stuck-line smears. One extra fetch only where a dark dash is live.

**Formula admission.** Exponential hold / 1H delay: not on the saturated list (spring, fresnel, cauchy… avoided).

## perspective-tilt  (band (-158,-157], tag -157.5)

**Frame graph.** Single pass. A at HEAD = ACES display RGBA copy, read by nothing. Alpha = coverage (semantic), depth = mix of
texture depth and 1/t. Not chained, not in the registry.

**Idea Card — hand-held card inertia (C read).** Subject: a photo card tilted by hand has rotational inertia; the plane's
orientation follows the pointer with a first-order lag (τ 0.15 s, real time), not a spring (no overshoot; "spring" is SATURATED).
State: uniform pointer offset held at texel (0,0) of C (single-texel read), clock, tag. Invalid / first frame ⇒ snap to the
pointer (no fade-in). Still pointer ⇒ converges exactly to HEAD.

**Idea Card — print gloss highlight.** A glossy print catches the overhead lamp: Blinn highlight of a fixed upper-left lamp on the
rotated plane normal, scaled by tilt magnitude so an untilted card equals HEAD; drawn after ACES, bounded. Sweeps across the
card as it swings (the inertia makes the sweep lag naturally).

**Formula admission.** First-order lag + Blinn lobe; neither saturated (Fresnel deliberately not used).
