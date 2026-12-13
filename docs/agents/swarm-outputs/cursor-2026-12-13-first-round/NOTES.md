# Notes — 2026-12-13 first-round four

SwiftShader via `scripts/shader-minirender.mjs`. Not a real-GPU QA. No non-finite pixels on any frame below, including T0=600.

## gen-orb (`gen_orb.wgsl`)

HEAD 64², defaults 0.45, 0.5, 0.4, 0.7: nan 0, meanL 0.036, stdL 0.052, frameMs 568. A particle butterfly on black.

Edit: nan 0, meanL 0.043, stdL 0.068, frameMs ~390–500 (the stream loop dominates; the whiskers are 24 RK4 steps outside it). 7.6% of pixels moved. Still the butterfly. Whiskers leave the eyes; a dim roll sits under each wing.

Mids no longer scale the camera rate. Silence is `time * 0.15`.

Slider ends, 64²: sigma 17%, rho 22%, beta 23%, trail 10%. T0=600 with audio 0.3/0.2/0.1 stayed finite (meanL 0.056).

## gen-grid (`gen_grid.wgsl`)

HEAD 128²: nan 0, meanL 0.058, stdL 0.093, frameMs 29. A dark warped lattice.

Edit: nan 0, meanL 0.066, stdL 0.102, frameMs 60. 16% of pixels moved. Nodes are brighter (solder beads) and the lines have a short echo.

`cellBin` was reading `plasmaBuffer[1..8]` (always zero). It now uses bass/mids/treble, and that energy is a phase on the moiré spin. A stores pre-ACES; writeTexture is tone-mapped.

Slider ends, 96²: warp 74%, density 60%, thickness 74%. Palette Shift 0 and 1 match, because the palette is `fract(t + shift)` and the shift range is one full turn. The middle of the slider is a different hue. T0=600 finite (meanL 0.063).

## gen-voronoi-crystal

HEAD 128², 0.5, 0.5, 0.3, 0.7: nan 0, meanL 0.607, stdL 0.172, frameMs 11. Green faceted grains.

Edit: nan 0, meanL 0.644, stdL 0.155, frameMs 33. 65% of pixels moved. Still that mosaic, with square steps inside the grains and a bubble in each.

The definition had the four controls only under `x-meta` and no `params`, so the UI had no sliders. `params` now matches those documented defaults and mappings. The extraBuffer pointer spring is gone. Growth speed and the dislocation glide no longer scale absolute time. Default growth is still `time * 0.85`.

Slider ends, 96²: growth 82%, count 99%, irregularity 93%, glow 33%. T0=600 finite (meanL 0.654).

## gen-julia-set-classic

HEAD 128², C −0.745 + 0.113i, zoom 1.2, 96 iterations: nan 0, meanL 0.518, stdL 0.171, frameMs 24. The usual green-and-purple Julia.

Edit: nan 0, meanL 0.521, stdL 0.175, frameMs 33. 4.5% of pixels moved. Equipotential hairlines outside the set, and beads on the orbit of z = 0. A stays raw HDR.

Slider ends, 96²: C real 100%, zoom 100%, iterations 76%. C imaginary at −1.5 and at 1.5 are both a blown exterior (meanL 1, stdL 0), so those two endpoints match each other. The default frame is not that exterior. T0=600 finite (meanL 0.518).

Naga precommit passed on all four. Dead-slider audit on the four stems: 0 new. The partial audit rewrote the dead-slider reports; they were restored.
