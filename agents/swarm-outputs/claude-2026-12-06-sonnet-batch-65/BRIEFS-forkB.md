# BRIEFS — fork B (written before any edit of public/shaders; prototypes live in the scratch dir)

HEAD findings that shape the cards (measured on SwiftShader, 256x160 or 384x224, scene = thumbnail-scene.png, JSON default params)

- conv-fractal-kernel: the 15x15 Mandelbrot window (centre -0.375, half-width ~0.086 at defaults) lies wholly inside the main
  cardioid, so every tap is "interior" (membership 1). Alpha = 1.000 everywhere (alphaStd 0.0, meanA 1). Sweeping each slider across
  its JSON min -> max at the defaults moves: Fractal Iterations 0.0 % / 0.0 % of pixels (dead), Fractal Zoom 3.4 % / 0.4 %,
  Mouse Warp 7.7 % / 9.6 %, Kernel Radius 32 % / 55 % (the only live one). The fractal never shows; the kernel is a flat box
  with the 4-point orbit-trap ring band. `git log -p` shows the very first version was also shift-invariant, so there is no
  earlier per-pixel behaviour to restore (header of HEAD still says "how deep into the fractal set each pixel is").
- spec-importance-sampled-bokeh: (a) `airyDisc` is a truncated Taylor series for J1 that diverges beyond x ~ 3.5; the call site
  evaluates it out to x = 5.3 (r/R = 1.02). Edge weight is 0.52-0.66 where the true (2 J1(x)/x)^2 is 0.017 (table in NOTES).
  The contract snippet in docs/SHADER_UPGRADE_BATCH.md section 12.9.1 F1 carries the same polynomial and the same false "x < ~8"
  claim. (b) the "critically-damped focus pull" keeps its state in `extraBuffer[133..138]`, which the engine rewrites with zeros
  every frame: `focusInitialized` is always false, `springDt` is 0, `focusPos` is the raw pointer. Inert. (c) `plasmaBuffer[(region % 8u) + 1u]`
  reads past the 16-byte buffer (only index 0 is uploaded): 0 or a clamped re-read of bass; never a per-band value.

## conv-fractal-kernel

SHADER: conv-fractal-kernel
IDENTITY: a small photo blur whose tap weights come from Mandelbrot-set membership, tinted by a slowly cycling palette that is keyed to
  the mean membership; alpha carries that membership.
KEEP VERBATIM: the 15x15 tap lattice and its pixel pitch; `mandelbrotMember` (orbit trap + escape loop + smooth count); weight =
  (pow(f,2)*.45 + boundary*.7 + .05) * trapRing; boundary glint; defocus-scaled aperture (`coc`); ripple Julia perturbation;
  fractalCenter / mouse mapping; palette tint `mix(result, result*depthColor*2, fractalDepth*.4)`; ACES; alpha = mean membership;
  param roles (kernel_radius, fractal_zoom, iterations, mouse_influence); every idea already in the header (boundary vs interior weight,
  distance-estimator glint, circle orbit trap, defocus-scaled aperture).
ADD
  3. Field-varying aperture — each pixel's window centre is offset by its aspect-corrected field position, scaled with Fractal Zoom
     (FIELD_K 0.25), so the kernel is no longer one shift-invariant shape: the optical axis keeps the HEAD interior kernel, the far field
     sees the cardioid boundary, the period-2 bulb and the exterior. Real lenses have a PSF that changes across the field (coma,
     astigmatism, vignetting). Side effect: alpha and the palette tint become a spatial map of the set (alpha was constant 1.0), and
     Iterations / Zoom / Mouse Warp become live.
  4. Pointer-led optical axis — the axis follows the pointer by the existing Mouse Warp slider (0 = frame centre, 1 = on the
     pointer) and fades out while the pointer is off-frame (idle park at -1,-1), so moving the pointer pans the fractal map under the
     picture. Continuous; no per-pixel depth term.
  TRIED AND DROPPED (recorded so nobody redoes them): (a) radial kernel orientation — rotating the window by the field direction moved
  11 % of pixels at mean |d| 1.3 and was not readable in 3x crops (the kernel is only +-3 px); (b) defocus-revealed aperture — sliding
  the window by the signed, 5-tap-smoothed depth difference cut crisp elliptical stickers out of the tint at every depth edge (the
  harness depth discs; any real depth edge does the same); (c) vignetting footprint (footprint scaled by the window-centre membership)
  moved 1.2 % of pixels.
