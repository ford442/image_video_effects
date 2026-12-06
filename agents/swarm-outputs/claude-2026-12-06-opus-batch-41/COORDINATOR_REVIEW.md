# COORDINATOR_REVIEW — opus/batch-41 (missing plasmaBuffer audio ten)

User asked that each multipass graph be checked before any write changed. Every fork wrote the frame graph (A packing,
C reads, state texels, chains) in its BRIEFS before editing. No file is in a nextShader chain / JSON multipass; no A
packing or C read changed. Saved params byte-exact (checked). Gates: precommit, naga-wasm, dead sliders, extrabuffer
all green; test:ci 238/238 files (first run had 17 UI timeouts under load, clean rerun); build OK. SwiftShader only.

| id | audio | new ideas | rescues / notes |
|---|---|---|---|
| mouse-electromagnetic-aurora | bass/treble | oxygen-red crown; e/m dispersion fringes | atan2 hue seam → sin. Open: crown only while cursor moves, faint |
| block-distort-em | bass/mid | luma-charged blocks; lifted-block drop shadow | same seam rescue. HEAD speckle left |
| nebulous-dream | bass/treble | Strömgren HII spheres; reflection-nebula blue | timing ~1.2–1.4x (at cap, re-time) |
| gen-neural-fractal-hdr | bass | forward-pass wavefront; unsettled output neurons | modest at default exposure |
| fluid-grid-rgba-fluid | bass/mid/treble | tank standing modes; pressure-bulge shading; dye buoyancy | RESCUE pressure solver was dead (p≡0); grid lines <1px. Open: both change look |
| spec-temporal-path-tracer | bass/treble | hero-wavelength dispersion; Fresnel–Schlick grazing; bass sky | more pre-convergence chroma grain |
| hybrid-sdf-plasma | bass/mid | press slur; mechanical ghosting | ACES deliberately NO (display-referred print) |
| ink-dispersion-guided | bass/treble | coffee-ring wet dots; capillary wick | reversed smoothstep rescue. ACES NO. Open: posterize never reaches white; wick weak (5.5%) |
| selective-color | bass/treble | hand-tint wash; split-toned mono stock | 64.6% px vs HEAD |
| blueprint-reveal-guided | bass | construction circle; cyanotype wash mottle | small dash seam at atan2 ±π |

Follow-up: blueprint dash seam fixed (whole dashes per turn). nebulous-dream trimmed (star offsets from one hash); re-timed 512/14 x4 vs HEAD: paired-median 1.11-1.30 (HEAD-copy control 0.99-1.05) - at the cap.
