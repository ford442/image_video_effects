# NOTES — fork f4 (opus/cload-sweep-3)

**A.a band:** both files use (−27, −26]. Each shader reads only its own history, so sharing the band between my two files only matters if you switch directly between them, and then for a frame or two.

## neural-raymarcher (advanced-hybrid, SRC=img, defaults 0.5,0.5,0.5,0): DONE

**Idea 9, THE READ: calcium-indicator afterglow.**
- One clamped `textureLoad(dataTextureC, gid.xy, 0)`, unshifted. The image is static and the fronts move in phase, so no reprojection is needed.
- F = clamp(F_prev·0.93 + 0.30·actionPotential, 0, 2), stored as A.a = −26 − 0.49·F.
- A green glow (0.25, 1.0, 0.42) is added in display space after ACES, scaled by F·(0.16 + 0.22·glow) and by the fog factor.
- The history is a scalar on the emissive layer, so the photo is never carried forward.

**Idea 10: synaptic vesicle quanta.** Hashed 3-px cells, re-rolled 12 times a second, pop white-gold inside the spike front, brightest at depth creases.

**Packing:**
- A.rgb = writeTexture rgb (display).
- A.a = the F key.
- writeTexture alpha is the HEAD volumetric alpha, unchanged.
- Depth is unchanged.

**Rescues:** none.

**Measurements** (SRC=img, 256²; px% means pixels that differ by more than 4/255):

| check | result |
|---|---|
| HEAD vs NEW @40 frames, 60 fps step | 5.1% (meanL 0.505 → 0.507) |
| HEAD vs NEW @40 frames, 10 fps step | 8.0% |
| Read isolated (NOFB) | 4.0% at 60 fps; 6.4% at 10 fps. No streaks, since there is no reprojection. |
| Quanta alone | 2.4% |
| Zero C, frames 1 and 2 | 0.2% vs HEAD (no fade-in) |
| SEEDC magenta, tan and green | identical to no seed at f3 (0.0%) |
| N−1 vs N at 60 fps | 0.9% (HEAD 0.9%), no strobe |
| T600 loud | meanL 0.508 vs HEAD 0.503. 120 frames at 60 fps: 0.502, nan 0 |

- **Slider sweep:** all 4 params move the picture (22–100%), nan 0, and the dead-slider audit passes.
- **Timing:** the box was at load ~30 on 4 cores, so the numbers are very noisy.
  - 256²: 1.21 (copy 0.91), then 1.22 (copy 1.17).
  - 384²: 1.44 (copy 1.59), then 1.11 (copy 1.41).
  - The new work is one load, one hash and about 15 ALU ops. Coordinator, please re-time.
- **Gates:** precommit, naga-wasm, dead sliders and extraBuffer all pass.

## gen-raptor-mini-flow (advanced-hybrid; reads the image for the tensor; defaults 0.5,0.5,0.5,0.7): DONE

**Idea 6, THE READ: pounce dust.**
- One clamped `textureLoad(dataTextureC, coords, 0)`.
- D = clamp(max(kick·grain, D_prev·0.94), 0, 1), stored as A.a = −26 − 0.98·D.
- **kick:** hind-foot push at the start of the lunge, defined as burst·(1 − lungeX)·2, in an ellipse just behind the body.
- **grain:** a 2-px hash re-rolled 4 times a second.
- Shown as a tan haze (0.50, 0.42, 0.31) mixed in by D·0.38 on the ground only: not over bodies or eyes. Display space, after ACES.

**Idea 7: leap shadow.** A ground shadow under each body. It lags behind the body and shrinks and sharpens while airborne (burst), and darkens the ground and the wake.

**Packing:** A.rgb = writeTexture rgb; A.a = the D key; writeTexture alpha is the HEAD alpha, unchanged.

**Rescues:** none.

**Measurements** (SRC=img, 256²):

| check | result |
|---|---|
| HEAD vs NEW @60 fps | 37.7% (meanL 0.252 → 0.243). Most of it is the shadow: shadow alone is 24.9%. |
| Read isolated, 60 fps | 9.4%: soft tan puffs behind launching animals |
| Read isolated, 10 fps | 31.4%: a longer-lived haze, because the hold is per-frame. Soft, no blocks. The strength was cut from 0.6 to 0.38 after seeing it. |
| Generative mode (no image) | read isolated 11.2% at 60 fps, nan 0 |
| Zero C, frames 1 and 2 | the only difference from HEAD is the stateless shadow (31.9%); the dust starts from 0 |
| SEEDC magenta, tan (same hue as the dust) and green | identical to no seed at f3 (0.0%) |
| N−1 vs N at 60 fps | 19.0% (HEAD 20.9%) |
| T600 loud | meanL 0.374 vs HEAD 0.379. 120 frames at 60 fps: 0.371, nan 0 |

- **Slider sweep:** all 4 params at 91–94%, nan 0, and the dead-slider audit passes.
- **Timing** (noisy box):
  - 256²: 1.04 (copy 0.95), then 1.23 (copy 1.15).
  - 384²: 1.26, 1.62, 1.31, 1.07 (copies 0.99–1.07).
  - The new work is 2 length() calls per animal, one load and one hash. Coordinator, please re-time.
- **Gates:** precommit, naga-wasm, dead sliders and extraBuffer all pass.

## Open calls (not fixed)
- Frame-rate dependence: both holds are per-frame (0.93 and 0.94), so dust and the calcium glow last longer in seconds at low fps.
- neural-raymarcher: `mousePos` is computed from zoom_config divided by resolution and never used (HEAD).
