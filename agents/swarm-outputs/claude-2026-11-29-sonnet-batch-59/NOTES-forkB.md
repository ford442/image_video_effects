# Fork B notes — complex-exponent-warp, vortex (2026-11-29, SwiftShader only; no real-GPU visual QA)

Renders 384x224 unless said, defaults, audio 0.3,0.2,0.1, thumbnail scene, 0=near synthetic depth.
Percentages are pixels whose max RGB difference exceeds 2/255 (and 10/255).

## complex-exponent-warp
Kept verbatim: 4 params and roles; mouse → w, mids → Im w; sheet crossfade weight; conformal brightness law; grid
spacing / width / colour; mirrored repeat; dispersion δ; FBM pre-warp; Julia glow; Newton overlay; cardioid; fog and
alpha formulas; ACES; A = ACES display RGBA (alpha as before). No C read, no B, no extraBuffer.

New ideas (domain-native, no §12.2 row):
- Idea 6 phase-portrait relief — `evalSheet`, `col *= 1 + 0.18·relief`. Alone: 65% (1.5%) at defaults.
- Idea 7 mirror-joint bevel — `evalSheet` / `col *= 1 + 0.28·bevel`. Alone: 17.5% (8.1%) at defaults.
  First version (hairline seam + hard side flip) read as black cracks in the photo; replaced with a rounded
  profile that is zero on the fold.

Rescues (proved on HEAD):
1. Branch-cut step. HEAD blended only the sampled colour across the cut; fog, brightness, blur radius, grid, alpha and
   dispersion came from the principal sheet. Worst row-to-row luminance step in the left quarter near mid height:
   mouse (0.75,0.4) 0.180 → 0.021; mouse (0.2,0.7) 0.091 → 0.040 (row median 0.027); extreme sliders 0.179 → 0.025.
   HEAD showed a hard black half-plane there. All sheet-dependent terms now share the one weight.
2. Sparkle under strong exponents. HEAD's blur radius ignored |w|, Scale and output scale and stopped at 6 texels.
   Footprint now comes from the Jacobian; blur starts above 2 texels/pixel, eases in, and past ~14–72 texels the
   sample converges to a four-tap picture mean. HEAD extreme renders were TV noise; new ones are smooth.
3. The blur averaged one channel-split tap with four unsplit ones, washing out Idea 5 wherever it ran (including part
   of the frame at DEFAULTS) with a step at its onset. It no longer runs at the default footprint (~2 texels/pixel).

Default picture change: 82% (26%) of pixels, meanL .354 → .354. Visible parts: joints, tile relief, and colour fringes
now present over the whole frame (rescue 3). Alpha differs >2/255 on 27% (sheet blend), meanA .856 → .856.
Mouse off centre: meanL .229 → .249 (the black half-plane is filled).
Sliders min→max: p1 99.97%, p2 98.6%, p3 88.2%, p4 99.98%. Extreme inputs and T0=3000: 0 NaN, 0 validation errors.
Cost (mr_ab 256², byte-identical HEAD copy as control, load average 23–28): p25 new/HEAD 1.10, 1.30, 1.74 with the
control at 1.02, 1.04, 1.42; paired median 1.01, 1.11, 1.24 (control 1.02, 1.04, 1.28). Estimate ~1.0–1.25x.
Needs a quiet-box re-time.

## vortex
Kept verbatim: 4 params and roles (positional mapping, no `mapping` field — `mapOrderedParamsToSlotParams` order);
four vortices, orbits, Lamb-Oseen velocity/vorticity, confinement, FBM turbulence velocity, local swirl, billows,
dimple refraction, LIC streaks, tint, core darkening, caustic colour and gain, ACES, alpha, depth write;
A = ACES display RGBA. No pointer or ripples added.

New ideas (domain-native, no §12.2 row):
- Idea 6 differential-rotation winding — in the swirl loop, `wind`. Alone: 21.9% (8.5%).
- Idea 7 funnel-wall light — dimple-gradient normal, slope shading + tight glint. Alone: 9.8% (1.5%); quiet at
  default, clearer at high strength.

Rescues (proved on HEAD):
1. Every axis carried a 3–6 px ring/dot: the caustic's slope band was crossed again inside each core. Ring is now
   gated to r > 0.7–1.4 rc. Where two funnels' slopes cancelled, the ring had a dark elliptical hole; a fraction of
   the steepest single slope keeps it continuous.
2. Turbulence slider near dead: 0→1 moved 3.25% (0.28%). Added an eddy displacement ∝ turbulence², confined to
   moving water: now 26.0% (8.8%).

Default picture change: 29.3% (10.9%), meanL .481 → .483 — the swirl is now visibly a vortex (edges wound into spiral
arms). Peak extra angle at default ≈1.1 rad, ≈2.4–2.6 rad at max strength with loud bass.
Sliders min→max: p1 67%, p2 83%, p3 59%, p4 26%. Extremes, T0=3000, no depth, 512²: 0 NaN, 0 validation errors.
Cost: p25 new/HEAD 1.09, 1.12, 1.20, 0.93 (control 0.87, 0.88, 1.19, 0.86) under load 22–28 → ~1.0–1.15x.

## Gates (both files)
wgsl_precommit_gate 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer audit PASS.

## JSON
Params byte-identical. complex-exponent-warp: description appended, `x-meta.upgrade.params` added.
vortex: had no description — one added; `x-meta.upgrade.params` added. `features` unchanged on both.
vortex.json has no `category` field and lives in `distortion/` while its header says image (HEAD; untouched).

## Open / unverified
- complex-exponent-warp fog uses `0.6 + 0.4·depth`, i.e. near (0) is dimmed — likely authored for 1=near. Left as HEAD.
- Neither shader writes warped depth for complex-exponent-warp (HEAD writes screen-space depth). Left as HEAD.
- Vortex glints are soft small highlights; judge on a real display whether they read as water or as spots.

## Review round: vortex funnel glint (supersedes the Idea 7 numbers and the glint open item above)
- Finding: the specular collapsed into round soft white spots (lens dirt).
- Change (glint only; winding and wall light untouched, complex-exponent-warp untouched): the half-vector `pow`
  specular and the `offAxis` field are gone. `dimpleField` now returns `glint`: a Gaussian across the radius
  (0.62 rc, width 0.12 rc) x a smooth angular lobe on the lower-right wall, weight clamped to 1, amplitude 0.065.
- Glint contribution alone, 512x288, defaults t=4/9/17 and sliders 0.85 t=4 (blobs >6/255): peak 0.30-0.38 ->
  0.097-0.115; main blob area at t=4 1014 -> 289 px; PCA length/width 1.1-1.2 -> 2.6-3.0 for the main blobs
  (old 0.85 state had one large 3.2 patch). Looked at t=4/9/17, 0.85 at t=4/9/17 and mouse-down: thin faint arcs
  along the wall, no isolated round spot seen.
- Idea 7 alone (wall light + glint), 384x224 t=4: 9.45% >2/255 (0.75% >10/255); sliders 0.85: 28.7% (3.7%).
  Glint alone: 0.47% (0.19%), so the idea is now carried mostly by the wall light.
- Default diff vs HEAD: 29.14% (10.05%), meanL .481 -> .481. All-1 and all-0 extremes: 0 NaN, no validation error.
- Gates re-run: precommit 1/1, naga-wasm 1/1, dead sliders 0 new, extraBuffer audit PASS.
- Not re-done: cost timing (a per-vortex exp + smoothstep replaced one pow/normalize). SwiftShader only.
