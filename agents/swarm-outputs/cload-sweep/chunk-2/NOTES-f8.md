# NOTES — fork f8 (chunk 2): gen-phyllotaxis-galaxy-spiral, crystal-refraction

## gen-phyllotaxis-galaxy-spiral (generative)
- C read (THE READ) — Idea 9 supernova decline tail: one clamped `textureLoad(dataTextureC, pcoord, 0)` at the texel rotated back
  by one frame of disk spin (co-rotating), display space (A is ACES display), held = prev.rgb × (0.992, 0.984, 0.955)
  (per-channel lag §12.9 I: the tail reddens as it fades), `shown = max(display, mix(display, held, hot))`, hot = luma gate
  0.12–0.3, only inside the galaxy (feathered 1.3–1.9 diskR).
- Foreign-C safety: A.a = writeTexture alpha + 2 (C.a ≥ 1.5 = our own history). Without it a magenta/white C latched
  (22–28 % px @3 frames, 8–19 % @30). With it: magenta, white, warm 0.9,0.6,0.3, and a negative-tagged C (other sweep
  shaders' −x−1e-4 convention) all 0.0 % from frame 1. Only a forged a ≥ 1.5 seed is accepted (decays like a real tail).
  writeTexture alpha unchanged.
- Other idea — Idea 10 stellar bar (own pattern speed 0.03×spin, bass/density-wave lit).
- Numbers (256², 60 fps step): read alone (NOFB) 1.0 % px >1/255 over 120 fr; frame1 HEAD vs NEW 1.0 % (bar);
  HEAD vs NEW 40 fr t4 7.1 %, meanL 0.043→0.053; N vs N-1 0.2 % >4/255; T0=600 loud no NaN, meanL 0.058→0.059;
  params 0000 0.5 %, 1111 9.7 %. Timing paired-median 1.00 (256 & 384), copy control 1.00–1.02.
- Open calls (not fixed): decline-tail decay is per frame (frame-rate dependent, like HEAD's light-echo); depth near=1 is
  HEAD's convention.

## crystal-refraction (image input, SRC=img)
- C read (THE READ) — Idea 9 scintillation: `textureLoad(dataTextureC, global_id.xy, 0)` (same texel, in range), only at
  20 % glint sites on the crown. Motion mask |ΔL|/(L+L'+0.05), C.a validity step; A.rgb = glint-free ACES display colour so
  glints never feed themselves. Read alone with a moving stone 1.2 % px >4/255; still stone 0 %.
- Foreign C: magenta/white/near-white seeds → one-frame glint flash at frame 1 (≈5 % px), 0.0 % by frame 3. Never latches.
- Other idea — Idea 10 pinpoint inclusions (7 golden-angle, precomputed) + feather, inside the stone, travel with the facet
  displacement, dimmed by Crystal Thickness.
- Numbers: frame1 / 40 fr HEAD vs NEW 0.5 %, T0=600 loud no NaN (meanL 0.433 both), params 0000 0.4 %, 1111 0.6 %.
  Timing paired-median 1.28 (256) / 1.24 (384) after trimming (first cut was 1.35–1.43: loop trig and an unconditional C
  load). Box load avg ~27 → noisy.
- Open calls (not fixed): none new.

Gates (both): wgsl_precommit_gate 2/2 pass, verify-naga-wasm pass, audit_dead_sliders PASS, audit:extrabuffer PASS.
JSON: one sentence appended + "temporal"; params byte-exact. reports/* rewritten by gates left as-is.
