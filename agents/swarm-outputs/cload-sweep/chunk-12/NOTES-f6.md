# NOTES — chunk 12, fork f6 (spec-blue-noise-stipple, plastic-bricks)
All at 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless noted. Diffs px >1/255 (>4/255).
HEAD determinism (two runs, still off-centre pointer 0.3,0.6): both 0.0 %. Neither file uses extraBuffer.

## spec-blue-noise-stipple — band (-215,-214], tag -214.5
- C read, Idea 5 "wet-ink bleed": per-texel `textureLoad(dataTextureC, gid, 0)`. A.r = held dot coverage =
  max(now, prev·exp(-dt/0.2 s)), valid only with the tag in band and 0 < dt ≤ 0.5 s (clock = time mod 8 in A.g). Only the
  deficit is drawn: mix toward the cell's ink colour (ACES display) × 0.35, after ACES, writeTexture only. Shows as faint wet
  crescents trailing each drifting dot and stains where a dot jumps at the blue-noise wrap. The inkDisplay tone map is gated to
  wet > 0.002.
- Idea 6 "coffee-ring rim" (wet-edge): rim band dotSize·0.7–0.95 darkens the primary dot ≤ 7 %.
  Alone (frame 1, zero C): 23.9 % (8.4 % >4/255), meanAbs 0.0031, meanL 0.553→0.550. First tune (18 %, band 0.55–0.92) was
  30.7 % >4/255 — trimmed.
- A packing: (held coverage, clock, 0, -214.5). writeTexture keeps HEAD's alpha; depth pass-through unchanged.
- HEAD vs NEW defaults: 26.5 % (10.6 %), meanAbs 0.0039, meanL 0.546→0.542.
- Read alone (NOFB): still 10 fps 2.6 % (2.1 %), 60 fps 3.1 % (1.9 %); moving pointer 10 fps 1.0 % (0.7 %), 60 fps 1.5 %
  (0.7 %); fast drag 10 fps 1.4 % (0.8 %). Modest but visible; no smear (C colour never reused).
- N vs N-1: HEAD 73.7 % (12.6 %), NEW 76.9 % (15.7 %) — dots drift every frame on HEAD.
- Seeds at frame 3 (magenta, warm, own-band 1,0.1,0,-214.5, neighbour band): all 0.0 %.
- T0=600, all params 1, audio 1,1,1, pressed moving pointer, ripple: nan 0, meanL 0.415 (HEAD) → 0.414.
- Sliders min→max px >1/255: 89.5 / 94.0 / 71.2 / 85.3 %, no NaN. Dead-slider audit pass.
- Timing (paired median, 12 rounds, load ~18): 1.17 at 256 (ctl 0.98), 1.17 at 384 (ctl 0.99). Earlier load-31 runs gave
  1.29–1.50 with dirty controls (1.15–1.17).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer: pass.

## plastic-bricks — band (-216,-215], tag -215.5
- C read, Idea 5 "re-assembly lag": per-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held deconstruct =
  max(now, prev·exp(-dt/0.3 s)), same validity. The held value replaces HEAD's `deconstruct` (darkening + depth), and the
  re-seating part (held − now)·0.3 widens the seam (mortar) so loosened bricks show gaps that close as they click back in.
  State only, never colour. Still pointer = HEAD exactly.
- Idea 6 "stud cast shadow" (soft-shadow): disc offset by −lightDir·studSize·0.55 behind each stud, body only, ≤ 12 % darker.
  It is the whole default diff: 7.9 % (5.9 %), meanAbs 0.0022, meanL 0.476→0.473.
- A packing: (held deconstruct, clock, 0, -215.5). writeTexture colour/alpha and depth semantics unchanged.
- Read alone (NOFB): still 0.0 %; slow drag (0.18/s) 10 fps 0.6 % (0.0 %); 60 fps 17.8 % (7.0 %), meanL 0.474→0.470;
  fast drag (0.72/s) at 10 fps 12.1 % (4.3 %). Seam gaps follow the path (brick-shaped, no smear). First version (darkening
  only) was 0 % at 10 fps — HEAD's push is broad and soft — hence the seam gap.
- N vs N-1: HEAD 90.7 % (75.2 %), NEW identical (HEAD re-hashes brick tints every whole second).
- Frame 1 vs HEAD: shadow only. Seeds (magenta, warm, own-band, neighbour band) at frame 3: 0.0 %.
- T0=600 loud, pressed moving pointer, ripple: nan 0, meanL 0.573 → 0.569.
- Sliders min→max px >1/255: 99.7 / 64.0 / 0.0 / 26.5 %, no NaN. Relief is 0.0 % on HEAD too (feeds only depth/alpha).
- Timing (8 rounds, load 19–31, noisy): 1.07 (ctl 1.01) and 1.32 (ctl 1.11) at 256; 1.21 (ctl 1.05) and 1.25 (ctl 1.09) at 384.
- Gates: pass 4/4.

## Open calls (HEAD, not fixed)
- plastic-bricks: `assemblyWave`/`assemblyMask` are computed but unused (JSON promises "Bass drives assembly animation");
  Relief changes no RGB; `huePulse` re-hashes every brick's tint at each whole second (hard colour switch); uv lacks the
  half-texel offset.
- spec-blue-noise-stipple: dots are stretched by aspect (cell grid in uv); the read is modest (~2 % px at defaults).
