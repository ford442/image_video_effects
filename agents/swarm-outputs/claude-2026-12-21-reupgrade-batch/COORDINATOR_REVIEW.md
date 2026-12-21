# Coordinator review: claude-2026-12-21-reupgrade-batch (4 shaders)

| Check | frost-fern-dla | hoarfrost-dla | wof-silhouette-laser-cage | wof-stage-haze-fluid |
|---|---|---|---|---|
| Idea Card before diff | ✓ | ✓ | ✓ | ✓ |
| Each idea pointable in WGSL | ✓ (1–4) | ✓ (1–3) | ✓ (5–8) | ✓ (5–8) |
| KEEP VERBATIM holds | ✓ | ✓ | ✓ seed/flood untouched | ✓ pressure untouched |
| Not boilerplate-dominated | ✓ | ✓ | ✓ | ✓ |
| No shared overlay across files | ✓ | ✓ | ✓ | ✓ |
| A packing matches C reads | ✓ (A.a melt time off-ice) | ✓ (A.w sublimation off-ice) | ✓ unchanged | ✓ unchanged |
| Saved params unchanged | ✓ | ✓ | ✓ | ✓ |
| Springs / extraBuffer | none | none | none | none |
| naga / extraBuffer / dead sliders | ✓ | ✓ | ✓ (3 passes) | ✓ (3 passes) |
| Face guard exact (WoF) | — | — | ✓ 0.0 | ✓ 0.0 |

All four pass. Open call: laser-cage seed pass depth polarity (see its NOTES).
