# cursor/batch-70 — notes (2026-12-06)

SwiftShader only (`scripts/shader-minirender.mjs`, `SRC=img`). Not real-GPU QA. Branch `cursor/batch-70` at parent `64e0ff34`, in worktree `/tmp/iv-batch-70`, because the shared checkout was moved onto `cursor/batch-71` mid-pass. Saved `params` (ids, names, defaults, min, max, step) are unchanged. Naga precommit 5/5. Dead-slider audit on these five stems: 0 new dead sliders (that audit only checks the uniform is read).

No saturated §12.2 row was added. Plasma on the spectrogram is §12.9K band-to-scale, which is not on the saturated list.

## Per shader

### vortex-warp-coupled
Kept the twirl, the sim packing, confinement, meniscus, dye wake, Rankine funnel, and azimuthal smear. Display is ACES on `writeTexture` only (the specular could exceed 1). A stays velocity, curl, dye, plus the two cursor-track texels.
- Rescue: the per-frame hash sparkle is a stable glint on the funnel face. Still needs dye under the cursor.
- Kelvin-Helmholtz scallops on the shear at the warp radius (six waves, so the atan2 cut does not seam). At the default twist the rim's 6-fold harmonic outside the radius is present where HEAD's is nearly flat.
- Ekman veer rotates the existing photo carry by dye thickness. No dye, no veer.
- Still frame vs HEAD: about 95% of pixels (the ACES grade), meanL 0.409 → 0.502, nan 0. The checker and the discs are still the picture. frameMs about 95 at 160² (HEAD 106).
- Sliders, 96², min vs max: strength 22%, radius 76%, twist 35%. Viscosity is 0% on a still tank (nothing to diffuse) and 11% under a held drag.
- T0=600, defaults: nan 0, meanL 0.50. The billow clock is `time * 0.9` plus a treble phase, not a slider.

### nebulous-dream
Kept the candy clouds, dust lane, rim, stars, pointer stir, Strömgren spheres, reflection glow, and pre-ACES history. ACES stays on `writeTexture`.
- Rescue: Flow Speed and Color Speed no longer multiply absolute time. Default rates are the old ones (flow 0.02 / 0.03 / 0.04 / 0.05, hue `time * 0.1`). The sliders add a bounded phase.
- Elephant trunks shadow the gas outside each sphere. Herbig-Haro jet is one bipolar streak per star.
- Still frame vs HEAD: about 30% of pixels, meanL 0.578 → 0.560, meanA still 0.025, nan 0. Pink discs and the candy clouds remain. Solo frameMs 272 vs HEAD 176 while other renders were running; not a fair doubling.
- All four sliders move the picture min vs max (95–100%).
- T0=600: nan 0, meanL 0.561.

### fluid-grid-rgba-fluid
Kept the solver, the spun tiles, the eigenmodes, the pressure dome, and the buoyant dye. Display stays clamped. No ACES: the previous pass documented this grade as display-referred.
- Recessed grout and a fixed ceramic shade on the tile face. Both show on a still frame (about 69% of pixels vs HEAD, meanL 0.335 → 0.316, nan 0). The grid and the photo are still the picture.
- Grout pinning reduces the fluid push inside the joint. The line itself is drawn in screen space, so this is the photo under the joint. A held drag vs HEAD moves about 43% of pixels; the still-tank groove is most of that.
- Grid Size moves 86% of pixels. Viscosity moves 0% even under a drag: diffusion is `viscosity * 0.001`, and the one-pixel grout floor hides the line-width term at these sizes. Dye Intensity moves 1.7% with a young ripple. Decay moves 0.2% while a ripple is still injecting, because density hits the clamp. Those three are pre-existing and still read. Not retuned.
- T0 not specially interesting: no slider multiplies time. Audio slosh vs silence moves about 30% of pixels.

### spectrogram-displace-pass1
Kept Hann sidelobes, peak-hold, FFT ink, the zoom lens (`analysisY` unchanged, so pass 2 still matches), the harmonic comb, and the impulse column. A stays raw `(spectroColor, magnitude)`. Pass 2 already ACES the composite, so pass 1 does not tone-map the photo copy or the field.
- Rescue: Time Window no longer multiplies absolute time (default scroll stays 0.5 uv/s; the slider offsets phase and still sets the hold). `pow` on `(frequency - 4000)` is a square. The per-frame hash pop and the 100 Hz noise floor are a slow spatial drift.
- Group delay: low rows lag the waterfall by up to 0.08 of the width. The click column stays on screen x.
- Plasma band-to-scale: bass, mids, and treble add magnitude in low / mid / high windows. Silence adds zero. Audio 0.45, 0.3, 0.2 vs silence moves 100% of the field; magnitude mean 0.162 → 0.353. HEAD with that same audio vector was identical to HEAD silence (plasma was unread).
- The solo `writeTexture` is still the photo, so a sweep of that PNG looks dead. The field (`dataTextureA`) is the proof. Time Window min vs max moves 65%. Color scheme moves 100%. Freq Range and Magnification collapse at the JSON endpoints because `value < 0.01` is rewritten to the default 1, so 0 and 1 match; 0.5 vs 1.0 moves 81% (freq) and 0.2 vs 0.85 moves 100% (magnification).
- T0=600 field: nan 0, meanL 0.667. Scroll is `fract(time * 0.5 + phase)`.

### hybrid-sdf-plasma
Kept the halftone press: 45° screen, Sobel ink, tooth, misregistration, squash, slur, ghosting, posterize. Not turned back into an SDF. No ACES: paper white and the ink are display-referred, and a filmic curve would lift the black the posterize rescue just made honest. Slider ids stay the plasma names; the live roles stay dot size, edge threshold, posterize levels, ink density.
- Rescue: paper grain was `hash(uv * time)`. It is a static hash now, so uptime does not rescale the tooth.
- Print doubling: a fainter second hit of each dot down the feed. Highlight scum from the same tooth hash, off the dots and the ink line.
- Still frame vs HEAD: about 11% of pixels, meanL 0.290 → 0.280, nan 0. Still a halftone of the test picture. The offset dots and the pepper are visible. frameMs 145 vs HEAD 175.
- All four sliders move 79–95% min vs max.
- T0=600: nan 0, meanL 0.234 at 96² (same order as the other 96² frames). No time term remains.

## Gates
- `python3 scripts/wgsl_precommit_gate.py --files` on the five: pass, 0 extraBuffer violations, 0 pasted headers.
- `python3 scripts/audit_dead_sliders.py --files` on the five stems: 0 new. The rewritten audit report was restored so the catalog-wide file was not truncated.
- Shader lists for these five descriptions were edited in place. `generate_shader_lists.js` was not run: another batch was dirty in the shared checkout.
- `npm run test:ci` and `npm run build` were not run.

## Real-GPU visual QA
External. Thumbnails were not regenerated.
