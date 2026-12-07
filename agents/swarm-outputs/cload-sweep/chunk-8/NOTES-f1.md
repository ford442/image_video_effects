# NOTES — chunk 8, fork f1

All renders: SwiftShader, SRC=img, 256², JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated.
Read isolation = NEW vs NEW with NOFB=1 (C stays zero → read inert). "60 fps step" = 40 frames over 0.66 s,
"10 fps step" = 0.1 s per frame. Moving pointer: MPATH 0.3,0.4 → 0.7,0.6.

## breathing-kaleidoscope-morph (band (-125,-124], tag -124.5)
- C read (Idea 4, mirror-seam glint trail): per-texel `textureLoad(dataTextureC, global_id.xy, 0)`; A = (held seam-halo
  glint, clock, 0, tag). Held = max(now, prev·exp(−dt/0.3 s)), valid only for own tag and dt ≤ 0.5 s; deficit × live
  blend drawn after ACES (cool white, gain 0.4). First try (thin seam, τ 0.5 s, not blend-gated) left the whole
  16-spoke star lingering while the breath went out and combed into hatched copies on a fast drag; fixed by holding a
  wider seam halo, τ 0.3 s and gating by the live blend.
- Idea 3, bevel prism fringe: blue fringe at ~1.6 px, amber at ~3.4 px from each seam, × blend, apex-faded.
- A packing: was pre-ACES RGBA copy (nothing read it); now state. writeTexture alpha (top-hat luma) and depth unchanged.
- HEAD vs NEW at defaults, t=4.0: 29.9 % px >1/255, 15.3 % >4/255, meanL 0.553 → 0.558 (fringe + trail); frame 1
  (read inert): 28.2 % / 6.0 % = fringe alone.
- Read alone: still pointer 0.0 % (60 fps and 10 fps steps; tube rotation is too slow to outrun the halo). Moving
  pointer: 64.7 % / 46.1 % px at 60 fps (meanL 0.606 → 0.619, smooth fans); 51.3 % / 43.5 % at 10 fps (2–3 soft
  stepped echoes on a fast drag — frame cadence; open call).
- Frame N vs N−1: HEAD 75.8 %, NEW 80.9 % (the breath animates every frame).
- Seeds: magenta 1,0,1,1 and warm 0.8,0.4,0.1,1 → 0.0 % at frame 3. Contrived own-tag seed (held 1, clock 7.9):
  visible at frame 3, < 4/255 (0.0 %) by frame 10 (1.0 s).
- T0=600 + loud 1,1,1 + mouse down: nan 0, meanL 0.587 (HEAD 0.579); moving pressed pointer: meanL 0.662, nan 0.
- Sliders min→max: 93.8 / 100 / 100 / 99.9 % px. Dead-slider gate PASS.
- Timing (load ~7–14): paired median 1.08 @256 (copy 1.05), 0.99 @384 (copy 1.01).
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS; rg count 1.

## radial-hex-lens (band (-126,-125], tag -125.5)
- C read (Idea 6, photoreceptor light adaptation): per-texel read; A = (adapted display luma, clock, 0, tag).
  adapted = cur + (prev − cur)·exp(−dt/0.3 s) when own tag and dt ≤ 0.5 s, else cur; transient = cur − adapted;
  display × clamp(1 + 1.6·transient·falloff, 0.6, 1.6) + 0.25·max(transient,0)·falloff (ON flare), lens only.
- Idea 5, corneal thin-film iridescence: hue band on each dome rim, pow(tilt,1.5) × 0.45, lens interior only.
- A packing: was raw fields (falloff, hex_size, alpha, bass) nobody read; now state. B diagnostics and
  writeTexture alpha/depth unchanged.
- HEAD vs NEW at defaults: 16.7 % px >1/255, 3.5 % >4/255, meanAbs 0.0016, meanL 0.208 → 0.208 (iridescence; the
  read is ~0 at a still pointer: 0.4–0.6 % px from the slow FBM drift).
- Read alone, moving pointer: 37.5 % / 18.8 % px at 60 fps (meanL 0.210 → 0.218), 32.3 % / 15.2 % at 10 fps.
- Frame N vs N−1: HEAD 0.6 %, NEW 0.9 % (no smear on a still frame).
- Seeds: magenta and warm → 0.0 % at frame 3; contrived own-tag seed → < 4/255 (0.1 %) by frame 10.
- T0=600 + loud + mouse down: nan 0, meanL 0.210 (= HEAD); moving pressed pointer meanL 0.232, nan 0.
- Sliders: 85.2 / 99.3 / 85.8 / 92.2 % px. Dead-slider gate PASS.
- Timing: paired median 0.99 @256 (copy 1.00), 1.12 @384 (copy 1.01).
- Gates: 4/4; rg count 1.

## Open calls (not fixed)
- breathing-kaleidoscope-morph: at a 10 fps step a fast pointer drag shows 2–3 soft stepped echoes of the seam fans.
- Both reads are pointer-driven: 0 % (kaleidoscope) / ~0.5 % (hex lens) with a still pointer at defaults.
- radial-hex-lens: the adaptation decay is real-time but the transient gain is applied per frame (bounded 0.6–1.6).
