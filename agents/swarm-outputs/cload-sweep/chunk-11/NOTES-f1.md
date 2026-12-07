# NOTES — chunk 11, fork f1 (wave-halftone, interactive-voronoi-web)
256², SRC=img, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. Diffs: px>1/255 (px>4/255).

## wave-halftone — band (-185,-184]
- C read, Idea 5 "wet-ink residue": `textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0)`. A.r = held dot coverage, real-time
  decay exp(-dt/0.2 s), valid only with tag in band and dt ≤ 0.5 s. Deficit (held − mask) × 0.35 × paper × cell colour, added
  after ACES on writeTexture only. Coverage state, not colour, in A.
- Idea 6 "ink squash rim": maskA·(1−maskA)·4 brightens each dot's edge by ≤ 12 %. Alone (NOFB vs HEAD): 1.1 % (0.8 %).
- A packing: (held coverage, 0, 0, −184 − 0.99·fract(t/8)). writeTexture ACES display RGB + HEAD alpha; depth unchanged.
- HEAD vs NEW @40f/4.0 s: 6.8 % (3.9 %), meanL 0.014 → 0.016.
- Read alone: 10 fps step 5.7 % (3.1 %); 60 fps step 12.6 % (9.4 %), meanL 0.014 → 0.020. Looks like a soft wet film behind
  shifting dots in the bright areas; no stepped copies.
- N vs N−1: HEAD 4.9 % (3.7 %), NEW 7.9 % (4.8 %) — HEAD's wave animates every frame; the film follows it.
- Zero-C frame 1: 1.0 % (0.8 %) = rim only, no fade-in. SEEDC magenta and own-band stale seed at f3: 0.0 %.
- T0=600 + audio 1,1,1 + mouse down: nan 0, meanL 0.014 → 0.015.
- Sliders min→max (px>4/255): 20.1 / 7.1 / 5.9 / 7.0 %, no NaN; dead-slider audit PASS.
- Timing (load ~22, noisy): 256 1.20 (ctl 1.00); 384 1.31 (ctl 1.15).
- Gates: precommit PASS, naga-wasm PASS, dead sliders PASS, extrabuffer PASS.
- Open calls (HEAD): the default picture is very dark in the harness (meanL 0.014: tiny dots at density 0.5, perspective from
  depth); Wave Speed (w) also drives the chromatic shift; `time*speedScale` phase jumps when the slider moves.

## interactive-voronoi-web — band (-186,-185]
- C read, Idea 5 "calcium-indicator afterglow": per-texel `textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0)`. A.r = held
  strand firing (web·pulse), real-time decay exp(-dt/0.25 s), same validity test. Deficit × 0.4 × (0.5 + glow·0.5) drawn in
  indicator green (0.25,1,0.55) after ACES, writeTexture only. The photo is never stored → nothing to smear.
- No second idea (HEAD already carries four; the C read is the one new idea).
- A packing: (held firing, 0, 0, −185 − 0.99·fract(t/8)). writeTexture ACES display RGB + HEAD alpha; depth unchanged.
- HEAD vs NEW @40f: 23.7 % (15.6 %), meanL 0.517 → 0.524 — all from the read (NOFB vs HEAD 0.0 %).
- Read alone: 10 fps 23.7 % (15.6 %); 60 fps 23.0 % (18.2 %). Pulses race the strands constantly, so the glow shows at defaults
  as a greener, slightly thicker trail behind each pulse; no stepped copies at 10 fps.
- N vs N−1: HEAD 36.0 % (31.1 %), NEW 42.8 % (33.9 %).
- Zero-C frame 1: 0.0 %. SEEDC magenta / own-band stale at f3: 0.0 %.
- T0=600 + loud: nan 0, meanL 0.575 → 0.582.
- Sliders min→max (px>4/255): 48.1 / 59.5 / 35.0 / 59.4 %, no NaN; dead-slider audit PASS.
- Timing (load ~22): 256 1.03 (ctl 0.92); 384 1.01 (ctl 0.97).
- Gates: 4/4 PASS.
- Open calls (HEAD): `time*pulseSpeed` phase jumps when Pulse Speed moves; header comments still describe an unbuilt
  "mouse attracts the web" idea.
