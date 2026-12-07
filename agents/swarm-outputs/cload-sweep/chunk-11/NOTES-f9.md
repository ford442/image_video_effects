# NOTES — f9 (chunk 11). 256², defaults, mouse .5,.5,0, audio .3,.2,.1 unless noted; diffs px>1/255 (px>4/255).

## gen-symbiotic-neuro-lattice (0.5,1,1,2; gen) — band (-201,-200], tag -200.5
- C read: Idea 3 "synaptic afterglow", same-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds firing emission (fire² on
  hit), real-time decay exp(-dt/0.12 s), clock in A.g, valid only in band and dt ≤ 0.5 s. Only held − now drawn, synapse cyan
  ×0.35, after ACES, writeTexture only. First try (τ 0.15, gain 0.45) lifted meanL +0.017 at 60 fps → trimmed.
- Idea 4 "refractory undershoot": falling half of the wave (cos phase < 0, from map()) dims the node body ≤ 28 % toward cool.
  Alone (NOFB NEW vs HEAD): 40.7 % (19.0 %), meanAbs 0.0054, meanL 0.527→0.522 — broad but gentle.
- A packing: (held emission, clock, 0, -200.5). writeTexture alpha/depth unchanged.
- HEAD vs NEW @40: 56.2 % (31.8 %), meanL 0.527→0.528. Frame 1: 35.8 % (19.8 %) = refractory only (no fade-in).
- Read alone (NOFB): 10 fps 21.0 % (15.6 %), meanL +0.006; 60 fps 27.5 % (21.0 %), meanL +0.011. The camera flies (Speed 1),
  so fired nodes leave short cyan streaks along their own screen motion; plus a slower fade of each firing.
- N vs N-1: HEAD 92.0 % (84.4 %), NEW 96.3 % (87.7 %) — the scene moves every frame; no strobe.
- SEEDC magenta f3: 0.0 %. Own-band stale clock f3: 0.0 %. Own-band f1: 0.0 %.
- T0=600 + audio 1,1,1 + mouse down: nan 0, meanL 0.421 (HEAD) → 0.422.
- Sliders min→max: 97.5 / 83.6 / 99.2 / 98.8 % px; no NaN. Dead-slider audit PASS.
- Timing 256 (8×4, load ~20): paired median 1.04, control 0.98 (100-step ray march; one load is noise).
- Gates: precommit, naga-wasm, dead sliders, extrabuffer — pass.

## bayer-dither-interactive (0.1,0.5,0.5,0.5; img) — band (-202,-201], tag -201.5
- C read: Idea 3 "lens resolution settle", per-texel `textureLoad(dataTextureC, coord, 0)`. A.r holds the lens influence
  (state, never colour) = max(now, prev·exp(-dt/0.15 s)), snapped to 0 below 0.05; clock A.g; valid only in band and dt ≤ 0.5 s.
  The held influence drives pixelScale, error diffusion, CA, halo and alpha, so the chunky zone re-resolves in a short wake
  behind the pointer. Still pointer → bit-identical to HEAD.
- Tail cut: without the 0.05 snap, a ~1e-4 tail flipped HEAD's dot-mask cliff (see open call) and left lit blobs for ~2 s.
- A packing: (held influence, clock, 0, -201.5). writeTexture = HEAD's display RGBA; alpha follows effective influence.
- HEAD vs NEW at defaults: 0.0 %. Frame 1: 0.0 %. N vs N-1: HEAD 1.2 % (1.0 %) = NEW.
- Read alone, MPATH (0.2,0.3)→(0.8,0.7): 60 fps step 9.1 % (4.1 %), meanL 0.074→0.077; 10 fps slow drag 0.0 %;
  10 fps fast drag (10 frames / 1 s) 1.8 % (1.5 %). Weak at 10 fps: a 0.15 s τ is under one frame there.
- SEEDC magenta f3: 0.0 %. Own-band stale f3: 0.0 %. Own-band valid seed: 70 % f1 → 7.8 % f3 → 0.0 % f5 (decays by design).
- T0=600 + loud + pressed moving pointer: nan 0, meanL 0.117 = HEAD.
- Sliders min→max: 39.0 / 20.1 / 19.4 / 27.1 % px; no NaN. Dead-slider audit PASS.
- Timing (load ~11–16): 256 1.13 (ctl 0.97); 384 1.16 (ctl 1.12).
- Gates: 4/4.

## Open calls (HEAD, not fixed)
- bayer: at pixelScale = 1 (outside the lens) `phosphorPos = fract(gid/1) = 0` → dotMask 0, so HEAD's frame is BLACK outside
  the pointer zone (meanL 0.09 on the test image). Any influence > 0 flips it. Listed, not fixed.
- bayer: blue-noise term uses time → per-frame threshold shimmer (HEAD).
- neuro-lattice: `ro.z = -5 + time*Speed` (time*slider jump when Speed moves).
