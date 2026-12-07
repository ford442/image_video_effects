# NOTES — fork f3 (chunk 2)

Harness: agents/mr_render.mjs (+ private agents/mr_render_c2f3.mjs: RIPPLES absolute start, DSHIFT moving depth),
mr_ab_sweep.mjs, mr_cdiff.py. HEAD copies in <S>/headsrc/. 256², params at defaults unless stated.

## tensor-flow-sculpting (image, SRC=img, defaults 0.4,0.6,0.3,0)
- C read: **viscoplastic creep** — A now stores the warp field (warp.xy, |warp|, validity 1); C.xy is last frame's
  warp. Only the part of the old dent larger than the new target is held (k=0.9, gated by self-consistency
  w==1 && |xy|==z && |xy|<0.25) so a zero/foreign C is ignored; loading follows instantly. Field-space, not colour.
- Idea 4: **craze whitening** — 6-texel-baseline Hessian tensor (5 depth taps); pale dashed micro-cracks stacked
  along the tensile eigenvector where lam_pos is large; Strain Scale opens them.
- NEW vs HEAD (20f, 1.5 s): 1.8 % px >4/255, meanL 0.478 vs 0.481, NaN 0. Crazes visible around depth rings.
- Read alone (NOFB): ~0 % on a still photo with still depth (by design: constant target → no creep);
  0.4 % with strain 1/flow 1/bass 1; 2.7 % with depth moving 1 px/frame (DSHIFT; dents trail moving relief).
  Verdict: **weak on stills, visible on video** — honest.
- Zero-C f1/f2 meanL 0.470 (HEAD 0.467) — no fade. SEEDC 1,0,1,1 / 0.01,0,0.01,1 / neg-a: all 0.470 (ignored).
  T0=600 loud audio + drag: NaN 0, meanL 0.492. N vs N-1 @60fps: 0.0 % >1/255.
- Sliders min→max %px>1/255: s0 18.0, s1 26.2, s2 0.0 (HEAD 0.1 — Flow Speed only changes noise speed, pre-existing
  near-dead over 0.5 s; not touched), s3 1.6.
- Timing (paired-median NEW/HEAD, copy in brackets): 256² 1.43 (0.96); 384² 1.33 (1.23), 1.30 (1.36), 1.22 (0.96).
  Noisy; ~1.2–1.3x real, from the 5 craze taps. Borderline vs ≤1.3x — coordinator may drop cRU if needed.
- Minor: a white speck at the dark disc cone centre (craze on the degenerate tensor). uv = gid/res (no +0.5) is HEAD.

## spec-quaternion-julia (generative, defaults 0.4,0.3,0.5,0.5)
- C read: **chronophotographic slice echo** — A = raw HDR colour (pre-ACES), A.a = −4 − hit-ness (marker band
  [−5,−4]). On a miss pixel whose C is in-band, the last cut lingers: max(col, C.rgb·0.94), hit-ness ·0.94, cut <0.05.
  Display-space ACES only on writeTexture; never feeds HDR back raised.
- Idea 8: **fourth-dimension contour lines** — DE of the next cut (w0+0.06) at the hit point, iso-lines at 1/500.
- NEW vs HEAD (20f, 1.5 s): 0.5 % px >4/255. N vs N-1 @60fps 1.7 % >1/255 (dither) / 0.4 % >4/255.
- Read alone: at 60 fps ~13–16 px (≈0.02 %) per frame — the body is ~2 % of the frame and its rim moves sub-pixel.
  At 0.5 s steps with Morph 1: 0.5 %. Tried once to strengthen (decay 0.86→0.94); still **weak** at defaults.
- Marker hardened: first version used A.a = −hit, a foreign C with a=−1 painted a grey frame for ~0.8 s. Now only
  [−5,−4] counts: SEEDC 0.5,0.5,0.5,−1 → meanL 0.017 (= clean); −4.5 → echo (proves the read path); 1,0,1,1 ignored.
- Zero-C f1/f2 meanL 0.017 = HEAD. T0=600 loud + drag: NaN 0. Sliders s0 43.5, s1 8.3, s2 17.9, s3 1.4 %.
- Timing paired-median NEW/HEAD 1.01 (copy 1.17) at 256².

## Gates (both files)
precommit pass 2/2 · naga-wasm 2 valid · dead sliders 0 · extrabuffer PASS · rg -c textureLoad(dataTextureC = 1 / 1.
JSON: one description sentence + "temporal" each; params byte-exact.
Open calls (not fixed): tensor Flow Speed near-dead over short spans (HEAD); julia time*slider jumps (HEAD).