FORBID: a second tint, a spring, ripple rings, changing the tap lattice pitch, per-channel taps (3x texture loads exceed the cost cap).
A PACKING: unchanged — ACES display RGBA, alpha = mean fractal membership 0..1 (now varies across the frame).
RESCUES: none claimed. The dead Iterations slider is a consequence of the window never leaving the cardioid and is repaired by Idea 3.
§12.1 interrogation:
  1 deepen the kernel: a shift-invariant convolution is the *first* approximation of an aperture; the next-better one is a space-variant PSF.
  2 physics one step further: aperture shape is not the same across the image — coma / astigmatism / vignetting change it off-axis.
  3 promote an intermediate: `uv` is used only for the tap centre and the ripple distance; the field position was thrown away. The pointer is used only to move the whole window; its position relative to the pixel was thrown away.
  6 history: C unread and the packing is display colour, so nothing is asked of it.
  7 direction: tried (radial orientation) and dropped, see above.
Formula admission: no §12.2 row; both ideas are domain-native (§12.8 rule 2). No saturated row used.

## spec-importance-sampled-bokeh

SHADER: spec-importance-sampled-bokeh
IDENTITY: golden-angle 48-tap bokeh whose taps are weighted by brightness, so bright pixels make discs; pointer focus pulls the radius.
KEEP VERBATIM: golden-angle spiral, jitter, `pow(luma + .1, shapePower)` importance, 3-sample chroma, brightness boost, focus mask, depth
  defocus around the pointer, click focus rings / bloom, centre-sharp blend, ACES only on writeTexture, A = linear bokeh + importance alpha,
  cat's eye squeeze (Idea 1) and the Airy weighting (Idea 2) with its smoothstep(.4,.85) luma gate, param roles.
ADD
  3. Iris blades — the disc outline is a 7-blade polygon with rounded blades (IRIS_ROUND 0.2): the tap radius is stretched toward the
     polygon boundary at its angle (area-preserving, blended with the circle), so defocused highlights take facets. Native: every real
     lens has an iris. The cat's eye still squeezes the result off-axis. Faint at default radius (the disc is ~14 px at 384 wide and
     only 48 taps fill it); reads better at large Bokeh Radius.
  4. Depth-signed spherical aberration — the bright rim that HEAD gets only by accident (the bad polynomial) becomes a deliberate,
     depth-signed effect: behind the focal plane the disc is soft-edged with a bright core, in front it has a bright edge (the soap-bubble
     look), strength from the signed `focalDepth - depth` that HEAD already samples and only uses as an absolute value (SA_RIM 0.9, additive to the Airy core, luma-gated like Airy).
RESCUES (do not count as ideas):
  R1. `airyDisc` — replace the diverging Taylor series with Abramowitz-Stegun 9.4.4 / 9.4.6 J1 (valid on [0, inf)); Idea 2's intent
      (a diffraction profile with a ~1.7 % rim) is restored. Look change: bright taps at the disc rim lose most of their weight.
  R2. dead spring in `extraBuffer[133..138]` -> stateless `focusPos = clamp(rawMouse)`; identical picture, the writes are gone.
  R3. dead `plasmaBuffer[region + 1].x` -> per-column FFT band (log-spaced) via `fftBin`, the real per-band source; zero change in silence.
FORBID: onion rings (48 taps cannot resolve rings above ~3 per radius: aliasing), anamorphic squeeze (a different lens), new springs,
  per-tap depth loads (cost), a second Airy.
A PACKING: unchanged — linear bokeh RGB + importance alpha in A (C unread), ACES on writeTexture only.
§12.1 interrogation:
  1 deepen the kernel: the disc outline is a perfect circle; the next-better aperture is a bladed iris.
  2 physics one step further: a bladed iris also shows spherical aberration across the disc (edge vs core brightness flips through focus).
  3 promote an intermediate: `depth - focalDepth` is computed, folded through `abs`, and its sign is thrown away.
  6 history: C unread; the packing has no free channel; nothing asked.
Formula admission: Airy is already on the file (R1 repairs it, not a new use). Iris polygon and spherical aberration are domain-native.
