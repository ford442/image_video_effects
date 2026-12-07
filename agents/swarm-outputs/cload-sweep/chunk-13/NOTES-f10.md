# NOTES f10 (chunk 13): radiating-displacement, rgb-ripple-waves
Harness extra: agents/mr_render_c13f10.mjs (gitignored copy) adds SRCSAT=1, a saturated hue-wheel source, because the stock
pastel photo sits under radiating-displacement's neutral gate.

## radiating-displacement (band (-243,-242], tag -242.5)
- Ideas: viscous ring-down (C at the same texel, τ 0.25 s, geometry-only state) and bow push of a moving source (C(0,0) = previous pointer).
- A: rg = held displacement ×64, b = clock, a = tag; (0,0) = previous pointer uv. writeTexture = ACES display RGBA.
- Stock img/tex: HvsN 0.0% (HEAD itself is 0% frame N vs N-1). SRCSAT still 0.6% >1/255. SRCSAT moving: img 3.1%/0.2% >4/255
  (60/10 fps), tex 11.2%/2.7%, meanL 0.371→0.372. Read alone = full diff.
- SEEDC 1,0,1,1 → 0.0% (out of band). Stale in-band seed → 0.9% >4/255 at 0.5 s, 0.2% at 1.0 s (decays). T0=600 loud: nan 0, same as HEAD.
- Timing ratio p25 0.99–1.09, paired median 1.13–1.19 (control 0.93–1.00). Gates 4/4. Slider sweep: nan 0.

## rgb-ripple-waves (band (-244,-243], tag -243.5)
- Idea: dispersive source lag — R/G/B ring centres follow the cursor with τ 0.057/0.08/0.12 s ∝ (550/λ)²; state in C (0,0)/(1,0).
- A: (0,0) = R centre, G centre; every other texel = B centre, clock, tag. writeTexture = ACES display RGBA.
- Still pointer: 0.0% vs HEAD. Moving: 86.1% >4/255 at 60 fps (meanL 0.167→0.150), 80.2% at 10 fps. Frame N vs N-1 78.4% = HEAD (animated).
- SEEDC 1,0,1,1 → 0%. Stale in-band seed → 11.4% at 0.5 s, 0.0% at 1.0 s. T0=600 loud: nan 0, meanL 0.122 vs HEAD 0.124.
- Timing p25 1.19–1.28, paired median 1.19–1.32 (control 0.95–1.07): borderline.
- Gates 4/4. Slider sweep: nan 0.
- Open: HEAD's default picture is dark (meanL ~0.12, from Beer-Lambert alpha).
