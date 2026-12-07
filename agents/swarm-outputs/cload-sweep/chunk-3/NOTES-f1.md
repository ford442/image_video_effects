# NOTES — fork f1 (chunk 3)

Both files are DONE. Measurements are at 256² with saved defaults, mouse 0.5,0.5 and audio 0.3,0.2,0.1, at a 60 fps step (40 frames, tEnd 0.66) unless a step is named. "Read isolated" means NEW with NOFB=1 vs NEW.

## tesseract-fold (image, SRC=img, defaults 0.5,0.5,0.5,0.5)

**Idea 8 — hypercube came echo (THE READ).**
- One clamped `textureLoad(dataTextureC, pixel)` per pixel; only its `.a` is used.
- Came coverage E (0..1) is kept in A.a as −20 − 0.48·E. Our band is (−20.49, −20]; anything outside it reads as E = 0.
- E_now = max(came, E_prev·0.72). The echo = (E_now − came)·vignette, shown as a cool darkening (×0.62 / 0.66 / 0.74, up to 85%) on the glass the crease cames just left.
- A still lattice adds nothing, because the deficit is 0.
- The photo itself is never carried: the mask is the only history.
- A.rgb stays the display colour, so the echo is in display space.
- Changed during testing: the square lead grid was taken out of E. It filled whole panes with fine hatching at 60 fps; only the crease cames are kept.

**Idea 9 — grozed pane edges.**
- A hash-width chipped, frosted fringe sits just outside each crease came.
- Gated to creaseTrap < 3.8·cameW.
- On its own it moves 14.8% px (>4/255).

**Rescues:** none.

**A packing:** A.a was alpha and is now the E key. writeTexture alpha is unchanged. Depth is unchanged.

**Measurements** (px figures are >4/255):
- Read isolated: 10.9% px at 60 fps, 20.4% at 10 fps (soft ghost lattice lines, no blocks).
- HEAD vs NEW @40: 23.3% px, meanL 0.425 → 0.422.
- Frame N−1 vs N: HEAD 58.0%, NEW 58.6% (no strobe).
- Frames 1 and 2: 20.1% and 21.9%, which is the static groze.
- Seeds (magenta 1,0,1,1 and warm 0.9,0.6,0.2,1) at f3: identical to no seed, so a foreign C is ignored.
- T0=600 with loud audio and mouse down: no NaN; meanL 0.414 → 0.411.
- Slider sweep: all 4 sliders move > 90% px; no NaN.

**Timing** (box shared by 10 forks, very noisy):
- 256²: 1.34 (HEAD copy 1.15).
- 384²: 1.07 (copy 0.88).
- The additions are one load (its `.a` only), a gated hash and a few ALU ops. **Coordinator please re-time.**

## gen-neon-plasma-chrono-bloom (generative, defaults 0.5,1.0,0.7,0.0)

**Idea 3 — neon recombination afterglow (THE READ, §12.9 I per-channel lag).**
- Same-pixel clamped `textureLoad(dataTextureC, pixel)`; the camera is static.
- Held = C·(0.93, 0.86, 0.78), so red lingers and blue goes first.
- Shown as max(col, mix(col, held, hot·(1 − lead gate))), where hot = smoothstep(0.6, 0.9, L_prev).
- History must be tagged: A.a = −20.5 − 0.48·alpha, band (−20.99, −20.5]. A zero or foreign C adds nothing.
- Display space (after ACES and gamma). Gain < 1, and max() never darkens.
- First tag (0.49·alpha) failed at alpha = 1 (exactly −20.99, outside the band); fixed to 0.48.
- **Visibility.** The default scene is a washed field (luma 0.7–0.87, alpha 1), so the hold threshold sits at 0.6–0.9.
  - Read isolated at defaults, 60 fps: 23.0% px, meanL +0.007.
  - At the 10 fps step with defaults the frame is fully washed (meanL 0.93) and the read does nothing (0.0%).
  - At Intensity 0.15 (a darker scene) it changes 8.6% at 60 fps and 24.3% at 10 fps: orange-tinted held highlights, no blocks.

**Idea 4 — glow-discharge striations.**
- The filament light inside the march is multiplied by (0.35 + 1.1·s²), with s = 0.55 + 0.45·sin(26·r − 2.2·t·DistortionSpeed): bands on bloom-radius shells drifting outward.
- On its own it moves 44.4% px.

**Rescues:** none.

**A packing:** A.a was alpha and is now the tag. writeTexture alpha is unchanged. Depth is unchanged.

**Measurements** (px figures are >4/255):
- HEAD vs NEW @40: 57.4% px, meanL 0.709 → 0.713.
- Frame N−1 vs N: HEAD 90.4%, NEW 92.3%.
- Frame 1: 38.2%, which is the striations.
- Seeds: identical to no seed.
- T0=600 with loud audio: no NaN; meanL 0.726 → 0.721.

**Timing** (noisy):
- 256²: 1.09 (copy 1.39).
- 384²: 1.20 (copy 0.94).
- Cost is one load plus one `sin` per inside step.

## Gates (both files)
- Precommit: 2/2.
- naga-wasm: pass.
- Dead sliders: AUDIT PASS.
- extraBuffer: AUDIT PASS.

## Open calls (HEAD behaviour, not fixed)
- **neon-plasma Hue Shift (zoom_params.w):** 0 → 1 is exactly one palette period (cos(2π(t + d + hue))), so its two endpoints render identically (0.0% px); mid values do change. The default scene at the saved params is a washed yellow field (accumulated density saturates, alpha 1 everywhere).
- **Per-frame decays are frame-rate dependent.** E ×0.72 in tesseract; (0.93, 0.86, 0.78) in neon.
- **tesseract A.a band (−20.49, −20] and neon's (−20.99, −20.5]** are distinct, so switching directly between the two does not cross-accept.
