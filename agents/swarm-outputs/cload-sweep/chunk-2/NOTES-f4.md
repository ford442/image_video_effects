# NOTES — fork f4 (chunk 2)

## crystal-illuminator (image input, SRC=img)
- **C read — Idea 9, "phosphorescence after the lamp".**
  - Lamp excitation E = clamp(attenuation·light_power, 0, 2).
  - It is held in A.a as -7-E. Validity window C.a ∈ (-9.1, -6.99); exact textureLoad at the clamped coord.
  - E = max(now, 0.985·E_prev). The deficit (E-now) is added as blue (0.42,0.62,1) glow in display space after ACES, scaled by mix(0.65,0.95,iorMix)·(0.5+0.5·transmission).
- **Design changed from BRIEFS.** The brief used colour history plus an alpha gate. Colour-deficit history gave sparse blue specks from drifting glints (loop gain ~0.5).
  - Excitation history with decay 0.95 gave nothing: the lamp pool drops only ~3.6% per frame at pointer speed, so 0.985 was needed.
  - Key offset -7: chunk-1 shaders (neural-raymarcher-gabor, poincare-tile) write A.a in (-1,0). A plain negative key latched onto them (seed a=-1: meanL 0.393→0.557). Now 0%.
- **Idea 10, "birefringent doubling".**
  - A per-cell optic axis with an extraordinary image tap. The shift is 0.010–0.016 uv × (1-iorMix)². It is zero for diamond, so diamond skips the extra tap.
- **Numbers (256², 40 frames at 60 fps, defaults):**

  | Check | Result |
  |---|---|
  | HEAD vs NEW | 2.1% px >4/255, meanL 0.395→0.395 |
  | Birefringence alone | 2.1% (>1/255 20%) |
  | Read alone, moving lamp | 51.9% px, meanL 0.384→0.413 |
  | Read alone, still lamp | 0% |
  | N-1 vs N | same as HEAD |
  | Frame 1 / magenta seed / seed a=-1 | birefringence only; 0% at f60 |
  | T0=600, audio 1,1,1 | meanL 0.418 vs HEAD 0.417, no NaN, max 0.97 |
  | Timing 256² | 1.13× vs control copy 1.16× |
  | Timing 384² | 1.02× (noisy) |
  | Sliders | p1–p4 all live (80–98% px) |
  | Gates | 4/4 pass |

- **Known:** a seed inside our own window (a=-8) glows for about 1 s (33.8% px at f60). No other shader writes that range.

## gen-sentient-holographic-neuro-lace-matrix (generative)
- **C read — Idea 12, "Hebbian potentiation trace".**
  - Bead excitation E = clamp(beads·strand, 0, 2), held in A.a as -12-E. Window (-14.1, -11.99) differs from crystal's, so neither latches onto the other.
  - The hit point is reprojected into last frame's dolly camera (one 60 fps step: ro.z + GrowthSpeed·0.5/60). The pixel is rounded, not floored: floor gave quadrant seams at the screen centre.
  - Luma-ratio disocclusion gate: |log(Lprev/Lnow)| smoothstep 0.25→0.6. An RGB-distance gate was too strict for the scanline ripple.
  - E = max(now, 0.9·E_prev). The deficit is added as gold (1,0.78,0.32)·(1-fog)·(0.22+0.35·mids) after acesFilm.
- **Design changed from BRIEFS:** the red-channel key became the A.a key, because red also comes from white spec and the rainbow glints.
- **Idea 13, "rainbow-hologram highlights".** Spec colour = mix(1, spectrumRGB(0.5+0.9·reflect(rd,n).y), 0.75), built from Gaussian bumps (not a palette). The scalar spec (laceLit) is unchanged.
- **Numbers (T0=1 so a bead hop is in flight, 40 frames at 60 fps, defaults):**

  | Check | Result |
  |---|---|
  | HEAD vs NEW | 10.5% px >4/255, meanL 0.190→0.192 |
  | Read alone | 9.4% |
  | Rainbow alone (frame 1) | 1.1% |
  | N-1 vs N | 0.3% (HEAD 0%) |
  | Seeds magenta a=1, a=-1, crystal key a=-8 | 0% at f3 and f40 |
  | Own-key seed a=-13 | 1.2% at f3, 0% at f40 |
  | T0=600, audio 1,1,1 | meanL 0.258 vs HEAD 0.261, no NaN, max 0.89 |
  | Timing | very order-noisy: NEW 1.25–1.38×, control copy 0.65–1.38× in the same runs |
  | Sliders | p1–p3 live. p4 (Specular) 1.4% px with audio 0.3; rainbow and spec are both small at this view. |
  | Gates | 4/4 pass |

## Open calls (not fixed)
- Both decays are per frame: crystal 0.985, neuro-lace 0.9.
- Neuro-lace reprojection assumes 60 fps.
- A.a ≠ writeTexture alpha in both files (documented in the `A packing:` header).
- Neuro-lace: small silhouette ghost slivers remain where the luma gate passes.
