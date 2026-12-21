# Notes: gen-bauble-reflection-wall re-upgrade (2026-12-20)

Card: `BRIEFS-bauble-reflection-wall.md`. Four ideas, no rescues. Saved params byte-exact (raw JSON text of `params` identical to HEAD); JSON gained words in `description` only. No new params: the uniform has only `zoom_params.xyzw` and all four are saved, so the ideas ride the existing controls (aurora on Mirror, bokeh glints on Glitter, shimmer on audio, inter-reflection structural).

## Kept verbatim
Brick lattice + 3x2 neighbour search, sphere-map reflection with the position offset, rim → backdrop mix, Fresnel / silver / frosted / lambert mix, KEY and FIRE glints, glitter bands / dots / stripes, pendulum + mids second swing + pointer nudge/push + click knock, threads, caps, shadow, bounce, depth, semantic alpha, emissive clamped before ACES, room + velvet fallback. A packing unchanged (display RGBA, not read back).

## Ideas in the diff (pointable by the `// Idea n` comments)
- 1 aurora thin-film glaze (§12.2F thin-film phase, used once here, admitted on the card because the AB iridescent coat is a real bauble finish): `thinFilm(cosT, thicknessNm)`; ~1 ball in 4 (`step(0.74, h7)`), gated by Mirror and absent on frosted balls; thickness `360 + 170·sin(qr.y·2.3 + qr.x·1.4 + t·0.3 + h7·τ)` flows across the swing-rotated frame so the hue slides as the ball turns.
- 2 neighbour inter-reflection: a smooth angular-weighted (w = a³) blend of the six lattice neighbours' tints into the rim colour, weight = smoothstep on |refl.xy|/rq, outer rim 0.84–1 stays wall. First attempt used hard `select` thresholds and drew pie-slice seams; replaced.
- 3 fairy-light bokeh glints: reflected-direction hash grid ×2.2, offset by the centre offset the env lookup already uses, jitter ±0.15, core `exp(-d²·140)·3` + halo `exp(-d²·24)·0.4`, scaled by Glitter × treble × gloss × view cosine.
- 4 harmonic shimmer along the rows (§12.9K band-to-scale): phase `τ(id.x·0.17 + rowDir·t·0.4 + id.y·0.29)`, `shim = fund³·mids·0.9 + oct⁶·treble·1.1`, rows alternate direction, zero in silence, bounded.
- Floor: emissive clamped to [0, 8] before ACES.

## Proof (SwiftShader minirender, 384 px, t = 4, stand-in + picture)
HEAD meanL 0.068 → 0.074 stand-in; ≈13 % of pixels move by > 0.04 at the silent default. nan 0 everywhere. naga 30.0 (via `verify-naga-wasm`) valid. Extremes sweep (slider corners × t = 3 / 600 × audio 1/1/1 × held pointer × 2 click ripples): nan 0, no validation errors. frameMs ≈ +30–40 % over HEAD (71–87 ms) under SwiftShader; not a real-GPU number.

## Limits
Default look is not pixel-identical to HEAD: the aurora balls, rim tint and fairy glints are ambient (the card said so), only the shimmer is audio-gated. No new slider could be added to switch them off. Stills only, SwiftShader; real-GPU motion and look are external QA.
