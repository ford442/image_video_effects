# Notes — 2026-12-14 fireworks four

SwiftShader via `scripts/shader-minirender.mjs`. Not a real-GPU QA. No non-finite pixels. Comparisons below use the same size, frame count, and end time as HEAD.

## gen-fireworks-comet-trail

HEAD 96², 0.6, 0.65, 0.7, 0.3, 5 frames, tEnd 2 s: nan 0, meanL 0.072, stdL 0.126, frameMs 128. Green-white comet heads with long tails.

Edit: nan 0, meanL 0.076, stdL 0.131, frameMs 45. 7% of pixels moved. Still those comets. A yellow sodium streak sits between the ion tail and the dust, and the dust carries parallel striae.

Bass no longer scales the launch clock. Silence stays `time * 0.7`.

Slider ends, 64²: speed 33%, trail 13%, head brightness 32%. Color Shift at 0 and at 1 match, because `cometColor` uses `fract(t + shift)` and the slider is one full turn. The middle of the slider changes the hue.

## gen-fireworks-crossette

HEAD 96², 0.7, 0.4, 0.55, 0: nan 0, meanL 0.230, stdL 0.196, frameMs 421. A four-way crackle in green and gold.

Edit: nan 0, meanL 0.233, stdL 0.197, frameMs 157. 5% of pixels moved. Still the cross. A pink pistil sits at the heart, and each parent leaves a charcoal stem.

Slider ends, 64²: power 93%, split delay 88%, arm spread 85%, hue 79%.

## gen-fireworks-horse-tail

HEAD 96², 0.7, 0.4, 0.65, 0.5: nan 0, meanL 0.192, stdL 0.320, frameMs 1882. Golden waterfalls. The streamer loop dominates the frame time; the droop is one offset inside it, and the fuse sparks run only on the rise.

Edit: nan 0, meanL 0.193, stdL 0.320, frameMs 1731. 5% of pixels moved. Still the waterfalls. The tips droop, and the rocket sheds fuse sparks on the way up.

Fall Speed stays a gravity on the shell's own age. Slider ends, 64²: tail 24%, width 5%, gold 10%, fall 25%.

## gen-fireworks-kamuro-gold

HEAD 96², 0.7, 0.4, 0.6, 0.65: nan 0, meanL 0.250, stdL 0.135, frameMs 305. A hanging gold cloud.

Edit: nan 0, meanL 0.252, stdL 0.137, frameMs 398. 5% of pixels moved. Still that cloud, with a few longer threads under it and a sharper tumble flash on the flakes.

Slider ends, 64²: density 87%, fall 3%, hang 4%. Gold Mix at the two ends moved 0.4% of pixels at 64²: the mix only warms the existing gold by about 30%, on sparks a few pixels wide. The uniform is read. T0=600 frames in this sweep stayed finite.

Naga precommit passed on all four. Dead-slider audit: 0 new. The partial audit reports were restored.
