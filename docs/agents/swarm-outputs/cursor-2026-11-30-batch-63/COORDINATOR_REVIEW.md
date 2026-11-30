# Coordinator review — cursor/batch-63 (2026-11-30)

Cards in `BRIEFS.md` were written before the WGSL. Each numbered idea is marked in the shader with a `── Idea (2026-11-30)` comment. Saved params were not edited.

| Shader | Verdict | Ideas in the diff | Formula | Packing |
|---|---|---|---|---|
| gen-prismatic-cyber-auroral-manta-swarm | pass | dorsal fin; wingtip vortices | none | ACES display RGBA, unchanged |
| gen-cybernetic-plasma-orchid-nexus | pass | lateral sepals; nectar spur | none | ACES display RGBA, unchanged |
| gen-vitreous-quantum-lotus-singularity | pass | carpel seeds; margin anthocyanin | none new (prior Snell piping and golden-angle pits stay) | raw normal/material in A, unchanged |
| gen-brutalist-monument | pass | rust halos; rising damp | none new (prior HG haze and Rayleigh stay) | pre-ACES RGBA in A; ACES on writeTexture |
| gen-prismatic-cyber-chrono-void-tortoise | pass | keratin beak; hinged plastron | none | ACES display RGBA, unchanged |
| gen-symbiotic-bismuth-crystal-dragon-core | pass | hanging ichor beads; scale keels | none new (prior fold-count and Schlick stay) | ACES display RGBA, unchanged |
| gen-chromodynamic-glass-labyrinth | pass | photoelastic fringes; seed bubble | none new (prior Cauchy, Fresnel, curvature stay) | ACES display RGBA, transmission alpha |
| gen-aethereal-ferrofluid-chrono-core | pass | labyrinth ridges; tick meniscus | none | ACES display RGBA, unchanged |
| gen-ethereal-cyber-aurora-mantis-shrine | pass | raptorial spines; compound eyes and ocelli | none | ACES display RGBA, unchanged |
| gen-sentient-quantum-chrono-leviathan-moth | pass | eyespot; marginal hair fringe | none new (prior Beer-Lambert stays) | ACES display RGBA, unchanged |

§9 checklist, all ten:

- Idea card exists and names KEEP VERBATIM from the current file.
- Each idea is pointable in the WGSL.
- Kernels and param roles kept. No slider was rewired.
- Diffs are the two ideas plus the header line. No plumbing restamp.
- No spring, shockwave, or palette shared across the batch. Spines, scales, fringes, and ridges are each on the body that already had that surface.
- A packing matches how C is read. The lotus still stores raw normal/material fields. The monument still stores pre-ACES colour.
- Saved params unchanged.
- No new extraBuffer writer.
- Naga: 10/10 on these files before the catalog gate. Dead sliders: see NOTES.

§12.7:

- Briefs include the mechanism interrogation.
- No new §12.2 row, so none is shared. Prior Cauchy, Fresnel, Snell, Beer-Lambert, Henyey-Greenstein, Rayleigh, fold-count, and golden-angle uses were left on the files that already had them.
- Each idea consumes a quantity the file already had (tail frame, wake axis, the third sepal slot, the throat point, the carpel pit, the piping-leak mask, the tie-hole cell, the base height and Fog Density, the head capsule, the belly of the body SDF, the seam gap and the downward normal, the artery angle, the cell spin and Dispersion, the green interior segment, the Voronoi edge, the tick mask, the tibial capsule, the head ellipsoid, the scale field, the wing-box extent).
- No `fwidth` / `dpdx`. New `pow` bases are `max(..., 0.0)`. Colour goes through the file's existing ACES on the display write.
