# cursor/reupgrade-cellular-automata — SwiftShader notes

Proof is SwiftShader via `scripts/shader-minirender.mjs`. It is not a real-GPU check. Frames span `(T0, T0 + tEnd]`, so the first frame is not t = 0. Pixel move is the left panel, channel-sum abs diff > 12. Silence, pointer parked at 0.5, 0.5.

| Shader | Setup | HEAD meanL | Edit meanL | Pixels moved |
|---|---|---|---|---|
| gen-conway-game-of-life | 80², 16 frames, tEnd 2 | 0.580 | 0.392 | 91% |
| gen-cellular-automata-tapestry | 64², 20 frames, tEnd 2 | 0.000 | 0.270 | 51% |
| gen-multi-scale-evolutionary-cellular-gardens | 64², 8 frames, tEnd 2 | 0.058 | 0.055 | 3.1% |
| gen-crystal-lattice-growth | 96², 4 frames, tEnd 2 | 0.042 | 0.039 | 3.8% |

nan 0. Naga precommit 4/4. Dead-slider audit on the four stems: 0 new. Definitions valid. Slider ids, names, defaults, and ranges were not changed.

## What the frames show

- Conway HEAD was a full-bleed stripe field. The pointer spring lived in `extraBuffer`, which this renderer keeps and the app clears, so a leftover velocity was seeding the grid. The spring is gone. Seed Density now sprinkles the opening soup while `u.config.x <= 0.2` (the first proof frame). The edit is a coarse Life grid: blocks and clusters, orthogonal bonds on shared edges, bezels still in place.
- Tapestry HEAD was black. The seed was `frame < 5` with `frame = time * 60`, and the first proof frame is already at t = 0.1. Empty history now seeds A = 1 and a sparse B. The edit is Gray-Scott spots with bright rims. Mordant grains sit on the hot reaction. The mitotic furrow darkens the gap between nuclei.
- Gardens stay the three-species field. Allelopathy (coral in the near disc or the far ring cuts lichen) moved 3.1% of pixels in eight frames. Litter returns substrate when a local population drops. Nothing was painted on top of the pigment encoding.
- Crystal stays the three-arm dendrite. Outermost tips carry a wider growth cap, and each segment has a dark notch at mid-length. Those marks are a few percent of the frame because the arms are thin.

## Clocks and sliders

- Conway rule morph no longer multiplies absolute time. Default speed 0.2 keeps `config.x * 2.2 * 0.2 * 0.12`. Min and max both kill this soup (HighLife / late morph), so those two frames match. Default 0.2 versus 0.6 moves 36%. Seed Density 0 and 1 also both end empty (no soup, or an overcrowded soup that dies at once). 0 versus 0.35 moves 32%. Grid scale moves 36%. Trail decay default 0.5 stays at 0.92; 0 versus 1 moves 29% after the ends were pulled apart. The oscillator strobe was about 5.6 Hz and is now `sin(config.x * 3.2)`.
- Tapestry feed and kill are PDE rates, not clocks. Diffusion A 22%, diffusion B 44%, feed 22%, kill 20%.
- Gardens mutation no longer scales absolute time. Default slider 0.5 keeps `t * 0.01 * 1.2`, shared by encode and decode. Mutation 14%, competition 1.1%, fertility 20%, diversity 2.5%.
- Crystal growth scales length, not time. Symmetry 18%, growth 11%, thickness 14%. Hue 0 and 1 match (one full turn of `fract(slider + t * 0.04)`). Hue 0.25 versus 0.75 moves 9%.

## T0 = 600

4 frames, JSON defaults, silence. All finite.

- Conway meanL 0.028. The opening soup is skipped because time is already past 0.2, and this renderer does not replay the run from t = 0, so the late frame is nearly empty. In the app the soup is dealt at the start and then evolves.
- Tapestry meanL 0.028, stdL 0.156. Empty history still seeds.
- Gardens meanL 0.052, stdL 0.103.
- Crystal meanL 0.038, stdL 0.075.

Real-GPU visual QA and thumbnail refresh were not done.
