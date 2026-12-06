# COORDINATOR REVIEW — opus/batch-42 (densest ten missing the dataTextureC read)

All ten: PASS. Each now reads C (exact textureLoad) inside one named idea + 1–2 more native ideas. Saved params byte-exact
(JSON diffs = description sentence + `temporal` tag). Gates: precommit 10/10, naga-wasm 10/10, dead sliders PASS,
extraBuffer PASS, verify:shaders:fix 11/11, Vitest 238/238 files (rerun; first run had 10 load flakes while timing ran),
`npm run build` OK, search index rebuilt identical. SwiftShader only — no real-GPU visual QA.

Re-timed by coordinator (mr_ab, HEAD / HEAD-copy / NEW interleaved; bismuth 512²×14, rest 256²×8, box load ~25):
paired-median ratio vs HEAD — bismuth 1.08, ferrofluid 0.91, moth 1.01, manta 1.05, orchid 1.02, neural 0.97,
supernova 1.18, alien-flora 1.19, lotus 0.85, kimi 0.89. All under the 1.3x cap.

| file | C-read idea | other ideas | rescue | verdict |
|---|---|---|---|---|
| bismuth-lattice | melt heat-shimmer (C read through rising wobble) | seed pull-rod | — | PASS |
| auroral-ferrofluid | oxygen-red afterglow (per-channel lag) | pulsating aurora patches | — | PASS (max() keeps brighter dither sample: curtains slightly smoother/brighter) |
| nebula-moth | shed scale-dust afterglow | imbricated scale rows | — | PASS |
| manta-swarm | dinoflagellate wake glow | terminal mouth gape (too small to confirm at 256²) | rd.y negation flipped formation + pointer in Generative mode | PASS; coordinator checked the flip against feedback_generative_present_flips_y: mouse world +y = screen up only with rd.y = +uv.y |
| orchid-nexus | plasma afterglow tails | pollen-dust motes | — | PASS (coordinator render: motes + violet tails visible) |
| neural_swarm | calcium-indicator afterglow | astrocyte calcium waves | — | PASS |
| supernova-core | cooling afterglow behind shocks/beam | pulsar wind nebula torus + jet | spectrum-ray shimmer re-rolled per frame (strobe) | PASS |
| alien-flora | foxfire fading glow | falling spores | — | PASS (coordinator render with audio: spores clearly visible; afterglow weak) |
| lotus-singularity | uranium-glass phosphorescence (glow field in A.a) | photon-ring reflections | — | PASS |
| kimi-nebula | fossil recombination afterglow (per-channel lag) | ionization-front fingering | time×audio gas drift → bounded offset | PASS |

## Open calls for the user
1. Second in-shader gamma encode (`pow(1/2.2)` after ACES) in lotus, supernova, manta, ferrofluid — left, fixing darkens the look.
2. Inverted depth (1 = near) in orchid and moth — HEAD behaviour, left.
3. `time * slider` jumps: alien-flora Sway, manta Speed — fixing changes saved-slider behaviour.
4. Afterglows decay per frame, so their length scales with frame rate.
