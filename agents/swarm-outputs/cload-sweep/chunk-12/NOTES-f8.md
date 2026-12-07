# NOTES — chunk 12, fork f8 (zipper-reveal, quantum-cursor)
256², SRC=img, defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless noted; diffs px>1/255 (px>4/255).

## zipper-reveal — band (-219,-218]
- C read: Idea 3 "pull-tab pendulum swing". Single texels: C(1,0) = (θ, ω, 0, tag+clock) read by texels near the tab and by
  the two state texels; C(0,0) = (prev pointer xy, prev velocity) read only by the state texels. State texel (1,0) integrates
  θ'' = −121 sinθ − 4θ' with a frame-rate-independent kick −1.5·Δv_x·cosθ (pointer velocity change in the zipper frame),
  substeps ≤ 0.03 s (stable at 0.1 s), |θ| ≤ 1.2. The tab is drawn with the angle integrated last frame (1-frame lag).
  Valid only with tag in band and 0 < dt ≤ 0.5 s, else the tab hangs straight (no fade-in, no latch).
- Other ideas: none (the tab itself is the new geometry).
- A packing: ACES display RGBA except state texels (0,0)/(1,0). writeTexture, alpha, depth unchanged. No rescue
  (no extraBuffer; NEW runs bit-identical with a moving pointer).
- vs HEAD at defaults: 0.3% (0.3%) — the hanging tab; meanL 0.176→0.177. Frame 1 identical to that (no fade-in).
- Read alone (NOFB), drag 0.3→0.7: 0.4% at frame 4 (60 fps), 0.3% at frame 8, 0.2% at frame 14 (swing settles);
  10 fps step: 0.3% / 0.2% / 0.1% at frames 2 / 3 / 5. Small by area (the tab is small), clearly visible in crops.
- Frame N vs N-1: HEAD 65.0%, NEW 64.8% (>4/255) — HEAD's tooth/under-fabric animation.
- Seeds f3 (magenta, warm, own-band stale): 0.0%. T0=600 loud + pressed drag: nan 0, meanL 0.283→0.284.
- Sliders min→max: 100 / 10.7 / 99.3 / 58.3% px >1/255, no NaN. Dead-slider audit PASS.
- Timing (load 29–48, very noisy): first version 1.55/1.61 (ctl 1.11/0.94); gated (loop only in the 2 state texels, loads
  only near the tab): 1.24 at 256 (ctl 0.96), 1.23 at 384 (ctl 1.27).
- Gates: precommit, naga-wasm, dead-sliders, extrabuffer — pass.
- Open calls (HEAD): `openMask` is 1 over the whole upper half, so the purple under-fabric tint covers most of the frame
  (default meanL 0.176); the V apex sits at local.y = 0.55, not at the slider (puller drawn at the pointer).

## quantum-cursor — band (-220,-219]
- C read: Idea 3 "lagging re-collapse wake". Per-texel `textureLoad(dataTextureC, global_id.xy, 0)`; A.r = held field
  weight = max(field, prev·exp(−dt/0.2 s)), valid only in band and dt ≤ 0.5 s. It replaces `mask` in the photo↔mosaic mix
  only; the mosaic is recomputed from the current photo (state, never colour).
- Idea 4 "tunnelling blocks": blocks past the barrier enter the field with p = 0.35·exp(−(d−r)/0.06) (stable per-block hash,
  block-centre distance). Alone: 3.0% (3.0%) px at defaults, meanL 0.504→0.504 (two blocks at 256²).
- A packing: (held field, 0, 0, −219 − 0.99·fract(t/8)); writeTexture/alpha/depth unchanged. No rescue (no extraBuffer).
- vs HEAD at defaults: 3.0% (3.0%) — all tunnelling; frame 1: 4.2% (2.8%), no fade-in.
- Read alone (NOFB), moving pointer: 18.3% (10.0%) at the 60 fps step, 1.9% (0.6%) at the 10 fps step; still pointer 0%.
- Frame N vs N-1: HEAD 1.6%, NEW 2.2% (>4/255) — HEAD's per-frame block jitter now also runs in tunnelled blocks.
- Seeds f3 (magenta, warm, own-band stale): 0.0%. T0=600 loud: nan 0, meanL 0.540→0.541. NEW runs bit-identical.
- Sliders min→max: 86 / 47 / 20 / 19% px >1/255, no NaN. Dead-slider audit PASS.
- Timing (noisy, load 29–44): 1.18 / 1.10 at 256 (ctl 1.06 / 1.12); 1.32 / 1.46 at 384 (ctl 1.10 / 1.18). Re-time needed.
- Gates: 4/4. Open call: the wake shows only while the pointer moves.
