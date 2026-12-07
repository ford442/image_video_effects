# NOTES — chunk 9, fork f3 (cyber-grid-pulse, neon-edge-diffusion)

Harness: SwiftShader, 256², `SRC=img`, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. "read alone" =
NEW vs the same NEW with `NOFB=1` (C stays zero). Scratch: `/tmp/claude-0/s/348013241724/scratchpad/c9f3/`.

## cyber-grid-pulse (band (-149,-148], tag -148.5) — `textureLoad(dataTextureC` ×1
- **Idea 5, captured-cell phosphor release (C read):** per-texel `textureLoad(dataTextureC, global_id.xy, 0)`. A holds
  state: (held capture coverage, clock = time mod 8 s, 0, -148.5). Held = prev·exp(−dt/0.12 s), valid only for the tag
  band and 0 < dt ≤ 0.5 s; A.r = max(capture, held). Only the deficit (held − capture) is drawn, after ACES, as an
  additive cyan fill at the cell's quantised level. Released cells form a fading phosphor ring behind the pulse front.
  - First version (τ 0.3 s, gain ×2) flooded the frame: every cell is captured once per pulse period, so the release
    covered most of the grid (meanAbs 0.09, meanL +0.09). τ 0.12 s and a lower gain fixed it.
- **Idea 6, HUD lock-on corner brackets:** L-shaped brackets just inside each captured block's corners (width ≥ ~0.75 px),
  scaled by max(capture, release). Alone: 20.0 % / 13.8 % px (>1/255 / >4/255) at 256², 15.2 % / 10.3 % at 384²,
  meanL +0.010.
- **Rescues:** none. HEAD is deterministic (two runs 0.0 %); its extraBuffer spring was already rescued in an earlier batch.
  HEAD's header said "A packing: ACES display RGBA" but stored pre-ACES fc; nothing read it. A is now state.
- **Read alone:** 60 fps step (40 fr, tEnd 0.66) 35.2 % / 22.8 % px, meanAbs 0.016, meanL 0.590→0.606;
  10 fps step 45.1 % / 31.6 % px, meanAbs 0.018 (faint released blocks, no hard shards).
- **HEAD vs NEW:** 60 fps 38.7 % / 26.3 % px, meanL 0.585→0.606; 10 fps 49.2 % / 35.7 % px, meanL 0.587→0.610.
  A gentle flat lift of ~0.02 meanL (release + brackets) — the release is genuinely global (the crest sweeps every cell).
- **Frame N vs N−1:** NEW 98.0 % vs HEAD 97.1 % (HEAD animates every frame).
- **Zero-C:** frame 1 vs HEAD 9.4 % px — brackets only (no history yet), no fade-in.
- **Seeds (NEW frame 3, seeded vs not):** magenta, cyan in-gamut, own tag + stale clock (3.0), own tag + fresh clock (0.1),
  neighbour band (−147.5): all 0.0 %.
- **T0=600 + loud (1,1,1), mouse down:** no NaN, meanL 0.661 (HEAD 0.620); 120 frames at a 60 fps step: meanL 0.654. Bounded
  (held ≤ 1, additive ≤ 1).
- **Sliders (min→max, NEW):** 74.7 / 78.3 / 29.7 / 64.4 % px. Dead-slider gate PASS.
- **Timing (paired median NEW/HEAD, copy control):** quiet box (load ~2–3): 256² 1.23 (1.00), 384² 1.15 (1.02).
  An earlier run at load 21: 1.06 (0.90) / 1.36 (1.16) — noisy, superseded.
- **Open calls:** `pulseSpeed` multiplies time and includes bass, so the pulse phase jumps when the slider is dragged or
  bass changes (time*slider). The scanline term also scales raw time.

## neon-edge-diffusion (band (-150,-149], tag -149.5) — `textureLoad(dataTextureC` ×1
- **Idea 6, cursor-excited gas persistence (C read):** per-texel `textureLoad(dataTextureC, pixel, 0)`. A holds state:
  (held edge excitation, clock, 0, -149.5); excitation = boosted edge + ripple luma. Held decays exp(−dt/0.35 s), same
  validity test; only the deficit is drawn after ACES as a pink-red tail (aces of a 4.0/1.1/2.2 ramp × 0.75), additive.
  A still pointer on a still photo: deficit exactly 0 (read alone 0.0 %), so nothing smears.
- **Idea 7, overdriven white-hot core:** where the undilated edge is strongest (smoothstep 0.12–0.32) a neutral term is added
  before ACES. Alone (= HEAD vs NEW at defaults): 1.2 % / 1.2 % px, meanAbs 0.0006, meanL 0.268→0.269. Small but visible on
  the strongest contours (the synthetic source's circle rims).
- **Rescues:** none. Deterministic HEAD.
- **Read alone, pointer moving (MPATH 0.2,0.3 → 0.8,0.7):** 60 fps step (40 fr / 0.66 s) 8.2 % / 6.9 % px, meanL 0.269→0.274,
  a soft pink comet behind the hotspot; 10 fps step at a similar pointer speed (10 fr / 1.0 s) 4.6 % / 4.0 %. The same path
  stretched over 4 s (0.15 uv/s) shows 0 %: a slow pointer leaves no tail (decay outruns the hotspot's slow fall-off) — the
  tail is speed-driven, which is the subject (a struck tube de-ionising after a fast sweep).
- **Frame N vs N−1:** 0.0 % (HEAD static too).
- **Zero-C:** frame 1 = HEAD + white core only (1.2 %).
- **Seeds:** magenta, warm pink, own tag + fresh clock, own tag + stale clock, neighbour band: all 0.0 % at frame 3.
- **T0=600 + loud, mouse down:** no NaN, meanL 0.340 (HEAD 0.340).
- **Sliders:** 96.0 / 8.9 / 0.0 / 96.0 % px. Ripple Strength (p3) is inert without click ripples, as on HEAD. Dead-slider
  gate PASS.
- **Timing:** quiet box: 256² 1.01 (control 0.97), 384² 1.07 (control 1.01).
- **Not exercised:** the ripple-driven tail (stock `RIPPLES` holds a constant age, so the excitation never falls).
- **Open calls:** read is pointer-only at defaults; Ripple Strength inert without clicks; HEAD's uv lacks the half-texel offset.

## Gates (both)
precommit ✅ (naga skipped, bindgroup compatible), naga-wasm 1/1 valid each, dead sliders AUDIT PASS, extraBuffer AUDIT PASS.
JSON: cyber-grid-pulse had no description → added one sentence + "temporal"; neon-edge-diffusion one appended sentence +
"temporal". Params byte-exact.
