# BRIEFS — chunk 12, fork f10 (entropy-grid, spectral-mesh)

## entropy-grid — band (-223,-222]
Frame graph: single pass, no nextShader chain, not in multipassRegistry. HEAD A = ACES display RGBA (same as writeTexture), read by
nothing. Alpha = mix(source alpha, luma/ridge/crack translucency, influence·chaos). Depth = pass-through of readDepthTexture.
No extraBuffer. Two identical HEAD runs (pointer 0.3,0.6): 0.0 % → deterministic, no rescue.

Idea Card — Idea 3 "entropy relaxation wake" (C read). Subject: the pointer injects disorder into a grid of cells. Disorder does
not vanish the instant the pointer leaves: each texel holds its disorder amount (the influence) and lets it relax in real time.
Formula: held = max(influence, C.r · exp(−dt/τ_cell)), valid only with A.a in band and 0 < dt ≤ 0.5 s, else held = influence.
State only (A.r), never colour → cannot smear. It replaces `influence` in the warp, lock, crack and alpha terms, so the wake
shows as still-scrambled cells behind the moving pointer that re-order within ~0.4 s. Coord: same texel (gid), in-bounds.
Idea Card — Idea 4 "staggered re-crystallisation". Real disorder relaxes grain by grain: τ_cell = mix(0.12, 0.40, hash(cell)),
and a cell snaps back to order once its held disorder drops below 0.04, so cells pop back in a random order instead of a
uniform fade. Visible only in the wake (motion).
§12.1: native (entropy/relaxation is the subject); no SATURATED formula; no new params. Cost: one textureLoad on a heavy
shader (warped fbm 5×5 octaves) → noise.
A packing: (held disorder, 0, 0, −222 − 0.99·fract(t/8)). writeTexture unchanged (ACES display RGBA).

## spectral-mesh — band (-224,-223]
Frame graph: single pass, no chain, not in registry. HEAD A = (line, triLine, pull, finalAlpha) — header says "C is not read as
color"; nothing reads A. writeTexture = ACES display RGB + mesh alpha; depth = mix(depth, wire relief, 0.28). No extraBuffer.
Two identical HEAD runs: 0.0 %.

Idea Card — Idea 5 "wire phosphor persistence" (C read). The wires are the emissive layer; inside the pointer zone they wobble
and are pulled. Each texel holds its wire emission (line) and lets it decay in real time (τ 0.12 s): held = max(line,
C.r·exp(−dt/τ)), validity by A.a band + dt ≤ 0.5 s. Only the deficit (held − line) is drawn, ×0.25 in the wire's own spectral
colour, after ACES, on writeTexture only. A.r holds the clean held line (no trace), so nothing feeds back.
Idea Card — Idea 6 "strain-tuned grating redshift". The mesh is a diffraction grating; where the pointer pulls and stretches it,
the period grows and the diffracted colour shifts toward longer wavelengths: waveParam += pull · displacement · 0.12. Relative
hue shift inside the pull zone only.
§12.1: native; no SATURATED formula (not cauchy/thin-film). No new params.
A packing: (held line, triLine, pull, −223 − 0.99·fract(t/8)); A.a no longer mirrors alpha (nothing read it).
