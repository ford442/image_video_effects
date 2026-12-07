# NOTES fork C (renders 384x216, 40 frames / 0.66 s, mouse parked -1,-1, audio 0 unless stated)
## gen-chromodynamic-glass-labyrinth
- Idea 9 gluon afterglow (C read, 12.9 I chroma-preserving decay, display space after ACES): alone moves 13.4% px (edges of moving saturated features / flux pulses). Idea 10 baryon Y-junctions: alone 9.0% px (soft white corner glints).
- HEAD->NEW 21.9% px, meanL 0.203->0.213. Frame-1 (zero C) meanL 0.216 = 40-frame 0.216. t=600 + audio 1,1,1: no NaN, meanL 0.062->0.075 (HEAD is equally dark there).
- A packing unchanged (ACES display, alpha = transmission coverage). Timing noisy box: min ratio 1.09/0.80/1.30/1.31 (paired median 0.91-1.33); added work = 1 textureLoad + ~25 ALU.
## gen-symbiotic-bismuth-crystal-dragon-core
- Idea 10 cooling ichor (C read, 12.9 I per-channel lag 0.93/0.84/0.62, warm gate): alone 2.0% px at zero audio (fades after bolus peaks). Idea 11 temper colours: alone 83% px (radial oxide-phase shift, strongest near the artery).
- HEAD->NEW 86% px, meanL 0.351->0.379. Frame-1 meanL 0.355 vs 0.365 at 40 frames. t=600 loud: no NaN, meanL 0.42.
- Timing: ratio min 1.18/1.17/1.00 vs HEAD-copy control 1.08.
- Open calls (not touched): depth writes 1 - t/20 (near = 1, opposite of app 0 = near); HEAD has confetti speckle on crystal faces (floor() stair domain), unchanged.
Gates: precommit 2/2, naga 2/2, dead sliders 0, extrabuffer PASS.
