# BRIEFS — chunk 8, fork f1

## breathing-kaleidoscope-morph (band (-125,-124], tag -124.5)
**Frame graph.** HEAD writes ACES display RGB + top-hat luma (alpha) to writeTexture and the PRE-ACES RGBA to
dataTextureA. C (= previous A) is never read; no other shader chains into or out of it (grep: only its own JSON;
not in multipassRegistry). Depth is passed through. A is free to become state.

**Idea Card — mirror-seam glint trail (C read).** Subject: a rotating mirror tube. The bright bevel line where two
mirrors meet is a specular glint; when the tube turns (rotation ping-pong) or the pointer drags the apex, the eye
sees the glint smear into a short fading fan (phosphor-like persistence of a moving specular line). State in A:
r = held seam glint (scalar, real-time decay τ 0.5 s), g = frame clock (time mod 8 s), b = 0, a = tag.
Only the deficit held − now is drawn, after ACES, cool white, on writeTexture. Valid only if tag in band and
dt ≤ 0.5 s → zero C / foreign C contribute nothing (no fade-in, no latch). Static frame: seams are part of the
effect's own moving layer; with rotation speed 0 and a still pointer deficit → 0.
**Idea Card — bevel prism fringe.** The bevelled glass edge refracts: a thin blue fringe just inside the seam line
and a red/amber fringe just outside it, scaled by the breath (only exists with the mirrors). Local to seams; no
frame recolour.
§12.1: native (optics of the mirror tube); not a generic history blend; formula admission: no SATURATED names
(cauchy/fresnel avoided by name — the fringe is a fixed two-band offset, not a Cauchy dispersion model).

## radial-hex-lens (band (-126,-125], tag -125.5)
**Frame graph.** HEAD writes ACES display + semantic alpha to writeTexture; dataTextureA holds raw fields
(falloff, hex_size, alpha, bass) and B diagnostics. Neither A nor B is read by anything (C unused; no chain,
not in registry). A becomes state; B kept.

**Idea Card — photoreceptor light adaptation (C read).** Subject: a compound eye. Ommatidia photoreceptors adapt
to the light they see (τ ≈ 0.3 s); a cell that suddenly sees brighter light gives an ON transient (flare), one
that sees darker gives an OFF dip, then both settle back. State in A: r = adapted display luma, g = clock,
b = 0, a = tag. adapt = cur + (prev − cur)·exp(−dt/τ); transient = cur − adapt; gain clamp(1 + 1.6·transient,
0.6, 1.6) applied after ACES inside the lens only (× falloff). Still pointer / still photo → adapt = cur → 0.
Zero/foreign C → adapt = cur → identical to HEAD. Bounded gain, decays → no runaway.
**Idea Card — corneal thin-film iridescence.** Insect corneal facets carry nanostructured thin films that show
interference colour at grazing angles: a faint hue band on each dome's rim (where the dome normal tilts away),
hue set by the tilt, inside the lens only.
§12.1: both native to compound eyes; no SATURATED names.
