# NOTES — fork B
## nebulous-dream (Upgraded + 2026-12-06)
Ideas 5 Strömgren HII spheres (bass: radius ≤+25 %, emission ≤+60 %), 6 reflection-nebula blue scatter (dust × star proximity), treble deepens star twinkle amplitude (no phase term). Domain-native, no §12.2 row.
Graph: A = linear pre-ACES colour + alpha history (unchanged); C exact same-texel load; ACES display only. New light enters blendedColor before feedback.
Per-idea pixels (384², 20f): idea5 9.6 %, idea6 13.3 %; total vs HEAD 20.7 %, meanL 0.467→0.479. Audio (1,0,1) vs silence 26.4 %. t=600 OK, nan 0.
Timing mr_ab 384/20: min 1.43, p25 1.20, paired-median 1.30 (borderline, after 3x3→2x2 trim) — coordinator re-time.
JSON: description appended, features += audio-reactive.
## gen-neural-fractal-hdr (Upgraded + 2026-12-06)
Ideas 4 forward-pass wavefront through Lyapunov levels (phase time-only; bass scales brightness 0.35→1.25), 5 output-layer residual activity (warm tint + firing-rate banding).
Graph: A = raw HDR + exposure (unchanged); C never read; ACES display only; bloom neighbours unchanged (bass=0, full=false).
Per-idea pixels (384², 4f): idea4 17.2 %, idea5 7.0 %; total 24.1 %, meanL 0.528→0.531. Bass 1 vs 0: 18.8 %. nan 0.
Timing mr_ab 128/6: min 0.92, paired-median 1.27 (noisy; added work is O(1) in the base eval only).
Dropped: period-2 basins (dead, 0 %).
Gates: precommit 2/2, naga-wasm 2/2, dead sliders PASS, extrabuffer PASS.
