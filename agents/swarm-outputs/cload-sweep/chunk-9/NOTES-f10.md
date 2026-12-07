# NOTES — chunk 9, fork f10 (all renders SwiftShader 256², JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1)

## refractive-bubbles
- First version also held the contact walls and Airy ring (τ 0.15): at the 10 fps step the thin walls left separate dashes. Now specular only, τ 0.12, gain 0.7.
- HEAD vs NEW: 60 fps step 9.3 % / 6.5 % px (>1/255 / >4/255), meanL 0.455→0.460; 10 fps step 6.3 % / 4.6 %.
- Read alone (NOFB vs normal): defaults 5.3 % / 3.5 % at 60 fps, 3.4 % / 1.8 % at 10 fps. Pointer sweep (0.3,0.4)→(0.7,0.6): 13.1 % / 8.1 % at 60 fps, 2.6 % / 1.3 % at 10 fps. No stepped copies (the dashes visible at 10 fps are HEAD's own contact walls).
- Caustic alone (frame 1, C zero): 3.9 % / 2.7 % px, meanL 0.456→0.458.
- Frame N vs N−1: NEW 10.3 % vs HEAD 7.2 % px (bubbles orbit every frame).
- Seeds (magenta, warm, own tag, foreign band): 0.0 % at frame 3. Zero-C frame 1 = HEAD + caustic only.
- T0=600 + loud audio + mouse down: nan 0, meanL 0.463 (HEAD 0.459).
- Timing (load ~25, noisy): 256² 1.18 (copy 1.05); 384² 1.02 (copy 0.98).
- Gates: precommit, naga-wasm, dead sliders, extraBuffer PASS; rg 1.

## gen-aetherial-chromatic-tesseract
- First version τ 0.25 / gain 0.45 left visible stepped spikes at the 10 fps step; now τ 0.15 / gain 0.4.
- HEAD vs NEW: 60 fps 18.1 % / 13.2 % px, meanL 0.216→0.227; 10 fps 25.5 % / 18.4 %, meanL 0.486→0.498.
- Read alone: 60 fps 17.3 % / 12.6 %; 10 fps 23.8 % / 16.9 % (soft fanned copies near the spikes remain at 10 fps — open call).
- Seam alone (frame 1): 1.0 % / 0.7 % px.
- Frame N vs N−1: 91.3 % vs HEAD 91.2 % (the folds rotate every frame).
- Seeds: 0.0 % at frame 3 for all four. Zero-C frame 1 = HEAD + seam.
- T0=600 + loud: nan 0, meanL 0.537 (HEAD 0.519).
- Timing (noisy): 256² 1.02 (copy 1.00); 384² 1.03 (copy 1.04).
- Gates: 4/4 PASS; rg 1.

## Open calls (not fixed)
- tesseract: soft stepped trace copies near the spikes at a 10 fps step; the edge trace raises meanL by ~0.01.
- refractive-bubbles: HEAD idea numbering repeats "Idea 2" (thin-film and Airy disc).
