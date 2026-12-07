# BRIEFS — chunk 11, fork f2 (reactive-glass-grid, phase-shift)

## reactive-glass-grid — band (-187,-186]
Frame graph: single pass (no nextShader, not in multipassRegistry; grep clean). HEAD A = ACES display RGBA (= writeTexture),
read by nothing. Alpha = translucency mix (gColor.a, edge, influence, grout, fresnel). Depth = sampled depth + influence*0.05.
HEAD defect: spring centre kept in extraBuffer[133..137] (zeroed every frame; thread (0,0) rewrites it mid-dispatch, other
workgroups read 0 or the new value). Two identical HEAD renders differ: still pointer (0.25,0.3) 21.4% / 15.1% px; moving
pointer 11.3% / 6.3% → visible race (PROOF-glass-head-race.png in scratch) → RESCUE: spring pos/vel move into C texels.

Idea Card 3 (C read) — pane relaxation: a pane pushed by the pointer or a click shock ring relaxes back over ~0.3 s instead of
snapping flat. A.r holds influence per texel; held = max(now, prev·exp(-dt/0.3)) (real-time, valid only with band tag and
dt ≤ 0.5 s). Held influence drives only the bump/normal (geometry), so the photo is re-refracted, never re-used → no smear.
Idea Card 4 — residual-stress photoelastic fringes: while a pane relaxes (held − now > 0) the stressed glass shows faint
interference colour bands (isochromatics) along the pane; display-space add after ACES, gain ≤ 0.12, writeTexture only.
§12.1: subject = glass panes under load; native temporal = elastic relaxation + stress birefringence. Admission: not
saturated (spring rescue is existing state, not a new idea; no thin-film/fresnel added).
A packing NEW: texel (0,0) = spring (pos.xy, vel.xy); every other texel = (held influence, clock = time mod 8, 0, -186.5).
Validity read from texel (1,0).

## phase-shift — band (-188,-187]
Frame graph: single pass, grep clean. HEAD A = ACES display RGBA, read by nothing. Alpha = volumetric alpha + dist + treble.
Depth = weighted layer depth. Deterministic (no extraBuffer).
Idea Card 5 (C read) — chromatic group delay: each colour channel's rotation centre follows the pointer with its own delay
(R 0.05 s, G 0.10 s, B 0.17 s; ledger idea "chroma-delay", 11 uses, not saturated) so a moving pointer fans the R/G/B phase
fields apart and they re-converge at rest. State in C texels (0,0)/(1,0) (uniform → 2 single-texel loads).
Idea Card 6 — layer parallax lag: the deeper zoom layers use a centre that lags towards the B centre with layer depth, so the
layered tunnel fans out in parallax while the pointer moves.
At rest both ideas equal HEAD. A packing NEW: (0,0) = (R.xy, G.xy); others = (B.xy, clock, -187.5).
