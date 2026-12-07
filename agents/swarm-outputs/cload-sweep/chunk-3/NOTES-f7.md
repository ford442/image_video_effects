# NOTES f7 — audio-reactive-rgb-dispersion, voronoi-dynamics

Harness: `agents/mr_render_f7.mjs` (gitignored copy of mr_render) adds
- `FFT=amp,beatHz,tilt[,floor]`: kick-like FFT bins [5..132], because stock mr_render leaves them at 0 and this shader is then an
  exact pass-through;
- `HILITE=1`: five clipped white discs with dark rims on the SRC=tex photo.
For timing, mr_ab_sweep takes 133 audio values, with bins set to 0.6.

## audio-reactive-rgb-dispersion
**Idea 9, THE READ: chromatic ring-down (§12.9 I per-channel lag).**
- C is the same pixel, read in display space (no ACES). Only R and B are held: ×0.93 (R) and ×0.86 (B) per frame, keeping
  whichever fringe is wider, |prev − anchor| or now.
- Green is never held. It doubles as the validity test (|ΔG| 0.01..0.03), together with the A.a tag −32.5, my band (−33, −32].
- **Packing.** A.rgb is the display output including the hold. A.a was input alpha in HEAD and is now the tag.
  writeTexture alpha is still input alpha, unchanged.

**Idea 10: spherochromatism.** Off-axis, the excess of HEAD's purple-fringe halo also lifts green, so the halo turns cyan-green.
No rescues.

**Measurements** (SRC=tex, defaults 0.5,0,0.5,0.1; FFT 2,2,0.3,0.1 = loud 2 Hz kicks; 60 fps step; NOFB-isolated read):
- Visibility of the read at defaults:
  - 6 frames after a kick: 10.8% px > 4/255.
  - 12 frames after: 7.4%.
  - 18 frames after: 2.5%.
  - Moderate FFT 0.9: 0.7% / 0.0%.
  - Scale 1 with loud audio: 29.6% / 24.2% / 9.1%.
- Effect size is bounded by HEAD's dispersion (about 1–3 px at defaults).
- 10 fps step: 3.4% px > 4/255 (FFT 0.9).
- Steady audio, still photo: 0.0% at both steps, so no smear.
- HEAD vs NEW without FFT: 0.0%, the same exact pass-through as HEAD.
- **Seeds:**
  - Magenta (a = 1) and warm (0.9, 0.6, 0.2, 1) match NOFB exactly at f1 (0.0%).
  - At f3 both differ from NOFB only by the normal ring-down (identical to each other).
  - A seed carrying my own tag gets in for one frame (7.8%). Only another instance of this shader writes that tag.
- **T0 = 600, loud** (FFT 3, Scale 1, mouse down): NaN 0.
- **Timing (paired median):** 256²: 1.09 (copy 1.01). 384²: 1.04 (copy 1.03).
- **Idea 10 visibility: weak.** Alone it moves 0.1% px, even with HILITE corner highlights. It rides on HEAD's purple-fringe
  gate, which fires on 0.2% px of that source and on 0.0% of the plain synthetic sources.
- **Gates:** precommit, naga-wasm, dead sliders and extraBuffer all pass.

**Open calls:**
- The hold is frame-rate dependent: at 10 fps the ring lasts about 6x longer in time. There is no delta time.
- HEAD's dispersion is only about 1 px at defaults with moderate audio, so every idea in this file is subtle unless Scale is
  raised.

## voronoi-dynamics
**Idea 9, THE READ: swept-film wake (marginal regeneration).**
- C holds the sim state at the pixel.
- **Packing.** A.w = nearestIdx + 0.45·wake, so round(A.w) is still the index.
- **Wake trigger.** The wake goes to 0.95 when two things are true:
  - the owner changed, and the previous owner is this frame's second-nearest site (now tracked), so a border crossed the pixel;
  - |C.z − nearestDist| < 0.08.
- **Decay.** Otherwise the wake decays ×0.9 per frame, and only while the owner and distance still match.
- **Shading.** Mix toward edgeColor×0.9 by wake·0.35·edge, before ACES.

**Idea 10: bubble dome magnifier.** A 0.22-weight copy of the photo magnified 1.6x about the site, fading toward the border.
One extra sample. No rescues.

**Measurements** (SRC=img, defaults 0.5,0.3,0.2,0.3):
- **Isolated read:**

  | case | 60 fps | 10 fps |
  |---|---|---|
  | mouse moving 0.2,0.3 → 0.8,0.7 | 13.6% | 21.8% |
  | mouse still | 2.2% | 9.0% |

  Soft hue bands trail the moving borders; the strongest one sweeps behind the pointer bubble.
- **Dome alone:** 12.4% px > 4/255. HEAD vs NEW at defaults: 14.6%, meanL 0.580 → 0.580.
- **Frame N−1 vs N:** NEW 4.3% vs HEAD 4.4%. No strobe.
- **Zero C:** identical to NOFB at f1–f3 (0.0%).
- **Magenta seed:** 0.0% at f1–f3.
- **Raw-state-shaped seed (0.4, 0.4, 0.1, 2.3):** 5.1% (one cell with a 0.67 wake), decaying ×0.9/frame (≈ 0.5 s).
- **T0 = 600, loud, mouse down:** NaN 0. meanL 0.591 vs HEAD 0.589.
- **Timing (paired median):** 256²: 1.14 (copy 1.07). 384²: 1.14 (copy 1.03).
- **Gates:** 4/4 pass.

**Open calls:**
- The wake decays per frame (frame-rate dependent).
- A new ripple bubble lights its whole cell for a moment (every pixel changes owner on the frame it appears).
- HEAD's per-pixel ripple loop runs twice (unchanged).
