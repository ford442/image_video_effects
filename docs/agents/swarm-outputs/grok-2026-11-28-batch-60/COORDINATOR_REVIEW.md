# Coordinator review — cursor/batch-60 (grok, 2026-11-28)

Cards in `BRIEFS.md` were written before the WGSL. Each numbered idea has a `// ── Idea` comment in the file named in the card.

| Shader | Verdict | Ideas in the diff | Kept | Packing | Overlay |
|---|---|---|---|---|---|
| gen-prismatic-cyber-auroral-manta-swarm | pass | cephalic lobes in `sdf_manta` + skin mask; gill rakers on `gills` | disc, wave, arches, wake, roll, dapple | ACES display RGBA | none |
| gen-cybernetic-plasma-orchid-nexus | pass | callus keels on `lc.y`; meniscus at `LIP_START` | petals, lip, pollinia, freckles | ACES display RGBA | none |
| gen-ethereal-cyber-aurora-mantis-shrine | pass | dew on mat 3; `auroraSky` hem × mist | curtains, chrome, heartbeat | ACES display RGBA | none |
| gen-sentient-quantum-chrono-leviathan-moth | pass | shingle rows in `wingLocal`; proboscis tube | lamellae, membrane, Marey ghosts | ACES display RGBA | none |
| gen-sentient-aether-plasma-nebula-moth | pass | `g_rami` on the antenna cone; span bead × `veinMask` | eyespots, cilia, wake | ACES display RGBA | none |
| gen-alien-flora-ecosystem | pass | margin beads × `capWet`; spokes × `resourceLevel` | drying front, toxin ring | pre-ACES in A, ACES on write | none |
| gen-kimi-nebula | pass | blue `facing * (1-ionized)`; bow at `1.45*Rs` | Stromgren, dust, Airy stars | ACES display RGBA | none |
| gen-stellar-plasma-ouroboros | pass | circuli in hex `q`; Alfvén on `tail` | bolus, glass, corona | ACES display RGBA | none |
| chromatic-phase-inversion | pass | `textureLoad` of C into phase; warm mix by mean phase | solar fold, Mackie, depth front | A is phase, now read | none |
| gen-photonic-crystal-brain | pass | `g_refr` darkens the trail; band-edge boost on Bragg | lattice, myelin, opal grains | ACES display RGBA | none |

## §9 / §12.7 checklist

- [x] Idea Card exists and was written before the diff
- [x] Mechanism interrogation is in `BRIEFS.md`
- [x] Each numbered idea is pointable from a `// ── Idea` comment
- [x] KEEP VERBATIM holds (same SDFs, materials, param roles)
- [x] Diff is the idea itself, not a header / ACES / spring boilerplate pass
- [x] No spring, ripple stamp, or IQ palette shared across the batch
- [x] No §12.2 row was added. Rows already on a file (Beer–Lambert, Fresnel, HG, Rayleigh/blackbody, Airy) were not copied onto a second file
- [x] Each idea consumes a quantity the file already had (local frame, lip coords, mist, wing span, vein mask, cap wetness, dust facing, Stromgren radius, hex frame, tail mask, stored phase, Bragg wavelength)
- [x] A packing matches how C is read. Only chromatic-phase-inversion reads C, and it reads the phase it writes
- [x] Saved `params` unchanged
- [x] Springs / ripples not added
- [x] Naga + extraBuffer on these files (precommit 10/10, `verify:shaders:fix` 11/11). Dead sliders 0 new. Build succeeded.
- [x] No `fwidth` / `dpdx`. New `pow` bases are `0.5 + 0.5 * sin/cos` or `max(..., 0)`. The photonic packet no longer uses `pow` of a signed distance

Real-GPU visual QA is external. The Cloud VM has no hardware GPU.
