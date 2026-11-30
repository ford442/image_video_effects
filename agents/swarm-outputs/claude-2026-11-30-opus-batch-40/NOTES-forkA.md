# NOTES — fork A (opus/batch-40)

## fabric-zipper
- Idea 7 swinging pull tab: steel bevelled plate + slot hanging from the post hole, pendulum phase = fixed-rate sin(t*2.3)(+small 3.7 Hz term); bass (plasmaBuffer[0].x, clamped) only scales amplitude 0.07→0.42 rad. Own contact shadow; alpha METAL_ALPHA under it. Alone moves 0.3 % px (small object, clearly visible at slider).
- Idea 8 backlit weave: image transmitted through twill grooves, (1−tw.x)·(0.10+0.22·nearTape)·(1+0.6·mid). Alone moves 34.5 % px.
- Audio: bass→tab swing, mid→transmission. No §12.2 rows. No rescues (HEAD checklist clean).
- A packing unchanged: display RGBA, C not read. Diff vs HEAD 34.8 % px; meanL 0.237→0.253 (silence). t=601 + full audio: no NaN.
- Timing (12 cycles, noisy shared box): new paired-median 1.63, HEAD-copy control 1.14; min ratio 1.14 vs control 1.22 → within noise, coordinator may re-time.

## poincare-tile
- Idea 5 true {p,q} net: fold w by sector rotation + inversion in edge circle (D=cos(π/q)/k, R=sin(π/p)/k), ≤10 iters, ink width divided by accumulated |dz'/dz| (constant on screen); only for hyperbolic {p,q}; bass widens/brightens. Alone 4.4 % px. (algorithmist complex/Möbius row.)
- Idea 6 reflection-count two-colouring: fold parity → warm/cool tint ×edgeDarken, mid lifts 0.7→1.0. Alone ~95 % px (whole-disk tint, subtle per pixel).
- No rescues. Disk rim not visible at default curvature on square canvas (HEAD behaviour, not a defect).
- A packing: ACES display RGBA unchanged. Diff vs HEAD 95.2 % px; meanL 0.444→0.446.
- Timing: paired-median 1.12 vs HEAD-copy control 1.05 (min 1.39 vs 1.27) → ~1.07–1.1×.
- Non-hyperbolic {p,q} (e.g. {3,3},{4,4} at low Symmetry) show no net/tint — by design.

Gates: precommit 2/2, naga 2/2, dead sliders PASS ×2, audit:extrabuffer PASS. JSON: description appended, `audio-reactive` added; params untouched (json.dump rewrote é escapes as literal UTF-8 in poincare description).
