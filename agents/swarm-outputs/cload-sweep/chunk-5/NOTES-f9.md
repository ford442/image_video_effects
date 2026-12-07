# NOTES f9 — chunk 5: quantum-fractal, luma-topography

All renders 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. Pixel % = px > 4/255.

## quantum-fractal (band (-81,-80])
- **Idea 5 — decoherence wake of the nodal lines (THE READ).** Same-texel `textureLoad(dataTextureC, pixel, 0)`. Held nodal opposition N = max(oppose, N_prev·exp(−dt/0.2 s)), dt from a frame clock (time mod 8) in A.b; valid only for tag in (−81,−80] and dt ≤ 0.5 s. Only the deficit (smoothstep(0.03, 0.35, N_held − N_now), × 0.4 + 0.6·Entanglement) is drawn, as a violet darkening in display space after ACES, writeTexture only.
  - First version (held N scaled by Entanglement, threshold 0.08–0.6, τ 0.12 s) was weak: 0.1 % px at both steps. Holding the raw opposition and lowering the threshold fixed it.
- **Idea 6 — eigenstate shells.** Thin bright iso-lines at fract(probability·3) edges, + treble. No fetch.
- **A packing:** A = (display.r, display.g, clock, −80 − 0.99·N_held). writeTexture = ACES display + wake; alpha unchanged; depth unchanged. Nothing else reads A.
- **Measurements:**
  - HEAD vs NEW @40: 16.9 % px, meanL 0.637 → 0.638. Idea 6 alone (NOFB vs HEAD): 9.1 %.
  - Read isolated (NOFB): 1.0 % at 60 fps (tEnd 0.66), 8.6 % at 10 fps (tEnd 4.0); one soft wake per swept line, no stepped copies (panel checked). meanL 0.643 → 0.638.
  - Frame N vs N−1: 99.5 % (HEAD 99.3 %: the fractal colour-cycles every frame).
  - Frame 1 vs HEAD: 7.4 % (the shells). Seeds (magenta, warm, own-tag with a stale clock) at f3 vs no seed: 0.0 %.
  - T0=600, audio 1,1,1, mouse down: NaN 0, meanL 0.582 → 0.594.
  - Sliders 0→1: 99.7–99.9 % each, NaN 0. Dead sliders PASS.
- **Timing (paired median, HEAD-copy control):** 256² 1.13 (0.90), 384² 1.24 (0.90). Box load ~30 on 4 cores; coordinator should re-time.

## luma-topography (band (-82,-81])
- **Idea 6 — thermal inertia of sun-warmed slopes (THE READ).** Same-texel `textureLoad`. Held lit energy E = max(E_now, E_prev·exp(−dt/0.6 s)), E_now = mean of lamp + click-flash diffuse; dt from the clock in A.y; valid for tag in (−82,−81] and dt ≤ 0.5 s. The deficit smoothstep(0.06, 0.5, E_held − E_now) adds a dull red-orange glow after ACES, writeTexture only.
  - First version (threshold 0.02–0.35, brighter colour) left a broad orange wash after a fast pointer fling (30 % px, meanL +0.037); tightened to a comet-like trail along the lamp path.
- **Idea 7 — Lehmann hachures.** Short strokes along the fall line in 6-px cells, darker where steeper (smoothstep(0.002, 0.014, |grad|)) × Relief Height. Gradient = central difference of the four neighbour taps the valley shade already fetches (a 3-tap cell-centre version was dropped for cost).
- **A packing:** A = state (E_held, clock, 0, −81.5). writeTexture = ACES display + heat glow; alpha and depth unchanged. Nothing else reads A.
- **Measurements:**
  - HEAD vs NEW @40 (still pointer): 11.8 % px, meanL 0.202 → 0.196 — all hachures; the read alone is 0.0 % on a still frame.
  - Read isolated, pointer fling MPATH (0.2,0.3)→(0.8,0.7): 19.3 % px at 60 fps over 0.66 s; same speed at 10 fps (7 frames, 0.7 s): equal to 60 fps within 0.4 % (real-time). Slow drift (0.4→0.6 over 0.66 s): 5.6 % at 60 fps; over 4 s at 10 fps: 0 %.
  - Frame N vs N−1 (still): 0.0 %, as HEAD.
  - Frame 1: equals frame 40 vs HEAD (hachures only). Seeds (magenta, warm, own-tag stale clock) at f3 vs no seed: 0.0 %.
  - T0=600, audio 1,1,1, mouse down: NaN 0, meanL 0.226 → 0.220.
  - Sliders 0→1: 78.6 / 79.0 / 99.1 / 99.0 %, NaN 0. Dead sliders PASS.
- **Timing: UNRELIABLE.** Paired median at 384² over four 12–20-round runs: 1.20, 1.50, 1.74, 1.77 with HEAD-copy controls 0.95–1.43 (load average ~30 on 4 cores). Variants: no hachures 0.94–1.20, no read 0.93–1.00. HEAD is very cheap (~8 ms frame), so one extra fetch weighs a lot. **Coordinator: please re-time on a quiet box. If over 1.3x, drop the hachures first (pure arithmetic, but they appear to cost), then the glow branch.**

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders PASS (both), extrabuffer PASS. reports/* rewritten by the gates — left for the coordinator.

## Open calls (not fixed)
- luma-topography: the spring-light block still writes extraBuffer[133..138], which the engine zeroes every frame (inert; the header REPAIR note says it was removed).
- quantum-fractal: the eigenstate shells alias to dotted lines at 256² where the probability field is steep.
- Both: HEAD's in-shader ACES then present gamma (batch-42 double-gamma call), untouched.
