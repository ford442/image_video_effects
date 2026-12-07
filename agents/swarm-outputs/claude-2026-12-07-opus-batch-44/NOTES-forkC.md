# NOTES fork C (opus/batch-44)
## gen-crystalline-nebula-weaver-forge
A packing: ACES display RGBA (unchanged), C = last frame's A (display). No chain.
- Idea 9 cooling-ember afterglow (C read, §12.9 I per-channel lag): hot display texels of last frame (luma 0.35..0.7 gate) held via max() with decay (0.9,0.78,0.6) — cools through red. Gain<1, zero-C no-op, static frame unchanged.
- Idea 10 forge sparks: per-sector (40, ~half live) radial spark streaks thrown from the core through background space, white-gold→red, × core pulse, bass gain.
meanL 0.278→0.282 (default, 40f, t=6). frameMs 1394→1455 (single run, ~1.04x). Gates: precommit, naga-wasm, dead sliders, extrabuffer pass.
Open call: depth = 1 - t/MAX (near = 1), inverted vs app 0=near convention (HEAD fact, unchanged).
## gen-photonic-crystal-brain
A packing: ACES display RGBA (post applyGenerativePrimaryControls, clamped). C = last frame's A.
- Idea 9 calcium afterglow (C read, §12.9 I): last frame's bright cyan texels (max(g,b) gate, b>r) held via max() decaying red-first (0.55,0.8,0.88): travelling packets leave short cyan comets.
- Idea 10 neuromodulator tide: fog colour washes to faint dopamine amber in a slow wave along world z (camera flies through it), bass-swelled.
meanL 0.101→0.119. Timing single-run noisy (1832→1209 ms), no regression. Gates pass.
Open calls: depth near=1 (HEAD); ro.z grows with time unbounded (lattice is repeated, HEAD behaviour).
Unverified: no per-idea ablation %, no t=600 or 2-frame render, no mr_ab rounds (box time).
