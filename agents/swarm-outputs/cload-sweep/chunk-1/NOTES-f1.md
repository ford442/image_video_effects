# NOTES — fork f1 (opus/cload-sweep-1)

## gen-aethereal-ferrofluid-chrono-core
Kept verbatim: all 10 header ideas, march, clock/hand/droplet timing, params roles, A packing (ACES display RGBA, a = coverage/halo).
In the diff:
- Idea 11 strike-ember trail (THE READ): exact textureLoad(dataTextureC, clamp(coord)). Warm history (r−b ≥ 0.1, r ≥ g ≥ b), only
  near this hour's droplet flight segment (view-ray ↔ segment distance < 0.45), keeps its luma ×0.9/frame and is shown as ember
  amber (reddening as it cools) only where brighter than this frame; alpha raised to the ember. Display space, never fed to HDR.
  Static pixels are a fixed point (0.9× own luma < own luma). Visible as an amber streak behind the bead (verified with a test
  camera pull-back: the square 256² harness crops the bead at hours 0/6; in a 16:9 app frame it is on screen).
- Idea 12 magnetic remanence: second hand-lobe toward the hour the hand just left, exp(−3·age) from the snap, continuous across the
  hour boundary (checked 3.98/4.00/4.02 s: step-to-step change ≈ HEAD's own motion). Stateless, one dot/pow in map().
Renders (192/256², defaults 0.5,0.6,0.5,0.8): HEAD meanL 0.268 → 0.268; remanence alone 16.8 % px (t=4); ember ~0.1–0.2 % px
(localized streak, 60 fps step). Frame N vs N−1 consistent; 1-frame zero C = HEAD + remanence only; SEEDC amber 4 frames: 1 % px
(flight line only) vs 58 % before the flight-line gate. T0=600 + audio 1,1,1: meanL 0.293 (HEAD 0.288), no NaN, no runaway.
Timing 192²×8×3 interleaved: paired-median 0.98 (HEAD-copy control 1.03).
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS. JSON: description + `temporal`; params untouched.
Open call (pre-existing, not changed): ember/remanence decay per frame or per clock hour — the ember length is frame-rate dependent.

## fabric-zipper
Kept verbatim: all 8 header ideas, opening geometry, params roles, alpha recipe, depth pass-through.
In the diff:
- Idea 9 shutter drag on the moving hardware (THE READ): exact textureLoad(dataTextureC, clamp(coord)); where C.a marks metal
  (0.98) and this pixel is not metal, within the slider+tab reach, disp = mix(disp, C.rgb, 0.45) for one frame (ghost carries the
  pixel's own alpha → never re-triggers). Display space. Visible when the slider is dragged (MPATH) or the tab swings hard.
- Idea 10 frayed weft whiskers: hashed loose weft ends (per pick, length ∝ opening) poking out of each lip into the gap.
Renders (SRC=img, 256²): static defaults meanL 0.259 → 0.259, 0.3 % px (whiskers 0.3 %, drag 0 % with a still pointer);
dragged MPATH 0.42,0.3→0.58,0.7: drag ghost on the slider/tab edges. SEEDC magenta: frame 1 4.7 % px (reach only), frame 2 0.2 %
(gone). T0=600 + audio 1,1,1 meanL 0.270 = HEAD. No NaN. Timing 256²×10×6: paired-median 1.18 (control 0.97).
Gates: precommit 1/1, naga-wasm 1/1, dead sliders PASS, extraBuffer PASS. JSON: description + `temporal`; params untouched.
Weak spot (honest): with a still pointer and default bass the tab moves < 1 px/frame, so Idea 9 is mainly an on-drag effect.
