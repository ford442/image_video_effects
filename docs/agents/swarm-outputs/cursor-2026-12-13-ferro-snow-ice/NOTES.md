# Notes — 2026-12-13 ferrofluid, neon snow, ice lattice

SwiftShader via `scripts/shader-minirender.mjs`. Not a real-GPU QA. No non-finite pixels, including T0=600.

## gen-magnetic-ferrofluid

HEAD 112², defaults 0.5, 0.3, 1, 0.2: nan 0, meanL 0.095, stdL 0.121, frameMs 38. Two dark metal spheres, magenta rim, softbox glints.

Edit: nan 0, meanL 0.107, stdL 0.138, frameMs 67. 14% of pixels moved. Still those spheres. Stress shades the surface with the field, and a neck rings each spike.

Oscillation Speed default 1 still advances as `u.config.x`. The extraBuffer pointer spring is gone. Slider ends, 96²: spikes 17%, density 32%, speed 1.2% (a phase of a small oscillation), iridescence 3% (the rim only). T0=600 with audio stayed finite.

## gen-neon-snowfall

HEAD 128², 0.5, 0.42, 0.56, 0.33: nan 0, meanL 0.116, stdL 0.157, frameMs 27. Neon dots on black, a drift at the bottom.

Edit: nan 0, meanL 0.126, stdL 0.167, frameMs 31. 15% of pixels moved. Still that snowfall, with a horizontal lamp the flakes flare through.

Fall Speed default 0.42 still uses `mix(0.08, 2.0, 0.42)`. Treble no longer scales the twinkle clock. The bass envelope in extraBuffer is gone. Slider ends, 96²: density 67%, fall 63%, chroma 52%, streak 13%. T0=600 finite.

## gen-ice-crystal-lattice

HEAD 128², 0.55, 0.6, 0.45, 0.7: nan 0, meanL 0.734, stdL 0.092, frameMs 11. A blue hexagonal frost web.

Edit: nan 0, meanL 0.744, stdL 0.084, frameMs 9. 22% of pixels moved. Still that web. Plates hold a cavity and a spiral.

Growth Speed default 0.45 still fronts at `mix(0.08, 0.55, 0.45)`. Slider ends, 96²: density 96%, branching 74%, growth 87%, glow 100%. T0=600 finite.

Naga precommit passed on all three. Dead-slider audit: 0 new. The partial audit reports were restored.
