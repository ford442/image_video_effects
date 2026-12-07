# Coordinator review — cursor/batch-72 (2026-12-07)

SwiftShader proof only. Not real-GPU QA. This review predates the merge with main; the merged hybrid-sdf-plasma and astral-kaleidoscope-julia retain main's temporal state in A and need fresh visual QA.

| Shader | Card | Ideas in the WGSL | Params | Packing | Naga | Verdict |
|---|---|---|---|---|---|---|
| nebulous-dream | yes | Bok globules; proplyd tadpoles | unchanged | pre-ACES in A, ACES on write | pass | pass |
| fluid-grid-rgba-fluid | yes | glaze crazing; capillary bead | unchanged | raw sim; no ACES | pass | pass |
| spectrogram-displace-pass1 | yes | vowel formants; neighbour-bin skirt | unchanged | raw field; photo copy untone-mapped | pass | pass |
| hybrid-sdf-plasma | yes | hickeys; fountain streaks | unchanged | display RGBA, also in A; no ACES | pass | pass |
| alucinate | yes | activator core; conformal caustic | unchanged | raw field; fitted ACES on write | pass | pass |
| astral-kaleidoscope-julia | yes | catchlight; exterior dust | unchanged | raw colour in A; ACES on write | pass | pass |
| particle-disperse | yes | repose contact; pore voids | unchanged | raw (offset, vel); ACES on write | pass | pass |
| mouse-neural-dreamscape | yes | dendritic twigs; AHP tint | unchanged | raw (activation, memory) | pass | pass |
| ascii-decode | yes | parity pip; scan gap | unchanged | ACES display | pass | pass |
| cmyk-halftone-explosion | yes | yellow feed slur; tack picks | unchanged | ACES display | pass | pass |

No §12.2 row was added. Plasma on the second five is a bounded add (silence is zero), not a shared overlay. ACES was not stamped onto the fluid, the print, or pass 1.

Known slider limits, not new deaths: fluid viscosity / dye / decay on a still tank; spectrogram Freq Range and Magnification at the JSON endpoints; cmyk Angle Offset at 0 and 1; ascii Matrix Speed on a 64² frame (moves at 160²); neural Pulse Speed about 1% because the packet is a few pixels wide.

frameMs did not double on any file (80², 6 frames).
