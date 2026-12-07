# NOTES — fork f2, chunk 10 (chromatic-shockwave, chroma-lens)

All renders 256², SRC=img. "read-alone" = NEW vs NEW with NOFB=1 (C zeroed), i.e. what the C read alone adds.

## chromatic-shockwave — band (-167,-166], tag -166.5
- C read (Idea 3, post-shock heated wake): `textureLoad(dataTextureC, clamp(coord, 0, res-1), 0)`. State space (held
  compression in A.r, clock in A.g); drawn after ACES on writeTexture only, deficit × 0.28, warm tint; τ 0.18 s real time.
- Idea 4, knife-edge schlieren: analytic radial slope of the same sine stack (cos terms in the existing loop, no taps) × x of
  the radial direction; ±(3 % + 10 % × aberration) pre-ACES.
- A packing: was ACES display RGBA (never read) → r = held compression, g = clock/8, b = 0, a = -166.5.
- HEAD vs NEW (defaults, 10 fps): 63.8 % px > 1/255, 28.2 % > 4/255, meanL 0.367→0.376. Read-alone: 41.3 % / 29.1 % (60 fps),
  39.6 % / 26.3 % (10 fps), meanAbs ≈ 0.01. This is a ring-wide wake, NOT a full-frame flat lift: it sits on the inner flank of
  every moving crest (the rings cover the frame). Speed = 0 (static rings) → no deficit.
- N vs N-1: tracks the rings (HEAD itself moves 92 % px a frame; NEW 96 %). No smear, no strobe.
- zero-C / SEEDC=1,0,1,1: 0.0 % at frames 1–3. An in-band seed (a = -166.5) decays with τ as designed (no latch).
- T0=600 + audio 1,1,1 + held: NaN 0, meanL 0.361→0.372 (HEAD→NEW), stable.
- Slider sweep (min→max, NEW): p1 97 %, p2 97 %, p3 98 %, p4 98 % px. Dead-slider audit PASS.
- Timing 256² 8×4 (load ~11, noisy): paired median 1.23 (control 1.01).
- Open call (not fixed): the extraBuffer[133..138] spring is dead state (the buffer is zeroed each frame, so the centre is always
  the raw mouse). Two MPATH runs were identical (0.0 %), so there is no visible race and no rescue. `time*speed` jumps when
  Speed moves (batch-42 class).

## chroma-lens — band (-168,-167], tag -167.5
- C read (Idea 5, burning-glass ember): exact clamped `textureLoad(dataTextureC, coord, 0)`. Held focal heat
  (mag × exp(-30·ndist²) inside the glass) in A.r, clock in A.g. Deficit × 0.35, ember tint, after ACES, writeTexture only;
  τ 0.25 s. A still lens changes nothing.
- Idea 6, dust on the glass: 5 cells per radius in lens-local coordinates, about 14 % of cells carry a soft speck, 8–14 % darker.
- A packing: was pre-tone-map lens colour (never read) → r = held heat, g = clock/8, b = 0, a = -167.5.
- Moving lens (MPATH 0.25,0.35→0.75,0.65), 60 fps: HEAD vs NEW 11.5 % / 6.4 % px, read-alone 10.9 % / 6.0 %. 10 fps
  (slow sweep, 0.0125 uv/frame): read-alone 1.0 % / 0.0 %. The trail scales with pointer speed. Static pointer: 0.7 % / 0.5 %
  (dust only).
- N vs N-1 (10 fps): 2.7 % px, identical to HEAD (the lens path dominates).
- zero-C / SEEDC=1,0,1,1: 0.0 % at frames 1–3.
- T0=600 + audio 1,1,1 + held + MPATH: NaN 0, meanL 0.277→0.277, stable.
- Slider sweep: p1 39 %, p2 19 %, p3 99.9 %, p4 8 % px. Dead-slider audit PASS.
- Timing (load ~11, noisy): paired median 1.22 (control 1.03).
- Open calls: none new.

Gates (both files): wgsl_precommit 2/2, naga-wasm 2 valid, dead sliders PASS, extrabuffer PASS. Nothing committed. Gate runs
rewrite reports/*.json in the shared tree (as the sibling forks' runs do); I did not hand-edit them.
