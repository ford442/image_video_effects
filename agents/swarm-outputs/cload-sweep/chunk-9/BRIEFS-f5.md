# BRIEFS — chunk 9, fork f5 (velvet-scatter-bloom, vaporwave-horizon)

## Frame graph
- **velvet-scatter-bloom** (image, single pass). HEAD: A = ACES display RGBA (copy of writeTexture), read by nothing; alpha = semantic glow alpha; depth out = glow energy. Not in multipassRegistry, no nextShader chain. No ring reads. extraBuffer unused. NEW: A = state (held brush r, clock g, 0, tag -152.5); writeTexture/alpha/depth unchanged.
- **vaporwave-horizon** (image, single pass). HEAD: A = ACES display RGBA, read by nothing; alpha = sky transmission / fog+line coverage; depth passes source depth. Not in registry/chain. NEW: A = state (held cyan line r, held magenta line g, clock b, tag -153.5).

## Idea cards
**velvet — Idea 3 "brushed-pile shading mark" (C read).** Subject: velvet. Drawing a finger across velvet flattens the pile; the track reads darker until the fibres spring back. State: max(brush now, C.r·exp(−dt/0.9 s)); brush now = pointer footprint (r 0.10, ×0.5 hover, ×1 held). Only the deficit (held − now) is drawn, after ACES, as a darker, slightly warm track. Static pointer → deficit 0 → identical to HEAD. Validity: tag in (-153,-152] and dt ≤ 0.5 s.
**velvet — Idea 4 "pile fibre-tip glints".** Fine valueNoise streaks stretched along the nap direction modulate the velvet ±(0.035–0.1), strongest under the sheen. Native: the anisotropic pile.
**vaporwave — Idea 4 "neon phosphor persistence" (C read).** Subject: neon vector grid on a CRT aesthetic. Held line cores (cyan longitudes, magenta latitudes, visible coverage after fog) decay with τ 0.1 s; the deficit is added in display space in each line's colour, so scrolling lines leave a short phosphor trail. Floor only.
**vaporwave — Idea 5 "sun glitter path".** The wet mirror floor breaks the sun's reflection into a column of horizontal glints below the sun that widens toward the viewer and scrolls with the grid.

## §12.1 / formula admission
Both C ideas are held-state deficits (domain-native persistence), not colour blends; no SATURATED formula used (no Beer-Lambert/ACES re-use as an idea).
