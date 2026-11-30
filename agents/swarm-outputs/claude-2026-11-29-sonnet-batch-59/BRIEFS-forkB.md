# Fork B briefs — complex-exponent-warp, vortex (written before any WGSL edit, 2026-11-29)

## HEAD findings (SwiftShader, 384x224)
- complex-exponent-warp: with the exponent off 1 (mouse off centre) there is a hard horizontal step on the atan2 cut.
  Idea 1 crossfades only the sampled colour; fog, brightness, blur radius, grid and alpha still come from the principal
  sheet. The software LOD footprint ignores |w|, Scale and output scale, so strong exponents sparkle.
- vortex: Turbulence is effectively dead (0→1 moves 3.3% of pixels >2/255, 0.3% >10/255). Every vortex centre carries
  a 3–6 px ring/dot: the caustic's slope band is crossed a second time inside the core.

---
SHADER: complex-exponent-warp
IDENTITY: the source photo pulled back through z → z^w (mouse = exponent), FBM pre-warp, mirrored tiling, faint
conformal grid and fractal tints.
KEEP VERBATIM: 4 params and roles (Scale, Spiral Rotation, Exponent Spread, UV Warp Scale); mouse → w; mids → Im w;
  Riemann-sheet crossfade; |dz^w/dz| blur + brightness; mirrored repeat; iso-arg / iso-log|z^w| grid; exponent
  dispersion; Julia orbit glow; Newton overlay; cardioid; fog; ACES; A = display RGBA.
INTERROGATION:
  1 deepen kernel: the sampler approximates the pull-back of the source; take its footprint from the full analytic
    Jacobian (|w|, view scale, output scale), per sheet.
  2 one step further: an analyst's enhanced phase portrait shades every modulus/argument tile; mirror tiling in a real
    kaleidoscope shows the joint between mirrors.
  3 promote intermediate: argF / logModF (computed only for the grid) → tile shading; the pre-fold coordinate
    z^w·scale+0.5 (discarded by mirrorRepeat) → joint distance.
  6 history: C is not read; unchanged.
ADD:
  1. Enhanced phase-portrait relief — sawtooth ramp in log|z^w| and arg z^w that jumps exactly under the grid lines,
     so each curvilinear tile reads as a shallow scale. Fades where the map compresses.
  2. Mirror-joint bevel — a narrow lit/shaded edge pair where the mirrored repeat folds, width in screen pixels,
     faded when folds crowd closer than a few pixels.
RESCUES: carry fog / brightness / blur / grid / alpha / dispersion across the cut with the same sheet weight;
  footprint from the analytic Jacobian, with a mean-colour tail when it outruns the taps.
FORMULA ADMISSION: none from §12.2 (both domain-native).
FORBID: springs, click rings, IQ palette, neon grid, new motif.
A PACKING: ACES display RGBA (unchanged).

---
SHADER: vortex
IDENTITY: a quiet photo seen through a few drifting whirlpools — swirl, streaks, funnel dimple, cool caustic ring.
KEEP VERBATIM: 4 params and roles; four Lamb-Oseen vortices and their orbits; confinement; FBM turbulence; local
  swirl; shear-layer billows; dimple refraction and core darkening; LIC streaks; caustic ring; tint; ACES; A = display
  RGBA; dimple in depth.
INTERROGATION:
  1 deepen kernel: the warp is one Euler step along the tangent; the exact solution of an axisymmetric vortex is a
    rotation about its centre by ω(r)·τ with the Lamb-Oseen angular velocity (1−e^{−x²})/x².
  2 one step further: a funnel in a free surface refracts and also reflects — the wall facing the light shows a glint,
    the far wall sits in shade.
  3 promote intermediate: dimpleField's gradient (used for refraction and the ring) → surface normal.
  6 history: C is not read; unchanged.
ADD:
  1. Differential-rotation winding — each vortex winds the photo by θ(r) ∝ Vortex Strength·(1−e^{−x²})/x², so the
     core turns further than the rim and edges are drawn into spiral arms.
  2. Funnel-wall light — slope shading plus a tight glint from the dimple normal under one fixed key light.
RESCUES: gate the caustic ring off inside every core (removes the centre dots); give Turbulence a visible eddy
  displacement confined to the moving water.
FORMULA ADMISSION: none from §12.2 (both domain-native).
FORBID: springs, pointer interaction (file never owned it), ripples, foam sprites, neon.
A PACKING: ACES display RGBA (unchanged).
