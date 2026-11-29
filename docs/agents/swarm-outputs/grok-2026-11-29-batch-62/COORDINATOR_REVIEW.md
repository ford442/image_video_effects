# Coordinator review — cursor/batch-62 (grok, 2026-11-29)

Cards in `BRIEFS.md` were written before the WGSL. Each numbered idea is marked in the shader with a `── Idea` comment. Saved params were not edited.

| Shader | Verdict | Ideas in the diff | Formula | Packing |
|---|---|---|---|---|
| gen-molten-planetary-core | pass | tangent-cylinder belt; seismic afterslip | none | ACES display RGBA, unchanged |
| temporal-rgb-ghost | pass | charge smear; comet-head spark | none | display RGBA. ACES on the live photo only |
| temporal-feedback-zoom-tracer | pass | rolling shutter; interlace gap | none | display RGBA. ACES on the live photo only |
| gen-radiant-chrono-glass-nautilus | pass | septal neck; body chamber | none | ACES display RGBA, unchanged |
| temporal-decay-multiresolution | pass | temporal loupe; Laplacian residual | none | display RGBA; A.a stays ultra-slow luminance. ACES on the live photo only |
| gen-ethereal-chrono-flora-loom | pass | shed; heddle ring | none new (prior §12.2F lamp stays) | ACES display RGBA, unchanged |
| scan-distort-gpt52 | pass | horizontal blanking; aperture grille on the crest | none | ACES display RGBA, unchanged |
| gen-symbiotic-cyber-mycelium | pass | anastomosis scar; hyphal septa | none | ACES display RGBA, unchanged |
| spec-hypercube-projection | pass | far-cell dash; pane crease | none | ACES display RGBA, unchanged |
| emergent-calligraphic-weave | pass | nib slit; ink meniscus | none | raw sim in A, unchanged. ACES on writeTexture only |

§9 checklist, all ten:

- Idea card exists and names KEEP VERBATIM from the current file.
- Each idea is pointable in the WGSL.
- Modes, kernels, and param roles kept. The three history-ring discharge / max-hold / persistence paths are unchanged apart from the live-photo grade.
- Diffs are the two ideas plus, on the three tracers, one ACES of the live sample.
- No spring, shockwave, or palette shared across the batch. The scan grille is on the lit crest only. The zoom tracer's interlace is the older field's brightness, not a grille.
- A packing matches how C is read. Calligraphy still stores raw ink. The decay shader's A.a is still ultra-slow luminance.
- Saved params unchanged.
- No new extraBuffer writer. The decay shader's existing spring at [133..138] was left as it was.
- Naga and dead sliders: see NOTES.

§12.7:

- Briefs include the mechanism interrogation.
- No new §12.2 row, so none is shared. The flora loom's existing soft inverse-square lamp was not copied.
- Each idea consumes a quantity the file already computed (cylindrical radius, the click front, the green displacement, the oldest comet tap, the rotation angle, the even-field age, the septum/siphuncle distances, the spiral radius, the fast and medium windows, the pointer lens, the two helix radii, the shuttle z, line phase, the scan crest, the three axis distances, alongAxis, edge w, the face diagonal, ribbon distance, the pool gradient).
- No `fwidth` / `dpdx`. New colour is clamped before the new ACES calls. The composites that feed the history ring are not passed through ACES.
