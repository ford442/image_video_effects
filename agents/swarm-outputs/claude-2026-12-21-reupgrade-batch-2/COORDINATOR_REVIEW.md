# Coordinator review: claude-2026-12-21-reupgrade-batch-2 (4 shaders)

| Check | growing-wreath-lights | serpent-aura-halo | laser-harp-haze | drop-hit-kit |
|---|---|---|---|---|
| Idea Card before diff | ✓ | ✓ | ✓ | ✓ |
| Each idea pointable in WGSL | ✓ (1-3) | ✓ (5-8 = cards 1-4) | ✓ (1-3) | ✓ (1-3) |
| KEEP VERBATIM holds | ✓ | ✓ | ✓ | ✓ |
| Not boilerplate-dominated | ✓ | ✓ | ✓ | ✓ |
| No shared overlay across files | ✓ | ✓ | ✓ | ✓ |
| A packing matches C reads | ✓ unchanged | ✓ b / a = wake (were 0) | ✓ row-0 state texels | ✓ unchanged |
| Saved params unchanged | ✓ | ✓ | ✓ | ✓ |
| Springs / extraBuffer | none | none | none | none |
| naga-wasm / extraBuffer / dead sliders | ✓ | ✓ | ✓ | ✓ |
| Face guard exact (inside ellipse) | n/a | ✓ 0.0 | ✓ 0.0 | n/a (none at HEAD) |
| Saturated formula (§12.8) used | none | none | none (not a ghost chain) | none (not Cauchy) |
| frameMs HEAD -> new (SwiftShader) | 144 -> 164 | 107 -> 132 | 15 -> 50 at 256 px | 28 -> 32 |

Open calls: (1) the brief asks for a "face guard" and a "pointer-placed epicentre" on drop-hit-kit; neither is missing in a way a fix could address (no guard at HEAD, epicentre already follows a press). (2) The harp is 3.3x HEAD's frame time on SwiftShader; a real GPU should not feel it, but it was not measured on one. (3) New params were requested "if any"; there is no uniform slot for a fifth, so every idea rides an existing slider, the pointer, a click, audio, or the drop envelope.
