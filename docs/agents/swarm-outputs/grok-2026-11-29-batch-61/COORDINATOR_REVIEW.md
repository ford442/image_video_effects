# Coordinator review — cursor/batch-61 (grok, 2026-11-29)

Cards in `BRIEFS.md` were written before the WGSL. Each numbered idea is marked in the shader with a `── Idea` comment (or, where the idea is the second half of one block, the comment names it). Saved params were not edited.

| Shader | Verdict | Ideas in the diff | Formula | Packing |
|---|---|---|---|---|
| gen-celestial-nanite-swarm-nebula | pass | wind bow/lee; corona at F1 = 0.12 | none | ACES display RGBA, unchanged |
| infinite-zoom | pass | orbit trap; log branch cut | §12.2E orbit trap (only file) | ACES display RGBA, unchanged |
| multi-fractal-compositor | pass | octave frame; depth parallax | none | ACES display RGBA now stored in A; C unread |
| neural-raymarcher | pass | refractory trough; saltatory hop | none new (prior AO stays) | ACES display RGBA now stored in A; C unread |
| hybrid-spectral-decomposed | pass | crossover mud; sort comet | none | A stays signed DoG bands |
| gen-chrono-kinetic-fractal-engine | pass | gear oil; ruby pivots | none | ACES display RGBA, unchanged |
| voronoi-dynamics | pass | Young-Laplace specular; Newton black film | none | raw sim in A, unchanged |
| gen-quantum-mycelium | pass | apical vesicles; hyphal sheath | none | ACES display RGBA, unchanged |
| gen-prismatic-quantum-glass-chrysalis-engine | pass | inter-rib windows; photoelastic cracks | none | ACES display RGBA, unchanged |
| audio-voronoi-gabor | pass | membrane tear fringe; orientation shear | none | ACES display RGBA, unchanged |

§9 checklist, all ten:

- Idea card exists and names KEEP VERBATIM from the current file.
- Each idea is pointable in the WGSL.
- Modes, kernels, and param roles kept. Camera Rotation on neural-raymarcher is still the fog density the main path already used.
- Diffs are the two ideas plus, on two files, an A store of the display colour that was already written to writeTexture.
- No spring, shockwave, or palette shared across the batch.
- A packing matches how C is read. hybrid-spectral-decomposed and voronoi-dynamics still store raw fields, and ACES stays on the display write.
- Saved params unchanged.
- No new extraBuffer writer. multi-fractal-compositor's existing read of extraBuffer[10] was left as it was.
- Naga, extraBuffer, and dead sliders: see NOTES.

§12.7:

- Briefs include the mechanism interrogation.
- The one formula is named in NOTES and in the infinite-zoom `Ideas:` line.
- No §12.2 row is on more than one file. The prior step-count AO on neural-raymarcher was not copied.
- Each idea consumes a quantity the file already computed (F1, orbit z, layer zoom and depth, fire phase, DoG bands, the sort run, torus/octahedron distances, site spacing, bridge tip, march distance, rib mask, crack gap, wall normal, the two Gabor angles).
- No `fwidth` / `dpdx`. New `pow` bases are clamped non-negative. Colour is clamped before the existing ACES calls.
