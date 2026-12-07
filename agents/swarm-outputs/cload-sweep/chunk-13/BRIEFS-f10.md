# BRIEFS — chunk 13, fork f10 (radiating-displacement, rgb-ripple-waves)

## Frame graph (both)
- Single pass, no chain: `grep` finds each id only in its own JSON; not in multipassRegistry; no nextShader into/out.
- HEAD writes A = writeTexture colour = ACES display RGBA; nothing reads A/C. Alpha: radiating = src.a·0.45 + |disp|·16 + 0.2
  on coloured pixels; rgb-ripple = Beer-Lambert luminance alpha + crest. Depth: radiating = depth at the G-channel displaced uv;
  rgb-ripple = pass-through. No extraBuffer use. HEAD is deterministic (two renders, still and moving pointer: 0.0 %).

## radiating-displacement — band (-243,-242], tag -242.5
Idea Card (§2): **viscous ring-down** (C-read).
- Subject: a radial displacement wave from the cursor travelling outward over strong colours. A real liquid surface does not
  snap flat between crests: each displaced spot relaxes. A holds the cursor-wave displacement VECTOR per texel (state, not
  colour) with a real-time decay exp(-dt/0.25 s) (clamped ±0.05 uv); where the decayed held vector is longer than the live one it
  replaces it, so each crest trails a short relaxing tail and a moving cursor leaves a ringing wake.
- Read: same-texel `textureLoad(dataTextureC, pixel, 0)`, only on non-neutral pixels (the wave is masked there anyway);
  validity = A.a in band, 0 < dt ≤ 0.5 s (clock in A.b). Geometry only: the live photo is re-sampled, C colour never used.
- §12.1: native (water surface relaxation), not a generic blend; bounded (held ≤ decayed prev, clamped); zero-C = HEAD exactly.
- Formula admission: domain-native relaxation (no SATURATED family; not `ripple-front` overlay, not `spring`).
- Other idea: **bow push of a moving source** — texel (0,0) of A holds the previous pointer uv; pointer velocity from C(0,0)
  pushes pixels radially out of a small Gaussian round the cursor (× saturation gate). Added because HEAD (and ring-down
  alone) is inert on the stock pastel photo: wave-mask peak ≤0.36 px and 85–90% of pixels below the neutral gate.

## rgb-ripple-waves — band (-244,-243], tag -243.5
Idea Card (§2): **dispersive source lag** (C-read).
- Subject: three channel waves with deep-water speeds c ∝ √λ (HEAD Idea 1). When the source moves, each channel's ring centre
  catches up at its own group speed: red (fastest) re-centres first, blue last, so a moving cursor fans the rings apart in
  colour and they re-converge once it stops. τ_R/G/B ∝ (550/λ)² → 0.057 / 0.08 / 0.12 s.
- State: texel (0,0) = (R.xy, G.xy), every other texel = (B.xy, clock, tag). Every thread reads C(0,0) and C(1,0) and
  integrates the same exact first-order step, so the result is uniform and deterministic. Geometry only.
- Validity: C(1,0).a in band and 0 < dt ≤ 0.5 s, else snap to the cursor (zero-C frame = HEAD).
- Formula admission: domain-native (wave group speed), not `dispersion-water` re-use of its formula (HEAD's √λ ratio reused).
- Other idea: none planned (cost: HEAD is cheap; keep to two single-texel loads).
