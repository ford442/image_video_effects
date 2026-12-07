# BRIEFS fork E
## soft-vignette-bloom (post-processing, image input; may be video)
Frame graph: A = writeTexture = ACES display rgb, a = max(source a, bloom·vignette·2, ghost). Depth = passthrough. No chain. C = last A (display).
Checklist: ACES fed max(col,0); audio plasmaBuffer[0]; no extraBuffer; no HEAD defect found.
- Idea 6 highlight lag (C read, §12.9 I peak-hold): only texels whose prev luma > ~0.6–0.85 are held, x0.8/frame, warm tint, max() in display space after ACES. Static frame unchanged; mid-tones of video never ghost; zero C no-op.
- Idea 7 veiling glare: 3x3 coarse source luma lifts shadows (warm, <=0.12·(0.4+intensity)), fades over mid-tones.
## crystalline-shatter (image)
Frame graph: A = writeTexture = ACES display, a = source a + crack terms. Depth = source + relief. No chain. C = last A (display).
- Idea 8 stress-whitened scar (C read): pale (min channel > ~0.48–0.72) prev texels inside the pointer zone (mouseStr), gated by Edge Glow, held x0.86 via max() in display space: a moved impact star leaves a fading frosted trail.
- Idea 9 air-gap thin-film fringes: 4π·d/λ (650/550/450 nm) cos fringes in a narrow band beside each crack, d from edgeDist + per-cell offset; Edge Glow gated, mid-modulated.
