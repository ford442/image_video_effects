# NOTES — chunk 12, fork f10 (entropy-grid, spectral-mesh)
SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1, 256² unless noted. Diffs: px >1/255 (>4/255).
Moving pointer: MPATH [[0.25,0.35],[0.75,0.65]], 40 frames, tEnd 0.66 (60 fps step) or 4.0 (10 fps step).

## entropy-grid — band (-223,-222], A.a = −222 − 0.99·fract(t/8)
- C read, Idea 3 "entropy relaxation wake": same-texel `textureLoad(dataTextureC, coordC, 0)`. A.r holds the disorder
  (pointer influence) as STATE; held = max(now, prev·exp(−dt/τ_cell)), valid only in band with dt ≤ 0.5 s. It replaces
  `influence` in the warp, cell lock, cracks and alpha → still-scrambled cells trail a moving pointer, then re-order.
- Idea 4 "staggered re-crystallisation": τ_cell = mix(0.12, 0.40, hash(cell)); a cell snaps back once held < 0.04, so cells pop
  back in random order. It lives inside the same wake (not separable at defaults).
- Rescues: none (two identical HEAD runs 0.0 %, no extraBuffer).
- HEAD vs NEW still pointer: 0.0 %; frame 1 0.0 %. N vs N−1: 3.8 % (>4) on both HEAD and NEW (HEAD time animation).
- Read alone (NOFB) moving: 60 fps 23.0 % (14.7 %), meanL 0.492→0.492; 10 fps slow drag 0.9 % (0.2 %); 10 fps fast drag
  (0.1→0.9 over 2 s) 11.1 % (6.2 %). Still pointer: 0 %.
- Seeds f3 (magenta, warm, own band with stale clock): 0.0 %. T0=600 loud + pressed moving pointer: nan 0, meanL 0.518 = HEAD.
- Sliders min→max (px >1/255): 13.0 / 19.3 / 93.9 / 91.2 %, no NaN.
- Timing paired median (box load 33–41, noisy): 1.13 @256 (ctl 1.08), 1.12 @384 (ctl 1.06).
- Gates: precommit, naga-wasm (naga binary skipped), dead sliders, extrabuffer — 4/4.
- Open calls: read is pointer-motion only (weak at 10 fps on slow drags); `t*0.1`-driven warp unchanged.

## spectral-mesh — band (-224,-223], A.a = −223 − 0.99·fract(t/8)
- C read, Idea 5 "wire phosphor persistence": same-texel textureLoad. A.r holds the clean wire emission (`line`), held =
  max(line, prev·exp(−dt/0.12 s)), validity by band + dt ≤ 0.5 s. Only (held − line)·0.25 is added in the wire's spectral colour
  after ACES, on writeTexture only. First tune (τ 0.15, gain 0.3) gave a pink wash over the dense 256² mesh on drags
  (meanL +0.010) → trimmed.
- Idea 6 "strain-tuned grating redshift": waveParam += pull·displacement·0.12 (relative hue slide inside the pull zone).
  Alone (HEAD vs NOFB): 5.4 % (3.2 %), meanL 0.505→0.506.
- Rescues: none (two identical HEAD runs 0.0 %, no extraBuffer).
- A packing: (held line, triLine, pull, tag+clock). A.a no longer mirrors alpha (nothing read A). writeTexture alpha/depth = HEAD.
- HEAD vs NEW at defaults: 11.1 % (6.9 %), meanL 0.505→0.507.
- Read alone still pointer (wires wobble inside the pull zone): 7.0 % (4.2 %) @10 fps; 13.9 % (10.0 %) @384² 60 fps.
  Moving: 60 fps 32.1 % (23.3 %), meanL 0.505→0.512; 10 fps 8.2 % (4.9 %).
- N vs N−1: HEAD 30.2 % (19.9 %), NEW 30.8 % (20.8 %). Frame 1 vs HEAD: 0.2 % (0.1 %) — no fade-in.
- Seeds f3 (magenta, warm, own band stale): 0.0 %. T0=600 loud + pressed moving pointer: nan 0, meanL 0.527 (HEAD 0.526).
- Sliders min→max: 87.7 / 30.8 / 88.0 / 0.0 % — Color Shift 0↔1 is identical on HEAD too (fract period); 0→0.5 moves 47 %.
  Dead-slider audit passes.
- Timing (load ~40, noisy): 1.22 @256 (ctl 1.03), 1.17 @384 (ctl 1.00).
- Gates 4/4.
- Open calls: Color Shift endpoints coincide (HEAD); `time*(0.8+audio.x*2)` wobble phase jumps with audio level (HEAD).
