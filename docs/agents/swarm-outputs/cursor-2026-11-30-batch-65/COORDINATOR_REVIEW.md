# Coordinator review — cursor/batch-65 (2026-11-30)

Cards in `BRIEFS.md` were written before the WGSL. Each numbered idea is marked in the shader with a `── Idea (2026-11-30)` comment. Saved params were not edited.

| Shader | Verdict | Ideas in the diff | Formula | Packing |
|---|---|---|---|---|
| gen-quantum-mycelium | pass | subapical branch; Woronin body | none | ACES display RGBA, unchanged |
| tesseract-fold | pass | seed bubbles; silver stain | none new (prior orbit trap and fold-count stay) | post-ACES display RGBA, unchanged |
| hybrid-spectral-decomposed | pass | group-delay trail; Nyquist foldback | none | signed DoG bands in A, unchanged |
| neural-raymarcher | pass | shell occlusion; myelin sheen | none new (prior step-count AO stays) | ACES display RGBA, unchanged |
| temporal-frequency-decomposition | pass | second harmonic; zero-crossing tick | none | display RGBA, A = writeTexture, unchanged |
| audio-voronoi-gabor | pass | nucleation pit; Gabor sidelobe | none | ACES display RGBA, unchanged |
| gen-prismatic-quantum-glass-chrysalis-engine | pass | cremaster; exuvial fluid | none | ACES display RGBA, unchanged |
| voronoi-dynamics | pass | gravity drainage; second Newton order | none | raw sim in A, unchanged |
| galaxy-sim | pass | de Vaucouleurs bulge; outer spur | none new (prior Beer-Lambert stays) | raw density fields in A, unchanged |
| alucinate-hdr | pass | energy-conserving bloom; overload lamp | §12.2F energy-conserving bloom (only file) | raw HDR in A, unchanged |

§9 checklist, all ten:

- Idea card exists and names KEEP VERBATIM from the current file.
- Each idea is pointable in the WGSL.
- Kernels and param roles kept. No slider was rewired.
- Diffs are the two ideas plus the header line and, where the new structure has coverage, a term in the existing alpha.
- No spring, shockwave, or palette shared across the batch. The temporal lens spring was already in that file and was left alone.
- A packing matches how C is read. hybrid-spectral-decomposed and voronoi-dynamics and galaxy-sim still store raw fields. alucinate-hdr still stores pre-tonemap HDR. ACES stays off those stored fields.
- Saved params unchanged.
- No new extraBuffer writer.
- Naga: 10/10 on these files before the catalog gate.

§12.7:

- Briefs include the mechanism interrogation.
- The one new formula is named in NOTES and in the alucinate-hdr `Ideas:` line.
- No new §12.2 row is shared. Prior orbit trap, fold-count, step-count AO, and Beer-Lambert stay on the files that already had them.
- Each idea consumes a quantity the file already had (bridge tip and septum, pane hash and fold count, high-band axis and high residual, march weight and node mask, the same history taps and the phase, the cell anchor and the bank frequency, the posterior pole and the interior sample, the black-film mask and the border hue, the radius and the arm cosine, the glow fraction and the clip zone).
- No `fwidth` / `dpdx`. New `pow` bases are `max(..., 1e-4)` or `max(..., 0.0)`. Colour goes through the file's existing ACES on the display write. Galaxy and voronoi-dynamics and hybrid-spectral-decomposed and alucinate-hdr do not tone-map the fields they store.
