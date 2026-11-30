# Coordinator review — cursor/batch-64 (2026-11-30)

Cards in `BRIEFS.md` were written before the WGSL. Each new idea is marked in the shader with a `── Idea (2026-11-30)` comment. Saved params were not edited.

| Shader | Verdict | Ideas in the diff | Formula | Packing |
|---|---|---|---|---|
| gen-cyber-organic-void-mycelium-pulsar | pass | septal plates; spore-fall columns | none new (prior Fresnel and Rayleigh stay) | ACES display RGBA, unchanged |
| gen-magnetic-storm | pass | Birkeland curtains; SAR arc | none | ACES display RGBA, unchanged |
| crystal-illuminator | pass | culet pin; rutile silk | none new (prior Snell and Cauchy stay) | ACES display RGBA, unchanged |
| gen-chrono-kinetic-fractal-engine | pass | jewel setting; hairspring | none | ACES display RGBA, unchanged |
| spec-quaternion-julia | pass | real-axis orbit trap; neighbouring-slice ghost | §12.2E orbit trap (only new row) | raw HDR in A, ACES on writeTexture, unchanged |
| gen-celestial-nanite-swarm-nebula | pass | docking weld; ion wake | none new (prior Beer-Lambert and HG stay) | ACES display RGBA, unchanged |
| multi-fractal-compositor | pass | plate misregistration; ink bleed | none | ACES display RGBA, unchanged |
| crystal-mosaic | pass | seed bubble; mortar lip | none | ACES display RGBA, unchanged |
| infinite-zoom | pass | isometric circle; annulus seam | none new (prior orbit trap not extended) | ACES display RGBA, unchanged |
| crystal-refraction | pass | hearts; culet | none new (prior energy-conserving fire stays) | ACES display RGBA, unchanged |

§9 checklist, all ten:

- Idea card exists and names KEEP VERBATIM from the current file.
- Each idea is pointable in the WGSL.
- Kernels and param roles kept. No slider was rewired.
- Diffs are the two ideas plus the header line. No plumbing restamp.
- No spring, shockwave, or palette shared across the batch. Hearts, septa, curtains, and welds each belong to the body that already had that structure.
- A packing matches how C is read. The quaternion Julia still stores raw HDR colour. The others still store display colour. None of these files read C.
- Saved params unchanged.
- No new extraBuffer writer. multi-fractal-compositor's existing read of extraBuffer[10] was left as it was.
- Naga: 10/10. Dead sliders: 0 new.

§12.7:

- Briefs include the mechanism interrogation.
- The one new formula is named in NOTES and in the quaternion `Ideas:` line. No §12.2 row is new on more than one file.
- Each idea consumes a quantity the file already had (the twisted cell frame, the node position, oval radius and night angle, pav_r and purity, the octahedron tip and the gear plane, the DE loop and the perigee, dust/core and the drift, the frame rectangle, the tile hash and borderDist, c/d/z0 and wrappedR, along/perp and the table octagon).
- No `fwidth` / `dpdx`. New colour goes through the file's existing ACES on the display write. The quaternion axis-trap sample is a distance, not a colour, and the stored A colour is still pre-ACES.
