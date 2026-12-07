# NOTES — chunk 13, fork f1 (warp_drive, volumetric-god-rays)
SwiftShader 256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1 unless stated. Diffs: px >1/255 (>4/255).

## warp_drive (band (-225,-224], tag -224 − 0.99·fract(t/8)) — params 0.45,0.3,0.45,0.5
- C read, Idea 3 "aurora packet afterglow": same-texel `textureLoad(dataTextureC, pixel, 0)`. A.r = held packet emission
  (state, 0..1), held = max(now, prev·exp(−dt/0.06 s)), valid only in band with 0 < dt ≤ 0.5 s. Deficit × 0.15 in the
  packet's oil-slick hue × vignette, added after ACES, writeTexture only. First tune (τ 0.1, gain 0.22) washed 72 % px
  (meanL +0.024) at the 60 fps step and doubled the ring at 10 fps → trimmed.
- Other idea: none (C-read idea only). No rescue: no extraBuffer; two identical runs 0.0 %.
- A packing: (held packet, warpFactor·0.1, dopplerMag, tag+clock). A.g/A.b diagnostics kept; A.r (dist) and A.a (alpha copy)
  were read by nothing. writeTexture alpha and depth unchanged. The JSON's "Diagnostic A packing preserved." is now partly
  stale (open call; JSON diff limited to one sentence + temporal).
- vs HEAD @40f/4.0s: 11.3 % (4.6 %), meanL 0.533→0.534 — all the read (NOFB = HEAD exactly).
- Read alone (NOFB vs FB): 60 fps step 62.4 % (35.8 %), meanAbs 0.0099, meanL +0.010 — soft fringe inside each outward ring;
  10 fps step 11.3 % (4.6 %), faint inner echo of each ring (≈ 0.19× strength).
- Frame N vs N-1: HEAD 33.8 % (18.5 %), NEW 40.9 % (21.0 %) — packets travel; no strobe.
- Zero-C: frame 1 = HEAD (0.0 %); frame 2 4.6 % (the read starting). SEEDC magenta / grey / own-band stale / other band: 0.0 % at f3.
- T0=600, audio 1,1,1, mouse down: no NaN, meanL 0.560 → 0.561.
- Sliders min→max (>4/255): 100 / 89.8 / 91.5 / 68.7 %, no NaN.
- Timing (load ~7–14): 1.12 @256 (ctl 0.98), 1.01 @384 (ctl 0.96).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.

## volumetric-god-rays (band (-226,-225], tag -225 − 0.99·fract(t/8)) — params 1,0.95,0.4,0.6
- Idea 5 "drifting dust motes": one mote per occupied cell (35 %) of a 40-row aspect-correct grid, wandering in its cell with
  time; lit only by the local shaft (scattered luma × exposure, normalised ×40 because the shaft is ~0.01–0.03 at defaults),
  flashing briefly (pow(…,40) spike) as a flake tumbles through the mirror angle. Added in HDR (× 0.6) before ACES.
  Alone (NOFB vs HEAD): ≈ 3 % px >4/255, meanL +0.001. HEAD has no time term at all (static at defaults); the motes are
  new motion by design.
- C read, Idea 6 "mote glint afterglow": same-texel `textureLoad(dataTextureC, coords, 0)`; A.r = held glint (state),
  τ 0.3 s, same validity test; deficit × 0.7 in warm white after ACES, writeTexture only.
  First version (sinusoidal twinkle, τ 0.15 s) showed 0.0 %: the glint changed more slowly than τ, so the hold never led
  (chunk-12 lesson) → sharp flash spikes + τ 0.3 s.
- No rescue: no extraBuffer; two identical runs 0.0 %.
- A packing: (held glint, 0, 0, tag+clock); HEAD's A was an ACES display copy read by nothing. writeTexture alpha/depth unchanged.
- vs HEAD @40f: 6.2 % (3.1 %), meanL 0.472 → 0.473.
- Read alone: 60 fps step 3.3 % (1.9 %); 10 fps step 1.2 % (0.4 %). Modest by area — motes are sparse 2–3 px points — but
  each flash visibly fades instead of cutting off.
- Frame N vs N-1: HEAD 0.0 %, NEW 2.7 % (0.8 %) — the motes drift and flash; nothing else moves.
- Zero-C: frames 1/2 differ from HEAD only by the motes (2.2 / 2.4 % >4/255). SEEDC magenta / grey / own-band stale /
  other band: 0.0 % at f3.
- T0=600, audio 1,1,1, mouse down: no NaN, meanL 0.539 → 0.541.
- Sliders min→max (>4/255): 33.2 / 60.2 / 68.9 / 100 % (Decay swept 0.8→1, its range), no NaN.
- Timing (load ~7–14): 1.07 @256 (ctl 0.93), 1.00 @384 (ctl 0.98). The 48-step march dominates.
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass. rg count 1.

## Open calls
- warp_drive JSON says "Diagnostic A packing preserved."; A.r/A.a now hold the afterglow state and tag (g/b diagnostics kept).
- warp_drive: the 10 fps step shows a faint inner echo ring (≈ 0.19× strength) — the HEAD packets themselves jump 0.06 uv per
  step there.
- volumetric-god-rays: the read is modest by area (sparse motes); HEAD's shaft is very faint at defaults (scattered luma
  ~0.01–0.03, meanA 0.023).
