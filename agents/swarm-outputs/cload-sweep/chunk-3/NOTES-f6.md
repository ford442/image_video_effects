# NOTES — fork f6 (opus/cload-sweep-3): audio-voronoi-gabor, magnetic-chroma

**A.a band (-31,-30], split between the two files so a direct switch between them cannot cross-accept:**
- audio-voronoi-gabor: [-30.49, -30.0]
- magnetic-chroma: [-31.0, -30.51]

In both files writeTexture keeps HEAD's semantic alpha. Neither file is a pass of any chain, so nothing else reads A.a.

## audio-voronoi-gabor (advanced-hybrid, SRC=img, defaults 0.3,0.5,0.5,0.5)

**Idea 7, THE READ: sparkle phosphor afterglow.**
- HEAD's treble sparkle switches a cell on for one step of a 6 Hz clock, then cuts it off hard.
- The flash energy E is stored as A.a = −30 − 0.49·E. The shader reads `textureLoad(dataTextureC, clamp(id))`.a and decodes it in band only.
- E_held = max(E_now, 0.78·E_prev). The deficit (E_held − E_now) is added after ACES (display space) as a glow that cools from white to blue.
- It is a scalar term and never touches the photo, so a still frame cannot smear.

**Idea 8: Plateau-border junction beads.**
- d3 is now tracked in the existing 3×3 Voronoi loop. Where three walls meet (F3 − F1 < 0.11), a small bright bead sits on a slightly darkened core, lit by the membrane grain gate.

**Packing.**
- A.rgb = ACES display colour, the same as writeTexture.
- A.a = the tag. It was an alpha copy that nobody read.

**Rescues:** none.

**Measurements (256²):**
- **HEAD vs NEW:**
  - 60 fps step, audio 0.3,0.2,0.1: 2.8% px > 4/255. The isolated read accounts for 0.3% of that (px > 1/255: 4.2%).
  - Loud treble (0.7) at 60 fps: the isolated read changes 4.2% of pixels.
- **10 fps step (frame-rate open call):**
  - At treble 0.1, the isolated read changes 21% px > 4/255. At treble 0.7 it changes 35% with decay 0.78 (it was 41% at 0.82).
  - The cause: at 10 fps a 0.78-per-frame tail lasts about 0.5 s, about three steps of the 6 Hz sparkle clock. The extra cells glow blue and fade; nothing smears.
- **Frame N−1 vs N at the 0.1 s step:** HEAD 28.0%, NEW 30.8% px > 4/255. No strobe was added; the sparkle actually strobes less.
- **Zero-C start:** f1 and f2 vs HEAD differ by 2.5% and 6.5%. That is the beads; there is nothing to fade in.
- **Seeds:**
  - Magenta, and an opaque (0.9,0.9,0.9,0.9) seed: 0.0% at f3.
  - An in-band seed (a = −30.2, i.e. E 0.41 everywhere) gives a full-frame blue glow at f3 (+0.1 meanL) that decays ×0.78 per frame.
- **T0=600 with loud audio 1,1,1:** no NaN. meanL is 0.616 vs HEAD's 0.570; the sparkle tails at the 0.1 s step make up the difference.
- **Sliders:** min→max changes 85–99% px for all four. No NaN. The dead-slider audit passes.
- **Timing (noisy box, other forks running):**
  - 256²: 1.31 and 1.32, with the HEAD-copy control at 1.14 and 1.00.
  - 384²: 1.11 and 1.05, with the control at 0.94 and 1.22.
  - HEAD runs two 81-tap Gabor banks per pixel. The new work is one load and a few ALU ops, so the 256² figure is most likely noise. The coordinator should re-time.

## magnetic-chroma (image, SRC=img, defaults 0.5,0.3,0.3,0.2)

**Idea 8, THE READ: remanent shadow-mask magnetisation.**
- A colour CRT keeps its purity blotches after the magnet is removed, until it degausses.
- Idea 7's purity shift S (`deflect`) is stored as A.a = −30.51 − 0.49·clamp(S/4.2). The shader reads `textureLoad(dataTextureC, clamp(pixel))`.a and decodes it in band.
- S = max(S_now, 0.95·S_prev) drives HEAD's purity mix.
- It remembers a field quantity, not colour; A.r, A.g and A.b (the raw field record) are unchanged.
- A still magnet gives exactly HEAD's picture (0.0% at frame 40).

**Idea 9: Barkhausen crackle.**
- Where |S_now − S_prev| > 0.02 and the history is valid, about 7% of filing needles (hashed, re-drawn every frame) flash as warm sparks.
- With zero or foreign C there are no sparks. An early version sparked everywhere on frame 1; that is fixed with a history-valid gate.

**Rescues:** none.

**Measurements (256²):**
- **Still magnet:** HEAD vs NEW is 0.0% at f1, f2 and f40, at both steps.
  - So the read is **invisible at defaults**. The pole axis turns at only 0.15 rad/s, too slowly for remanence to show. This is honest: the idea needs the cursor to move.
- **Moving magnet** (MPATH (0.15,0.3)→(0.85,0.7) over 40 frames):
  - 60 fps step: 13.1% px > 4/255. The purity crescents linger on the discs behind the magnet, plus sparks along the old path.
  - 10 fps step: 12.9%.
- **Frame N−1 vs N:** identical to HEAD (9.7%).
- **Seeds:**
  - Magenta, and an out-of-band a = −30.2: 0.0% at f3.
  - An in-band a = −30.8 (S 2.45 everywhere): 95% px at f3, still 85% at f12. The full-frame purity blotch degausses ×0.95 per frame (about 1 s at 60 fps). Only this shader writes that band.
- **T0=600 with loud audio, mouse down:** no NaN, meanL equal to HEAD. A fast path at T600 loud also has no NaN.
- **Sliders:** min→max changes 74–94% px for Field, Radius and Chromatic. Falloff changes 7.7%, as in HEAD. No NaN. The dead-slider audit passes.
- **Timing (noisy):**
  - 256²: 1.59 and 1.07, with the control at 1.54 and 1.27.
  - 384²: 1.35 and 1.27, with the control at 0.78 and 1.14.
  - The new work is one load plus a few ALU ops on an RK2 shader with 12 field evaluations. The coordinator should re-time.

## Gates (both files)
- wgsl_precommit_gate: 1/1 for each file.
- verify-naga-wasm: pass.
- audit_dead_sliders: pass.
- audit:extrabuffer: pass.

## Open calls (not fixed)
- **Frame-rate-dependent decay:** both reads hold per frame (0.78, 0.95). The voronoi afterglow is about 3x longer in time at 10 fps.
- **magnetic-chroma is invisible at defaults** (still cursor). It needs motion.
- **magnetic-chroma, HEAD behaviour:** Falloff is a weak slider (7.7% px).
