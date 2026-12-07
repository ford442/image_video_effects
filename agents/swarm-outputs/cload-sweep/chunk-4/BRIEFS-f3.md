# BRIEFS f3 — hex-lens, gen-ethereal-neon-bismuth-origami (chunk 4)

## hex-lens (image)
Frame graph: single pass. A = raw fields (influence, hexMask, rim+bokeh, finalAlpha) — HEAD; nothing else reads A
(no chain in multipassRegistry; no other definition references the file). C = last frame's A in this slot.
writeTexture = luminance-ACES display × alpha (premultiplied), alpha 0.48..0.98. Depth = refracted depth mix.

Idea Card — **viscoelastic lenslet relaxation** (THE READ). Tunable elastomer/liquid microlenses do not snap back: the
pointer's bulge (influence) relaxes with a time constant. C.x is last frame's held influence (data, not colour),
accepted only if C.a is in this file's band (-47,-46] (A.a = -46 - 0.9·finalAlpha). influence = max(now, held×0.9):
cells the pointer just left stay magnified/rotated and sink back over ~0.3 s; a still pointer adds nothing (held×0.9 <
now), a still photo with no pointer motion is untouched, zero C / other effects read held = 0. Bounded (gain 0.9).
§12.1: native (the lens IS the pointer-driven deformation); not a colour mix; per-frame decay (open call).

Idea Card — **Shack–Hartmann spot field**. A microlens array in front of a sensor focuses each lenslet to a spot that
is displaced by the local wavefront tilt. Here the photo's luminance gradient at the cell centre (2 extra taps) is the
"wavefront slope": a small warm focal spot per cell, shifted along the gradient, everywhere on the array (stronger
under the pointer). Formula admission: Gaussian spot + finite-difference gradient (not SATURATED; thin-film/Newton
rings rejected — thin-film is SATURATED).

## gen-ethereal-neon-bismuth-origami (generative)
Frame graph: single pass. A = outC = (ACES+gamma display col, coverage alpha); writeTexture = acesToneMap(outC.rgb)
(double tone map in HEAD — open call, not fixed), alpha = outC.a. Depth = 1 - t/10. Nothing else reads A.
C = last frame's A.

Idea Card — **neon crease persistence** (THE READ). The origami crease glow (Idea 2, magenta neon) is a gas-discharge
line: when a fold rotates away the ionised line keeps glowing and fades. Crease intensity E is held in A.a as
-47 - 0.99·E (band (-48,-47]); E = max(crease, E_prev×0.8). Only the deficit (E − crease) glows, violet-pink, added to
writeTexture AFTER its tone map (display space); A keeps the trail-free colour. Same texel (folds rotate ≲ 1 px/frame
at 60 fps). Zero C / foreign C: outside the band → E_prev = 0. Bounded.

Idea Card — **mountain / valley fold colouring**. Origami crease patterns are drawn as mountain and valley folds.
The sign of the normal's turn along the tangent (dot(n2 − n, tang)) classifies the crease: mountain folds keep the
magenta neon, valley folds glow electric blue. Zero extra map() calls (reuses n2).
