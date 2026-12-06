# BRIEFS — fork E (written before any WGSL edit)

HEAD observations (re-rendered by fork E, 384x224, 40 frames, JSON defaults, mouse 0.5/0.5, audio .3/.2/.1, thumbnail scene):
- pixel-tornado t=4: meanL .449, clean swirl, still eye with a pinwheel notch, blocky debris annulus, hook arc. Reads as a tornado. No NaN.
- chroma-vortex t=4: meanL .236, swirl with hard 1-px red / green / blue rims (three discrete channel ghosts), faint dark spiral-SDF arcs over the whole frame. Vertical dark wedge in the strong render = horizon dragged by vortex 3 (checked by rendering each vortex alone): content, not a seam.

## pixel-tornado

SHADER: pixel-tornado
IDENTITY: the photo's own pixels dragged into a pointer-led funnel: still eye, spiral displacement, debris annulus, hook arm.
KEEP VERBATIM: the whole `twist = strength*profile/(dist+0.02)` field, gust, calm eye, inward pull, treble jitter, ripple
shocks, 5-tap tangential blur, updraft lift, tint, debris wall + chunk mask + hook echo, alpha/depth, params
(x strength, y funnel width, z turbulence scale, w inward pull), A = ACES display RGBA (no C reader).

§12.1 interrogation
1. Deepen the kernel: the wind field is a single axisymmetric profile. A real tornado is not axisymmetric (see 2).
2. Follow the physics one step further: (a) the whole vortex translates, so wind speed is the rotation PLUS the storm motion:
   the right-hand side of the track is much stronger than the left. (b) the eye-wall shear layer rolls up into 2-4 small,
   intense suction vortices that orbit the core (multiple-vortex tornado, Fujita 1971).
3. Promote an intermediate: `twist` is already computed and thrown into the blur length: if it is lopsided the blur streaks
   become lopsided too, so speed reads on the picture for free.
6. History: no C reader, A is display RGBA; nothing to add.

ADD
  6. Suction vortices — three small Gaussian-core spins orbiting the eye wall (the same cyclonic sense as the funnel, each at
     its own radius and rate), pre-warping the sampling vector before the main rotation. Their strength rides the Turbulence
     slider (z) scaled by Strength; at silence that slider moved 0 % of pixels (treble jitter only, and it is white noise so its
     "scale" changes nothing), so this also gives the slider a native role. (domain-native: multiple-vortex tornado; no §12.2 claim)
  7. Translation asymmetry — the twist is multiplied by 0.62..1.38 around the funnel with the fast side to the right of a slowly
     meandering heading (storm motion adds to the spin on one side and subtracts on the other); the blur arc follows the same
     factor. (domain-native; no §12.2 claim)
FORBID: springs, extra ripple fronts, new palette, condensation-cloud fog over the photo, any change to the debris / hook.
A PACKING: ACES display RGBA (unchanged).

RESCUES (HEAD defects, not ideas)
  R1. `uv = gid/dims` samples at texel corners: every pass-through pixel is a 2x2 bilinear blur. Fix: `(gid+0.5)/dims`.
  R2. `time * (0.05 + strength*0.6)` (debris spin) and `time * (0.04 + strength)` (hook echo) multiply absolute time by a slider:
      dragging Strength re-phases the chunks and the hook by `t * 0.6 * dStrength` cycles (36 cycles per unit slider at t=60 s).
      Fix: constant rates equal to the HEAD values at the default slider (0.125 and 0.165 cycles/s), so the default picture is
      unchanged. Cost: the debris no longer spins faster when Strength rises.

## chroma-vortex

SHADER: chroma-vortex
IDENTITY: three vortices (pointer, orbiter, counter-rotating partner) that rotate the R, G and B channels by different angles,
tinted by a spectral ramp and a faint spiral mask.
KEEP VERBATIM: three-vortex loop, weights, circulation, `factor` profile, per-channel angle split, weighted blend, spiral SDF
mask, spectral ramp, Idea 1 (counter-rotating third vortex), Idea 2 (rotation-phase hue), alpha, depth, A = pre-ACES colour.

§12.1 interrogation
1. Deepen the kernel: three sharp taps are a digital stand-in for a prism. A prism / dispersive element spreads a
   CONTINUUM: the R, G and B channels each integrate a band of angles. 3 taps -> a fan of 5.
2. Follow the physics one step further: the vortex edge of a real vortex core is not a circle. Kelvin waves / the Widnall
   instability give the core an m = 2, 3 azimuthal wobble that travels with the circulation, and a *stable* core (the file's own
   "Center Stability") wobbles less.
3. Promote an intermediate: `factor` (swirl falloff) and `spread*factor*10` (the channel offset) are known per vortex; the fan
   half-span is the same quantity.
6. History: A is not read back; nothing to add.

ADD
  3. Spectral fan — each vortex samples the swirled picture at five angles across the R-B span and each channel integrates its own
     band (R: taps 0-1, G: taps 1-3, B: taps 3-4, triangular weights). The half-span is 1.2x the HEAD channel offset so the
     per-channel centroids sit exactly where HEAD's three taps sat; at Split = 0 it collapses to HEAD. The hard 1-px R/G/B rims
     become red -> yellow -> green -> cyan -> blue ribbons. Taps are chained by angle addition (2 sin/cos pairs per vortex
     instead of HEAD's 3). Pixels with a negligible fan take one tap. (domain-native: prism dispersion; no §12.2 claim)
  4. Kelvin-wave core wobble — the vortex footprint radius is scaled by `1 + a*sin(m*phi + circ*t*rate + i)` (m = 3 for the
     pointer vortex, 2 for the orbiter and its partner; integer m so atan2 has no seam), amplitude falling with Center Stability
     and rising with mids. Rate is constant (no audio on time). (domain-native: vortex-core instability; no §12.2 claim)
FORBID: springs, ripple fronts, new palette, a fourth vortex, touching the spiral mask or the ramp.
A PACKING: pre-ACES colour RGBA (unchanged); A not read back.

RESCUES
  R1. Twist slider is -1..1 in the JSON but `clamp(zoom_params, 0, 1)` zeroes the negative half (proven on HEAD: twist -0.8 and
      twist 0 render byte-identical PNGs, 70102 bytes each). Fix: clamp x to -1..1 only. Default (0.2) and all positive values are
      pixel-identical.
  R2. `uv = gid/res` at texel corners (same as above): every pass-through pixel is a 2x2 bilinear blur. Fix: `+ 0.5`.
