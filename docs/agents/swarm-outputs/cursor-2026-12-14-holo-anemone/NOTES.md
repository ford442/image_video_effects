# cursor/reupgrade-holo-anemone — SwiftShader notes

Proof is SwiftShader via `scripts/shader-minirender.mjs`. It is not a real-GPU check. Minirender PNGs are linear (the present blit’s gamma is not applied). Same frame count on both sides. Pixel move is the left panel, channel-sum abs diff > 12.

JSON defaults, pointer 0.5,0.5,0, silence. Data core and bismuth and anemone at 64², 4 frames, tEnd 2. Membrane at 96², 4 frames, tEnd 2.

| Shader | HEAD meanL | Edit meanL | Pixels moved |
|---|---|---|---|
| gen-holographic-data-core | 0.606 (std 0.017) | 0.572 (std 0.083) | 27% |
| gen-holographic-membrane | 0.272 | 0.303 | 99% |
| gen-holographic-bismuth-core-reactor | 0.038 | 0.112 | 34% |
| gen-ethereal-anemone-bloom | 0.424 | 0.316 | 100% |

nan 0 on every frame. Naga precommit 4/4. Dead-slider audit on the four stems: 0 new. Definitions valid. Slider ids, names, defaults, and ranges were not changed.

## What the frames show

- Data core HEAD is a flat tan plate (the camera sits inside a cell, so the march collapses and the flight smears world hits). The parity lamps and address ticks are pinned to the screen lattice, next to the moiré, so they survive that smear: green and magenta dashes on the same plate. stdL rose from 0.017 to 0.083.
- Membrane stays a soap film. A bright contact ring sits on the pointer, and the lower edge breaks into drainage streaks. The finite-difference normal now shares `waveClock` with the height, which moves most of the sheet even at silence.
- Bismuth keeps the four hanging rods. The hopper itself is not what the 64² march hits, so the fuel pellets and xenon spots are drawn at the ray’s closest point to the vessel: a gold bead cluster with dark quench holes between the rods.
- Anemone is still the tentacle field. Gold-brown zooxanthellae sit on the bodies. The oral disc is the pale ring and dark mouth on the sand. Removing the extra `pow(rgb, 0.4545)` after ACES drops the linear PNG (meanL 0.424 → 0.316) because this viewer does not apply the present blit. The app should look closer to the old PNG, not darker.

## Clocks

Defaults match the historical rates. Audio and speed sliders are phase.

- Data core: travel 2 keeps cam_z = time\*4, glitch band time\*13, packet phase time\*0.51, packet clock time\*8. Pulse 1 keeps the cell clock at time\*5 and Bragg at time\*2. `projectionFlicker` was `sin(time*377)` and is now `sin(time*2.4)`.
- Membrane: silence rests where `env_smooth` mixes toward zero. The wave, the vibration, and iridescence 0.5 keep those resting rates. `env_smooth` is not extraBuffer state.
- Bismuth: speed 0.5 is rate 1.3 via `reactorClock`. The primary-control sine is a different rate, 2.625, rescued on its own.
- Anemone: silence keeps sway at time\*1.5 and time\*1.2, drift at fullTime\*0.4, look at fullTime\*0.1, hue at fullTime\*0.4, peristalsis at t\*1.5.

## Sliders (min vs max, 64², 3 frames, tEnd 1.5)

All move, except bismuth Mouse Influence while the pointer is parked at the center (0%). With the pointer at 0.2,0.75 and held, Mouse Influence 0 vs 1 moves 39%. That slider scales the tilt, which is zero at the center.

- Data core: density 100%, travel 16%, pulse 100%, glitch 73%.
- Membrane: thickness 94%, frequency 97%, amplitude 100%, iridescence 92%.
- Bismuth: intensity 54%, speed 27%, scale 81%.
- Anemone: current 61%, tentacle density 100%, glow 68%, murk 48%.

## T0=600

3 frames, JSON defaults, silence. All finite, none blank.

- Data core meanL 0.470, stdL 0.078
- Membrane meanL 0.450, stdL 0.232
- Bismuth meanL 0.127, stdL 0.201
- Anemone meanL 0.306, stdL 0.260

Real-GPU visual QA and thumbnail refresh were not done.
