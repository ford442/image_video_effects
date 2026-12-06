# NOTES — fork B (conv-fractal-kernel, spec-importance-sampled-bokeh)

Files changed: `public/shaders/conv-fractal-kernel.wgsl`, `public/shaders/spec-importance-sampled-bokeh.wgsl`,
`shader_definitions/image/conv-fractal-kernel.json`, `shader_definitions/advanced-hybrid/spec-importance-sampled-bokeh.json`
(description sentence only; `params` and `x-meta` untouched). No commits. Cards: `BRIEFS-forkB.md`.
Scratch: `/tmp/claude-0/s/907437674025/scratchpad/b/` (renders, `pd.py` pixel-diff, `work/` ablation copies, `bokeh-chart.png` test chart).
Private harness: `agents/mr_fft_lowbins_forkB.mjs` (mrb copy that fills only FFT bins 0..25).
All numbers: SwiftShader, JSON default params, mouse (0.5,0.5) up, audio 0.3/0.2/0.1, thumbnail scene, "moved" = max-channel
diff > 3/255 on the rgb panel (> 6/255 on the chart). Box load average 26–50 during the work.

## conv-fractal-kernel (A packing unchanged: ACES display RGBA, alpha = mean fractal membership 0..1)

HEAD finding (proved by sweeping every slider min -> max at defaults): the 15x15 Mandelbrot window (centre -0.375, half-width ~0.086)
sits wholly inside the main cardioid, so every tap is interior. Alpha = 1.000 everywhere (alphaStd 0.0). Pixels moved:
Fractal Iterations 0.0 % / 0.0 % (dead), Fractal Zoom 3.4 % / 0.4 %, Mouse Warp 7.7 % / 9.6 %, Kernel Radius 32 % / 55 %.
`git log -p` shows the first version was also shift-invariant: nothing to restore. Not claimed as a rescue.

Ideas (both findable by `// ── Idea n` in the WGSL):
- Idea 3 field-varying aperture (domain-native, no §12.2 row): window centre = fractalCenter + field * (Fractal Zoom * 0.25), field = aspect-corrected
  offset of the pixel from the lens axis. Axis kernel = HEAD interior kernel; far field reaches the cardioid boundary / period-2 bulb / exterior.
- Idea 4 pointer-led optical axis: axis = mix(frame centre, pointer, Mouse Warp), faded to the centre while the pointer is off-frame
  (idle park at -1,-1; no pop). Moving the pointer pans the fractal map under the picture.
- Dropped after trying (do not redo): radial kernel orientation (11 % px, mean |d| 1.3, unreadable at 3x), defocus-revealed window
  (crisp elliptical stickers at every depth edge, harness discs and any real depth edge), vignetting footprint (1.2 % px).

Result at defaults vs HEAD: 18.7 % of pixels moved (mean |d| 6.5), 14.7 % of alpha pixels; meanL 0.439 -> 0.445; alpha std 0 -> 16.4. The change is concentrated
on the left edge (the set's cardioid / bulb junction is 0.375 away, the cusp 0.625), a teal / yellow tint haze and a grey alpha map in the left
corners; pointer to the right of centre makes it larger. Pointer at (0.85, 0.4): 26.3 % moved; the axis idea alone 24.4 %.
Sliders now (min / max vs new default): Iterations 13.9 / 17.2 % (was 0 / 0), Zoom 17.8 / 59.3 % (was 3.4 / 0.4), Kernel Radius 41 / 67 %,
Mouse Warp 24.8 / 17.5 % (was 7.7 / 9.6). NaN 0 at default, T0=600, ripples + held pointer, parked pointer, pointer 1.1, all sliders at max with audio 1,1,1.
Timing (mr_ab, 256x256, 14 cycles, two orders, HEAD-copy control): new 0.99-1.00x HEAD (control 1.02-1.03x): free (same loops, no new texture loads).
Gates 4/4 (precommit, naga-wasm, dead sliders, extrabuffer).

## spec-importance-sampled-bokeh (A packing unchanged: linear bokeh RGB + importance alpha, C unread, ACES on writeTexture only)

RESCUES (not ideas):
- R1 `airyDisc`: HEAD's J1 was a four-term Taylor series, valid below x ~ 3.2 and growing again beyond (value of (2 J1/x)^2 at the disc rim x = 5.2: 0.517; true 0.0174;
  at x = 4.5: 0.089 vs 0.0105). So bright highlights carried an accidental fat rim. Replaced by Abramowitz & Stegun 9.4.4 / 9.4.6, max error 1.5e-8 on (0, 6.5] (python check).
  **The contract snippet §12.9.1 F1 in `docs/SHADER_UPGRADE_BATCH.md` has the same polynomial and the false "x < ~8" comment; 27 files list the Airy row** — worth a catalog grep for the pasted copy. I did not edit the doc.
- R2 dead focus spring: state in `extraBuffer[133..138]` is zeroed every frame, so `focusInitialized` was never true, `springDt` 0 and `focusPos` = clamp(raw pointer): removed; identical picture.
- R3 dead per-column voice: `plasmaBuffer[(region % 8u) + 1u]` reads past the 16-byte buffer (0 or a clamped re-read of bass). Replaced by 8 log-spaced FFT bands. Proved with a low-bins-only
  spectrum: HEAD per-column luma gain with audio vs silence 1.00 x 8; new 1.09 1.09 1.09 1.09 1.07 1.00 1.00 1.00 (bins 0..25 on).
  Default (silence) rescues vs HEAD: 11.8 % of pixels moved (mean |d| 2.0), meanL 0.591 -> 0.585 on the thumbnail scene; 6.0 % on the chart. All of it is R1 (R2 identical, R3 zero in silence).

Ideas:
- Idea 3 7-blade rounded iris (IRIS_ROUND 0.2, area-preserving circumradius 1.0715): alone 4.1 % of pixels on the thumbnail scene (mean 0.6), 9.5 % on the highlight chart (mean 1.9).
  Faint at the default radius (~14 px disc at 384 wide filled by only 48 taps); reads as a heptagonal envelope on clusters at large Bokeh Radius (30 % of pixels at radius 0.95).
- Idea 4 depth-signed spherical-aberration rim (SA_RIM 0.9, additive to the Airy core, only in front of the focal plane, luma-gated like Airy): alone 4.4 % (thumbnail, alpha 10.6 %) / 4.7 % (chart).
- NEW vs HEAD: 13.2 % (thumbnail, mean 2.1, meanL 0.591 -> 0.587), 13.7 % (chart, mean 3.4). All four sliders live both before and after (Radius 43/56 %, Shape 31/33 %, Brightness 100 %, Chroma 11/37 %).
- NaN 0 at default, T0=600, ripples + held pointer, parked pointer, all sliders at max with audio 1,1,1.
- Timing: new 1.08-1.23x HEAD (30 cycles, both orders; the first, un-gated version measured up to 1.3x). The Airy / rim maths is skipped for taps whose luma gate is 0 (bit-exact: max diff 0/255).
  Highlight-dense frames (every tap past the gate) pay full price: not measured, the A/B harness has only the smooth synthetic source.
- Gates 4/4.

## Open calls / unverified
1. conv default picture changes: 18.7 % of pixels (left-edge tint, alpha map). One constant (`FIELD_K`, 0.25) sets the strength; 0 restores HEAD exactly except the pointer axis becomes moot. 0.4 was loud (35 % moved, green blotches).
2. bokeh R1 changes the look of every bright highlight (rim weight 0.52 -> 0.017): the lace shell of chroma dots stays, the fat rim goes. Intended, but it is a visible change; flag for real-GPU QA.
3. bokeh iris and rim are faint at the default radius. Not checked on a real GPU at full size. `IRIS_ROUND` 1.0 / `SA_RIM` 0.0 switch them off.
4. HEAD bokeh is confetti-like: 48 single-texel taps cannot fill a 14-30 px disc. Out of scope here (cost); it is the biggest remaining weakness of the file.
5. Not verified: depth from a real model (harness depth has hard-edged discs), the app's idle pointer value (assumed to park off-frame, as in the opus/batch-39 notes).
